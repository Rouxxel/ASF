# Product Requirements Document (PRD)
## Acoustic Spot Finder — Mobile v1 (Offline-First Flutter Edition)

**Version:** 1.0 (Mobile-Only MVP)  
**Target Platform:** Android (Primary, ARCore-capable devices) & iOS (Secondary)  
**Framework:** Flutter & Dart (Android Studio)  
**Architecture:** Local-first, zero-backend architecture  

---

## 1. Executive Summary & Vision
**Acoustic Spot Finder** is a spatial and environmental logging mobile app that helps users discover, record, and revisit spaces based on how they *sound* and *look*. 

Unlike standard map apps that only show static venues, Acoustic Spot Finder combines passive GPS + ambient decibel ($\text{dB}$) logging to render a 2D sound heatmap on OpenStreetMap, alongside active **"3D Spot Bubbles"**—short, 30–60 second camera/AR scans that capture localized 3D geometry and color-coded sound waypoints of specific corners, park benches, or cafes.

---

## 2. Target Audience & Core Use Cases
* **Students & Remote Workers:** Finding quiet study corners, libraries, or low-noise cafes at specific times of day.
* **Urban Explorers & Neurodivergent Users:** Avoiding sensory overload by checking ambient noise levels and previewing physical layout before visiting a spot.
* **Field Recordists & Creatives:** Archiving interesting acoustic environments with visual and 3D context.

### Primary User Flows
1. **Passive Walk Logging:** User starts a walk session; the app records GPS coordinates and ambient $\text{dB}$ levels every few seconds to build a color-coded 2D heatmap trail.
2. **Quick Spot Pinning:** User stops at a bench or cafe, logs an instant acoustic reading with a tag (e.g., `Quiet Study`, `Breezy Bench`, `Lively Cafe`) and a reference photo.
3. **3D Spot Bubble Scan:** User taps **"Scan Spot"** to record a 30–60 second walkthrough of a localized area, generating a lightweight `.glb` 3D mesh/point cloud embedded with spatial sound markers.
4. **Explore & Filter:** User browses their personal OpenStreetMap heatmap filtered by noise threshold ($\text{dB}$), time of day, or tag, and opens saved 3D Spot Bubbles to inspect the environment.

### User Journey
How the primary flows connect in the app. The map is the home screen; every flow starts from it and returns to it.

```mermaid
flowchart TD
    Launch(["Open the app"]) --> Perm{"Microphone and location granted?"}
    Perm -->|"no, first launch"| Onb["Permission onboarding: grant microphone and location"]
    Onb --> Map
    Perm -->|yes| Map["Map: personal heatmap and spot markers"]
    Map --> Walk["Start a walk: notification permission asked once, optional"]
    Walk --> Log["Readings logged every few seconds, live notification shown"]
    Log --> PauseQ{"Pause?"}
    PauseQ -->|"PAUSE, vehicle speed or low battery"| Paused["Paused: session stays open, nothing saved"]
    Paused -->|"RESUME or conditions clear"| Log
    PauseQ -->|STOP| Stopped["Walk closed with distance and average dB"]
    Stopped --> Map
    Map --> Pin["Pin a spot: live level, tag, notes, optional photo"]
    Pin -->|"saved with a GPS fix within 25 m"| Map
    Map --> Filter["Filter the map: max dB, time of day, dates, months, weekdays or weekends, tags"]
    Filter --> Map
    Map --> Spot["Tap a spot marker"] --> Detail["Spot detail: photo, notes, average level, edit or delete"]
    Detail -->|"spot has a scan"| Viewer["3D viewer with sound waypoints"]
    Map --> ScanQ{"ARCore supported?"}
    ScanQ -->|yes| Scan["Record a 30 to 60 s Spot Bubble scan"] --> Map
    ScanQ -->|no| Pin
    Map --> Storage["Manage data: see usage, delete, export CSV and zip"]
    Map --> Settings["Settings: calibration, visualizer, storage threshold, map colors"]
```

---

## 3. Functional Requirements

