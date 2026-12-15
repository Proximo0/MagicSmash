"""The town's rooms seen from inside (the tavern, the guild hall, the training yard, a house): one builder per picture,
in the village's style and at its scale (village_models.py: face-on, metres, z up, the origin the middle of the front
foot, the thing running back along +Y). build_town.py renders them as ui_village_<id>.png with their anchors, and
tools/town/rooms.py stands them in each room's plan.

A room's back wall is one wide picture standing on the floor's north edge; the side and south walls are painted into
the room's floor by rooms.py. Night outside: windows are dark, the light is the fire's, the lamps' and the candles'."""
import math
import random

import town_lib as L
from town_lib import box, cyl, cone, sph, prim, mat, point, lantern, barrel, crate
from village_models import (anchor, begin, spec, tri, beam, disc, window, arch_window, door, frame_wall, torch,
                            banner, bottles, sack, bench, table, tankard, shield, palis, wall_lantern, house, dormer)


def _fireplace(P, x, w=4.6, h=4.6, open_w=2.4, open_h=1.7, m=None):
    """A stone chimney breast against the wall (face at y=0), its fire burning in the opening; the client lights it."""
    m = m or P["st"]
    box(m, x, -0.5, 0, w, 1.0, h)
    box(P["sd"], x, -0.55, h, w + 0.2, 1.1, 0.2)
    box(P["black"], x, -1.0, 0.25, open_w, 0.6, open_h)                       # the soot-black mouth
    box(P["sd"], x, -1.25, 0, open_w + 1.2, 0.9, 0.25)                        # the hearthstone
    box(P["wd"], x, -1.12, 0.25 + open_h, w + 0.4, 0.4, 0.3)                  # the mantel beam
    box(P["coal"], x, -1.0, 0.27, open_w - 0.4, 0.5, 0.06)
    for k, rz in enumerate((15, -25, 80)):
        prim("cyl", P["log"], (x, -1.05, 0.38 + 0.08 * k), (0.24, 0.24, 1.4), rot=(90, 0, rz), seg=7, r2=0.85)
    for sx in (-1, 1):                                                        # the firedogs
        box(P["iron"], x + sx * 0.7, -1.3, 0.25, 0.1, 0.5, 0.5)
    anchor("fire", x, -1.05, 0.45, 1.5)
    point(x, -1.8, 1.2, 1400, (1.0, 0.55, 0.22), 0.6)
    return 0.25 + open_h + 0.3


def _plates(P, x0, y, z, n):
    for k in range(n):
        disc(P["bone"] if k % 2 else P["cloth"], x0 + k * 0.5, y, z + 0.24, 0.42, 0.04, 10)


def _shelf(P, x, y, z, w, seed):
    box(P["wd"], x, y - 0.18, z, w, 0.36, 0.08)
    for sx in (-1, 1):
        box(P["iron"], x + sx * (w / 2 - 0.2), y - 0.08, z - 0.3, 0.06, 0.16, 0.3)
    r = random.Random(seed)
    kx = x - w / 2 + 0.3
    while kx < x + w / 2 - 0.3:
        pick = r.random()
        if pick < 0.45:
            bottles(P, kx, y - 0.18, z + 0.08, 2, seed=int(kx * 10))
            kx += 0.7
        elif pick < 0.75:
            disc(P["bone"], kx + 0.2, y - 0.1, z + 0.32, 0.46, 0.04, 10)
            kx += 0.6
        else:
            tankard(P, kx + 0.15, y - 0.18, z + 0.08)
            tankard(P, kx + 0.4, y - 0.2, z + 0.08)
            kx += 0.7


def _ham(P, x, y, z):
    box(P["rope"], x, y, z - 0.3, 0.04, 0.04, 0.3)
    sph(mat("v_ham", (110, 60, 46), (150, 92, 64), tex="stone", scale=6), x, y, z - 0.62, 0.36, 0.3, 0.52, seg=7)


def _herbs(P, x, y, z):
    box(P["rope"], x, y, z - 0.25, 0.03, 0.03, 0.25)
    cone(P["leaf"], x, y, z - 0.75, 0.3, 0.5, seg=5, tip=0.1)


