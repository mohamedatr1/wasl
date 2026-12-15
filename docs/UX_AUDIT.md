# VORIO Mobile — UX Audit (Phase 0, pre-redesign)

Method: golden-render harness (`apps/mobile/test/redesign_shots_test.dart`) rendered every key screen at 390×844 in en/ar (+fr home/detail) with fixture repositories backed by real captured API fixtures. BEFORE captures: `apps/mobile/redesign-shots/before/*.png` (28 files). Every capture was viewed. Note: test-environment HTTP is blocked, so API photos render as the app's image fallbacks in all captures (before and after) — layout, type, and component defects are still fully visible. Overflow exceptions during BEFORE capture are themselves audit evidence.

## Screen inventory

| Route / screen | Status | Design + UX problems (evidence) | Dependencies | Redesign req. |
|---|---|---|---|---|
| Splash `/` | Implemented | Centered logo + spinner only; no brand moment; generic | prefs onboarding flag | Editorial lockup splash (ink V + clay chevron), quiet |
| Onboarding `/onboarding` | Implemented | Centered circle icon + centered text (template feel); language pills small in app-bar row; guest action is a faint text button | language + onboardingSeen | Split editorial layout, language first-class rows, prominent guest CTA |
| Auth `/auth` | Implemented | Giant pill segmented control + pill inputs/buttons (endless-pill system); form floats with large empty bottom half; password eye icon misaligned in RTL capture | auth repo | Editorial form: kicker/title, soft-box fields radius 10, keyboard-safe padding |
| Home `/home` | Implemented, defective | **Product cards overflow** (price clipped, hazard stripes in captures) at 390px; category labels truncated to 1 line (“Smartphon…”); split green/cream promo with auto-rotate + blank image half; “Picked for your day” claims personalization for anonymous users; endless sections (picked+trending+limited+collections+stores+recent) with repetitive headers; giant pill search | home API, cart badge, wilaya | Compact ink header, single editorial hero (no auto-rotate), category rail, ≤5 honest sections |
| Search `/search` | Implemented | Popular chips render as blank white pills (label contrast/clipping defect in captures); giant pill field; results header cramped; back/title hierarchy weak | suggestions/popular APIs, history | Soft-box search field, visible chips, clear states |
| Explore `/explore` | Implemented | Category grid + stores + all-products stack is long and undifferentiated; section headers identical weight; search entry is a fake field (tappable, ok) but pill-styled | categories/stores/products | Keep hierarchy but apply new system; category tiles use rail style |
| Category listing `/category/:id`, `/products` | Implemented, defective | **Excessive vertical gap + card overflow**: see root cause below; sort/filter are small outlined pills competing with title; no active-filter chips; filters open dropdown sheet (not grouped checklist) | products API | Title block + count, removable active chips, grouped filter sheet, v2 cards |
| Product detail `/product/:id` | Implemented, defective | **“0.0 (0)” + five outline stars for unrated products**; card-per-block stacking (seller card, delivery card, specs card, reviews cards); giant inset gallery card with huge empty fallback area; variant chips are oversized pills, unavailable state unclear; sticky bar pill button dominates; Arabic price reorders oddly | product/reviews/related APIs | Editorial detail: full-bleed gallery, hairline sections, variant ring/struck states, RatingView, ink purchase bar |
| Wishlist `/saved` | Partial | Cards overflow (footer add-to-cart clipped under card); no availability/price-change context; identical grid to home (noisy) | wishlist repo/alerts | List/grid v2 with availability + alert hints, editorial empty state |
| Compare `/compare` | Implemented | Header scrolls away; product names truncated; values clipped at right edge in captures; “0.0 (0)” ratings; difference highlighting absent | compare API | Sticky synced header, narrow-safe table, difference emphasis |
| Cart `/cart` | Implemented, defective | Quantity stepper + line total + delete squeezed/colliding (overflow stripes in captures); totals block is plain text rows (no distinct summary panel); coupon row weak; seller headers good but dense | cart API | Seller groups, 48dp steppers, distinct summary panel, inline availability warnings |
| Checkout `/checkout` | Implemented | One undifferentiated scroll stack (address→delivery→payment→summary) with no step progression; radio rows cramped; place-order CTA can hide behind keyboard (no view-inset padding); sandbox labeling small | addresses/preview/checkout APIs, GPS | Numbered steps 1–4, keyboard-safe, GPS retained |
| Orders `/orders` | Implemented | Status colors inconsistent (pending_payment amber text-pill low contrast); cards generic | orders API | Semantic status system (see Decisions) |
| Order detail `/order/:id` | Implemented | Timeline inside a card (card-per-block); payment status not shown as chip; action buttons generic outlines | order/tracking APIs | Hairline timeline with semantic colors, payment chip, gated actions restyled |
| Account `/account` | Implemented | Every row is its own bordered card (heavy); subtitles repeat summaries; guest state swaps whole card abruptly | auth/user repos | Grouped list under one surface, quiet rows |
| Addresses `/addresses` | Implemented | Sheet form with pill fields; coordinates plain text line; no hierarchy | addresses API, GPS | System restyle; coords chip |
| Alerts `/alerts` | Partial | Backend has no list endpoint → permanently empty state (honest but dead-end); rows fine | alerts POST APIs | Keep honest empty state, restyle |
| Notifications `/notifications` | Implemented | Unread tint + dot good; otherwise generic cards; prefs are plain switches in a card | notifications APIs | Icon-led rows, styled switches, grouped prefs |
| Recently viewed `/recently-viewed` | Implemented | Plain grid clone of catalog | local prefs | v2 cards via shared grid |
| Store `/store/:slug` | Implemented | Banner/logo treatment inconsistent with cards; generic | store/products APIs | Editorial store header with new image rules |
| Filter sheet | Implemented | Dropdowns (category/brand) are hard to scan; sort is chips inside sheet duplicated by sort button outside | categories/brands APIs | Grouped radio/checkbox lists, sticky apply bar |
| Shell (bottom nav) | Implemented | Active tab is a soft-green blob (low identity); bag icon for Saved? (heart ok); labels always visible ✓; cart badge only on home header | go_router shell | Ink pill indicator segment, white active icon/label |

