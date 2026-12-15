# VORIO — Brand Identity

## 1. Name

**VORIO** — short, light, and pronounceable in Arabic, French and English
(vor-ee-oh / فُوريو / vorio). The initial **V** gives a strong, ownable
monogram; the soft ending keeps it friendly rather than industrial. The
`.dz` domain (`vorio.dz`) anchors it to Algeria and the demo accounts use
the `*@vorio.dz` namespace.

Tagline: **“Good finds. Better everyday.”** — as in the storefront showcase
(`VORIO Premium Shopping App Showcase.png` at the repo root) and the mobile app.

## 2. Logo & icon concept

Assets (concept / demo-ready, vector):

| Asset | Path | Use |
|---|---|---|
| App icon | `assets/brand/vorio-icon.svg` | App icon, favicon source, social avatar |
| Horizontal lockup | `assets/brand/vorio-logo.svg` | Headers, splash, docs |
| Design tokens | `assets/brand/design-tokens.json` | Machine-readable tokens for clients |

The mark is a **double-chevron V** inside a rounded square ("tile"):

- The outer white V is the letterform — open at the top, like a valley /
  a basket / a route pin arriving.
- The inner terracotta chevron is the "second seller" / the spark — VORIO is a
  multi-vendor marketplace, so the mark deliberately reads as *two Vs
  nested*: many sellers, one storefront.
- Rounded corners (56/256 ≈ 22%) match the app's large-radius card system.

Rules:

- Clear space = height of the terracotta chevron on all sides.
- Minimum icon size: 24 px digital (below that use a plain terracotta V).
- Never recolour the tile to a gradient, never add drop shadows, never
  stretch the lockup. On dark backgrounds use the tile version; on forest
  green backgrounds use the white/terracotta V without the tile.
- The SVG wordmark uses the Inter fallback stack (to match the mobile app).
  For production, outline the wordmark paths and ship the outlined asset.

## 3. Colour

| Token | Hex | Role |
|---|---|---|
Canonical palette, per the showcase reference
(`VORIO Premium Shopping App Showcase.png`) and the mobile app tokens:

| Token | Hex | Role |
|---|---|---|
| `vorio-background` | `#FAF4EA` | App background — warm off-white |
| `vorio-primary` | `#17493B` | Primary brand — deep forest green; headers, logo tile |
| `vorio-accent` | `#C9724A` | Accent — terracotta; CTAs' highlight, prices, the inner chevron. Use sparingly |
| `vorio-star` | `#E8A33D` | Star / amber — ratings, highlights |
| `vorio-text` | `#1F2A24` | Primary text — charcoal |
| `vorio-muted` | `#6B7670` | Secondary text — muted |
| `vorio-border` | `#E9E2D6` | Borders / dividers on warm off-white |
| `vorio-surface-product` | `#F3EFE7` | Product surface — cards and product imagery backgrounds |

Deep forest green + terracotta on warm off-white: grounded, premium and
everyday — the palette of the reference storefront, not flag imagery.

## 4. Typography

| Role | Stack | Weights |
|---|---|---|
Typography follows the mobile app: **Inter** for Latin scripts and
**Noto Sans Arabic** for Arabic.

| Role | Stack | Weights |
|---|---|---|
| Display / headings | `Inter, sans-serif` | 700–800 |
| Body / UI | `Inter, sans-serif` | 400–700 |
| Arabic | `'Noto Sans Arabic', Inter, sans-serif` | 400–700 |

Scale (px): caption 12 · body 14 · subtitle 16 · title 20 · headline 28 ·
display 40. Arabic text uses Noto Sans Arabic (matching the mobile app)
and the client must mirror layout for RTL (handled by the client apps,
not by tokens).

## 5. Voice (en / fr / ar)

- Plain, helpful, price-honest: state the wilaya, the fee and the total
  before checkout. Never invent countdowns or fake discounts.
- French is the default commerce language in much of Algeria; Arabic
  compliments it. English is the third, technical locale.
- Money is always shown as **DZD amounts** (e.g. `6 900 DA` / `٦٬٩٠٠ دج`)
  even though storage is integer centimes.

## 6. Motion & shape tokens

Radius: sm 8 · md 12 · lg 16 · xl 24 · pill 999. Spacing: 4/8/16/24/32.
Motion: 150 ms hover, 250 ms page transitions; short and functional only,
and clients should respect reduced-motion preferences.

Full token set: `assets/brand/design-tokens.json`.
