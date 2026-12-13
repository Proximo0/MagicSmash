"""The village's ground, painted from seeded noise (no outside art): earth lanes with wheel ruts, the cobbled green
and quay, grass, the meadow's flowers, the river's bed and banks, the bridge's and the jetty's boards.

The ground is seen at a slant, like the pictures that stand on it: everything lying on it is drawn wider than it is
deep (a cobble 8 px across is 4 px deep). Flat colours from short ramps, hard edges: pixel art, not a blur."""
import math

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

import plan as P

FOREST = [(24, 29, 24), (30, 36, 27), (37, 43, 30), (45, 49, 33)]
YARD = [(42, 54, 35), (50, 63, 39), (58, 73, 43), (68, 83, 47)]
MEADOW = [(48, 64, 37), (58, 76, 41), (68, 88, 47), (82, 100, 53)]
DIRT = [(72, 59, 46), (84, 69, 53), (96, 80, 61), (108, 92, 71)]
RUT = (57, 47, 38)
PUDDLE, PUDDLE_RIM = (96, 116, 150), (52, 44, 37)                 # still water that holds the sky; its far, wet edge
PUDDLE_EDGE, PUDDLE_GLINT = (60, 72, 98), (150, 168, 198)         # its shallow edge, where the mud shows through; a star in it
COBBLE = [(68, 66, 69), (82, 78, 79), (96, 92, 89), (110, 104, 98)]
JOINT, SHINE, MOSS = (40, 38, 41), (130, 124, 114), (50, 64, 43)
MUD = [(50, 43, 36), (61, 52, 42)]
WATER = [(42, 68, 73), (33, 55, 70), (25, 42, 61), (19, 31, 50)]
PLANK = [(80, 59, 41), (94, 70, 49), (106, 80, 55)]
GAP, RAIL = (43, 31, 24), (120, 93, 63)
WALL, KERB, ALGAE = [(52, 50, 55), (64, 61, 63)], (118, 112, 104), (43, 61, 47)
SOIL = [(46, 37, 30), (56, 45, 35)]
FLOWERS = [(206, 204, 184), (214, 182, 72), (146, 114, 176), (196, 92, 80)]


def vnoise(rng, h, w, cx, cy):
    gh, gw = int(h / cy) + 3, int(w / cx) + 3
    g = rng.random((gh, gw)).astype(np.float32)
    y = np.arange(h, dtype=np.float32) / cy
    x = np.arange(w, dtype=np.float32) / cx
    yi, xi = y.astype(int), x.astype(int)
    yf, xf = y - yi, x - xi
    yf = yf * yf * (3 - 2 * yf)
    xf = xf * xf * (3 - 2 * xf)
    a = g[np.ix_(yi, xi)] * (1 - xf)[None, :] + g[np.ix_(yi, xi + 1)] * xf[None, :]
    b = g[np.ix_(yi + 1, xi)] * (1 - xf)[None, :] + g[np.ix_(yi + 1, xi + 1)] * xf[None, :]
    return a * (1 - yf)[:, None] + b * yf[:, None]


