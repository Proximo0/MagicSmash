"""The shell's own icons (Horde & Hearth), in build_icons.py's style and palette: lit from the top left, a 1 px dark
outline, colours snapped to the same ramps. Two sets:

  32 x 32  ui_slot_<slot>.png   an empty gear or belt slot: the slot's shape in dim iron, nothing worn there
           ui_stat_<stat>.png   the six attributes (POWER HASTE AGILITY VITALITY ARMOUR LUCK)
           ui_life_<skill>.png  the seven life skills (mining harvesting herblore fishing runecraft cooking smithing)
  16 x 16  ui_glyph_<name>.png  small marks for buttons and tabs (sheet, bag, menu, heroes ...), drawn whole
           pixel by pixel at 16 so they stay crisp beside the 10 px capitals of the text

  python3 tools/char3d/ui_glyphs.py <out dir> [sheet.png]

Needs only Pillow and numpy. Every picture is made here: no outside art, nothing to credit.
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_icons as B  # noqa: E402
from build_icons import Canvas, R, arc, ell, many, poly, rect, stroke  # noqa: E402

# Ramps the shell's icons add to the palette the shrink snaps to.
R["ghost"] = ((30, 27, 34), (48, 44, 54), (66, 61, 72))      # an empty slot's shape: just over the cell's ink
R["copper"] = ((92, 44, 26), (172, 92, 50), (230, 150, 96))
R["herb"] = ((30, 62, 30), (64, 124, 54), (132, 186, 96))
R["water"] = ((24, 52, 84), (52, 104, 150), (120, 176, 214))
R["rock"] = ((38, 36, 42), (74, 70, 76), (112, 106, 110))
R["sky"] = ((40, 80, 120), (90, 150, 200), (170, 214, 240))
B.PAL = np.array([c for r in R.values() for c in r] + [B.OUT], np.uint8)

ICONS = {}


def icon(name, size=32):
    def deco(f):
        ICONS[name] = (size, f)
        return f
    return deco


# ---------------------------------------------------------------- empty slots (32)
# Flat shapes in the ghost ramp, a light rim on the top left: a shape pressed into the slot, never a thing in it.
def ghost(c, fn):
    c.shape(fn, "ghost", bevel=1.2)


@icon("slot_weapon")
def _():
    c = Canvas()
    ghost(c, many(poly([(25, 4), (28, 4), (28, 7), (13, 22), (10, 19)]), rect(8, 18, 10, 26), poly([(6, 19), (14, 27), (12, 29), (4, 21)]), stroke([(8, 24), (4, 28)], 2.6)))
    return c


@icon("slot_head")
def _():
    c = Canvas()
    ghost(c, poly([(7, 28), (7, 14), (10, 7), (16, 4), (22, 7), (25, 14), (25, 28), (19, 28), (19, 21), (13, 21), (13, 28)]))
    return c


@icon("slot_body")
def _():
    c = Canvas()
    ghost(c, poly([(11, 4), (21, 4), (27, 7), (29, 15), (24, 16), (23, 28), (9, 28), (8, 16), (3, 15), (5, 7)]))
    return c


@icon("slot_hands")
def _():
    c = Canvas()
    ghost(c, many(rect(9, 9, 22, 25), poly([(9, 15), (4, 11), (6, 9), (11, 13)]), rect(9, 4, 11.4, 11), rect(12, 3, 14.4, 11), rect(15, 3, 17.4, 11), rect(18, 4, 20.4, 11), rect(8, 24, 23, 29)))
    return c


@icon("slot_feet")
def _():
    c = Canvas()
    ghost(c, poly([(9, 4), (19, 4), (19, 20), (27, 22), (29, 28), (8, 28)]))
    return c


@icon("slot_charm")
def _():
    c = Canvas()
    c.shape(arc(16, 9, 9, 8, 200, 340, 1.6), "ghost", flat=True)
    ghost(c, poly([(16, 12), (23, 19), (16, 29), (9, 19)]))
    return c


@icon("slot_belt")
def _():
    c = Canvas()
    ghost(c, many(rect(13, 4, 19, 8), rect(14, 7, 18, 12), ell(16, 20, 9, 9)))
    return c


# ---------------------------------------------------------------- the six attributes (32)
@icon("stat_power")
def _():
    # A broadsword striking, sparks at its point: what POWER adds to every blow.
    c = Canvas()
    c.shape(poly([(22, 3), (28, 2), (27, 8), (12, 23), (7, 18)]), "steel")
    c.line([(25.5, 4.5), (11, 19)], R["steel"][2], 0.8)
    c.shape(poly([(4, 15), (7, 12), (20, 25), (17, 28)]), "gold")
    c.shape(stroke([(9, 23), (5, 27)], 2.6), "leather")
    c.shape(ell(4, 28, 2.2), "red")
    for a, b in (((29, 11), (31, 13)), ((24, 13), (25, 16)), ((19, 1), (17, 0))):
        c.line([a, b], R["ember"][2], 1.0)
    return c


@icon("stat_haste")
def _():
    # An hourglass with wings of speed lines: quicker blows.
    c = Canvas()
    c.shape(many(rect(9, 3, 23, 6), rect(9, 26, 23, 29)), "wood")
    c.shape(many(poly([(11, 6), (21, 6), (17, 16), (21, 26), (11, 26), (15, 16)])), "glass")
    c.shape(many(poly([(13, 21), (19, 21), (20, 26), (12, 26)]), poly([(14, 8), (18, 8), (16.5, 12), (15.5, 12)])), "amber", flat=True)
    c.line([(16, 12), (16, 21)], R["amber"][2], 0.6)
    for y, x0 in ((9, 2), (16, 1), (23, 2)):
        c.line([(x0, y), (x0 + 5, y)], R["gold"][2], 1.0)
    return c


@icon("stat_agility")
def _():
    # A winged boot: quicker feet.
    c = Canvas()
    c.shape(poly([(10, 8), (18, 8), (18, 20), (26, 23), (27, 28), (9, 28)]), "leather")
    c.shape(rect(9, 27, 27, 29.5), "iron", flat=True)
    c.shape(rect(9, 7, 19, 10), "bone")
    c.shape(poly([(18, 12), (30, 5), (29, 9), (31, 10), (26, 14), (27, 16), (19, 17)]), "white")
    c.line([(20, 13), (28, 8)], R["white"][0], 0.5)
    return c


@icon("stat_vitality")
def _():
    # A heart: more health.
    c = Canvas()
    c.shape(many(ell(11, 12, 6.5), ell(21, 12, 6.5), poly([(4.8, 14), (27.2, 14), (16, 28)])), "red")
    c.dots([(9, 10)], R["red"][2], 1.6)
    c.line([(6, 17), (11, 17), (13, 13), (16, 21), (18, 16), (26, 16)], R["cream"][2], 0.9)
    return c


@icon("stat_armour")
def _():
    # A kite shield with a boss: blows land softer.
    c = Canvas()
    c.shape(poly([(5, 5), (16, 2), (27, 5), (26, 17), (16, 30), (6, 17)]), "steel")
    c.shape(poly([(8, 7), (16, 5), (24, 7), (23.5, 16), (16, 26.5), (8.5, 16)]), "slate")
    c.shape(rect(15, 5, 17, 26), "steel", flat=True)
    c.shape(rect(8, 13, 24, 15), "steel", flat=True)
    c.shape(ell(16, 14, 3), "gold")
    return c


@icon("stat_luck")
def _():
    # A four-leaf clover on a gold coin: more coin and finds.
    c = Canvas()
    c.shape(ell(16, 16, 13), "gold")
    c.shape(ell(16, 16, 10.5), (R["gold"][0], R["gold"][1], R["gold"][1]), flat=True)
    c.shape(many(ell(12.5, 12.5, 3.8), ell(19.5, 12.5, 3.8), ell(12.5, 19.5, 3.8), ell(19.5, 19.5, 3.8)), "herb")
    c.shape(stroke([(16, 16), (20, 26)], 1.2), "herb", flat=True)
    return c


# ---------------------------------------------------------------- the seven life skills (32)
@icon("life_mining")
def _():
    c = Canvas()
    c.shape(many(ell(19, 24, 11, 6), ell(12, 25, 7, 4.5)), "rock")
    c.dots([(18, 23), (23, 25), (13, 26)], R["ember"][1], 1.3)
    c.shape(stroke([(6, 26), (20, 6)], 2.2), "wood")
    c.shape(arc(19, 15, 12, 10, 215, 320, 2.8), "steel")
    return c


@icon("life_harvesting")
def _():
    # A sickle over a sheaf.
    c = Canvas()
    for x in (11, 15, 19):
        c.shape(stroke([(x, 29), (x + (x - 15) * 0.3, 13)], 1.6), "gold", flat=True)
    c.shape(many(ell(10, 11, 2.5, 4), ell(15, 9, 2.5, 4), ell(20, 11, 2.5, 4)), "gold")
    c.shape(rect(9, 21, 21, 23.5), "leather", flat=True)
    c.shape(arc(18, 13, 10, 10, 190, 330, 2.4), "steel")
    c.shape(stroke([(27, 16), (29, 22)], 2.4), "wood")
    return c


@icon("life_herblore")
def _():
    # Three leaves on a stem and a small flask.
    c = Canvas()
    c.shape(stroke([(12, 29), (12, 8)], 1.2), "herb", flat=True)
    c.shape(many(poly([(12, 9), (6, 4), (5, 10)]), poly([(12, 15), (19, 9), (20, 15)]), poly([(12, 21), (5, 16), (5, 22)])), "herb")
    c.shape(rect(21, 17, 25, 20), "wood")
    c.shape(many(ell(23, 25, 5, 4.6), rect(21.5, 19, 24.5, 22)), "glass")
    c.shape(ell(23, 26, 3.6, 3), "violet", flat=True)
    return c


@icon("life_fishing")
def _():
    # A rod bent over water, the line taut on a fish.
    c = Canvas()
    c.shape(arc(30, 26, 24, 22, 185, 260, 1.6), "wood")
    c.line([(6, 25), (6.5, 23.5)], R["wood"][1], 1.2)
    c.line([(25.8, 4.3), (24, 18)], R["bone"][2], 0.6)
    c.shape(many(ell(22, 21, 5.5, 3), poly([(16, 21), (12, 18), (12, 24)])), "water")
    c.dots([(25, 20)], B.OUT, 0.6)
    c.shape(rect(2, 28, 30, 30), "water", flat=True)
    return c


@icon("life_runecraft")
def _():
    # A carved stone with a plain mark, a chisel against it.
    c = Canvas()
    c.shape(poly([(7, 6), (20, 4), (24, 9), (23, 27), (8, 28), (5, 18)]), "slate")
    c.line([(14, 9), (14, 23)], R["glass"][2], 1.4)
    c.line([(14, 12), (19, 16)], R["glass"][2], 1.2)
    c.line([(14, 20), (19, 16)], R["glass"][2], 1.2)
    c.shape(stroke([(30, 3), (23, 13)], 2.2), "wood")
    c.shape(stroke([(23, 13), (21, 16)], 1.6), "steel")
    return c


@icon("life_cooking")
def _():
    # A pot over flames.
    c = Canvas()
    c.shape(poly([(9, 30), (12, 23), (14, 26), (16, 21), (18, 26), (20, 23), (23, 30)]), "ember")
    c.shape(many(ell(16, 15, 10, 7), rect(6, 9, 26, 15)), "iron")
    c.shape(ell(16, 9, 10, 2.5), (R["iron"][2], R["iron"][2], R["iron"][1]), flat=True)
    c.shape(many(rect(3, 9, 7, 11), rect(25, 9, 29, 11)), "iron", flat=True)
    c.shape(stroke([(13, 6), (11, 3)], 1.2), "ash", flat=True)
    c.shape(stroke([(19, 6), (21, 2)], 1.2), "ash", flat=True)
    return c


@icon("life_smithing")
def _():
    # A hammer over an anvil.
    c = Canvas()
    c.shape(many(poly([(4, 15), (26, 15), (28, 18), (22, 20), (20, 25), (12, 25), (10, 20), (6, 19)]), rect(9, 25, 23, 29)), "iron")
    c.shape(stroke([(12, 12), (24, 2)], 2.0), "wood")
    c.shape(poly([(6, 9), (12, 3), (17, 8), (11, 14)]), "steel")
    c.dots([(26, 11), (29, 13), (27, 8)], R["ember"][2], 0.8)
    return c


# ---------------------------------------------------------------- skills (32): an action tile each
# Every skill is a square tile in its kind's colour (fire, frost, holy, blood, steel, nature), lit from the top
# left, with its sign on it in bright tones: the look of an MMO's action bar.
R["t_fire"] = ((40, 14, 10), (70, 26, 14), (104, 44, 20))
R["t_frost"] = ((12, 26, 44), (22, 46, 74), (40, 76, 112))
R["t_holy"] = ((44, 36, 14), (78, 64, 24), (116, 98, 40))
R["t_blood"] = ((36, 8, 12), (64, 14, 20), (96, 24, 28))
R["t_steel"] = ((22, 24, 32), (40, 44, 58), (62, 68, 86))
R["t_nature"] = ((14, 32, 18), (26, 56, 30), (44, 84, 46))
R["ice"] = ((90, 140, 190), (160, 210, 240), (232, 250, 255))
R["light"] = ((180, 140, 50), (240, 210, 110), (255, 248, 210))
R["sick"] = ((50, 80, 20), (110, 160, 40), (190, 226, 100))
B.PAL = np.array([c for r in R.values() for c in r] + [B.OUT], np.uint8)


def tile(kind):
    c = Canvas()
    c.shape(rect(1, 1, 31, 31), "t_" + kind, bevel=2.0)
    return c


def skill(name, kind):
    def deco(f):
        def make():
            c = tile(kind)
            f(c)
            return c
        ICONS["skill_" + name] = (32, make)
        return f
    return deco


def arrow(c, a, b, ramp="wood", head="steel", w=1.3):
    c.shape(stroke([a, b], w), ramp, flat=True)
    dx, dy = b[0] - a[0], b[1] - a[1]
    n = math.hypot(dx, dy)
    ux, uy = dx / n, dy / n
    px, py = -uy, ux
    tip = (b[0] + ux * 3, b[1] + uy * 3)
    c.shape(poly([tip, (b[0] + px * 2.4, b[1] + py * 2.4), (b[0] - px * 2.4, b[1] - py * 2.4)]), head, flat=True)


def flame(c, cx, by, h, w, ramp="ember", core="gold"):
    c.shape(poly([(cx, by - h), (cx + w * 0.55, by - h * 0.45), (cx + w * 0.5, by), (cx - w * 0.5, by), (cx - w * 0.55, by - h * 0.45)]), ramp)
    c.shape(poly([(cx, by - h * 0.55), (cx + w * 0.28, by - h * 0.2), (cx + w * 0.22, by), (cx - w * 0.22, by), (cx - w * 0.28, by - h * 0.2)]), core, flat=True)


def sword(c, a, b, w=2.2):
    c.shape(stroke([a, b], w), "steel")
    dx, dy = b[0] - a[0], b[1] - a[1]
    n = math.hypot(dx, dy)
    ux, uy = dx / n, dy / n
    gx, gy = a[0] + ux * 4, a[1] + uy * 4
    c.shape(stroke([(gx - uy * 4, gy + ux * 4), (gx + uy * 4, gy - ux * 4)], 1.8), "gold", flat=True)
    c.shape(stroke([a, (a[0] - ux * 4, a[1] - uy * 4)], 1.8), "leather", flat=True)


def ring(c, cx, cy, r, w, ramp):
    c.shape(arc(cx, cy, r, r, 0, 360, w), ramp, flat=True)


def burst(c, cx, cy, r0, r1, n, ramp, w=1.2):
    for k in range(n):
        a = math.radians(k * 360 / n - 90)
        c.shape(stroke([(cx + r0 * math.cos(a), cy + r0 * math.sin(a)), (cx + r1 * math.cos(a), cy + r1 * math.sin(a))], w), ramp, flat=True)


@skill("second_wind", "nature")
def _(c):
    c.shape(arc(16, 16, 9, 9, 200, 520, 2.0), "white", flat=True)
    c.shape(arc(16, 16, 4.5, 4.5, 20, 300, 1.6), "glass", flat=True)
    c.shape(many(rect(14.6, 21, 17.4, 29), rect(12, 23.6, 20, 26.4)), "red", flat=True)


@skill("provoke", "blood")
def _(c):
    c.shape(poly([(9, 5), (23, 5), (19, 20), (13, 20)]), "light")
    c.shape(ell(16, 25.5, 2.8), "light")
    for a, b in (((4, 8), (7, 12)), ((28, 8), (25, 12))):
        c.line([a, b], R["red"][2], 1.0)


@skill("charge", "steel")
def _(c):
    c.shape(poly([(6, 13), (20, 13), (20, 8), (28, 16), (20, 24), (20, 19), (6, 19)]), "steel")
    for y in (10, 16, 22):
        c.line([(2, y), (6, y)], R["white"][1], 0.9)


@skill("nova", "frost")
def _(c):
    burst(c, 16, 16, 6, 13, 8, "ice")
    c.shape(ell(16, 16, 5), "white")


@skill("meteor", "fire")
def _(c):
    for k, d in enumerate((0, 3, 6)):
        c.line([(4 + d, 4 + d * 0.3), (15 + d * 0.5, 15)], R["ember"][2 - k % 2], 1.4)
    c.shape(ell(20, 20, 7), "ember")
    c.shape(ell(21, 21, 3.5), (R["gold"][2],) * 3, flat=True)


@skill("volley", "nature")
def _(c):
    for dx in (-7, 0, 7):
        arrow(c, (10 + dx, 27), (20 + dx, 7), "wood", "steel", 1.1)


@skill("tumble", "nature")
def _(c):
    c.shape(arc(16, 18, 10, 9, 180, 360, 2.2), "white", flat=True)
    c.shape(poly([(26, 18), (29, 13), (22, 14)]), "white", flat=True)
    c.shape(rect(4, 25, 28, 27), "gold", flat=True)


@skill("sanctuary", "holy")
def _(c):
    c.shape(arc(16, 23, 12, 14, 180, 360, 1.6), "light", flat=True)
    c.shape(many(rect(14.5, 9, 17.5, 21), rect(10.5, 13, 21.5, 16)), "white")
    c.shape(rect(3, 23, 29, 25), "light", flat=True)


@skill("consecrate", "holy")
def _(c):
    c.shape(ell(16, 23, 12, 4.5), "light")
    c.shape(ell(16, 23, 8, 2.6), (R["white"][2],) * 3, flat=True)
    for x in (8, 16, 24):
        c.line([(x, 20), (x, 8 if x == 16 else 12)], R["light"][2], 1.0)


@skill("aegis", "holy")
def _(c):
    ring(c, 16, 16, 12, 1.0, "light")
    c.shape(poly([(9, 8), (16, 6), (23, 8), (22, 17), (16, 25), (10, 17)]), "steel")
    c.shape(rect(15, 8, 17, 23), "gold", flat=True)


@skill("hammerfall", "steel")
def _(c):
    c.shape(stroke([(9, 5), (18, 16)], 2.0), "wood")
    c.shape(poly([(13, 13), (21, 7), (27, 14), (19, 20)]), "steel")
    c.shape(rect(4, 26, 28, 28), "rock", flat=True)
    for a, b in (((8, 24), (5, 20)), ((24, 24), (28, 20)), ((16, 24), (16, 21))):
        c.line([a, b], R["gold"][2], 1.0)


@skill("rampart", "steel")
def _(c):
    c.shape(many(rect(4, 13, 28, 28), rect(4, 8, 8, 13), rect(11, 8, 15, 13), rect(18, 8, 22, 13), rect(25, 8, 28, 13)), "rock")
    for y in (18, 23):
        c.line([(4, y), (28, y)], R["rock"][0], 0.8)
    c.line([(12, 13), (12, 18)], R["rock"][0], 0.8)
    c.line([(20, 18), (20, 23)], R["rock"][0], 0.8)


@skill("blood_rage", "blood")
def _(c):
    c.shape(poly([(16, 4), (23, 16), (23, 21), (16, 28), (9, 21), (9, 16)]), "red")
    c.dots([(13, 17)], R["red"][2], 1.4)
    for x in (6, 26):
        c.line([(x, 6), (x, 12)], R["ember"][2], 1.0)


@skill("cataclysm", "fire")
def _(c):
    flame(c, 16, 28, 20, 18)
    c.shape(many(ell(8, 7, 3.5), ell(24, 9, 2.6)), "rock")


@skill("plague", "nature")
def _(c):
    for x, y, r in ((11, 18, 7), (20, 14, 7), (19, 23, 6)):
        c.shape(ell(x, y, r), "sick")
    c.dots([(10, 16), (21, 12), (18, 22)], R["sick"][0], 1.1)


@skill("hail", "frost")
def _(c):
    for x, y in ((8, 8), (16, 5), (24, 9), (11, 18), (21, 19)):
        c.shape(poly([(x, y), (x + 2.6, y + 4), (x, y + 8), (x - 2.6, y + 4)]), "ice")
    c.shape(rect(3, 27, 29, 29), "ice", flat=True)


@skill("deadeye", "nature")
def _(c):
    ring(c, 16, 16, 10, 1.4, "red")
    for a, b in (((16, 2), (16, 10)), ((16, 22), (16, 30)), ((2, 16), (10, 16)), ((22, 16), (30, 16))):
        c.line([a, b], R["red"][2], 1.3)
    c.shape(ell(16, 16, 2.2), "white", flat=True)


@skill("benediction", "holy")
def _(c):
    burst(c, 16, 14, 7, 13, 10, "light", 1.0)
    c.shape(ell(16, 14, 5.5), "white")
    c.shape(rect(6, 25, 26, 27), "light", flat=True)


@skill("pyre", "fire")
def _(c):
    c.shape(many(stroke([(5, 28), (27, 24)], 2.2), stroke([(5, 24), (27, 28)], 2.2)), "wood")
    flame(c, 16, 25, 20, 14)


@skill("martyr", "blood")
def _(c):
    c.shape(many(rect(14, 4, 18, 28), rect(7, 10, 25, 14)), "bone")
    c.shape(ell(16, 12, 3), "red", flat=True)
    c.dots([(16, 20), (16, 24)], R["red"][1], 1.0)


@skill("crusade", "holy")
def _(c):
    c.shape(rect(6, 3, 8.5, 29), "wood")
    c.shape(poly([(8.5, 5), (26, 5), (22, 11), (26, 17), (8.5, 17)]), "red")
    c.shape(many(rect(14.5, 7, 16.5, 15), rect(11.5, 10, 19.5, 12)), "light", flat=True)


@skill("whirl", "steel")
def _(c):
    c.shape(arc(16, 16, 11, 11, -60, 230, 1.4), "white", flat=True)
    sword(c, (12, 20), (26, 6), 2.0)


@skill("sweep", "steel")
def _(c):
    c.shape(arc(10, 22, 18, 16, 280, 355, 2.8), "white", flat=True)
    sword(c, (7, 26), (20, 8), 2.0)


@skill("rally", "holy")
def _(c):
    c.shape(poly([(4, 14), (10, 14), (24, 6), (24, 26), (10, 18), (4, 18)]), "gold")
    c.shape(ell(24, 16, 2, 10), "gold")
    for a, b in (((27, 9), (30, 7)), ((27, 23), (30, 25))):
        c.line([a, b], R["light"][2], 1.0)


@skill("firestorm", "fire")
def _(c):
    flame(c, 10, 28, 14, 9)
    flame(c, 22, 28, 16, 10)
    flame(c, 16, 22, 14, 9)


@skill("frost_ring", "frost")
def _(c):
    ring(c, 16, 16, 10, 2.2, "ice")
    for k in range(6):
        a = math.radians(k * 60)
        x, y = 16 + 10 * math.cos(a), 16 + 10 * math.sin(a)
        c.shape(poly([(x, y - 3.5), (x + 2, y), (x, y + 3.5), (x - 2, y)]), "white", flat=True)


@skill("pin", "nature")
def _(c):
    arrow(c, (8, 4), (17, 20), "wood", "steel", 1.3)
    c.shape(rect(3, 24, 29, 27), "leather", flat=True)
    c.line([(13, 22), (21, 22)], R["bone"][1], 0.8)


@skill("snare", "nature")
def _(c):
    c.shape(arc(16, 18, 10, 7, 0, 360, 1.4), "steel", flat=True)
    for k in range(8):
        a = math.radians(k * 45)
        c.line([(16 + 10 * math.cos(a), 18 + 7 * math.sin(a)), (16 + 6 * math.cos(a), 18 + 4 * math.sin(a))], R["steel"][2], 1.0)
    c.shape(stroke([(16, 4), (16, 11)], 1.0), "wood", flat=True)


@skill("holy_burst", "holy")
def _(c):
    burst(c, 16, 16, 4, 14, 12, "light", 1.3)
    c.shape(ell(16, 16, 4.5), "white")


@skill("penance", "blood")
def _(c):
    for k in range(4):
        c.shape(arc(8 + k * 5.5, 10 + k * 4, 3.6, 2.4, 0, 360, 1.2), "steel", flat=True)
    c.shape(rect(5, 26, 27, 28), "red", flat=True)


@skill("judgment", "holy")
def _(c):
    burst(c, 16, 26, 2, 6, 5, "light", 1.0)
    sword(c, (16, 3), (16, 24), 2.6)


@skill("hallowed_ground", "holy")
def _(c):
    c.shape(poly([(2, 26), (16, 20), (30, 26), (16, 31)]), "light")
    for x in (10, 16, 22):
        c.line([(x, 23), (x, 8 + abs(x - 16))], R["light"][2], 1.2)
    c.shape(many(rect(15, 4, 17, 11), rect(12.5, 6, 19.5, 8)), "white", flat=True)


@skill("reap", "blood")
def _(c):
    c.shape(stroke([(8, 29), (20, 5)], 1.8), "wood")
    c.shape(arc(10, 9, 12, 7, 275, 360, 2.6), "steel")


@skill("stakes", "nature")
def _(c):
    for x, h in ((8, 14), (16, 20), (24, 12)):
        c.shape(poly([(x - 3, 28), (x + 3, 28), (x + 3, 28 - h + 4), (x, 28 - h), (x - 3, 28 - h + 4)]), "wood")


@skill("impale", "steel")
def _(c):
    c.shape(stroke([(4, 28), (22, 10)], 1.8), "wood")
    c.shape(poly([(20, 8), (29, 3), (24, 12)]), "steel")
    c.shape(rect(18, 10.5, 21, 13.5), "gold", flat=True)


@skill("stand_fast", "steel")
def _(c):
    c.shape(stroke([(16, 4), (16, 28)], 1.8), "wood")
    c.shape(poly([(16, 2), (19, 7), (16, 10), (13, 7)]), "steel")
    c.shape(poly([(16, 8), (25, 11), (16, 14)]), "steel")
    c.shape(rect(5, 27, 27, 29), "rock", flat=True)


@skill("harvest", "nature")
def _(c):
    c.shape(arc(16, 16, 10, 10, 200, 340, 2.6), "steel")
    c.shape(stroke([(25, 19), (28, 27)], 2.2), "wood")
    for x in (10, 14, 18):
        c.shape(stroke([(x, 28), (x, 18)], 1.0), "gold", flat=True)


@skill("behead", "blood")
def _(c):
    c.shape(stroke([(6, 28), (20, 8)], 2.0), "wood")
    c.shape(poly([(15, 6), (24, 2), (29, 11), (21, 15)]), "steel")
    c.dots([(9, 12), (6, 16)], R["red"][2], 1.2)


# ---------------------------------------------------------------- glyphs (16): drawn in 16 units, 8x supersampled
class G(Canvas):
    """A 16 px canvas: coordinates 0..16."""


def glyph_finish(cv):
    old = (B.N, B.S, B.W)
    B.N, B.S, B.W = 16, 8, 128
    try:
        return B.finish(cv)
    finally:
        B.N, B.S, B.W = old


def g16():
    old = (B.N, B.S, B.W)
    B.N, B.S, B.W = 16, 8, 128
    c = Canvas()
    B.N, B.S, B.W = old
    return c


def gshape(c, fn, ramp, flat=False):
    old = (B.N, B.S, B.W)
    B.N, B.S, B.W = 16, 8, 128
    try:
        c.shape(fn, ramp, bevel=1.0, flat=flat)
    finally:
        B.N, B.S, B.W = old


def gline(c, pts, col, w=1.0):
    old = (B.N, B.S, B.W)
    B.N, B.S, B.W = 16, 8, 128
    try:
        c.line(pts, col, w)
    finally:
        B.N, B.S, B.W = old


def u8(pts):
    return [(x * 8, y * 8) for x, y in pts]


def p8(pts):
    return lambda d: d.polygon(u8(pts), fill=255)


def e8(cx, cy, rx, ry=None):
    ry = rx if ry is None else ry
    return lambda d: d.ellipse([(cx - rx) * 8, (cy - ry) * 8, (cx + rx) * 8, (cy + ry) * 8], fill=255)


def r8(x0, y0, x1, y1):
    return lambda d: d.rectangle([x0 * 8, y0 * 8, x1 * 8 - 1, y1 * 8 - 1], fill=255)


def s8(pts, w):
    def f(d):
        d.line(u8(pts), fill=255, width=max(1, int(w * 8)), joint="curve")
        for x, y in pts:
            d.ellipse([(x - w / 2) * 8, (y - w / 2) * 8, (x + w / 2) * 8, (y + w / 2) * 8], fill=255)
    return f


def a8(cx, cy, rx, ry, a0, a1, w):
    pts = [(cx + rx * math.cos(math.radians(a)), cy + ry * math.sin(math.radians(a))) for a in np.linspace(a0, a1, 20)]
    return s8(pts, w)


@icon("glyph_sheet", 16)
def _():
    # A scroll: the hero's sheet.
    c = g16()
    gshape(c, r8(3, 2, 13, 14), "cream")
    gshape(c, many(r8(2, 1, 14, 3), r8(2, 13, 14, 15)), "wood")
    for y in (5, 7, 9, 11):
        gline(c, [(5, y + 0.5), (11, y + 0.5)], R["cream"][0], 1.0)
    return c


@icon("glyph_bag", 16)
def _():
    c = g16()
    gshape(c, many(e8(8, 10, 6, 5), p8([(5, 4), (11, 4), (12, 8), (4, 8)])), "leather")
    gshape(c, r8(5, 3, 11, 5), "gold", flat=True)
    gshape(c, r8(6, 1, 10, 3), "leather")
    return c


@icon("glyph_menu", 16)
def _():
    # A cog: the menu and settings.
    c = g16()
    teeth = []
    for k in range(8):
        a = math.radians(k * 45)
        teeth.append(p8([(8 + 7 * math.cos(a - 0.25), 8 + 7 * math.sin(a - 0.25)), (8 + 7 * math.cos(a + 0.25), 8 + 7 * math.sin(a + 0.25)),
                         (8 + 4 * math.cos(a + 0.4), 8 + 4 * math.sin(a + 0.4)), (8 + 4 * math.cos(a - 0.4), 8 + 4 * math.sin(a - 0.4))]))
    gshape(c, many(e8(8, 8, 5.2), *teeth), "steel")
    gshape(c, e8(8, 8, 2), "ink", flat=True)
    return c


@icon("glyph_heroes", 16)
def _():
    # A face in a helm: the heroes list.
    c = g16()
    gshape(c, p8([(3, 15), (3, 6), (5, 2), (8, 1), (11, 2), (13, 6), (13, 15)]), "steel")
    gshape(c, r8(4, 7, 12, 9), "ink", flat=True)
    gshape(c, r8(7, 9, 9, 14), "ink", flat=True)
    return c


@icon("glyph_party", 16)
def _():
    # Two heads side by side.
    c = g16()
    gshape(c, many(e8(5, 5, 2.6), p8([(1, 15), (2, 9), (8, 9), (9, 15)])), "slate")
    gshape(c, many(e8(11, 6, 2.6), p8([(7, 15), (8, 10), (14, 10), (15, 15)])), "bone")
    return c


@icon("glyph_guild", 16)
def _():
    # A banner on a pole.
    c = g16()
    gshape(c, r8(2, 1, 4, 16), "wood")
    gshape(c, p8([(4, 2), (14, 2), (14, 11), (9, 9), (4, 11)]), "red")
    gshape(c, p8([(9, 4), (11, 6), (9, 8), (7, 6)]), "gold", flat=True)
    return c


@icon("glyph_chat", 16)
def _():
    # A speech bubble.
    c = g16()
    gshape(c, many(r8(1, 2, 15, 11), p8([(4, 10), (8, 10), (3, 15)])), "cream")
    for x in (5, 8, 11):
        gshape(c, r8(x - 0.5, 6, x + 1.5, 8), "ink", flat=True)
    return c


@icon("glyph_places", 16)
def _():
    # A signpost.
    c = g16()
    gshape(c, r8(7, 2, 9, 16), "wood")
    gshape(c, p8([(2, 3), (12, 3), (14, 5), (12, 7), (2, 7)]), "cream")
    gshape(c, p8([(14, 8), (4, 8), (2, 10), (4, 12), (14, 12)]), "cream")
    return c


@icon("glyph_sit", 16)
def _():
    # A campfire: sit and rest.
    c = g16()
    gshape(c, many(s8([(2, 14), (14, 11)], 2), s8([(2, 11), (14, 14)], 2)), "wood")
    gshape(c, p8([(8, 1), (12, 7), (11, 11), (5, 11), (4, 7)]), "ember")
    gshape(c, p8([(8, 6), (10, 9), (9, 11), (7, 11), (6, 9)]), "gold", flat=True)
    return c


@icon("glyph_skills", 16)
def _():
    # Hammer and pick crossed: the life skills.
    c = g16()
    gshape(c, s8([(3, 14), (12, 3)], 1.6), "wood")
    gshape(c, s8([(13, 14), (4, 3)], 1.6), "wood")
    gshape(c, a8(8, 9, 7, 6, 220, 300, 2.0), "steel")
    gshape(c, p8([(10, 1), (15, 2), (14, 5), (11, 5)]), "steel")
    return c


@icon("glyph_house", 16)
def _():
    c = g16()
    gshape(c, r8(3, 7, 13, 15), "wood")
    gshape(c, p8([(1, 8), (8, 1), (15, 8)]), "red")
    gshape(c, r8(7, 10, 10, 15), "ink", flat=True)
    return c


@icon("glyph_stairs", 16)
def _():
    c = g16()
    gshape(c, many(r8(1, 12, 15, 15), r8(5, 8, 15, 12), r8(9, 4, 15, 8), r8(12, 1, 15, 4)), "rock")
    return c


@icon("glyph_street", 16)
def _():
    # A lantern on a post: the street.
    c = g16()
    gshape(c, r8(7, 6, 9, 16), "iron")
    gshape(c, p8([(4, 3), (12, 3), (11, 9), (5, 9)]), "iron")
    gshape(c, r8(6, 4, 10, 8), "gold", flat=True)
    gshape(c, r8(5, 1, 11, 3), "iron", flat=True)
    return c


@icon("glyph_game", 16)
def _():
    # A die: the game's own rules and choices.
    c = g16()
    gshape(c, r8(2, 2, 14, 14), "cream")
    for x, y in ((5, 5), (11, 5), (8, 8), (5, 11), (11, 11)):
        gshape(c, r8(x - 1, y - 1, x + 1, y + 1), "red", flat=True)
    return c


@icon("glyph_sound", 16)
def _():
    # A horn with sound waves.
    c = g16()
    gshape(c, p8([(1, 6), (5, 6), (10, 2), (10, 14), (5, 10), (1, 10)]), "gold")
    gshape(c, a8(9, 8, 4, 4, -50, 50, 1.2), "cream", flat=True)
    gshape(c, a8(9, 8, 6.5, 6.5, -50, 50, 1.2), "cream", flat=True)
    return c


@icon("glyph_keys", 16)
def _():
    # A key cap with a letter.
    c = g16()
    gshape(c, r8(1, 3, 15, 14), "ash")
    gshape(c, r8(3, 4, 13, 11), (R["ash"][2], R["ash"][2], R["ash"][1]), flat=True)
    gline(c, [(6, 9.5), (8, 5.5), (10, 9.5)], R["ink"][0], 1.2)
    gline(c, [(7, 8), (9, 8)], R["ink"][0], 1.0)
    return c


@icon("glyph_display", 16)
def _():
    # A framed window: the screen.
    c = g16()
    gshape(c, r8(1, 2, 15, 13), "wood")
    gshape(c, r8(3, 4, 13, 11), "sky", flat=True)
    gshape(c, p8([(3, 11), (7, 7), (10, 10), (11, 9), (13, 11)]), "herb", flat=True)
    gshape(c, r8(6, 13, 10, 15), "wood", flat=True)
    return c


@icon("glyph_coin", 16)
def _():
    c = g16()
    gshape(c, e8(8, 8, 6.5), "gold")
    gshape(c, e8(8, 8, 4), (R["gold"][0], R["gold"][1], R["gold"][1]), flat=True)
    gshape(c, r8(7, 5, 9, 11), "gold", flat=True)
    return c


@icon("glyph_close", 16)
def _():
    c = g16()
    gshape(c, many(s8([(3.5, 3.5), (12.5, 12.5)], 2.4), s8([(12.5, 3.5), (3.5, 12.5)], 2.4)), "cream")
    return c


# ---- the classes' marks (16): each class by its weapon or its calling
@icon("glyph_class_novice", 16)
def _():
    c = g16()
    gshape(c, p8([(12, 2), (14, 2), (14, 4), (7, 11), (5, 9)]), "steel")
    gshape(c, s8([(4, 8), (8, 12)], 1.4), "leather")
    gshape(c, s8([(5, 11), (2.5, 13.5)], 1.6), "wood")
    return c


@icon("glyph_class_knight", 16)
def _():
    c = g16()
    gshape(c, p8([(2, 2), (14, 2), (13.5, 9), (8, 15), (2.5, 9)]), "steel")
    gshape(c, p8([(4, 4), (12, 4), (11.6, 8.6), (8, 12.6), (4.4, 8.6)]), "red")
    gshape(c, many(r8(7, 4, 9, 12), r8(4, 6, 12, 8)), "gold", flat=True)
    return c


@icon("glyph_class_mage", 16)
def _():
    c = g16()
    gshape(c, s8([(3, 15), (11, 5)], 1.4), "wood")
    gshape(c, e8(12, 4, 3), "glass")
    gshape(c, e8(11.4, 3.4, 1), "white", flat=True)
    return c


@icon("glyph_class_archer", 16)
def _():
    c = g16()
    gshape(c, a8(4, 8, 8, 7, -80, 80, 1.6), "wood")
    gline(c, [(5.4, 1.2), (5.4, 14.8)], R["bone"][2], 1.0)
    gshape(c, s8([(4, 8), (13, 8)], 1.0), "wood", flat=True)
    gshape(c, p8([(15, 8), (12, 6), (12, 10)]), "steel", flat=True)
    return c


@icon("glyph_class_priest", 16)
def _():
    c = g16()
    for k in range(8):
        a = math.radians(k * 45)
        gshape(c, s8([(8 + 4.5 * math.cos(a), 8 + 4.5 * math.sin(a)), (8 + 7 * math.cos(a), 8 + 7 * math.sin(a))], 1.2), "light", flat=True)
    gshape(c, e8(8, 8, 3.6), "light")
    return c


@icon("glyph_class_paladin", 16)
def _():
    c = g16()
    gshape(c, s8([(3, 14), (9, 7)], 1.6), "wood")
    gshape(c, p8([(7, 5), (11, 1), (15, 5), (11, 9)]), "steel")
    gshape(c, r8(10, 3, 12, 7), "gold", flat=True)
    return c


@icon("glyph_class_halberdier", 16)
def _():
    c = g16()
    gshape(c, s8([(3, 15), (12, 3)], 1.3), "wood")
    gshape(c, p8([(9, 3), (13, 1), (15, 4), (12, 8), (10, 7)]), "steel")
    gshape(c, p8([(12, 3), (15, 0.5), (14, 3.5)]), "steel", flat=True)
    return c


@icon("glyph_lock", 16)
def _():
    # A padlock: a sealed skill, a locked thing.
    c = g16()
    gshape(c, a8(8, 7, 3.6, 4, 180, 360, 1.6), "steel", flat=True)
    gshape(c, r8(3, 7, 13, 15), "gold")
    gshape(c, r8(7, 9, 9, 13), "ink", flat=True)
    return c


@icon("glyph_beasts", 16)
def _():
    # A beast's paw print: the bestiary.
    c = g16()
    gshape(c, e8(8, 11.6, 4, 3.2), "bone")
    for x, y in ((2.6, 7), (6, 3.6), (10, 3.6), (13.4, 7)):
        gshape(c, e8(x, y, 1.5, 1.9), "bone")
    return c


def make(name):
    size, f = ICONS[name]
    cv = f()
    return glyph_finish(cv) if size == 16 else B.finish(cv)


def sheet(out, path):
    names = list(ICONS)
    k = 4
    cell = 32 * k + 10
    cols = 10
    rows = (len(names) + cols - 1) // cols
    im = Image.new("RGBA", (cols * cell, rows * (cell + 14)), (14, 12, 16, 255))
    d = ImageDraw.Draw(im)
    for i, n in enumerate(names):
        p = Image.open(os.path.join(out, "ui_%s.png" % n))
        kk = (32 * k) // p.width
        p = p.resize((p.width * kk, p.height * kk), Image.NEAREST)
        x, y = (i % cols) * cell + 5, (i // cols) * (cell + 14) + 5
        im.alpha_composite(p, (x, y))
        d.text((x, y + 32 * k + 2), n, fill=(210, 200, 170, 255))
    im.save(path)


def small(name):
    """A 32 px icon drawn again at 16 (the same shapes, shrunk 8 x 8 instead of 4 x 4): for the field's skill bar,
    where a halved picture would smear."""
    return glyph_finish(ICONS[name][1]())


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for n in ICONS:
        make(n).save(os.path.join(out, "ui_%s.png" % n))
        if n.startswith("skill_"):
            small(n).save(os.path.join(out, "ui_%s.png" % n.replace("skill_", "skill16_")))
    if len(sys.argv) > 2:
        sheet(out, sys.argv[2])
    print("ui glyphs", len(ICONS), "->", out)


if __name__ == "__main__":
    main()
