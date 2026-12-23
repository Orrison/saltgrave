"""Prepares the pictures generate.py drew in tools/art/raw/ for tools/import-art.mjs.

    uv run --with pillow --with numpy --with scipy tools/art/process.py

Items are cut out of their plain backgrounds and saved with clear surroundings; the lamp core
gets a second, brighter frame so it pulses. Walls and floors are made to tile, shrunk to the
game's 64 pixels and brought to the brightness the mine's lighting expects. Everything lands
in art/, where the importer packs it into the game.
"""

import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = Path(__file__).parent
RAW = HERE / "raw"
ART = HERE.parent.parent / "art"
TEX = 64
ITEM = 512

ITEMS = ["flares", "tank", "core"]
TEXTURES = ["salt", "timber", "bulkhead", "vein", "floor", "roof"]


def load(name):
    return np.asarray(Image.open(RAW / f"{name}.webp").convert("RGB")).astype(np.float32)


def cut_out(rgb, tolerance):
    """True for every pixel of the object: whatever differs from the background colour at the
    picture's border and touches the biggest such region."""
    border = np.concatenate([rgb[:6].reshape(-1, 3), rgb[-6:].reshape(-1, 3), rgb[:, :6].reshape(-1, 3), rgb[:, -6:].reshape(-1, 3)])
    background = np.median(border, axis=0)
    # Backgrounds are seldom perfectly flat, so the tolerance grows with how much the border varies.
    spread = np.percentile(np.abs(border - background).max(axis=1), 95)
    mask = np.abs(rgb - background).max(axis=2) > tolerance + spread
    mask = ndimage.binary_opening(mask, iterations=2)
    labels, count = ndimage.label(mask)
    if count:
        sizes = ndimage.sum(mask, labels, range(1, count + 1))
        mask = labels == (np.argmax(sizes) + 1)
    return ndimage.binary_fill_holes(mask)


def trim_square(rgba, size):
    """Crops to the object and centres it, standing on the bottom, in a clear square."""
    ys, xs = np.nonzero(rgba[..., 3])
    crop = rgba[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]
    h, w = crop.shape[:2]
    side = max(h, w)
    square = np.zeros((side, side, 4), np.uint8)
    square[side - h :, (side - w) // 2 : (side - w) // 2 + w] = crop
    return np.asarray(Image.fromarray(square, "RGBA").resize((size, size), Image.LANCZOS))


def item(name, spec):
    rgb = load(name)
    mask = cut_out(rgb, spec.get("tolerance", 18))
    rgba = trim_square(np.dstack([rgb, mask * 255]).astype(np.uint8), ITEM)
    frames = [rgba]
    if spec.get("pulse"):
        bright = rgba.astype(np.float32)
        bright[..., :3] = np.minimum(255, bright[..., :3] * 1.3 + 10)
        frames.append(bright.astype(np.uint8))
    Image.fromarray(np.concatenate(frames, axis=1), "RGBA").save(ART / f"{name}.png", optimize=True)


def tileable(rgb):
    """Blends a picture with itself shifted by half, each weighted to vanish at its own edges,
    so the seams of one copy fall where the other is solid."""
    n = rgb.shape[0]
    ramp = 1 - np.abs(np.linspace(-1, 1, n))
    weight = np.outer(ramp, ramp)[..., None] + 1e-4
    shift = (n // 2, n // 2)
    return (rgb * weight + np.roll(rgb, shift, axis=(0, 1)) * np.roll(weight, shift, axis=(0, 1))) / (
        weight + np.roll(weight, shift, axis=(0, 1))
    )


def texture(name, spec):
    rgb = load(name)
    small = Image.fromarray(rgb.astype(np.uint8)).resize((TEX * 2, TEX * 2), Image.LANCZOS)
    rgb = np.asarray(small).astype(np.float32)
    if spec.get("tile", True):
        rgb = tileable(rgb)
    rgb = np.asarray(Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)).resize((TEX, TEX), Image.LANCZOS)).astype(np.float32)
    # The renderer lights and fogs every wall, so each picture is brought to an even brightness
    # and contrast that sits well in the mine's dark palette.
    mean = rgb.mean()
    rgb = (rgb - mean) * spec.get("contrast", 1.0) + spec.get("level", 110)
    rgba = np.dstack([np.clip(rgb, 0, 255), np.full((TEX, TEX), 255)]).astype(np.uint8)
    Image.fromarray(rgba, "RGBA").save(ART / f"{name}.png", optimize=True)


def main():
    specs = json.loads((HERE / "assets.json").read_text())
    for name in ITEMS:
        item(name, specs[name])
        print(ART / f"{name}.png")
    for name in TEXTURES:
        texture(name, specs[name])
        print(ART / f"{name}.png")


if __name__ == "__main__":
    main()
