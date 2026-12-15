# Tech Stack – Acoustic Spot Finder (v1)

Companion to [PRD.md](PRD.md), [ARCHITECTURE.md](ARCHITECTURE.md) and [AESTHETIC.md](AESTHETIC.md).

## 1. Principles
- **Offline-first, zero backend.** Everything runs on the device. The only network traffic is OpenStreetMap tile fetching, which is cached.
- **Android first.** v1 is built for Android, and the non-ARCore feature set has been manually verified on Android. iOS code stays buildable but is untested. ARCore capture still requires validation on ARCore-capable hardware.
- **Open and permissive.** Every dependency and asset must be free to redistribute under Apache-2.0. No accounts or paid services.
- **Packages are libraries, not services.** "Third party" below means open-source packages from pub.dev that are compiled into the app. They need no sign-up or server.

## 2. Stack Overview

```mermaid
flowchart TB
    subgraph App["Flutter app (Dart)"]
        UI["UI: Material 3 + custom Obsidian Aero theme"]
        STATE["State: flutter_riverpod"]
        NAV["Navigation: go_router"]
        DATA["Persistence: drift (SQLite) + path_provider"]
        MAP["Map: flutter_map + latlong2 + tile cache"]
        SENS["Sensors: audio_streamer PCM, geolocator, sensors_plus, battery_plus"]
        VIEW["3D viewer: webview_flutter + bundled three.js"]
        CAM["Photos: image_picker"]
    end
    subgraph Native["Android native (Kotlin)"]
        AR["ARCore session via MethodChannel / EventChannel"]
        GLB["Point cloud to .glb exporter"]
    end
    subgraph Ext["External"]
        OSM["OpenStreetMap tile servers"]
    end
    UI --> STATE --> DATA
    UI --> NAV
    STATE --> SENS
    STATE --> MAP
    STATE --> VIEW
    STATE --> CAM
    STATE <-->|"platform channels"| AR --> GLB
    MAP -->|"HTTPS tiles, cached"| OSM
```

## 3. Dependencies

Exact versions are pinned by `mobile/pubspec.lock`. Use the latest versions compatible with the installed Flutter SDK when adding a package, and record any version-specific quirk in the project learnings.

| Concern | Package / tool | Why |
| :--- | :--- | :--- |
| Language / SDK | Dart (`^3.14.0`), Flutter stable (3.50.x installed) | Existing project baseline |
| UI toolkit | `material_ui` (Material 3 widgets, import `package:material_ui/material_ui.dart`) with a fully custom `ThemeData` | The official Flutter package that replaces the deprecated `flutter/material.dart`; design is custom, see AESTHETIC.md |
| State management | `flutter_riverpod` | Compile-safe, testable, no `BuildContext` dependency for sensor streams |
| Navigation | `go_router` | Declarative routes, deep links to a spot |
| Database | `drift`, `sqlite3_flutter_libs`, dev: `drift_dev`, `build_runner` | Typed, queryable local SQLite with migrations |
| File storage | `path_provider` | App directory for photos and `.glb` files |
| Settings persistence | `shared_preferences` | Calibration, visualizer mode, storage threshold and map palette settings |
| Map | `flutter_map`, `latlong2` | OpenStreetMap rendering without an API key |
| Tile caching | `flutter_map_cache` + `dio_cache_interceptor_file_store` (or equivalent) | FR-1.4 offline reuse of viewed tiles |
| Heatmap | Custom `CustomPainter` layer / `CircleLayer` | Avoids an unmaintained heatmap package, keeps 60 FPS via aggregation |
| Microphone dB / PCM | `audio_streamer` | Raw PCM frames. Each frame is converted in Dart to a noise-meter-compatible dB value, and frames also feed the spectrum FFT; frames stay in memory only |
| FFT | Small radix-2 FFT written in Dart in `sensing/domain` | No extra dependency; 1024-point frames reduced to 24 log-spaced bands |
| Location | `geolocator` | Position, accuracy, foreground service for walk logging |
| Heading / motion | `sensors_plus` | Compass heading for spot anchoring, motion for adaptive sampling |
| Battery | `battery_plus` | Pause polling under 15% |
| Permissions | `permission_handler` | Mic, location, camera, notifications |
| Photos | `image_picker` | Reference photo capture (compressed) |
| Data export | `archive` (MIT), `share_plus` (BSD-3-Clause) | Storage screen "Export data": CSV files (plus optional photos and scans) zipped in an isolate, then handed to the Android share sheet |
| 3D viewer | `webview_flutter` plus the bundled three.js page in `mobile/assets/viewer/viewer.html` | Renders a local `.glb` offline with orbit/zoom. Android WebView is the embedded browser engine inside the app, not a remote web service. `flutter_3d_controller` was rejected because it broke Android builds |
| 3D capture | Kotlin + ARCore SDK (`com.google.ar:core`) via `MethodChannel` / `EventChannel` | No Flutter package does what the PRD needs |
| Walk notification | Kotlin foreground service + `androidx.core` `NotificationCompat` with custom `RemoteViews`, via `MethodChannel` / `EventChannel` | Flutter notification packages cannot draw a custom live layout with action keys; a native service also covers the location + microphone foreground-service types |
| Fonts | Inter and JetBrains Mono (SIL OFL) bundled as assets | Offline, no runtime font download |
| Splash and launcher icon | dev: `flutter_native_splash`, `flutter_launcher_icons` (both MIT) | Generate the Android splash (12+ and legacy) and launcher icons from the brand mark at build time |
| Asset processing | Python 3 with OpenCV + Pillow, script in `mobile/tool/asset_pipeline/` | Cuts orb bases, removes baked label text, converts backgrounds to WebP. Run manually; outputs are committed |
| Lints | `flutter_lints` | Already present |
| Tests | `flutter_test`, `drift` in-memory DB, a mocking helper such as `mocktail` | Unit, widget, DB tests |

