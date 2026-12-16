# WASL — Security Tests

Status verified **2026-12-16** against the current test suite and CI.

## What exists and where it runs

- **Backend pytest suite** — `services/api/tests/` (24 modules, 125 tests,
  87.15% line coverage, coverage gate >= 80%). Run from `services/api` with
  its virtualenv against the test database `vorio_test`:

  ```powershell
  cd services\api
  .venv\Scripts\python.exe -m pytest -q --cov=app --cov-fail-under=80
  ```

  `tests/conftest.py` forces `DATABASE_URL` to the local `vorio_test`
  database and migrates it with Alembic before the run.
- **Live security probe** — `scripts/security_check.py` against a running
  API (`python scripts/security_check.py --base-url http://127.0.0.1:8000`):
  health, unauthenticated admin rejection, customer token blocked from
  admin, evil CORS origin not echoed, security headers (`nosniff` +
  frame-deny), password-reset token never returned by default, SQLi-shaped
  search handled safely, cross-user order IDOR blocked across a full
  checkout flow, owner can read own order, and (with `--prod-base-url`)
  sandbox payments rejected in production mode.
- **Other live E2E probes** — `scripts/smoke_e2e.py`,
  `scripts/e2e_verify.py`, `scripts/e2e_deep.py`, `scripts/e2e_part6.py`,
  and Playwright dashboard smoke `scripts/dashboard_smoke.mjs`. All of them
  run in the GitHub Actions `e2e` job on a freshly seeded Postgres 16
  service (see `.github/workflows/ci.yml`; green on run #15+).
- **Web Playwright smoke** — `apps/web/e2e/smoke.spec.ts`: login page
  rendering/guards; optional authenticated test (set
  `WASL_DEMO_SELLER_PASSWORD`) verifying session survives reload via the
  httpOnly cookie and that `localStorage`/`sessionStorage` stay empty.

## Security-relevant coverage in `services/api/tests/`

Identity & access (**verified in code + tests**):

- [x] Register → login → `/me`; wrong password rejected; duplicate email
      rejected (`test_auth.py`).
- [x] Refresh rotation: a rotated refresh token is rejected and revokes the
      session family; logout revokes refresh (`test_auth.py`);
      cookie-only refresh / logout clears the `wasl_refresh` cookie and a
      missing token is 401 (`test_refresh_cookie.py`).
- [x] Password-change requires the current password, revokes old password
      sessions, and login works with the new password; delete-account
      requires the password and blocks subsequent login
      (`test_social_features.py`).
- [x] Password-reset token single-use + expiry; reset request response never
      exposes a token by default (`test_auth.py`, `scripts/security_check.py`).
- [x] Rate limiting: global per-IP 429 envelope + `Retry-After`; stricter
      auth per-IP and per-account buckets; token-bucket refill and bounded
      memory (`test_rate_limit.py`). Live per-account/per-IP behavior is
      also exercised in the e2e job.
- [x] Customer receives 403 on seller/admin endpoints; seller cannot touch
      another seller's product/order (IDOR); customer cannot read another
      customer's order/cart (`test_rbac_misc_admin.py`,
      `test_dashboard_reconciliation.py`, `test_social_features.py`,
      `scripts/security_check.py`).
- [x] Uploads: unauthenticated 401, role-gated kinds, magic-byte sniffing
      rejects non-images, size/empty checks (`test_part6_features.py`).
- [x] Realtime: SSE rejects missing/invalid tokens; read receipts only for
      thread members (`test_part6_features.py`, `test_social_features.py`).
- [x] Payouts: customers/sellers forbidden from admin payout endpoints;
      payout state machine validates transitions (`test_part6_features.py`).

Commerce integrity (**covered**):

- [x] Checkout rejects negative/zero quantities, wrong variant-product
      pairing, and insufficient stock atomically
      (`test_cart_checkout.py`).
- [x] Coupon below min-order, expired, exhausted, wrong-seller rejected;
      percent cap respected; discount never exceeds subtotal
      (`test_coupon_fixes.py`, `test_critical_fixes.py`).
- [x] Idempotency: same key replayed → one order, stock decremented once
      (`test_cart_checkout.py`).
- [x] Order status machine: illegal transitions (e.g. delivered → shipped)
      rejected; cancel restores stock exactly once (`test_orders_reviews.py`,
      `test_admin_order_actions.py`).
- [x] Review only on own delivered purchase; duplicate review per order item
      rejected; rating outside 1–5 rejected (`test_orders_reviews.py`).

Seed-tooling safety (executed, see `docs/TESTING.md`):

- [x] `reset_demo.py` without `--confirm-dev-reset` → argparse refusal.
- [x] `reset_demo.py` with `APP_ENV=production` → refusal, nothing deleted.
- [x] `reset_demo.py --dry-run` on the shared dev DB → counts only.
- [x] Full seed→reset cycle on a scratch DB → all demo tables empty.
- [x] Demo passwords verify against seeded argon2 hashes (customer/
      seller/admin/super_admin) via the backend's own `verify_password`.
- [x] `seed_demo.py` re-run is a no-op (created {}, updated {}).

## Manual checks before any production launch

- [ ] `JWT_SECRET` rotated; default dev secret absent from the environment;
      `APP_ENV=production` fails closed when the secret is weak/default.
- [ ] `CORS_ORIGINS` explicit HTTPS allow-list; credentials + wildcard never
      combined (the app disables credentials when origins are `*`).
- [x] API-level rate limiting present — global per-IP + stricter per-IP and
      per-account buckets on login/register/password-reset, Redis-backed
      when `REDIS_URL` is set. (Still recommended: edge WAF/rate limits +
      persistent lockout/CAPTCHA; see `docs/SECURITY.md`.)
- [x] Web token storage verified — access token in memory only, refresh token
      in httpOnly `wasl_refresh` cookie (`apps/web/lib/api.ts`,
      `lib/auth.tsx`, `test_refresh_cookie.py`); no tokens in
      `localStorage`/`sessionStorage`.
- [ ] Error responses contain no stack traces/SQL in production mode.
- [ ] PostgreSQL port 5433 bound to localhost only (dev trust auth) and
      password/scram auth for production.
- [ ] Content-Security-Policy added for the dashboards; uploads served from
      a CDN/separate origin after image re-processing if opened broadly.
- [ ] Backups/restore drill re-run on the production host; `/metrics`
      protected with `METRICS_TOKEN`.
