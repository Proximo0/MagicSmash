#!/usr/bin/env python3
"""Bakes the town's rooms as the village is baked (bake.py): the tavern, the guild hall, the training yard and a house.

    rooms.py ART_DIR TOWN_DIR [PREVIEW_DIR]

Each room is a plan below (its pictures from tools/char3d/room_models.py and village_models.py, its floor, walls,
lights, stations, townsfolk and the walk grid) and is written beside the village as
  <room>.json           the same shape as village.json (VillageView and Village read either)
  <room>_ground.png     the floor and the tops of the side and south walls, 2 texels a world px
  <room>_light.png      the night's light (bake.py's bake_light: R fire, G lamps, B windows, A the room's own dark)
  <room>_mask.png       no water (the ground shader reads it)
A room's back wall is one wide picture standing on the floor's north edge. Coordinates are the gateway's room
(4096 px square); the fires and arrivals are the gateway's (realm/gateway/src/homes/place.rs `fires`, `arrive_of`,
tested against these files). numpy and Pillow only."""
import json
import math
import random
import sys
import types
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
import bake  # noqa: E402
from paint import fbm, ramp, stones, cobble_colours, PLANK, GAP, COBBLE, JOINT, DIRT, MUD, RUT, YARD as GRASS, FOREST  # noqa: E402
from fx import fire_layout  # noqa: E402

S = bake.S
CELL = bake.CELL
VOID = (14, 12, 13)
WALL_TOP = [(34, 26, 22), (52, 40, 32), (70, 54, 42)]
STONE_TOP = [(46, 44, 48), (66, 62, 64), (86, 80, 78)]
WALL = 14                      # world px: how thick a side or south wall's top is drawn
DOOR = 40                      # the door's gap in the south wall
RUG_RED = [(70, 20, 26), (92, 28, 34), (112, 40, 40)]
RUG_BLUE = [(40, 50, 96), (52, 64, 118), (66, 80, 136)]
GOLD = (150, 116, 52)
SAND = [(120, 102, 74), (138, 118, 86), (156, 136, 100)]

F = {"solid": "foot"}


def foot(w, d):
    return {"solid": "foot", "foot": (w, d)}


