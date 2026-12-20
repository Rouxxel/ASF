<p align="center">
  <img src="mobile/assets/images/asf_init_icon.png" alt="ASF brand mark" width="160">
</p>

# ASF — Acoustic Spot Finder

ASF is an offline-first Android app for finding and revisiting places by how they sound and look. Take a walk and it logs calibrated sound levels with GPS in the background, turns them into a personal OpenStreetMap heatmap, and lets you pin quiet (or lively) spots with tags, notes and photos. On ARCore-capable phones you can also capture a short 3D "Spot Bubble" scan of a place and look around it later. Everything stays on the device.

## Features

- **Passive walk logging.** Records GPS position and calibrated dB readings while you walk, with a rolling Leq/min/max window and an instant NOW level. Walks can be paused and resumed, pause automatically at vehicle speed and when the battery drops below 15%, and readings with poor GPS accuracy are rejected.
- **Walk receiver.** A car-radio style deck with LCD readouts, a live LED visualizer (frequency spectrum or level history) and a rotary knob for microphone calibration.
- **Live walk notification.** While a walk is active, an Android notification shows time, LEQ, NOW and saved/rejected counts, with PAUSE/RESUME and STOP keys. Tapping it opens the walk receiver.
- **Sound map.** OpenStreetMap tiles with a heatmap of your readings (heatmap blobs, reading dots, both, or neither), spot markers, an offline cache of viewed tiles and selectable color palettes, including a colorblind-safe preset and custom colors.
- **Filters.** Maximum dB, time-of-day windows or a custom clock range, date range, months, weekdays/weekends and tags.
- **Quick pins.** Save the current spot with its sound level, a tag, notes and a reference photo, then open it later on the spot detail screen.
- **3D Spot Bubble scans (optional).** On ARCore-capable devices, record a 30–60 second walkthrough that is stored as a local `.glb` point cloud with dB waypoints, and inspect it in an embedded three.js viewer. On other phones the app falls back to photo + 2D pins.
- **Storage management.** See how much space scans, photos, walk data and the tile cache use, delete individual scans or whole categories of data, and export it as CSV files in a zip (optionally limited to the current map filters).
- **Settings.** Storage warning threshold, microphone calibration, visualizer mode, map colors and the open-source licenses.

## How it works

Sound and location are processed on the device. Only the numeric results reach the database, and every screen reads from there.

```mermaid
flowchart LR
    MIC["Microphone PCM frames, memory only"] --> DBW["dB per frame plus calibration, rolling Leq, min, max"]
    GPS["GPS fixes"] --> FF["Fix filter: speed gate, stationary anchor"]
    DBW --> WALK["Walk logging every 3 s: accuracy gate, pauses"]
    FF --> WALK
    DBW --> PIN["Quick pin: tag, notes, photo"]
    GPS -->|"one fix, accuracy gate"| PIN
    DBW --> SCAN["Optional ARCore scan: .glb file and dB waypoints"]
    WALK --> SQL[("SQLite database and app files")]
    PIN --> SQL
    SCAN --> SQL
    OSM["OpenStreetMap tiles, cached"] --> MAP
    SQL --> MAP["Map: heatmap, dots, spot markers, filters"]
    MAP --> DETAIL["Spot detail"]
    DETAIL --> VIEW["3D viewer, bundled three.js"]
    SQL --> STORE["Storage: usage, delete, CSV and zip export"]
```

Screens, starting from the map:

```mermaid
flowchart TD
    Launch(["Launch"]) --> Perm{"Microphone and location granted?"}
    Perm -->|no| Onb["Permission onboarding"] --> Map
    Perm -->|yes| Map["Map Radar (home)"]
    Map --> Filters["Filters sheet"]
    Map --> Walk["Walk receiver"]
    Map --> Pin["Quick pin"]
    Map --> Scan["3D scan"]
    Map --> Storage["Storage"]
    Map --> Settings["Settings"]
    Map -->|"tap a spot marker"| Detail["Spot detail"]
    Detail -->|"spot has a scan"| Viewer["3D viewer"]
    Scan -->|"no ARCore"| Pin
    Notif["Live walk notification"] -->|"tap"| Walk
```

