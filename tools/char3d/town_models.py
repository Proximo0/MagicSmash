"""The pictures the town's other places still use, one builder each (see build_town.py): the street's board and the
brazier of a fire to sit at; and `palette()`, the shared materials of the home, field and prop models.
The first town itself is village_models.py; the old plaza's stations (hearth, gate, bank, smith and the rest, each on
its own stone slab) went with the plaza on 13 Dec 2026 and are in git history.
Each builder builds into the scene with town_lib and returns the render spec: res (w, h) px at render (4x the
picture), cz (world height the picture is centred on), turn (degrees off face-on).
Metres; z up; the front faces -Y. Light: cold from the upper left, warm from fire and lamps."""
import math
import random

import town_lib as L
from town_lib import box, cyl, sph, prim, gable, mat, point, flame, lantern, barrel


def palette():
    P = {}
    P["st"], P["sd"], P["fl"] = L.stone_set()
    P["sl"] = mat("stone_lt", (84, 88, 106), (134, 138, 156), tex="stone", scale=2.6)
    P["wd"] = mat("wood_d", (50, 36, 28), (82, 58, 42), tex="plank", scale=3.5)
    P["wl"] = mat("wood_l", (78, 56, 40), (112, 82, 56), tex="plank", scale=3.5)
    P["slate"] = mat("slate", (34, 38, 52), (62, 68, 90), tex="roof", scale=7.0)
    P["tile"] = mat("tile", (68, 30, 34), (112, 52, 48), tex="roof", scale=7.0)
    P["iron"] = mat("iron", (34, 36, 44), rough=0.5)
    P["steel"] = mat("steel", (96, 104, 124), rough=0.45)
    P["gold"] = mat("gold", (176, 134, 54), rough=0.4)
    P["bone"] = mat("bone", (206, 196, 166))
    P["black"] = mat("black", (8, 8, 12))
    P["crim"] = mat("crim", (104, 24, 34))
    P["plum"] = mat("plum", (74, 34, 100))
    return P


# ---------------------------------------------------------------- a board (the street's)
def board():
    P = palette()
    box(P["fl"], 0, 0, 0, 8.6, 3.8, 0.14)
    for x in (-3.2, 3.2):
        box(P["sd"], x, 0, 0.14, 1.0, 1.0, 0.5)
        box(P["wd"], x, 0, 0.64, 0.5, 0.5, 5.2)
    box(P["wl"], 0, 0.05, 1.0, 6.4, 0.35, 3.6)
    for z in (1.0, 4.4):
        box(P["wd"], 0, -0.2, z, 6.7, 0.18, 0.22)
    for x in (-3.15, 3.15):
        box(P["wd"], x, -0.2, 1.0, 0.22, 0.18, 3.6)
    box(P["wd"], 0, -0.2, 2.6, 6.2, 0.1, 0.1)
    gable(P["slate"], 0, 0, 5.75, 8.2, 2.8, 1.3)
    box(P["wd"], 0, -0.9, 5.7, 7.2, 0.2, 0.2)
    r = random.Random(5)
    paper = [mat("pp1", (206, 196, 160)), mat("pp2", (170, 150, 104)), mat("pp3", (190, 176, 140)), mat("pp4", (150, 70, 60))]
    ink = mat("ink", (38, 30, 30))
    pin = mat("pin", (180, 30, 30))
    spots = [(-2.4, 3.6), (-0.8, 3.7), (0.9, 3.5), (2.5, 3.6), (-2.6, 1.9), (-1.2, 1.6), (2.0, 1.9), (3.0, 1.5), (-0.2, 1.5)]
    for k, (x, z) in enumerate(spots):
        w, h = r.uniform(0.7, 1.0), r.uniform(0.9, 1.2)
        rot = r.uniform(-7, 7)
        box(paper[k % 4], x, -0.2 - 0.04 * (k % 3), z, w, 0.03, h, rot=(0, rot, 0))
        for ln in range(3):
            box(ink, x, -0.3 - 0.04 * (k % 3), z + 0.2 + ln * 0.22, w * 0.7, 0.02, 0.07, rot=(0, rot, 0))
        sph(pin, x, -0.28, z + h - 0.12, 0.12, 0.08, 0.12, seg=6)
    box(paper[1], 0.9, -0.34, 2.3, 1.5, 0.03, 1.9, rot=(0, 2, 0))       # the big bill in the middle
    cyl(mat("bill_r", (140, 30, 34)), 0.9, -0.37, 2.75, 0.9, 0.02, seg=12).rotation_euler = (math.pi / 2, 0, 0)
    sph(P["bone"], 0.9, -0.44, 2.85, 0.42, 0.1, 0.42)
    box(P["bone"], 0.9, -0.44, 2.5, 0.3, 0.1, 0.16)
    box(P["black"], 0.78, -0.5, 2.9, 0.1, 0.05, 0.1)
    box(P["black"], 1.02, -0.5, 2.9, 0.1, 0.05, 0.1)
    box(P["iron"], 3.8, -0.1, 4.2, 0.9, 0.08, 0.08)
    lantern(4.1, -0.1, 3.55, 1.0, 100)
    barrel(4.6, -1.2, 0.14, 0.8)
    for k, dx in enumerate((-0.15, 0.0, 0.15)):
        cyl(P["bone"], 4.6 + dx, -1.2 + dx, 0.9, 0.12, 0.6, seg=6)
    prim("box", P["wd"], (-3.7, -0.9, 1.4), (0.18, 0.18, 2.6), rot=(0, 0, 0))
    point(1.0, -1.2, 2.8, 250, (1.0, 0.62, 0.3), 0.5)
    return dict(res=(1230, 1180), cz=3.2, turn=22, amb=0.8)


# ---------------------------------------------------------------- a brazier: a fire to sit at
def brazier():
    P = palette()
    cyl(P["fl"], 0, 0, 0, 2.4, 0.14, seg=10)
    for k in range(3):
        a = k * math.tau / 3 + 0.4
        prim("box", P["iron"], (0.4 * math.cos(a), 0.4 * math.sin(a), 0.4), (0.12, 0.12, 0.8), rot=(0, 0, 0))
    cyl(P["iron"], 0, 0, 0.75, 1.0, 0.4, top=1.5, seg=9)
    cyl(P["steel"], 0, 0, 1.12, 1.55, 0.07, seg=9)
    cyl(mat("embers", (170, 50, 14), emit=1.0), 0, 0, 1.1, 1.25, 0.04, seg=9)
    flame(0, 0, 1.12, 1.0)
    point(0, -0.6, 1.8, 200, (1.0, 0.5, 0.2), 0.4)
    return dict(res=(520, 560), cz=1.3, turn=30, amb=0.7)


BUILDERS = {"board": board, "brazier": brazier}
