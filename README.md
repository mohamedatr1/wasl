# WASL — Multi-vendor Marketplace (Algeria, DZD)

*Good finds. Better everyday.*

WASL is a premium multi-vendor shopping experience for Algeria: customers
browse a trilingual (ar/fr/en) catalogue, sellers list products with
variants, and orders are fulfilled cash-on-delivery across all 58 wilayas.

This repository contains, as of this delivery:

| Area | Where | Notes |
|---|---|---|
| Backend API | `services/api/` (FastAPI, SQLAlchemy, PostgreSQL, Alembic) | Owned by the backend lane; see `docs/API.md` |
| Mobile app | `apps/mobile/` (Flutter) | Owned by the mobile lane |
| Demo catalogue & seed tooling | `scripts/`, `scripts/data/` | This lane (see below) |
| Demo photography | `assets/demo-images/` | Real Unsplash photos, licence manifest included |
| Brand identity | `assets/brand/`, `docs/BRAND_IDENTITY.md` | Logo, icon, tokens |
| Documentation | `docs/` | Architecture, API, security, deployment, demo guide… |

> No Docker anywhere in this project. Local PostgreSQL 16 runs directly on
> the host (cluster `F:\market-app\.pgdata`, port `5433`, database `vorio`).

## Quick start (demo data)

Prerequisites: Python 3.10+, PostgreSQL 16 running with the `vorio`
database, and the backend's virtualenv at `services/api/.venv`
(see `docs/DEPLOYMENT.md` for the full, step-by-step version).

```powershell
# 1. Migrate (from services/api, using its venv)
cd services\api
.venv\Scripts\python.exe -m alembic upgrade head
cd ..\..

# 2. Validate demo assets (no DB needed)
services\api\.venv\Scripts\python.exe scripts\validate_demo_assets.py

# 3. Seed demo data (idempotent — safe to re-run)
services\api\.venv\Scripts\python.exe -m scripts.seed_demo
```

> ⚠️ **Demo credentials are local-development only.** The seed refuses to
> run against production or any non-loopback database (unless
> `ALLOW_REMOTE_SEED=1` is set explicitly). Rotate/disable all demo
> accounts before any shared deployment and never seed a networked DB
> with them — see `docs/DEMO_GUIDE.md` and `docs/SECURITY.md`.
>
> Demo accounts (passwords published here by design for local dev):

| Role | Email | Password |
|---|---|---|
| Customer | `customer@wasl.dz` | `Customer123!` |
| Seller | `seller@wasl.dz` | `Seller123!` |
| Admin | `admin@wasl.dz` | `Admin123!` |
| Super admin | `super_admin@wasl.dz` | `Super123!` — local dev only; auto-created only on loopback-guarded seed |

Full guide: `docs/DEMO_GUIDE.md`.


## Feature set (current)

**Customer (mobile & API)** — trilingual catalogue (en/fr/ar + RTL), hybrid
search with click boost, home rails & personalised recommendations, wishlist,
compare, cart/coupons (`WELCOME10`, `FREESHIP`), GPS/address checkout with
cash-on-delivery across 58 wilayas, order tracking, returns, reviews,
notifications, follows (follow/unfollow stores), coupons hub, reorder,
profile view/edit with avatar/locale, change password, delete account,
help & support, and buyer↔seller messaging with typing/read receipts.

**Seller** — self-service onboarding from the mobile app or web
(`/become-seller` → pending store; admin approval required), product
management with uploadable multi-photo gallery attached to variants
(primary/cover + ordering), inventory movements, variants, promotions,
order status updates, reviews, messages with realtime updates, payout
history and bank/CCP payout details.

**Admin** — dashboards for products moderation, categories, brands,
collections, banners, promotions, orders/refunds/returns, reviews, users,
sellers (approve/suspend), delivery zones/fees, platform settings
(includes recommendation ranking weights), audit log, message moderation
and the payout lifecycle (approve → mark paid with reference → reject).

