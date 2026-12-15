# VORIO Mobile — Redesign Verification

## Method (honest limitations)

- **No physical device or emulator was available.** All visual evidence is from golden renders of the real widgets (`apps/mobile/test/redesign_shots_test.dart`) at **390×844 logical px**, with fake repositories backed by captured API fixtures (`test/fixtures/*.json`). Font loading, the image cache (`path_provider` mock), and the 30s cache-cleanup flush are handled inside the harness.
- Test-environment HTTP is blocked, so API photos render as the app's image fallbacks (initial on soft background) in every capture, before and after. Layout/type/component verification is valid; photographic content verification is not possible in this harness.
- Goldens capture the top viewport of each scrolling screen; below-fold content is verified by widget tests (320px Arabic overflow tests) rather than pixels.
- Screenshots inventory: **28 BEFORE** (`redesign-shots/before/`) captured against the pre-redesign code at git `72d9aca`, and **28 AFTER** (`redesign-shots/after/`): 13 screens × en/ar + fr for home and product-detail. Every capture was viewed (via contact sheets plus full-size spot checks of home/detail).
- Locales/viewports: en + ar (RTL) all screens; fr home + product-detail; separate 320px-wide Arabic widget tests for home and product card.

## Exact results

- `flutter analyze` → **No issues found**
- `flutter test` → **76/76 passed**, including:
  - 13 golden tests (compare against `redesign-shots/after/`; regenerate only via `--update-goldens`)
  - RatingView: no-reviews state (en/ar, never “0.0”), reviewed state (avg + compact count)
  - PriceText genuine-discount logic; discount badge hidden when compare-at invalid
  - ProductCard + home at 320px Arabic: zero overflow exceptions
  - CategoryRailItem: full label present, never a letter avatar; slug→icon mapping
  - Checkout payload regression (repository tests: orders[0] envelope, address_line/wilaya_code/lat/lng, numeric variant ids, prefs mapping)
- Debug APK: `flutter build apk --debug --dart-define=API_BASE_URL=http://192.168.100.5:8000/api/v1` → exit 0 →
  - **`F:\market-app\VORIO.apk` — 117,896,841 bytes — 2026-12-15 17:02:55**
  - Verified with `aapt2`: package `com.vorio.marketplace`, permissions INTERNET + ACCESS_FINE_LOCATION + ACCESS_COARSE_LOCATION; APK contains `IBMPlexSansArabic-*.ttf`, `Inter-*.ttf`, `FontManifest.json`.

## Defects found by the harness and fixed in passing

1. Theme button `minimumSize: Size.fromHeight(...)` forced infinite min-width — assertion/crash in unbounded rows (listing sort/filter buttons). Fixed to `Size(0, h)`.
2. Checkout `_refreshPreview` passed a Future-returning closure to `setState` (debug assertion). Fixed.
3. Checkout address bootstrap called `setState` during build. Rebuilt as a one-shot microtask bootstrap.
4. Riverpod notifiers assigned state after async gaps without `mounted` guards (threw after dispose in tests; latent production risk). Guards added across auth/wishlist/compare/cart/locale/wilaya/recent/history init + load paths.
5. Home fallback hero had unbounded height inside `StackFit.expand`. Bounded to the carousel height.

## Not verified

- Real-device rendering, scrolling physics, keyboard behavior on hardware, GPS fix acquisition (permission/flow code-tested only), image decoding of real `.webp` payloads at full size, iOS build/run (impossible on Windows; `ios/` project still generated).

## WASL rebrand addendum (supersedes the VORIO editorial palette above)

The product was renamed **WASL (وَصْل)** and rebuilt on a white-first Royal
Cobalt system (`#2457D6` primary, `#152238` ink, white backgrounds, coral
`#F0795A` reserved for promotions only) with Lucide outline iconography
across mobile and web. See `docs/BRAND_IDENTITY.md` for the current identity
and `lib/core/design_system/tokens.dart` for tokens. Earlier palette values
in this document are historical.