ROOMS = {
    "tavern": dict(
        rect=(1764, 1760, 568, 470), floor=(1812, 1880, 2284, 2190), kind="plank", walls="timber", amb=0.5,
        tint=(0.62, 0.54, 0.48), arrive=(2048, 2150, 40, 16), sit_fires=[(2048, 1900)],
        rugs=[("red", 1928, 2036, 2006, 2096), ("red", 2160, 2126, 2262, 2180), ("red", 2090, 2016, 2176, 2070)], hearthstone=(1990, 1880, 2106, 1918),
        things=[
            ("tavern_back", 2048, 1880, {"solid": "none"}),
            ("bar_back", 1890, 1930, foot(110, 18)), ("bar", 1890, 1992, foot(112, 12)),
            ("barrels", 1838, 2050, foot(56, 8)), ("crates", 2262, 1915, foot(36, 8)),
            ("storyteller", 2156, 1932, foot(40, 10)),
            ("tavern_table", 1966, 2066, foot(50, 14)), ("tavern_table", 2132, 2050, foot(50, 14)),
            ("tavern_table", 2240, 1996, foot(50, 14)), ("tavern_table", 2228, 2080, foot(50, 14)),
            ("tavern_table", 1966, 2004, foot(50, 14)), ("tavern_long", 1890, 2140, foot(66, 16)),
            ("tavern_long", 2210, 2158, foot(66, 16)), ("tavern_long", 2120, 2120, foot(66, 16)),
            ("barrels", 1838, 1998, foot(56, 8)), ("woodpile", 1950, 1912, foot(40, 8)),
        ],
        stations=[
            ("bar", "THE BARKEEP", "Food, drink and the talk of the town", (1890, 2010), 44),
            ("storyteller", "THE STORYTELLER", "Tales by the fire", (2140, 1960), 40),
            ("to_plaza", "OUT TO THE VILLAGE", "", (2048, 2192), 40),
        ],
        nodes={"bar_w": (1848, 1962), "bar_e": (1940, 1962), "fire_w": (2004, 1936), "fire_e": (2096, 1940),
               "tab_a": (2046, 2030), "tab_b": (2176, 2096), "tab_c": (1930, 2104)},
        links=[("bar_w", "bar_e"), ("fire_w", "fire_e"), ("fire_w", "tab_a"), ("fire_e", "tab_a"), ("tab_a", "tab_b"),
               ("tab_a", "tab_c")],
        folk=[("THE BARKEEP", 4, 0, ["bar_w", "bar_e"], 10), ("A DROVER", 0, 3, ["fire_w", "tab_b", "tab_c"], 12),
              ("A MINSTREL", 2, 1, ["fire_e", "tab_c", "tab_a"], 14)],
    ),
    "hall": dict(
        rect=(1764, 1760, 568, 470), floor=(1812, 1880, 2284, 2190), kind="flag", walls="stone", amb=0.48,
        tint=(0.58, 0.54, 0.56), arrive=(2048, 2150, 40, 16), sit_fires=[(1902, 1900)],
        rugs=[("blue", 2026, 1890, 2070, 2190)], hearthstone=(1840, 1880, 1966, 1922),
        things=[
            ("hall_back", 2048, 1880, {"solid": "none"}),
            ("guild_board", 2150, 1918, foot(56, 10)), ("hall_seat", 2252, 1912, foot(46, 18)),
            ("hall_table", 1936, 2010, foot(104, 30)), ("hall_table", 2160, 2010, foot(104, 30)),
            ("hall_table", 1936, 2104, foot(104, 30)), ("hall_table", 2160, 2104, foot(104, 30)),
            ("brazier_stand", 1836, 2160, foot(20, 8)), ("brazier_stand", 2260, 2160, foot(20, 8)),
            ("brazier_stand", 2010, 1930, foot(20, 8)), ("weapon_rack", 2236, 1960, foot(60, 8)),
            ("barrels", 1842, 1950, foot(56, 8)),
        ],
        stations=[
            ("guild", "THE GUILD BOARD", "Members, notices, the guild's bank", (2150, 1940), 46),
            ("to_plaza", "OUT TO THE VILLAGE", "", (2048, 2192), 40),
        ],
        nodes={"board": (2110, 1950), "seat": (2240, 1950), "aisle": (2048, 1990), "west": (1880, 1960),
               "door_w": (1960, 2140), "door_e": (2140, 2140)},
        links=[("board", "seat"), ("board", "aisle"), ("aisle", "west"), ("aisle", "door_w"), ("aisle", "door_e")],
        folk=[("THE STEWARD", 5, 2, ["board", "west", "seat"], 12), ("A GUILD GUARD", 0, 0, ["door_w", "door_e"], 18)],
    ),
    "yard": dict(
        rect=(1712, 1770, 672, 520), floor=(1760, 1880, 2336, 2240), kind="dirt", walls="fence", amb=0.8,
        tint=None, arrive=(2048, 2200, 50, 16), sit_fires=[(2300, 2176)], ring=(2150, 2140, 58),
        things=[
            *[("palisade_b" if k == 2 else "palisade", 1790 + k * 117, 1880, {"solid": "none"}) for k in range(6)],
            ("trainer", 1880, 1932), ("weapon_rack", 2000, 1912, foot(60, 8)),
            ("dummy", 2010, 1996, foot(14, 8)), ("dummy", 2060, 1990, foot(14, 8)), ("dummy", 2110, 1996, foot(14, 8)),
            ("target", 2236, 1926, foot(24, 8)), ("target", 2296, 1934, foot(24, 8)),
            ("ring_post", 2094, 2088, {**foot(6, 4), "station": "duel"}), ("ring_post", 2206, 2088, foot(6, 4)),
            ("ring_post", 2094, 2192, foot(6, 4)), ("ring_post", 2206, 2192, foot(6, 4)),
            ("brazier_stand", 2300, 2182, foot(20, 8)), ("haystack", 1796, 2060, foot(30, 12)),
            ("crates", 1800, 2196, foot(36, 8)), ("barrels", 2316, 2050, foot(56, 8)),
            *[("tree_pine" if k % 2 else "tree_pine_b", 1734, 1960 + k * 110, foot(10, 6)) for k in range(3)],
            *[("tree_pine_b" if k % 2 else "tree_pine", 2362, 1990 + k * 110, foot(10, 6)) for k in range(3)],
            *[("fence", x, 2244, foot(58, 6)) for x in (1790, 1848, 1906, 1964, 2132, 2190, 2248, 2306)],
        ],
        stations=[
            ("trainer", "THE WEAPONS MASTER", "Skills and points", (1880, 1962), 46),
            ("dummy", "THE DUMMIES", "Strike one, read your damage a second", (2060, 2016), 44),
            ("duel", "THE DUEL RING", "Challenge a hero, answer a challenge", (2150, 2140), 52),
            ("to_plaza", "OUT TO THE VILLAGE", "", (2048, 2236), 40),
        ],
        nodes={"tr": (1890, 1980), "rack": (1960, 1950), "tgt": (2266, 1980), "hay": (1830, 2100), "east": (2300, 2120)},
        links=[("tr", "rack"), ("tr", "hay"), ("rack", "tgt"), ("tgt", "east")],
        folk=[("THE WEAPONS MASTER", 0, 0, ["tr", "rack"], 14), ("A SQUIRE", 3, 1, ["tgt", "hay", "east"], 10)],
    ),
    "house": dict(
        rect=(1760, 1720, 576, 600), floor=(1808, 1808, 2288, 2288), kind="plank", walls="timber", amb=0.55,
        tint=(0.6, 0.53, 0.47), arrive=(2048, 2250, 60, 16), sit_fires=[], door_y=2288,
        things=[("house_back", 2048, 1808, {"solid": "none"})],
        stations=[("to_street", "OUT TO THE STREET", "", (2048, 2294), 40)],
        nodes={}, links=[], folk=[],
    ),
}


