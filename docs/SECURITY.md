# WASL — Security

Scope: the backend API (`services/api`), the web dashboards (`apps/web`), the
Flutter mobile client (`apps/mobile`, token storage), the demo seed tooling
(`scripts/`), and configuration. Status verified against the code and test
suite on **2026-12-16**.

## Implemented

### Authentication & session handling

- **Passwords**: argon2id via `argon2-cffi` `PasswordHasher`
  (`app/security.py`), with `verify_password` / rehash-on-login helpers.
  Unknown-email logins verify against a dummy argon2 hash so response timing
  does not reveal whether an account exists.
- **Access tokens**: short-lived JWT HS256 (15 min default, `ACCESS_TTL_SECONDS`),
  `sub` = user id + role claim. Handlers re-check the user record and
  `is_active` against the database on every authenticated request.
- **Refresh tokens**: opaque random tokens stored only as SHA-256 hashes in
  `refresh_sessions`. Single-use rotation with reuse detection: replaying a
  rotated token revokes the whole session family and writes an
  `auth.refresh_reuse_detected` audit event. Logout revokes; password change,
  password reset and account deletion revoke all active refresh sessions.
- **Web dashboard token storage** (`apps/web/lib/api.ts`, `lib/auth.tsx`):
  - The access token is kept **in memory only** (`accessTokenInMemory`) and
    is never written to `localStorage`/`sessionStorage`.
  - The refresh token lives in the backend-issued **httpOnly `wasl_refresh`
    cookie**: `Path=/api/v1/auth`, `HttpOnly`, `SameSite=Lax`, and `Secure`
    when `APP_ENV=production` or `PUBLIC_BASE_URL` is `https://`. JavaScript
    cannot read it.
  - On page load and on any 401 the client silently calls `POST /auth/refresh`
    (cookie only, empty body, single-flight) once and retries the original
    request once. If refresh fails, the in-memory session is cleared and
    guards redirect to `/login`. Any `refresh_token` returned in a response
    body is ignored by the web client.
  - `localStorage` holds only the UI preference `wasl-sidebar-collapsed`.
  - Browser flows (request carries an `Origin` header or the refresh cookie
    without a body token) receive cookie-only refresh credentials; native
    mobile clients (no `Origin`, token in body) keep the body refresh token.
  - This requires credentialed CORS with explicit origins: `CORS_ORIGINS`
    must be an allow-list in production; wildcard origins disable credentials.
- **Mobile token storage** (`apps/mobile/lib/core/security/token_storage.dart`):
  access and refresh tokens are stored via `flutter_secure_storage`
  (Android Keystore / iOS Keychain), never in plain shared preferences.
- **Password reset**: hashed single-use tokens with TTL
  (`password_reset_tokens`); the request response never reveals whether an
  email exists; the raw token is returned in the response only when
  `DEV_EXPOSE_RESET_TOKEN=true` (local dev/tests only, default false),
  otherwise it is delivered by email (`app/emailer.py`).
- **Account security endpoints**: `POST /api/v1/auth/change-password` and
  `POST /api/v1/auth/delete-account` both require re-entering the current
  password, revoke refresh sessions, and write audit events.

### Login-attempt & abuse rate limiting

`RateLimitMiddleware` (`app/rate_limit.py`, pure ASGI) enforces bounded
token-bucket limits and returns `429 {error:{code:"rate_limited",
details:{retry_after_seconds}}}` with a `Retry-After` header:

- **Global per client IP**: `RATE_LIMIT_PER_MINUTE` (default 120/min) across
  all routes.
- **Stricter per client IP on `/api/v1/auth/*`**: `AUTH_RATE_LIMIT_PER_MINUTE`
  (default 20/min).
- **Per-account buckets** on `POST /auth/login`, `POST /auth/register` and
  `POST /auth/password-reset/request`, keyed by the submitted email
  (normalised), so credential-stuffing attempts against one account are
  tracked and bounded independently of the source IP (default 20/min each).
- **Shared counters across workers**: when `REDIS_URL` is set, the middleware
  uses fixed-window Redis counters (`RedisRateLimiter`) with the in-process
  limiter as fallback on Redis errors. Without Redis the buckets are
  per-process.
- Memory is bounded (idle buckets pruned, bucket map capped at 10k).
- Client IP resolution only trusts `X-Forwarded-For` when
  `TRUSTED_PROXY_COUNT > 0` (set to your proxy hop count in production).
- Audit trail: `audit_logs` records `auth.login`, `auth.register`,
  `auth.refresh_reuse_detected`, `auth.logout`, `auth.password_reset_requested`,
  `auth.password_reset`, `auth.password_changed`, `auth.account_deleted`.
- Disable only for local tests: `RATE_LIMIT_ENABLED=false`.

### Input validation, authorisation & data integrity

- **Authorisation**: role checks (`customer/seller/admin/super_admin`) on
  seller/admin routers via `require_roles`/`require_seller`; ownership checks
  on seller product/order/promotion/payout mutations and buyer orders/carts
  (server-side, per handler). Admin conversation moderation never marks
  messages read for participants.
- **Input validation**: Pydantic v2 schemas + FastAPI validation, structured
  error envelope (`app/errors.py`), URL-scheme allow-list validation for media
  links, 1 MB request-body cap (413) and a larger 5 MB cap only on the
  multipart upload route. SQLAlchemy parameterised queries throughout.
- **Money/stock integrity**: integer minor units; DB check constraints
  (non-negative price/stock, rating 1–5, enum checks); stock decrements paired
  with `InventoryMovement` rows; coupon validation (active, window, usage
  limit, min-order, seller scope, first-order-only) in `app/services.py`;
  checkout idempotency keys; transactional checkout with row locks.
