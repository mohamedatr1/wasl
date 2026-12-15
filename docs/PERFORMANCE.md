# VORIO — Performance

Asset sizes below are measured; API numbers below are measured locally
(see “Measured local baseline”) — remaining figures are targets.

## Measured local baseline (2026-12-15, orchestrator-run)

Method: `scripts/load_test.py` (stdlib) against the seeded `vorio` DB
(alembic 0004) on the shared Windows dev box (Python 3.10, PostgreSQL 16,
single uvicorn worker, `fsync=on`), **while other build lanes were running
on the same machine** — treat concurrent-load figures as a pessimistic
lower bound, not production capacity. Rate limiter was disabled via
`RATE_LIMIT_ENABLED=false` in `services/api/.env` for the concurrent run
only, then restored.

Concurrent mixed load (500 requests, 10 workers, weighted
products/home/suggestions/categories — 500/500 HTTP 200, 34.2s,
14.6 rps): p50 227ms, p95 2116ms, p99 3633ms. The tail is dominated by
`/home` and CPU contention on the shared box.

Sequential per-endpoint medians (8 requests each, limiter on):

| Endpoint | Median | Min | Max |
|---|---|---|---|
| `GET /api/v1/products?limit=20` | 29.8ms | 24.7ms | 254.6ms |
| `GET /api/v1/home` | 225.8ms | 197.5ms | 274.9ms |
| `GET /api/v1/categories` | 54.2ms | 43.5ms | 67.9ms |
| `GET /api/v1/search/suggestions?q=…` | 13.7ms | 13.2ms | 31.8ms |
| `GET /api/v1/products/{id}` | 11.5ms | 10.9ms | 35.5ms |
| `GET /api/v1/brands` | 5.3ms | 4.8ms | 36.0ms |

Known optimization candidates (not yet implemented): short-TTL caching of
`/home` (Redis or in-process), `selectinload` batching in order/wishlist
serializers, and multi-worker uvicorn behind the production proxy.

## Measured demo asset sizes (132 products)

| Set | Files | Total | Mean per image |
|---|---|---|---|
| `assets/demo-images/originals/` (~1600w) | 132 | 36.1 MB | ~273 KB |
| `assets/demo-images/detail/` (≤1200w) | 132 | 21.2 MB | ~161 KB |
| `assets/demo-images/thumbs/` (≤600w) | 132 | 5.2 MB | ~40 KB |

Budgets for clients: list/grid screens should load **thumbs** (~40 KB
each); product pages load one **detail** image (~160 KB) plus thumbs for
related items. Originals are archival/source files and should not be
served to clients.

## Targets (to verify with a load test before launch)

- Catalogue list endpoints: p95 < 300 ms server-side at demo scale
  (132 products / 295 variants trivially fits; indexes on `slug`, `sku`,
  `status`, FK columns already declared in the backend models).
- Checkout: single transaction per seller-split order; stock decrements
  and movements in the same transaction.
- No N+1 on home rails: `GET /api/v1/home` aggregates banners/collections/
  featured in one response — clients must not fan out per-section calls.

## Likely hot spots (review when scaling the catalogue)

1. Search/filter over JSON locale maps (`title`/`attributes`) — add a
   generated-column or `jsonb` GIN index strategy before catalogue grows
   past a few thousand products; Postgres `ILIKE` on JSON extracts will
   not age well.
2. Rating counters (`rating_sum/count`) are denormalised — keep review
   writes transactional with counter updates.
3. Media serving: mount `assets/demo-images/` behind a cache-friendly
   static/CDN layer with long `Cache-Control` on hashed/versioned paths
   (`<slug>.jpg` names are stable per product; bump via manifest rebuild
   when a photo changes).
4. Inventory movements grow unboundedly — archive by year when volume
   warrants; index `(variant_id, created_at)` exists via FK index only.

## Seed/asset pipeline performance (measured during this delivery)

- Image fetch: 132 photos downloaded with 8–10 workers in ~2–4 minutes
  on this host/connection; re-runs skip existing files unless `--force`.
- Seed: full insert of 132 products / 295 variants + orders completes in
  seconds against local PostgreSQL (per-section commits).
