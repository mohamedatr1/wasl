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
- Bundled OFL fonts — Inter (en/fr) + Noto Sans Arabic (ar), no runtime fetch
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

Inter (en/fr) and Noto Sans Arabic (ar) are **bundled locally** — there is
no runtime font fetching. The TTFs in `assets/fonts/` are static instances
(Regular/Medium/SemiBold/Bold, plus Inter ExtraBold) generated with
fontTools from the official OFL variable fonts in `github.com/google/fonts`
(`ofl/inter/Inter[opsz,wght].ttf`, `ofl/notosansarabic/NotoSansArabic[wdth,wght].ttf`).
Licenses: `assets/fonts/OFL.txt`, `OFL-Inter.txt`, `OFL-NotoSansArabic.txt`.
Families are declared in `pubspec.yaml` (`Inter`, `NotoSansArabic`) and the
theme uses `fontFamily` + fallback chain per locale.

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

## Android builds & signing

With the workspace SDKs (`F:\market-app\.toolchain\android-sdk`, JDK 21),
each PowerShell session needs:

```powershell
$env:JAVA_HOME='F:\jdk21\jdk-21.0.7+6'
$env:ANDROID_HOME='F:\market-app\.toolchain\android-sdk'
$env:ANDROID_SDK_ROOT=$env:ANDROID_HOME
$env:PUB_CACHE='F:\market-app\.pub-cache'
$env:GRADLE_USER_HOME='F:\market-app\.cache\gradle'
$env:PATH="$env:JAVA_HOME\bin;$env:ANDROID_HOME\cmdline-tools\latest\bin;$env:PATH"
flutter config --android-sdk $env:ANDROID_HOME
flutter build apk --debug --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
# → build\app\outputs\flutter-apk\app-debug.apk
```

Gradle is pinned to 8.7 / AGP 8.5.2 / Kotlin 1.9.24 (JDK 21 compatible);
compileSdk/targetSdk come from Flutter (34). NDK 26.1.10909125 must be
installed in the SDK (`sdkmanager "ndk;26.1.10909125"`, licenses accepted).

**Release signing:** `android/app/build.gradle` reads `android/keystore.properties`
(gitignored) or environment variables `VORIO_KEYSTORE_PATH`,
`VORIO_KEYSTORE_PASSWORD`, `VORIO_KEY_ALIAS`, `VORIO_KEY_PASSWORD`.
No keystore or passwords are committed (`*.jks`/`*.keystore`/`keystore.properties`
are gitignored). With none of them set, release falls back to the debug
signing config so `flutter build apk --release` still produces an APK —
replace it with your own keystore before distributing. One-step release:

```powershell
$env:VORIO_KEYSTORE_PATH='F:\path\vorio-release.jks'
$env:VORIO_KEYSTORE_PASSWORD='…'; $env:VORIO_KEY_ALIAS='…'; $env:VORIO_KEY_PASSWORD='…'
flutter build apk --release --dart-define=API_BASE_URL=https://api.vorio.example/api/v1
```

## iOS note

iOS cannot be built on Windows (requires macOS + Xcode). The generated
`ios/` project is included for completeness and builds on a Mac with
`flutter build ios`.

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