# ---------------------------------------------------------------- THE TAVERN
def tavern_back():
    """The tavern's back wall: oak boards to the waist, plaster and dark frames above, a big stone fireplace in the
    middle with tankards on its mantel and a stag's antlers over it, shelves of bottles and plates each side, hams
    and herbs from the beam, two night windows and lanterns."""
    P = begin()
    W, H = 32.0, 5.2
    box(P["pl"], 0, 0.3, 0, W, 0.6, H)                                     # its face is y=0
    box(P["bd"], 0, -0.05, 0, W, 0.1, 1.2)
    box(P["wd"], 0, -0.12, 1.2, W, 0.16, 0.14)
    frame_wall(P, -W / 2, W / 2, 0.0, 1.3, H, posts=17, braces=False, rail=False)
    box(P["wd"], 0, -0.3, H - 0.35, W, 0.5, 0.35)                              # the ceiling's beam along the wall
    mz = _fireplace(P, 0.0)
    for k in range(5):
        tankard(P, -1.4 + k * 0.7, -1.2, mz + 0.3)
    # antlers over the mantel (a stag's, nothing worse)
    sph(P["wl"], 0, -0.5, 3.6, 0.5, 0.2, 0.6, seg=8)
    for sx in (-1, 1):
        beam(P["bone"], sx * 0.2, 3.8, sx * 1.0, 4.4, -0.6, 0.1, 0.1)
        beam(P["bone"], sx * 0.6, 4.1, sx * 0.5, 4.6, -0.6, 0.08, 0.08)
        beam(P["bone"], sx * 0.9, 4.3, sx * 1.3, 4.7, -0.6, 0.08, 0.08)
    for sx in (-1, 1):
        for k, z in enumerate((1.9, 2.8)):
            _shelf(P, sx * 5.0, 0.0, z, 3.4, 7 + k + (sx + 1) * 5)
        window(P, sx * 11.0, 0.0, 2.0, 1.3, 1.5, lit=False)
        wall_lantern(P, sx * 3.0, 0.0, 2.6, -sx, 90)
        wall_lantern(P, sx * 8.2, 0.0, 2.6, sx, 70)
        for k in range(4):
            if k % 2:
                _herbs(P, sx * (6.6 + k * 0.5), -0.4, H - 0.4)
            else:
                _ham(P, sx * (6.6 + k * 0.5), -0.4, H - 0.4)
        shield(P, sx * 14.0, 0.0, 3.0, P["crim"] if sx < 0 else P["green"], 0.9)
    # a slate of the day's fare by the left window
    box(P["wd"], -13.4, -0.08, 1.8, 1.3, 0.1, 1.0)
    box(P["dark"], -13.4, -0.14, 1.88, 1.1, 0.06, 0.84)
    for k in range(4):
        box(P["bone"], -13.55 + (k % 2) * 0.25, -0.18, 2.0 + k * 0.17, 0.6, 0.03, 0.04)
    return spec(W, H + 0.3, cz=2.6, amb=0.8)


def bar():
    """The bar's counter: a front of panelled oak, a worn top with tankards, a jug and a candle; a step behind it."""
    P = begin()
    W = 7.0
    box(P["wd"], 0, 0.45, 0, W, 0.9, 1.15)
    box(P["wl"], 0, 0.42, 1.15, W + 0.3, 1.05, 0.12)
    for k in range(7):
        box(P["bd"], -W / 2 + 0.5 + k * 1.0, -0.02, 0.12, 0.8, 0.06, 0.86)
    box(P["sd"], 0, -0.05, 0, W + 0.2, 0.14, 0.12)
    for k, x in enumerate((-2.6, -1.9, 0.4, 1.0, 2.8)):
        tankard(P, x, 0.3 + 0.1 * (k % 2), 1.27)
    cyl(P["clay"] if "clay" in P else P["wl"], -0.8, 0.45, 1.27, 0.34, 0.42, seg=8, top=0.7)
    cyl(mat("tallow", (196, 180, 134)), 1.8, 0.5, 1.27, 0.12, 0.26, seg=6)
    L.flame(1.8, 0.5, 1.53, 0.22)
    anchor("lantern", 1.8, 0.4, 1.65, 0.3)
    return spec(W + 0.6, 1.8, cz=0.8)


