"""Icons of what the life skills make (Horde & Hearth), 32x32, in build_icons.py's style and palette:
14 fish raw and cooked, 6 ores, 6 bars, the essence of the dead and the 4 bound runes.

  python3 tools/char3d/life_icons.py <out dir> [sheet.png]

Needs only Pillow and numpy. The files are ui_stack_<name>.png; LifeNames.icon_name (realm/client/ui/life_names.gd)
says which stack kind wears which. The rows follow realm/core/src/tables/life.rs (FISH, METALS, BOUND): a new row
there wants a row here.
"""
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_icons as B  # noqa: E402
from build_icons import Canvas, R, arc, ell, many, poly, rect, stroke  # noqa: E402

# ---- ramps of the metals and the pan's brown (shadow, mid, light), added to the palette the shrink snaps to
R["copper"] = ((92, 44, 26), (172, 92, 50), (230, 150, 96))
R["tin"] = ((70, 76, 82), (136, 146, 152), (202, 210, 214))
R["moon"] = ((84, 96, 132), (156, 174, 212), (228, 238, 255))
R["coldiron"] = ((34, 40, 56), (72, 84, 108), (128, 144, 172))
R["ashsteel"] = ((36, 30, 38), (86, 76, 86), (156, 144, 150))
R["rock"] = ((38, 36, 42), (74, 70, 76), (112, 106, 110))
R["baked"] = ((84, 44, 18), (166, 104, 44), (224, 170, 92))
R["pink"] = ((120, 52, 60), (198, 108, 108), (240, 170, 160))
R["wisp"] = ((60, 110, 130), (130, 200, 214), (220, 250, 250))
B.PAL = np.array([c for r in R.values() for c in r] + [B.OUT], np.uint8)

# ---- fish: (shape, body ramp, fin ramp, mark). Shapes: long (trout, pike), deep (carp, perch), slim (eel), ray.
FISH = [
    ("slim", "wood", "leather", "none"),       # MUD LOACH
    ("deep", "moss", "red", "bars"),           # RIVER PERCH
    ("deep", "leather", "wood", "scales"),     # DITCH CARP
    ("long", "slate", "slate", "dots"),        # PILGRIM TROUT
    ("slim", "iron", "moss", "none"),          # ROOT EEL
    ("long", "moss", "moss", "dots"),          # GALLOWS PIKE
    ("deep", "moon", "tin", "none"),           # MOON TENCH
    ("slim", "blood", "red", "rings"),         # LEECH LAMPREY
    ("long", "coldiron", "red", "belly"),      # TARN CHAR
    ("long", "steel", "pink", "belly"),        # HERMIT SALMON
    ("gar", "moss", "steel", "none"),          # MOAT GAR
    ("deep", "gold", "white", "patch"),        # GILDED KOI
    ("long", "ash", "ash", "scutes"),          # ASH STURGEON
    ("ray", "cream", "bone", "none"),          # PALE RAY
]
METALS = ["copper", "tin", "moon", "coldiron", "gold", "ashsteel"]
# ---- bound runes: (glyph colour ramp, strokes)
BOUND = [
    ("glass", [[(16, 22), (16, 9)], [(11, 14), (16, 9)], [(21, 14), (16, 9)]]),                  # FLIGHT: an arrow up
    ("amber", [[(11, 11), (21, 11)], [(21, 11), (21, 21)], [(21, 21), (11, 21)], [(11, 21), (11, 11)]]),   # STONE
    ("violet", [[(11, 10), (15, 16)], [(15, 16), (11, 22)], [(17, 10), (21, 16)], [(21, 16), (17, 22)]]),  # ECHOES
    ("white", [[(11, 10), (21, 10)], [(11, 22), (21, 22)], [(11, 10), (21, 22)], [(21, 10), (11, 22)]]),   # PALE HOUR
]


