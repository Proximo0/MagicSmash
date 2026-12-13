"""The colours a hero's look chooses between: skin by race, hair, and the dyes of her two colours and her cloak.

A hero picture stores, per pixel, a palette row and a tone (looks_post.py); the game turns the rows SKIN, HAIR,
DYE_A, DYE_B and CLOAK into the row her look picks (realm/godot/src/looks.rs, realm/client/figures_hero.gdshader)
and reads the colour from art/hero_palette.png (8 tones wide, one row a material), which `palette_image` builds.
The counts here are the core's (realm/core/src/looks.rs: SKINS, HAIR_COLOURS, DYES); realm/client/tests/field_test.gd
fails when they part.
"""
OUTLINE = (18, 13, 20)
ROW_OUTLINE = 1
ROW_FIXED = 2                 # materials with a colour of their own: rows 2..119, in hero_palette.json
ROW_SKIN = 120                # + race * 8 + her skin
ROW_HAIR = 184                # + her hair colour
ROW_DYE = 200                 # + a dye
ROWS = 256
TONES = 8
# What a picture's pixel says where the look decides (never real rows).
MARK = {"skin": 240, "hair": 241, "dye_a": 242, "dye_b": 243, "cloak": 244}
ERASE = 255                   # a tile pixel that takes the bare head's pixel away (ears under a helm)
SEAM, FRONT = 128, 64         # the blue channel's bits: a darker pixel where two materials meet; the head is drawn over this body pixel
LINE = 0.62                   # a seam pixel's colour against its tone's


def ramp(mid, dark=0.58, light=1.17):
    """(shadow, mid, light) of a colour: the shadow cooler, the light warmer."""
    r, g, b = mid
    d = (r * dark * 0.94 + 4, g * dark * 0.92 + 3, b * dark * 1.02 + 8)
    l = (r * light + 8, g * light + 6, b * light + 2)
    return [tuple(int(max(0, min(255, round(v)))) for v in c) for c in (d, mid, l)]


RACES = ["human", "elf", "dwarf", "orc", "halfling"]
SKIN_NAMES = {
    "human": ["FAIR", "PALE", "TAN", "OLIVE", "BROWN", "DEEP"],
    "elf": ["MOON", "DAWN", "GOLDEN", "DUSK", "ASHEN", "UMBRAL"],
    "dwarf": ["RUDDY", "FAIR", "TAN", "BRONZE", "EARTH", "STONE"],
    "orc": ["MOSS", "OLIVE", "FEN", "ASHEN", "CLAY", "PITCH"],
    "halfling": ["ROSY", "FAIR", "TAN", "OLIVE", "BROWN", "DEEP"],
}
SKIN = {
    "human": [(229, 186, 162), (232, 204, 190), (200, 150, 114), (176, 138, 96), (140, 94, 68), (96, 64, 52)],
    "elf": [(230, 198, 180), (236, 190, 168), (222, 180, 128), (170, 156, 186), (188, 188, 190), (112, 98, 124)],
    "dwarf": [(224, 175, 152), (232, 196, 178), (202, 152, 118), (190, 136, 94), (148, 102, 76), (166, 164, 158)],
    "orc": [(137, 172, 103), (160, 158, 96), (102, 140, 112), (150, 156, 150), (168, 124, 98), (82, 98, 80)],
    "halfling": [(236, 190, 170), (232, 204, 190), (204, 156, 120), (180, 142, 100), (144, 98, 72), (100, 68, 56)],
}
HAIR_NAMES = ["RAVEN", "UMBER", "CHESTNUT", "AUBURN", "COPPER", "HONEY", "FLAXEN", "ASH", "IRON", "SNOW", "WOAD", "OXBLOOD"]
HAIR = [(40, 36, 46), (74, 52, 38), (112, 70, 44), (142, 66, 40), (186, 96, 48), (198, 152, 88), (226, 204, 138), (152, 142, 130),
        (112, 114, 122), (224, 224, 220), (58, 78, 122), (124, 36, 42)]
DYE_NAMES = ["OXBLOOD", "CRIMSON", "RUST", "OCHRE", "FOREST", "PINE", "TEAL", "WOAD", "MIDNIGHT", "INDIGO", "VIOLET", "PLUM", "BONE", "ASH",
             "CHARCOAL", "UMBER"]
DYE = [(128, 58, 62), (176, 50, 50), (170, 98, 54), (190, 152, 72), (96, 124, 92), (52, 88, 68), (58, 122, 122), (66, 100, 160),
       (48, 56, 102), (72, 58, 108), (112, 84, 148), (114, 58, 104), (226, 216, 196), (150, 150, 152), (64, 64, 72), (122, 92, 68)]


def palette_rows(fixed):
    """every row of the palette picture: `fixed` is hero_palette.json's list of {key, tones}."""
    rows = [[(0, 0, 0)] * TONES for _ in range(ROWS)]
    rows[ROW_OUTLINE] = [OUTLINE] * TONES
    for i, f in enumerate(fixed):
        t = [tuple(c) for c in f["tones"]]
        rows[ROW_FIXED + i] = (t + [t[-1]] * TONES)[:TONES]
    for r, race in enumerate(RACES):
        for k, mid in enumerate(SKIN[race]):
            t = ramp(mid, 0.64, 1.1)
            rows[ROW_SKIN + r * 8 + k] = (t + [t[-1]] * TONES)[:TONES]
    for k, mid in enumerate(HAIR):
        t = ramp(mid, 0.55, 1.22)
        rows[ROW_HAIR + k] = (t + [t[-1]] * TONES)[:TONES]
    for k, mid in enumerate(DYE):
        t = ramp(mid)
        rows[ROW_DYE + k] = (t + [t[-1]] * TONES)[:TONES]
    return rows
