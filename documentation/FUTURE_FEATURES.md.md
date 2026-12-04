# Phase 2 Roadmap: Cloud Architecture, Crowdsourcing & Future Features
## Acoustic Spot Finder — Scaling Beyond Local-Only

This document outlines the technical architecture and product roadmap for evolving **Acoustic Spot Finder** from an offline-first personal utility (v1) into a connected, crowdsourced spatial-acoustic platform—while keeping infrastructure costs predictable and preserving user privacy.

---

## 1. Shared Crowdsourced Sound Map

### 1.1. Goal
Allow users to discover real-time and historical sound levels contributed by the community across OpenStreetMap, turning individual walk logs into a living city-wide acoustic layer.

### 1.2. Backend Stack Recommendation
* **Primary Backend:** **Supabase** (PostgreSQL + **PostGIS** extension + Auth + Edge Functions) or **Firebase** (Firestore + GeoHashes).
  * *Why Supabase + PostGIS stands out here:* PostGIS natively supports spatial bounding-box queries (`ST_MakeEnvelope`), radius searches (`ST_DWithin`), and server-side hexagonal spatial aggregation (`H3` or `ST_SnapToGrid`), which makes generating 2D map heatmap tiles dramatically faster and cheaper than querying raw points in Firestore.

### 1.3. Sync & Privacy Pipeline
* **Anonymized Telemetry Ingestion:**
  * Strip user IDs from public sound pins; associate pins only with a rotating anonymous device hash for spam/abuse rate-limiting.
  * Quantize timestamps to 15-minute buckets and snap coordinates to a ~10-meter grid when publishing publicly (while keeping exact coordinates private on the user's device).
* **Offline-First Sync Queue (Flutter):**
  * Write all readings to local SQLite (`drift`) first.
  * Batch-upload unsynced readings via a background worker (`workmanager`) every 5–10 minutes when online, using `POST /rpc/ingest_sound_batch` with gzip compression.
* **Tile / Cluster Aggregation:**
  * Instead of sending 50,000 raw pins to the mobile client, serve aggregated **hexbin/grid cells** per zoom level containing `{center_lat, center_lng, avg_db, sample_count, dominant_tag, time_bucket}`.

---

## 2. Heavy Cloud 3D Reconstruction Pipeline

### 2.1. Goal
Offload heavy 3D processing from mid-range or thermally constrained phones to cloud GPU workers—enabling photorealistic **3D Gaussian Splatting (3DGS)** or high-density textured meshes that would be too slow to compute on-device.

### 2.2. Hybrid Capture & Offload Architecture
```text
[Flutter App] 
   │  1. Captures sparse keyframes (JPEG), depth maps, camera intrinsics, 
   │     ARCore poses, and (x,y,z,dB) waypoints into a zipped bundle (~40-80 MB)
   ▼
[Object Storage: Cloudflare R2 / AWS S3 / Supabase Storage]
   │  2. Upload triggers webhook / queue message (Redis / SQS / pgmq)
   ▼
[GPU Worker Pool: RunPod / Modal / AWS G5 (Serverless GPU)]
   │  3. Runs reconstruction (OpenSplat / Nerfstudio / OpenMVS)
   │  4. Decimates & compresses output (.glb or compressed .splat / .spz < 25 MB)
   │  5. Bakes acoustic waypoint coordinates into metadata JSON
   ▼
[Push Notification (FCM)] ──► [Flutter App downloads & caches ready 3D model]
```

### 2.3. Key Engineering Optimizations
* **Keyframe Deduplication on Device:** Only bundle frames where camera translation $> 15\text{ cm}$ or rotation $> 10^\circ$ to cut upload sizes by 60–70% without hurting reconstruction quality.
* **Automatic Blur Rejection:** Run a fast Laplacian variance check on-device before adding a frame to the bundle so blurry frames never waste bandwidth or degrade the 3D splat.
* **Serverless Scale-to-Zero GPUs:** Use pay-per-second GPU containers (e.g., Modal or RunPod Serverless) rather than an always-on GPU instance so idle costs remain `$0`.
* **Progressive Fallback:** Immediately generate a fast, low-poly local preview mesh on the phone so the user can view their scan right away, then seamlessly swap in the high-detail cloud `.glb`/`.splat` once processing finishes.

---

## 3. Cross-Device Cloud Backup & Storage Management

### 3.1. Goal
Prevent users from losing large 3D scans when switching phones, and free up local device storage without deleting memories.

### 3.2. Architecture
* **Metadata vs. Binary Split:**
  * Sync lightweight spot metadata (`spots`, `spot_3d_waypoints`, tags, notes) via PostgreSQL/Supabase.
  * Store heavy binaries (`.glb` / `.spz` 3D scans and high-res photos) in **S3-compatible Object Storage** (Cloudflare R2 is ideal due to zero egress fees when re-downloading scans).
* **Smart Local Cache Eviction (LRU):**
  * Pin metadata stays on-device permanently (`< 5 MB` total).
  * Mark 3D scan files older than 30 days (or exceeding local cache limit) as **"Cloud Archived"**—removing the local `.glb` file while keeping a thumbnail preview, and streaming/downloading on demand when tapped.
* **Resumable Chunked Uploads:**
  * Use `tus` protocol or multipart S3 presigned URLs so 30–80 MB uploads survive subway tunnels or switching between Wi-Fi and cellular data.

---

## 4. Additional High-Value Features & Future Expansions

### 4.1. Acoustic Intelligence & Audio Features
* **On-Device Sound Classification (TFLite / YAMNet):** Run a lightweight TensorFlow Lite audio classifier locally to auto-tag soundscapes (`Birdsong`, `Traffic`, `Coffee Machine`, `Wind`, `Chatter`, `Running Water`) without ever recording or uploading voice audio.
* **Acoustic Comfort Score & Personalization:** Let users define their ideal profile (e.g., *"Deep Work: $< 45\text{ dB}$, low speech"* vs. *"Ambient Buzz: $55\text{–}68\text{ dB}$, cafe chatter"*) and highlight matching spots on the map.
* **Time-Series Noise Forecasting:** Use aggregated historical data per hexbin to predict how loud a park or cafe will be *2 hours from now* (e.g., "Usually quiet until 12:00 PM lunch rush").

### 4.2. Spatial & AR Enhancements
* **AR Live Sound Overlay (See-Through Mode):** Point the camera down a street or inside a building to see floating AR badges anchored to nearby logged spots showing real-time/historical $\text{dB}$ ratings through walls.
* **3D Acoustic Heatmap Shader:** Inside the 3D Spot Viewer, project a color gradient directly onto the 3D floor/walls using inverse-distance weighting from the recorded $(x,y,z)$ sound waypoints—visually showing how noise drops off behind a pillar or around a corner.
* **Directional Sound Attribution:** Use dual-microphone beamforming (top vs. bottom phone mic) during walks to estimate which direction noise is coming from (e.g., street traffic to the left vs. quiet courtyard to the right).

---

## 5. System-Wide Optimizations

| Area | Optimization Strategy | Impact |
| :--- | :--- | :--- |
| **Battery & GPS** | Adaptive sampling intervals driven by accelerometer (`sensors_plus`): sample every `2 s` when walking, drop to `30 s` when stationary. | Reduces passive background battery drain by **50–65%**. |
| **3D File Size** | Apply Draco geometry compression + KTX2/WebP texture compression to `.glb` exports; use `.spz` compressed format for Gaussian splats. | Shrinks 3D assets by **70–85%** (often under `10 MB`). |
| **Map Rendering** | Render heatmap tiles via custom `TileProvider` or spatial quadtree clustering rather than individual Flutter marker widgets. | Maintains locked **60/120 FPS** with 10,000+ pins on screen. |
| **Microphone Calibration** | Provide an optional device-offset calibration setting (`± dB`) and baseline profiles for popular Android/iOS mic curves. | Improves cross-device $\text{dB}$ consistency on the crowdsourced map. |