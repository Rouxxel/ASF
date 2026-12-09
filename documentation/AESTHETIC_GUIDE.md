# OBSIDIAN_AERO_FLUTTER_UI.md — Archived Flutter Implementation Guide

> **ARCHIVED — NOT AUTHORITATIVE.** This was a temporary implementation brief for the Obsidian Aero overhaul. Its current visual content has been consolidated into [AESTHETIC.md](AESTHETIC.md), which is the single authoritative visual specification. Some paths and instructions below are historical (for example, shared components now live under `mobile/lib/core/theme/`, not `lib/ui/obsidian_aero/`). Keep this file only for provenance and implementation history; do not use it to override `AESTHETIC.md`.

## 1. Historical Role & Objective
You are implementing the **Flutter + Dart** UI for **Acoustic Spot Finder** in **Obsidian Aero** style: a nocturnal, tactile **Dark Frutiger Aero** aesthetic merging mid-2000s glossy hardware/glass depth with a high-contrast Obsidian Void, Blood Lacquer, Crimson Pulse, and Phosphor Emerald palette[cite: 11, 12, 13].

Your primary goal is to **eliminate flat, generic dark-mode containers, plain black top app bars, and unstyled Material controls** by combining bundled visual assets with layered, procedural Flutter widgets (`CustomPainter`, `ShaderMask`, `BackdropFilter`, `LinearGradient`, `RadialGradient`, `BoxShadow`, and `AnimatedScale` / `AnimatedContainer`) so every screen feels like physical smoked glass, liquid chrome, and backlit automotive/studio audio hardware[cite: 11, 20].

### Non-Negotiable Visual Rules
- **No plain black top bars or generic AppBars:** Never render a flat `#000000` / `#070709` `AppBar` with plain white text (such as a bare `"Map"` header). Every screen header—including the **Map** screen—must be a **Smoked Aero Glass & Brushed Chrome Hardware Header Bar** featuring the `asf_init_logo.jpeg` emblem, embossed liquid-metal title typography, a subtle bottom chrome/crimson trim bevel, and a live acoustic/status LED indicator[cite: 11, 27].
- **No flat "generic dark mode" cards:** Every panel, modal, button, slider, and telemetry card must have multi-layered depth (specular top rim, directional gradient, inset/drop shadow, and curved glass gloss)[cite: 11, 12, 13].
- **Use the bundled asset references accurately:** Wire the provided raster assets in `assets/images/` directly where specified, and match their exact lighting/material language in custom-painted widgets[cite: 26, 27, 28, 29, 30, 31].
- **Prevent text clipping & awkward wrapping:** Enforce `maxLines: 1`, `softWrap: false`, and `overflow: TextOverflow.ellipsis` (or `FittedBox` where appropriate) on all compact buttons so words like `"Storage"` or `"Settings"` never split mid-word across lines[cite: 1].
- **Legibility over specular glare:** Never place primary body text or small labels directly over bright white specular highlights. Keep text over dark/tinted lower regions or apply subtle dark shadows (`Shadow`) for contrast.
- **Respect OpenStreetMap attribution:** Keep OpenStreetMap attribution visible and cleanly styled in a smoked-glass pill so it does not collide with floating toolbars or sheets[cite: 1].
- **Reusable component architecture:** Place all shared UI primitives under `lib/ui/obsidian_aero/` rather than duplicating raw gradients/shadows inside screens.

---

## 2. Bundled Visual Assets (`assets/images/`)

Register these assets in `pubspec.yaml` under `flutter: assets:` and use them as follows:

| Asset File | Purpose & Integration Rules |
| :--- | :--- |
| `assets/images/asf_init_logo.jpeg` | **App Brand Mark:** 3D smoked-obsidian & crimson glass sphere enclosing a glowing Phosphor Emerald retro microphone and liquid-chrome orbital rings on a `#070709` background[cite: 27]. Use on splash/init screen, inside the top hardware header bar (cropped circularly with chrome bezel or blended cleanly), and in the About card. |
| `assets/images/bckgrnd_vertical.jpeg` | **Portrait Dynamic Canvas Backdrop:** Flowing 3D dark crimson & emerald liquid glass ribbons over Obsidian Void (no bubbles)[cite: 26]. Use as the full-screen base layer (`BoxFit.cover`) for portrait screens (`Walk`, `Quick pin`, `Storage`, `Settings`, and modal backdrops), paired with subtle slow scale/pan drift (`AnimationController`) and a dark vignette overlay for text legibility. |
| `assets/images/bckgrnd_horizontal.jpeg` | **Landscape / Wide Dynamic Canvas Backdrop:** Landscape counterpart of the 3D crimson & emerald liquid glass ribbons[cite: 29]. Automatically switch to this asset when `MediaQuery.of(context).orientation == Orientation.landscape` or inside wide horizontal cards/headers. |
| `assets/images/turned_off_buttons.jpeg` | **Inactive Glass Orb Button Reference / Sprite Sheet:** Six unlit smoked-obsidian glass orbs with chrome rims, top crescent highlights, and silver icons/labels (`Filters`, `Walk`, `Pin`, `Scan`, `Storage`, `Settings`)[cite: 30]. Either slice/crop individual circular orbs (masking with `ClipOval` + radial edge feathering) OR match this exact visual finish in `AeroOrbButton` when `isActive == false`. |
| `assets/images/turned_on_buttons.jpeg` | **Active Glass Orb Button Reference / Sprite Sheet:** Six illuminated Crimson Pulse (`#FF1E38`) glowing glass orbs with outer red bloom and crisp white icons/labels[cite: 31]. Cross-fade (`AnimatedCrossFade` / `AnimatedOpacity`) between the turned-off and turned-on orb states on selection/press. |
| `assets/images/audio_vis_example.jpeg` | **Visual Benchmark for Dynamic Spectrum Visualizer (Do NOT render as a static image):** Reference design for the `CustomPainter` live LED/VFD spectrum analyzer on the **Walk** screen—segmented rectangular LED blocks inside a dark dot-matrix grid, transitioning from **Phosphor Emerald (`#00F078`)** at the base, through **Amber/Yellow (`#FFB800`)** in the mid-band, to **Crimson Pulse (`#FF1E38`)** at peak levels with falling peak-hold dots[cite: 28]. |

---

## 3. Color Palette & Design Tokens

Use these exact hex values across `aero_tokens.dart` and custom painters[cite: 11]:

| Token Name | Role | Hex | Usage |
| :--- | :--- | :--- | :--- |
| `obsidianVoid` | Main | `#070709` | Primary background canvas, deep recesses, LCD/VFD wells |
| `bloodLacquer` | Secondary | `#5C0A14` | Smoked glass panel tints, rich gradient undertones, card headers |
| `crimsonPulse` | Accent | `#FF1E38` | Primary CTAs, active orb states, focus blooms, peak LED segments |
| `phosphorEmerald` | Extra | `#00F078` | Live acoustic telemetry, low/mid LED bars, `SAVED` counters, status LEDs |
| `amberPeak` | Telemetry Mid | `#FFB800` | Mid-to-high dB LED transition band on the VFD spectrum visualizer |
| `chromeLight` | Bevel / Rim | `#3A3F4B` | Brushed/liquid chrome top bevels and metallic borders |
| `chromeDark` | Bevel / Recess | `#14161B` | Deep metallic recesses and inset hardware bezels |
| `chromeMid` | Bevel / Mid | `#2B303A` | Mid-tone metallic frames and inactive hardware trim |
| `textPrimary` | Typography | `#F2F4F7` | Primary text and headings (high contrast on dark surfaces) |
| `textMuted` | Typography | `#9BA1AE` | Secondary labels, unit captions, timestamps, helper text |

---

## 4. Screen & Component Specifications