# ---------------------------------------------------------------- the open-air places (15 Dec 2026)
# THE MARKET SQUARE and a STREET are rooms like the others, but out of doors at night: a cobbled floor worn to earth
# where feet go, gutters and puddles, the town's dark past the walls.
TERRACES = ["terrace_a", "terrace_b", "terrace_c", "terrace_d"]
# A street's houses: two terraces of twelve, each facing south onto its own lane (so every door is seen), doors 0 to
# 11 on the north lane from the west (the plaza end), 12 to 23 on the back lane; the south terrace is split by an
# alley. HomeMap.door_at reads the doors back from street.json.
STREET_STEP = 86
STREET_X0 = 1530
ROW_N = 1840                   # the north terrace's feet (the north lane's north edge)
ROW_S = 2090                   # the south terrace's feet (the back lane's north edge)
ALLEY = 46


def _street_xs(row):
    if row == 0:
        return [STREET_X0 + k * STREET_STEP for k in range(12)]
    return [STREET_X0 + k * STREET_STEP + (ALLEY + 10 if k >= 6 else 0) for k in range(12)]


def _street_things():
    out = []
    rng = random.Random(24)
    last = ""
    for row, y in ((0, ROW_N), (1, ROW_S)):
        for k, x in enumerate(_street_xs(row)):
            i = row * 12 + k
            kind = rng.choice([t for t in TERRACES if t != last])         # no two houses alike side by side
            last = kind
            # The north row's houses stand on the floor's edge; the south row's footprint runs back to the north lane.
            out.append((kind, x, y, {"solid": "foot", "foot": (STREET_STEP - 4, 30 if row == 0 else 142), "flip": rng.random() < 0.5,
                                     "station": "door:%d" % i}))
    ax = STREET_X0 + 5 * STREET_STEP + STREET_STEP / 2 + (ALLEY + 10) / 2
    out += [
        ("board", 1444, 1966, {**foot(36, 10), "station": "board"}),
        ("lamp", 1452, 1852, foot(8, 6)), ("lamp", 1452, 2104, foot(8, 6)), ("lamp", ax, 2104, foot(8, 6)),
        ("lamp", 2620, 1852, foot(8, 6)), ("lamp", 2040, 1852, foot(8, 6)),
        ("well", 2626, 2010, foot(34, 14)), ("cart", 2600, 2192, foot(70, 10)),
        ("woodpile", 2300, 2194, foot(40, 8)), ("crates", 2644, 2104, foot(24, 8)), ("barrels", 1416, 2120, foot(24, 8)),
        ("crates", 1880, 2194, foot(24, 8)), ("barrels", 1620, 1852, foot(24, 6)), ("barrels", 2160, 2194, foot(24, 6)),
        ("crates", 2460, 1852, foot(24, 6)),
    ]
    return out


