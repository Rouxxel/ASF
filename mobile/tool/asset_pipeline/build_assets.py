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

# Brand mark cut-out (asf_mark.png, asf_badge.png, Android 12 splash icon).
MARK_BORDER_BAND = 24  # Border band (px) sampled for the backdrop color.
MARK_DIST_SIGMA = 1.0  # Smoothing of the color distance against JPEG noise.
MARK_ALPHA_LOW = 4.0  # Distance with alpha 0 (border noise is below ~6).
MARK_ALPHA_HIGH = 22.0  # Distance with alpha 1.
MARK_COMPONENT_THRESHOLD = 12.0  # Hard threshold for the connected component.
MARK_HOLE_MIN_DISTANCE = 6.0  # Enclosed holes darker than this stay clear.
MARK_EDGE = 3  # Width (px) of the soft edge band around the solid shape.
MARK_FEATHER_SIGMA = 1.0
MARK_CONTENT_FRACTION = 0.92  # Content bounding box share of the canvas side.
SPLASH12_SIZE = 1152
SPLASH12_CIRCLE_FRACTION = 0.64  # Android 12 shows a circle of 2/3 the side.
SPLASH_DIR = REPO_ROOT / "mobile" / "assets" / "splash"
OBSIDIAN_VOID = (0x07, 0x07, 0x09)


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


def key_out_background(rgb: np.ndarray) -> np.ndarray:
    """Return straight RGBA float32 (0..1) with the near-black backdrop removed.

    1. The backdrop color is the per-channel median of a border band.
    2. Alpha ramps with the (lightly smoothed) color distance to it.
    3. Only the largest connected foreground component is kept. Its enclosed
       holes are filled (forced opaque) unless they look like backdrop, so the
       dark glass inside the sphere stays while the gaps between the rings and
       the sphere become transparent.
    4. The alpha is feathered and the edge colors are un-matted against the
       backdrop so no dark halo remains on other backgrounds.
    """
    img = rgb.astype(np.float32)
    b = MARK_BORDER_BAND
    band = np.concatenate(
        [img[:b].reshape(-1, 3), img[-b:].reshape(-1, 3),
         img[:, :b].reshape(-1, 3), img[:, -b:].reshape(-1, 3)]
    )
    backdrop = np.median(band, axis=0)
    dist = np.sqrt(((img - backdrop) ** 2).sum(axis=2))
    dist = cv2.GaussianBlur(dist, (0, 0), MARK_DIST_SIGMA)
    ramp = np.clip((dist - MARK_ALPHA_LOW) / (MARK_ALPHA_HIGH - MARK_ALPHA_LOW), 0.0, 1.0)

    hard = (dist > MARK_COMPONENT_THRESHOLD).astype(np.uint8)
    count, labels, stats, _ = cv2.connectedComponentsWithStats(hard, connectivity=8)
    if count < 2:
        raise ValueError("No foreground found in the brand mark source")
    largest = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
    solid = (labels == largest).astype(np.uint8)

    height, width = solid.shape
    count, labels, stats, _ = cv2.connectedComponentsWithStats(1 - solid, connectivity=4)
    for index in range(1, count):
        x, y, w, h, _ = stats[index]
        if x == 0 or y == 0 or x + w == width or y + h == height:
            continue  # Outside background, not a hole.
        hole = labels == index
        if float(dist[hole].mean()) >= MARK_HOLE_MIN_DISTANCE:
            solid[hole] = 1

    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * MARK_EDGE + 1,) * 2)
    core = cv2.erode(solid, kernel).astype(np.float32)
    region = cv2.dilate(solid, kernel).astype(np.float32)
    alpha = np.maximum(ramp * region, core)
    alpha = np.clip(cv2.GaussianBlur(alpha, (0, 0), MARK_FEATHER_SIGMA), 0.0, 1.0)
    alpha[alpha < 1.0 / 255.0] = 0.0
    alpha *= region  # Keep the feather from leaking into the backdrop.

    safe = np.maximum(alpha, 1e-6)[:, :, None]
    color = (img - backdrop * (1.0 - alpha[:, :, None])) / safe
    color = np.clip(color, 0.0, 255.0) / 255.0
    color[alpha == 0.0] = 0.0
    return np.dstack([color, alpha]).astype(np.float32)


def resize_rgba(rgba: np.ndarray, size: int) -> np.ndarray:
    """Resize straight float RGBA through premultiplied alpha (no fringes)."""
    premul = rgba.copy()
    premul[:, :, :3] *= premul[:, :, 3:4]
    interp = cv2.INTER_AREA if size < rgba.shape[0] else cv2.INTER_CUBIC
    out = np.clip(cv2.resize(premul, (size, size), interpolation=interp), 0.0, 1.0)
    alpha = out[:, :, 3:4]
    out[:, :, :3] = np.where(alpha > 0, out[:, :, :3] / np.maximum(alpha, 1e-6), 0.0)
    return np.clip(out, 0.0, 1.0)


