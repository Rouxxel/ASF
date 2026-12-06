# Asset pipeline

`build_assets.py` turns the design source images in `documentation/design/`
into the bundled raster assets in `mobile/assets/images/`. Provenance notes are
in `documentation/ASSETS.md`.

Requirements: Python 3, `opencv-python` (4.x), `Pillow`, `numpy`.

Run from anywhere:

    python mobile/tool/asset_pipeline/build_assets.py
    python mobile/tool/asset_pipeline/build_assets.py --preview /tmp/orbs.png

`--preview` also writes a contact sheet of all orbs over a checkerboard for a
visual check. Do not commit it.

## Outputs

| File | Source | Processing |
| :--- | :--- | :--- |
| `orb_off_<action>.png` | `turned_off_buttons.jpeg` | 244 px square crop per orb, label removed, circular alpha |
| `orb_on_<action>.png` | `turned_on_buttons.jpeg` | same as above |
| `bckgrnd_vertical.webp` | `bckgrnd_vertical.jpeg` | WebP, quality 80 |
| `bckgrnd_horizontal.webp` | `bckgrnd_horizontal.jpeg` | WebP, quality 80 |
| `asf_init_icon.png` | `asf_init_icon.jpeg` | 1024 px opaque square PNG for launcher icon generation |
| `asf_mark.png` | `asf_init_icon.jpeg` | 1024 px, background keyed out, trimmed and centered; legacy splash and in-app intro |
| `asf_badge.png` | `asf_mark.png` | 256 px downscale of the mark, header badge |
| `../splash/asf_mark_android12.png` | `asf_mark.png` | 1152 px, mark fits a circle of 64% of the side (Android 12+ splash mask); not bundled |

Actions, left to right on each sheet: `filters, walk, pin, scan, storage, settings`.

## Orb processing

1. Nominal centers are x = 157, 411, 666, 921, 1175, 1430 and y = 335 with a
   crop radius of 122 px. Each center is snapped to the chrome rim found by a
   Hough circle search, only if it lies within 12 px of the nominal center.
2. The baked label is masked in the label band (crop rows r+20 to r+80, columns
   20 to 2r-20): bright pixels (HSV value > 120) that are either unsaturated
   (saturation < 90) or at least 35 below the local median saturation (this
   catches the pale glyph edges on the lit orbs). The mask is dilated (5x5,
   twice), filled with `cv2.inpaint` (radius 7, `INPAINT_TELEA`) and the filled
   area is softened with a Gaussian blur blended through the blurred mask.
3. A feathered circular alpha mask (radius 121 px, 4 px feather) makes the
   background transparent. The icon is kept.

## Brand mark processing

1. The backdrop color is the median of a 24 px border band. Alpha ramps from 0
   to 1 as the color distance to it (Gaussian sigma 1) goes from 4 to 22.
2. Only the largest connected component above distance 12 is kept. Enclosed
   holes are made opaque (dark glass inside the sphere) unless their mean
   distance is below 6 (backdrop seen between the rings and the sphere).
3. The shape is opaque 3 px inside its outline and soft in a 3 px band around
   it, feathered with a sigma 1 blur. Edge colors are un-matted against the
   backdrop so no dark halo shows on other backgrounds.
4. The result is trimmed, centered (content 92% of the side) and resized
   through premultiplied alpha.

`--mark-preview PATH` writes the mark over `#070709` and over the vertical
background for a visual check. Do not commit it. After regenerating, run
`dart run flutter_native_splash:create` in `mobile/`.

## Determinism

Running the script twice produces identical bytes: PNGs are written by Pillow
with `compress_level=9` and no metadata, WebP with fixed quality and `method=6`.
If you change any constant, regenerate all files and review the preview.
