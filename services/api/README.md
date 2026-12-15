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
- Redis is optional and not required locally; no cache/rate-limit dependency is wired in by default.
