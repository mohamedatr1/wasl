# WASL API

Premium multi-vendor marketplace backend. Python 3.10, FastAPI, PostgreSQL (authoritative),
SQLAlchemy 2.x, Alembic, Pydantic v2. All money is **integer minor units** (DZD centimes) —
never float. Currency: DZD. Cash on delivery is the default payment method; the `sandbox`
payment method is explicitly flagged (`is_sandbox_payment: true`, `paid_sandbox`) and never
stores card data.

## Run (local, no Docker)

```powershell
cd F:\market-app\services\api
$env:PIP_CACHE_DIR="F:\market-app\.cache\pip"
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
$env:DATABASE_URL="postgresql+psycopg://vorio@127.0.0.1:5433/vorio"
.\.venv\Scripts\python.exe -m alembic upgrade head
.\.venv\Scripts\python.exe -m uvicorn app.main:app --port 8000
```

OpenAPI: http://127.0.0.1:8000/docs — Health: `/health`, readiness: `/ready`.

## Tests

```powershell
$env:DATABASE_URL="postgresql+psycopg://vorio@127.0.0.1:5433/vorio_test"
.\.venv\Scripts\python.exe -m pytest tests -q
```

The suite runs `alembic upgrade head` on `vorio_test`, truncates tables between tests, and
covers auth/refresh rotation, RBAC + seller IDOR isolation, catalog filters, cart, multi-seller
checkout grouping, oversell prevention, coupon rules, idempotent replay, order transitions,
cancel stock restore, returns, and verified-purchase reviews.

## Key design

- Argon2id password hashing; short-lived JWT access tokens (15 min) + opaque rotating,
  revocable refresh tokens (hashed at rest, reuse detection revokes the family).
- Roles: `customer | seller | admin | super_admin`, enforced server-side; seller ownership
  checked on every seller-scoped resource.
- Checkout: transactional, `SELECT ... FOR UPDATE` on variants, atomic stock deduction with
  `inventory_movements`, per-seller orders sharing `checkout_group_id`, price/title snapshots
  on order items, idempotency keys (replay returns stored response; payload mismatch → 409).
- Server-side promotions/coupons (percent/fixed, min order, caps, usage limits, validity window).
- Wilaya delivery fees from `delivery_zones` (seeded for all 58 wilayas by migration).
- Consistent error envelope `{error:{code,message,details?}}`, pagination `{items,total,page,limit}`,
  structured JSON request logging with request IDs, audit logs for security/commerce events.
- Redis is optional locally: when `REDIS_URL` is set the rate limiter uses shared
  fixed-window counters (`RedisRateLimiter`, in-process fallback); without it buckets are per-process.
- Rate limiting (`app/rate_limit.py`): token-bucket middleware — global per-IP
  (`RATE_LIMIT_PER_MINUTE`, default 120), stricter per-IP on `/auth/*`
  (`AUTH_RATE_LIMIT_PER_MINUTE`, default 20) and per-account buckets (keyed by email) on
  login/register/password-reset. Over-limit returns 429 `{error:{code:"rate_limited"}}` with
  `Retry-After`; memory is bounded and Redis shared counters are used when `REDIS_URL` is set.
  Disable only for tests: `RATE_LIMIT_ENABLED=false`.
- Payments (`app/payments.py`): `cod` default, `sandbox` simulated, `card` → Stripe Checkout
  via plain httpx when `STRIPE_SECRET_KEY` is set (otherwise 503 `payment_provider_not_configured`,
  never fake success). `POST /api/v1/payments/webhooks/stripe` verifies `Stripe-Signature`
  HMAC (300s tolerance) and is idempotent per event id; only verified webhooks mark card
  payments paid (`paid_card` + order confirmed). No card data is ever stored.
- Push (`app/push.py`): `POST`/`DELETE`/`GET /users/me/devices` store FCM tokens; notification
  dispatch calls FCM HTTP v1 when `FCM_ACCESS_TOKEN` + `FCM_PROJECT_ID` are set, otherwise logs
  a structured warning and no-ops (never raises into a request). Service-account token exchange
  is a documented TODO (no google-auth dependency yet).
- Refresh tokens: login/register/refresh also set an httpOnly `wasl_refresh` cookie (legacy docs called it `vorio_refresh`)
  (`path=/api/v1/auth`, `SameSite=Lax`, `Secure` in production/https); `/auth/refresh` accepts
  cookie-only (empty body) and body tokens (mobile); `/auth/logout` revokes + clears the cookie.
  CORS allows credentials only with explicit `CORS_ORIGINS` (never wildcard+credentials).
- Uploads (`POST /api/v1/uploads/image`): multipart image upload behind `app/storage.py`
  (`StorageBackend`, local disk implementation); bytes-sniffed JPEG/PNG/WebP/GIF, 5 MB cap,
  role-gated kinds, served at `/uploads`.
- Product `media[]` rows support `variant_id`, `is_primary`, `alt_text`; one cover is
  enforced and serialized first (`cover_url` exposed).
- Realtime messaging: SSE `GET /api/v1/conversations/stream` (`message`, `typing`, `read`
  events) backed by the in-process broker in `app/realtime.py`; post typing via
  `POST /conversations/{id}/typing`; read receipts via `POST /conversations/{id}/read`.
- Payouts: seller details (`GET/PUT /seller/payout-details`); admin lifecycle
  (`GET /admin/payouts`, `POST /admin/payouts/{id}/approve|mark-paid|reject`).
- Short-TTL in-process cache for `/home`, `/categories`, `/brands`, product detail with
  explicit invalidation (`X-Cache` header); `/metrics` exposes Prometheus counters plus
  latency histograms.
