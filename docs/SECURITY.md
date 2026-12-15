# VORIO — Security

Scope: the backend API (`services/api`), the demo seed tooling
(`scripts/`), and configuration. Client-app specifics belong to the
mobile lane's docs.

## Implemented (backend, as inspected in `services/api/app/`)

- **Password storage**: argon2id via `argon2-cffi` `PasswordHasher`
  (`app/security.py`), with `verify_password`/rehash-check helpers.
- **Sessions**: short-lived JWT access tokens (HS256, `sub`=user id,
  role claim); refresh tokens are random, stored only as SHA-256 hashes
  in `refresh_sessions` with expiry/revocation/replacement chaining.
- **Password reset**: hashed single-use tokens with TTL
  (`password_reset_tokens`).
- **Authorisation**: role checks (`customer/seller/admin/super_admin`)
  on seller/admin routers; ownership checks on seller product/order
  mutations (server-side, per-handler).
- **Input validation**: pydantic schemas + FastAPI validation, structured
  error envelope (`app/errors.py`), SQLAlchemy parameterised queries
  throughout (no string-built SQL in the seed or API paths inspected).
- **Money/stock integrity**: integer minor units; DB check constraints
  (non-negative price/stock, rating 1–5, enum checks); stock decrements
  paired with `InventoryMovement` rows; coupon validation (active,
  window, usage limit, min-order, seller scope) in `app/services.py`;
  checkout idempotency keys.
- **Audit**: `audit_logs` for admin/seed actions; request-id middleware
  + structured JSON request logs in `app/main.py`.
- **CORS**: configurable origins (`CORS_ORIGINS`); wildcard is the dev
  default — **set an explicit allow-list in production**.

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

## Known gaps / production hardening checklist

- Rotate `JWT_SECRET` (dev default in `app/config.py` is a placeholder);
  pin `CORS_ORIGINS`; terminate TLS in front of the API.
- Rate-limit login/registration/password-reset and add lockout policy
  (not observed in the current routers — verify before launch).
- Serve `assets/demo-images/` (or a CDN) with caching headers; treat
  user-uploaded seller media as untrusted (content-type/size validation
  lives in the seller upload path — review before enabling uploads).
- Coupon semantics: **resolved** — migration 0003 added enforced
  `first_order_only` and the native `free_shipping` kind; seeded rows
  verified in DB (see `docs/Known_LIMITATIONS.md`).
- **Web token storage is NOT yet httpOnly cookies.** Inspection of
  `apps/web/lib/api.ts` (2026-12-15) shows access + refresh tokens are
  still kept in `localStorage`, with an in-code TODO to move the refresh
  token to an httpOnly/Secure/SameSite cookie issued by the backend.
  Until that lands, any XSS in the web app can steal long-lived session
  tokens — treat the web client as dev-only and prioritise this fix.
- Backups, log retention and alerting are deployment concerns
  (`docs/DEPLOYMENT.md`).
