# AESTHETIC.md: Dark Frutiger Aero ("Obsidian Aero")

Companion to [PRD.md](PRD.md), [ARCHITECTURE.md](ARCHITECTURE.md) and [TECH_STACK.md](TECH_STACK.md). This file is the single visual specification for the Flutter app.

## 1. Visual Direction & Philosophy
This design language merges the tactile, optimistic depth of mid-2000s **Frutiger Aero** (translucent Aero glass, glossy gel controls, hardware media skins, and specular 3D depth) with a high-contrast, nocturnal **Dark Obsidian & Crimson** palette.

Every screen should feel like physical **smoked obsidian glass**, **liquid chrome**, and **backlit automotive or studio audio hardware**. Flat generic dark mode is not acceptable.

Surfaces are built in code with Flutter primitives (`CustomPainter`, `ShaderMask`, `BackdropFilter`, `LinearGradient`, `RadialGradient`, `BoxShadow`, `AnimatedScale`, `AnimatedContainer`). A small set of bundled raster images (section 5) supplies the brand mark, the backgrounds and the orb button bases.

### Non-negotiable rules
- **No plain top bars.** No screen uses a flat `#000000` / `#070709` `AppBar` with plain white text. Every screen header is the hardware header bar described in section 7.A, the Map screen included.
- **No flat cards.** Every panel, modal, button, slider and telemetry card has layered depth: specular top rim, directional gradient, inset or drop shadow, and curved glass gloss.
- **No text wrapping on compact controls.** Buttons, orbs and chips use `maxLines: 1`, `softWrap: false` and either `overflow: TextOverflow.ellipsis` or a `FittedBox(fit: BoxFit.scaleDown)`, so labels such as "Storage" or "Settings" never split mid-word. Layouts must hold at 320 dp width and 1.3x system text scale.
- **Legibility over glare.** Text never sits on a bright specular highlight. Keep text in the lower, darker region of a glass surface or give it a dark `Shadow` (`0 1px 3px rgba(0,0,0,0.9)`).
- **OpenStreetMap attribution stays visible** in a smoked-glass pill that never collides with floating toolbars, docks or sheets.
- **Shared primitives only.** Gradients, shadows and glass stacks live in the shared theme components (`mobile/lib/core/theme/`); screens never hand-roll them.
- **Portrait and landscape are both supported.** Every screen must lay out without overflow in both orientations.

---

## 2. Color Palette & Design Tokens

### Core palette
| Token | Role | Hex | Usage |
| :--- | :--- | :--- | :--- |
| `obsidianVoid` | Main | `#070709` | App canvas, deep recesses, LCD/VFD wells, high-gloss black surfaces |
| `bloodLacquer` | Secondary | `#5C0A14` | Glass panel tints, active container fills, gradient undertones, card headers |
| `crimsonPulse` | Accent | `#FF1E38` | Primary CTAs, active orb states, focus rings and blooms, peak LED segments, progress bars, badges |
| `phosphorEmerald` | Extra | `#00F078` | Live telemetry, success states, low LED segments, `SAVED` counter, status LEDs |

### Extended tokens
| Token | Role | Hex | Usage |
| :--- | :--- | :--- | :--- |
| `amberPeak` | Telemetry mid | `#FFB800` | Mid band of the LED visualizer and VFD numerals |
| `chromeLight` | Bevel / rim | `#3A3F4B` | Brushed and liquid chrome top bevels, metallic borders |
| `chromeMid` | Bevel / mid | `#2B303A` | Mid-tone metallic frames, inactive hardware trim |
| `chromeDark` | Bevel / recess | `#14161B` | Deep metallic recesses, inset bezels |
| `smokedChrome` | Frame | `#1A1D24` | Widget frames, borders, inactive controls |
| `textPrimary` | Typography | `#F2F4F7` | Primary text and headings |
| `textMuted` | Typography | `#9BA1AE` | Secondary labels, units, timestamps, helper text |
| `specularWhite` | Highlight | `#FFFFFF` at 8% to 45% | Top-edge bevels, glossy half-moon reflections only |

The heatmap and dB band colors (green, yellow, orange, red) remain defined by the dB color scale; the visualizer uses `phosphorEmerald`, `amberPeak` and `crimsonPulse`.

---

## 3. Materials, Reflections & Surface Shaders

Every container uses a **3-layer procedural glass stack**. Values are given in CSS notation for clarity; implement them with the Flutter equivalents.

### A. Smoked Aero Glass (panels, modals, sheets)
- **Base fill:** linear gradient at 165 degrees from `rgba(92,10,20,0.35)` to `rgba(7,7,9,0.85)`.
- **Backdrop blur:** `ImageFilter.blur(sigmaX: 18, sigmaY: 18)` (saturation boost optional).
- **Specular rim:** 1 px `rgba(255,255,255,0.22)` on top and left edges; 1 px `rgba(255,30,56,0.18)` on bottom and right edges.
- **Depth shadow:** `0 12px 32px rgba(0,0,0,0.85)` plus an inner top highlight `0 1px 0 rgba(255,255,255,0.25)`.

