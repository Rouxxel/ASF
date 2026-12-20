# Architecture – Acoustic Spot Finder (v1)

Companion to [PRD.md](PRD.md), [TECH_STACK.md](TECH_STACK.md) and [AESTHETIC.md](AESTHETIC.md). This describes the **current v1** design. The original Flutter template has been replaced, and the implementation in `mobile/` follows this document. ARCore capture is implemented but still requires validation on ARCore-capable hardware.

## 1. Architectural Style
Feature-first modules with three layers inside each feature. UI never touches the database or a sensor directly.

```mermaid
flowchart LR
    subgraph Presentation
        W["Screens and widgets"]
        P["Riverpod providers / notifiers"]
    end
    subgraph Domain
        M["Models and pure logic (Leq, filters, geo math)"]
    end
    subgraph Data
        R["Repositories"]
        DB[("drift / SQLite")]
        FS[("App files: photos, .glb")]
        SV["Services: mic, GPS, battery, ARCore channel"]
    end
    W --> P --> R
    P --> M
    R --> DB
    R --> FS
    R --> SV
```

Rules:
- Widgets read state from providers and call notifier methods only.
- Pure logic (dB smoothing, filtering, distance, color scale) lives in `domain/` with no Flutter or plugin imports, so it is unit-testable.
- Plugins and platform channels are wrapped by services behind an interface, so tests use fakes.

## 2. System Context

```mermaid
flowchart TB
    User(["User"]) --> App["Acoustic Spot Finder app"]
    App --> Mic["Microphone"]
    App --> GPS["GPS / compass"]
    App --> Cam["Camera / ARCore"]
    App --> Disk[("Local storage")]
    App -->|"tile requests only"| OSM["OpenStreetMap tiles"]
```

## 3. Directory & File Map (current v1)

```text
mobile/
  pubspec.yaml
  analysis_options.yaml
  lib/
    main.dart                    # runApp(ProviderScope(child: AsfApp()))
    app.dart                     # MaterialApp.router + theme
    core/
      theme/                     # Obsidian Aero design system (see AESTHETIC.md)
        tokens.dart              # palette, extended tokens, gradients, shadows, durations
        asf_theme.dart           # ThemeData
        motion.dart              # motion budget: reduced motion, app lifecycle, test switch
        widgets/                 # glass panel, gel button, LED readout, and the Aero components:
                                 #   aero_background, aero_top_bar, aero_orb_button (+ dock),
                                 #   aero_lcd_display, aero_slider, aero_toggle, aero_capacity_bar,
                                 #   aero_hardware_key, aero_rotary_knob, aero_spectrum_visualizer,
                                 #   aero_button_grid, aero_faceplate, aero_segmented_switch
      router/                    # go_router configuration
      db/                        # drift database, tables, DAOs, migrations
      services/                  # permissions, battery, file paths
    features/
      sensing/                   # mic dB stream, rolling Leq, GPS stream, pairing,
        data/ domain/ presentation/  # calibration offset, PCM frames + FFT band levels
      walk/                      # walk sessions: start/pause/resume/stop, logging, car-radio deck
      splash/                    # in-app intro shown before the router's first screen
      map/                       # flutter_map screen, heatmap layer, tile cache, filters UI
      spots/                     # quick pin, tags, photo, detail card, filtering logic
      scan3d/                    # scan screen, capability check, ARCore channel client
      viewer/                    # embedded .glb viewer + waypoint overlay
      storage/                   # storage manager, usage, deletion, export
      settings/                  # storage cap, calibration, visualizer, map colors, licenses, permission onboarding
  android/app/src/main/kotlin/com/rouxxel/asf/
    MainActivity.kt
    ar/                          # ARCore session, point cloud accumulation, GLB writer, channels
    walknotification/            # foreground service + custom Aero notification for active walks
  assets/
    fonts/                       # Inter, JetBrains Mono (OFL)
    images/                      # processed brand mark, backgrounds, orb bases (see ASSETS.md)
    viewer/                      # bundled three.js viewer page
  tool/
    asset_pipeline/              # script that regenerates assets/images from documentation/design
  test/                          # mirrors lib/ structure
documentation/
  design/                        # source images (AI-generated, see ASSETS.md); not bundled
```

## 4. Modules & Responsibilities

