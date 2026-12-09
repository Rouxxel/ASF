# Acoustic Spot Finder mobile app

Acoustic Spot Finder (ASF) is an offline-first Flutter app for finding and revisiting places by how they sound and look. It logs ambient decibel levels with GPS during walks, renders them as an OpenStreetMap heatmap, saves tagged spot pins with optional photos, and can capture short ARCore "3D Spot Bubble" scans on supported Android devices.

The product and design documentation lives in [`../documentation/`](../documentation/PRD.md).

## Status

- v1 implementation is feature-complete in code, with automated analysis, widget/unit tests, and GitHub Actions CI.
- The non-ARCore Android feature set has been manually tested on device.
- ARCore capture remains unverified because the current test device does not support ARCore. Consequently, end-to-end validation with a real ARCore-produced scan is still open.
- iOS is not a v1 verification target.

## Privacy and offline behavior

ASF stores only computed numeric sound levels, never continuous raw audio. There is no backend, account system, analytics pipeline, or upload of user data. The only expected network traffic is OpenStreetMap tile fetching; viewed tiles are cached for offline reuse.

## Requirements

- Flutter 3.50.x stable with Dart 3.14.x
- Android Studio / Android SDK for device builds
- An Android device or emulator for manual verification
- An ARCore-capable Android device only if you need to verify 3D scanning

## Common commands

Run these from this directory:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
flutter build apk --debug
```

After changing Drift tables or database code, regenerate database code:

```bash
dart run build_runner build --delete-conflicting-outputs
```

CI runs `flutter analyze` and `flutter test` on pushes to `main` and pull requests.

## Project structure

- `lib/core/` — theme, routing, database, permissions, paths, and shared services
- `lib/features/sensing/` — microphone levels, calibration, GPS filtering, motion, FFT visualizer data
- `lib/features/walk/` — walk recording lifecycle and the car-radio style walk deck
- `lib/features/map/` — OpenStreetMap display, heatmap/dots/blob layers, and filters
- `lib/features/spots/` — quick pins, tags, photos, and spot detail screens
- `lib/features/scan3d/` — ARCore scan state and platform-channel client
- `lib/features/viewer/` — local `.glb` viewer and waypoint overlay
- `lib/features/storage/` — usage inspection, deletion, and zip/CSV export
- `lib/features/settings/` — calibration, visualizer, storage, and map-color settings
- `android/app/src/main/kotlin/com/rouxxel/asf/ar/` — Kotlin ARCore capture and GLB writer
- `assets/viewer/` — self-contained three.js viewer page
- `test/` — unit, widget, database, and layout tests

## Note about Android WebView

The 3D viewer uses `webview_flutter`, which embeds Android's WebView browser engine inside the app. It is not a separate browser or cloud service: ASF uses it only to run the bundled local three.js page and render local `.glb` scan files offline.