def pad_square(rgba: np.ndarray, content_fraction: float, circle: bool) -> np.ndarray:
    """Trim to the opaque content and center it on a square transparent canvas.

    The content's bounding box (or, when [circle] is set, its bounding circle
    around the box center) takes [content_fraction] of the canvas side.
    """
    ys, xs = np.nonzero(rgba[:, :, 3] > 0)
    top, bottom, left, right = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    content = rgba[top:bottom, left:right]
    h, w = content.shape[:2]
    if circle:
        cy, cx = (h - 1) / 2.0, (w - 1) / 2.0
        cys, cxs = np.nonzero(content[:, :, 3] > 0)
        extent = 2.0 * float(np.sqrt((cys - cy) ** 2 + (cxs - cx) ** 2).max())
    else:
        extent = float(max(h, w))
    side = max(int(np.ceil(extent / content_fraction)), h, w)
    side += (side - h) % 2  # Even padding on both axes keeps it centered.
    side += (side - w) % 2
    canvas = np.zeros((side, side, 4), np.float32)
    y0, x0 = (side - h) // 2, (side - w) // 2
    canvas[y0 : y0 + h, x0 : x0 + w] = content
    return canvas


def to_png_rgba(rgba: np.ndarray) -> np.ndarray:
    out = np.round(rgba * 255.0).astype(np.uint8)
    out[out[:, :, 3] == 0, :3] = 0
    return out


def build_brand() -> np.ndarray:
    rgb = cv2.cvtColor(load_bgr("asf_init_icon.jpeg"), cv2.COLOR_BGR2RGB)
    side = min(rgb.shape[:2])
    top = (rgb.shape[0] - side) // 2
    left = (rgb.shape[1] - side) // 2
    square = rgb[top : top + side, left : left + side]
    icon = cv2.resize(square, (ICON_SIZE, ICON_SIZE), interpolation=cv2.INTER_AREA)
    save_png(icon, "asf_init_icon.png")

    keyed = key_out_background(square)
    mark = resize_rgba(pad_square(keyed, MARK_CONTENT_FRACTION, circle=False), ICON_SIZE)
    save_png(to_png_rgba(mark), "asf_mark.png")
    badge = resize_rgba(mark, BADGE_SIZE)
    save_png(to_png_rgba(badge), "asf_badge.png")
    # Android 12+ masks the splash icon to a circle of 2/3 of the canvas side.
    splash12 = pad_square(keyed, SPLASH12_CIRCLE_FRACTION, circle=True)
    splash12 = to_png_rgba(resize_rgba(splash12, SPLASH12_SIZE))
    SPLASH_DIR.mkdir(parents=True, exist_ok=True)
    Image.fromarray(splash12).save(
        SPLASH_DIR / "asf_mark_android12.png", format="PNG", optimize=False, compress_level=9
    )
    return mark


def write_mark_preview(mark: np.ndarray, path: Path) -> None:
    """Mark over Obsidian Void (left) and over the vertical background (right)."""
    size = mark.shape[0]
    void = np.zeros((size, size, 3), np.float32)
    void[:] = np.array(OBSIDIAN_VOID, np.float32) / 255.0
    bg = cv2.imread(str(OUTPUT_DIR / "bckgrnd_vertical.webp"), cv2.IMREAD_COLOR)
    bg = cv2.cvtColor(bg, cv2.COLOR_BGR2RGB)
    scale = size / min(bg.shape[:2])
    bg = cv2.resize(bg, (int(round(bg.shape[1] * scale)), int(round(bg.shape[0] * scale))),
                    interpolation=cv2.INTER_AREA)
    y0, x0 = (bg.shape[0] - size) // 2, (bg.shape[1] - size) // 2
    bg = bg[y0 : y0 + size, x0 : x0 + size].astype(np.float32) / 255.0
    alpha = mark[:, :, 3:4]
    tiles = [mark[:, :, :3] * alpha + under * (1.0 - alpha) for under in (void, bg)]
    sheet = np.concatenate(tiles, axis=1)
    Image.fromarray(np.round(sheet * 255.0).astype(np.uint8)).save(path, format="PNG")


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
    parser.add_argument(
        "--mark-preview", type=Path,
        help="Write the brand mark over Obsidian Void and the background here.",
    )
    args = parser.parse_args()
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    orbs = build_orbs()
    build_backgrounds()
    mark = build_brand()
    if args.preview:
        write_preview(orbs, args.preview)
    if args.mark_preview:
        write_mark_preview(mark, args.mark_preview)
    print(f"Wrote {len(orbs) + 5} files to {OUTPUT_DIR} and 1 to {SPLASH_DIR}")


if __name__ == "__main__":
    main()