### 3.1. 2D Acoustic Map & Heatmap (`flutter_map`)
* **FR-1.1 Map Rendering:** Render OpenStreetMap tiles via `flutter_map` with smooth pan, zoom, and user-location centering.
* **FR-1.2 Sound Heatmap Layer:** Visualize logged ambient readings as a gradient heatmap or clustered intensity circles (e.g., Green $< 45\text{ dB}$, Yellow $45\text{–}65\text{ dB}$, Orange $65\text{–}80\text{ dB}$, Red $> 80\text{ dB}$).
* **FR-1.3 Time & Tag Filtering:** Allow filtering map pins and heatmap layers by:
  * Maximum decibel threshold slider (e.g., "Show spots under $50\text{ dB}$").
  * Time-of-day window (Morning, Afternoon, Evening, Night) or a custom clock-time range.
  * Inclusive date range, selected months, and weekdays/weekends.
  * Custom/preset tags (`Study`, `Outdoors`, `Cafe`, `Transit`, `Nature`).
* **FR-1.4 Tile Caching:** Cache viewed map tiles locally so previously explored areas remain usable offline.

### 3.2. Ambient Sound & Location Engine
* **FR-2.1 Decibel Sampling:** Capture live microphone PCM frames (currently through `audio_streamer`), converting raw amplitude into calibrated approximate $\text{dBFS}$ / $\text{dB(A)}$ readings. Raw frames remain in memory only.
* **FR-2.2 Rolling Window Smoothing:** Compute $L_{\text{eq}}$ (equivalent continuous sound level), min, and peak $\text{dB}$ over a 3–5 second rolling window to prevent transient spikes (e.g., a cough or dropped keys) from skewing a spot's rating.
* **FR-2.3 GPS Synchronization:** Pair each acoustic window with latitude, longitude, horizontal accuracy radius (meters), and ISO-8601 timestamp using `geolocator`. Discard or flag readings where GPS accuracy $> 25\text{ m}$.

### 3.3. Camera & 3D Spot Bubble Capture
* **FR-3.1 Quick Photo Reference:** Capture a compressed JPEG/WebP reference photo for any logged spot.
* **FR-3.2 Bounded 3D Scan Session:**
  * Enforce a **30–60 second cap** (with a countdown ring and storage/thermal indicator) to keep scans focused on localized spots rather than whole streets.
  * Stream AR camera pose (Visual-Inertial Odometry via ARCore/ARKit platform channel) + depth/feature points while simultaneously sampling microphone $\text{dB}$ every $0.5\text{ s}$.
* **FR-3.3 Local Coordinate Anchoring:** Anchor the 3D scan origin $(0,0,0)$ to the user's starting GPS coordinate and compass heading, mapping each acoustic reading to local $(x, y, z)$ AR pose coordinates inside the bubble.
* **FR-3.4 On-Device Mesh/Point Cloud Export:** Export the captured geometry as a compressed `.glb` (binary glTF) file targeting **$< 30\text{ MB}$ per scan**, discarding raw intermediate RGB/depth frames immediately after generation.

### 3.4. Interactive 3D Spot Viewer
* **FR-4.1 3D Inspection:** Render saved `.glb` spot scans inside Flutter with touch orbit, pinch-to-zoom, and pan controls. The v1 implementation embeds a bundled three.js page through `webview_flutter`; Android WebView is an in-app browser engine and does not imply network upload.
* **FR-4.2 Spatial Sound Waypoints:** Render floating color-coded spheres/pins along the recorded walk path inside the 3D scene showing the exact $\text{dB}$ reading at each point in the room or courtyard.

---

## 4. Technical Architecture & Stack (Flutter + Android Studio)