### B. Gel & Glossy Pill Buttons (CTAs, media controls)
- **Curved gloss overlay:** white-to-transparent gradient (`rgba(255,255,255,0.42)` to `rgba(255,255,255,0.04)`) covering the **top 48%** of the button.
- **Inner glow (pressed / active):** `inset 0 0 12px rgba(255,30,56,0.65)` plus outer bloom `0 0 16px rgba(255,30,56,0.45)`.
- **Inactive variant:** recessed smoked-chrome bevel instead of the crimson fill.

### C. Liquid Chrome & Brushed Metal Frames (toolbars, headers, hardware widgets)
- Metallic gradient `#3A3F4B` to `#14161B` to `#2B303A` surrounding recessed `#070709` LCD/VFD wells.
- Optional brushed texture: fine horizontal or radial streaks painted at 3% to 6% white.

### D. Recessed LCD / VFD Wells (telemetry)
- `#070709` fill, inner shadow on the top edge, subtle dot-matrix grid at 4% to 6% white, a curved glass glare across the upper diagonal, and glowing numerals (`phosphorEmerald`, `amberPeak` or `crimsonPulse`) with a matching soft outer glow.

---

## 4. Typography & Readability

- **UI & headings:** Inter (bundled).
- **Telemetry, timers, counters, badges:** JetBrains Mono (bundled), tabular figures.
- **Header titles:** embossed metallic gradient (via `ShaderMask`) with a subtle drop shadow; uppercase contextual titles (e.g. `MAP RADAR`, `WALK RECEIVER`, `QUICK PIN`, `STORAGE`, `SETTINGS`).
- **Contrast floor:** `textPrimary` on `obsidianVoid` or `bloodLacquer` keeps at least **7:1**. Use `crimsonPulse` for interactive icons and links, `phosphorEmerald` for positive metrics.

---

## 5. Bundled Raster Assets

The source images were generated with Google Gemini. Provenance and licensing notes are in [ASSETS.md](ASSETS.md). Bundled copies live in `mobile/assets/images/` (Flutter only bundles files inside the app project).

| Asset | Use |
| :--- | :--- |
| `asf_init_icon` | **Brand mark:** smoked-obsidian and crimson glass sphere with a Phosphor Emerald retro microphone and chrome orbital rings. Used on the splash screen, as the Android launcher icon, as a circular chrome-bezeled badge in the header bar, and in the About card. |
| `bckgrnd_vertical` | **Portrait backdrop:** flowing dark crimson and emerald liquid-glass ribbons over Obsidian Void. Full-screen base layer (`BoxFit.cover`) in portrait. |
| `bckgrnd_horizontal` | **Landscape backdrop:** landscape counterpart. Used automatically in landscape orientation. |
| `orb_off_<action>` | **Inactive orb bases** cut from `turned_off_buttons.jpeg`: unlit smoked-obsidian glass orbs with chrome rims, top crescent highlight and a silver icon. The baked label text is removed; the label is drawn by the app on top. One file per action: `filters`, `walk`, `pin`, `scan`, `storage`, `settings`. |
| `orb_on_<action>` | **Active orb bases** cut from `turned_on_buttons.jpeg`: illuminated Crimson Pulse orbs with red bloom and a white icon, label text removed. |

`audio_vis_example.jpeg` is a **design reference only** and is not bundled in the app. It lives with the source images in `documentation/design/`.

Processing rules: orbs are cut as squares with a transparent background (circular alpha mask with soft edge feathering) and exported as PNG or WebP; backgrounds are exported as WebP; the brand mark is exported as PNG for icon generation. Keep the processing script in the repository so assets can be regenerated.

Everything else (icons outside the orbs, panels, knobs, keys, visualizer, LEDs) is drawn in code. Icons use the Material Symbols set bundled with Flutter (Apache-2.0).

---

## 6. Motion & Micro-Interactions
- **Tactile press:** buttons compress (`scale 0.97`; hardware keys and orbs `0.95`) while their inner glow intensifies.
- **Orb state change:** cross-fade between the inactive and active orb bases (about 180 ms) on press and while an action is active.
- **Sheen sweep:** primary CTAs may run a diagonal 45 degree white streak (`rgba(255,255,255,0.35)`) over 450 ms ease-out on press.
- **Ambient pulse:** status LEDs and critical crimson indicators use a slow 2.5 s breathing glow, never harsh blinking.
- **Background drift:** the backdrop slowly breathes (scale 1.0 to 1.05) and drifts slightly, with a radial `#070709` edge vignette for legibility.
- **Motion budget:** continuous animations (background drift, LED pulse, visualizer idle breathing) must stop when `MediaQuery.disableAnimations` is true, when the app is in the background, and when the widget is not visible. They must be disableable in tests so `pumpAndSettle` completes.