ROOMS.update({
    "market": dict(
        rect=(1700, 1680, 696, 570), floor=(1748, 1840, 2348, 2206), kind="cobble", walls="stone", amb=0.8,
        tint=None, arrive=(2048, 2170, 40, 12), sit_fires=[], lanes=[],
        things=[
            ("terrace_b", 1792, 1840, {**foot(84, 30), "flip": False}), ("terrace_c", 1876, 1840, {**foot(64, 30), "flip": True}),
            ("terrace_a", 1956, 1840, foot(72, 30)), ("terrace_d", 2040, 1840, {**foot(76, 30), "flip": True}),
            ("terrace_c", 2122, 1840, foot(64, 30)), ("terrace_a", 2200, 1840, {**foot(72, 30), "flip": True}),
            ("terrace_b", 2290, 1840, {**foot(84, 30), "flip": True}),
            ("stall_a", 2048, 1912, {**foot(66, 22), "station": "stalls"}),
            ("stall_b", 1830, 1984, foot(66, 22)), ("stall_c", 1928, 1984, {**foot(66, 22), "flip": True}),
            ("stall_c", 2168, 1984, foot(66, 22)), ("stall_b", 2266, 1984, {**foot(66, 22), "flip": True}),
            ("stall_a", 1830, 2110, {**foot(66, 22), "flip": True}), ("stall_b", 1928, 2110, foot(66, 22)),
            ("stall_a", 2168, 2110, foot(66, 22)), ("stall_c", 2266, 2110, {**foot(66, 22), "flip": True}),
            ("well", 2048, 2052, foot(40, 16)),
            ("lamp", 1760, 1852, foot(8, 6)), ("lamp", 2336, 1852, foot(8, 6)),
            ("lamp", 1990, 2196, foot(8, 6)), ("lamp", 2106, 2196, foot(8, 6)),
            ("brazier_stand", 1772, 2196, foot(20, 8)), ("cart", 2290, 2196, foot(70, 10)),
            ("crates", 1766, 2046, foot(24, 8)), ("barrels", 2330, 2046, foot(24, 8)),
            ("barrels", 1972, 1918, foot(24, 8)), ("crates", 2124, 1918, foot(24, 8)),
            ("crates", 1880, 2196, foot(24, 8)), ("barrels", 1870, 2046, foot(20, 6)), ("crates", 2226, 2046, foot(20, 6)),
        ],
        stations=[
            ("stalls", "THE STALLS", "who sells what", (2048, 1934), 50),
            ("to_plaza", "OUT TO THE VILLAGE", "", (2048, 2208), 40),
        ],
        nodes={"nw": (1790, 2046), "ne": (2306, 2046), "sw": (1830, 2160), "se": (2266, 2160), "mid": (2048, 1960),
               "well_w": (1980, 2096), "well_e": (2116, 2096)},
        links=[("nw", "mid"), ("mid", "ne"), ("nw", "sw"), ("ne", "se"), ("sw", "well_w"), ("well_w", "well_e"), ("well_e", "se")],
        folk=[("A PEDLAR", 3, 1, ["nw", "mid", "ne"], 12), ("A FISHWIFE", 4, 0, ["sw", "well_w", "nw"], 14),
              ("A TOWN GUARD", 0, 2, ["se", "ne", "well_e"], 16)],
    ),
    "street": dict(
        rect=(1360, 1660, 1340, 590), floor=(1400, 1840, 2660, 2200), kind="cobble", walls="stone", amb=0.8,
        tint=None, arrive=(1440, 2170, 24, 10), sit_fires=[], door_x=1440, lanes=[(ROW_N, ROW_N + 108), (ROW_S, ROW_S + 112)],
        things=_street_things(),
        stations=[
            ("board", "THE STREET BOARD", "who lives where, rent or buy a plot", (1440, 1990), 46),
            ("to_plaza", "BACK TO THE VILLAGE", "", (1440, 2202), 40),
        ],
        nodes={"w_n": (1470, 1900), "e_n": (2560, 1900), "w_s": (1560, 2146), "e_s": (2560, 2146), "alley": (2032, 2010)},
        links=[("w_n", "e_n"), ("w_s", "e_s"), ("e_n", "e_s"), ("w_n", "alley")],
        folk=[("THE WATCHMAN", 0, 0, ["w_n", "e_n", "e_s", "w_s"], 16), ("A NEIGHBOUR", 3, 3, ["alley", "e_n"], 20)],
    ),
})


