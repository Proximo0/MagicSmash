#!/usr/bin/env python3
"""Bakes the first town from its plan (plan.py) and the village pictures (tools/char3d/village_models.py).

    bake.py ART_DIR TOWN_DIR [PREVIEW.png]

ART_DIR holds ui_village_<id>.png and their .json (origin and anchors); TOWN_DIR is realm/client/town. Writes there
  village_ground.png  the ground of the whole village, 2 texels a world px: earth, cobbles, grass, the river's bed,
                      the bridge and the quay, painted from seeded noise (no outside art)
  village_mask.png    R water depth, G and B the way the water runs (the client's water shader reads it), 1 texel a px
  village_light.png   the night's light on the still scene, 1 texel a world px: R firelight, G lamps, B windows,
                      A moonlight with the buildings' and trees' shadows (the client multiplies the picture by it)
  village_fire.png    the flames' frames (a looping strip per size), village_puff.png smoke, village_glow.png a halo
  village.json        every picture's place, the stations, the lights, the walk grid, the lanes, the creatures
and, when asked, a preview of the whole village as the client draws it at night.

numpy and Pillow only. The plan is the one source: change it and bake again."""
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).parent))
import plan as P  # noqa: E402
from paint import paint_ground  # noqa: E402
from fx import fire_layout, fire_strip, puff_strip, glow_disc  # noqa: E402

S = 2                     # ground texels per world px
CELL = 8                  # the walk grid's cell, world px
SOLID_PIC = ("hearth", "gate", "bank", "smith", "market", "merchants", "jeweller", "post", "trade", "board", "trainer",
             "trial", "to_tavern", "to_hall", "to_street", "to_market", "cottage_a", "cottage_b", "cottage_c", "stable")
# A light a picture carries, by anchor kind: (channel, ground pool rx, ry, strength, glow radius on the picture).
LIGHT = {
    "lantern": ("g", 46.0, 21.0, 0.8, 15.0),
    "torch": ("r", 58.0, 26.0, 0.85, 16.0),
    "window": ("b", 30.0, 13.0, 0.42, 8.0),
    "forge": ("r", 74.0, 32.0, 0.95, 30.0),
}
AMBIENT = 0.8             # the moon on open ground, in the A channel (1 is kept for rims)


def load_pics(art):
    pics = {}
    for pid in sorted({t[0] for t in P.THINGS} | set(P.EXTRA_PICS)):
        im = Image.open(art / ("ui_village_%s.png" % pid)).convert("RGBA")
        meta = json.loads((art / ("ui_village_%s.json" % pid)).read_text())
        pics[pid] = (im, meta)
    return pics


def things_list():
    """The plan's pictures with their options filled in, north first (the order they are drawn in)."""
    out = []
    for t in P.THINGS:
        opt = dict(t[3]) if len(t) > 3 else {}
        opt.setdefault("flip", False)
        opt.setdefault("solid", "pic" if t[0] in SOLID_PIC else "foot")
        out.append({"id": t[0], "x": float(t[1]), "y": float(t[2]), **opt})
    out.sort(key=lambda d: (d["y"], d["x"]))
    return out


def placed(th, pics, scale):
    """A thing's picture at `scale` px per world px: (rgba array, left, top) in that scale's bake pixels."""
    im, meta = pics[th["id"]]
    k = P.PIC_K * scale
    w, h = max(1, round(im.width * k)), max(1, round(im.height * k))
    a = im.transpose(Image.FLIP_LEFT_RIGHT) if th["flip"] else im
    a = np.asarray(a.resize((w, h), Image.NEAREST if scale > 1 else Image.BOX))
    ox, oy = meta["origin"]
    if th["flip"]:
        ox = im.width - ox
    left = round((th["x"] - P.X0) * scale - ox * k)
    top = round((th["y"] - P.Y0) * scale - oy * k)
    return a, left, top


