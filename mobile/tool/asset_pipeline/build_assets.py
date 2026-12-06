"""Build the bundled raster assets from the design source images.

Reads `documentation/design/` and writes `mobile/assets/images/`.
The output is deterministic: running the script twice produces identical
files (fixed PNG/WebP encoder settings, no metadata or timestamps).

Usage (from the repository root or anywhere):
    python mobile/tool/asset_pipeline/build_assets.py [--preview PATH]
"""

from __future__ import annotations

import argparse
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[3]
SOURCE_DIR = REPO_ROOT / "documentation" / "design"
OUTPUT_DIR = REPO_ROOT / "mobile" / "assets" / "images"

ACTIONS = ("filters", "walk", "pin", "scan", "storage", "settings")
ORB_CENTERS_X = (157, 411, 666, 921, 1175, 1430)
ORB_CENTER_Y = 335
ORB_RADIUS = 122  # Half the side of the square crop.
RIM_SEARCH = 12  # Max pixels the detected center may move from the nominal one.

# Label band inside a crop (rows/columns relative to the crop's top-left).
LABEL_ROW_START = ORB_RADIUS + 20
LABEL_ROW_END = ORB_RADIUS + 80
LABEL_COL_MARGIN = 20
LABEL_MAX_SATURATION = 90
LABEL_MIN_VALUE = 120
LOCAL_SAT_KERNEL = 31
LOCAL_SAT_DROP = 35
SMOOTH_SIGMA = 4.0

# Circular alpha mask: fully opaque inside ALPHA_RADIUS - FEATHER, fading
# to fully transparent at ALPHA_RADIUS.
ALPHA_RADIUS = 121.0
FEATHER = 4.0

SHEETS = (("off", "turned_off_buttons.jpeg"), ("on", "turned_on_buttons.jpeg"))

WEBP_QUALITY = 80
BADGE_SIZE = 256
ICON_SIZE = 1024


def load_bgr(name: str) -> np.ndarray:
    image = cv2.imread(str(SOURCE_DIR / name), cv2.IMREAD_COLOR)
    if image is None:
        raise FileNotFoundError(SOURCE_DIR / name)
    return image


def save_png(rgba_or_rgb: np.ndarray, name: str) -> None:
    """Save an RGB(A) uint8 array as PNG without metadata."""
    Image.fromarray(rgba_or_rgb).save(
        OUTPUT_DIR / name, format="PNG", optimize=False, compress_level=9
    )


def save_webp(rgb: np.ndarray, name: str) -> None:
    Image.fromarray(rgb).save(
        OUTPUT_DIR / name, format="WEBP", quality=WEBP_QUALITY, method=6
    )


def refine_center(sheet: np.ndarray, cx: int, cy: int) -> tuple[int, int]:
    """Snap the nominal center to the detected chrome rim, if one is found."""
    gray = cv2.cvtColor(sheet, cv2.COLOR_BGR2GRAY)
    pad = ORB_RADIUS + RIM_SEARCH + 4
    x0, y0 = max(cx - pad, 0), max(cy - pad, 0)
    roi = cv2.medianBlur(gray[y0 : cy + pad, x0 : cx + pad], 5)
    circles = cv2.HoughCircles(
        roi,
        cv2.HOUGH_GRADIENT,
        dp=1,
        minDist=200,
        param1=120,
        param2=30,
        minRadius=ORB_RADIUS - 14,
        maxRadius=ORB_RADIUS + 4,
    )
    if circles is None:
        return cx, cy
    best = None
    for x, y, _ in circles[0]:
        nx, ny = int(round(x)) + x0, int(round(y)) + y0
        dist = abs(nx - cx) + abs(ny - cy)
        if dist <= RIM_SEARCH and (best is None or dist < best[0]):
            best = (dist, nx, ny)
    return (best[1], best[2]) if best else (cx, cy)


