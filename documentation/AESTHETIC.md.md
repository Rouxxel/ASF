# AESTHETICS.md — Dark Frutiger Aero ("Obsidian Aero")

## 1. Visual Direction & Philosophy
This design language merges the tactile, optimistic depth of mid-2000s **Frutiger Aero** (Windows Vista/7 Aero Glass, early WMP skins, glossy 3D renders) with a high-contrast, nocturnal **Dark Obsidian & Crimson** palette. 

Instead of flat modern dark mode, surfaces are treated like **smoked obsidian glass**, **liquid mercury**, and **lacquered resin**. Every interactive component should feel physical, volumetric, and illuminated from within—pairing pitch-black specular reflections with razor-sharp light rims and vibrant emissive accents.

---

## 2. Core 4-Color Palette

| Role | Name | Hex | RGB | Usage |
| :--- | :--- | :--- | :--- | :--- |
| **Main** | **Obsidian Void** | `#070709` | `rgb(7, 7, 9)` | Primary app canvas, deep background recesses, high-gloss black surfaces. |
| **Secondary** | **Blood Lacquer** | `#5C0A14` | `rgb(92, 10, 20)` | Glass panel tints, active container fills, rich gradient undertones, card headers. |
| **Accent** | **Crimson Pulse** | `#FF1E38` | `rgb(255, 30, 56)` | Primary CTAs, active tabs, focus rings, progress bars, notification badges. |
| **Extra** | **Phosphor Emerald** | `#00F078` | `rgb(0, 240, 120)` | Secondary telemetry, success states, audio/status indicators, high-contrast data highlights (inspired by glowing visor/WMP LEDs). |

### Supporting Neutrals & Glass Tints (Derived)
* **Pure Specular White (`#FFFFFF` at 8%–45% opacity):** Strictly reserved for top-edge glass bevels, glossy half-moon reflections, and primary body text (`#F2F4F7`).
* **Smoked Chrome (`#1A1D24`):** Metallic widget frames, borders, and inactive controls.
* **Muted Silver (`#9BA1AE`):** Secondary labels, timestamps, and metadata.

---

## 3. Materials, Reflections & Surface Shaders

To capture authentic Frutiger Aero depth without sacrificing dark-mode readability, avoid flat fills. Every container uses a **3-layer glass stack**:

### A. Smoked Aero Glass (Panels, Modals, Sidebars)
* **Base Fill:** `linear-gradient(165deg, rgba(92, 10, 20, 0.35) 0%, rgba(7, 7, 9, 0.85) 100%)`
* **Backdrop Blur:** `backdrop-filter: blur(18px) saturate(160%)`
* **Specular Top Rim:** `1px solid rgba(255, 255, 255, 0.22)` on top/left edges; `1px solid rgba(255, 30, 56, 0.18)` on bottom/right edges.
* **Depth Shadow:** `0 12px 32px rgba(0, 0, 0, 0.85), inset 0 1px 0 rgba(255, 255, 255, 0.25)`

### B. Gel & Glossy Pill Buttons (CTAs, Media Controls)
* **Curved Gloss Overlay:** Apply a hard-edged or softly feathered white-to-transparent gradient (`rgba(255,255,255,0.42)` to `rgba(255,255,255,0.04)`) covering the **top 48%** of the button height to mimic a physical curved lens.
* **Inner Glow (Hover/Active):** `inset 0 0 12px rgba(255, 30, 56, 0.65)` paired with an outer bloom `0 0 16px rgba(255, 30, 56, 0.45)`.

### C. Liquid Chrome & Brushed Metal Frames (Widgets, Toolbars)
* Inspired by classic Windows Media Player skins and desktop gadgets: use metallic silver-to-charcoal linear gradients (`#3A3F4B` → `#14161B` → `#2B303A`) for outer hardware-style bezels surrounding dark recessed LCD/OLED content screens.

---

## 4. Typography & Readability Rules

Dark glossy UIs fail when text sits directly over high-contrast specular reflections. Enforce strict legibility boundaries:

* **Font Pairing:**
  * **UI & Headings:** *Segoe UI*, *Frutiger*, *Inter*, or *Exo 2* (clean humanist sans-serifs with crisp numerals).
  * **Telemetry / Timers / Badges:** *JetBrains Mono* or *Eurostile* for media counters and status readouts.
* **Text Protection:** Never place body text over an unblurred specular flare. Keep text inside the lower, darker 65% of glass cards or apply subtle dark text-shadows (`0 1px 3px rgba(0, 0, 0, 0.9)`).
* **Contrast Floor:** Primary text (`#F2F4F7`) on `#070709` or `#5C0A14` must maintain at least a **7:1 contrast ratio**. Use **Crimson Pulse (`#FF1E38`)** for interactive links/icons and **Phosphor Emerald (`#00F078`)** for positive metrics so status states are immediately distinguishable at a glance.

---

## 5. Integrating Frutiger Aero Archive Assets

When pulling icons, wallpapers, and UI sprites from the **Frutiger Aero Archive**, adapt bright 2000s assets so they harmonize with the dark obsidian theme rather than looking pasted on:

1. **Skeuomorphic Icons (Vista/7 Era):**
   * Keep the rich 3D glossy icons, glass folders, and orb buttons intact—their vibrant blues, oranges, and greens pop naturally against `#070709`.
   * Add a subtle drop shadow (`drop-shadow(0 4px 8px rgba(0, 0, 0, 0.85))`) so icons feel anchored to the dark glass.
   * For monochrome system icons, recolor to `#F2F4F7` with a faint `#FF1E38` or `#00F078` outer glow on hover.
2. **Abstract 3D Renders & Wallpapers:**
   * Use high-gloss black 3D cubes, dark liquid swirls, or bokeh light streaks as the root viewport background behind translucent Aero panels.
   * If using a brighter classic Aero render (e.g., bright green/cyan swirls), apply `filter: brightness(0.45) contrast(1.25)` or tint it toward `#5C0A14` so foreground glass windows remain crisp.
3. **Desktop Gadgets & Media Widgets:**
   * Frame auxiliary widgets (clocks, system monitors, audio players) with dark metallic bezels, recessed black display screens, and glowing **Phosphor Emerald (`#00F078`)** or **Crimson Pulse (`#FF1E38`)** equalizer bars and LED indicators.

---

## 6. Motion & Micro-Interactions
* **Tactile Press:** Buttons compress slightly on click (`transform: scale(0.97)`) while intensifying their inner emissive glow.
* **Sheen Sweep:** On primary CTA hover, animate a diagonal `45deg` white specular light streak (`rgba(255,255,255,0.35)`) across the glossy surface over `450ms ease-out`.
* **Ambient Pulse:** Active status dots and critical **Crimson Pulse** indicators use a slow, smooth `2.5s` breathing glow rather than harsh blinking.

---

## 7. Quick CSS Token Reference

```css
:root {
  /* Core 4-Color Palette */
  --color-main: #070709;       /* Obsidian Void */
  --color-secondary: #5C0A14;  /* Blood Lacquer */
  --color-accent: #FF1E38;     /* Crimson Pulse */
  --color-extra: #00F078;      /* Phosphor Emerald */

  /* Glass & Specular Surfaces */
  --glass-bg: linear-gradient(165deg, rgba(92, 10, 20, 0.35), rgba(7, 7, 9, 0.88));
  --glass-border-top: rgba(255, 255, 255, 0.24);
  --glass-border-bottom: rgba(255, 30, 56, 0.22);
  --gloss-overlay: linear-gradient(180deg, rgba(255, 255, 255, 0.4) 0%, rgba(255, 255, 255, 0.05) 48%, transparent 49%);

  /* Glows */
  --glow-accent: 0 0 16px rgba(255, 30, 56, 0.5);
  --glow-extra: 0 0 14px rgba(0, 240, 120, 0.45);
}