# VORIO — Known Limitations (honest list)

Things the demo does **not** do, approximations made to fit the backend
schema, and edges to know before building on this seed.

## Coupon semantics

- **`FREESHIP` is not true free shipping.** The backend coupon model only
  supports `percent`/`fixed` discounts (`kind ∈ coupon/promotion`); there
  is no free-shipping type and checkout does not zero the delivery fee
  via coupon. The seed therefore creates `FREESHIP` as a fixed
  **600 DZD** credit promotion with a min-order of 5 000 DZD. It behaves
  like a shipping credit on orders ≥ 5 000 DZD, nothing more.
- **`WELCOME10` first-order intent is not enforced.** No
  `first_order_only` column exists; the intent is recorded in the coupon
  title. Any customer can reuse it until `max_uses` (500) is exhausted.
- **`SUMMER15` is inactive until 2027-05-01** (seasonal window). It exists
  so date-window behaviour can be demoed, but it will reject checkout
  attempts before that date.

## Schema adaptations (backend reality vs. the original sketch)

- `Banner` has no `placement` column: placement is encoded in the seeded
  `link_url` query string (`?placement=home_hero`). Clients that need a
  real placement field must get a migration from the backend lane.
- `Category` has no `icon` column (`image_url` exists and is seeded
  `NULL`); icon names live in `scripts/data/catalog.json` for the client
  to map slug → icon.
- `SellerProfile` has no verified flag or seeded logo: all demo sellers
  are `status="approved"` with `logo_url=NULL` (storefronts should render
  initials/placeholder).
- `ProductMedia` has no variant link or primary flag: the seed stores
  exactly one photo per product at `sort_order=0`.
- `Review.body` is a single plain-text field (no locale map); the two
  seeded reviews are in French to match their buyers' locales.
- One seller's `wilaya` string (`auto-parts-pro`) is `"Bab Ezzouar"`
  (a commune of Alger) inherited from the catalogue draft — cosmetic;
  delivery zones use wilaya codes and are unaffected.

## Media

- Photos are real Unsplash stock (`images.unsplash.com`), licence =
  Unsplash License; the manifest credits by photo ID because Unsplash
  CDN URLs do not carry photographer names. Some photos incidentally show
  third-party brand marks (e.g. a phone's logo) — normal for stock
  photography in a demo catalogue; replace with owned product shots
  before any commercial use.
- After visual QA, several products were **renamed to match their actual
  photo** rather than forcing a mismatched stock image (e.g. the instant
  camera, the console, the battle-ropes set, the driving-experience
  voucher, the 300cc motorcycle). Catalogue copy therefore describes the
  photo truthfully; a couple of remaining listings are lifestyle-style
  shots (wide kitchen/interior scenes) typical of marketplace imagery.
- Media URLs are relative (`/assets/demo-images/...`). The API does not
  serve static files; the client host must mount `assets/demo-images/`.
  Originals (~1600w, 36 MB total) are archival — serve `detail/`/`thumbs/`.
- No screenshots/AI imagery are used anywhere in the catalogue. The only
  other image in the repo root (`VORIO Premium Shopping App Showcase.png`)
  predates this lane and is not referenced by the seed.

## Data realism

- Delivery fees/ETAs in `algeria_locations.json` are demo tariffs
  (400–2 000 DZD by wilaya), not carrier rates. Commune lists cover major
  wilayas in detail and the rest representatively.
- `sales_count` on products is a deterministic pseudo-random demo value
  (hash of slug), clearly not analytics. Ratings are recomputed from the
  two seeded reviews only.
- Demo orders use COD snapshots (`cod_pending`); no `Payment`/`Refund`/
  `Payout` rows are seeded, and cash collection is modelled as offline.
- Prices/stock are plausible DZD values chosen for the demo, not supplier
  quotes; one listing (300cc motorcycle) is a vehicle-scale price inside
  the automotive category to match its photo honestly.

## Tooling

- `reset_demo.py` was verified end-to-end on a **scratch** database and
  the shared `vorio` DB was left seeded; a real reset against a shared
  dev DB that other lanes have written custom orders into will also
  delete rows that reference demo users/products only through the demo
  keys listed in the script (custom FK references from non-demo rows can
  block it — that's intentional safety, surfaced as an FK error).
- `fetch_demo_images.py` depends on Unsplash CDN availability; 12 of the
  originally chosen photo IDs now 404 and were replaced (manifest records
  the final, working set). Re-running upstream changes may require the
  same replace-and-refetch loop.
- Backend `pytest` suite and the Flutter app were **not** re-run by this
  lane; see `docs/TESTING.md` for exactly what was executed.