The detailed flows (walk logging, GPS filtering, quick pins, scans, storage and export, the live notification) are in [documentation/ARCHITECTURE.md, section 7](documentation/ARCHITECTURE.md#7-key-flows).

## Privacy and offline use

- All data is stored locally in an on-device SQLite database and app files.
- Only computed numeric dB metrics are stored. Raw audio is never recorded or saved; microphone frames exist in memory only.
- No accounts, no backend, no analytics and no uploads.
- The only network requests are OpenStreetMap map tiles, which are cached for offline reuse.

## Status

- v1 is feature-complete.
- The non-ARCore features have been tested on an Android device.
- ARCore capture, and viewing a real ARCore-produced scan, still need to be verified on an ARCore-capable device.
- The app is Android-first. iOS code is kept buildable but is untested.

## Tech stack

- Flutter and Dart
- flutter_riverpod for state, go_router for navigation
- drift on SQLite for local storage
- flutter_map with OpenStreetMap tiles and a tile cache
- audio_streamer PCM input with on-device dB conversion and FFT, geolocator for location
- Kotlin on Android for ARCore capture and the foreground-service walk notification
- webview_flutter with a bundled three.js page for the 3D viewer
- material_ui with the custom "Obsidian Aero" theme

The full dependency list and the reasons behind each choice are in [documentation/TECH_STACK.md](documentation/TECH_STACK.md).

## Repository layout

| Path | Contents |
| :--- | :--- |
| [`mobile/`](mobile/) | The Flutter app (Dart code, Android/Kotlin code, assets and tests) |
| [`documentation/`](documentation/) | Product, architecture, tech stack and design documents |
| [`.github/workflows/`](.github/workflows/) | Continuous integration |

## Getting started

Requirements:

- Flutter stable with Dart 3.14 or newer (see [mobile/README.md](mobile/README.md) for the tested versions)
- Android Studio / Android SDK
- An Android device or emulator
- An ARCore-capable Android device, only to try 3D scanning

From the `mobile/` directory:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
flutter build apk --debug
```

See [mobile/README.md](mobile/README.md) for code generation, the project structure and more details.

## Continuous integration

[`.github/workflows/ci.yml`](.github/workflows/ci.yml) runs `flutter analyze` and `flutter test` on every push to `main` and on every pull request.

## Documentation

- [PRD.md](documentation/PRD.md) — product requirements
- [ARCHITECTURE.md](documentation/ARCHITECTURE.md) — modules, data model and key flows
- [TECH_STACK.md](documentation/TECH_STACK.md) — dependencies, platform configuration and commands
- [AESTHETIC.md](documentation/AESTHETIC.md) — the "Obsidian Aero" visual specification
- [ASSETS.md](documentation/ASSETS.md) — where the bundled images come from
- [FUTURE_FEATURES.md](documentation/FUTURE_FEATURES.md) — ideas beyond v1

[AESTHETIC_GUIDE.md](documentation/AESTHETIC_GUIDE.md) is an archived design brief kept for history; AESTHETIC.md is the authoritative visual specification.

## Roadmap

v1 is local-only. Possible next steps, such as a shared crowdsourced sound map, cloud 3D reconstruction and cloud backup, are described in [documentation/FUTURE_FEATURES.md](documentation/FUTURE_FEATURES.md).

## Assets and third-party licenses

- The brand mark, backgrounds and orb button images were generated with Google Gemini and then processed for the app. See [documentation/ASSETS.md](documentation/ASSETS.md) for details.
- Fonts: Inter and JetBrains Mono under the SIL Open Font License ([Inter](mobile/assets/fonts/OFL-Inter.txt), [JetBrains Mono](mobile/assets/fonts/OFL-JetBrainsMono.txt)).
- 3D viewer: three.js under the MIT License ([license](mobile/assets/viewer/LICENSE-three.txt)).
- Map data © OpenStreetMap contributors, shown with attribution on the map screen.

## License

ASF is licensed under the Apache License 2.0. See [LICENSE](LICENSE).
