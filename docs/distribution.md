# Standalone distribution

Run `make package` to build a host-platform `.tar.gz` in `dist/`, with a matching SHA-256 file. Bun is required for building, but the resulting executable contains its runtime. The archive contains:

- `bin/vgi-cloudflare-services-worker`, the combined production executable.
- Eleven service launchers that invoke the adjacent executable with `--service`.
- `manifest.json`, recording version, target platform, architecture, Bun, VGI SDK and service names.
- README, license and service documentation.

The archive excludes source code, `node_modules`, mock APIs and credentials. On Unix, the service launchers use `/bin/sh`; the combined binary runs directly. Extract the archive and use an absolute worker path in SQL:

```sql
ATTACH 'cloudflare_services' (
  TYPE vgi,
  LOCATION '/absolute/path/to/extracted/bin/vgi-cloudflare-services-worker'
);
```

A service launcher exposes only its corresponding schema while keeping the same catalog name:

```sql
ATTACH 'cloudflare_services' (
  TYPE vgi,
  LOCATION '/absolute/path/to/extracted/bin/vgi-cloudflare-kv-worker'
);

CREATE SECRET cloudflare_data (
  TYPE cloudflare_services,
  API_TOKEN 'your-token',
  ACCOUNT_ID 'your-account-id'
);

SELECT key, octet_length(value) AS bytes
FROM cloudflare_services.kv.bytes('namespace-id', 'document');
```

The same executable accepts `--http --host 127.0.0.1 --port 8000` and the VGI launch transport. Production HTTP hosting needs the authentication and network configuration described in the main README.

`make package-check` rebuilds, verifies the checksum, extracts to a temporary directory and runs the complete three Cloudflare service SQL suites through Haybarn/VGI over stdio, launch and HTTP. It also attaches every service launcher and verifies its schema. During these tests the production executable runs with a PATH that excludes Bun, from the extracted directory, against a separate loopback fixture process. The fixture never enters the archive. API credentials are disposable fixture values, and no live Cloudflare account is accessed.

The package check requires Bun for the external fixture and Haybarn test tooling for SQL verification; end users need neither of those to execute the compiled worker. To verify an existing archive without rebuilding:

```sh
make tools
ci/check-package.sh /absolute/path/to/archive.tar.gz
```

Local package builds target the current host. The existing release workflow retains its separate cross-platform standalone release matrix; publishing remains an explicit repository operation. The CI package job validates the host archive on Ubuntu before a change is accepted.
