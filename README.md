<p align="center">
  <a href="https://query.farm">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://query.farm/media-kit/logo/wordmark-dark.svg">
      <img src="https://query.farm/media-kit/logo/wordmark-light.svg" alt="Query.Farm" width="300">
    </picture>
  </a>
</p>

<h1 align="center">Query Cloudflare D1, KV, Vectorize, Queues, Workers AI and Browser Rendering in DuckDB</h1>

<p align="center">
  <a href="https://github.com/Query-farm/vgi-cloudflare-services/actions/workflows/ci.yml"><img src="https://github.com/Query-farm/vgi-cloudflare-services/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"></a>
  <a href="https://github.com/Query-farm/vgi-cloudflare-services/releases/latest"><img src="https://img.shields.io/github/v/release/Query-farm/vgi-cloudflare-services?sort=semver&color=45632F" alt="Latest release"></a>
  <a href="https://query.farm/products/orchard/connectors/cloudflare-services/"><img src="https://img.shields.io/badge/docs-Orchard-D9A441" alt="Documentation on Orchard"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-0BSD-blue" alt="License: 0BSD"></a>
  <a href="https://query.farm/vgi/"><img src="https://query.farm/media-kit/shields/vgi-worker.svg" alt="vgi worker: query.farm" height="20"></a>
</p>

<p align="center"><b>vgi-cloudflare-services</b> · a <a href="https://query.farm/vgi/">VGI</a> worker by <a href="https://query.farm">Query.Farm</a></p>

Cloudflare's application services as typed SQL: **71 functions across 11 schemas**, catalog
`cloudflare_services`. Read and write [D1](https://developers.cloudflare.com/d1/) databases,
[Workers KV](https://developers.cloudflare.com/kv/), [Vectorize](https://developers.cloudflare.com/vectorize/)
indexes, [Queues](https://developers.cloudflare.com/queues/), K2 streams, Artifacts repositories and
Agent Memory; run [Workers AI](https://developers.cloudflare.com/workers-ai/) models, AI Search and
[Browser Rendering](https://developers.cloudflare.com/browser-rendering/) over a column of inputs; and
query Basin (R2 SQL / Pipelines). Mutations are explicitly named functions that return receipts. This
worker covers the data plane; for account administration and analytics (zones, DNS, Zero Trust,
Radar) use the separate read-only [`vgi-cloudflare`](https://github.com/Query-farm/vgi-cloudflare)
worker (catalog `cloudflare`).

<p align="center">
  <a href="https://query.farm/products/orchard/connectors/cloudflare-services/">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://query.farm/media-kit/products/orchard/orchard-banner-dark.png">
      <img src="https://query.farm/media-kit/products/orchard/orchard-banner-light.png" alt="Documentation and hosting on Orchard: every function and table with runnable examples; run it yourself or let Query.Farm host it" width="640">
    </picture>
  </a>
</p>

## Quick start

```sql
SET allow_extension_repositories = 'allowed';

CREATE EXTENSION REPOSITORY IF NOT EXISTS query_farm
    WITH PREFIX 'https://duckdb-extensions.query.farm';

INSTALL vgi FROM query_farm;
LOAD vgi FROM query_farm;

ATTACH 'cloudflare_services' AS cloudflare_services (
  TYPE vgi,
  LOCATION 'github-auto://Query-farm/vgi-cloudflare-services'
);

-- One scoped API token per attached workload
CREATE SECRET cf_services (
  TYPE cloudflare_services,
  api_token 'YOUR_API_TOKEN',
  account_id 'YOUR_ACCOUNT_ID'
);

-- Tables in a D1 database
SELECT name, kind
FROM cloudflare_services.d1.tables('database-uuid')
ORDER BY name;

-- Nearest neighbours in a Vectorize index
SELECT id, score
FROM cloudflare_services.vectorize.query('documents', [0.1, 0.2, 0.3], top_k := 5)
ORDER BY score DESC;

-- Keys in a Workers KV namespace
SELECT key, expiration
FROM cloudflare_services.kv.keys('namespace-id', prefix := 'settings:')
ORDER BY key;
```

## Credentials

Every remote function needs exactly one `cloudflare_services` secret with `api_token` and
`account_id`; `account_id := '...'` overrides the account for one call. The worker never reads
tokens from files or its environment, and token values never enter cursors or error messages.
Grant the token only the service permissions you need (see [docs/](docs/)). A `SELECT` that
calls a mutation function (`put_values`, `execute_batch`, `publish`, ...) changes remote state,
and DuckDB rollback cannot undo it; paid inference and mutations are never retried automatically.

## Documentation

- **[Orchard: Cloudflare application services](https://query.farm/products/orchard/connectors/cloudflare-services/)**: every function, with examples you can run, and setup for each way to run the worker (release binary, signed Docker image, or your own server).
- [Catalog reference](https://query.farm/products/orchard/connectors/cloudflare-services/#catalog): the full list of functions with their arguments and columns.
- Service guides: [Browser Rendering and AI](docs/browser-ai.md) · [D1](docs/d1.md) · [Basin](docs/basin.md) · [Operations, limits and hosted mode](docs/operations.md) · [Storage and events](docs/storage-services.md) · [Cloudflare Workers deployment](docs/cloudflare-workers.md) · [Per-service distribution](docs/distribution.md)
- [What is VGI?](https://query.farm/vgi/): the protocol that connects workers like this one to DuckDB.

<p align="center">
  <a href="https://query.farm/vgi/"><img src="https://query.farm/media-kit/products/vgi/vgi-logo.png" alt="VGI: Vector Gateway Interface" width="160"></a>
</p>

## Development

```bash
make test-unit                 # bun unit tests
make test-sql                  # test/sql/*.test through Haybarn 2.0 against local HTTP fixtures (stdio)
make test-sql TRANSPORT=http   # ...over HTTP (also: launch)
make lint-catalogs             # vgi-lint at fail-on=info for the combined and all 11 service catalogs
make check                     # everything CI runs
```

## License

0BSD, see [LICENSE](LICENSE). Written by [Query.Farm](https://query.farm).

Copyright 2026 Query Farm LLC - https://query.farm
