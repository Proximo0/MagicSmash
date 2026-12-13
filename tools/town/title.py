#!/usr/bin/env python3
"""Paints the title screen's scene: the first town at night, seen from across its river.

    title.py ART_FRONT ART_BACK OUT_DIR [PREVIEW.png]

ART_FRONT and ART_BACK hold the village's pictures built smaller for the title, each with its .json:
    VILLAGE=1 SCALE=0.7  python3 -I tools/char3d/build_town.py -- RAW ART_FRONT hearth smith well lamp crates merchants trade
    VILLAGE=1 SCALE=0.55 python3 -I tools/char3d/build_town.py -- RAW ART_BACK  to_hall bank cottage_b post market jeweller
                                             palisade palisade_b tree_pine tree_pine_b tree_oak tree_oak_b tree_birch
(two scratch folders, not the game's art folder: the game's own village pictures are the same models at SCALE 1)
OUT_DIR is realm/client/ui/title. Writes there, each layer LAYER_W wide (wider than the 960 px canvas: the layers slide
past each other as the view drifts) and cropped to the rows it uses:
    ridge.png         the far hills the horde walks (its top line is in the data)
    forest.png        the wood behind the wall, sinking into mist
    back.png          the palisade and the far row of houses, as the night lights them with the fires burning low
    front.png         the great hall, the smithy, the stalls and the quay, the same
    back_fire.png, front_fire.png   those two with the fires burning high (the client fades between, flickering)
    fire.png          the flames' looping frames (the hall's hearth, its torches, the forge)
    title.json        where each layer sits, the ridge's line, every light's place

numpy and Pillow only; seeded, so the same pictures give the same title."""
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from fx import FRAMES, flame_frames  # noqa: E402
from paint import COBBLE, JOINT, KERB, WALL, ALGAE, fbm, ramp  # noqa: E402

LAYER_W, CANVAS_H = 1100, 540
MID = LAYER_W // 2
WATERLINE = 414                      # canvas y of the water's edge (the quay wall's foot)
FRONT_Y, BACK_Y, WALL_Y = 404, 386, 374
# The night's colours (tools/town/preview.py and village_night.gdshader use the same).
MOON = np.array((0.42, 0.5, 0.76), np.float32)
FIRE = np.array((1.0, 0.72, 0.42), np.float32)
LAMP = np.array((1.0, 0.82, 0.54), np.float32)
PANE = np.array((1.0, 0.78, 0.48), np.float32)

# The far hills' colour (the horde that walks them is drawn in it too: the data carries it to the client).
RIDGE = (17, 21, 37)

# (id, x, flip) along each row, left to right; x is the picture's ground point in layer px.
FRONT = [("smith", 96, False), ("well", 352, False), ("lamp", 394, False), ("hearth", MID, False),
         ("lamp", 706, True), ("crates", 750, False), ("merchants", 902, False), ("trade", 1052, True)]
BACK = [("to_hall", 70, False), ("bank", 262, False), ("cottage_b", 378, False), ("post", 722, False),
        ("market", 880, False), ("jeweller", 1040, True)]
TREES = ("tree_pine", "tree_pine_b", "tree_pine", "tree_oak", "tree_pine_b", "tree_oak_b", "tree_pine", "tree_birch")
# The flames the client plays, by size: frame width and height in px.
FLAMES = {"big": (50, 60, 0.0), "small": (13, 19, 0.0), "forge": (30, 14, 1.0)}


def load(art, pid):
    im = np.asarray(Image.open(art / ("ui_village_%s.png" % pid)).convert("RGBA")).astype(np.float32) / 255.0
    meta = json.loads((art / ("ui_village_%s.json" % pid)).read_text())
    return im, meta


def paste(canvas, im, left, top):
    """Alpha-over of an RGBA float picture onto an RGBA float canvas (straight alpha)."""
    h, w = im.shape[:2]
    x0, y0 = max(left, 0), max(top, 0)
    x1, y1 = min(left + w, canvas.shape[1]), min(top + h, canvas.shape[0])
    if x1 <= x0 or y1 <= y0:
        return
    src = im[y0 - top:y1 - top, x0 - left:x1 - left]
    dst = canvas[y0:y1, x0:x1]
    a = src[..., 3:4]
    dst[..., :3] = src[..., :3] * a + dst[..., :3] * (1 - a)
    dst[..., 3:4] = a + dst[..., 3:4] * (1 - a)


