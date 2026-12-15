# VORIO — Product Requirements

## Product summary

A multi-vendor marketplace for Algeria (DZD, cash on delivery first),
localised in English, French and Arabic, with delivery to all 58 wilayas.

## Actors

| Actor | Capabilities |
|---|---|
| Customer (guest or registered) | Browse/search, filter by category/brand/price/wilaya, product pages with variants + reviews, wishlist, cart, checkout (COD/sandbox), order tracking, returns |
| Seller | Store profile, product/variant/media CRUD, order fulfilment status, analytics summary, payouts view |
| Admin | User/seller/product/category/banner/collection/promotion management, moderation (approve/suspend), audit logs, analytics |
| Super admin | Admin capabilities (role exists in the schema; seeded demo account included) |

## Catalogue requirements (and demo coverage)

- 12 top-level categories, each with subcategories: Smartphones &
  Electronics, Computers, Fashion, Shoes & Bags, Home & Furniture,
  Kitchen, Beauty, Sports, Books, Toys, Automotive, Lifestyle.
  *Demo seed: 12 categories, 48 subcategories, 11 products each = 132.*
- Every product: brand, seller/store, condition, status
  (draft/published/moderation/suspended), category-specific attributes,
  variants (price, compare-at price, stock, attributes such as
  size/storage/colour), localised title + description (en/fr/ar),
  photography. *All present in the demo seed; statuses: 127 published,
  3 moderation, 2 draft.*
- Merchandising: featured products, collections (Back to School, Home
  Essentials, New Arrivals, Everyday Tech, Fitness Picks, Gift Ideas,
  Best Value), home banners with schedule windows.
- Discovery: categories, brands, stores, search suggestions/popular,
  price alerts, stock alerts, product comparison (API exists; the demo
  seed does not pre-create alerts/comparisons).

## Commerce requirements

- Cart with coupon application; per-seller order split at checkout;
  address snapshots; wilaya-based delivery fees (standard/express/free
  pickup); COD by default.
- Coupons: percent (with bps + cap) and fixed, min-order thresholds,
  usage limits, validity windows, optional seller scoping.
  *Demo: WELCOME10 (first-order-only, enforced), FREESHIP (true
  free-shipping kind), SUMMER15 (2026-06-01→2026-08-31) — migration 0003,
  verified in DB; see `docs/Known_LIMITATIONS.md`.*
- Orders: `pending_payment → confirmed → processing → shipped →
  delivered`, plus `cancelled`/`returned`; shipments with carrier,
  tracking code and status events; returns workflow.
- Reviews only on purchased items (unique per order item in this schema),
  helpful votes and reports.

## Localisation & money requirements

- UI and catalogue content in en/fr/ar; JSON locale maps on catalogue
  entities; Arabic is RTL in clients.
- All money integer **minor units (centimes)**; DZD formatting in clients.
- Algerian geography: 58 wilayas with codes 01–58, communes, per-wilaya
  delivery fees and estimates (`scripts/data/algeria_locations.json`).

## Non-functional requirements (targets, not measured claims)

- Catalogue pages must be usable on mid-range Android over 4G: thumbnails
  ≤600w (demo thumbs average ~40 KB), detail ≤1200w (~160 KB).
- Passwords argon2-hashed; refresh tokens hashed at rest; role checks on
  seller/admin routes; audit log on admin mutations.
- Demo/seed tooling must never run against production (guarded; see
  `docs/SECURITY.md`).

## Explicitly out of scope for the demo seed

Real payments, SMS/email delivery, carrier integrations, seller
self-signup approval flow data, payouts/refunds history, and production
image hosting/CDN configuration.
