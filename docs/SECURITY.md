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

- `seed_demo.py` refuses to run when `APP_ENV` is production/prod.
- `reset_demo.py` (a) **requires** `--confirm-dev-reset`, (b) refuses
  when `APP_ENV` is production, (c) refuses when `DATABASE_URL` contains
  production hints and is not localhost. It deletes only demo-owned rows
  (catalogue slugs/SKUs, demo emails, `VORDEMO%` orders, demo coupons/
  banners/collections, seeded delivery zones) — never `DROP`.
- `.env` is git-ignored; `.env.example` contains placeholder secrets only.
- Demo credentials are weak by design for local use and are documented as
  such; they must never be seeded into a shared/production database.

## Known gaps / production hardening checklist

- Rotate `JWT_SECRET` (dev default in `app/config.py` is a placeholder);
  pin `CORS_ORIGINS`; terminate TLS in front of the API.
- Rate-limit login/registration/password-reset and add lockout policy
  (not observed in the current routers — verify before launch).
- Serve `assets/demo-images/` (or a CDN) with caching headers; treat
  user-uploaded seller media as untrusted (content-type/size validation
  lives in the seller upload path — review before enabling uploads).
- Coupon semantics: no free-shipping/first-order enforcement in the
  current model (see `docs/Known_LIMITATIONS.md`).
- Backups, log retention and alerting are deployment concerns
  (`docs/DEPLOYMENT.md`).
