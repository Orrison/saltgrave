"""Prepares the pictures generate.py drew in tools/art/raw/ for tools/import-art.mjs.

    uv run --with pillow --with numpy --with scipy tools/art/process.py

Items are cut out of their plain backgrounds and saved with clear surroundings; the lamp core
gets a second, brighter frame so it pulses. The exit is the shaft picture, a floor tile whose
hole the renderer opens up, and a sprite of the lantern hung on a rope. The gem, shell and gauge
are the icons and health bar on the player's view, made at the exact size they are shown. Walls and floors are made to tile, shrunk to the
game's 64 pixels and brought to the brightness the mine's lighting expects. Everything lands
in art/, where the importer packs it into the game.
"""

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance
from scipy import ndimage

HERE = Path(__file__).parent
RAW = HERE / "raw"
ART = HERE.parent.parent / "art"
TEX = 64
ITEM = 512
# The exit rope's sprite, the lantern on it and the top of the lantern's handle, in cells.
ROPE_SPAN = 1.2
LANTERN = 0.27
LANTERN_TOP = 0.66
# The near-black round the icons on the player's view, and the health bar's size in game pixels.
INK = (8, 12, 16)
GAUGE = (72, 14)
# Where the brass frame lies in its picture, and the side of its corners and depth of its rails.
GAUGE_BOX = (133, 246, 892, 765)
GAUGE_CORNER = 54
GAUGE_RAIL = 46

ITEMS = ["flares", "tank", "core"]
TEXTURES = ["salt", "timber", "bulkhead", "vein", "floor", "roof", "shaft"]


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


def cut_out_warm(rgb):
    """True for every pixel of a warm-coloured object on a neutral grey background, leaving the
    gaps between its parts clear. Warmth is measured against brightness, so an uneven background
    and the object's grey shadow both fall away."""
    high = rgb.max(axis=2)
    warmth = np.ptp(rgb, axis=2) / np.maximum(high, 1)
    # Brighter pixels must be warmer to count, since lamplight tints the background while dark
    # metal has little colour. The white-hot middle and the blackest metal have none at all.
    mask = (warmth > 0.06 + high / 1000) | (high > 225) | (high < 48)
    mask = ndimage.binary_opening(mask, iterations=2)
    labels, count = ndimage.label(mask)
    sizes = ndimage.sum(mask, labels, range(1, count + 1))
    mask = labels == (np.argmax(sizes) + 1)
    # Specks missing from the object are filled; anything larger is a real gap.
    labels, count = ndimage.label(~mask)
    sizes = ndimage.sum(~mask, labels, range(1, count + 1))
    return mask | np.isin(labels, 1 + np.flatnonzero(sizes < 600))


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