| Module | Responsibility | Depends on |
| :--- | :--- | :--- |
| `core/theme` | Obsidian Aero design system: tokens, motion budget, all shared visual components (no feature imports) | Flutter only |
| `core/db` | drift schema, DAOs, migrations, in-memory test DB | drift |
| `core/router` | Route table and guards (permissions onboarding) | go_router |
| `core/services` | Permission requests, battery level, file paths | plugins |
| `sensing` | dB sampling with calibration offset, rolling-window Leq/min/max, PCM frames and FFT band levels, GPS stream, accuracy/speed gating, stationary anchoring, display smoothing, reading pairing | core/services, settings data |
| `walk` | Session lifecycle (start, pause, resume, stop), periodic reading persistence, distance and avg dB, car-radio deck UI, live walk notification sync | sensing, core/db, core/services |
| `splash` | In-app intro animation before the first route | core/theme |
| `map` | Tiles, heatmap/dots/blob layers, filters (max dB, time window or custom clock range, date range, months, weekdays/weekends, tags), spot markers | core/db, spots |
| `spots` | Create/edit/delete spots, tags, photos, detail card | core/db, sensing |
| `scan3d` | Capability check, timed scan session, channel client, waypoint capture | sensing, core/db |
| `viewer` | Load a local `.glb` in the embedded three.js/WebView viewer, show waypoint overlay | scan3d data, core/db |
| `storage` | Disk usage (scans, photos, walk data, tile cache), delete, threshold warning, filtered/full CSV zip export | core/db, core/services |
| `settings` | Storage threshold, mic calibration offset, visualizer mode, map color palettes, licenses/about | shared_preferences |

Feature modules do not import each other's `presentation/`. Cross-feature use goes through repositories or domain models.

## 5. Navigation

```mermaid
flowchart TD
    Start(["Launch"]) --> Splash["Native splash + in-app intro"] --> Perm{"Permissions granted?"}
    Perm -->|no| Onb["Permission onboarding"] --> Home
    Perm -->|yes| Home["Map (home)"]
    Home --> Walk["Walk session screen"]
    Home --> Pin["Quick pin sheet"]
    Home --> Detail["Spot detail card"]
    Home --> Filters["Filter sheet"]
    Home --> Scan["3D scan screen"]
    Detail --> Viewer["3D viewer"]
    Home --> Storage["Storage manager"]
    Home --> Settings["Settings"]
    Scan -->|"no ARCore / depth"| Pin
```

## 6. Data Model

```mermaid
erDiagram
    WALK_SESSIONS ||--o{ SOUND_READINGS : "contains"
    SPOTS ||--o{ SPOT_3D_WAYPOINTS : "has"
    WALK_SESSIONS {
        int id PK
        datetime started_at
        datetime ended_at "nullable"
        real distance_meters
        real avg_db "nullable"
    }
    SOUND_READINGS {
        int id PK
        int session_id FK "nullable"
        real latitude
        real longitude
        real accuracy_m
        real db_avg
        real db_min
        real db_max
        datetime recorded_at
        real now_db "nullable, schema v2"
    }
    SPOTS {
        int id PK
        text title
        text tag "nullable"
        text notes "nullable"
        real latitude
        real longitude
        real heading_deg "nullable"
        real db_avg "nullable"
        text photo_path "nullable"
        text glb_path "nullable"
        int glb_size_bytes "nullable"
        datetime created_at
    }
    SPOT_3D_WAYPOINTS {
        int id PK
        int spot_id FK
        real pos_x
        real pos_y
        real pos_z
        real db_value
        int offset_ms
    }
```

Notes:
- `sound_readings.now_db` (schema v2) is the instant fast-weighted, calibrated NOW level at the moment the reading was logged, next to the windowed `db_avg`/`db_min`/`db_max`. It is null for readings stored before v2 (the v1 to v2 migration adds the column with `addColumn` and leaves existing rows null) and when no finite level was available.
- `sound_readings.session_id` is null for one-off readings. Deleting a session deletes its readings. Deleting a spot deletes its waypoints and its files on disk.
- `glb_path` and `photo_path` are paths relative to the app documents directory, not absolute, so they survive reinstalls of the same data.
- Indexes: `sound_readings(recorded_at)`, `sound_readings(latitude, longitude)`, `spots(tag)`, `spot_3d_waypoints(spot_id)`.
- Schema changes require a drift migration and a migration test.

## 7. Key Flows