## Algorithms (ranking / search / recommendations)

Deterministic, explainable scoring — **no ML models, no embeddings service, no opaque scores**.
Every ranking decision is a documented weighted sum of signals computed from Postgres rows;
`ranking_weights` in platform settings tunes the blend at runtime (validated on admin write).

| Signal | Formula (summary) |
|---|---|
| Search relevance | title token +5 (fuzzy ≥0.8 ratio +3), exact phrase in title +8, brand +3/token, category +2/token, description +1/token, `log1p(sales)*0.5`, `rating*0.5`, freshness `0.5^(days/90)∈(0,1]`, in-stock +1 / OOS −3 |
| FTS | weighted `ts_rank_cd` over `search_tsv` (A=title en/fr/ar, B=brand+category, C=description) + phrase rank ×0.5 |
| Trigram | `similarity(search_text, normalized_query)` (pg_trgm), typo tolerance |
| Final search score | `10*ts_rank + 5*trigram + 0.1*relevance`; candidates capped at 300 by DB order, then scored + paginated. Explicit `sort=` values bypass hybrid scoring |
| Content (TF-IDF) | tokens from titles (×2), brand, category names + price bucket; `idf=log((1+N)/(1+df))+1`; vectors L2-normalized; cosine similarity |
| Collaborative | item–item co-occurrence cosine `users_both/√(users_a·users_b)` over confirmed/shipped/delivered orders |
| Affinity | category weights: purchases 3, wishlist 2, views 1 with 30-day half-life decay (views only) |
| Popularity / velocity | `log1p(sales_count)` normalized; velocity = units sold in last 30 days (home trending + recommendations; `sort=popularity` remains raw `sales_count`) |

Recommendations (`GET /api/v1/recommendations`): candidate union (co-purchase
neighbours → content-top-100 by profile cosine → affinity-category bestsellers →
velocity top-50 → popularity fill; capped ~200), blended score from
`ranking_weights` {content .30, collaborative .30, popularity .15, velocity .15,
affinity .10} (each signal normalized 0..1; a small price-band affinity nudge is
folded in), then MMR diversity re-ranking (−0.3 per already-selected same-brand
item, −0.15 same category) to top-k. Excludes delivered-purchased and
out-of-stock items. Cold start (no history) is trending-velocity order.
Each item carries `reason` (`co_purchase` w/ `ref_product_id`,
`category_affinity`, `recently_viewed_similar`, `trending`, `popular`), a
0..1 `score`, and a `signals` breakdown for "why this" transparency.
Recommendations are cached per viewer for 5 minutes; the cache key includes
the weights and a history-version counter bumped on views/wishlist/purchases.
`GET /home` `picked_for_you` uses recommendations (limit 8) for authenticated
users and the previous popularity-based list for guests; `trending` uses
30-day velocity. `GET /products/{id}/related` is TF-IDF cosine over
same/sibling-category in-stock candidates (cap 500).

Behavioral events: `POST /products/{id}/view` (throttled 1/5min per viewer,
guest via `X-Guest-Token`) and search logging on product search/suggestions
plus `POST /search/events/click`. `GET /search/popular` aggregates real
`search_events` (30d, count ≥2) with a curated fallback when there is no data.
`products.search_text`/`search_tsv` are maintained on seller create/patch via
`ranking.refresh_search_tsv` (seed-lane direct inserts are covered by the
Python relevance/trigram fallbacks). Search clicks feed the hybrid search
click boost and co-view recommendations (see `ranking.py`).
Complexity: candidate caps bound every path (search 300, TF-IDF build ≤5000
published items cached in-process and rebuilt lazily on product mutations,
related scan ≤500, recommendation candidates ≤200); all heavy loops are over
those caps, with SQL aggregation for velocity/co-occurrence inputs.

- Coupons: `kind=free_shipping` discounts exactly the total delivery fees (preview + checkout);
  `first_order_only` coupons are rejected for users with any prior non-cancelled order.
- Config fails closed: `APP_ENV` must be development/test/staging/production; in production a
  missing/default/short `JWT_SECRET` (<32 chars) refuses startup. Locally a strong secret is
  auto-generated into `services/api/.env` (gitignored) on first run if unset.
- Sandbox payments require `SANDBOX_PAYMENTS_ENABLED=true` **and** `APP_ENV != production`
  **and** the platform setting `sandbox_payments_enabled=true`; otherwise `sandbox` returns
  400 `payment_method_unavailable`. Password-reset tokens are never returned in responses
  unless `DEV_EXPOSE_RESET_TOKEN=true` (local dev only). Browser sessions (Origin header or
  refresh cookie) receive cookie-only refresh tokens; mobile (no Origin) keeps the body token.
- Reviews await moderation (`pending` default); only approved reviews are public and count
  toward ratings. Public/seller review DTOs carry display name only (no email/user_id).
- Order lifecycle/cancel/return/refund logic is shared in `app/lifecycle.py` (customer,
  seller, admin): refunds count completed refunds only, never exceed the order total, and are
  rejected on unpaid sandbox/card orders (COD only after delivery, as `cod_reversal`).
  Customer returns are requests (`pending`) until an admin approves via `/admin/returns`.
  Card refunds call the Stripe refund API (idempotency-keyed) and complete on provider accept.
- Security headers (`nosniff`, `Referrer-Policy: no-referrer`, `X-Frame-Options: DENY`,
  `Cache-Control: no-store` on `/auth/*`), 1MB body-size cap (413), and per-account rate-limit
  buckets for login/register/password-reset. `X-Forwarded-For` is only trusted when
  `TRUSTED_PROXY_COUNT > 0`.