def bar_back():
    """Behind the bar: a rack of three casks on their sides, taps in their heads, a shelf of bottles over them."""
    P = begin()
    W = 7.0
    for sx in (-1, 1):
        box(P["wd"], sx * (W / 2 - 0.2), 0.6, 0, 0.3, 1.2, 2.9)
    box(P["wd"], 0, 0.6, 0.0, W, 1.2, 0.2)
    wood = mat("barrel", (84, 56, 36), (112, 78, 50), tex="plank", scale=4)
    iron = P["iron"]
    for k in range(3):
        x = -2.2 + k * 2.2
        c = prim("cyl", wood, (x, 0.6, 1.0), (1.5, 1.5, 1.2), rot=(90, 0, 0), seg=12)
        for dy in (-0.42, 0.42):
            prim("cyl", iron, (x, 0.6 + dy, 1.0), (1.56, 1.56, 0.07), rot=(90, 0, 0), seg=12)
        box(P["gold"], x, -0.08, 0.55, 0.1, 0.18, 0.1)                       # the tap
        box(P["gold"], x, -0.18, 0.45, 0.08, 0.08, 0.14)
    box(P["wd"], 0, 0.6, 1.8, W, 1.0, 0.1)
    box(P["wd"], 0, 0.95, 2.4, W, 0.5, 0.08)
    bottles(P, -3.0, 0.8, 2.48, 20, seed=3)
    box(P["bd"], 0, 1.2, 0, W, 0.1, 3.0)
    return spec(W + 0.6, 3.4, cz=1.5)


def tavern_table():
    """A square table with a stool on each side and a bench behind; tankards, a plate of bread, a candle."""
    P = begin()
    table(P, 0, 0.8, 1.8, 1.4)
    bench(P, 0, 1.9, 0.0, 1.9)
    for sx in (-1, 1):
        cyl(P["wl"], sx * 1.35, 0.8, 0.0, 0.5, 0.5, seg=8)
        cyl(P["wd"], sx * 1.35, 0.8, 0.0, 0.42, 0.42, seg=8)
    tankard(P, -0.5, 0.6, 0.8)
    tankard(P, 0.45, 1.0, 0.8)
    disc(P["bone"], 0.0, 0.7, 0.86, 0.45, 0.04, 10)
    sph(P["straw"], 0.0, 0.7, 0.88, 0.3, 0.22, 0.14, seg=6)
    cyl(mat("tallow", (196, 180, 134)), 0.3, 1.2, 0.8, 0.1, 0.22, seg=6)
    L.flame(0.3, 1.2, 1.02, 0.2)
    anchor("lantern", 0.3, 1.1, 1.15, 0.3)
    point(0.3, 0.6, 1.3, 30, (1.0, 0.6, 0.25), 0.1)
    return spec(3.6, 1.8, cz=0.7)


def tavern_long():
    """A long trestle table with a bench each side, a spill of tankards and a joint on a board."""
    P = begin()
    table(P, 0, 1.0, 4.2, 1.0)
    bench(P, 0, 0.1, 0.0, 4.0)
    bench(P, 0, 1.9, 0.0, 4.0)
    for k, x in enumerate((-1.7, -0.9, 0.6, 1.5)):
        tankard(P, x, 0.8 + 0.3 * (k % 2), 0.8)
    box(P["wl"], -0.1, 1.0, 0.8, 0.9, 0.5, 0.05)
    sph(mat("v_ham", (110, 60, 46), (150, 92, 64), tex="stone", scale=6), -0.1, 1.0, 0.95, 0.6, 0.36, 0.22, seg=7)
    cyl(mat("tallow", (196, 180, 134)), 1.0, 1.1, 0.8, 0.1, 0.25, seg=6)
    L.flame(1.0, 1.1, 1.05, 0.2)
    anchor("lantern", 1.0, 1.0, 1.18, 0.3)
    return spec(4.8, 1.8, cz=0.7)


def storyteller_chair():
    """The old storyteller's corner: a high-backed settle by a small table, a pipe and a book on it, a lamp."""
    P = begin()
    box(P["wd"], 0, 0.5, 0, 1.6, 0.9, 0.5)
    box(P["crim"], 0, 0.45, 0.5, 1.5, 0.8, 0.12)
    box(P["wd"], 0, 0.95, 0, 1.6, 0.14, 2.2)
    for sx in (-1, 1):
        box(P["wd"], sx * 0.78, 0.5, 0, 0.12, 0.9, 1.0)
    box(P["wl"], 1.5, 0.5, 0, 0.7, 0.7, 0.75)
    box(P["crim"], 1.45, 0.45, 0.75, 0.45, 0.32, 0.1)
    box(P["bone"], 1.45, 0.45, 0.85, 0.4, 0.28, 0.02)
    lantern(1.6, 0.6, 0.77, 0.8, 50)
    anchor("lantern", 1.6, 0.45, 0.95, 0.4)
    return spec(3.2, 2.4, cz=1.0)