def anchors_of(th, pics):
    """A thing's anchors in world px: [(kind, x, y, size px)]. y is where it shows on the screen (height included)."""
    im, meta = pics[th["id"]]
    ox, oy = meta["origin"]
    out = []
    for kind, ax, ay, size in meta["anchors"]:
        dx = (ax - ox) * P.PIC_K
        out.append((kind, th["x"] + (-dx if th["flip"] else dx), th["y"] + (ay - oy) * P.PIC_K, size * P.PIC_K))
    return out


def clip_box(left, top, w, h, bw, bh):
    """Where a w x h block at (left, top) meets a bw x bh canvas: canvas slices and block slices, or None."""
    x0, y0, x1, y1 = max(left, 0), max(top, 0), min(left + w, bw), min(top + h, bh)
    if x1 <= x0 or y1 <= y0:
        return None
    return (slice(y0, y1), slice(x0, x1)), (slice(y0 - top, y1 - top), slice(x0 - left, x1 - left))


def pool(yy, xx, cx, cy, rx, ry):
    """A light's pool on the ground: 1 at its middle, 0 at its rim, soft."""
    d = np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)
    return np.clip(1.0 - d, 0.0, 1.0) ** 1.6


def bake_light(things, pics):
    """The night's light on the still scene, world res: float arrays r, g, b, a in 0..1."""
    h, w = P.H, P.W
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    ch = {c: np.zeros((h, w), np.float32) for c in "rgb"}
    # the ground: every picture's lights, the plan's fires
    spots = []
    for th in things:
        for kind, ax, ay, size in anchors_of(th, pics):
            if kind == "fire":
                big = size > 20.0
                spots.append(("r", ax, th["y"] + (30.0 if big else 2.0), 290.0 if big else 130.0, 132.0 if big else 60.0, 1.0))
            elif kind in LIGHT:
                c, rx, ry, s, _ = LIGHT[kind]
                spots.append((c, ax, th["y"] + (8.0 if kind != "forge" else 4.0), rx, ry, s))
    for x, y, kind in P.LIGHTS:
        c, rx, ry, s, _ = LIGHT[kind]
        spots.append((c, x, y, rx, ry, s))
    for c, x, y, rx, ry, s in spots:
        ch[c] += pool(yy, xx, x - P.X0, y - P.Y0, rx, ry) * s
    # moonlight: dimmer the further into the wood, and the shadows the pictures throw (to the south-east)
    inside = Image.new("L", (w, h), 0)
    ImageDraw.Draw(inside).polygon([(1660 - P.X0, 1800 - P.Y0), (2500 - P.X0, 1800 - P.Y0), (2510 - P.X0, 2530 - P.Y0), (1660 - P.X0, 2530 - P.Y0)], fill=255)
    amb = np.asarray(inside.filter(ImageFilter.GaussianBlur(70)), np.float32) / 255.0
    amb = AMBIENT * (0.56 + 0.44 * amb)
    shade = np.zeros((h, w), np.float32)
    kx, ky = 0.34, 0.3
    for th in things:
        a, left, top = placed(th, pics, 1)
        al = (a[..., 3] > 127)
        if not al.any():
            continue
        base = int(round(th["y"] - P.Y0))
        ph, pw = al.shape
        for dy in range(1, int(ph * ky) + 2):                 # the row dy below the foot shows the picture dy / ky up
            src = base - top - int(round(dy / ky))
            if src < 0 or src >= ph or base + dy >= h or base + dy < 0:
                continue
            row = al[src]
            sx = left + int(round(dy / ky * kx))
            x0, x1 = max(sx, 0), min(sx + pw, w)
            if x1 > x0:
                shade[base + dy, x0:x1] = np.maximum(shade[base + dy, x0:x1], row[x0 - sx:x1 - sx])
    shade = np.asarray(Image.fromarray((shade * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.6)), np.float32) / 255.0
    a_ch = amb * (1.0 - 0.42 * shade)
    for c in "rgb":
        ch[c] = np.clip(ch[c], 0.0, 1.0)
    ground = {c: ch[c].copy() for c in "rgb"}
    # the pictures: lit like the ground at their feet, less with height; their own lamps and windows glow on them
    for th in things:
        a, left, top = placed(th, pics, 1)
        al = a[..., 3] > 127
        cb = clip_box(left, top, al.shape[1], al.shape[0], w, h)
        if cb is None:
            continue
        cs, bs = cb
        m = al[bs]
        base = int(np.clip(round(th["y"] - P.Y0) + 3, 0, h - 1))
        rows = np.arange(cs[0].start, cs[0].stop, dtype=np.float32)
        hfall = 1.0 / (1.0 + (np.clip(base - rows, 0.0, None) / 80.0) ** 2)
        dark = 1.0 - float(th.get("dark", 0.0))
        anchors = anchors_of(th, pics)
        for c in "rgb":
            v = ground[c][base, cs[1]][None, :] * hfall[:, None] * dark
            for kind, ax, ay, size in anchors:
                if kind in LIGHT and LIGHT[kind][0] == c:
                    rad = LIGHT[kind][4]
                    d = np.hypot(xx[cs] - (ax - P.X0), yy[cs] - (ay - P.Y0))
                    v = np.maximum(v, np.clip(1.25 - d / rad, 0.0, 1.0))
                elif kind == "fire" and c == "r":
                    rad = size * 1.9
                    d = np.hypot((xx[cs] - (ax - P.X0)) / (rad * 1.5), (yy[cs] - (ay - P.Y0) + rad * 0.3) / rad)
                    v = np.maximum(v, np.clip(1.5 - d, 0.0, 1.0))
            ch[c][cs] = np.where(m, np.clip(v, 0.0, 1.0), ch[c][cs])
        # the moon: on the picture as on open ground, a brighter rim along its upper edge
        up = np.zeros_like(al)
        up[2:] = al[:-2]
        rim = al & ~up
        av = np.where(rim[bs], 1.0, amb[cs] * 0.94)
        a_ch[cs] = np.where(m, av, a_ch[cs])
    return ch["r"], ch["g"], ch["b"], a_ch