### 7.1 Passive walk logging
`WalkController` (`features/walk/presentation/walk_controller.dart`) owns a walk. Sensor streams only update the latest values; a 3 s timer decides what is saved.

```mermaid
sequenceDiagram
    participant U as User
    participant W as Walk controller
    participant A as Audio level service
    participant G as GPS stream
    participant F as Fix filter
    participant N as Notification sync
    participant R as Repositories
    participant DB as SQLite
    U->>W: START
    W->>W: ask for the notification permission (once per app run, optional)
    W->>A: start microphone
    W->>N: show live notification
    Note over W,N: if it cannot be shown, the geolocator foreground notification is used instead
    W->>R: create walk session
    R->>DB: insert walk_sessions row
    par sound
        A-->>W: windowed Leq, min, max and instant NOW dB
    and location
        G-->>W: raw fix
        W->>F: speed gate, then stationary filter
        F-->>W: filtered fix, or rejected
        alt running and accepted fix faster than 8 m/s
            W->>W: pause for vehicle (filter reset)
        else vehicle pause and 20 s of accepted fixes at or below 8 m/s
            W->>W: back to running (filter reset)
        end
    and battery
        W->>W: below 15 percent pauses for low battery, recovery resumes
    end
    loop every 3 s, only while running
        alt latest fix rejected by the speed gate or accuracy worse than 25 m
            W->>W: rejected + 1
        else accurate filtered fix
            W->>R: insert reading (position, accuracy, Leq, min, max, NOW)
            R->>DB: insert sound_readings row
            W->>W: saved + 1
        end
    end
    W-->>N: status, saved and rejected changes
    N->>N: push them at once, time ticks at most once per second
    U->>W: PAUSE or RESUME (Walk receiver or notification keys)
    U->>W: STOP (Walk receiver or notification key)
    W->>A: stop microphone and cancel streams without waiting
    W->>R: close session
    R->>DB: distance and energy-average dB from the saved readings
    N->>N: remove the notification
```

- **Pauses:** a manual `PAUSE`, a vehicle pause and a low-battery pause keep the session open and the sensors running for the live display, but save nothing. Manual and vehicle pauses also freeze the walk time. `RESUME` while the battery is still low goes to the low-battery pause.
- **Counters:** `saved` counts stored readings; `rejected` counts ticks whose latest fix was rejected by the speed gate or was less accurate than 25 m (`ReadingGate`). Both are shown on the Walk receiver and in the notification.
- The GPS filter stages are described in 7.6.

### 7.2 3D Spot Bubble scan
```mermaid
stateDiagram-v2
    [*] --> CheckingSupport
    CheckingSupport --> Unsupported: no ARCore / depth
    CheckingSupport --> Ready
    Unsupported --> PhotoPinFallback
    Ready --> Scanning: tap Scan Spot
    Scanning --> Scanning: pose + points + dB every 0.5 s
    Scanning --> Finalizing: stop or 60 s cap or thermal warning
    Finalizing --> Saved: .glb written (<30 MB), waypoints stored
    Finalizing --> Failed: export error
    Failed --> Ready
    Saved --> [*]
    PhotoPinFallback --> [*]
```

Channel contract (Dart to Kotlin), defined before implementation so both sides can be built in parallel:
- `MethodChannel("asf/ar")`: `isSupported() -> {arcore: bool, depth: bool}`, `startScan()`, `stopScan() -> {glbPath, sizeBytes}`.
- `EventChannel("asf/ar/events")`: stream of `{offsetMs, x, y, z, trackingState, pointCount}`.
- Dart pairs each event with the current dB reading and stores waypoints. Kotlin owns only geometry and the `.glb` file.

Implementation choice: the v1 viewer does not use `flutter_3d_controller` or a native Filament view. It embeds the self-contained three.js page `assets/viewer/viewer.html` with `webview_flutter`. "Android WebView" here means the embedded browser engine inside the app; the page and `.glb` are local, so viewing does not require a web service or upload. `flutter_3d_controller` was rejected because it broke Android builds. Rendering a real ARCore-produced scan still needs validation on ARCore-capable hardware.

### 7.3 Map filtering
```mermaid
flowchart LR
    F["Filter state: max dB, time windows or custom clock range, date range, months, weekdays/weekends, tags"] --> Q["Repository query"]
    DB[("SQLite")] --> Q
    Q --> AGG["Aggregate to zoom-dependent grid cells"]
    AGG --> L["Heatmap, dots or blob layer"]
    Q --> PINS["Spot markers"]
```

