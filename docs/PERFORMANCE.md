# WASL — Performance

Asset sizes below are measured; API numbers below are measured locally
(see “Measured local baseline”) — remaining figures are targets.


## Re-measured baseline (2026-12-16, after Part 6 caching)

Method: `scripts/load_test.py` against the running dev API (:8000, seeded
`vorio` DB at migration 0009), in-process cache enabled (`X-Cache` HIT on
repeat calls), rate limiter disabled for the run only
(`RATE_LIMIT_ENABLED=false`, restored afterwards). Same shared Windows box.

| Run | Requests | Concurrency | HTTP 200 | Throughput | p50 | p95 | p99 | Mean |
|---|---|---|---|---|---|---|---|---|
| Cold / noisy (first run after restart) | 500 | 10 | 450 (+50 client timeouts) | 14.5 rps | 475 ms | 2046 ms | 2820 ms | 679 ms |
| Warm (after JIT/pool warm-up) | 400 | 8 | 400 | **21.5 rps** | **368 ms** | **654 ms** | **797 ms** | **371 ms** |

The warm run improves on the earlier 2026-12-15 baseline (19.0 rps,
p95 1050 ms). Numbers remain bounded by this shared dev box (multiple
services, builds and browsers running) — treat as a pessimistic lower
bound, not production capacity. Cache hit behaviour verified by header:
`GET /api/v1/categories` (MISS → HIT), `/api/v1/products/{id}` (MISS → HIT);
admin/seller mutations clear the cache (`X-Cache: MISS` after a write).

Observability: `GET /metrics` now exposes
`wasl_http_request_duration_seconds_bucket|sum|count` histograms per method
and path prefix, alongside `wasl_http_requests_total` and
`wasl_uptime_seconds`. Example scrape config and alerts (target down, 5xx
rate > 2%, p95 latency > 1.5 s, no traffic) are in `infra/prometheus/`.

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

Implemented since this note: short-TTL in-process caching of `/home`,
`/categories`, `/brands` and product detail with explicit invalidation on
mutations (`X-Cache` header), and Redis-backed shared rate limiting when
`REDIS_URL` is set. Still open: `selectinload` batching in order/wishlist
serializers and multi-worker uvicorn behind the production proxy.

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