def bake_walk(things, pics, water):
    """The walk grid: 1 where a hero may stand. `water` is world res, True on water without a deck."""
    h, w = P.H, P.W
    ok = np.zeros((h, w), bool)
    for x0, y0, x1, y1 in P.OPEN:
        ok[max(y0 - P.Y0, 0):y1 - P.Y0, max(x0 - P.X0, 0):x1 - P.X0] = True
    deck = np.zeros((h, w), bool)
    for x0, y0, x1, y1, _ in P.DECKS:
        deck[y0 - P.Y0:y1 - P.Y0, x0 - P.X0:x1 - P.X0] = True
    ok &= ~(water & ~deck)
    for th in things:
        if th["solid"] == "pic":
            a, left, top = placed(th, pics, 1)
            al = a[..., 3] > 127
            cover = np.zeros_like(al)
            cover[12:] = al[:-12]                              # closed where her chest (12 px up) would be hidden
            cover |= al
            cover[:12] = False
            base = int(round(th["y"] - P.Y0)) + 3 - top
            cover[max(base, 0):] = False
            # no closing above the eaves' line for a narrow strip: the roof's own first 12 px stay open
            cb = clip_box(left, top, al.shape[1], al.shape[0], w, h)
            if cb is not None:
                ok[cb[0]] &= ~cover[cb[1]]
        elif th["solid"] == "foot":
            fw, fd = th.get("foot", (16, 6))
            x0, x1 = int(th["x"] - fw / 2 - P.X0), int(th["x"] + fw / 2 - P.X0)
            y0, y1 = int(th["y"] - fd - P.Y0), int(th["y"] + 2 - P.Y0)
            ok[max(y0, 0):max(y1, 0), max(x0, 0):max(x1, 0)] = False
    gh, gw = h // CELL, w // CELL
    cells = ok[:gh * CELL, :gw * CELL].reshape(gh, CELL, gw, CELL).mean(axis=(1, 3)) > 0.74
    return cells


