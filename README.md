# VORIO — Multi-vendor Marketplace (Algeria, DZD)

*Good finds. Better everyday.*

VORIO is a premium multi-vendor shopping experience for Algeria: customers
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
| Customer | `customer@vorio.dz` | `Customer123!` |
| Seller | `seller@vorio.dz` | `Seller123!` |
| Admin | `admin@vorio.dz` | `Admin123!` |
| Super admin | `super_admin@vorio.dz` | `Super123!` — local dev only; auto-created only on loopback-guarded seed |

Full guide: `docs/DEMO_GUIDE.md`.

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
