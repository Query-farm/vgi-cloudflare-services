#!/usr/bin/env bash
# Verify extracted production bytes, with mocks running in a separate process.
# The packaged worker itself runs without Bun or node_modules on its PATH.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
ARCHIVE="${1:-$(cat "$REPO/dist/package-path.txt")}"
HAYBARN_UNITTEST="${HAYBARN_UNITTEST:-$REPO/.tools/bin/haybarn-unittest}"
WORK="$(mktemp -d)"
PIDS=()
cleanup() {
  for pid in ${PIDS[@]+"${PIDS[@]}"}; do kill "$pid" 2>/dev/null || true; done
  if [ "${KEEP_PACKAGE_STAGE:-0}" = "1" ]; then printf 'Package stage: %s\n' "$WORK"; else rm -rf "$WORK"; fi
}
trap cleanup EXIT
bun -e '
  const path = process.argv[1];
  const expected = (await Bun.file(path + ".sha256").text()).trim().split(/\s+/)[0];
  const actual = new Bun.CryptoHasher("sha256").update(await Bun.file(path).arrayBuffer()).digest("hex");
  if (actual !== expected) throw new Error("Package SHA-256 checksum does not match");
' "$ARCHIVE"
mkdir -p "$WORK/extracted" "$WORK/warm/test"
tar -xzf "$ARCHIVE" -C "$WORK/extracted" --strip-components=1
EXTRACTED="$WORK/extracted"
WORKER="$EXTRACTED/bin/vgi-cloudflare-services-worker"
test -x "$WORKER"
test -f "$EXTRACTED/manifest.json"
test -f "$EXTRACTED/LICENSE"
test -f "$EXTRACTED/README.md"
test -d "$EXTRACTED/docs"
test ! -e "$EXTRACTED/src"
test ! -e "$EXTRACTED/tests"
test ! -e "$EXTRACTED/node_modules"
env PATH=/usr/bin:/bin "$WORKER" --help >/dev/null 2>&1

start_server() {
  local log="$1"; shift
  : > "$log"
  "$@" >"$log" 2>&1 &
  LAST_PID=$!
  PIDS+=("$LAST_PID")
  for _ in $(seq 1 120); do
    kill -0 "$LAST_PID" 2>/dev/null || { cat "$log"; return 1; }
    SERVER_PORT="$(sed -n 's/^PORT:\([0-9][0-9]*\).*/\1/p' "$log" | head -1)"
    [ -n "$SERVER_PORT" ] && return 0
    sleep 0.5
  done
  cat "$log"
  printf 'Server did not report a port\n' >&2
  return 1
}

cat > "$WORK/warm/test/warm.test" <<'EOF'
statement ok
INSTALL vgi FROM community;

statement ok
INSTALL json FROM core;

statement ok
INSTALL httpfs FROM core;
EOF
"$HAYBARN_UNITTEST" --keep-home --test-dir "$WORK/warm" "test/warm.test" > "$WORK/warm.log" 2>&1 || { cat "$WORK/warm.log"; exit 1; }

for transport in stdio launch http; do
  STAGE="$WORK/$transport"
  mkdir -p "$STAGE/test/sql"
  start_server "$STAGE/mock.log" bun run "$REPO/tests/mock_server.ts"
  MOCK_PID="$LAST_PID"
  export CLOUDFLARE_API_BASE="http://127.0.0.1:$SERVER_PORT"
  # The engine may filter inherited environment variables when launching a
  # subprocess. Set the test override explicitly immediately before exec.
  {
    printf '#!/bin/sh\n'
    printf 'export CLOUDFLARE_API_BASE=%s\n' "$CLOUDFLARE_API_BASE"
    printf 'exec "%s" "$@"\n' "$WORKER"
  } > "$STAGE/worker"
  chmod +x "$STAGE/worker"
  HTTP=0
  HTTP_PID=""
  case "$transport" in
    stdio) export CLOUDFLARE_SERVICES_WORKER="$STAGE/worker" ;;
    launch) export CLOUDFLARE_SERVICES_WORKER="launch:$STAGE/worker" ;;
    http)
      HTTP=1
      start_server "$STAGE/http.log" env PATH=/usr/bin:/bin "$WORKER" --http --port 0
      HTTP_PID="$LAST_PID"
      export CLOUDFLARE_SERVICES_WORKER="http://127.0.0.1:$SERVER_PORT"
      ;;
  esac
  for file in data_sql storage browser_ai; do
    awk -v http="$HTTP" '
      /^require[ \t]+vgi[ \t]*$/ {
        print "statement ok"; print "LOAD vgi;"; print ""
        print "statement ok"; print "LOAD json;"; print ""
        if (http == 1) { print "statement ok"; print "LOAD httpfs;"; print "" }
        next
      }
      { print }
    ' "$REPO/test/sql/$file.test" > "$STAGE/test/sql/$file.test"
  done

  if [ "$transport" = "stdio" ]; then
    # The package launchers must locate their adjacent executable from any cwd,
    # and each must expose only its selected service schema.
    {
      printf 'statement ok\nLOAD vgi;\n\n'
      while IFS= read -r service; do
        [ -n "$service" ] || continue
        launcher="$EXTRACTED/bin/vgi-cloudflare-${service//_/-}-worker"
        test -x "$launcher"
        env PATH=/usr/bin:/bin "$launcher" --help >/dev/null 2>&1
        printf "statement ok\nATTACH 'cloudflare_services' AS svc_%s (TYPE vgi, LOCATION '%s');\n\n" "$service" "$launcher"
        printf "query T\nSELECT DISTINCT schema_name FROM duckdb_functions() WHERE database_name = 'svc_%s' ORDER BY schema_name;\n----\n%s\n\n" "$service" "$service"
        printf "statement ok\nDETACH svc_%s;\n\n" "$service"
      done < <(bun -e 'const m = JSON.parse(await Bun.file(process.argv[1]).text()); process.stdout.write(m.services.join("\n") + "\n")' "$EXTRACTED/manifest.json")
    } > "$STAGE/test/sql/package_launchers.test"
  fi

  printf '{"skip_error_messages":["__package_errors_must_never_skip__"]}\n' > "$STAGE/no_skip.json"
  printf 'Testing extracted production package over %s\n' "$transport"
  (
    cd "$EXTRACTED"
    env PATH=/usr/bin:/bin "$HAYBARN_UNITTEST" --keep-home --test-dir "$STAGE" --test-config "$STAGE/no_skip.json" "test/sql/*"
  ) 2>&1 | tee "$STAGE/result.log"
  if grep -qE 'No test cases matched|No tests ran|Skipped tests for' "$STAGE/result.log"; then
    printf 'Package verification did not execute every required test\n' >&2
    exit 1
  fi
  grep -q 'All tests passed' "$STAGE/result.log"
  kill "$MOCK_PID"
  if [ -n "$HTTP_PID" ]; then kill "$HTTP_PID"; fi
done
printf 'Extracted production package passed all three transports and all service launchers.\n'