### 7.4 Walk deck: calibration, pause and visualizer
```mermaid
flowchart LR
    MIC["Microphone"] --> PCM["PCM frames (memory only)"]
    PCM --> DB["dB per frame + calibration offset"]
    DB --> WIN["Rolling window Leq/min/max"]
    WIN --> LOG["Walk logging (skipped while PAUSED)"]
    WIN --> HIST["Level history (last 24 values)"]
    PCM --> FFT["FFT -> 24 log-spaced band levels"]
    MODE{"Visualizer mode (Settings)"} --> VIS["LED visualizer painter"]
    HIST --> MODE
    FFT --> MODE
    KNOB["Rotary knob"] --> CAL["Calibration offset (Settings)"] --> DB
```
- **Calibration:** the offset (-10 to +10 dB, step 0.5, default 0) is added to every dB value before windowing, so live readings, saved walk readings, pins and scans all include it. Changing it affects new readings only.
- **Pause:** `PAUSE` keeps the session open and the sensors running for the live display, but saves no readings and stops the elapsed timer; `RESUME` continues the same session. Distance is computed from saved readings only.
- **Spectrum:** PCM frames exist only in memory and are discarded after each FFT. Band levels are relative (display only) and are never stored.

### 7.5 Live walk notification
While a walk is active, a native Android foreground service shows an ongoing notification with the walk telemetry and transport keys, like a media player.

```mermaid
sequenceDiagram
    participant W as Walk controller
    participant N as Notification sync (Dart)
    participant C as asf/walk_notification channel
    participant S as WalkNotificationService (Kotlin)
    participant U as User (notification shade)
    W->>N: START (status running)
    N->>N: request POST_NOTIFICATIONS once (Android 13+)
    N->>C: start(snapshot)
    C->>S: startForeground(location|microphone)
    loop at most once per second while active
        N->>C: update(snapshot)
        C->>S: rebuild RemoteViews
    end
    U->>S: tap PAUSE / RESUME / STOP / body
    S-->>N: actions event pause|resume|stop|open
    N->>W: pause() / resume() / stop() / open Walk receiver
    W->>N: idle after STOP
    N->>C: stop()
    C->>S: stopForeground + stopSelf
```

Channel contract (defined before implementation so both sides can be built in parallel):
- `MethodChannel("asf/walk_notification")`:
  - `start(snapshot) -> bool`: starts the foreground service and shows the notification; `false` when it could not start (Dart then keeps the geolocator foreground notification as a fallback).
  - `update(snapshot)`: replaces the shown values; ignored when not started.
  - `stop()`: removes the notification and stops the service; safe to call twice.
- `EventChannel("asf/walk_notification/actions")`: emits `"pause"`, `"resume"`, `"stop"` (notification keys) and `"open"` (body tapped; the activity is brought to front and Dart navigates to `/walk`).
- Snapshot map: `{status: "running" | "paused" | "pausedVehicle" | "pausedLowBattery", elapsedMs: int, leqDb: double?, nowDb: double?, saved: int, rejected: int}`. Null or non-finite dB is shown as `--`.

Notes:
- **Service:** `WalkNotificationService`, `foregroundServiceType="location|microphone"`, not exported, `START_NOT_STICKY`, stops itself when the task is removed. While it runs, the geolocator position stream is opened without its own foreground notification, so only one notification is shown.
- **Look:** custom `RemoteViews` layouts (collapsed: status LED + TIME, LEQ, NOW; expanded: adds SAVED / REJECTED and the `PAUSE`/`RESUME` and `STOP` keys) on an obsidian background with the AESTHETIC.md palette mirrored in Android color resources. Readouts use the system monospace font (RemoteViews cannot load bundled fonts). The small icon is a monochrome vector of the brand microphone. Low-importance silent channel "Walk recording"; alert once; ongoing; colorized with `crimsonPulse`.
- **Timing:** the time readout is computed from `elapsedMs` (frozen while paused); Dart pushes updates at most once per second and immediately on status changes.
- **Permission:** `POST_NOTIFICATIONS` is requested once at walk START on Android 13+; denial never blocks the walk.

### 7.6 GPS fix filtering pipeline
Every raw fix passes `FixFilter` (`features/sensing/domain/fix_filter.dart`): a `SpeedGate` followed by a `StationaryFilter`. The same classes serve walk logging and the live map marker with different speed limits.

