# VORIO — Customer App (Flutter)

Premium multi-vendor marketplace customer app matching the VORIO showcase:
warm off-white background (`#FAF4EA`), deep forest green primary (`#17493B`),
terracotta accent (`#C9724A`), amber ratings, clean white cards, 2-column
product grid, and a 5-tab bottom navigation (Home / Explore / Saved / Orders /
Account).

## Stack

- Flutter 3.24+ / Dart 3, Material 3
- Riverpod (state), go_router (shell navigation), Dio (network)
- flutter_secure_storage (access/refresh tokens — never in plain prefs)
- shared_preferences (guest wishlist, recently viewed, search history, locale)
- cached_network_image (API-served images with graceful fallback)
- google_fonts (Inter for en/fr, Noto Sans Arabic for ar — runtime fetch
  with system-font fallback when offline; see “Fonts” below)
- Hand-written immutable models (no codegen step needed to build)

## Feature map

| Area | Implementation |
|---|---|
| Onboarding | Splash → 3-page onboarding, language pills (ar/fr/en), guest browse |
| Home | Wilaya selector (Algiers default, all 58), search entry, promo carousel, categories, picked-for-you, trending, limited offers (countdown when `offer_ends_at` present), collections, stores, recently viewed; skeleton/error/retry states |
| Search | Live suggestions (`/search/suggestions`), popular terms, recent history (local), full filter sheet (category/brand/price/rating/in-stock/sort), infinite scroll |
| Catalog | Explore tab (categories, stores, all products), category listing with skeleton/empty/error states |
| Product details | Gallery + dots, badges, variant options (attribute groups or variant chips) driving price/stock/image, quantity, seller card → store page, delivery estimate, specs, reviews (read + write), related products, share, favourite, compare, price/stock alerts, sticky add-to-cart bar |
| Wishlist | Server wishlist when signed in; guest-local wishlist persisted on device and merged into the account on login (best effort per item) |
| Compare | Up to 4 products, server `POST /compare` with local-detail fallback, attribute table including category-specific attributes, add-to-cart |
| Cart | Grouped by seller, quantity updates, remove/clear, coupon (`POST /cart/coupon`), totals always from the backend response |
| Checkout | Saved/inline addresses (wilaya + commune, phone validation), delivery methods from `POST /checkout/preview`, COD or sandbox payment, server-recalculated totals, `POST /checkout` with a per-session `Idempotency-Key`, confirmation screen |
| Orders | List, detail, tracking timeline (`/orders/{id}/tracking` with status fallback), cancel, return request |
| Notifications | List with unread state, tap-to-open product/order deep links, mark read/all, preferences screen (`/notifications/preferences`) |
| Account | Profile, addresses CRUD, alerts list, recently viewed, language/settings, sign out |
| Localization | en / fr / ar with full RTL support for Arabic; locale persisted |
| Security | Bearer tokens in secure storage, single-flight refresh on 401 with one retry, error-envelope mapping, prices/totals never trusted from the client |

Every visible control performs a real API call (or local persistence for
guest features) — there are no placeholder buttons. Money is integer minor
units end-to-end and formatted as e.g. `24,900 DA`.

## API configuration

Base URL defaults to `http://10.0.2.2:8000/api/v1` on Android emulator and
`http://localhost:8000/api/v1` elsewhere. Override with:

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8000/api/v1
```

The client tolerates common backend shape variations (envelope vs raw
payloads, `items`/`data` lists, several price/rating key spellings, cart
grouped by seller or flat, `/cart/items` vs `/cart` fallbacks) so minor
contract additions on the backend do not break the app. Authoritative
numbers always come from the server: `POST /checkout/preview` and the cart
responses drive every total shown.

## Fonts

Inter (en/fr) and Noto Sans Arabic (ar) are loaded at runtime via
`google_fonts` and cached on device after first use. If the device is
offline on first launch, system fonts are used until the fonts download.
To bundle fonts locally instead, drop the TTFs into `assets/fonts/`,
declare them under `flutter: fonts:` in `pubspec.yaml`, and remove the
`google_fonts` calls in `lib/core/theme/app_theme.dart`.

## Getting started

Platform scaffolding (android/ios/web) is generated with the Flutter tool:

```bash
flutter create --platforms=android,ios,web --org com.vorio --project-name marketplace .
```

This yields the Android application id `com.vorio.marketplace`
(organization `com.vorio`, project `marketplace`) — set the launcher label
to **VORIO** in `android/app/src/main/AndroidManifest.xml`.

Then:

```bash
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
```

All caches stay on the F: drive in this workspace
(`PUB_CACHE=F:\market-app\.pub-cache`).

## Layout

```
lib/
  main.dart
  app/          app shell, router wiring, Riverpod providers/notifiers
  core/
    config/     API base URL + wilaya list
    errors/     error-envelope → ApiFailure mapping
    localization/ en/fr/ar strings + delegate (RTL for ar)
    models/     tolerant immutable API models (money always minor units)
    network/    Dio client (auth refresh interceptor) + repositories
    routing/    go_router shell with 5 bottom-nav tabs
    security/   secure-storage token store
    theme/      showcase design tokens (colors, radius, type)
    utils/      money/date formatters, validators
    widgets/    product card, images, skeletons, states, stepper
  features/     onboarding, authentication, home, search, catalog,
                product_details, wishlist, comparison, cart, checkout,
                orders, notifications, account, reviews, seller_stores
```