## 4. 3D Scan Approach (Decision)
A scan runs entirely on the phone. ARCore provides camera pose, tracked feature points and, on supported devices, a depth image. It does not output a ready-made mesh.

- **v1 target:** accumulate a point cloud (feature points and, where available, depth-derived points) with per-point color and the 30-60 s walkthrough path, write it as a glTF/`.glb` (points primitive, optionally a coarse mesh), and store `(x, y, z, dB)` waypoints in the database.
- **Quality expectation:** a recognizable sparse or medium-density point cloud. Photorealistic meshes or Gaussian splats need cloud processing and are out of scope (see FUTURE_FEATURES.md).
- **Hardware validation still open:** capture and `.glb` export are implemented, but they still need to be proven on an ARCore-capable device before the scan pipeline can be considered field-verified.
- **Fallback:** if the phone lacks ARCore or depth support, the 3D button is disabled and the app uses Photo + 2D pin mode.

## 5. Platform Configuration
- **Android package id:** `com.rouxxel.asf` (renamed from the template's `com.example.mobile`).
- **Android permissions:** `RECORD_AUDIO`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `CAMERA`, `INTERNET`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `FOREGROUND_SERVICE_MICROPHONE`, `POST_NOTIFICATIONS` (requested at the first walk START), and `WAKE_LOCK`. The walk notification service is declared with `foregroundServiceType="location|microphone"`.
- **Manifest feature flags:** `com.google.ar.core` set to `optional` so the app installs on non-ARCore phones.
- **OSM tile policy:** set a descriptive `userAgentPackageName`, cache tiles, and do not bulk-prefetch. The default OSM tile server is for light use only.

## 6. Canonical Commands

Asset regeneration (only when source images change): `python tool/asset_pipeline/build_assets.py`, then `dart run flutter_native_splash:create` and `dart run flutter_launcher_icons`.

All commands run from `mobile/`.

| Task | Command |
| :--- | :--- |
| Install dependencies | `flutter pub get` |
| Generate code (drift) | `dart run build_runner build --delete-conflicting-outputs` |
| Static analysis | `flutter analyze` |
| Format | `dart format .` |
| Test, all | `flutter test` |
| Test, one file | `flutter test test/path/to_test.dart` |
| Run on a device | `flutter run` |
| Debug APK | `flutter build apk --debug` |

## 7. Quality Gates
A change is mergeable only when `flutter analyze` reports no issues and `flutter test` passes. Hosted CI exists in `.github/workflows/ci.yml` and runs both commands on pushes to `main` and on pull requests. `flutter build apk --debug` is the local Android build check.

## 8. Licensing and Privacy Constraints
- Repository is intended to be public under Apache-2.0. Every icon, font, texture and image must be original or licensed MIT / Apache-2.0 / OFL / CC0.
- No raw audio is ever stored. Only computed dB metrics are persisted.
- No analytics, ads or network uploads in v1.