---

## 7. Component & Screen Specifications

### A. Hardware Header Bar (`AeroTopBar`)
- Brushed liquid-chrome housing (`chromeLight` to `chromeDark` to `chromeMid`) over a smoked Blood Lacquer tint; blurred when floating over the map.
- 1 px top specular rim and a glowing bottom hairline (`crimsonPulse` at 35%).
- **Left:** circular chrome-bezeled brand badge on the Map screen; a recessed chrome hardware back key on sub-screens.
- **Center:** embossed metallic uppercase title.
- **Right:** live status LED pill, e.g. `GPS LOCK`, `MIC LIVE`, `PAUSED`, or a live `dB` readout while measuring; idle state shows a dim LED.
- Replaces every `AppBar` in the app.

### B. Orientation-Aware Background (`AeroBackground`)
- Portrait uses `bckgrnd_vertical`, landscape uses `bckgrnd_horizontal`.
- Subtle drift and breathing per section 6, plus the edge vignette.
- Used behind every non-map screen and behind modal sheets. The Map screen keeps the map as its background.

### C. Glass Orb Dock (`AeroOrbDock`, `AeroOrbButton`)
- The six map actions (Filters, Walk, Pin, Scan, Storage, Settings) sit in a floating smoked-glass and chrome dock.
- Each orb renders its inactive base image; on press or while active it cross-fades to the active base with an outer `crimsonPulse` bloom and a 0.95 press scale.
- The label is drawn by the app on the lower dark part of the orb, single line, scaled down to fit, with a dark text shadow. All orbs share one size; in landscape the dock may become a vertical rail.

### D. Car-Radio / VFD Walk Deck (`AeroCarRadioDeck`)
The Walk screen is an automotive head unit with a vintage VFD spectrum receiver.
1. **Head-unit faceplate:** brushed gunmetal and chrome with corner hex-screw accents and a glossy acrylic lens reflection.
2. **Rotary knob (`AeroRotaryKnob`), left:** metallic radial-brushed dial with a glowing Crimson Pulse halo ring and tick marks. It sets the **microphone calibration offset** from -10 dB to +10 dB in 0.5 dB steps. The value is shown on the dial and saved in Settings. Drag in a circle or vertically to turn; double-tap resets to 0.
3. **VFD readout well, center:** large segmented `LEQ dB` numerals (color follows the level: emerald, amber, crimson), `MIN` / `MAX`, and the `00:00:00` session timer.
4. **Transport keys, right:** rectangular hardware keys with red LED backlit icons that depress on tap: `START`, `PAUSE`, `STOP`, always visible and interlocked like a tape deck: idle shows only `START` enabled; `START` latches lit while a walk runs and enables `PAUSE` and `STOP`; `PAUSE` latches lit while paused and resumes when pressed again; `STOP` returns all keys to idle.
5. **LED visualizer (`AeroSpectrumVisualizer`):** a `CustomPainter` modeled on `audio_vis_example.jpeg` (never a static image): dark recessed screen with dot-matrix grid and upper diagonal glare; 24 columns of discrete rounded LED segments; bottom segments emerald, middle amber, top crimson; floating peak-hold dots that fall with gravity. Two live modes, switchable at any time with a hardware toggle on the deck and remembered in Settings:
   - **Spectrum:** columns are frequency bands from an on-device FFT of the microphone signal.
   - **Level history:** columns are the last 24 windowed dB values, newest on the right.
   When the walk is idle or paused the visualizer shows a slow idle breathing pattern.
6. **Telemetry counters, below:** recessed LCD wells for `SAVED` (emerald) and `REJECTED` (crimson).
7. **Status banners** (low battery, weak GPS) appear as smoked-glass strips above the deck.

### E. Glass Sheets, Pills & Hardware Sliders
- **Sheets and modal screens** (Filters, Quick pin, Storage, Settings, Spot detail, dialogs): smoked Blood Lacquer to Obsidian glass over `AeroBackground`, crisp top rim, deep shadow.
- **Hardware slider (`AeroSlider`):** recessed chrome track with a glowing LED fill and a gel thumb; used for the Filters max dB and any numeric setting.
- **Chips and toggles:** recessed smoked-chrome pill when off, glowing Crimson Pulse gel pill when on.
- **Storage capacity bar:** liquid-glow fill from emerald to crimson inside a recessed chrome track.

### F. Splash Screen
- Native Android splash: Obsidian Void background with the brand mark centered (Android 12+ splash API and the legacy splash), generated at build time.
- In-app intro: the brand mark fades and scales in over the background for at most about 1.2 s while startup work completes, then hands over to the router. Skipped when animations are disabled.

### G. Screen Coverage
Every screen uses the header bar and either the map or `AeroBackground`: Map, Walk, Quick pin, Spot detail, Filters sheet, Scan, 3D viewer, Storage, Settings, Permission onboarding.