def flood(cells, start):
    """The cells reachable from `start` (gx, gy), 4-way."""
    seen = np.zeros_like(cells)
    todo = [start]
    while todo:
        x, y = todo.pop()
        if x < 0 or y < 0 or y >= cells.shape[0] or x >= cells.shape[1] or seen[y, x] or not cells[y, x]:
            continue
        seen[y, x] = True
        todo += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    return seen


def cell_of(x, y):
    return int((x - P.X0) // CELL), int((y - P.Y0) // CELL)


def main():
    art, town = Path(sys.argv[1]), Path(sys.argv[2])
    preview = Path(sys.argv[3]) if len(sys.argv) > 3 else None
    pics = load_pics(art)
    things = things_list()
    rng = np.random.default_rng(4107)
    ground, water_depth, flow = paint_ground(rng, things, pics, S)
    # ---- the water map, world res
    wd = np.asarray(Image.fromarray(np.clip(water_depth * 255, 0, 255).astype(np.uint8)).resize((P.W, P.H), Image.BOX))
    fl = np.asarray(Image.fromarray(np.clip(flow * 127 + 128, 0, 255).astype(np.uint8)).resize((P.W, P.H), Image.BOX))
    mask = np.dstack([wd, fl[..., 0], fl[..., 1]]).astype(np.uint8)
    Image.fromarray(mask, "RGB").save(town / "village_mask.png", optimize=True)
    # ---- the walk grid; every station, node and the arrival place must be on it and joined to the green
    cells = bake_walk(things, pics, wd > 40)
    reach = flood(cells, cell_of(P.ARRIVE[0], P.ARRIVE[1]))
    problems = []
    for sid, _n, _w, at, _r in P.STATIONS:
        gx, gy = cell_of(*at)
        if not reach[gy, gx]:
            problems.append("station %s at %s is walled off" % (sid, at))
    for name, at in P.NODES.items():
        gx, gy = cell_of(*at)
        if not reach[gy, gx]:
            problems.append("node %s at %s is walled off" % (name, at))
    for a, b in P.LINKS:
        (x0, y0), (x1, y1) = P.NODES[a], P.NODES[b]
        steps = int(max(abs(x1 - x0), abs(y1 - y0)) // 2) + 1
        for k in range(steps + 1):
            gx, gy = cell_of(x0 + (x1 - x0) * k / steps, y0 + (y1 - y0) * k / steps)
            if not reach[gy, gx]:
                problems.append("lane %s-%s crosses a wall at %d,%d" % (a, b, x0 + (x1 - x0) * k / steps, y0 + (y1 - y0) * k / steps))
                break
    for f in P.FOLK:
        for a, b in zip(f[3], f[3][1:] + f[3][:1]):
            if a not in P.NODES or b not in P.NODES:
                problems.append("%s stops at a place the lanes do not name (%s, %s)" % (f[0], a, b))
            elif math.dist(P.NODES[a], P.ARRIVE[:2]) < P.FOLK_CLEAR:
                problems.append("%s stops at %s, where a hero arrives" % (f[0], a))
    ax, ay, asx, asy = P.ARRIVE
    spots = {(ax + (i * 7919 + asx) % (2 * asx + 1) - asx, ay + (i * 104729 + asy) % (2 * asy + 1) - asy) for i in range(4096)}
    for px, py in sorted(spots):                               # every spot the gateway may stand her on (town.rs `arrival`)
        gx, gy = cell_of(px, py)
        if not reach[gy, gx]:
            problems.append("arrival %d,%d is walled off" % (px, py))
            break
    cells &= reach                                             # pockets nobody can reach are closed
    # ---- light
    r, g, b, a = bake_light(things, pics)
    light = np.dstack([r, g, b, a])
    Image.fromarray(np.clip(light * 255, 0, 255).astype(np.uint8), "RGBA").save(town / "village_light.png", optimize=True)
    # ---- ground
    gim = Image.fromarray(ground, "RGB").quantize(72, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    gim.save(town / "village_ground.png", optimize=True)
    # ---- flames, smoke, halo
    fire = fire_strip(np.random.default_rng(88))
    fire.save(town / "village_fire.png", optimize=True)
    puff_strip(np.random.default_rng(89)).save(town / "village_puff.png", optimize=True)
    glow_disc().save(town / "village_glow.png", optimize=True)
    # ---- the data
    used = sorted({t["id"] for t in things} | set(P.EXTRA_PICS))
    fires, glows, smokes = [], [], []
    for th in things:
        for kind, x, y, size in anchors_of(th, pics):
            if kind == "fire":
                fires.append([round(x, 1), round(y, 1), round(th["y"] + 0.5, 1), "big" if size > 20 else "mid"])
                glows.append([round(x, 1), round(y - size * 0.5, 1), round(size * (4.2 if size > 20 else 5.0), 1), "fire"])
            elif kind == "torch":
                fires.append([round(x, 1), round(y, 1), round(th["y"] + 0.5, 1), "small"])
                glows.append([round(x, 1), round(y - 3, 1), 26.0, "fire"])
            elif kind == "forge":
                fires.append([round(x, 1), round(y, 1), round(th["y"] + 0.5, 1), "forge"])
                glows.append([round(x, 1), round(y, 1), 34.0, "fire"])
            elif kind == "lantern":
                glows.append([round(x, 1), round(y, 1), 20.0, "lamp"])
            elif kind == "window":
                glows.append([round(x, 1), round(y, 1), round(max(9.0, size * 1.5), 1), "window"])
            elif kind == "smoke":
                smokes.append([round(x, 1), round(y, 1), round(size, 1), th["id"] == "hearth"])
    data = {
        "rect": [P.X0, P.Y0, P.W, P.H],
        "pics": {pid: [pics[pid][0].width, pics[pid][0].height, pics[pid][1]["origin"][0], pics[pid][1]["origin"][1]] for pid in used},
        "things": [[t["id"], t["x"], t["y"], 1 if t["flip"] else 0] for t in things],
        "stations": [{"id": sid, "name": n, "what": wh, "at": list(at), "reach": rch} for sid, n, wh, at, rch in P.STATIONS],
        "fires": fires, "glows": glows, "smokes": smokes, "flames": fire_layout(),
        "arrive": list(P.ARRIVE), "sit_fires": [list(f) for f in P.SIT_FIRES],
        "walk": {"cell": CELL, "w": cells.shape[1], "h": cells.shape[0], "rows": ["".join("1" if c else "0" for c in row) for row in cells]},
        "nodes": {k: list(v) for k, v in P.NODES.items()}, "links": [list(l) for l in P.LINKS],
        "folk": [{"name": f[0], "class": f[1], "race": f[2], "round": f[3], "stop": f[4]} for f in P.FOLK],
        "folk_clear": P.FOLK_CLEAR,
        "river": [list(p) for p in P.RIVER], "river_half": P.RIVER_HALF, "decks": [list(d[:4]) for d in P.DECKS],
        "sheep": [list(s) for s in P.SHEEP], "hens": [list(s) for s in P.HENS], "ducks": [list(s) for s in P.DUCKS],
        "cat": list(P.CAT), "birds": [list(s) for s in P.BIRD_SPOTS], "fireflies": [list(s) for s in P.FIREFLIES],
    }
    (town / "village.json").write_text(json.dumps(data, separators=(",", ":")) + "\n")
    if preview is not None:
        from preview import night_preview
        night_preview(ground, light, things, pics, cells, preview, placed, S, CELL, fire, fires)
    for p in problems:
        print("PLAN problem:", p)
    print("VILLAGE things=%d stations=%d lights=%d walk=%d%% problems=%d" % (
        len(things), len(P.STATIONS), len(glows), round(100.0 * cells.mean()), len(problems)))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