def stand(canvas, art, row, base_y, lights):
    """Stands a row of pictures on base_y and notes where their lights fall (layer px)."""
    for pid, x, flip in row:
        im, meta = load(art, pid)
        ox, oy = meta["origin"]
        if flip:
            im = im[:, ::-1]
            ox = im.shape[1] - ox
        left, top = int(round(x - ox)), int(round(base_y - oy))
        paste(canvas, im, left, top)
        for kind, ax, ay, size in meta.get("anchors", []):
            if flip:
                ax = im.shape[1] - ax
            lights.append((kind, left + ax, top + ay, size, pid))


def glow(xx, yy, x, y, r, squash=1.0):
    return 1.0 / (1.0 + ((xx - x) / r) ** 2 + ((yy - y) / (r * squash)) ** 2)


def light_row(canvas, lights, base_y, hall_fire, spill):
    """The row as the night lights it, twice: with the fires burning low and burning high (the client fades between
    the two as they flicker). RGBA float each."""
    h, w = canvas.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    height = np.clip((base_y - yy) / 170.0, 0.0, 1.0)
    steady = MOON[None, None, :] * (0.44 + 0.4 * height)[..., None]
    fire = np.zeros((h, w, 3), np.float32)
    fx, fy = hall_fire
    fire += FIRE * (spill * 1.25 * glow(xx, yy, fx, fy - 6, 118.0 if spill == 1.0 else 190.0, 0.62))[..., None]
    for kind, x, y, size, _pid in lights:
        if kind == "window":
            steady += PANE * (0.95 * glow(xx, yy, x, y, max(4.0, size * 0.85)) ** 1.5)[..., None]
        elif kind == "lantern":
            steady += LAMP * (1.0 * glow(xx, yy, x, y + 4, 15.0) ** 1.3)[..., None]
        elif kind == "torch":
            fire += FIRE * (1.0 * glow(xx, yy, x, y, 17.0) ** 1.3)[..., None]
        elif kind == "forge":
            fire += FIRE * (1.2 * glow(xx, yy, x, y, 34.0, 0.8) ** 1.2)[..., None]
    rgb = canvas[..., :3]
    low = np.clip(rgb * np.clip(steady + 0.66 * fire, 0.0, 1.35), 0.0, 1.0)
    high = np.clip(rgb * np.clip(steady + 1.04 * fire, 0.0, 1.35), 0.0, 1.0)
    return np.dstack([low, canvas[..., 3]]), np.dstack([high, canvas[..., 3]])


def ground_strip(rng, canvas, y0, y1, cols, joint):
    """Flat stones between two rows of houses: wide, shallow, in courses that break joint."""
    w = canvas.shape[1]
    for y in range(y0, y1):
        course = (y - y0) // 4
        xs = np.arange(w)
        stone = (xs + course * 7) // 13
        tone = (stone * 2654435761 % 97) / 97.0
        row = ramp(tone.astype(np.float32) * 0.75 + rng.random(w).astype(np.float32) * 0.25, cols).astype(np.float32) / 255.0
        edge = ((xs + course * 7) % 13 == 0) | ((y - y0) % 4 == 3)
        row = np.where(edge[:, None], np.array(joint, np.float32) / 255.0, row)
        canvas[y, :, :3] = row
        canvas[y, :, 3] = 1.0


def save(img, path):
    """Crops an RGBA float canvas to the rows it uses; returns the first row."""
    rows = np.nonzero(img[..., 3].max(axis=1) > 0)[0]
    y0, y1 = int(rows.min()), int(rows.max()) + 1
    Image.fromarray(np.clip(img[y0:y1] * 255.0 + 0.5, 0, 255).astype(np.uint8), "RGBA").save(path, optimize=True)
    return y0


def ridge_line(rng):
    """The far hills' top, canvas y for every layer x: high at the sides, a saddle behind the hall."""
    x = np.arange(LAYER_W, dtype=np.float32)
    y = 190.0 + 13.0 * np.sin(x / 150.0 + 0.9) + 7.0 * np.sin(x / 57.0 + 2.2) + 30.0 * np.exp(-((x - MID) / 190.0) ** 2)
    y += (fbm(rng, 1, LAYER_W, 40, 3)[0] - 0.5) * 9.0
    return np.round(y).astype(int)


