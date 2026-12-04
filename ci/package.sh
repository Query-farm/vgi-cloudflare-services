#!/usr/bin/env bash
# Build a host-platform distribution from the production entry point.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
cd "$REPO"
VERSION="$(bun -e 'process.stdout.write(JSON.parse(await Bun.file("package.json").text()).version)')"
PLATFORM="$(bun -e 'process.stdout.write(process.platform)')"
ARCH="$(bun -e 'process.stdout.write(process.arch)')"
NAME="vgi-cloudflare-services-v${VERSION}-${PLATFORM}-${ARCH}"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ROOT="$STAGE/$NAME"
mkdir -p "$ROOT/bin" "$REPO/dist"

SUFFIX=""
if [ "$PLATFORM" = "win32" ]; then SUFFIX=".exe"; fi
bun build src/worker.ts --compile --outfile "$ROOT/bin/vgi-cloudflare-services-worker$SUFFIX"
while IFS= read -r service; do
  [ -n "$service" ] || continue
  launcher="vgi-cloudflare-${service//_/-}-worker"
  if [ "$PLATFORM" = "win32" ]; then
    printf '@echo off\r\n"%%~dp0vgi-cloudflare-services-worker.exe" --service %s %%*\r\n' "$service" > "$ROOT/bin/$launcher.cmd"
  else
    {
      printf '#!/bin/sh\n'
      printf 'here="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"\n'
      printf 'exec "$here/vgi-cloudflare-services-worker" --service %s "$@"\n' "$service"
    } > "$ROOT/bin/$launcher"
    chmod +x "$ROOT/bin/$launcher"
  fi
done < <(bun -e 'import { SERVICE_NAMES } from "./src/catalog.ts"; process.stdout.write(SERVICE_NAMES.join("\n") + "\n")')

cp LICENSE README.md "$ROOT/"
cp -R docs "$ROOT/docs"
bun -e '
  import { SERVICE_NAMES } from "./src/catalog.ts";
  const pkg = JSON.parse(await Bun.file("package.json").text());
  const sdk = JSON.parse(await Bun.file("node_modules/@query-farm/vgi/package.json").text());
  const manifest = { name: "vgi-cloudflare-services", version: pkg.version, platform: process.platform, arch: process.arch,
    bun: Bun.version, vgi_sdk: sdk.version, services: SERVICE_NAMES,
    entrypoint: "bin/vgi-cloudflare-services-worker" + (process.platform === "win32" ? ".exe" : ""),
    contents: "Production executable, service launchers, documentation and license. No fixtures or credentials." };
  process.stdout.write(JSON.stringify(manifest, null, 2) + "\n");
' > "$ROOT/manifest.json"
ARCHIVE="$REPO/dist/$NAME.tar.gz"
COPYFILE_DISABLE=1 tar -czf "$ARCHIVE" -C "$STAGE" "$NAME"
bun -e '
  const path = process.argv[1];
  const digest = new Bun.CryptoHasher("sha256").update(await Bun.file(path).arrayBuffer()).digest("hex");
  process.stdout.write(`${digest}  ${path.split("/").at(-1)}\n`);
' "$ARCHIVE" > "$ARCHIVE.sha256"
printf '%s\n' "$ARCHIVE" > "$REPO/dist/package-path.txt"
printf 'Built %s\n' "$ARCHIVE"