**Platform** — FastAPI + PostgreSQL 16 + Alembic (through `0009`), image
uploads behind a storage abstraction (`POST /api/v1/uploads/image`, served
from `/uploads`), short-TTL response caching with explicit invalidation
(`X-Cache`), SSE realtime broker, in-process/Redis rate limiting, Prometheus
metrics with latency histograms (`infra/prometheus/`), Sentry hooks,
security headers, hardened auth.

## What's in the demo seed

- **132 products** (11 per category × 12 categories), 295 variants,
  realistic DZD prices, stock, category-specific attributes.
- **10 sellers**, 60 categories/subcategories, 34 brands.
- Localised titles & descriptions in **en/fr/ar** on every product,
  category, collection and banner.
- Collections: Back to School, Home Essentials, New Arrivals, Everyday
  Tech, Fitness Picks, Gift Ideas, Best Value. Four home banners.
- Coupons: `WELCOME10` (10%, first-order-only enforced), `FREESHIP`
  (true free shipping, migration 0003), `SUMMER15` (15%, valid
  2026-06-01 → 2026-08-31).
- 5 demo customers (+ the named accounts above = 17 users), addresses in
  Alger/Oran/Constantine/Sétif/Annaba/Blida, 7 sample orders with
  shipments, tracking events, reviews and notifications.
- Delivery zones for all **58 wilayas** seeded from
  `scripts/data/algeria_locations.json`.
- **132 real photographs** (Unsplash, see `assets/demo-images/manifest.json`
  for the per-photo licence/attribution manifest) in original (~1600w),
  detail (≤1200w) and thumbnail (≤600w) sizes.

## Scripts

| Script | Purpose |
|---|---|
| `scripts/seed_demo.py` | Deterministic, idempotent seed (`--dry-run`, `--skip-orders`) |
| `scripts/reset_demo.py` | Delete demo rows; refuses production, requires `--confirm-dev-reset` |
| `scripts/fetch_demo_images.py` | (Re)download catalogue photos + rebuild the manifest |
| `scripts/validate_demo_assets.py` | Offline validation of catalogue + images (exit 0 = PASS) |
| `scripts/e2e_part6.py` | Live Part 6 probes: uploads, variant media, payouts, SSE realtime, admin authz |
| `scripts/dashboard_smoke.mjs` | Playwright smoke of the seller/admin/customer dashboard journeys |
| `scripts/load_test.py` | Stdlib load baseline (`--requests`, `--concurrency`, `--out`) |
| `scripts/check_flutter_coverage.py` | CI coverage gate for `apps/mobile/coverage/lcov.info` |
| `scripts/cleanup_test_data.py`, `scripts/cleanup_smoke_orders.py` | Remove E2E/smoke artifacts from the dev DB after probes |
| `scripts/security_check.py`, `smoke_e2e.py`, `e2e_verify.py`, `e2e_deep.py` | Live API security/smoke/end-to-end probes |

Commands are run from the repo root, e.g.
`services\api\.venv\Scripts\python.exe -m scripts.seed_demo`.

## Documentation index

- `docs/BRAND_IDENTITY.md` — name, logo/icon, colours, typography, tokens
- `docs/ARCHITECTURE.md` · `docs/PRODUCT_REQUIREMENTS.md` · `docs/DATABASE_DESIGN.md`
- `docs/API.md` · `docs/SECURITY.md` · `docs/THREAT_MODEL.md` · `docs/SECURITY_TESTS.md`
- `docs/PERFORMANCE.md` · `docs/TESTING.md` · `docs/DEPLOYMENT.md`
- `docs/DEMO_GUIDE.md` · `docs/Known_LIMITATIONS.md` — read the limitations before judging the demo

Configuration template: `.env.example`. Money is stored as integer
centimes everywhere (`100 = 1.00 DZD`).

## License

Released under the **MIT License** — see [`LICENSE`](LICENSE). You may reuse,
modify and redistribute the code, including commercially, provided the
copyright and permission notice are kept. Third-party assets (demo photos,
fonts, app-store brand marks) remain under their own licences as noted in
`assets/demo-images/manifest.json`, `assets/fonts/OFL*.txt` and
`docs/Known_LIMITATIONS.md`.