## Root-cause investigations

### Excessive vertical gap / card overflow in listings (the headline defect)
Root cause is **not** a padding constant. Product grid cells use a fixed `childAspectRatio: 0.68`. The card’s intrinsic content (image 1.3 aspect + name/rating/seller/price block) is taller than that cell at common widths — especially in Arabic, where Noto Sans Arabic’s tall line metrics inflate every text row (no explicit `height` on most card text styles). Result: `RenderFlex` overflow (hazard stripes in captures; clipped prices/wishlist footers in release), and conversely the skeleton grid reuses 0.68 with an `Expanded` image block, producing tall blank skeleton cards that read as “gap”. Fix strategy (not a padding hack): size the **grid aspect from the card’s intrinsic layout** (responsive delegate: image 4/5 + fixed text block), give every card text an explicit line height, and add a compact card variant for narrow cells. Verified by 320px Arabic widget tests + goldens.

### Zero-rating presentation
`RatingStars` always renders five stars and cards/detail print `0.0 (0)` when `ratingCount == 0` — indistinguishable from a real 0★ product. Fix: `RatingView` shows localized “No reviews yet” muted text when count is 0; otherwise star + average + count.

### Truncated names
Category rail labels were `maxLines: 1` in 78px tiles (“Smartphon…”). Product names already 2 lines but with ellipsis inside overflowing cards. Fix: rail items widen, labels allow 2 lines, never single-letter avatars.

### Unused card space / inconsistent images
Cards mix 1.3-aspect photos, cream fallback blocks, seller rows, and compare toggles with no density rhythm; gallery/seller/logo use unrelated radii and fallbacks. Fix: one image container treatment (radius 12, canvas-alt bg, initial-letter fallback), 4/5 image aspect, seller/compare demoted to quiet text actions, stock shown only when low/out.

### Product images (manifest usage)
All product imagery is API-served (`media[].url`, now `.webp`); the app bundles no product photography. Presentation rules only: consistent container, decode-size caps, graceful fallbacks (see DESIGN_SYSTEM).

## Cross-cutting
- **Design language:** the old showcase system (deep-green pills everywhere, card-per-block, soft-green blobs) reads as generic template commerce; hierarchy is flat — every section identical weight.
- **Localization:** Arabic works structurally (RTL captures coherent), but pill buttons + Latin-digit prices reorder awkwardly and Arabic line-height inflates fixed-height layouts (cards, chips).
- **Motion:** almost none (page transitions default; heart toggles instant; promo auto-rotates against user control).
- **Accessibility:** muted text `#667085` on canvas is 4.45:1 (below 4.5:1 for body text); several icon-only targets are visually small despite 48dp hit areas.

## Redesign requirements carried forward
Editorial Commerce identity (ink/canvas/clay), tokenized spacing/type/motion, component library (VButton, VIconButton, VSearchField, RatingView, PriceText, ProductCard v2, editorial SectionHeader, category rail, badges, sheets/dialogs, gallery, states, bottom nav), radical home (single hero, ≤5 honest sections), editorial product/listing/checkout/order screens, GPS + all functionality preserved, golden verification en/ar (+fr home/detail) at 390×844 and 320px overflow tests.