def fbm(rng, h, w, cx, octaves=4, flat=0.5):
    """Noise 0..1, about 0.5; cells cx texels wide and cx * flat deep."""
    out = np.zeros((h, w), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        out += amp * vnoise(rng, h, w, max(cx / 2 ** o, 1.0), max(cx * flat / 2 ** o, 1.0))
        tot += amp
        amp *= 0.5
    return np.clip((out / tot - 0.5) * 1.9 + 0.5, 0.0, 1.0)


def ramp(v, cols):
    """v 0..1 to one of the ramp's flat colours."""
    idx = np.clip((v * len(cols)).astype(int), 0, len(cols) - 1)
    return np.array(cols, np.uint8)[idx]


def line_dist(xx, yy, pts):
    """Distance from every texel to a polyline, the unit tangent of its nearest piece, and whether the texel lies
    past one of the line's two ends."""
    best = np.full(xx.shape, 1e9, np.float32)
    tx = np.zeros(xx.shape, np.float32)
    ty = np.zeros(xx.shape, np.float32)
    end = np.zeros(xx.shape, bool)
    last = len(pts) - 2
    for k, ((ax, ay), (bx, by)) in enumerate(zip(pts, pts[1:])):
        dx, dy = bx - ax, by - ay
        ln2 = float(dx * dx + dy * dy)
        raw = ((xx - ax) * dx + (yy - ay) * dy) / ln2
        t = np.clip(raw, 0.0, 1.0)
        d = np.hypot(xx - (ax + t * dx), yy - (ay + t * dy))
        m = d < best
        best = np.where(m, d, best)
        ln = math.sqrt(ln2)
        tx = np.where(m, dx / ln, tx)
        ty = np.where(m, dy / ln, ty)
        end = np.where(m, ((raw < 0.0) & (k == 0)) | ((raw > 1.0) & (k == last)), end)
    return best, tx, ty, end


def stones(rng, h, w, cw, ch):
    """Flattened cobbles: per texel the gap to the next stone (0 in a joint), the stone's id and the texel's place
    on its stone (-1..1 each way)."""
    gw, gh = int(w / cw) + 5, int(h / ch) + 5
    px = (np.arange(gw)[None, :] - 1.5 + rng.uniform(-0.3, 0.3, (gh, gw))) * cw
    py = (np.arange(gh)[:, None] - 1.5 + rng.uniform(-0.3, 0.3, (gh, gw))) * ch
    px[1::2] += cw * 0.5
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    cxi = np.floor(x / cw + 2).astype(int)
    cyi = np.floor(y / ch + 2).astype(int)
    f1 = np.full((h, w), 1e9, np.float32)
    f2 = f1.copy()
    ident = np.zeros((h, w), np.int32)
    ox = np.zeros((h, w), np.float32)
    oy = np.zeros((h, w), np.float32)
    for dy in (-1, 0, 1):
        for dx in (-2, -1, 0, 1):
            ii = np.clip(cyi + dy, 0, gh - 1)
            jj = np.clip(cxi + dx, 0, gw - 1)
            ex = (x - px[ii, jj]) / cw
            ey = (y - py[ii, jj]) / ch
            d = np.hypot(ex, ey)
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d))
            ident = np.where(closer, ii * gw + jj, ident)
            ox = np.where(closer, ex, ox)
            oy = np.where(closer, ey, oy)
            f1 = np.where(closer, d, f1)
    return f2 - f1, ident, ox * 2.0, oy * 2.0


def cobble_colours(rng, h, w, S, grime):
    gap, ident, ox, oy = stones(rng, h, w, 8.0 * S, 4.0 * S)
    tone = rng.random(int(ident.max()) + 1).astype(np.float32)[ident]
    img = ramp(np.clip(tone * 0.75 + grime * 0.25, 0, 1), COBBLE)
    edge = -(ox * 0.5 + oy * 0.9)                                   # light from the upper left
    img = np.where(((edge > 0.42) & (gap > 0.16))[..., None], np.minimum(img.astype(np.int16) + 16, 255).astype(np.uint8), img)
    img = np.where(((edge < -0.5) & (gap > 0.1))[..., None], (img * 0.82).astype(np.uint8), img)
    joint = gap < 0.1
    img = np.where(joint[..., None], np.array(JOINT, np.uint8), img)
    img = np.where((joint & (grime > 0.66))[..., None], np.array(MOSS, np.uint8), img)
    return img


def rect_dist(xx, yy, x0, y0, x1, y1):
    """Signed distance to a rectangle: below 0 inside."""
    return np.maximum(np.maximum(x0 - xx, xx - x1), np.maximum(y0 - yy, yy - y1))