# ---------------------------------------------------------------- THE GUILD HALL
def hall_back():
    """The guild hall's back wall: dressed stone with pilasters, two tall dark windows, banners of the town's flame,
    cressets, shields and crossed spears, and a great fireplace at its west end."""
    P = begin()
    W, H = 32.0, 6.2
    box(P["ash"], 0, 0.35, 0, W, 0.7, H)
    box(P["ashd"], 0, -0.06, 0, W, 0.12, 0.5)
    box(P["sd"], 0, -0.2, H - 0.4, W, 0.5, 0.4)
    for k in range(9):
        x = -W / 2 + 0.5 + k * (W - 1.0) / 8
        box(P["ashd"], x, -0.25, 0, 0.8, 0.5, H - 0.4)
        box(P["sd"], x, -0.3, 0, 1.0, 0.6, 0.4)
    mz = _fireplace(P, -10.0, w=5.0, h=H - 0.4, open_w=2.8, open_h=2.0, m=P["sl"])
    shield(P, -10.0, -1.1, mz + 1.4, P["blue"], 1.2)
    for sx in (-1, 1):
        beam(P["wl"], -10.0 - sx * 1.2, mz + 0.6, -10.0 + sx * 1.2, mz + 2.4, -1.1, 0.08, 0.06)
    for x in (-3.0, 9.5):
        arch_window(P, x, 0.0, 2.0, 1.4, 3.2, lit=False)
    for x, m in ((-6.1, "blue"), (1.95, "crim"), (6.4, "blue"), (12.6, "crim")):
        banner(P, x, -0.3, H - 0.6, 1.2, 2.6, m=P[m])
    for x in (-13.8, -6.1, 6.4, 13.8):
        torch(P, x, -0.45, 2.3, 160)
    for x, m in ((-14.9, "crim"), (14.9, "green")):
        shield(P, x, -0.3, 3.6, P[m], 1.0)
    return spec(W, H + 0.3, cz=3.0, amb=0.75)


