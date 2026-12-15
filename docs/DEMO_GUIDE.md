# VORIO — Demo Guide

Everything below exists in the seeded `vorio` database right now
(verified — see `docs/TESTING.md`). Passwords are **development-only**.

> ## ⚠️ DEMO CREDENTIALS — LOCAL DEVELOPMENT ONLY
>
> The accounts below use **published, weak demo passwords** (`Customer123!`,
> `Seller123!`, `Admin123!`, `Super123!`). They exist only because the local
> dev cluster is loopback-only, and the seed tooling now **refuses to run**
> unless the resolved `APP_ENV` is not production *and* the resolved
> `DATABASE_URL` host is loopback (`localhost`/`127.0.0.1`/`::1`) — or
> `ALLOW_REMOTE_SEED=1` is set explicitly (security fix C-4).
>
> - **Rotate or disable every demo account before any shared/networked
>   deployment.** Never seed a networked or production database with demo
>   credentials; if you must override the loopback guard with
>   `ALLOW_REMOTE_SEED=1`, treat the resulting accounts as compromised
>   from the moment they are created and rotate them immediately.
> - The `super_admin` demo account is auto-created **only** by this
>   loopback-guarded local seed; it must not exist in any deployed system
>   with the demo password.
> - Residual risk is recorded honestly in `docs/SECURITY.md` and
>   `docs/Known_LIMITATIONS.md`.

## Accounts

| Role | Email | Password | Notes |
|---|---|---|---|
| Customer (primary) | `customer@vorio.dz` | `Customer123!` | Amine Benali (fr), Alger + Blida addresses, wishlist, 2 delivered orders, 1 review |
| Customers 2–5 | `customer2@vorio.dz` … `customer5@vorio.dz` | `Customer123!` | Sara (Oran), Yasmine (Constantine, ar), Karim (Sétif), Lina (Annaba + Alger) |
| Seller (primary) | `seller@vorio.dz` | `Seller123!` | DZ Tech Store (Algiers) |
| Sellers 2–10 | `seller2@vorio.dz` … `seller10@vorio.dz` | `Seller123!` | Electro Mega, Style Mode DZ, Casa Home DZ, Nour Beauté, Sport Plus DZ, Librairie Atlas, Auto Parts Pro DZ, Lifestyle Hub DZ, Jouets Magique |
| Admin | `admin@vorio.dz` | `Admin123!` | |
| Super admin | `super_admin@vorio.dz` | `Super123!` | Role `super_admin` — **local dev only; account auto-created only on loopback-guarded seed; rotate/disable before any shared deployment** |

All 17 passwords were verified against the seeded argon2 hashes using the
backend's own `verify_password`.

## Catalogue tour

- **132 products**, 11 in each of the 12 categories (Smartphones &
  Electronics → Lifestyle), 48 subcategories, 295 variants with realistic
  DZD prices/stock, `en/fr/ar` titles and descriptions everywhere.
- Statuses: 127 published, 3 in moderation (dining chairs, family
  cookware pack, kids activity set), 2 drafts (USB-C dock, traveler
  daypack) — use these to exercise moderation/draft flows.
- 10 stores, 34 brands, 7 collections (Back to School 13 items … Gift
  Ideas 17 curated picks), 4 scheduled home banners.
- Photos: real Unsplash photography, detail ≤1200w + thumbs ≤600w;
  licence/attribution per photo in `assets/demo-images/manifest.json`.

## Coupons (try them at checkout)

| Code | Effect in this backend | Conditions |
|---|---|---|
| `WELCOME10` | 10% off, capped at 2 000 DZD | Subtotal ≥ 3 000 DZD. **First order only — enforced** (`first_order_only=true`, migration 0003); global cap 500 uses |
| `FREESHIP` | **Free shipping** (`kind='free_shipping'` — discount equals delivery fees) | Subtotal ≥ 5 000 DZD |
| `SUMMER15` | 15% off, capped at 5 000 DZD | Subtotal ≥ 10 000 DZD, valid 2026-06-01 → 2026-08-31 only (inactive outside that window) |

## Sample orders (`VORDEMO…`)

| Order | Buyer | Contents | State |
|---|---|---|---|
| VORDEMO000001 | Amine | Nova X5 Pro (−WELCOME10) | delivered + 5★ review, tracking `VORDEMO000001TRK` |
| VORDEMO000002 | Sara | 3-seat sofa | shipped/in transit to Oran |
| VORDEMO000003 | Yasmine | Oud perfume 100ml + vitamin-C cream | confirmed |
| VORDEMO000004 | Karim | Yoga mat ×2 + football | processing |
| VORDEMO000005 | Lina | Classics box set | pending payment |
| VORDEMO000006 | Amine | Street Runner sneakers (−FREESHIP, express) | delivered + 4★ review |
| VORDEMO000007 | Sara | Sonaris Buds Air | cancelled (stock untouched) |

Orders carry address/price snapshots; stock was decremented (with
inventory movements) for every non-cancelled order.

## Delivery fees

Seeded per wilaya from `scripts/data/algeria_locations.json`
(Alger/Oran 400 DZD · major north 600 · north 800 · south 1 000–2 000;
express ≈ ×1.8). These are demo tariffs, not carrier prices.

## Re-seeding & resetting

```powershell
# idempotent re-seed (no-op when already seeded)
services\api\.venv\Scripts\python.exe -m scripts.seed_demo
# preview a reset, then actually reset (dev only, flag required)
services\api\.venv\Scripts\python.exe -m scripts.reset_demo --confirm-dev-reset --dry-run
services\api\.venv\Scripts\python.exe -m scripts.reset_demo --confirm-dev-reset
```

After a reset, re-run the seed to restore the demo. The shared dev DB
was deliberately left seeded after this delivery's testing (the real
reset was verified on a scratch database instead).