def boards(rng, img, xx, yy, x0, y0, x1, y1, S, stone_ends):
    """A deck of boards laid across the way (x0..x1 wide, y0..y1 long), rails down its sides."""
    m = (xx >= x0) & (xx < x1) & (yy >= y0) & (yy < y1)
    row = np.floor((yy - y0) * S / 5.0).astype(int)                 # a board is 5 texels deep
    tone = rng.random(int(row.max()) + 2).astype(np.float32)[np.clip(row, 0, None)]
    col = ramp(tone, PLANK)
    gap = (np.floor((yy - y0) * S).astype(int) % 5) == 0
    col = np.where(gap[..., None], np.array(GAP, np.uint8), col)
    split = (np.floor((xx - x0) * S).astype(int) + row * 29) % 67 == 0     # a butt joint here and there
    col = np.where((split & ~gap)[..., None], np.array(GAP, np.uint8), col)
    rail = (xx < x0 + 2.5) | (xx >= x1 - 2.5)
    col = np.where(rail[..., None], np.array(RAIL, np.uint8), col)
    inner = ((xx >= x0 + 2.5) & (xx < x0 + 3.5)) | ((xx >= x1 - 3.5) & (xx < x1 - 2.5))
    col = np.where(inner[..., None], np.array(GAP, np.uint8), col)
    if stone_ends:
        ends = (yy < y0 + 5) | (yy >= y1 - 5)
        col = np.where(ends[..., None], ramp(tone * 0.5 + 0.4, COBBLE), col)
        col = np.where((ends & ((yy < y0 + 0.6) | (yy >= y1 - 0.6)))[..., None], np.array(JOINT, np.uint8), col)
    return np.where(m[..., None], col, img), m