def plan_of(name):
    """The room as a module-like plan for bake.py's helpers (they read P.X0, P.Y0, P.W, P.H, P.PIC_K, P.LIGHTS)."""
    r = ROOMS[name]
    x0, y0, w, h = r["rect"]
    return types.SimpleNamespace(X0=x0, Y0=y0, W=w, H=h, PIC_K=0.4667, LIGHTS=[])


def things_of(r):
    out = []
    for t in r["things"]:
        opt = dict(t[3]) if len(t) > 3 else {}
        opt.setdefault("flip", False)
        opt.setdefault("solid", "foot")
        out.append({"id": t[0], "x": float(t[1]), "y": float(t[2]), **opt})
    out.sort(key=lambda d: (d["y"], d["x"]))
    return out


def load_pics(art, things):
    pics = {}
    for pid in sorted({t["id"] for t in things}):
        im = Image.open(art / ("ui_village_%s.png" % pid)).convert("RGBA")
        meta = json.loads((art / ("ui_village_%s.json" % pid)).read_text())
        pics[pid] = (im, meta)
    return pics


def paint(rng, r, P):
    h, w = P.H * S, P.W * S
    xs = P.X0 + (np.arange(w, dtype=np.float32) + 0.5) / S
    ys = P.Y0 + (np.arange(h, dtype=np.float32) + 0.5) / S
    xx, yy = np.meshgrid(xs, ys)
    fx0, fy0, fx1, fy1 = r["floor"]
    img = np.zeros((h, w, 3), np.uint8)
    img[:] = VOID
    grime = fbm(rng, h, w, 18.0 * S)
    inside = (xx >= fx0) & (xx < fx1) & (yy >= fy0 - 30) & (yy < fy1)
    if r["kind"] == "plank":
        row = np.floor((yy - fy0) * S / 6.0).astype(int)
        tone = rng.random(int(row.max()) + 4).astype(np.float32)[np.clip(row, 0, None)]
        col = ramp(np.clip(tone * 0.7 + grime * 0.3, 0, 1), PLANK)
        gap = (np.floor((yy - fy0) * S).astype(int) % 6) == 0
        split = (np.floor((xx - fx0) * S).astype(int) + row * 37) % 83 == 0
        col = np.where((gap | split)[..., None], np.array(GAP, np.uint8), col)
        nail = ((np.floor((xx - fx0) * S).astype(int) + row * 37) % 83 == 3) & ((np.floor((yy - fy0) * S).astype(int) % 6) == 3)
        col = np.where(nail[..., None], np.array((40, 36, 34), np.uint8), col)
    elif r["kind"] == "flag":
        gap, ident, ox, oy = stones(rng, h, w, 11.0 * S, 7.0 * S)
        tone = rng.random(int(ident.max()) + 1).astype(np.float32)[ident]
        col = ramp(np.clip(tone * 0.7 + grime * 0.3, 0, 1), [(58, 56, 62), (72, 70, 76), (86, 84, 88), (100, 96, 98)])
        col = np.where((gap < 0.07)[..., None], np.array(JOINT, np.uint8), col)
    elif r["kind"] == "cobble":                             # out of doors: cobbles worn to earth, gutters, puddles
        v = fbm(rng, h, w, 10.0 * S)
        col = cobble_colours(rng, h, w, S, grime)
        worn = (v * 0.7 + grime * 0.3) > 0.66
        col = np.where(worn[..., None], ramp(np.clip(v * 0.9, 0, 1), DIRT[:3]), col)
        mud = (fbm(rng, h, w, 6.0 * S, 3) > 0.78) & worn
        col = np.where(mud[..., None], ramp(np.clip(grime, 0, 1), MUD), col)
        for y0, y1 in r.get("lanes", []):
            gut = np.abs(yy - (y0 + y1) / 2 - (v - 0.5) * 3) < 1.2       # a gutter down the middle of each lane
            col = np.where((gut & inside)[..., None], np.array(RUT, np.uint8), col)
        pud = (fbm(rng, h, w, 14.0 * S, 3) > 0.965) & worn
        col = np.where(pud[..., None], np.array((34, 44, 56), np.uint8), col)
        # Moss and weeds along the foot of every wall.
        edge = np.minimum.reduce([xx - fx0, fx1 - xx, yy - fy0, fy1 - yy])
        weed = (edge < 5 + v * 9) & (fbm(rng, h, w, 3.0 * S, 2) > 0.5)
        col = np.where(weed[..., None], ramp(np.clip(v, 0, 1), GRASS[:3]), col)
        img[:] = ramp(np.clip(grime * 0.6, 0, 1), [(16, 15, 18), (22, 20, 22), (28, 25, 26)])   # the dark town past the walls
    else:                                                   # the yard: trodden earth, grass where nobody walks
        v = fbm(rng, h, w, 10.0 * S)
        col = ramp(np.clip(v * 0.8 + grime * 0.2, 0, 1), DIRT)
        edge = np.minimum.reduce([xx - fx0, fx1 - xx, yy - fy0, fy1 - yy])
        grass = (edge < 26 + v * 30) & (np.abs(xx - 2048) > 28 + (yy - fy0) * 0.0)
        col = np.where(grass[..., None], ramp(np.clip(v, 0, 1), GRASS), col)
        straw = (rng.random((h, w)) > 0.993) & ~grass
        col = np.where(straw[..., None], np.array((150, 126, 76), np.uint8), col)
        outside = ~((xx >= fx0) & (xx < fx1) & (yy >= fy0 - 30) & (yy < fy1))
        img = np.where(outside[..., None], ramp(np.clip(v, 0, 1), FOREST), img)
    img = np.where(inside[..., None], col, img)
    # rugs and runners, a hearthstone, the duel ring
    for kind, x0, y0, x1, y1 in r.get("rugs", []):
        m = (xx >= x0) & (xx < x1) & (yy >= y0) & (yy < y1)
        b = np.minimum.reduce([xx - x0, x1 - xx, yy - y0, y1 - yy])
        c = ramp(np.clip(grime * 0.8 + 0.1, 0, 1), RUG_RED if kind == "red" else RUG_BLUE)
        c = np.where(((b > 2.5) & (b < 4.0))[..., None], np.array(GOLD, np.uint8), c)
        c = np.where((b < 1.0)[..., None], np.array((30, 22, 20), np.uint8), c)
        img = np.where(m[..., None], c, img)
    if "hearthstone" in r:
        x0, y0, x1, y1 = r["hearthstone"]
        m = (xx >= x0) & (xx < x1) & (yy >= y0) & (yy < y1)
        gap, ident, _, _ = stones(rng, h, w, 10.0 * S, 7.0 * S)
        c = ramp(rng.random(int(ident.max()) + 1).astype(np.float32)[ident], STONE_TOP)
        c = np.where((gap < 0.1)[..., None], np.array(JOINT, np.uint8), c)
        img = np.where(m[..., None], c, img)
    if "ring" in r:
        cx, cy, rad = r["ring"]
        d = np.hypot(xx - cx, (yy - cy) * 1.25)
        sand = ramp(np.clip(fbm(rng, h, w, 6.0 * S) * 0.9, 0, 1), SAND)
        img = np.where((d < rad)[..., None], sand, img)
        img = np.where(((d >= rad) & (d < rad + 1.5))[..., None], np.array((84, 70, 52), np.uint8), img)
    # the room's edge darkens the floor a little (the walls' shade)
    if r["walls"] != "fence":
        edge = np.minimum.reduce([xx - fx0, fx1 - xx, yy - (fy0 - 30), fy1 - yy])
        k = np.clip(edge / 22.0, 0.0, 1.0) * 0.35 + 0.65
        img = np.where(inside[..., None], (img * k[..., None]).astype(np.uint8), img)
        # the side walls' tops, from the back wall's top line down to the south wall, and the south wall with its door
        top = fy0 - 140
        ramp_w = STONE_TOP if r["walls"] == "stone" else WALL_TOP
        for x0, x1 in ((fx0 - WALL, fx0), (fx1, fx1 + WALL)):
            m = (xx >= x0) & (xx < x1) & (yy >= top) & (yy < fy1 + WALL)
            t = np.where((xx - x0 < 1.5) | (x1 - xx < 1.5), 0.0, 0.5 + grime * 0.4)
            img = np.where(m[..., None], ramp(t, ramp_w), img)
        door = r.get("door_x", 2048)
        m = (xx >= fx0 - WALL) & (xx < fx1 + WALL) & (yy >= fy1) & (yy < fy1 + WALL) & (np.abs(xx - door) >= DOOR / 2)
        t = np.where((yy - fy1 < 1.5) | (fy1 + WALL - yy < 1.5), 0.0, 0.5 + grime * 0.4)
        img = np.where(m[..., None], ramp(t, ramp_w), img)
        sill = (yy >= fy1) & (yy < fy1 + WALL) & (np.abs(xx - door) < DOOR / 2)
        img = np.where(sill[..., None], ramp(np.clip(grime, 0, 1), STONE_TOP), img)
    return img


