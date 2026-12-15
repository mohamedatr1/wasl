# WASL iOS release checklist

iOS cannot be built on Windows (requires macOS + Xcode). The Flutter project
already contains an `ios/` target scaffolded for WASL. On a Mac:

1. Install stable Flutter (matching the version in `apps/mobile/pubspec.yaml`
   SDK constraint) and run `flutter pub get` in `apps/mobile`.
2. Verify bundle identity: project `ios/Runner.xcodeproj` bundle id should be
   `com.wasl.marketplace` (already renamed from the previous id — confirm in
   Xcode: Runner target → Signing & Capabilities).
3. Location permission string: `ios/Runner/Info.plist` must contain
   `NSLocationWhenInUseUsageDescription` (added with the WASL rename; verify
   it survived). Explain GPS usage for address autofill.
4. Signing: select your Apple Development/Distribution team in Xcode
   (automatic signing) or provide certificates/provisioning profiles.
5. Build with the **real HTTPS API** (no insecure flag — release builds refuse
   plain HTTP by design):

   ```
   flutter build ios --release --dart-define=API_BASE_URL=https://api.wasl.dz/api/v1
   ```

6. Archive/upload via Xcode Organizer or `flutter build ipa`, then complete
   App Store Connect metadata (privacy labels: account data, location
   (approximate, for delivery), purchase history; data types collected match
   `docs/Privacy` content in the app's Legal screen).
7. TestFlight first: GPS permission prompt, RTL Arabic, checkout COD flow,
   push-token registration (FCM/APNs requires a paid Apple Push Notification
   service certificate/key in Firebase — optional; in-app notifications work
   without it).

Android counterpart: signed release artifacts are produced with
`android/keystore.properties` (see gitignored `RELEASE_SIGNING.local.md` at
repo root for the local credentials file location).