def paint_ground(rng, things, pics, S):
    """(rgb uint8 at S texels a world px, water depth 0..1, flow (h, w, 2) in -1..1, both at the same size)."""
    h, w = P.H * S, P.W * S
    xs = P.X0 + (np.arange(w, dtype=np.float32) + 0.5) / S
    ys = P.Y0 + (np.arange(h, dtype=np.float32) + 0.5) / S
    xx, yy = np.meshgrid(xs, ys)
    big = fbm(rng, h, w, 70 * S)
    mid = fbm(rng, h, w, 22 * S)
    fine = fbm(rng, h, w, 6 * S, 3)
    grain = rng.random((h, w)).astype(np.float32)

    # ---- the wood's floor, the village's own grass, the meadow
    img = ramp(big * 0.5 + fine * 0.5, FOREST)
    litter = (grain < 0.012) & (mid > 0.45)
    img = np.where(litter[..., None], np.array((70, 52, 32), np.uint8), img)
    yard = rect_dist(xx, yy, 1680, 1808, 2492, 2262) + (mid - 0.5) * 26 < 0
    worn = yard & (mid * 0.6 + big * 0.4 > 0.6)
    img = np.where(yard[..., None], ramp(big * 0.45 + fine * 0.55, YARD), img)
    img = np.where(worn[..., None], ramp(fine * 0.8, DIRT[:3]), img)
    mx0, my0 = P.MEADOW[0]
    mx1, my1 = P.MEADOW[2]
    meadow = rect_dist(xx, yy, mx0, my0, mx1, my1) + (mid - 0.5) * 30 < 0
    img = np.where(meadow[..., None], ramp(big * 0.5 + fine * 0.5, MEADOW), img)
    grassy = (yard & ~worn) | meadow

    # ---- lanes
    lane = np.zeros((h, w), bool)
    cob = np.zeros((h, w), bool)
    dirt_img = ramp(mid * 0.5 + fine * 0.5, DIRT)
    cob_img = None
    for kind, half, pts in P.LANES:
        if half == 0:
            pm = Image.new("L", (w, h), 0)
            ImageDraw.Draw(pm).polygon([((x - P.X0) * S, (y - P.Y0) * S) for x, y in pts], fill=255)
            soft = np.asarray(pm.filter(ImageFilter.GaussianBlur(3 * S)), np.float32) / 255.0
            inside = soft > 0.5 + (fine - 0.5) * 0.5
            d = None
        else:
            d, tx, ty, past = line_dist(xx, yy, pts)
            inside = d < half + (mid - 0.5) * 9 + (fine - 0.5) * 4
        if kind == "cobble":
            if cob_img is None:
                cob_img = cobble_colours(rng, h, w, S, mid)
            img = np.where(inside[..., None], cob_img, img)
            cob |= inside
            lane &= ~inside
        else:
            img = np.where(inside[..., None], dirt_img, img)
            lane |= inside
            cob &= ~inside
            if half >= 18:
                off = 4.0 + 6.0 * np.abs(ty)                        # the ruts lie closer on a lane that runs across
                # worn grooves, not drawn lines: they wander, widen and thin, and break off often; the earth a wheel
                # pushed up lies a little lighter beside each
                wob = d - off + (fine - 0.5) * 3.4
                worn = inside & ~past & (mid * 0.45 + fine * 0.55 > 0.48)
                rut = worn & (np.abs(wob) < 0.8 + (mid - 0.5) * 1.6)
                ridge = worn & ~rut & (np.abs(wob - 1.5) < 0.5) & (grain > 0.45)
                img = np.where(rut[..., None], (img * 0.8).astype(np.uint8), img)
                img = np.where(ridge[..., None], np.minimum(img.astype(np.int16) + 9, 255).astype(np.uint8), img)
    grassy &= ~(lane | cob)
    pud = lane & (fbm(rng, h, w, 14 * S, 3) > 0.972)               # a few small puddles, no more
    rim = pud & ~np.roll(pud, 1, 0)
    deep = pud.copy()                                               # the middle: two texels in from every edge
    for k in (1, 2):
        deep &= np.roll(pud, k, 0) & np.roll(pud, -k, 0) & np.roll(pud, k, 1) & np.roll(pud, -k, 1)
    img = np.where(pud[..., None], np.array(PUDDLE_EDGE, np.uint8), img)
    img = np.where(deep[..., None], np.array(PUDDLE, np.uint8), img)
    img = np.where((deep & (grain > 0.985))[..., None], np.array(PUDDLE_GLINT, np.uint8), img)
    img = np.where(rim[..., None], np.array(PUDDLE_RIM, np.uint8), img)
    peb = (lane & ~pud) & (grain > 0.9955)
    img = np.where(peb[..., None], np.array((124, 116, 102), np.uint8), img)
    img = np.where((np.roll(peb, 1, 0) & lane)[..., None], np.array(RUT, np.uint8), img)

    # ---- the garden and the fold
    gx0, gy0, gx1, gy1 = P.GARDEN
    gm = (xx >= gx0) & (xx < gx1) & (yy >= gy0) & (yy < gy1)
    rows = (np.floor((yy - gy0) * S).astype(int) % 8) < 5
    img = np.where(gm[..., None], np.where(rows[..., None], ramp(fine, SOIL), np.array(RUT, np.uint8)), img)
    crop = gm & rows & ((np.floor((xx - gx0) * S).astype(int) % 10) < 5) & ((np.floor((yy - gy0) * S).astype(int) % 8).clip(0, 4) > 0) & ((np.floor((yy - gy0) * S).astype(int) % 8) < 4)
    img = np.where(crop[..., None], ramp(grain, [(52, 84, 46), (70, 104, 54), (90, 122, 62)]), img)
    grassy &= ~gm
    fx0, fy0, fx1, fy1 = P.FOLD
    fm = rect_dist(xx, yy, fx0, fy0, fx1, fy1) + (fine - 0.5) * 6 < 0
    img = np.where(fm[..., None], ramp(mid * 0.5 + fine * 0.5, DIRT[:3]), img)
    straw = fm & (grain < 0.03)
    img = np.where(straw[..., None], np.array((150, 126, 74), np.uint8), img)
    grassy &= ~fm
    for fxp in (fx0, fx1):                                          # the fold's side fences, seen end on
        line = (np.abs(xx - fxp) < 0.5) & (yy >= fy0 - 2) & (yy <= fy1 + 2)
        img = np.where(line[..., None], np.array((66, 48, 34), np.uint8), img)
        posts = (np.abs(xx - fxp) < 1.5) & (yy >= fy0 - 2) & (yy <= fy1 + 2) & ((np.floor((yy - fy0) * S).astype(int) % 28) < 9)
        img = np.where(posts[..., None], np.array((96, 72, 50), np.uint8), img)

    # ---- the river: a built quay along the village, soft banks elsewhere
    dr, tx, ty, _past = line_dist(xx, yy, P.RIVER)
    wd = P.RIVER_HALF + (mid - 0.5) * 16 - dr                       # px into the water
    qx0, qx1, qy = 1696.0, 2486.0, 2256.0
    blend = np.clip(np.minimum(xx - qx0, qx1 - xx) / 24.0, 0.0, 1.0)
    north = yy < 2300.0
    wd = np.where(north, wd * (1 - blend) + (yy - (qy + 6.0)) * blend, wd)
    water = wd > 0
    mud = (wd > -5.0) & ~water & ~((blend > 0.5) & north)
    img = np.where(mud[..., None], ramp(fine, MUD), img)
    depth_v = np.clip(wd / 30.0 + (fine - 0.5) * 0.14, 0.0, 0.999)
    img = np.where(water[..., None], ramp(depth_v, WATER), img)
    wall = (blend > 0.5) & (yy >= qy) & (yy < qy + 6.0)
    wall_col = ramp(((np.floor(xx * S / 9.0) + np.floor(yy * S / 4.0) * 3) % 2).astype(np.float32) * 0.6 + grain * 0.3, WALL)
    wall_col = np.where((np.floor(xx * S).astype(int) % 9 == 0)[..., None], np.array(JOINT, np.uint8), wall_col)
    wall_col = np.where((yy >= qy + 4.5)[..., None], np.array(ALGAE, np.uint8), wall_col)
    img = np.where(wall[..., None], wall_col, img)
    kerb = (blend > 0.5) & (yy >= qy - 3.0) & (yy < qy)
    img = np.where(kerb[..., None], np.where((np.floor(xx * S).astype(int) % 16 == 0)[..., None], np.array(JOINT, np.uint8), np.array(KERB, np.uint8)), img)
    grassy &= ~(water | mud | wall | kerb)
    flow = np.dstack([tx, ty]).astype(np.float32)

    # ---- the bridge and the jetty
    deck = np.zeros((h, w), bool)
    for x0, y0, x1, y1, kind in P.DECKS:
        img, m = boards(rng, img, xx, yy, x0, y0, x1, y1, S, kind == "bridge")
        deck |= m
        shadow = water & ~m & (xx >= x1) & (xx < x1 + 5) & (yy >= y0 + 4) & (yy < y1 + 3)
        img = np.where(shadow[..., None], (img * 0.62).astype(np.uint8), img)
    water &= ~deck
    grassy &= ~deck

    # ---- what grows: tufts in the grass, flowers in the meadow, grass creeping onto the lanes' edges
    tuft = grassy & (grain < 0.02)
    lighter = np.minimum(img.astype(np.int16) + 20, 255).astype(np.uint8)
    img = np.where(tuft[..., None], lighter, img)
    img = np.where((np.roll(tuft, -1, 0) & grassy)[..., None], lighter, img)
    edge = (lane | cob) & (np.roll(grassy, 2, 1) | np.roll(grassy, -2, 1) | np.roll(grassy, 2, 0) | np.roll(grassy, -2, 0)) & (grain < 0.16)
    img = np.where(edge[..., None], ramp(fine, YARD), img)
    fl = meadow & grassy & (fbm(rng, h, w, 26 * S) > 0.62) & (grain > 0.985)
    kinds = (rng.random((h, w)) * len(FLOWERS)).astype(int)
    img = np.where(fl[..., None], np.array(FLOWERS, np.uint8)[kinds], img)
    fl2 = yard & grassy & (grain > 0.9975)
    img = np.where(fl2[..., None], np.array(FLOWERS, np.uint8)[kinds % 2], img)

    # ---- under every building: a dark foot where wall meets ground
    for th in things:
        if th["solid"] != "pic":
            continue
        im, _meta = pics[th["id"]]
        half = im.width * P.PIC_K * 0.47
        foot = (np.abs(xx - th["x"]) < half) & (yy >= th["y"] - 1.0) & (yy < th["y"] + 3.5) & ~water
        img = np.where(foot[..., None], (img * 0.62).astype(np.uint8), img)

    depth = np.where(water, np.clip(wd / 26.0, 0.08, 1.0), 0.0).astype(np.float32)
    return img, depth, flow
