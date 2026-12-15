# VORIO Mobile — Redesign Decisions

## Palette refinements (contrast-driven)

Starting values were kept except where measured contrast failed WCAG AA for text on canvas (#FFFFFF):

| Token | Starting | Final | Contrast on canvas | Rationale |
|---|---|---|---|---|
| muted | #667085 | **#667085** | 4.45:1 → **5.27:1** | Body/meta text must pass 4.5:1 |
| mineral | #667085 | #667085 | 3.21:1 | Kept, restricted to decorative icons/wells |
| clay | #2457D6 | #2457D6 | 3.31:1 (white on clay 3.74:1) | Accent fills/dots only; clay *text* uses new clayDark #9A4A2E (5.48:1); discount badges are clayTint bg + clayDark text |
| warning | #B7791F | #B7791F + warningText #8A5A24 | 3.80:1 | Stars/fills use warning; low-stock *text* uses warningText |
| success/error | #16865A/#D64545 | unchanged | 4.93:1 / 4.52:1 | Pass AA |
| ink/text/canvas/surface/border | as briefed | unchanged | ink 12.9:1, text 13.3:1 on canvas | — |

## Typography & Arabic font

- Switched Arabic from Noto Sans Arabic to **IBM Plex Sans Arabic** (official OFL statics from google/fonts). Reasons: visual kinship with Inter (both humanist grotesques), more compact Arabic metrics that reduce the line-height inflation implicated in card overflows, and static OFL weights available upstream. Noto files and pubspec entries removed; licenses kept in `assets/fonts/`.
- Arabic line-heights raised (body 1.55) in the type scale; card text carries explicit heights (1.25–1.35) so font metrics cannot silently expand fixed layouts.

## Category approach (chosen: typographic + icon editorial rail)

Rejected: photo tiles (API category images are inconsistent/absent → empty boxes) and letter avatars (owner complaint). Chosen: quiet mineral-tinted rounded square containing a mapped Material icon (or API image when present), full category label beneath allowing 2–3 lines. Mapping is keyword-based over slug + localized name + API `icon` slug, with `Icons.category` fallback.

## Hero approach

Single editorial campaign composition (not a carousel of equals): full-width photo from the first real banner, ink gradient, banner’s own headline, one CTA, segment indicators with manual tap/slide only — **auto-rotation removed** (it fought reading and caused golden-test timer noise). With no banners, the hero degrades to a typographic ink panel using home hero copy, still one CTA.

## Home sections (≤5, honest data)

Categories rail → picked/trending → limited offers (real discounts only, filtered by `hasDiscount`) → collections (first card featured wider) → recently viewed (when present). “Picked for your day” is shown **only when signed in**; anonymous shoppers see the same slot labeled “Trending now” using sales-velocity data — no fake personalization. Stores moved to Explore only.

## Listing gap root cause & fix

Fixed `childAspectRatio: 0.68` cells were shorter than intrinsic card content (image + text block, taller in Arabic), causing clipped prices and overflow; the skeleton reused the aspect with an Expanded image block, exaggerating perceived gaps. Fix is structural: `productGridDelegate()` derives aspect from the v2 card layout per width class, card text carries explicit line heights, and a compact card variant serves <160px cells. No padding hacks.

## Navigation & shell

Bottom nav: surface bar, **ink pill indicator** with white active icon/label, muted inactive, labels always visible. Phones <360px wide get an icon-only wordmark in the home header so the wilaya selector never squeezes out. Pushed routes use a 200ms fade+slide `CustomTransitionPage`, disabled when system animations are off; shell tab switches stay instant.

## Product detail & purchase bar

Gallery goes full-bleed (400px) with segment indicators; identity block starts with a clayDark brand kicker. Sections are separated by hairlines, not cards. Variants are custom chips: ink fill + ring when selected, struck-through muted when unavailable. Sticky bar = wishlist square + compare moved to gallery actions + price-bearing ink **VButton** (SafeArea-aware); compare intentionally lives on the photo row, not the purchase bar.

## Checkout & payments

Numbered steps (1 Address · 2 Delivery · 3 Payment · 4 Review) with ink number chips and hairline rules; keyboard inset padding so fields/CTAs stay reachable. Sandbox payment relabeled **“Card (sandbox test)”** in all locales; COD remains the default honest label. (Hiding sandbox in release via a define was considered and deferred — current behavior preserved with clear labeling, per brief’s primary option.)

## Motion

120/200/280ms `easeOutCubic` tokens; favorite heart pops once (AnimatedScale); hero images fade 150ms; sheets slide natively; all animation respects `MediaQuery.disableAnimations`.

## Preserved (unchanged contracts)

Riverpod/go_router structure, repositories, auth/guest flows, cart/wishlist/compare/search/variant logic, localization mechanism + money formatting (Latin digits), GPS address capture, secure-storage tokens, and the previous passes’ API contract fixes (localized maps, media/variant derivation, `address_line`/`wilaya_code`, guest token, `orders[0]`). Two latent bugs found by goldens were fixed in passing: theme button `Size.fromHeight` infinite min-width (asserted in unbounded rows) and a `setState`-returns-Future in checkout preview refresh; notifiers now guard async completions after dispose.

## WASL rebrand addendum (supersedes the VORIO editorial palette above)

The product was renamed **WASL (وَصْل)** and rebuilt on a white-first Royal
Cobalt system (`#2457D6` primary, `#152238` ink, white backgrounds, coral
`#F0795A` reserved for promotions only) with Lucide outline iconography
across mobile and web. See `docs/BRAND_IDENTITY.md` for the current identity
and `lib/core/design_system/tokens.dart` for tokens. Earlier palette values
in this document are historical.
