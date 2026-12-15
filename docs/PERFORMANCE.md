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
products/home/suggestions/categories — 500/500 HTTP 200, 26.4s,
19.0 rps, p50 458ms, p95 1050ms, p99 2752ms; final WASL code with the
`/home` cache, measured 2026-12-15 evening on the same shared box).
The tail remains dominated by CPU contention on this shared dev machine
with multiple services and build tooling running; treat it as a
pessimistic lower bound, not production capacity.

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
| `assets/demo-images/originals/` (~1600w, JPG archive) | 132 | 36.1 MB | ~273 KB |
| `assets/demo-images/detail/` (≤1200w, JPG) | 132 | 21.2 MB | ~161 KB |
| `assets/demo-images/detail/` (≤1200w, **WebP q78 — delivery**) | 132 | **9.25 MB** | **~70 KB** |
| `assets/demo-images/thumbs/` (≤600w, JPG) | 132 | 5.2 MB | ~40 KB |
| `assets/demo-images/thumbs/` (≤600w, **WebP q80 — delivery**) | 132 | **3.26 MB** | **~25 KB** |

WebP conversion measured 2026-12-15 (`scripts/convert_webp.py`): detail
−56.4%, thumbs −37.0% vs the JPG siblings; `originals/` JPGs remain the
untouched archive. DB media/banner/collection URLs now point at the
`.webp` files (143 rows updated via `scripts/update_media_urls_webp.py`;
fresh seeds emit `.webp` directly). Verified: every WebP decodes, the
API serves them at `/assets/demo-images/detail/*.webp` (HTTP 200;
note the Windows dev server currently labels them
`application/octet-stream` rather than `image/webp` — a backend
mimetype nit, browsers still render them).

Budgets for clients: list/grid screens should load **WebP thumbs**
(~25 KB each); product pages load one **WebP detail** image (~70 KB) plus thumbs for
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