### A. Smoked-Chrome & Glass Hardware Top Bar (`AeroTopBar`) — Fixes Plain "Map" Header
- **Never use a flat black bar with plain white text.**
- **Structure:**
  - Brushed liquid-chrome outer housing (`#3A3F4B` → `#14161B` → `#2B303A` gradient) over a smoked Blood Lacquer glass tint (`ImageFilter.blur` when floating over the map), with a `1px` top specular white rim and a glowing bottom hairline (`#FF1E38` at 35% opacity)[cite: 11].
  - **Left:** Circular chrome-bezeled `asf_init_logo.jpeg` mini-badge (or back button styled as a recessed chrome hardware key on sub-screens)[cite: 27].
  - **Center / Title:** Embossed metallic gradient title (`ACOUSTIC SPOT FINDER` or contextual screen title like `MAP RADAR`, `WALK RECEIVER`, `QUICK PIN`) with subtle drop shadow[cite: 11, 12].
  - **Right:** Live hardware status LED pill (e.g., pulsing **Phosphor Emerald** `GPS LOCK` / `MIC LIVE` dot or live ambient `dB` readout)[cite: 11].

### B. Dynamic Orientation-Aware Background (`AeroBackground`)
- Renders `bckgrnd_vertical.jpeg` in portrait and `bckgrnd_horizontal.jpeg` in landscape[cite: 26, 29].
- Adds subtle, GPU-cheap life (`AnimationController` driving a gentle slow breathing scale `1.0 → 1.05` and slight drift) plus a radial `#070709` edge vignette so foreground glass panels and white/emerald text remain effortlessly readable[cite: 11].

### C. Car-Radio / VFD Audio Deck for the `Walk` Screen (`AeroCarRadioDeck`)
Design the **Walk** screen as a tactile **automotive head-unit / vintage VFD spectrum receiver** inspired by classic DIN car stereos and vacuum-fluorescent spectrum analyzers[cite: 18, 19, 20]:
1. **Upper DIN Head-Unit Bezel (`AeroRadioHeadUnit`):**
   - Brushed gunmetal/chrome faceplate with corner hex-screw accents and a glossy acrylic front lens reflection[cite: 18, 20].
   - **Left Rotary Dial (`AeroRotaryKnob`):** Metallic radial-brushed rotary dial with a glowing **Crimson Pulse (`#FF1E38`)** halo ring (displaying/adjusting sensitivity or mic gain/threshold, with subtle tick marks around the bezel)[cite: 19, 20].
   - **Center VFD Readout Well:** Deep `#070709` recessed glass display showing large segmented/tabular **`LEQ dB`** numerals in glowing **Amber/Emerald/Crimson**, `MIN` / `MAX` telemetry, and the `00:00:00` session timer[cite: 19, 20].
   - **Right Transport Keys:** Tactile rectangular hardware keys with red LED backlit icons (`START`, `PAUSE`, `SAVE`, `REJECT`) that physically depress (`scale(0.95)`) on tap[cite: 19, 20].
2. **Primary Live Spectrum Analyzer (`AeroSpectrumVisualizer` — `CustomPainter`):**
   - Built dynamically in Dart/Flutter matching `audio_vis_example.jpeg` (never a static image)[cite: 28]:
     - Dark recessed screen with a subtle dot-matrix background grid and curved glass glare across the upper diagonal[cite: 20, 28].
     - 20–28 vertical frequency/level columns made of discrete rounded LED segments[cite: 28].
     - Bottom segments glow **Phosphor Emerald (`#00F078`)**, middle segments transition through **Amber (`#FFB800`)**, and peak segments ignite in **Crimson Pulse (`#FF1E38`)** with floating peak-hold dots that decay smoothly with gravity[cite: 28].
     - Driven in real time by microphone FFT/amplitude samples (with smooth idle ambient breathing when paused).
3. **Lower Telemetry Counters:**
   - Recessed LCD wells for `SAVED` (glowing `#00F078`) and `REJECTED` (glowing `#FF1E38`) below the spectrum display[cite: 11].

