# VORIO — Performance

No load test has been run for this delivery; numbers below are measured
asset sizes and stated targets, not benchmark claims.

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
