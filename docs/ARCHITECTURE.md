# WASL — Architecture

## Overview

WASL is a three-part system (no Docker; everything runs directly on the
host / workers' machines):

```
                 ┌──────────────────────────┐
  Mobile client  │  apps/mobile (Flutter)   │  ar/fr/en, wilaya-aware
  (Flutter)      └───────────┬──────────────┘
                             │ HTTPS/JSON, JWT access + refresh
                             ▼
                 ┌──────────────────────────┐
  API            │  services/api (FastAPI)  │  app.main:app
                 │  routers: auth, catalog, │
                 │  cart_checkout, orders,  │
                 │  seller, admin, misc     │
                 └───────────┬──────────────┘
                             │ SQLAlchemy + psycopg
                             ▼
                 ┌──────────────────────────┐
  Database       │  PostgreSQL 16           │  db `vorio`, port 5433 (dev)
                 │  Alembic migrations      │
                 └──────────────────────────┘

  Demo tooling   scripts/ (seed/reset/fetch/validate) ──► same DB + assets/
  Static media   assets/demo-images/{originals,detail,thumbs}/*.jpg
                 served by the client/host as /assets/demo-images/...
```

## Backend (`services/api`)

- **Entry point**: `app.main:app` (FastAPI). Routers are grouped by
  domain under `app/routers/`; shared logic lives in `app/services.py`
  (order transitions, coupon validation/discount, delivery fees, stock
  restore), errors in `app/errors.py`, config in `app/config.py`
  (pydantic-settings, `.env`).
- **Auth**: argon2 password hashing (`app/security.py`), short-lived JWT
  access tokens + SHA-256-hashed refresh tokens (`RefreshSession`).
- **Money**: integer minor units (centimes) end-to-end. The API contract
  states this in its OpenAPI description; clients format DZD for display.
- **Checkout model**: carts are guest- or user-owned; checkout splits by
  seller into per-seller `Order` rows sharing a `checkout_group_id`,
  each with price/stock/address snapshots so later edits never rewrite
  history. COD is the default payment method; the `sandbox` method is
  clearly flagged and stores no card data.
- **Catalogue**: products carry JSON `title`/`description`/`attributes`
  maps (`{en, fr, ar}`), variants own price + stock, media is ordered
  per product. Collections, banners and promotions are first-class rows.

## Demo data pipeline (`scripts/`)

```
scripts/data/catalog.json ──► scripts/fetch_demo_images.py ──► assets/demo-images/
        │                                                          └─ manifest.json
        └─► scripts/seed_demo.py ──► PostgreSQL (via backend models)
scripts/data/algeria_locations.json ──► DeliveryZone rows + demo addresses
scripts/validate_demo_assets.py ──► offline gate (catalogue + images)
scripts/reset_demo.py ──► deletes only demo-owned rows (dev-guarded)
```

The seed imports the backend's own models/session/hash utility, so demo
rows are indistinguishable in shape from rows created through the API.
It is deterministic (fixed slugs/SKUs/order numbers) and idempotent
(upserts by natural key; passwords and stock initialise only on create).

## Clients

`apps/mobile` is a Flutter app (see `apps/mobile/lib/`): feature folders
for home, catalog, product details, cart, checkout, orders, seller
stores, wishlist, comparison, reviews, notifications, account and auth.
Media URLs seeded by the demo are site-relative
(`/assets/demo-images/detail/<slug>.webp`); the API mounts the repo
`assets/` directory at `/assets` and user uploads (if enabled) at
`/uploads`. Relative URLs are absolutized via `PUBLIC_BASE_URL` (or the
request base URL) in serializers; a production proxy/CDN can front both.

## Cross-cutting concerns

- **Localisation**: `en` fallback with `fr`/`ar` twins stored as JSON maps
  on catalogue entities; user `locale` column drives the client default.
- **Auditability**: `AuditLog` rows for admin/seed actions; inventory
  movements for every stock change; idempotency keys on checkout.
- **Deployment**: single host, no containers — see `docs/DEPLOYMENT.md`.