```mermaid
flowchart TD
    RAW["Raw GPS fix"] --> REF{"Reference fix exists?"}
    REF -->|"no, first fix or after a reset"| ACC["Accepted, becomes the new reference"]
    REF -->|yes| SG{"Distance minus both accuracy radii within max speed times elapsed time?"}
    SG -->|yes| ACC
    SG -->|"no, but more than 30 s since the reference"| ACC
    SG -->|no| REJ["Rejected, remembered among the last 3 rejections"]
    REJ --> REC{"3 consecutive rejections consistent with each other?"}
    REC -->|"yes, recovery"| ACC
    REC -->|no| DROP["Fix rejected"]
    ACC --> STILL{"Device still, from the motion sensor?"}
    STILL -->|no| PASS["Fix passes unchanged, anchor cleared"]
    STILL -->|"yes, within max(accuracy, 15 m) of the anchor"| PINNED["Position pinned to the anchor"]
    STILL -->|"yes, no anchor or farther away"| ANCHOR["Fix passes and becomes the new anchor"]
```

What each consumer does with the result:

```mermaid
flowchart LR
    subgraph Walk["Walk logging"]
        WF["FixFilter at 12 m/s"] --> WV["Vehicle check on accepted fixes: Doppler speed, else implied speed"]
        WF --> WT["3 s tick: rejected fix counts as rejected"]
        WT --> WG{"Accuracy within 25 m?"}
        WG -->|yes| WS["Reading saved with the filtered position"]
        WG -->|no| WR["Counted as rejected"]
    end
    subgraph Marker["Live map marker, display only"]
        MD["Doppler spike check"] --> MF["FixFilter at 70 m/s"]
        MF --> MS["PositionSmoother: Kalman filter"]
        MS --> MM["Marker, with an accuracy ring above 20 m"]
    end
```

- **Speed gate:** a fix is rejected when `distance - accuracy1 - accuracy2 > maxSpeed * dt` from the last accepted fix. A rejected fix never becomes the reference, so a spike and the return from it are both judged against the last good fix. Recovery after 3 agreeing rejections, or after a 30 s gap, keeps a stale reference from rejecting every later fix.
- **Stationary filter:** while the motion service reports the device as still, jitter inside the anchor radius is pinned to the anchor. Until the motion service reports, the device counts as moving.
- **Marker only:** the Doppler check rejects a fix that implies more than twice its Doppler speed (and more than 12 m/s), at most 3 times in a row. The smoother never changes stored readings.

### 7.7 Quick pin flow
`PinController` (`features/spots/presentation/pin_controller.dart`) drives the Quick pin screen; `SpotDetailScreen` shows and edits a saved spot.

```mermaid
flowchart TD
    Open["Pin key on the map"] --> Mic["Microphone started unless already running"]
    Mic --> Live["Live NOW and LEQ readouts"]
    Live --> Opt["Optional: tag pill, notes, photo (camera permission asked on first use)"]
    Opt --> Save["SAVE SPOT"]
    Save --> Level{"LEQ available?"}
    Level -->|no| E1["Error shown, nothing stored"]
    Level -->|yes| Fix["Request one GPS fix"]
    Fix --> Gate{"Fix received and accuracy within 25 m?"}
    Gate -->|no| E1
    Gate -->|yes| Store["Store spot: title from the tag or Pinned spot, tag, notes, position, LEQ, photo path"]
    Store --> Back["Spot saved message, back to the map"]
    Back --> Marker["Spot marker on the map"]
    Marker -->|tap| Detail["Spot detail: photo, tag, time, notes, AVG NOISE"]
    Detail --> Edit["EDIT: title, tag, notes"]
    Detail --> Delete["DELETE after confirmation: spot row, waypoints, photo and scan files"]
    Detail -->|"spot has a scan"| View3d["VIEW 3D opens the viewer"]
```

- A photo taken but not saved with a spot is deleted when the screen closes.
- The pin stores the LEQ (4 s window) as the spot's average level; no audio is kept.

### 7.8 Storage and export pipeline
The Storage screen combines `storage_usage.dart`, `storage_actions.dart` and `data_export.dart` in `features/storage/data/`.