### D. Glossy Glass Orb Action Bar (`AeroOrbDock` & `AeroOrbButton`)
- Houses the 6 core actions (`Filters`, `Walk`, `Pin`, `Scan`, `Storage`, `Settings`) inside a floating smoked-glass & chrome dock[cite: 1, 15, 20].
- Matches `turned_off_buttons.jpeg` when inactive and smoothly cross-fades/illuminates into `turned_on_buttons.jpeg` (with outer `#FF1E38` bloom and `scale(0.95)` tactile press) when active or pressed[cite: 30, 31].

### E. Smoked Glass Modals, Pill Buttons & Hardware Sliders
- **Glass Modals (`Filters`, `Storage`, `Quick pin`, `Settings`):** Smoked Blood Lacquer-to-Obsidian gradient over `AeroBackground`, crisp top specular rim, deep drop shadow, and a liquid-glow capacity bar in `Storage` (emerald-to-crimson fill inside a recessed chrome track)[cite: 11, 20].
- **Hardware Pill Buttons:** Recessed smoked-chrome bevel when inactive; glowing **Crimson Pulse** gel pill with top 48% curved glass reflection when active[cite: 11, 20].

---

## 5. Flutter Widget Architecture (`lib/ui/obsidian_aero/`)

```text
lib/ui/obsidian_aero/
├── aero_tokens.dart              # Palette hex tokens, gradients, shadows, metallic bezels
├── aero_background.dart          # Orientation-aware bckgrnd_vertical/horizontal + subtle motion
├── aero_top_bar.dart             # Smoked-chrome & glass hardware header with asf_init_logo
├── aero_glass_panel.dart         # Smoked Aero glass modal/card with specular rim & blur
├── aero_orb_button.dart          # Turned-off / turned-on glossy glass orb button + dock
├── aero_gloss_button.dart        # Tactile gel pill CTA & recessed chrome toggle buttons
├── aero_lcd_display.dart         # Recessed VFD/LCD telemetry frame for dB, timers, counters
├── aero_spectrum_visualizer.dart # Dynamic CustomPainter LED spectrum analyzer (audio_vis_example)
├── aero_car_radio_deck.dart      # DIN head-unit bezel + rotary dial + transport keys for Walk
└── aero_slider.dart              # Metallic track + glowing LED slider for Filters/Settings
```

---

## 6. Execution Workflow for Claude in Kiro
1. **Update `pubspec.yaml` first:** Ensure `assets/images/` (`asf_init_logo.jpeg`, `bckgrnd_vertical.jpeg`, `bckgrnd_horizontal.jpeg`, `turned_off_buttons.jpeg`, `turned_on_buttons.jpeg`, `audio_vis_example.jpeg`) are declared and accessible[cite: 26, 27, 28, 29, 30, 31].
2. **Build core primitives:** Implement `aero_tokens.dart`, `aero_background.dart`, `aero_top_bar.dart`, `aero_glass_panel.dart`, `aero_orb_button.dart`, and `aero_gloss_button.dart`.
3. **Replace every plain `AppBar` with `AeroTopBar`:** Start with the **Map** screen so the plain black `"Map"` bar is completely replaced by the smoked-chrome & glass hardware header with `asf_init_logo.jpeg` and live telemetry[cite: 27].
4. **Upgrade the `Walk` screen into `AeroCarRadioDeck`:** Wire the live microphone decibel/FFT stream into `AeroSpectrumVisualizer` (`CustomPainter` modeled on `audio_vis_example.jpeg`) alongside the rotary dial, VFD `LEQ dB` readout, and hardware transport keys[cite: 19, 20, 28].
5. **Refactor remaining screens (`Quick pin`, `Filters`, `Storage`, `Settings`):** Wrap each screen in `AeroBackground`, convert flat cards to `AeroGlassPanel`, and verify zero text wrapping/clipping across narrow mobile viewports.