### 4.1. Packages & Native Bridges
| Layer | Technology / Package | Responsibility |
| :--- | :--- | :--- |
| **UI & State** | Flutter (Dart), `material_ui` with a custom theme, `flutter_riverpod`, `go_router` | Reactive UI, screen navigation, scan state machines |
| **2D Mapping** | `flutter_map`, `latlong2`, `flutter_map_cache`, custom heatmap painters / `CircleLayer` | OpenStreetMap rendering, offline tile reuse and sound density visualization |
| **Sensors** | `geolocator`, `audio_streamer`, `sensors_plus`, `battery_plus` | GPS coordinates, ambient $\text{dB}$ stream, compass/motion, battery state |
| **3D Capture** | Native Kotlin + ARCore SDK via `MethodChannel` / `EventChannel` | Camera pose tracking, depth/point cloud capture, `.glb` export |
| **3D Viewer** | `webview_flutter` + bundled three.js viewer page | Rendering `.glb` models + 3D acoustic markers fully offline |
| **Local Storage** | `drift` (SQLite) + `path_provider` + `shared_preferences` | Structured sound logs, local `.glb`/photo storage and settings persistence |

### 4.2. Local Database Schema (SQLite / Drift)
* **`walk_sessions`**: `id`, `started_at`, `ended_at`, `distance_meters`, `avg_db`
* **`sound_readings`**: `id`, `session_id` (nullable), `latitude`, `longitude`, `accuracy_m`, `db_avg`, `db_min`, `db_max`, `recorded_at`, `now_db` (nullable since schema v2)
* **`spots`**: `id`, `title`, `tag`, `notes`, `latitude`, `longitude`, `heading_deg`, `db_avg`, `photo_path`, `glb_path`, `glb_size_bytes`, `created_at`
* **`spot_3d_waypoints`**: `id`, `spot_id`, `pos_x`, `pos_y`, `pos_z`, `db_value`, `offset_ms`

---

## 5. Non-Functional Requirements & Guardrails
* **Storage Budget:** Implement a storage manager screen showing disk usage by `.glb` scans, photos, walk data and tile cache, with one-tap deletion and zip/CSV export. Warn when total scan storage exceeds a user-set threshold (default `1 GB`).
* **Thermal, Battery & Motion Safety:** Pause background GPS/mic polling if battery drops below `15%`, pause walk logging at vehicle speed and resume after sustained walking speed, and automatically finalize 3D scans at `60 seconds` to prevent thermal throttling.
* **Privacy by Default:** Zero network uploads in v1. Never store raw continuous audio recordings—only computed numerical $\text{dB}$ metrics.
* **Live Walk Notification:** While a walk is active, show an ongoing notification (Android) with session time, LEQ, NOW, saved and rejected counts and PAUSE/RESUME/STOP keys, styled in the app palette. Tapping it opens the Walk receiver. Notification permission is optional and asked at the first walk start.
* **Device Compatibility Fallback:** If a phone lacks ARCore/depth support, gracefully disable the 3D mesh button and fall back to **Photo + 2D Acoustic Pin** mode so the app remains 100% functional.

---

## 6. Phased Development Milestones (v1)
1. **Milestone 1 — Acoustic + Map Core:** Live `dB` meter, GPS logger, Drift database, and OpenStreetMap heatmap rendering.
2. **Milestone 2 — Spot Pinning & Filters:** Tagging system, photo attachments, time-of-day / $\text{dB}$ filtering, and spot detail cards.
3. **Milestone 3 — ARCore 3D Bubble Prototype:** Kotlin platform channel capturing 30-second ARCore point clouds/meshes + synced $(x,y,z)$ $\text{dB}$ waypoints exported to `.glb`.
4. **Milestone 4 — 3D Viewer & Polish:** Interactive `.glb` inspection screen with acoustic waypoints, storage cleanup tools, and battery/GPS accuracy guardrails.

5. **Milestone 5 - Obsidian Aero UI Overhaul:** Full visual implementation of [AESTHETIC.md](AESTHETIC.md) on every screen (hardware header bar, orientation-aware backgrounds, glass orb dock, glass sheets and hardware sliders), a car-radio Walk deck with a functional microphone calibration knob (-10 to +10 dB), Pause/Resume for walks, a live LED visualizer with two user-selectable modes (frequency spectrum and level history), portrait and landscape support, and a branded splash screen and launcher icon.