def guild_board():
    """The guild's board: a tall oak frame of notices under the guild's own banner, a lectern before it with the
    roll of members, two candles."""
    P = begin()
    for sx in (-1, 1):
        box(P["wd"], sx * 1.3, 0.3, 0, 0.24, 0.24, 3.4)
    box(P["wd"], 0, 0.3, 3.2, 3.0, 0.3, 0.26)
    box(P["bd"], 0, 0.36, 0.9, 2.4, 0.12, 2.2)
    r = random.Random(11)
    for k in range(7):
        x = -0.85 + (k % 4) * 0.58 + r.uniform(-0.08, 0.08)
        z = 1.2 + (k // 4) * 0.95 + r.uniform(-0.1, 0.1)
        box(P["bone"] if k % 3 else P["cloth"], x, 0.27, z, 0.44, 0.04, 0.56)
        box(P["crim"], x, 0.24, z + 0.46, 0.08, 0.03, 0.08)
    banner(P, 0, 0.14, 4.4, 1.3, 1.0, m=P["blue"])
    box(P["wd"], 0, -0.6, 0, 0.3, 0.3, 1.0)
    prim("box", P["wl"], (0, -0.6, 1.08), (0.9, 0.6, 0.08), rot=(-20, 0, 0))
    box(P["bone"], 0, -0.62, 1.13, 0.7, 0.45, 0.03)
    for sx in (-1, 1):
        cyl(mat("tallow", (196, 180, 134)), sx * 1.6, 0.0, 0.0, 0.16, 1.1, seg=6)
        L.flame(sx * 1.6, 0.0, 1.1, 0.26)
        anchor("lantern", sx * 1.6, -0.1, 1.25, 0.35)
    return spec(3.8, 4.9, cz=2.1)


def hall_table():
    """The feast table: long oak boards on trestles, benches both sides, candlesticks, plates and a roast."""
    P = begin()
    table(P, 0, 1.0, 7.0, 1.2)
    bench(P, 0, 0.0, 0.0, 6.6)
    bench(P, 0, 2.0, 0.0, 6.6)
    _plates(P, -2.8, 1.0, 0.56, 12)
    for x in (-2.2, 0.0, 2.2):
        cyl(P["gold"], x, 1.0, 0.8, 0.14, 0.4, seg=6)
        cyl(mat("tallow", (196, 180, 134)), x, 1.0, 1.2, 0.1, 0.25, seg=6)
        L.flame(x, 1.0, 1.45, 0.22)
        anchor("lantern", x, 0.9, 1.55, 0.3)
    sph(mat("v_ham", (110, 60, 46), (150, 92, 64), tex="stone", scale=6), 1.1, 1.05, 0.95, 0.7, 0.4, 0.26, seg=7)
    for k, x in enumerate((-3.0, -1.2, 0.8, 2.9)):
        tankard(P, x, 0.75 + 0.45 * (k % 2), 0.8)
    return spec(7.6, 2.0, cz=0.8)


def hall_seat():
    """The guild master's high seat on a low dais, a wolf's pelt over it."""
    P = begin()
    box(P["sd"], 0, 0.5, 0, 3.0, 1.6, 0.3)
    box(P["wd"], 0, 0.6, 0.3, 1.3, 1.0, 0.6)
    box(P["crim"], 0, 0.55, 0.9, 1.2, 0.9, 0.12)
    box(P["wd"], 0, 1.05, 0.3, 1.3, 0.18, 2.6)
    cone(P["gold"], 0, 1.0, 2.9, 0.3, 0.4, seg=4)
    for sx in (-1, 1):
        box(P["wd"], sx * 0.62, 0.6, 0.3, 0.14, 1.0, 1.2)
        cone(P["gold"], sx * 0.62, 1.05, 2.9, 0.2, 0.3, seg=4)
    box(mat("v_pelt", (92, 86, 80), (130, 122, 110), tex="stone", scale=7), 0, 0.85, 1.0, 1.1, 0.3, 1.3)
    return spec(3.4, 3.4, cz=1.4)


def brazier_stand():
    """An iron brazier on three legs; the client lights its fire."""
    P = begin()
    for k in range(3):
        a = k / 3 * math.tau + 0.4
        prim("box", P["iron"], (math.cos(a) * 0.35, 0.5 + math.sin(a) * 0.35, 0.5), (0.08, 0.08, 1.1), rot=(math.sin(a) * 14, -math.cos(a) * 14, 0))
    cyl(P["iron"], 0, 0.5, 0.95, 0.8, 0.35, top=1.4, seg=9)
    box(P["coal"], 0, 0.5, 1.28, 0.7, 0.7, 0.06)
    anchor("fire", 0, 0.5, 1.32, 0.9)
    point(0, 0.0, 1.8, 600, (1.0, 0.55, 0.22), 0.4)
    return spec(1.6, 1.9, cz=0.8)


# ---------------------------------------------------------------- THE TRAINING YARD
def dummy():
    """A straw man on a post with a cross-arm, a rag tabard and an old helm; well hit."""
    P = begin()
    box(P["wd"], 0, 0.3, 0, 1.0, 0.18, 0.14)
    box(P["wd"], 0, 0.3, 0, 0.18, 1.0, 0.14)
    cyl(P["wl"], 0, 0.3, 0, 0.26, 1.9, seg=8)
    box(P["wl"], 0, 0.3, 1.45, 1.5, 0.13, 0.13)
    cyl(P["straw"], 0, 0.3, 0.7, 0.8, 1.05, seg=10)
    box(P["crim"], 0, 0.0, 0.85, 0.7, 0.06, 0.7)
    sph(P["straw"], 0, 0.3, 2.05, 0.5)
    cone(P["iron"], 0, 0.3, 2.2, 0.54, 0.28, seg=8)
    for sx in (-1, 1):
        sph(P["straw"], sx * 0.78, 0.3, 1.5, 0.28, 0.22, 0.24, seg=6)
    for k in range(5):                                                  # straw spilling from the cuts
        prim("box", P["straw"], (-0.3 + k * 0.15, 0.0, 0.9 + (k % 3) * 0.2), (0.03, 0.02, 0.22), rot=(0, 30 - k * 15, 0))
    return spec(2.0, 2.6, cz=1.1)


def target():
    """An archery butt: straw on a stand of three legs, its painted rings, arrows in it."""
    P = begin()
    for lx in (-0.45, 0.45):
        prim("box", P["wd"], (lx, 0.3, 0.8), (0.12, 0.12, 1.7), rot=(lx * 14, 0, 0))
    prim("box", P["wd"], (0, 0.9, 0.7), (0.12, 0.12, 1.6), rot=(-30, 0, 0))
    cyl_ = prim("cyl", P["straw"], (0, 0.2, 1.35), (1.5, 1.5, 0.4), rot=(90, 0, 0), seg=16)
    for r_, m_ in [(1.3, P["bone"]), (0.95, P["crim"]), (0.6, P["bone"]), (0.26, P["crim"])]:
        disc(m_, 0, -0.02 - (1.3 - r_) * 0.02, 1.35, r_, 0.06, 14)
    for ax, az, rz in ((0.15, 1.45, 10), (-0.35, 1.2, -15), (0.4, 1.0, 25)):
        prim("box", P["wl"], (ax, -0.35, az), (0.04, 0.7, 0.04), rot=(8, 0, rz))
        box(P["bone"], ax, -0.68, az - 0.03, 0.08, 0.1, 0.08)
    return spec(2.0, 2.4, cz=1.0)


def weapon_rack():
    """A rack of practice arms: wooden swords, spears, axes and a stack of round shields."""
    P = begin()
    for x in (-1.4, 1.4):
        box(P["wd"], x, 0.3, 0, 0.18, 0.18, 2.0)
    for z in (0.45, 1.5):
        box(P["wd"], 0, 0.3, z, 3.0, 0.16, 0.12)
    bright = mat("v_steel_b", (176, 184, 204), rough=0.35)
    for k in range(7):
        x = -1.2 + k * 0.4
        tilt = (k - 3) * 2.5
        if k % 3 == 0:
            prim("box", P["wl"], (x, 0.2, 1.15), (0.08, 0.08, 2.2), rot=(0, tilt, 0))
            cone(bright, x - math.sin(math.radians(tilt)) * 1.1, 0.2, 2.25, 0.2, 0.45, seg=4)
        elif k % 3 == 1:
            prim("box", P["wl"], (x, 0.2, 1.0), (0.16, 0.06, 1.3), rot=(0, tilt, 0))
            box(P["wd"], x, 0.2, 0.42, 0.42, 0.08, 0.08)
        else:
            prim("box", P["wl"], (x, 0.2, 0.95), (0.08, 0.08, 1.5), rot=(0, tilt, 0))
            box(bright, x + 0.16, 0.2, 1.42, 0.4, 0.06, 0.36)
    for k in range(3):
        disc(P["crim"] if k % 2 else P["blue"], 1.95, -0.1 + k * 0.12, 0.45 + k * 0.05, 0.85, 0.08, 12)
    return spec(4.2, 2.6, cz=1.1)


def ring_post():
    """A post of the duelling ring: a stake with a rope coil at its head and a pennant."""
    P = begin()
    box(P["sd"], 0, 0.2, 0, 0.4, 0.4, 0.15)
    cyl(P["wd"], 0, 0.2, 0.15, 0.24, 1.6, seg=7)
    cyl(P["rope"], 0, 0.2, 1.3, 0.32, 0.18, seg=8)
    box(P["wd"], 0, 0.2, 1.75, 0.04, 0.04, 0.4)
    tri(P["crim"], [(0.02, 2.15), (0.02, 1.85), (0.55, 2.0)], 0.18, 0.22)
    return spec(1.2, 2.4, cz=1.0)


# ---------------------------------------------------------------- A HOUSE
def house_back():
    """A house's back wall from inside: plaster between dark oak frames over a boarded dado, a small fireplace
    hood of stone (cold: a HEARTH piece is the fire), two shuttered windows, a door to the stair, pegs and a shelf."""
    P = begin()
    W, H = 33.0, 4.6
    box(P["pl"], 0, 0.25, 0, W, 0.5, H)
    box(P["bd"], 0, -0.05, 0, W, 0.1, 1.1)
    box(P["wd"], 0, -0.1, 1.1, W, 0.14, 0.12)
    frame_wall(P, -W / 2, W / 2, 0.0, 1.2, H, posts=12, braces=True, rail=True)
    box(P["wd"], 0, -0.25, H - 0.3, W, 0.4, 0.3)
    for x in (-9.0, 9.0):
        window(P, x, 0.0, 1.8, 1.2, 1.4, lit=False)
    door(P, -14.5, 0.0, 1.2, 2.3, stone=False, step=False)
    for k in range(4):                                                  # pegs with a cloak and a bag
        box(P["wd"], 12.0 + k * 0.6, -0.15, 2.4, 0.08, 0.2, 0.08)
    box(P["blue"], 12.6, -0.25, 1.3, 0.5, 0.1, 1.1)
    sack(P, 13.8, -0.3, 1.3, 0.6)
    _shelf(P, -4.0, 0.0, 2.6, 3.0, 21)
    _shelf(P, 4.0, 0.0, 2.6, 3.0, 22)
    for x in (-6.5, 6.5):
        wall_lantern(P, x, 0.0, 2.4, 1 if x < 0 else -1, 60)
    return spec(W, H + 0.3, cz=2.3, amb=0.8)


# ---------------------------------------------------------------- THE MARKET SQUARE and THE STREETS (15 Dec 2026)
def _awning(P, cloths, w, y0, y1, z0, z1, stripes):
    """A striped cloth roof sloping from the front (y0, z0) up to the back (y1, z1), its front hem cut in tongues."""
    ang = math.degrees(math.atan2(z1 - z0, y1 - y0))
    ln = math.hypot(z1 - z0, y1 - y0)
    sw = w / stripes
    for k in range(stripes):
        x = -w / 2 + (k + 0.5) * sw
        prim("box", cloths[k % len(cloths)], (x, (y0 + y1) / 2, (z0 + z1) / 2), (sw + 0.01, ln, 0.06), rot=(ang, 0, 0))
        box(cloths[k % len(cloths)], x, y0 - 0.02, z0 - 0.38, sw * 0.8, 0.04, 0.38)          # the hem's tongue


def _stall(cloths, goods, seed, w=3.2):
    """A market stall: four oak posts, a plank counter and a back shelf, a striped awning, a lantern on the front
    beam, and its goods on the boards."""
    P = begin()
    r = random.Random(seed)
    d = 1.7
    for sx in (-1, 1):
        box(P["wd"], sx * (w / 2 - 0.1), 0.1, 0, 0.16, 0.16, 2.25)
        box(P["wd"], sx * (w / 2 - 0.1), d, 0, 0.16, 0.16, 2.75)
    box(P["wd"], 0, 0.1, 2.15, w, 0.16, 0.14)
    box(P["bd"], 0, 0.45, 0, w - 0.3, 0.7, 0.95)                         # the counter's front boards
    box(P["wl"], 0, 0.45, 0.95, w - 0.1, 0.8, 0.08)
    box(P["bd"], 0, d - 0.1, 0, w - 0.3, 0.2, 1.6)                       # the back boards
    box(P["wl"], 0, d - 0.3, 1.35, w - 0.3, 0.45, 0.06)                  # a shelf on them
    _awning(P, cloths, w + 0.5, -0.45, d + 0.3, 2.3, 2.95, 7)
    lantern(w / 2 - 0.55, 0.0, 1.62, 0.85, 90)
    box(P["iron"], w / 2 - 0.55, 0.05, 2.0, 0.04, 0.04, 0.18)
    anchor("lantern", w / 2 - 0.55, -0.1, 1.75)
    x = -w / 2 + 0.45
    while x < w / 2 - 0.4:
        g = goods[r.randrange(len(goods))]
        if g == "crate":
            crate(x + 0.2, 0.5, 1.03, 0.42, r.randrange(20))
            x += 0.6
        elif g == "sacks":
            sack(P, x + 0.2, 0.5, 1.03, 0.5)
            x += 0.55
        elif g == "bottles":
            bottles(P, x, 0.4, 1.03, 3, seed=r.randrange(99))
            x += 0.6
        elif g == "bolts":
            for k in range(3):
                c = cyl([P["crim"], P["blue"], P["cloth"], P["green"]][(k + seed) % 4], x + 0.25, 0.3 + k * 0.2, 1.03 + 0.12, 0.24, 0.6, seg=8)
                c.rotation_euler = (0, math.pi / 2, 0)
            x += 0.7
        elif g == "apples":
            box(P["wd"], x + 0.25, 0.45, 1.03, 0.5, 0.4, 0.14)
            for k in range(5):
                sph(mat("v_apple", (110, 30, 28), (150, 50, 36)), x + 0.1 + (k % 3) * 0.15, 0.4 + (k // 3) * 0.15, 1.2, 0.14, seg=6)
            x += 0.6
        elif g == "pots":
            for k in range(2):
                cyl(mat("v_clay", (92, 54, 38), (130, 82, 56), tex="stone", scale=3), x + 0.15 + k * 0.3, 0.45, 1.03, 0.26, 0.3 + 0.1 * k, top=0.7, seg=9)
            x += 0.62
        elif g == "fish":
            box(P["wd"], x + 0.3, 0.45, 1.03, 0.6, 0.45, 0.08)
            for k in range(3):
                sph(mat("v_fish", (90, 100, 110), (150, 160, 166), rough=0.3), x + 0.3, 0.3 + k * 0.14, 1.14, 0.5, 0.12, 0.08, seg=6)
            x += 0.7
        elif g == "meat":
            _ham(P, x + 0.2, 0.15, 2.1)
            x += 0.5
        else:
            barrel(x + 0.22, 0.5, 1.03, 0.4)
            x += 0.55
    for k in range(r.randrange(2, 4)):                                   # the back shelf
        bottles(P, -w / 2 + 0.5 + k * 0.9, d - 0.35, 1.41, 2, seed=seed + k)
    crate(-w / 2 - 0.35, 0.4, 0, 0.7, seed)
    if seed % 2:
        barrel(w / 2 + 0.4, 0.6, 0, 0.75)
    else:
        sack(P, w / 2 + 0.35, 0.5, 0, 0.7)
    anchor("door", 0, -0.4, 0)
    return spec(w + 1.8, 3.6, cz=1.5, amb=0.85)


def stall_a():
    """A stall under red and bone stripes: cloth, pots and apples."""
    P = begin()
    return _stall([P["crim"], P["cloth"]], ["bolts", "pots", "apples", "crate"], 3)


def stall_b():
    """A stall under green and ochre stripes: sacks, a barrel, bottles."""
    P = begin()
    return _stall([P["green"], mat("v_ochre", (120, 92, 40), (150, 118, 56))], ["sacks", "bottles", "barrel", "crate"], 8)


def stall_c():
    """A stall under blue and grey stripes: the fishmonger's and the butcher's."""
    P = begin()
    return _stall([P["blue"], mat("v_grey", (80, 80, 86), (110, 108, 110))], ["fish", "meat", "fish", "crate"], 11)


def terrace_a():
    """A narrow town house of two storeys, its dark plastered gable to the lane under slates, jettied over a ground
    floor of dark stone, a shop sign by the door."""
    begin()
    house(w=4.8, d=5.6, floors=2, ridge="y", roof="slate", ground="sd", upper="pd", door_x=1.0, wins=((-1.1, False),),
          up_wins=((-1.1, True), (1.1, False)), gable_win=False, lamp=0.2, sign_kind="tankard", sign_x=1.9)
    return spec(6.2, 9.8)


def terrace_b():
    """A broad town house under slates: dressed stone below, dark plaster above, a dormer and a chimney."""
    P = begin()
    h = house(w=5.6, d=5.0, floors=2, ridge="x", roof="slate", ground="ash", upper="pd", door_x=1.3,
              wins=((-1.4, False),), up_wins=((-1.4, True), (1.4, False)), chim=(2.2, 3.0), lamp=0.5)
    dormer(P, -0.6, 0.9 + h["yf"], h["top"] + 0.6, "slate", lit=True)
    return spec(7.0, 9.2)


def terrace_c():
    """A tall thin house of boards and plaster, its gable to the lane, a shuttered upper window."""
    begin()
    house(w=4.2, d=5.4, floors=2, ridge="y", roof="slate", ground="pl", upper="pd", door_x=0.9, wins=((-1.0, False),),
          up_wins=((0.0, True),), gable_win=False, lamp=1.7, boards=True)
    return spec(5.6, 9.8)


def terrace_d():
    """A low thatched house between the tall ones, a chimney at its end."""
    begin()
    house(w=5.0, d=4.4, floors=1, roof="th", ground="pl", door_x=0.4, wins=((-1.4, True),), chim=(-1.9, 2.4), lamp=1.2)
    return spec(6.4, 6.6)



BUILDERS = {
    "tavern_back": tavern_back, "bar": bar, "bar_back": bar_back, "tavern_table": tavern_table, "tavern_long": tavern_long,
    "storyteller": storyteller_chair, "hall_back": hall_back, "guild_board": guild_board, "hall_table": hall_table,
    "hall_seat": hall_seat, "brazier_stand": brazier_stand, "dummy": dummy, "target": target, "weapon_rack": weapon_rack,
    "ring_post": ring_post, "house_back": house_back,
    "stall_a": stall_a, "stall_b": stall_b, "stall_c": stall_c,
    "terrace_a": terrace_a, "terrace_b": terrace_b, "terrace_c": terrace_c, "terrace_d": terrace_d,
}
