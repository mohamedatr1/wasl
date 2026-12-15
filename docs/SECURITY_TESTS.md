# VORIO — Security Tests

## What exists

Backend test suite (backend lane): `services/api/tests/` —
`test_auth.py`, `test_catalog.py`, `test_cart_checkout.py`,
`test_orders_reviews.py`, `test_rbac_misc_admin.py`, with
`tests/conftest.py` fixtures. Run (from `services/api`, using its venv,
against a **test** database — check `conftest.py` for its DB strategy
before running):

```powershell
cd services\api
.venv\Scripts\python.exe -m pytest
```

This lane did **not** re-run the backend suite (it is not the backend
owner); results must be reported by whoever runs it. Do not cite a pass
that nobody observed.

## Security-relevant coverage to verify there / add

Identity & access:

- [ ] Register → login → `/me`; wrong password rejected; argon2 hashes
      never returned by any serializer.
- [ ] Refresh rotation: old refresh token rejected after use; logout
      revokes; expired access token rejected.
- [ ] Password-reset token single-use + expiry; reset request does not
      reveal whether the email exists.
- [ ] Customer receives 401/403 on `/api/v1/seller/*` and
      `/api/v1/admin/*`; seller A cannot patch seller B's product/order;
      customer cannot read another customer's order/address/cart.

Commerce integrity:

- [ ] Checkout with negative/zero quantities, wrong variant-product
      pairing, and insufficient stock is rejected atomically.
- [ ] Coupon below min-order, expired, exhausted, wrong-seller → rejected;
      percent cap respected; discount never exceeds subtotal.
- [ ] Idempotency: same key replayed → one order, stock decremented once.
- [ ] Order status machine: illegal transitions (e.g. delivered →
      confirmed) rejected; cancel restores stock exactly once.
- [ ] Review only on own purchased item; duplicate review per order item
      rejected; rating outside 1–5 rejected (DB check as backstop).

Seed-tooling safety (this lane — **executed**, see `docs/TESTING.md`):

- [x] `reset_demo.py` without `--confirm-dev-reset` → argparse refusal.
- [x] `reset_demo.py` with `APP_ENV=production` → refusal, nothing deleted.
- [x] `reset_demo.py --dry-run` on the shared dev DB → counts only.
- [x] Full seed→reset cycle on a scratch DB → all demo tables empty.
- [x] Demo passwords verify against seeded argon2 hashes (customer/
      seller/admin/super_admin) via the backend's own `verify_password`.
- [x] `seed_demo.py` re-run is a no-op (created {}, updated {}).

Manual checks worth doing before any production launch:

- [ ] `JWT_SECRET` rotated; default dev secret absent from the environment.
- [ ] `CORS_ORIGINS` explicit; credentials + wildcard not combined.
- [ ] Login/reset rate-limiting present at API or edge.
- [ ] Error responses contain no stack traces/SQL in production mode.
- [ ] PostgreSQL port 5433 bound to localhost only (dev trust auth).