def paint_ridge(rng, line):
    img = np.zeros((CANVAS_H, LAYER_W, 4), np.float32)
    yy = np.arange(CANVAS_H, dtype=np.float32)[:, None]
    depth = yy - line[None, :].astype(np.float32)
    body = np.array(RIDGE, np.float32) / 255.0
    low = np.array((24, 29, 48), np.float32) / 255.0
    rim = np.array((40, 48, 80), np.float32) / 255.0
    k = np.clip(depth / 110.0, 0.0, 1.0)[..., None]
    col = body * (1 - k) + low * k                                   # mist gathers where the hills meet the wood
    col = np.where((depth < 1.0)[..., None], rim, col)
    inside = (depth >= 0) & (yy < 400)
    img[..., :3] = np.where(inside[..., None], col, 0.0)
    img[..., 3] = inside
    # a few dead trees against the sky: a trunk, two or three bare boughs
    for _ in range(9):
        x = int(rng.integers(20, LAYER_W - 20))
        if abs(x - MID) < 150:
            continue
        top = int(line[x]) - int(rng.integers(9, 17))
        for y in range(top, int(line[x]) + 1):
            img[y, x] = (*body, 1.0)
        for _b in range(int(rng.integers(2, 4))):
            by = int(rng.integers(top + 1, top + 8))
            side = 1 if rng.random() < 0.5 else -1
            for d in range(1, int(rng.integers(3, 7))):
                img[by - d // 2, x + side * d] = (*body, 1.0)
    return img


def paint_forest(rng, art):
    """Two ranks of trees as near-silhouettes; the far rank smaller and deeper in the mist."""
    img = np.zeros((CANVAS_H, LAYER_W, 4), np.float32)
    mist = np.array((24, 30, 48), np.float32) / 255.0
    for rank, (scale, base, gap, shade, haze) in enumerate(((0.72, 350, 40, 0.16, 0.42), (0.95, 376, 62, 0.2, 0.12))):
        x = -20 + int(rng.integers(0, gap))
        while x < LAYER_W + 20:
            pid = TREES[int(rng.integers(0, len(TREES)))]
            im, meta = load(art, pid)
            ph, pw = im.shape[:2]
            sw, sh = max(2, int(pw * scale)), max(2, int(ph * scale))
            small = np.asarray(Image.fromarray((im * 255).astype(np.uint8), "RGBA").resize((sw, sh), Image.NEAREST)).astype(np.float32) / 255.0
            if rng.random() < 0.5:
                small = small[:, ::-1]
            # moonlit: the picture's own shading, most of it lost to the dark, then the mist of its rank
            small[..., :3] = small[..., :3] * MOON * shade * 1.5 * (1 - haze) + mist * haze
            small[..., 3] = (small[..., 3] > 0.5).astype(np.float32)
            b = base + int(rng.integers(-5, 6))
            paste(img, small, x - sw // 2, b - int(meta["origin"][1] * scale))
            x += gap + int(rng.integers(-gap // 3, gap // 3 + 1))
    # ground mist: the trees' feet fade into it
    yy = np.arange(CANVAS_H, dtype=np.float32)[:, None, None]
    k = np.clip((yy - 290.0) / 90.0, 0.0, 1.0) * 0.6
    img[..., :3] = img[..., :3] * (1 - k) + mist * k
    floor = (np.arange(CANVAS_H)[:, None] >= 356) & (np.arange(CANVAS_H)[:, None] < 392)
    img[..., :3] = np.where(floor[..., None] & (img[..., 3:4] < 0.5), mist * 0.8, img[..., :3])
    img[..., 3] = np.where(floor, 1.0, img[..., 3])
    return img


def fire_strip(rng):
    rows, layout, y = [], {}, 0
    for name, (fw, fh, bed) in FLAMES.items():
        rows.append(np.concatenate(flame_frames(rng, fw, fh, bed), axis=1))
        layout[name] = [y, fw, fh, FRAMES]
        y += fh
    w = max(r.shape[1] for r in rows)
    strip = np.zeros((y, w, 4), np.uint8)
    yy = 0
    for r in rows:
        strip[yy:yy + r.shape[0], :r.shape[1]] = r
        yy += r.shape[0]
    return Image.fromarray(strip, "RGBA"), layout


def main():
    art_f, art_b, out = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
    preview = Path(sys.argv[4]) if len(sys.argv) > 4 else None
    out.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(1212)

    line = ridge_line(rng)
    ridge = paint_ridge(rng, line)
    forest = paint_forest(rng, art_b)

    # ---- the far row: the palisade, then the houses before it, on trodden earth
    back = np.zeros((CANVAS_H, LAYER_W, 4), np.float32)
    back_lights = []
    k = 0
    x = -30
    while x < LAYER_W + 80:
        stand(back, art_b, [("palisade_b" if k % 3 == 1 else "palisade", x, False)], WALL_Y, [])
        x += 138
        k += 1
    ground_strip(rng, back, WALL_Y, BACK_Y + 4, [(40, 34, 28), (48, 40, 32), (56, 47, 37)], (30, 26, 22))
    stand(back, art_b, BACK, BACK_Y, back_lights)

    # ---- the near row: cobbles down to the quay, the hall and the trades, the quay's wall
    front = np.zeros((CANVAS_H, LAYER_W, 4), np.float32)
    front_lights = []
    ground_strip(rng, front, BACK_Y + 2, FRONT_Y + 2, COBBLE, JOINT)
    stand(front, art_f, FRONT, FRONT_Y, front_lights)
    xs = np.arange(LAYER_W)
    for y in range(FRONT_Y + 1, WATERLINE):
        d = y - (FRONT_Y + 1)
        if d < 2:
            row = np.where((xs % 17 == 0)[:, None], np.array(JOINT, np.float32), np.array(KERB, np.float32)) / 255.0
        elif y >= WATERLINE - 2:
            row = np.tile(np.array(ALGAE, np.float32) / 255.0, (LAYER_W, 1))
        else:
            course = (d - 2) // 3
            tone = (((xs + course * 6) // 11) * 40503 % 89) / 89.0
            row = ramp(tone.astype(np.float32) * 0.7 + rng.random(LAYER_W).astype(np.float32) * 0.2, WALL).astype(np.float32) / 255.0
            row = np.where((((xs + course * 6) % 11 == 0) | ((d - 2) % 3 == 2))[:, None], np.array(JOINT, np.float32) / 255.0, row)
        front[y, :, :3] = row
        front[y, :, 3] = 1.0

    hall_fire = next(((x, y) for kind, x, y, _s, pid in front_lights if kind == "fire" and pid == "hearth"), (MID, FRONT_Y - 40))
    back_lit, back_high = light_row(back, back_lights, BACK_Y, hall_fire, 0.5)
    front_lit, front_high = light_row(front, front_lights, FRONT_Y, hall_fire, 1.0)

    ys = {
        "ridge": save(ridge, out / "ridge.png"), "forest": save(forest, out / "forest.png"),
        "back": save(back_lit, out / "back.png"), "front": save(front_lit, out / "front.png"),
    }
    save(back_high, out / "back_fire.png")
    save(front_high, out / "front_fire.png")
    strip, flames = fire_strip(np.random.default_rng(77))
    strip.save(out / "fire.png", optimize=True)

    def spots(lights, kinds):
        return [[round(float(x), 1), round(float(y), 1), round(float(s), 1), kind, pid] for kind, x, y, s, pid in lights if kind in kinds]

    data = {
        "w": LAYER_W, "waterline": WATERLINE, "y": ys, "ridge": [int(v) for v in line[::10]], "ridge_col": list(RIDGE),
        "fire": [round(float(hall_fire[0]), 1), round(float(hall_fire[1]), 1)],
        "front": spots(front_lights, ("torch", "lantern", "window", "forge", "smoke")),
        "back": spots(back_lights, ("lantern", "window", "smoke")),
        "flames": flames,
    }
    (out / "title.json").write_text(json.dumps(data, separators=(",", ":")) + "\n")

    if preview is not None:
        # the still scene as the client first shows it (no sky shader, no water's motion)
        cv = np.zeros((CANVAS_H, 960, 4), np.float32)
        yy = np.arange(CANVAS_H, dtype=np.float32)[:, None]
        sky = np.array((7, 9, 18), np.float32) / 255.0 * (1 - np.clip(yy / 300.0, 0, 1)) + np.array((34, 36, 66), np.float32) / 255.0 * np.clip(yy / 300.0, 0, 1)
        cv[..., :3] = sky[:, None, :] if sky.ndim == 2 else sky
        cv[..., 3] = 1.0
        off = (LAYER_W - 960) // 2
        for img in (ridge, forest, back_lit, front_lit):
            paste(cv, img[:, off:off + 960], 0, 0)
        scene = cv[:WATERLINE].copy()
        mirror = scene[::-1][:CANVAS_H - WATERLINE]
        cv[WATERLINE:, :, :3] = mirror[..., :3] * np.array((0.3, 0.36, 0.5), np.float32)
        Image.fromarray(np.clip(cv[..., :3] * 255 + 0.5, 0, 255).astype(np.uint8), "RGB").save(preview)
    print("TITLE layers=4 lights=%d flames=%d" % (len(front_lights) + len(back_lights), len(flames)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