def exit_rope():
    """Hangs the lantern on a rope that runs from the roof down past the floor into the shaft.
    The square is ROPE_SPAN cells tall, as render.blood draws it."""
    cell = ITEM / ROPE_SPAN
    rgb = load("rope")
    # The straight run of rope above the lamp in its picture, repeated down the whole square.
    top = np.dstack([rgb, cut_out_warm(rgb) * 255]).astype(np.uint8)[10:270, 476:516]
    width = round(0.06 * cell)
    piece = Image.fromarray(top, "RGBA").resize((width, round(260 * width / 40)), Image.LANCZOS)
    square = Image.new("RGBA", (ITEM, ITEM))
    left = (ITEM - width) // 2
    for y in range(0, ITEM, piece.height):
        square.paste(piece, (left, y))
    # Below the floor the rope goes down into the dark.
    rope = np.asarray(square).astype(np.float32)
    fade = np.clip(1 - (np.arange(ITEM) - cell) / (ITEM - cell), 0, 1) * 0.85 + 0.15
    rope[..., :3] *= fade[:, None, None]

    rgb = load("lantern")
    mask = cut_out_warm(rgb)
    ys, xs = np.nonzero(mask)
    box = (slice(ys.min(), ys.max() + 1), slice(xs.min(), xs.max() + 1))
    lamp = Image.fromarray(np.dstack([rgb, mask * 255]).astype(np.uint8)[box], "RGBA")
    height = round(LANTERN * cell)
    lamp = lamp.resize((round(lamp.width * height / lamp.height), height), Image.LANCZOS)
    knot = piece.crop((0, 0, width, round(width * 1.6))).rotate(90, expand=True)
    frames = []
    for gain, lift in ((1, 0), (1.3, 10)):
        lit = np.asarray(lamp).astype(np.float32)
        lit[..., :3] = np.minimum(255, lit[..., :3] * gain + lift)
        frame = Image.fromarray(rope.astype(np.uint8), "RGBA")
        at = round((1 - LANTERN_TOP) * cell)
        frame.alpha_composite(Image.fromarray(lit.astype(np.uint8), "RGBA"), ((ITEM - lamp.width) // 2, at))
        # A turn of rope holds the lantern's handle.
        frame.alpha_composite(knot, ((ITEM - knot.width) // 2, at - knot.height // 3))
        frames.append(np.asarray(frame))
    Image.fromarray(np.concatenate(frames, axis=1), "RGBA").save(ART / "beacon.png", optimize=True)


def shrink(picture, size):
    """Shrinks a picture to game pixels, with the colour and contrast lifted so it still reads."""
    small = picture.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")
    colour = ImageEnhance.Color(small.convert("RGB")).enhance(1.25)
    colour = ImageEnhance.Brightness(ImageEnhance.Contrast(colour).enhance(1.2)).enhance(1.15)
    return np.dstack([np.asarray(colour), np.asarray(small)[..., 3]])


def icon(name, spec, height, spent):
    """An icon `height` pixels tall inside a one pixel dark edge, cut out along the outline in
    assets.json, then a second frame that `spent` recolours for when it is missing or used up."""
    picture = Image.open(RAW / f"{name}.webp").convert("RGB")
    mask = Image.new("L", picture.size)
    ImageDraw.Draw(mask).polygon([tuple(p) for p in spec["outline"]], fill=255)
    picture.putalpha(mask)
    picture = picture.crop(mask.getbbox())
    small = shrink(picture, (round(picture.width * height / picture.height), height))
    solid = np.pad(small[..., 3] >= 110, 1)
    edge = ndimage.binary_dilation(solid) & ~solid
    full = np.pad(small[..., :3], ((1, 1), (1, 1), (0, 0)))
    frames = []
    for rgb in (full, spent(full.astype(np.float32))):
        rgb = np.clip(rgb, 0, 255).astype(np.uint8)
        rgb[edge] = INK
        frames.append(np.dstack([rgb, (solid | edge) * 255]).astype(np.uint8))
    Image.fromarray(np.concatenate(frames, axis=1), "RGBA").save(ART / f"{name}.png", optimize=True)


def empty_setting(rgb):
    """The gem's brass setting, tarnished, with nothing but dark violet inside."""
    grey = rgb.mean(axis=2, keepdims=True)
    brass = rgb[..., :1] > rgb[..., 2:] + 20
    return np.where(brass, (rgb * 0.5 + grey * 0.5) * 0.62, grey * 0.16 + np.array([20, 12, 30]))


def spent_shell(rgb):
    grey = rgb.mean(axis=2, keepdims=True)
    return (rgb * 0.4 + grey * 0.6) * 0.5


def gauge():
    """The health bar's empty frame: the painted frame's corners, with its rails cut short
    between them, around a dark slot that render.blood fills from (6, 4) to (66, 10)."""
    frame = Image.open(RAW / "gauge.webp").convert("RGB")
    left, top, right, bottom = GAUGE_BOX
    corner = GAUGE_CORNER
    w, h = GAUGE
    rail = GAUGE_RAIL
    out = Image.new("RGBA", GAUGE, (*INK, 255))

    def place(box, x, y, across, down):
        out.paste(Image.fromarray(shrink(frame.crop(box).convert("RGBA"), (across, down)), "RGBA"), (x, y))

    # Inside the dark edge, rails are 2 pixels deep, ends 4 pixels wide and corners 5 by 5.
    place((left + corner, top, right - corner, top + rail), 1, 1, w - 2, 2)
    place((left + corner, bottom - rail, right - corner, bottom), 1, h - 3, w - 2, 2)
    place((left, top + corner, left + rail, bottom - corner), 1, 3, 4, h - 6)
    place((right - rail, top + corner, right, bottom - corner), w - 5, 3, 4, h - 6)
    for x, across in ((1, left), (w - 6, right - corner)):
        for y, down in ((1, top), (h - 6, bottom - corner)):
            place((across, down, across + corner, down + corner), x, y, 5, 5)
    out.save(ART / "gauge.png", optimize=True)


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
    icon("gem", specs["gem"], 17, empty_setting)
    icon("shell", specs["shell"], 17, spent_shell)
    gauge()
    for name in ("gem", "shell", "gauge"):
        print(ART / f"{name}.png")
    exit_rope()
    print(ART / "beacon.png")
    for name in TEXTURES:
        texture(name, specs[name])
        print(ART / f"{name}.png")


if __name__ == "__main__":
    main()
