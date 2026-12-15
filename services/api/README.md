# VORIO API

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
- Redis is optional and not required locally; no cache dependency is wired in by default.
- Rate limiting is in-process token-bucket (`app/rate_limit.py`, no Redis): global per-IP
  (`RATE_LIMIT_PER_MINUTE`, default 120), stricter on `/auth/*` (`AUTH_RATE_LIMIT_PER_MINUTE`,
  default 20) plus per-account on login. Over-limit returns 429 `{error:{code:"rate_limited"}}`
  with `Retry-After`. Disable with `RATE_LIMIT_ENABLED=false` (tests do this).
- Payments (`app/payments.py`): `cod` default, `sandbox` simulated, `card` → Stripe Checkout
  via plain httpx when `STRIPE_SECRET_KEY` is set (otherwise 503 `payment_provider_not_configured`,
  never fake success). `POST /api/v1/payments/webhooks/stripe` verifies `Stripe-Signature`
  HMAC (300s tolerance) and is idempotent per event id; only verified webhooks mark card
  payments paid (`paid_card` + order confirmed). No card data is ever stored.
- Push (`app/push.py`): `POST`/`DELETE`/`GET /users/me/devices` store FCM tokens; notification
  dispatch calls FCM HTTP v1 when `FCM_ACCESS_TOKEN` + `FCM_PROJECT_ID` are set, otherwise logs
  a structured warning and no-ops (never raises into a request). Service-account token exchange
  is a documented TODO (no google-auth dependency yet).
- Refresh tokens: login/register/refresh also set an httpOnly `vorio_refresh` cookie
  (`path=/api/v1/auth`, `SameSite=Lax`, `Secure` in production/https); `/auth/refresh` accepts
  cookie-only (empty body) and body tokens (mobile); `/auth/logout` revokes + clears the cookie.
  CORS allows credentials only with explicit `CORS_ORIGINS` (never wildcard+credentials).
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