- **Payments**: sandbox payments require `SANDBOX_PAYMENTS_ENABLED=true`,
  a non-production `APP_ENV` and the platform setting; Stripe webhooks verify
  the `Stripe-Signature` HMAC with a 300 s tolerance and are idempotent per
  event id; no card data is stored.
- **Uploads** (`POST /api/v1/uploads/image`, `app/storage.py`,
  `app/routers/uploads.py`): authentication required; kinds split into
  avatar/store (any signed-in account) vs product/category/brand/banner/
  collection (seller/admin only); file type is sniffed from magic bytes
  (JPEG/PNG/WebP/GIF) rather than trusting the filename or Content-Type; max
  5 MB (`UPLOAD_MAX_BYTES`); stored under UUID names via an atomic write behind
  a `StorageBackend` abstraction; served from `/uploads` with `nosniff`.
- **Caching**: product/category/brand/home responses cached in-process for a
  short TTL (`HOME_CACHE_TTL_SECONDS`) and invalidated explicitly on every
  mutation path (`X-Cache: HIT|MISS` header).
- **Security headers**: API responses send `X-Content-Type-Options: nosniff`,
  `Referrer-Policy: no-referrer`, `X-Frame-Options: DENY`, `Cache-Control:
  no-store` on `/auth/*`, and `Strict-Transport-Security` when
  `PUBLIC_BASE_URL` is HTTPS. Dashboard responses send `nosniff`,
  `Referrer-Policy: strict-origin-when-cross-origin`, `X-Frame-Options: DENY`.
- **Audit & logging**: `audit_logs` for admin/seed/auth actions; request-id
  middleware + structured JSON request logs in `app/main.py`; Sentry hooks
  (optional `SENTRY_DSN`) and Prometheus metrics (`/metrics`) with latency
  histograms.

## Demo tooling safety (`scripts/`)

- **Loopback guard (C-4)** — `seed_demo.py` and `reset_demo.py` resolve
  the effective config (environment first, then backend
  `app.config.get_settings()` when importable; env+URL parsing fallback
  otherwise) and refuse unless **all** hold: resolved `app_env` is not
  `production`/`prod`; a `DATABASE_URL` is resolvable; and its host is
  loopback (`localhost`/`127.0.0.1`/`::1`) **or** `ALLOW_REMOTE_SEED=1`
  is explicitly set. `seed_demo.py --dry-run` stays allowed anywhere
  (no writes). `reset_demo.py` additionally keeps its production-hint
  heuristic, which wins even over `ALLOW_REMOTE_SEED=1`.
- `reset_demo.py` **requires** `--confirm-dev-reset` and deletes only
  demo-owned rows (catalogue slugs/SKUs, demo emails, `VORDEMO%` orders,
  demo coupons/banners/collections, seeded delivery zones) — never `DROP`.
- `.env` is git-ignored; `.env.example` contains placeholder secrets only.
- Demo credentials are weak **published** passwords by design for local
  use; passwords are intentionally unchanged (smoke/docs/tests depend on
  them) — the C-4 fix is the guard + warnings, not rotation. They must
  never be seeded into a shared/production database: rotate/disable all
  demo accounts (incl. `super_admin`, auto-created only by the
  loopback-guarded seed) before any networked deployment.
  **Residual risk:** anyone with network reach to a DB seeded despite
  the guard (e.g. via `ALLOW_REMOTE_SEED=1`) knows these passwords;
  treat such accounts as compromised from creation and rotate at once.

## Residual gaps / production hardening checklist

- Rotate `JWT_SECRET` (dev default in `app/config.py` is a placeholder; a
  strong secret is auto-generated into git-ignored `services/api/.env` locally);
  pin `CORS_ORIGINS` to explicit HTTPS origins; terminate TLS in front of the
  API and web apps; never expose PostgreSQL port 5433 (dev cluster uses trust
  auth on localhost). See `docs/DEPLOYMENT.md`.
- **Login abuse**: per-account and per-IP token buckets are implemented (above)
  but there is no persistent lockout/CAPTCHA after repeated failures, and
  without `REDIS_URL` counters are per-process. For internet-facing production
  set `REDIS_URL`, keep rate limiting enabled with tightened limits, and add
  an edge WAF/rate limit. Admin accounts should additionally use MFA/reviewed
  access before launch.
- **Uploaded media**: type/size/role checks are enforced, but stored images
  are not re-encoded or virus-scanned; serve `/uploads` from object storage /
  CDN with a separate origin or CSP sandbox before opening uploads at large
  scale.
- **Dashboards**: no `Content-Security-Policy` header is sent yet; add one
  tuned to the Next.js bundle before production.
- **Web tokens**: verified that access + refresh tokens are not persisted in
  web storage (in-memory access token + httpOnly `wasl_refresh` cookie). Keep
  it that way — do not add token persistence or `localStorage` caching of
  authenticated responses.
- **Observability & backups**: set `METRICS_TOKEN`, scrape `/metrics`
  (`infra/prometheus/`), configure `SENTRY_DSN` + `SENTRY_TRACES_SAMPLE_RATE`;
  backup/restore drills and log retention are deployment concerns
  (`docs/DEPLOYMENT.md`).
- Coupon semantics: **resolved** — migration 0003 added enforced
  `first_order_only` and the native `free_shipping` kind; seeded rows
  verified in DB (see `docs/Known_LIMITATIONS.md`).
