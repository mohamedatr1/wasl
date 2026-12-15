# VORIO — Known Limitations (honest list)

Things the demo does **not** do, approximations made to fit the backend
schema, and edges to know before building on this seed.

## Coupon semantics — RESOLVED (backend migration 0003, verified in DB)

Resolved by the backend hardening migration `0003_hardening` and the seed
update that followed; verified by querying the shared `vorio` DB after
`alembic upgrade head` + reseed (alembic_version = 0003):

- **`FREESHIP` is true free shipping.** `kind='free_shipping'`
  (discount_type remains the required `fixed` placeholder), min-order
  5 000 DZD. Backend `coupon_discount()` returns the total delivery fees
  for this kind. The seed maps adaptively: it inspects the live check
  constraints and only falls back to the legacy fixed 600 DZD credit if
  run against a pre-0003 database.
- **`WELCOME10` first-order restriction is enforced.** Column
  `first_order_only=true` exists (seeded `t` in DB) and the backend
  coupon validator rejects it for non-first orders. `max_uses=500`
  still applies as a global cap.
- **`SUMMER15` window corrected** to the 2026 season:
  2026-06-01 → 2026-08-31 (15%, cap 5 000 DZD, min-order 10 000 DZD).
  Note it is therefore *inactive after 2026-08-31* — it will reject
  checkouts outside that window by design.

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
- Media URLs are relative (`/assets/demo-images/...`). The backend now
  serves the repo `assets/` directory itself (see `DEMO_ASSETS_DIR` /
  `PUBLIC_BASE_URL` in `services/api/.env.example`); when running without
  the API static mount, serve the same path from any static host.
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

## Demo credentials & seed guard (C-4)

- Demo passwords (`Customer123!`, `Seller123!`, `Admin123!`, `Super123!`)
  are published in `README.md`/`docs/DEMO_GUIDE.md` and unchanged by
  design (local smoke/docs/tests depend on them). The seed/reset scripts
  now enforce a loopback-only guard (resolved env not production,
  resolvable `DATABASE_URL`, loopback host unless `ALLOW_REMOTE_SEED=1`),
  but the guard is a safety rail, not a credential control: **any account
  created by seeding — including `super_admin`, auto-created only on the
  loopback-guarded seed — must be rotated or disabled before the database
  is reachable from any network.** Seeding a networked DB with
  `ALLOW_REMOTE_SEED=1` means those published passwords are live
  credentials until rotated.
- `--dry-run` seeding is allowed anywhere (no writes); `reset_demo.py`
  keeps its production-hint refusal even when `ALLOW_REMOTE_SEED=1`.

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