def fish(i, cooked):
    shape, body, fin, mark = FISH[i]
    if cooked:
        body, fin = "baked", "wood"
    c = Canvas()
    if shape == "slim":
        c.shape(poly([(26, 15), (31, 11), (31, 20)]), fin)
        c.shape(many(stroke([(6, 14), (12, 17), (18, 14), (24, 17), (28, 15.5)], 4.2), ell(6, 14, 3.6, 3.0)), body)
        eye = (5.0, 13.2)
    elif shape == "ray":
        c.shape(stroke([(22, 17), (31, 22)], 1.4), fin)
        c.shape(poly([(3, 15), (14, 5), (25, 16), (14, 27)]), body)
        c.shape(poly([(8, 15), (14, 10), (20, 16), (14, 22)]), fin, flat=True)
        eye = (8.0, 14.0)
    else:
        ry = 7.0 if shape == "deep" else 4.6
        rx = 10.0 if shape == "deep" else 11.0
        c.shape(poly([(24, 16), (31, 9), (29, 16), (31, 23)]), fin)
        c.shape(poly([(11, 16 - ry + 1), (18, 16 - ry - 4), (22, 16 - ry + 2)]), fin)
        c.shape(poly([(13, 16 + ry - 1), (16, 16 + ry + 3), (19, 16 + ry - 1)]), fin)
        c.shape(ell(15, 16, rx, ry), body)
        if shape == "gar":
            c.shape(poly([(1, 15), (7, 13), (7, 18), (1, 16.5)]), body)
        eye = (8.5, 14.5)
    if not cooked:
        if mark == "dots":
            c.dots([(13, 14), (17, 13.4), (21, 14.6), (15, 17.4), (19, 17)], R[body][0], 0.7)
        elif mark == "bars":
            for x in (12, 16, 20):
                c.line([(x, 10.5), (x - 1, 20)], R[body][0], 1.0)
        elif mark == "scales":
            for x, y in ((12, 14), (16, 13), (20, 15), (14, 18), (18, 18.4)):
                c.line([(x - 1, y - 1), (x + 1, y), (x - 1, y + 1)], R[body][0], 0.6)
        elif mark == "belly":
            c.shape(ell(15, 18.6, 7.5, 1.6), fin, flat=True)
        elif mark == "patch":
            c.shape(many(ell(12, 13, 3, 2.4), ell(19, 18, 3.4, 2.6)), "white", flat=True)
        elif mark == "scutes":
            c.dots([(10, 16), (13.5, 16), (17, 16), (20.5, 16)], R[body][2], 0.8)
        elif mark == "rings":
            for x in (11, 16, 21):
                c.line([(x, 11.6), (x + 1, 16)], R[body][0], 0.8)
        c.dots([eye], R["ink"][0], 1.0)
    else:
        # the pan's marks, and a closed eye
        for x in (11, 15, 19):
            c.line([(x + 1.5, 12.4), (x - 1.5, 19.2)] if shape not in ("slim", "ray") else [(x + 1, 12), (x - 1, 18)], R["wood"][0], 0.9)
        c.line([(eye[0] - 0.9, eye[1] - 0.9), (eye[0] + 0.9, eye[1] + 0.9)], R["ink"][0], 0.5)
        c.line([(eye[0] - 0.9, eye[1] + 0.9), (eye[0] + 0.9, eye[1] - 0.9)], R["ink"][0], 0.5)
        c.shape(stroke([(22, 6), (24, 4), (23, 2)], 0.9), "white", flat=True)
        c.shape(stroke([(17, 5), (19, 3)], 0.9), "white", flat=True)
    return c


def ore(t):
    c = Canvas()
    c.shape(poly([(4, 24), (7, 13), (14, 8), (23, 10), (28, 18), (26, 26), (9, 28)]), "rock")
    c.shape(poly([(14, 8), (23, 10), (20, 16), (12, 15)]), ("rock", "rock")[0], flat=True)
    m = R[METALS[t]]
    for pts in ([(9, 17), (12, 14), (14, 18), (11, 21)], [(17, 19), (21, 17), (24, 21), (20, 24)], [(15, 11), (18, 10), (19, 13), (16, 14)]):
        c.shape(poly(pts), m)
    c.dots([(7.5, 23), (23.5, 13.5)], m[2], 0.7)
    return c


def bar(t):
    c = Canvas()
    m = R[METALS[t]]
    c.shape(poly([(8, 10), (24, 10), (29, 24), (3, 24)]), m)
    c.shape(poly([(10, 12), (22, 12), (24, 18), (8, 18)]), (m[1], m[2], m[2]), flat=True)
    c.line([(5, 21.5), (27, 21.5)], m[0], 0.8)
    if METALS[t] == "ashsteel":
        c.dots([(12, 15), (19, 14.4)], R["ember"][1], 0.8)
    return c


def essence():
    c = Canvas()
    c.shape(many(ell(16, 12, 7.5, 7.5), poly([(8.6, 13), (23.4, 13), (21, 21), (23, 28), (17, 24), (12, 29), (12.4, 21)])), "wisp")
    c.shape(ell(14.4, 10.4, 3.2, 3.0), (R["wisp"][2], R["wisp"][2], R["wisp"][2]), flat=True)
    c.dots([(13.4, 12.6), (18.8, 12.6)], R["ink"][0], 1.2)
    c.dots([(5, 6), (27, 9), (25, 24)], R["wisp"][1], 0.7)
    return c


def bound(r):
    ramp, glyph = BOUND[r]
    c = Canvas()
    c.shape(poly([(9, 3), (23, 3), (26, 8), (24, 29), (8, 29), (6, 8)]), "bone")
    for seg in glyph:
        c.line(seg, R[ramp][0], 2.2)
        c.line(seg, R[ramp][1], 1.2)
    # the binding: a red cord round the head and the foot
    c.line([(6.4, 7), (25.6, 7)], R["blood"][1], 1.3)
    c.line([(8, 25.6), (24, 25.6)], R["blood"][1], 1.3)
    c.dots([(16, 7)], R["blood"][2], 0.9)
    return c


def icons():
    out = {}
    for i in range(len(FISH)):
        out["stack_fish_%d" % i] = lambda i=i: fish(i, False)
        out["stack_cooked_%d" % i] = lambda i=i: fish(i, True)
    for t in range(len(METALS)):
        out["stack_ore_%d" % t] = lambda t=t: ore(t)
        out["stack_bar_%d" % t] = lambda t=t: bar(t)
    out["stack_essence"] = essence
    for r in range(len(BOUND)):
        out["stack_bound_%d" % r] = lambda r=r: bound(r)
    return out


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    made = icons()
    pics = []
    for name, fn in made.items():
        im = B.finish(fn())
        im.save(os.path.join(out, "ui_%s.png" % name))
        pics.append(im)
    if len(sys.argv) > 2:
        cols = 14
        sheet = Image.new("RGBA", (cols * 68, ((len(pics) + cols - 1) // cols) * 68), (20, 16, 20, 255))
        for k, im in enumerate(pics):
            sheet.alpha_composite(im.resize((64, 64), Image.NEAREST), ((k % cols) * 68 + 2, (k // cols) * 68 + 2))
        sheet.save(sys.argv[2])
    print("life icons", len(made), "->", out)


if __name__ == "__main__":
    main()
