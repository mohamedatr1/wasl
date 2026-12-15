# VORIO Mobile — Design System (Editorial Commerce)

Tokens live in `apps/mobile/lib/core/design_system/tokens.dart`; components in `lib/core/design_system/components.dart` and `lib/core/widgets/common_widgets.dart`. The legacy `AppColors` names resolve to the same tokens so functionality is untouched.

## Color tokens (semantic)

| Token | Value | Use |
|---|---|---|
| ink | #182B3A | Primary actions, active nav pill, headings (12.9:1 on canvas) |
| inkDeep | #0F1F2A | Hero gradients |
| canvas | #F4F1E8 | App background |
| surface | #FFFDF8 | Cards, sheets, fields |
| surfaceAlt | #ECE7DA | Image containers, soft search fields |
| mineral | #718B8F | Decorative icons/tints only (3.2:1 — never body text) |
| mineralTint | #E4EBEB | Icon wells, selected chips |
| clay | #C86A4A | Restrained accent: dots, badge fills (large/bold only) |
| clayDark | #9A4A2E | Clay *text* (5.5:1 on canvas) |
| clayTint | #F6E4D8 | Discount badge background |
| text | #20282C | Body text |
| muted | #5B6663 | Secondary text (adjusted from #68716F; 5.27:1 on canvas) |
| border | #DFDBD1 | Hairlines, card borders |
| success | #347454 | Delivered / positive states |
| warning / warningText | #A86D32 / #8A5A24 | Low-stock (text uses warningText ≥4.5:1) |
| error | #B64C46 | Errors, cancelled/returned |

## Spacing / radius / motion

- Spacing scale 4/8/12/16/24/32 (`VSpacing`).
- Radius: cards & images **12**, sheets 20 (top only), buttons/inputs **10** (pills reserved for true chips/badges), chips stadium.
- Elevation: border-first, no shadows except none; sticky bars separated by hairline.
- Motion: 120/200/280ms, `easeOutCubic`; page transitions fade+slide 200ms (skipped when `MediaQuery.disableAnimations`); favorite heart scales once; hero/carousel manual only (no auto-rotate).

## Typography (tokens in `VType`)

Inter (en/fr) + IBM Plex Sans Arabic (ar), bundled OFL statics. Scale: display 28/800, headline 22/700, title 18–19/700, product name 14/600, price 16–24/800, body 14–16 (line-height 1.45 en/fr, **1.55 ar**), meta 12 muted, label 13/600, kicker 11/700 clayDark letterspaced. Arabic numerals/prices keep the existing Latin-digit grouping formatter.

## Components

- **VButton** — primary (ink), secondary (outline), ghost; sizes, leading icon (direction-aware), loading spinner, disabled state.
- **VIconButton** — quiet bordered square (10 radius), optional ink-filled variant; ≥40dp visual, 48dp targets where standalone.
- **VSearchField** — soft-box (surfaceAlt, radius 10), search icon, clear action.
- **PriceText** — ink 800 current price; struck muted compare-at only when genuine; discount only as separate clay-tint badge.
- **RatingView** — count 0 → localized “No reviews yet” muted text (never “0.0” + five empty stars); else stars + average + compact count.
- **ProductCard v2** — 4/5-ish image container (0.85 aspect; 1.05 compact <160px), heart in quiet surface circle (top corner only), clay discount badge (top corner), stock badge only low/out, name 2 lines, RatingView, price block, seller line only when `showSeller` (list contexts), compare as subtle text action *below* the photo (never overlaid).
- **productGridDelegate(context)** — responsive grid aspect derived from card layout (see root-cause note in UX_AUDIT): 0.53 ≥360px, 0.58 <360px; footer variant for wishlist.
- **SectionHeader** — editorial: clayDark letterspaced kicker (optional) + 19px title + trailing action with direction-aware arrow.
- **CategoryRailItem** — chosen category approach: mineral-tinted rounded square with icon/image + full label (2–3 lines, centered), never letter avatars.
- **Badges** — discount (clayTint/clayDark), bestseller (ink/white), low-stock (clayTint/warningText), out-of-stock (ink/white).
- **States** — EmptyState/ErrorState (mineral-tint icon well, ink title, VButton action), skeletons mirroring v2 card geometry.
- **BottomNav** — surface bar, ink pill indicator with white active icon/label, labels always visible, cart badge on header (ink-filled icon button) with clay count badge.
- **Sheets/dialogs/snackbar** — sheets radius 20 top; dialogs radius 12; snackbar ink with white text; filter sheet = grouped radio lists + sticky apply/clear bar.

## Image rules

API-served imagery only (`.webp` URLs from `media[]`). One treatment everywhere: radius 12 container, surfaceAlt background, decode capped by slot (`memCacheWidth`: grid 400, gallery 1080, thumbs 300, banners 600–1080), 150ms fade-in, initial-letter fallback (never a broken-image icon). `CachedNetworkImage` disk cache retained.