def remove_label(crop: np.ndarray) -> np.ndarray:
    hsv = cv2.cvtColor(crop, cv2.COLOR_BGR2HSV)
    sat, val = hsv[:, :, 1], hsv[:, :, 2]
    mask = np.zeros(crop.shape[:2], np.uint8)
    band = (slice(LABEL_ROW_START, LABEL_ROW_END),
            slice(LABEL_COL_MARGIN, 2 * ORB_RADIUS - LABEL_COL_MARGIN))
    # Text is low-saturation and bright. Anti-aliased glyph edges on the lit
    # orbs are paler than the surrounding glass but above the absolute
    # threshold, so also catch pixels much less saturated than their
    # neighbourhood (median of the saturation channel).
    local_sat = cv2.medianBlur(sat, LOCAL_SAT_KERNEL).astype(np.int16)
    bright = val[band] > LABEL_MIN_VALUE
    absolute = sat[band] < LABEL_MAX_SATURATION
    relative = sat[band].astype(np.int16) < local_sat[band] - LOCAL_SAT_DROP
    mask[band] = ((absolute | relative) & bright).astype(np.uint8) * 255
    mask = cv2.dilate(mask, np.ones((5, 5), np.uint8), iterations=2)
    filled = cv2.inpaint(crop, mask, 7, cv2.INPAINT_TELEA)
    # Smooth the filled area so inpainting streaks do not read as text.
    blurred = cv2.GaussianBlur(filled, (0, 0), SMOOTH_SIGMA)
    weight = cv2.GaussianBlur(mask.astype(np.float32) / 255.0, (0, 0), SMOOTH_SIGMA)
    weight = weight[:, :, None]
    blended = filled.astype(np.float32) * (1.0 - weight) + blurred * weight
    return np.clip(np.round(blended), 0, 255).astype(np.uint8)


def circular_alpha(size: int, radius: float, feather: float) -> np.ndarray:
    center = (size - 1) / 2.0
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float64)
    dist = np.sqrt((xx - center) ** 2 + (yy - center) ** 2)
    alpha = np.clip((radius - dist) / feather, 0.0, 1.0)
    return np.round(alpha * 255.0).astype(np.uint8)


def build_orbs() -> list[tuple[str, np.ndarray]]:
    size = 2 * ORB_RADIUS
    alpha = circular_alpha(size, ALPHA_RADIUS, FEATHER)
    outputs = []
    for state, sheet_name in SHEETS:
        sheet = load_bgr(sheet_name)
        for action, nominal_x in zip(ACTIONS, ORB_CENTERS_X):
            cx, cy = refine_center(sheet, nominal_x, ORB_CENTER_Y)
            crop = sheet[cy - ORB_RADIUS : cy + ORB_RADIUS,
                         cx - ORB_RADIUS : cx + ORB_RADIUS].copy()
            clean = remove_label(crop)
            rgba = np.dstack([cv2.cvtColor(clean, cv2.COLOR_BGR2RGB), alpha])
            name = f"orb_{state}_{action}.png"
            save_png(rgba, name)
            outputs.append((name, rgba))
    return outputs


def build_backgrounds() -> None:
    for orientation in ("vertical", "horizontal"):
        bgr = load_bgr(f"bckgrnd_{orientation}.jpeg")
        save_webp(cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB), f"bckgrnd_{orientation}.webp")


def build_brand() -> None:
    rgb = cv2.cvtColor(load_bgr("asf_init_icon.jpeg"), cv2.COLOR_BGR2RGB)
    side = min(rgb.shape[:2])
    top = (rgb.shape[0] - side) // 2
    left = (rgb.shape[1] - side) // 2
    square = rgb[top : top + side, left : left + side]
    icon = cv2.resize(square, (ICON_SIZE, ICON_SIZE), interpolation=cv2.INTER_AREA)
    save_png(icon, "asf_init_icon.png")
    badge = cv2.resize(square, (BADGE_SIZE, BADGE_SIZE), interpolation=cv2.INTER_AREA)
    alpha = circular_alpha(BADGE_SIZE, BADGE_SIZE / 2.0 - 1.0, 2.0)
    save_png(np.dstack([badge, alpha]), "asf_badge.png")


def write_preview(orbs: list[tuple[str, np.ndarray]], path: Path) -> None:
    """Contact sheet of all orbs over a checkerboard (two rows: off, on)."""
    size = 2 * ORB_RADIUS
    gap = 12
    cols = len(ACTIONS)
    width = cols * size + (cols + 1) * gap
    height = 2 * size + 3 * gap
    yy, xx = np.mgrid[0:height, 0:width]
    checker = np.where(((xx // 16) + (yy // 16)) % 2 == 0, 60, 90).astype(np.uint8)
    canvas = Image.fromarray(np.dstack([checker] * 3 + [np.full_like(checker, 255)]))
    for index, (_, rgba) in enumerate(orbs):
        row, col = divmod(index, cols)
        x = gap + col * (size + gap)
        y = gap + row * (size + gap)
        tile = Image.fromarray(rgba)
        canvas.alpha_composite(tile, (x, y))
    canvas.convert("RGB").save(path, format="PNG")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview", type=Path, help="Write an orb contact sheet here.")
    args = parser.parse_args()
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    orbs = build_orbs()
    build_backgrounds()
    build_brand()
    if args.preview:
        write_preview(orbs, args.preview)
    print(f"Wrote {len(orbs) + 4} files to {OUTPUT_DIR}")


if __name__ == "__main__":
    main()