def doors_of(things, pics):
    """A street's house doors in plot order, world px: each house's own door (its picture's door anchor)."""
    out = {}
    for th in things:
        st = th.get("station", "")
        if not st.startswith("door:"):
            continue
        for kind, x, y, _size in bake.anchors_of(th, pics):
            if kind == "door":
                out[int(st[5:])] = [round(x), round(y)]
    return [out[i] for i in sorted(out)]


def walk(r, P, things, pics):
    fx0, fy0, fx1, fy1 = r["floor"]
    gw, gh = P.W // CELL, P.H // CELL
    ok = np.zeros((gh, gw), bool)
    for gy in range(gh):
        for gx in range(gw):
            cx, cy = P.X0 + (gx + 0.5) * CELL, P.Y0 + (gy + 0.5) * CELL
            ok[gy, gx] = fx0 + 6 <= cx <= fx1 - 6 and fy0 + 6 <= cy <= fy1 - 4
            if abs(cx - r.get("door_x", 2048)) < DOOR / 2 - 4 and fy1 - 4 < cy < fy1 + 12:
                ok[gy, gx] = True
    for th in things:
        if th["solid"] != "foot":
            continue
        fw, fd = th.get("foot", (pics[th["id"]][0].width * 0.4667 * 0.8, 10))
        x0, x1 = th["x"] - fw / 2, th["x"] + fw / 2
        y0, y1 = th["y"] - fd, th["y"] + 2
        for gy in range(gh):
            for gx in range(gw):
                cx, cy = P.X0 + (gx + 0.5) * CELL, P.Y0 + (gy + 0.5) * CELL
                if x0 <= cx <= x1 and y0 <= cy <= y1:
                    ok[gy, gx] = False
    return ok


