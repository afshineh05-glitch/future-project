# ADR 0023: Keep WearableDebugScreen for v2; no wearable data in Canada v1

Status: Accepted by owner (2026-11-26). Documentation only.

## Current decision

- Keep `lib/screens/wearable_debug_screen.dart` ("Apple Health Test", 316 lines) unchanged.
- Keep it **unreachable** in Canada v1; keep the test in `wearables_hub_ui_test.dart` that
  asserts the Dashboard does not open it.
- Do not delete or reactivate it now.

## Future requirements

- If re-exposed: `kDebugMode` + a dedicated developer menu only; blocked in release and profile
  builds, including direct routes and deep links.
- Canada v1: **no** wearable or HealthKit permission requests; **no** collection, sync or upload
  of wearable health data ([ADR 0006](0006-wearables-feature-flag.md),
  [ADR 0012](0012-canada-v1-mvp-scope.md)).
- Review unused health permissions, entitlements and dependencies before production release.
  Evidence found (2026-11-26, read-only):
  - iOS `com.apple.developer.healthkit` in **both** `ios/Runner/DebugProfile.entitlements` and
    `ios/Runner/Release.entitlements`; `NSHealthShareUsageDescription` and Bluetooth usage keys
    in `ios/Runner/Info.plist`.
  - Android `BLUETOOTH`, `BLUETOOTH_ADMIN`, `BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT` in
    `AndroidManifest.xml`.
  - Packages `health`, `flutter_reactive_ble`, `bluetooth_low_energy` in `pubspec.yaml`.

## V2 roadmap

Apple Health · Apple Watch · Android Health Connect · wearable-based activity and recovery
insights · optional AI Coach integration (separate approval).

All wearable integrations need explicit user consent, age-appropriate safeguards, privacy and
security reviews, and professional safety review. Wearable health data is **never** used for
advertising, affiliate targeting or commercial supplement recommendations
([ADR 0015](0015-advertising-and-commercial-partnerships.md)).