```mermaid
flowchart TD
    Open["Storage screen"] --> Usage["calculateStorageUsage: per-spot scan and photo files, database file with its -wal, -shm and -journal files, tile cache folder"]
    Usage --> Show["Total against the storage threshold, one row per category, list of scans"]
    Show --> One["Delete one scan: remove its .glb file, clear the spot's glb path"]
    Show --> Bulk{"Bulk delete, refused while a walk is recording"}
    Bulk -->|"DELETE WALKS"| DW["Transaction: delete sound_readings and walk_sessions"]
    Bulk -->|"DELETE SCANS"| DS["Transaction: delete waypoints and clear glb paths, then delete .glb files"]
    Bulk -->|"DELETE ALL"| DA["Transaction: delete all rows, then empty the scans, photos and tile cache folders"]
    DW --> Compact["VACUUM, then PRAGMA wal_checkpoint(TRUNCATE)"]
    DS --> Compact
    DA --> Compact
    Compact --> Usage
    Show --> Dialog["EXPORT DATA: include photos and 3D scans, only data matching the map filters"]
    Dialog --> Filter{"Only matching data?"}
    Filter -->|yes| Select["Select matching readings, walks with a matching reading, matching spots and their waypoints"]
    Filter -->|no| Everything["All rows"]
    Select --> Read["Read the tables"]
    Everything --> Read
    Read --> Iso["Separate isolate: one CSV per table, README.txt, optional photos and scans folders, zip"]
    Iso --> Share["Android share sheet"]
    Share --> Cleanup["Temporary zip deleted"]
```

- Settings (shared preferences) are never deleted. `VACUUM` runs after the delete transaction commits, and the `TRUNCATE` checkpoint moves the compacted pages from the write-ahead log into the main file, so the freed space shows up in the usage figures.
- CSV columns come from the drift table metadata, so new columns are exported without changes. Timestamps are written as ISO-8601 UTC. Missing media files are skipped and listed in `README.txt`, which also describes an active filter.
- An export with no rows, or no rows matching the filter, writes no zip and shows a message. The export gives up after a timeout.

## 8. Cross-Cutting Concerns
- **Theme:** all colors, gradients, blur and glow values come from `core/theme` tokens mapped from AESTHETIC.md. No hard-coded colors in feature code. Text must keep a 7:1 contrast ratio on its background. Every screen uses `AeroTopBar` instead of `AppBar`, and either the map or `AeroBackground` as its backdrop.
- **Motion:** continuous animations go through `core/theme/motion.dart`, which disables them under reduced motion, in the background, and in tests.
- **Orientation:** portrait and landscape are supported on every screen.
- **Permissions:** requested just in time with a rationale screen. Denial degrades features and never crashes. Notifications (Android 13+) are optional and requested at the first walk START.
- **Errors:** repositories return typed results. Sensor and channel failures surface as UI states.
- **Battery / motion / thermal:** sensing pauses below 15% battery. A running walk pauses when accepted fixes exceed vehicle speed (about 8 m/s) and resumes after sustained walking speed. Scans auto-finalize at 60 s.
- **Privacy:** only numeric dB metrics persist. No audio buffer outlives the rolling window or the current FFT frame.
- **Performance:** the heatmap is drawn with a single painter from aggregated cells, not one widget per reading.

## 9. Shared / High-Contention Files
Edit these serially across parallel work:
- `mobile/pubspec.yaml`, `mobile/pubspec.lock`
- `mobile/lib/core/db/` (tables, database class, migrations, generated `*.g.dart`)
- `mobile/lib/core/router/` route table
- `mobile/lib/core/theme/` tokens and `ThemeData`
- `mobile/lib/main.dart`, `mobile/lib/app.dart`
- `mobile/android/app/src/main/AndroidManifest.xml`, `mobile/android/app/build.gradle.kts`
- `mobile/ios/Runner/Info.plist`

## 10. Milestone Map

```mermaid
flowchart LR
    M0["M0 Foundation: rename, theme, deps, router, DB"] --> M1["M1 Acoustic + Map core"]
    M1 --> M2["M2 Spots + Filters"]
    M1 --> M3["M3 ARCore 3D bubble (spike first)"]
    M2 --> M4["M4 3D viewer + polish"]
    M3 --> M4
    M4 --> M5["M5 Obsidian Aero UI overhaul"]
```

M0 is added so project-wide changes (package rename, dependencies, theme tokens, router, database skeleton) land once and early, because they touch the shared files above.