def bake_room(name, art, town, preview=None):
    r = ROOMS[name]
    P = plan_of(name)
    bake.P = P                                  # bake.py's light helpers read the plan from their module
    things = things_of(r)
    pics = load_pics(art, things)
    rng = np.random.default_rng(5100 + len(name))
    ground = paint(rng, r, P)
    Image.fromarray(ground, "RGB").quantize(64, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).save(town / ("%s_ground.png" % name), optimize=True)
    mask = np.zeros((P.H, P.W, 3), np.uint8)
    mask[..., 1:] = 128
    Image.fromarray(mask, "RGB").save(town / ("%s_mask.png" % name), optimize=True)
    rr, gg, bb, aa = bake.bake_light(things, pics)
    aa = aa * (r["amb"] / bake.AMBIENT)
    light = np.dstack([rr, gg, bb, aa])
    Image.fromarray(np.clip(light * 255, 0, 255).astype(np.uint8), "RGBA").save(town / ("%s_light.png" % name), optimize=True)
    cells = walk(r, P, things, pics)
    problems = []
    reach = bake.flood(cells, ((r["arrive"][0] - P.X0) // CELL, (r["arrive"][1] - P.Y0) // CELL))
    for sid, _n, _w, at, _r in r["stations"]:
        gx, gy = (at[0] - P.X0) // CELL, (at[1] - P.Y0) // CELL
        near = reach[max(gy - 4, 0):gy + 5, max(gx - 4, 0):gx + 5]
        if not near.any():
            problems.append("%s: station %s at %s cannot be reached" % (name, sid, at))
    for nm, at in r["nodes"].items():
        gx, gy = (at[0] - P.X0) // CELL, (at[1] - P.Y0) // CELL
        if not reach[gy, gx]:
            problems.append("%s: node %s at %s is walled off" % (name, nm, at))
    for f in r["folk"]:
        for stop in f[3]:
            if math.dist(r["nodes"][stop], r["arrive"][:2]) < 40:
                problems.append("%s: %s stops where a hero arrives" % (name, f[0]))
    cells &= reach
    fires, glows = [], []
    for th in things:
        for kind, x, y, size in bake.anchors_of(th, pics):
            if kind == "fire":
                fires.append([round(x, 1), round(y, 1), round(th["y"] + 0.5, 1), "big" if size > 20 else "mid"])
                glows.append([round(x, 1), round(y - size * 0.5, 1), round(size * (4.2 if size > 20 else 5.0), 1), "fire"])
            elif kind == "torch":
                fires.append([round(x, 1), round(y, 1), round(th["y"] + 0.5, 1), "small"])
                glows.append([round(x, 1), round(y - 3, 1), 26.0, "fire"])
            elif kind == "lantern":
                glows.append([round(x, 1), round(y, 1), 20.0 if size > 8 else 12.0, "lamp"])
            elif kind == "window":
                glows.append([round(x, 1), round(y, 1), round(max(9.0, size * 1.5), 1), "window"])
    data = {
        "room": name,
        "rect": list(r["rect"]),
        "pics": {pid: [pics[pid][0].width, pics[pid][0].height, pics[pid][1]["origin"][0], pics[pid][1]["origin"][1]] for pid in pics},
        "things": [[t["id"], t["x"], t["y"], 1 if t["flip"] else 0] + ([t["station"]] if "station" in t else []) for t in things],
        "stations": [{"id": sid, "name": n, "what": wh, "at": list(at), "reach": rch} for sid, n, wh, at, rch in r["stations"]],
        "fires": fires, "glows": glows, "smokes": [], "flames": fire_layout(),
        "arrive": list(r["arrive"]), "sit_fires": [list(f) for f in r["sit_fires"]], "floor": list(r["floor"]),
        "tint": list(r["tint"]) if r["tint"] else None,
        "walk": {"cell": CELL, "w": int(cells.shape[1]), "h": int(cells.shape[0]), "rows": ["".join("1" if c else "0" for c in row) for row in cells]},
        "nodes": {k: list(v) for k, v in r["nodes"].items()}, "links": [list(l) for l in r["links"]],
        "folk": [{"name": f[0], "class": f[1], "race": f[2], "round": f[3], "stop": f[4]} for f in r["folk"]],
        "folk_clear": 40, "river": [], "river_half": 0, "decks": [], "sheep": [], "hens": [], "ducks": [], "cat": [-9999, -9999],
        "birds": [], "fireflies": [],
    }
    doors = doors_of(things, pics)
    if doors:
        data["doors"] = doors
    (town / ("%s.json" % name)).write_text(json.dumps(data, separators=(",", ":")) + "\n")
    if preview is not None:
        lit = ground[::S, ::S].astype(np.float32) / 255.0
        moon = np.array(r["tint"] or (0.42, 0.5, 0.76), np.float32)
        lt = aa[..., None] * moon + rr[..., None] * np.array((1.0, 0.72, 0.42)) + gg[..., None] * np.array((1.0, 0.82, 0.54))
        canvas = Image.fromarray(np.clip(lit * np.minimum(lt, 1.0) * 255, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
        for th in things:
            a, left, top = bake.placed(th, pics, 1)
            pic = Image.fromarray(a)
            sub = np.clip(np.minimum(lt[max(top, 0):top + a.shape[0], max(left, 0):left + a.shape[1]], 1.0), 0, 1)
            canvas.alpha_composite(pic, (max(left, 0), max(top, 0)), (max(-left, 0), max(-top, 0)))
        canvas = canvas.resize((canvas.width * 2, canvas.height * 2), Image.NEAREST)
        canvas.save(preview / ("%s_preview.png" % name))
    print("ROOM %s things=%d stations=%d fires=%d walk=%d%% problems=%d" % (name, len(things), len(r["stations"]), len(fires), round(100.0 * cells.mean()), len(problems)))
    for p in problems:
        print("PLAN problem:", p)
    return problems


def main():
    art, town = Path(sys.argv[1]), Path(sys.argv[2])
    preview = Path(sys.argv[3]) if len(sys.argv) > 3 else None
    problems = []
    for name in ROOMS:
        problems += bake_room(name, art, town, preview)
    print("ROOMS rooms=%d problems=%d" % (len(ROOMS), len(problems)))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
