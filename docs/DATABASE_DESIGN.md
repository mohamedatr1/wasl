# VORIO — Database Design

Engine: **PostgreSQL 16** (dev cluster `F:\market-app\.pgdata`, port 5433,
database `vorio`, user `vorio`). ORM: SQLAlchemy 2.0 via the backend lane
(`services/api/app/models.py`, declarative `Base` in `app/database.py`).
Migrations: Alembic (`services/api/alembic/`, revision `0001_initial`).
Money: `*_minor` integer columns = centimes (100 = 1.00 DZD).

## Tables (as implemented by the backend)

| Area | Tables | Key points |
|---|---|---|
| Identity | `users`, `refresh_sessions`, `password_reset_tokens` | `users.role ∈ customer/seller/admin/super_admin`; unique email/phone |
| Addresses | `addresses` | `wilaya` (name) + `wilaya_code`, `is_default` |
| Sellers | `seller_profiles` | unique `slug`, `status ∈ pending/approved/suspended`, `commission_bps`, JSON `description` |
| Catalogue | `categories` (self-FK `parent_id`), `brands`, `products`, `product_variants`, `product_media`, `inventory_movements` | See below |
| Commerce | `carts`, `cart_items`, `coupons`, `delivery_zones`, `orders`, `order_items`, `shipments`, `shipment_events`, `payments`, `refunds`, `return_requests` | Snapshots on orders |
| Engagement | `wishlist_items`, `reviews`, `review_helpful`, `review_reports`, `notifications`, `notification_preferences`, `price_alerts`, `stock_alerts` | Review unique per `order_item_id` |
| Merchandising | `banners`, `collections`, `collection_items` | JSON titles; scheduled banners |
| Platform | `payouts`, `audit_logs`, `idempotency_keys` | Audit + exactly-once checkout support |

Catalogue specifics:

- `products.title` / `description` / `attributes` are JSON locale maps
  (`{en, fr, ar}`); `slug` and `sku` unique; status/condition checked;
  `rating_sum`/`rating_count`/`sales_count` denormalised counters.
- `product_variants` owns commerce truth: `price_minor`,
  `compare_at_minor`, `stock_quantity`, JSON `attributes`, one default.
- `product_media`: ordered `url`/`alt_text`/`media_type` per product
  (no variant media, no primary flag in this schema).
- `coupons`: `kind ∈ coupon/promotion`, `discount_type ∈ percent/fixed`,
  `discount_bps` + `max_discount_minor` **or** `discount_amount_minor`,
  `min_order_minor`, `max_uses`/`used_count`, validity window, optional
  `seller_id` scope.
- `delivery_zones`: unique `wilaya_code`, `fee_minor`,
  `express_fee_minor`, `estimated_days`.

## How the demo seed maps onto this schema

Seed source of truth: `scripts/data/catalog.json` (132 products, 295
variants) + `scripts/data/algeria_locations.json` (58 wilayas).
Natural keys for idempotent upserts: user email, seller/category/brand/
product/collection slug, variant SKU, coupon code, order number,
collection+product, banner link+sort, address user+label.

Demo dataset seeded (verified counts in `docs/TESTING.md`): 17 users
(5 customers + 10 sellers + admin + super_admin), 7 addresses, 10 seller
profiles, 60 categories (12 top + 48 sub), 34 brands, 132 products,
295 variants, 132 media rows, 303 inventory movements (295 initial +
8 order decrements), 3 coupons, 58 delivery zones, 4 banners,
7 collections / 139 items, 5 wishlist items, 5 notification
preferences, 7 orders, 9 order items, 5 shipments, 16 shipment events,
2 reviews, 2 helpful votes, 4 notifications, 1 audit row.

## Backend diffs vs. the original seed contract (adapted, not defects)

The seed was first specified against a sketched contract; the backend
lane's actual models differ in naming/semantics. The seed follows the
**actual** models:

| Contract sketch | Actual backend | Seed behaviour |
|---|---|---|
| `User.name` | `full_name` | maps to `full_name` |
| `Category.name_i18n`, `icon` | `names` JSON, `image_url` | icon name kept in catalogue JSON only; `image_url` null |
| `Product.title_i18n/description_i18n` | `title`/`description` JSON | same maps, actual column names |
| `ProductVariant.stock` | `stock_quantity` | actual column |
| `ProductMedia.variant_id/is_primary` | absent | one primary-by-order media per product (`sort_order=0`) |
| `Coupon(kind=free_shipping, value…)` | `kind ∈ coupon/promotion/free_shipping` (migration 0003), `discount_type ∈ percent/fixed` | `FREESHIP` seeded natively as `kind='free_shipping'` (seed inspects constraints; legacy fixed-credit fallback only on pre-0003 DBs) |
| `Coupon.first_order_only` | `first_order_only` Boolean (migration 0003), enforced by validator | `WELCOME10` seeded `first_order_only=true`; verified in DB |
| `Banner.placement` | absent | placement encoded in `link_url` query (`?placement=home_hero`) |
| `CollectionProduct` | `CollectionItem` | actual model |
| `SellerProfile.is_verified/is_suspended` | `status`, no verified flag | `status="approved"` for all demo sellers; `logo_url` null |

## Integrity notes

- Check constraints enforce roles, statuses, payment/order enums,
  non-negative prices/stock, rating 1–5.
- Orders snapshot title/variant/price/address at purchase time; the seed
  follows the same rule for its sample orders.
- `reset_demo.py` deletes children-before-parents (e.g. audit logs before
  users, subcategories before top categories) — verified on a scratch DB.
