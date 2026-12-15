# WASL — Brand Identity

WASL (وَصْل — "connection") is the marketplace name across the mobile app,
seller/admin dashboards, and API platform settings. Tagline: **Connect ·
Discover · Shop** (AR display name: وَصْل).

> This document supersedes the previous VORIO identity (warm canvas / forest
> green / terracotta). The rename was applied to the Flutter app (package
> `wasl_marketplace`, application id `com.wasl.marketplace`), the Next.js
> dashboards, backend platform settings, demo accounts (`@wasl.dz`), and
> launcher icons. Internal-only identifiers that are not brand-facing
> (database name `vorio`, DB user `vorio`) were intentionally left unchanged.

## Symbol

A geometric **W** built from a single ribbon path (two overlapping chevrons):
Royal Cobalt on light surfaces, white on cobalt/midnight surfaces. It renders
through `CustomPaint` in Flutter (`_WMarkPainter`), inline SVG in the web
dashboards, and generated PNG launcher icons (cobalt rounded square, white W).

## Wordmark

- Latin: **WASL** — extrabold, slight positive tracking, Midnight Ink
  (`#152238`), or white on dark surfaces.
- Arabic: **وَصْل** in IBM Plex Sans Arabic extrabold-equivalent weight,
  tracking 0 (Arabic must never be letter-spaced).
- Symbol + wordmark lockup is used in app headers, login, splash, and
  dashboard sidebar/login.

## Palette (tokens are the source of truth)

| Token | Value | Role |
|---|---|---|
| Primary (Royal Cobalt) | `#2457D6` | Primary actions, active states, links |
| Primary Hover/Pressed | `#1D48B5` | Pressed/hover |
| Primary Light | `#EEF3FF` | Selected chips, active nav pill, tints |
| Midnight Ink | `#152238` | Headings, wordmark, important text |
| Background | `#FFFFFF` | Main background (white-first) |
| Secondary Background | `#F6F8FB` | Secondary regions, image placeholders |
| Subtle Surface | `#F1F4F8` | Quiet fills |
| Text Primary | `#101828` | Body text |
| Text Secondary | `#667085` | Supporting text (muted) |
| Text Tertiary | `#98A2B3` | Hints, placeholders, meta |
| Border | `#E6EAF0` | Default borders |
| Strong Border | `#D5DCE6` | Emphasized borders |
| Divider | `#EDF0F4` | Hairlines |
| Coral | `#F0795A` | Promotions/discounts ONLY |
| Coral Light | `#FFF1EB` | Promotion tints |
| Success | `#16865A` on `#EAF7F0` | Genuine success states only |
| Warning | `#B7791F` on `#FFF6E5` | Warnings (text uses darker `#8A5A12`) |
| Error | `#D64545` on `#FFF0F0` | Errors |

Coral is never a primary button color; cobalt is the primary action color.
Green appears only for genuine success semantics.

## Typography

- Latin: **Inter** (bundled OFL statics: Regular/Medium/SemiBold/Bold/ExtraBold)
- Arabic: **IBM Plex Sans Arabic** (bundled OFL statics), line-height ≥1.5
- Scale: display 30, page title 24, section 20, product name 15, body 14–16,
  metadata 12–12.5, labels 11–12. Prices emphasized (17px extrabold ink) but
  subordinate to the product name.

## Iconography

One family everywhere: **Lucide** outline icons (`lucide_icons_flutter` on
mobile, `lucide-react` on web dashboards), consistent ~2px stroke language.
Navigation 22–24px, actions 20–22px, categories 22–28px, small context 16–18px.
Rating stars are the one deliberate exception (filled Material stars, because
ratings are a filled-star convention).

## Voice

Calm, commercial, specific. Prices in DZD with grouped digits, honest
availability/discount/delivery copy in EN/FR/AR. No fake urgency, no
invented claims — promotional surfaces always bind to real campaigns.
