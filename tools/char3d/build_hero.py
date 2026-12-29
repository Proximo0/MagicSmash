"""Dress a generated body in script-built armour, give it the free pack's weapons and animations, render raw frames.

    python3 -I build_hero.py -- <body.glb> <anim.glb> <outdir> <kit> <Action:frames,...>

The body (MPFB, game_engine rig) is coloured by region and armour pieces are shells cut from the body by bone weights and
pushed out along the normals, so they follow the same skeleton.  Weapons come from the animation pack's glb and are
re-hung on the body's hands.  Poses are copied from the pack's rig with retarget.py.  Output is what post.py reads.
env: RES (448), ORTHO (3.57), YAW (-70), ELEV (20), SAMPLES (32), STILL=1 (one big rest-pose picture only)
"""
import json
import math
import os
import sys

import bpy
import bmesh  # noqa: E402 (after bpy)
from mathutils import Matrix, Vector, Quaternion

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import retarget as rt  # noqa: E402

body_glb, anim_glb, out, kit_name, acts = sys.argv[sys.argv.index("--") + 1:]
E = os.environ.get

FINGERS = ["%s_0%d_%s" % (f, i, s) for f in ("index", "middle", "ring", "pinky", "thumb") for i in (1, 2, 3) for s in "lr"]
REGION = {
    "head": ["head"], "neck": ["neck_01"],
    "chest": ["spine_02", "spine_03", "clavicle_l", "clavicle_r"], "belly": ["spine_01"], "hips": ["pelvis"],
    "upperarm": ["upperarm_l", "upperarm_r"], "lowerarm": ["lowerarm_l", "lowerarm_r"],
    "hand": ["hand_l", "hand_r"] + FINGERS,
    "thigh": ["thigh_l", "thigh_r"], "calf": ["calf_l", "calf_r"], "foot": ["foot_l", "foot_r", "ball_l", "ball_r"],
}
STEEL, STEEL_D, STEEL_L = (0.24, 0.26, 0.31), (0.11, 0.12, 0.15), (0.42, 0.44, 0.5)
CRIMSON, LEATHER, LEATHER_D, MAIL = (0.3, 0.02, 0.03), (0.16, 0.09, 0.05), (0.06, 0.04, 0.03), (0.2, 0.2, 0.23)
PALLID, SACK, STRAW = (0.36, 0.4, 0.33), (0.42, 0.33, 0.2), (0.6, 0.48, 0.16)
GOLD, BONE = (0.72, 0.52, 0.16), (0.78, 0.74, 0.62)
OXBLOOD, TGOLD, IVORY = (0.2, 0.025, 0.03), (0.55, 0.4, 0.13), (0.66, 0.63, 0.54)   # hero gear: oxblood, tarnished gold, bone-white plate
RACE = E("RACE", "human")                        # race = body + skin colour + a head feature that reads at 56 px
SKIN = {"orc": (0.13, 0.25, 0.07), "elf": (0.56, 0.42, 0.35), "dwarf": (0.5, 0.3, 0.22), "halfling": (0.6, 0.38, 0.27)}.get(RACE, (0.55, 0.36, 0.27))
PARTS = E("PARTS", "")                           # the looks route for heroes (look_parts.py): "body", "heads" or "cloaks"; "" the whole figure in one picture, as ever

# kit: skin colours by region (default first), shells (regions, thickness m, colour, metallic, optional filter),
# extras built in code, weapons {object in the pack: (hand bone, scale)}
KITS = {
    "knight": dict(
        skin={"*": MAIL, "head": SKIN, "neck": SKIN, "hand": LEATHER_D},
        shells=[
            (["neck"], 0.030, STEEL_D, 1.0, None),
            (["chest", "belly"], 0.030, STEEL, 1.0, None),
            (["hips"], 0.030, STEEL_D, 1.0, None),
            (["chest", "belly"], 0.045, OXBLOOD, 0.0, "tabard"),
            (["belly"], 0.058, LEATHER_D, 0.0, "belt"),
            (["upperarm"], 0.020, STEEL_D, 1.0, None),
            (["lowerarm"], 0.022, STEEL, 1.0, None),
            (["thigh"], 0.022, STEEL_D, 1.0, None),
            (["calf"], 0.026, STEEL, 1.0, None),
        ],
        extras=["pauldrons", "helm", "cape", "knees", "gauntlets", "boots", "skirt", "buckle", "gear_knight"],
        boot=STEEL_D, gauntlet=STEEL_D, skirt=OXBLOOD, crest=OXBLOOD,
        cape=OXBLOOD, pauldron=(STEEL_L, 0.115, False),
        dye=dict(a=["shell3", "sigil_bar", "shield_face"], b=["crest", "plume", "skirt", "shield_charge"]),   # looks: her first colour is the surcoat and the shield's field, her second the skirt, the plume and the shield's bar
        weapons={"1H_Sword": ("hand_r", (0.42, 0.6, 0.74)), "Rectangle_Shield": ("hand_l", (0.52, 0.52, 0.56), "heater")},
    ),
    "novice": dict(
        skin={"*": (0.2, 0.2, 0.16), "head": SKIN, "neck": SKIN, "hand": SKIN, "lowerarm": SKIN},
        shells=[
            (["chest", "belly", "hips", "upperarm"], 0.022, (0.26, 0.22, 0.13), 0.0, None),
            (["belly"], 0.04, LEATHER_D, 0.0, "belt"),
            (["thigh"], 0.018, (0.1, 0.1, 0.12), 0.0, None),
            (["calf"], 0.026, LEATHER, 0.0, None),
        ],
        extras=["hair", "boots", "buckle", "gear_novice"], boot=LEATHER, hair=(0.12, 0.07, 0.04),
        dye=dict(a=["shell0", "quilt*"], b=["shell2"]),                          # the gambeson; the hose
        weapons={"Knife": ("hand_r", (0.5, 0.5, 0.6))},
    ),
    "mage": dict(
        skin={"*": (0.07, 0.05, 0.16), "head": SKIN, "neck": SKIN, "hand": SKIN},
        shells=[
            (["chest", "belly", "hips", "upperarm", "lowerarm"], 0.03, (0.07, 0.04, 0.17), 0.0, None),
            (["belly"], 0.05, TGOLD, 1.0, "belt"),
            (["chest", "belly"], 0.045, (0.2, 0.12, 0.36), 0.0, "tabard"),
        ],
        extras=["hood", "skirt", "boots", "gear_mage"], boot=LEATHER_D, hood=(0.07, 0.04, 0.17), skirt=(0.07, 0.04, 0.17), skirt_to=0.12,
        dye=dict(a=["shell0", "hood*", "skirt", "skin2"], b=["shell2", "mantle"]),   # the robe and hood; the stole and mantle
        weapons={"2H_Staff": ("hand_r", (0.65, 0.65, 0.7), "crystalstaff")},
    ),
    "archer": dict(
        skin={"*": (0.1, 0.1, 0.1), "head": SKIN, "neck": SKIN, "hand": LEATHER_D},
        shells=[
            (["chest", "belly", "hips"], 0.026, LEATHER, 0.0, None),
            (["belly"], 0.044, LEATHER_D, 0.0, "belt"),
            (["upperarm"], 0.018, (0.1, 0.2, 0.1), 0.0, None),
            (["lowerarm"], 0.024, LEATHER_D, 0.0, None),
            (["thigh"], 0.018, (0.11, 0.13, 0.1), 0.0, None),
            (["calf"], 0.028, LEATHER_D, 0.0, None),
        ],
        extras=["hood", "cape", "boots", "quiver", "gear_archer"], boot=LEATHER_D, hood=(0.1, 0.2, 0.1), cape=(0.1, 0.2, 0.1), cape_len=0.6,
        dye=dict(a=["shell2", "hood*"], b=["shell0"]),                           # the sleeves and hood; the jerkin
        weapons={"2H_Crossbow": ("hand_r", (0.55, 0.55, 0.55))},
    ),
    "priest": dict(
        skin={"*": (0.5, 0.47, 0.4), "head": SKIN, "neck": SKIN, "hand": SKIN},
        shells=[
            (["chest", "belly", "hips", "upperarm", "lowerarm"], 0.03, (0.58, 0.55, 0.47), 0.0, None),
            (["chest", "belly"], 0.045, OXBLOOD, 0.0, "tabard"),
            (["belly"], 0.052, TGOLD, 1.0, "belt"),
        ],
        extras=["hair", "skirt", "boots", "gear_priest"], boot=LEATHER, hair=(0.5, 0.5, 0.5), skirt=(0.58, 0.55, 0.47), skirt_to=0.12,
        dye=dict(a=["shell0", "skirt", "skin2"], b=["shell1", "mantle"]),        # the robe; the stole and mantle
        weapons={"2H_Staff": ("hand_r", (0.65, 0.65, 0.7), "censerstaff")},
    ),
    "paladin": dict(
        skin={"*": MAIL, "head": SKIN, "neck": SKIN, "hand": LEATHER_D},
        shells=[
            (["neck"], 0.030, IVORY, 0.5, None),
            (["chest", "belly"], 0.030, IVORY, 0.5, None),
            (["hips"], 0.030, TGOLD, 1.0, None),
            (["chest", "belly"], 0.045, (0.7, 0.67, 0.58), 0.0, "tabard"),
            (["belly"], 0.058, GOLD, 1.0, "belt"),
            (["upperarm"], 0.020, IVORY, 0.5, None),
            (["lowerarm"], 0.022, IVORY, 0.5, None),
            (["thigh"], 0.022, IVORY, 0.5, None),
            (["calf"], 0.026, TGOLD, 1.0, None),
        ],
        extras=["pauldrons", "helm", "cape", "knees", "gauntlets", "boots", "skirt", "cross", "gear_paladin"],
        cape=(0.6, 0.57, 0.47), pauldron=(GOLD, 0.115, False), boot=TGOLD, gauntlet=TGOLD, skirt=(0.7, 0.67, 0.58), crest=GOLD,
        dye=dict(a=["shell3", "skirt", "shield_face"], b=["crest", "cross_*", "shield_charge"]),   # the surcoat and the shield's field; the cross on both and the helm's crest
        weapons={"1H_Sword": ("hand_r", (0.65, 0.65, 0.8), "mace"), "Round_Shield": ("hand_l", (0.5, 0.5, 0.5), "roundel")},
    ),
    "halberdier": dict(                          # a town's man-at-arms: kettle hat, mail collar, a padded jack in her colours, a halberd taller than she is
        skin={"*": (0.13, 0.12, 0.11), "head": SKIN, "neck": SKIN, "hand": LEATHER_D},
        shells=[
            (["chest", "belly", "hips", "upperarm"], 0.028, (0.2, 0.025, 0.03), 0.0, None),   # the jack
            (["belly"], 0.046, LEATHER_D, 0.0, "belt"),
            (["lowerarm"], 0.022, STEEL_D, 1.0, None),
            (["thigh"], 0.018, (0.5, 0.42, 0.2), 0.0, None),                                  # the hose
            (["calf"], 0.026, LEATHER_D, 0.0, None),
        ],
        extras=["kettle", "boots", "buckle", "skirt", "gear_halberdier"], boot=LEATHER_D, skirt=(0.2, 0.025, 0.03), skirt_w=0.92, skirt_r2=0.8,
        dye=dict(a=["shell0", "skirt", "jack*"], b=["shell3", "sash"]),          # the jack and its skirt; the hose and the sash
        # Walking and standing she carries it upright in her right hand, the blade over her head (a pole held level is a line across the screen).
        aim={"Walking": [("upperarm_r", (-0.22, -0.3, -0.93)), ("lowerarm_r", (-0.05, -0.92, 0.38))], "Idle": [("upperarm_r", (-0.22, -0.3, -0.93)), ("lowerarm_r", (-0.05, -0.92, 0.38))]},
        carry={"Walking": ((0.0, -0.14, 1.0), (0.0, -1.0, 0.0)), "Idle": ((0.0, -0.08, 1.0), (0.0, -1.0, 0.0))},
        weapons={"2H_Axe": ("hand_r", (0.62, 0.62, 0.54), "halberd")},
    ),
    # ---- monsters on the same bodies (road field) ----
    "scarecrow": dict(
        skin={"*": (0.16, 0.1, 0.05), "head": SACK, "neck": SACK, "hand": STRAW, "foot": STRAW},
        shells=[
            (["chest", "belly", "hips", "upperarm"], 0.03, (0.13, 0.07, 0.04), 0.0, None),
            (["lowerarm"], 0.02, (0.2, 0.13, 0.06), 0.0, None),
            (["belly"], 0.045, (0.3, 0.24, 0.1), 0.0, "belt"),
            (["thigh", "calf"], 0.02, (0.09, 0.08, 0.07), 0.0, None),
        ],
        extras=["sack", "hat", "skirt"], hat=(0.07, 0.05, 0.04), skirt=(0.13, 0.07, 0.04),
        weapons={},
    ),
    "bloated_pilgrim": dict(
        skin={"*": PALLID, "belly": (0.4, 0.42, 0.26), "chest": (0.4, 0.42, 0.26)},
        bulk={"spine_01": 1.45},
        shells=[
            (["hips", "thigh"], 0.04, (0.17, 0.12, 0.08), 0.0, "kilt"),
            (["upperarm", "chest"], 0.03, (0.17, 0.12, 0.08), 0.0, "strap"),
            (["calf"], 0.02, (0.12, 0.09, 0.07), 0.0, None),
        ],
        extras=["hood", "skirt"], hood=(0.17, 0.12, 0.08), skirt=(0.17, 0.12, 0.08), skirt_to=0.3,
        weapons={},
    ),
    "penitent": dict(
        skin={"*": PALLID},
        shells=[
            (["hips", "thigh"], 0.03, (0.5, 0.46, 0.4), 0.0, "kilt"),
            (["belly"], 0.04, (0.3, 0.02, 0.03), 0.0, "belt"),
        ],
        extras=["capirote", "skirt"], capirote=(0.5, 0.46, 0.4), skirt=(0.5, 0.46, 0.4), skirt_to=0.2,
        weapons={"Knife": ("hand_r", (0.5, 0.5, 0.6))},
    ),
    "gravedigger": dict(
        skin={"*": (0.08, 0.08, 0.09), "head": PALLID, "neck": PALLID, "hand": PALLID},
        shells=[
            (["chest", "belly", "hips", "upperarm", "lowerarm"], 0.03, (0.1, 0.1, 0.12), 0.0, None),
            (["belly"], 0.045, LEATHER_D, 0.0, "belt"),
            (["thigh"], 0.02, (0.07, 0.07, 0.08), 0.0, None),
            (["calf"], 0.028, LEATHER_D, 0.0, None),
        ],
        extras=["hat", "boots", "skirt", "buckle"], hat=(0.05, 0.05, 0.06), boot=LEATHER_D, skirt=(0.1, 0.1, 0.12),
        weapons={"2H_Sword": ("hand_r", (0.6, 0.6, 0.7), "shovel")},
    ),
    # ---- wood, marsh and peaks monsters ----
    "hanged_man": dict(
        skin={"*": (0.3, 0.33, 0.4)},
        shells=[
            (["chest", "belly", "upperarm"], 0.025, (0.3, 0.28, 0.22), 0.0, None),
            (["hips", "thigh"], 0.025, (0.1, 0.09, 0.08), 0.0, None),
        ],
        extras=["noose"], weapons={},
    ),
    "wood_witch": dict(
        skin={"*": (0.05, 0.1, 0.06), "head": (0.42, 0.46, 0.3), "neck": (0.42, 0.46, 0.3), "hand": (0.42, 0.46, 0.3)},
        shells=[
            (["chest", "belly", "hips", "upperarm", "lowerarm"], 0.03, (0.06, 0.12, 0.07), 0.0, None),
            (["belly"], 0.05, (0.3, 0.2, 0.08), 0.0, "belt"),
        ],
        extras=["witchhat", "skirt", "hair"], hat=(0.04, 0.07, 0.05), hair=(0.5, 0.5, 0.46), skirt=(0.06, 0.12, 0.07), skirt_to=0.1,
        weapons={"2H_Staff": ("hand_r", (0.6, 0.6, 0.8))},
    ),
    "bark_wight": dict(
        skin={"*": (0.13, 0.08, 0.04), "head": (0.17, 0.11, 0.05)},
        bulk={"spine_02": 1.2},
        shells=[
            (["chest", "belly"], 0.04, (0.09, 0.06, 0.03), 0.0, "strap"),
            (["lowerarm", "calf"], 0.035, (0.08, 0.05, 0.03), 0.0, None),
            (["hips"], 0.03, (0.1, 0.16, 0.06), 0.0, None),
        ],
        extras=["pauldrons", "face"], pauldron=((0.1, 0.16, 0.06), 0.1, True),
        weapons={},
    ),
    "lumberer": dict(
        skin={"*": (0.1, 0.09, 0.08), "head": PALLID, "neck": PALLID, "hand": PALLID, "lowerarm": PALLID},
        bulk={"spine_02": 1.25},
        shells=[
            (["chest", "belly", "upperarm"], 0.03, (0.13, 0.04, 0.03), 0.0, None),
            (["belly"], 0.045, LEATHER_D, 0.0, "belt"),
            (["hips", "thigh"], 0.025, (0.1, 0.09, 0.08), 0.0, None),
            (["calf"], 0.03, LEATHER_D, 0.0, None),
        ],
        extras=["hood", "boots", "buckle"], boot=LEATHER_D, hood=(0.05, 0.04, 0.04),
        weapons={"2H_Axe": ("hand_r", (0.6, 0.6, 0.7))},
    ),
    "drowned": dict(
        skin={"*": (0.1, 0.2, 0.2), "belly": (0.16, 0.26, 0.2), "hand": (0.05, 0.1, 0.1), "foot": (0.05, 0.1, 0.1)},
        bulk={"spine_01": 1.2},
        shells=[
            (["hips", "thigh"], 0.03, (0.08, 0.12, 0.13), 0.0, "kilt"),
            (["chest"], 0.03, (0.08, 0.12, 0.13), 0.0, "strap"),
            (["lowerarm", "calf"], 0.03, (0.04, 0.1, 0.06), 0.0, None),
        ],
        extras=["hair", "face"], hair=(0.03, 0.1, 0.05), weapons={},
    ),
    "goat_cultist": dict(
        skin={"*": (0.05, 0.04, 0.05), "head": PALLID, "neck": PALLID, "hand": PALLID},
        shells=[
            (["chest", "belly", "hips", "upperarm", "lowerarm"], 0.03, (0.07, 0.05, 0.07), 0.0, None),
            (["chest", "belly"], 0.045, (0.3, 0.02, 0.03), 0.0, "tabard"),
            (["belly"], 0.055, BONE, 0.0, "belt"),
        ],
        extras=["hood", "horns", "skirt"], hood=(0.07, 0.05, 0.07), skirt=(0.07, 0.05, 0.07), skirt_to=0.12,
        weapons={"Knife": ("hand_r", (0.5, 0.5, 0.6))},
    ),
    # ---- marsh, peaks and edge humanoids ----
    "eel_knight": dict(
        skin={"*": (0.05, 0.12, 0.12), "head": (0.2, 0.36, 0.36), "neck": (0.2, 0.36, 0.36), "hand": (0.05, 0.1, 0.1)},
        shells=[
            (["chest", "belly"], 0.03, (0.1, 0.2, 0.18), 1.0, None),
            (["hips"], 0.03, (0.05, 0.1, 0.1), 1.0, None),
            (["upperarm", "thigh"], 0.02, (0.05, 0.1, 0.1), 1.0, None),
            (["lowerarm", "calf"], 0.024, (0.1, 0.2, 0.18), 1.0, None),
            (["belly"], 0.05, (0.3, 0.34, 0.1), 0.0, "belt"),
        ],
        extras=["pauldrons", "helm", "knees", "gauntlets", "boots"], pauldron=((0.1, 0.2, 0.18), 0.11, True),
        boot=(0.05, 0.1, 0.1), gauntlet=(0.05, 0.1, 0.1), crest=(0.3, 0.34, 0.1),
        weapons={"2H_Sword": ("hand_r", (0.5, 0.6, 0.74))},
    ),
    "bog_hag": dict(
        skin={"*": (0.1, 0.11, 0.05), "head": (0.3, 0.36, 0.16), "neck": (0.3, 0.36, 0.16), "hand": (0.3, 0.36, 0.16), "lowerarm": (0.3, 0.36, 0.16)},
        shells=[
            (["chest", "belly", "hips", "upperarm"], 0.03, (0.12, 0.13, 0.06), 0.0, None),
            (["belly"], 0.05, BONE, 0.0, "belt"),
        ],
        extras=["hood", "skirt", "face"], hood=(0.12, 0.13, 0.06), skirt=(0.12, 0.13, 0.06), skirt_to=0.1,
        weapons={"1H_Wand": ("hand_r", (0.7, 0.7, 0.9))},
    ),
    "flagellant": dict(
        skin={"*": PALLID, "chest": (0.42, 0.3, 0.28), "belly": (0.42, 0.3, 0.28)},
        shells=[
            (["hips", "thigh"], 0.03, (0.14, 0.1, 0.08), 0.0, "kilt"),
            (["chest"], 0.03, (0.3, 0.02, 0.03), 0.0, "strap"),
            (["belly"], 0.04, STRAW, 0.0, "belt"),
        ],
        extras=["sack", "skirt"], skirt=(0.14, 0.1, 0.08),
        weapons={"1H_Sword": ("hand_r", (0.5, 0.5, 0.6), "hammer")},
    ),
    "rune_carver": dict(
        skin={"*": (0.1, 0.12, 0.16), "head": PALLID, "neck": PALLID, "hand": PALLID},
        shells=[
            (["chest", "belly", "hips", "upperarm", "lowerarm"], 0.03, (0.13, 0.16, 0.22), 0.0, None),
            (["chest", "belly"], 0.045, (0.3, 0.6, 0.7), 0.0, "tabard"),
            (["belly"], 0.055, LEATHER_D, 0.0, "belt"),
            (["calf"], 0.03, LEATHER_D, 0.0, None),
        ],
        extras=["hood", "skirt", "boots"], hood=(0.13, 0.16, 0.22), skirt=(0.13, 0.16, 0.22), boot=LEATHER_D,
        weapons={"Knife": ("hand_r", (0.5, 0.5, 0.6))},
    ),
    "bone_piper": dict(
        skin={"*": BONE},
        shells=[
            (["chest", "belly", "hips", "upperarm"], 0.03, (0.2, 0.05, 0.12), 0.0, None),
            (["belly"], 0.05, GOLD, 1.0, "belt"),
            (["thigh"], 0.02, (0.1, 0.03, 0.06), 0.0, None),
        ],
        extras=["witchhat", "cape", "face"], hat=(0.2, 0.05, 0.12), cape=(0.2, 0.05, 0.12), cape_len=0.7,
        weapons={"1H_Wand": ("hand_r", (0.7, 0.7, 0.9))},
    ),
    "frost_revenant": dict(
        skin={"*": (0.45, 0.6, 0.7), "head": (0.6, 0.75, 0.85)},
        shells=[
            (["chest", "belly"], 0.03, (0.2, 0.3, 0.4), 1.0, None),
            (["hips", "thigh"], 0.04, (0.12, 0.18, 0.26), 0.0, "kilt"),
            (["lowerarm", "calf"], 0.026, (0.2, 0.3, 0.4), 1.0, None),
        ],
        extras=["pauldrons", "face", "cape"], pauldron=((0.7, 0.85, 0.95), 0.12, True), cape=(0.12, 0.18, 0.26), cape_len=0.8,
        weapons={"2H_Sword": ("hand_r", (0.5, 0.6, 0.74))},
    ),
    "ash_legionary": dict(
        skin={"*": (0.1, 0.1, 0.1), "head": (0.3, 0.3, 0.3), "neck": (0.3, 0.3, 0.3), "hand": (0.06, 0.06, 0.06)},
        shells=[
            (["chest", "belly"], 0.03, (0.16, 0.15, 0.15), 1.0, None),
            (["hips"], 0.03, (0.08, 0.08, 0.08), 1.0, None),
            (["chest", "belly"], 0.045, (0.5, 0.16, 0.04), 0.0, "tabard"),
            (["upperarm", "thigh"], 0.02, (0.08, 0.08, 0.08), 1.0, None),
            (["lowerarm", "calf"], 0.024, (0.16, 0.15, 0.15), 1.0, None),
        ],
        extras=["pauldrons", "helm", "knees", "gauntlets", "boots", "skirt"], pauldron=((0.16, 0.15, 0.15), 0.11, False),
        boot=(0.08, 0.08, 0.08), gauntlet=(0.08, 0.08, 0.08), skirt=(0.5, 0.16, 0.04), crest=(0.9, 0.35, 0.05),
        weapons={"1H_Sword": ("hand_r", (0.42, 0.6, 0.74)), "Spike_Shield": ("hand_l", (0.52, 0.52, 0.56))},
    ),
    "blood_priest": dict(
        skin={"*": (0.16, 0.01, 0.02), "head": PALLID, "neck": PALLID, "hand": PALLID},
        shells=[
            (["chest", "belly", "hips", "upperarm", "lowerarm"], 0.03, (0.22, 0.015, 0.02), 0.0, None),
            (["chest", "belly"], 0.045, (0.04, 0.03, 0.04), 0.0, "tabard"),
            (["belly"], 0.055, GOLD, 1.0, "belt"),
        ],
        extras=["capirote", "skirt", "cross"], capirote=(0.22, 0.015, 0.02), skirt=(0.22, 0.015, 0.02), skirt_to=0.1,
        weapons={"2H_Staff": ("hand_r", (0.6, 0.6, 0.8))},
    ),
    # ---- the last humanoids: marsh brute, peaks, world's edge ----
    "corpse_barge": dict(
        skin={"*": (0.36, 0.42, 0.3), "belly": (0.46, 0.5, 0.34), "chest": (0.42, 0.46, 0.32), "hand": (0.2, 0.26, 0.2), "foot": (0.2, 0.26, 0.2)},
        bulk={"spine_01": 1.7, "spine_02": 1.35},
        shells=[
            (["hips", "thigh"], 0.05, (0.1, 0.09, 0.07), 0.0, "kilt"),
            (["chest"], 0.035, (0.16, 0.13, 0.08), 0.0, "strap"),
            (["belly"], 0.05, STRAW, 0.0, "belt"),
        ],
        extras=["face", "noose"], weapons={},
    ),
    "cliff_harpy": dict(
        skin={"*": (0.5, 0.4, 0.38), "lowerarm": (0.2, 0.16, 0.14), "hand": (0.1, 0.08, 0.07), "calf": (0.5, 0.4, 0.12), "foot": (0.5, 0.4, 0.12)},
        shells=[
            (["chest", "belly", "hips"], 0.03, (0.24, 0.18, 0.15), 0.0, None),
            (["thigh"], 0.04, (0.2, 0.15, 0.12), 0.0, None),
        ],
        extras=["wings", "hair", "face"], wing=(0.36, 0.26, 0.2), wing_tip=(0.55, 0.47, 0.38), brow=(0.06, 0.05, 0.05), jaw=(0.5, 0.4, 0.12), hair=(0.06, 0.05, 0.05),
        weapons={},
    ),
    "stone_anchorite": dict(
        skin={"*": (0.3, 0.3, 0.28), "head": (0.38, 0.38, 0.35), "hand": (0.22, 0.22, 0.2)},
        bulk={"spine_02": 1.4, "spine_01": 1.2},
        shells=[
            (["chest", "belly", "hips", "upperarm"], 0.035, (0.2, 0.19, 0.17), 0.0, None),
            (["belly"], 0.05, STRAW, 0.0, "belt"),
            (["lowerarm", "calf"], 0.04, (0.36, 0.36, 0.33), 0.0, None),
        ],
        extras=["pauldrons", "hood", "skirt", "face"], pauldron=((0.4, 0.4, 0.37), 0.15, False), brow=(0.12, 0.12, 0.11), jaw=(0.2, 0.2, 0.18),
        hood=(0.2, 0.19, 0.17), skirt=(0.2, 0.19, 0.17), skirt_to=0.15,
        weapons={"Spike_Shield": ("hand_l", (0.6, 0.6, 0.64)), "1H_Sword": ("hand_r", (0.5, 0.5, 0.6), "hammer")},
    ),
    "hollow_angel": dict(
        skin={"*": (0.5, 0.5, 0.52), "head": (0.015, 0.015, 0.02), "neck": (0.015, 0.015, 0.02)},
        shells=[
            (["chest", "belly", "hips", "upperarm"], 0.03, (0.46, 0.45, 0.42), 0.0, None),
            (["belly"], 0.045, (0.5, 0.38, 0.1), 1.0, "belt"),
        ],
        extras=["wings", "halo", "hood", "skirt"], wing=(0.42, 0.42, 0.44), wing_tip=(0.16, 0.16, 0.18), halo=(0.75, 0.55, 0.12),
        hood=(0.46, 0.45, 0.42), skirt=(0.46, 0.45, 0.42), skirt_to=0.1,
        weapons={"1H_Sword": ("hand_r", (0.5, 0.6, 0.74))},
    ),
    "flesh_choir": dict(
        skin={"*": (0.27, 0.05, 0.055), "head": (0.5, 0.38, 0.36), "belly": (0.31, 0.07, 0.065), "hand": (0.16, 0.04, 0.04)},
        bulk={"spine_01": 1.6, "spine_02": 1.75},
        shells=[
            (["hips", "thigh"], 0.04, (0.2, 0.05, 0.06), 0.0, "kilt"),
            (["chest"], 0.03, (0.25, 0.07, 0.07), 0.0, "strap"),
        ],
        extras=["heads", "skirt"], choir=True, heads=(0.58, 0.45, 0.42), flesh=(0.12, 0.02, 0.03), flesh2=(0.1, 0.017, 0.025), skirt=(0.2, 0.05, 0.06), skirt_to=0.25,
        weapons={},
    ),
    "the_unmade": dict(
        skin={"*": (0.05, 0.03, 0.08), "head": (0.1, 0.05, 0.14), "hand": (0.45, 0.12, 0.03), "lowerarm": (0.16, 0.05, 0.1), "foot": (0.02, 0.01, 0.03)},
        bulk={"spine_02": 1.5, "spine_01": 1.15},
        shells=[
            (["chest"], 0.04, (0.45, 0.12, 0.03), 0.0, "strap"),
            (["hips", "thigh"], 0.04, (0.02, 0.01, 0.03), 0.0, "kilt"),
            (["calf"], 0.04, (0.12, 0.1, 0.12), 1.0, None),
        ],
        extras=["pauldrons", "horns", "face"], pauldron=((0.12, 0.1, 0.12), 0.16, True), brow=(0.02, 0.01, 0.03), jaw=(0.45, 0.12, 0.03),
        weapons={},
    ),
    # ---- field bosses: the same bodies, rendered at 2.2x the pixels (bosses.txt) ----
    "boss_harvester": dict(
        skin={"*": (0.035, 0.03, 0.032), "head": (0.004, 0.004, 0.006), "neck": (0.004, 0.004, 0.006), "hand": (0.55, 0.52, 0.44)},
        bulk={"spine_01": 0.93, "spine_02": 0.95, "head": 1.12},
        shells=[
            (["chest", "belly", "hips", "upperarm", "lowerarm"], 0.04, (0.045, 0.04, 0.042), 0.0, None),
            (["chest", "belly"], 0.055, (0.02, 0.018, 0.02), 0.0, "tabard"),
            (["belly"], 0.06, (0.25, 0.2, 0.1), 0.0, "belt"),
            (["thigh", "calf"], 0.03, (0.03, 0.028, 0.03), 0.0, None),
        ],
        extras=["cowl", "lanterns", "skirt", "tatters", "beltbones", "boots"], hood=(0.04, 0.035, 0.038), lantern=(0.8, 1.0, 0.7), boot=LEATHER_D,
        skirt=(0.04, 0.035, 0.038), skirt_to=0.0, skirt_w=1.5, skirt_r2=0.4,
        hold="2H_Melee_Idle", yaw={"Death_A": -70}, unbake=True,
        weapons={"2H_Sword": ("hand_r", (1.0, 1.0, 1.05), "scythe")},
    ),
    "boss_bone_regent": dict(
        size=1.22,
        skin={"*": (0.02, 0.018, 0.025), "head": (0.42, 0.38, 0.3), "neck": (0.32, 0.29, 0.24), "hand": (0.42, 0.38, 0.3),
              "upperarm": (0.36, 0.33, 0.27), "lowerarm": (0.36, 0.33, 0.27), "thigh": (0.04, 0.03, 0.05), "calf": (0.04, 0.03, 0.05)},
        bulk={"head": 1.3, "spine_01": (0.85, 1, 0.85), "spine_02": (0.88, 1, 0.9), "upperarm_l": (0.62, 1, 0.62), "upperarm_r": (0.62, 1, 0.62),
              "lowerarm_l": (0.8, 1, 0.8), "lowerarm_r": (0.8, 1, 0.8), "thigh_l": (0.7, 1, 0.7), "thigh_r": (0.7, 1, 0.7)},
        shells=[
            (["chest", "belly"], 0.04, (0.025, 0.022, 0.03), 1.0, "left"),
            (["belly"], 0.06, (0.35, 0.25, 0.08), 1.0, "belt"),
        ],
        extras=["pauldrons", "skull", "ribs", "mantle", "crown", "skirt", "tatters"], pauldron=((0.03, 0.026, 0.035), 0.08, False), crown_h=0.38,
        bonec=(0.42, 0.38, 0.3), bonec2=(0.34, 0.3, 0.24), teeth=(0.6, 0.56, 0.46), crownc=(0.45, 0.32, 0.08),
        mantle=(0.15, 0.03, 0.2), mantle_trim=(0.55, 0.4, 0.12), mantle_to=0.08, fur=(0.05, 0.04, 0.05),
        skirt=(0.025, 0.014, 0.035), skirt_to=0.0, skirt_w=1.1, skirt_r2=0.5, nolegs=True, float=0.06,
        hold="2H_Melee_Idle", yaw={"Death_A": -70}, unbake=True,
        weapons={"2H_Sword": ("hand_r", (1.0, 1.0, 1.0), "sceptre")},
    ),
    "boss_archlich": dict(
        size=1.2,
        skin={"*": (0.008, 0.024, 0.028), "head": (0.42, 0.38, 0.3), "neck": (0.02, 0.04, 0.045), "hand": (0.42, 0.38, 0.3)},
        bulk={"head": 1.15, "spine_01": (0.88, 1, 0.88), "spine_02": (0.9, 1, 0.92), "upperarm_l": (0.75, 1, 0.75), "upperarm_r": (0.75, 1, 0.75)},
        shells=[
            (["chest", "belly", "hips", "upperarm", "lowerarm"], 0.045, (0.009, 0.03, 0.034), 0.0, None),
            (["chest", "belly"], 0.06, (0.2, 0.15, 0.045), 1.0, "tabard"),
            (["belly"], 0.065, (0.3, 0.22, 0.06), 1.0, "belt"),
            (["lowerarm"], 0.055, (0.4, 0.3, 0.08), 1.0, "belt"),
        ],
        extras=["hood", "skull", "mitre", "pauldrons", "mantle", "skirt", "tatters", "phylactery"], pauldron=((0.008, 0.026, 0.03), 0.085, False),
        hood=(0.008, 0.026, 0.03), trim=(0.36, 0.27, 0.07), bonec=(0.42, 0.38, 0.3), bonec2=(0.34, 0.3, 0.24), teeth=(0.6, 0.56, 0.46),
        mantle=(0.006, 0.02, 0.024), mantle_trim=(0.36, 0.27, 0.07), mantle_to=0.1, mantle_flare=1.6, fur=(0.006, 0.02, 0.024),
        skirt=(0.008, 0.026, 0.03), skirt_to=0.0, skirt_w=1.25, skirt_r2=0.5, nolegs=True, float=0.1,
        weapons={"2H_Staff": ("hand_r", (0.65, 0.65, 0.65), "lichstaff")},
    ),
    "boss_mother_of_leeches": dict(
        skin={"*": (0.03, 0.045, 0.05), "belly": (0.1, 0.11, 0.06), "head": (0.05, 0.06, 0.06), "neck": (0.05, 0.06, 0.06), "hand": (0.02, 0.03, 0.03)},
        bulk={"spine_01": 1.45, "spine_02": 1.25, "head": 1.2},
        shells=[
            (["chest", "upperarm", "lowerarm"], 0.05, (0.025, 0.04, 0.045), 0.0, None),
            (["hips", "thigh"], 0.085, (0.04, 0.035, 0.05), 0.0, "kilt"),
            (["calf"], 0.06, (0.03, 0.04, 0.045), 0.0, None),
            (["belly"], 0.06, (0.2, 0.06, 0.09), 0.0, "belt"),
        ],
        extras=["paunch", "lamprey", "leeches", "boots"], boot=(0.03, 0.03, 0.035), paunch=(0.13, 0.15, 0.08),
        leech=(0.07, 0.012, 0.025), leech2=(0.4, 0.22, 0.1), lip=(0.14, 0.02, 0.04),
        weapons={},
    ),
    "boss_goat_prophet": dict(
        skin={"*": (0.03, 0.012, 0.045), "head": (0.5, 0.46, 0.4), "neck": (0.5, 0.46, 0.4), "hand": (0.45, 0.4, 0.34)},
        bulk={"spine_02": 1.25, "head": 1.05},
        shells=[
            (["chest", "belly", "hips", "upperarm", "lowerarm"], 0.045, (0.035, 0.014, 0.05), 0.0, None),
            (["chest", "belly"], 0.06, (0.4, 0.28, 0.07), 1.0, "tabard"),
            (["belly"], 0.065, BONE, 0.0, "belt"),
        ],
        extras=["goat", "skirt", "cape", "boots"], boot=LEATHER_D, skirt=(0.04, 0.016, 0.06), skirt_to=0.0, cape=(0.03, 0.012, 0.045), cape_len=1.0, fur=(0.5, 0.46, 0.4), horn=(0.78, 0.7, 0.5),
        weapons={"2H_Staff": ("hand_r", (0.65, 0.65, 0.65), "crook")},
    ),
    # ---- the other eight bosses of the bosses table (bosses.txt) ----
    "boss_unmade_king": dict(
        size=1.3,
        skin={"*": (0.05, 0.03, 0.09), "head": (0.1, 0.08, 0.12), "neck": (0.05, 0.03, 0.09), "hand": (0.04, 0.03, 0.06), "lowerarm": (0.05, 0.03, 0.09)},
        bulk={"spine_01": 1.1, "spine_02": 1.2},
        shells=[
            (["chest", "belly", "hips", "upperarm", "lowerarm", "thigh", "calf"], 0.045, (0.045, 0.04, 0.05), 1.0, "right"),
            (["chest"], 0.06, (0.6, 0.42, 0.1), 1.0, "strap"),
            (["belly"], 0.065, (0.6, 0.42, 0.1), 1.0, "belt"),
            (["chest", "belly", "hips", "upperarm", "lowerarm", "thigh", "calf"], 0.012, (0.1, 0.03, 0.22), 0.0, "left"),
        ],
        extras=["pauldrons", "helm", "gauntlets", "boots", "cape", "shards", "crown"], pauldron=((0.05, 0.045, 0.055), 0.14, True),
        boot=(0.04, 0.035, 0.045), gauntlet=(0.5, 0.36, 0.1), crest=(0.5, 0.36, 0.1), cape=(0.07, 0.03, 0.12), cape_len=1.1,
        shard=(0.22, 0.07, 0.42), crownc=(0.8, 0.58, 0.15), hold="2H_Melee_Idle",
        weapons={"2H_Sword": ("hand_r", (1.25, 1.25, 1.35))},
    ),
    "boss_grave_warden": dict(
        size=1.15,
        skin={"*": (0.2, 0.25, 0.22), "head": (0.12, 0.15, 0.13), "neck": (0.12, 0.15, 0.13), "hand": (0.1, 0.12, 0.1)},
        bulk={"spine_01": 1.15, "spine_02": 1.25, "upperarm_l": 1.2, "upperarm_r": 1.2, "thigh_l": 1.15, "thigh_r": 1.15},
        shells=[
            (["neck"], 0.03, (0.2, 0.26, 0.23), 1.0, None),
            (["chest", "belly"], 0.04, (0.26, 0.33, 0.29), 1.0, None),
            (["hips"], 0.034, (0.17, 0.22, 0.19), 1.0, None),
            (["belly"], 0.06, LEATHER_D, 0.0, "belt"),
            (["upperarm", "thigh"], 0.032, (0.17, 0.22, 0.19), 1.0, None),
            (["lowerarm", "calf"], 0.036, (0.26, 0.33, 0.29), 1.0, None),
        ],
        extras=["pauldrons", "helm", "gauntlets", "boots", "knees", "skirt", "keyring", "lantern_pole"],
        pauldron=((0.3, 0.38, 0.33), 0.15, False), boot=(0.15, 0.19, 0.16), gauntlet=(0.17, 0.22, 0.19), crest=(0.5, 0.36, 0.1),
        skirt=(0.12, 0.15, 0.12), skirt_to=0.2, lantern=(1.0, 0.85, 0.45), hold="2H_Melee_Idle",
        weapons={"2H_Sword": ("hand_r", (1.0, 1.0, 1.1), "spade")},
    ),
    "boss_trial_warden": dict(
        size=1.2,
        skin={"*": (0.75, 0.73, 0.68), "head": (0.7, 0.68, 0.62), "neck": (0.7, 0.68, 0.62), "hand": (0.6, 0.58, 0.5)},
        bulk={"spine_02": 1.2, "upperarm_l": 1.15, "upperarm_r": 1.15},
        shells=[
            (["neck"], 0.03, (0.8, 0.78, 0.72), 0.0, None),
            (["chest", "belly"], 0.04, (0.86, 0.84, 0.78), 0.0, None),
            (["hips"], 0.034, (0.7, 0.68, 0.62), 0.0, None),
            (["chest"], 0.06, GOLD, 1.0, "strap"),
            (["belly"], 0.062, GOLD, 1.0, "belt"),
            (["upperarm", "thigh"], 0.03, (0.72, 0.7, 0.64), 0.0, None),
            (["lowerarm", "calf"], 0.034, (0.86, 0.84, 0.78), 0.0, None),
        ],
        extras=["pauldrons", "helm", "gauntlets", "boots", "knees", "skirt", "cross"],
        pauldron=((0.9, 0.88, 0.82), 0.15, False), boot=(0.7, 0.68, 0.62), gauntlet=(0.8, 0.62, 0.2), crest=(0.8, 0.62, 0.2),
        skirt=(0.88, 0.86, 0.8), skirt_to=0.2,
        weapons={"1H_Sword": ("hand_r", (0.9, 0.9, 1.0), "mace"), "Rectangle_Shield": ("hand_l", (1.0, 1.0, 1.0), "tower")},
    ),
    # ---- the tower's humanoids (field 4) ----
    "bloat": dict(
        skin={"*": (0.22, 0.26, 0.18), "belly": (0.3, 0.33, 0.2), "chest": (0.26, 0.3, 0.2), "head": (0.34, 0.37, 0.27), "hand": (0.2, 0.23, 0.16)},
        bulk={"spine_01": 1.15, "spine_02": 1.4, "neck_01": 0.55, "head": 2.0},
        shells=[
            (["hips", "thigh"], 0.04, (0.1, 0.09, 0.07), 0.0, "kilt"),
            (["calf"], 0.02, (0.16, 0.18, 0.12), 0.0, None),
            (["upperarm", "lowerarm"], 0.035, (0.26, 0.3, 0.2), 0.0, None),
        ],
        extras=["belly_glow"], glow=(1.0, 0.8, 0.08), flesh=(0.3, 0.34, 0.2),
        weapons={},
    ),
    "censor": dict(
        skin={"*": (0.14, 0.045, 0.03), "head": (0.01, 0.007, 0.008), "neck": (0.01, 0.007, 0.008), "hand": (0.4, 0.34, 0.28)},
        shells=[
            (["chest", "belly", "hips", "upperarm", "lowerarm"], 0.035, (0.17, 0.055, 0.035), 0.0, None),
            (["chest", "belly"], 0.05, (0.06, 0.025, 0.02), 0.0, "tabard"),
            (["belly"], 0.058, GOLD, 1.0, "belt"),
            (["thigh", "calf"], 0.03, (0.08, 0.035, 0.03), 0.0, None),
        ],
        extras=["hood", "skirt", "boots", "censer"], hood=(0.17, 0.055, 0.035), skirt=(0.17, 0.055, 0.035), skirt_to=0.1, boot=LEATHER_D,
        pose={"upperarm_r": -50}, weapons={},
    ),
    "guard": dict(
        skin={"*": (0.2, 0.21, 0.24), "head": SKIN, "neck": (0.15, 0.16, 0.18), "hand": LEATHER_D},
        bulk={"spine_02": 1.1},
        shells=[
            (["neck"], 0.030, STEEL_D, 1.0, None),
            (["chest", "belly"], 0.032, (0.3, 0.31, 0.35), 1.0, None),
            (["hips"], 0.03, STEEL_D, 1.0, None),
            (["belly"], 0.058, LEATHER_D, 0.0, "belt"),
            (["upperarm", "thigh"], 0.022, STEEL_D, 1.0, None),
            (["lowerarm", "calf"], 0.026, (0.3, 0.31, 0.35), 1.0, None),
        ],
        extras=["pauldrons", "helm", "gauntlets", "boots"], pauldron=((0.34, 0.35, 0.4), 0.11, False), boot=STEEL_D, gauntlet=STEEL_D,
        crest=(0.3, 0.1, 0.08),
        weapons={"1H_Sword": ("hand_r", (0.42, 0.6, 0.45)), "Rectangle_Shield": ("hand_l", (1.5, 0.9, 0.72))},
    ),
    "swords": dict(
        skin={"*": (0.035, 0.04, 0.1), "head": (0.02, 0.02, 0.05), "hand": (0.03, 0.025, 0.07)},
        shells=[
            (["neck"], 0.030, (0.07, 0.06, 0.14), 1.0, None),
            (["chest", "belly"], 0.032, (0.07, 0.07, 0.17), 1.0, None),
            (["hips"], 0.03, (0.03, 0.03, 0.07), 1.0, None),
            (["upperarm", "thigh"], 0.022, (0.03, 0.03, 0.08), 1.0, None),
            (["lowerarm", "calf"], 0.026, (0.08, 0.06, 0.18), 1.0, None),
            (["belly"], 0.056, (0.3, 0.1, 0.5), 0.0, "belt"),
        ],
        extras=["pauldrons", "helm", "gauntlets", "boots", "backblades"], pauldron=((0.1, 0.08, 0.2), 0.12, True), boot=(0.03, 0.03, 0.07),
        gauntlet=(0.03, 0.03, 0.07), crest=(0.4, 0.15, 0.7), blades=(0.55, 0.57, 0.72),
        weapons={"1H_Sword": ("hand_r", (0.42, 0.6, 0.85)), "1H_Sword_Offhand": ("hand_l", (0.42, 0.6, 0.85))},
    ),
    "coffin": dict(
        skin={"*": (0.1, 0.09, 0.08), "head": (0.1, 0.09, 0.08), "hand": (0.3, 0.27, 0.22)},
        bulk={"upperarm_l": 1.3, "upperarm_r": 1.3, "thigh_l": 1.3, "thigh_r": 1.3},
        shells=[
            (["upperarm", "lowerarm"], 0.06, (0.24, 0.2, 0.16), 0.0, None),
            (["thigh", "calf"], 0.06, (0.07, 0.06, 0.05), 0.0, None),
            (["hand"], 0.03, (0.3, 0.27, 0.22), 0.0, None),
        ],
        extras=["coffin"], coffin=((0.1, 0.05, 0.025), (0.85, 0.8, 0.66)),
        armout={"upperarm_l": [("Y", -35), ("X", 80)], "upperarm_r": [("Y", 35), ("X", 80)], "lowerarm_l": [], "lowerarm_r": [], "hand_l": [], "hand_r": []},
        weapons={},
    ),
    # ---- night creatures (their parts are in night_extras.py) ----
    "werewolf": dict(
        skin={"*": (0.11, 0.095, 0.085), "belly": (0.2, 0.17, 0.14), "hand": (0.05, 0.045, 0.045), "foot": (0.05, 0.045, 0.045)},
        bulk={"spine_02": 1.3},
        shells=[(["hips", "thigh"], 0.025, (0.1, 0.07, 0.05), 0.0, "kilt")],
        extras=["wolfhead", "mane", "wolftail", "tufts", "claws"], fur=(0.11, 0.095, 0.085), fur_dark=(0.05, 0.045, 0.045), fur_pale=(0.2, 0.17, 0.14),
        eye=(1.0, 0.75, 0.1),
        weapons={},
    ),
    "vampire": dict(
        skin={"*": (0.03, 0.03, 0.045), "head": (0.62, 0.62, 0.6), "neck": (0.62, 0.62, 0.6), "hand": (0.62, 0.62, 0.6)},
        shells=[
            (["chest", "belly", "hips", "upperarm", "lowerarm"], 0.025, (0.035, 0.03, 0.05), 0.0, None),
            (["chest", "belly"], 0.04, (0.34, 0.02, 0.04), 0.0, "tabard"),
            (["thigh", "calf"], 0.018, (0.03, 0.03, 0.04), 0.0, None),
        ],
        extras=["hair", "vampface", "boots", "cloak", "collar", "claws"], hair=(0.015, 0.015, 0.02), eye=(1.0, 0.08, 0.06),
        boot=(0.02, 0.02, 0.025), cloak=((0.03, 0.025, 0.04), (0.42, 0.02, 0.04)), collar=((0.03, 0.025, 0.04), (0.42, 0.02, 0.04)), claw=(0.75, 0.73, 0.68),
        weapons={},
    ),
    "ghost": dict(
        skin={"*": (0.27, 0.39, 0.47), "head": (0.02, 0.035, 0.05), "neck": (0.02, 0.035, 0.05)},
        shells=[(["chest", "belly", "hips", "upperarm", "lowerarm"], 0.03, (0.3, 0.43, 0.51), 0.0, None)],
        extras=["ghosthood", "shroud", "sleeves", "ghosttail"], lantern=(0.75, 1.0, 1.0), shroud=(0.3, 0.43, 0.51),
        nolegs=True, glow=0.1,
        weapons={},
    ),
    # ---- the bands (14 Dec 2026): ranged, ambusher, charger, swarmer, summoner, tank; their own parts in band_extras.py ----
    "skeleton_archer": dict(
        skin={"*": (0.6, 0.56, 0.45), "chest": (0.62, 0.58, 0.47), "belly": (0.08, 0.06, 0.05), "head": (0.68, 0.64, 0.52)},
        bulk={"head": 1.22, "spine_01": (0.55, 1, 0.6), "spine_02": (0.88, 1, 0.9), "upperarm_l": (0.72, 1, 0.72), "upperarm_r": (0.72, 1, 0.72),
              "lowerarm_l": (0.72, 1, 0.72), "lowerarm_r": (0.72, 1, 0.72), "thigh_l": (0.72, 1, 0.72), "thigh_r": (0.72, 1, 0.72),
              "calf_l": (0.74, 1, 0.74), "calf_r": (0.74, 1, 0.74)},
        shells=[
            (["hips"], 0.03, (0.24, 0.07, 0.05), 0.0, "kilt"),
            (["belly"], 0.04, LEATHER_D, 0.0, "belt"),
        ],
        extras=["skull", "ribcage", "quiver", "bonejoints", "longbow"],
        aim={"2H_Ranged_Shoot": [("upperarm_l", (0.12, -1.0, -0.02)), ("lowerarm_l", (0.02, -1.0, 0.02)),
                                 ("upperarm_r", (-0.75, 0.3, -0.05)), ("lowerarm_r", (0.7, -0.7, 0.12))]}, ribgap=(0.04, 0.03, 0.03), bonec=(0.72, 0.68, 0.55), bonec2=(0.5, 0.46, 0.36), teeth=(0.8, 0.76, 0.62),
        rib_w=0.95, eye=(1.0, 0.35, 0.12),
        weapons={},
    ),
    "brigand": dict(
        skin={"*": (0.09, 0.08, 0.06), "head": SKIN, "neck": SKIN, "hand": LEATHER_D},
        shells=[
            (["chest", "belly", "hips"], 0.026, (0.2, 0.15, 0.09), 0.0, None),
            (["belly"], 0.044, LEATHER_D, 0.0, "belt"),
            (["upperarm"], 0.018, (0.12, 0.16, 0.08), 0.0, None),
            (["lowerarm"], 0.024, LEATHER_D, 0.0, None),
            (["thigh"], 0.018, (0.1, 0.1, 0.08), 0.0, None),
            (["calf"], 0.028, LEATHER_D, 0.0, None),
        ],
        extras=["hood", "cape", "boots", "quiver", "mask", "buckle"], boot=LEATHER_D, hood=(0.12, 0.16, 0.08), cape=(0.12, 0.16, 0.08), cape_len=0.7,
        mask=(0.05, 0.045, 0.04),
        weapons={"1H_Crossbow": ("hand_r", (0.6, 0.6, 0.6))},
    ),
    "bog_reaver": dict(
        skin={"*": (0.27, 0.32, 0.24), "head": (0.3, 0.35, 0.26)},
        bulk={"spine_02": 1.2},
        shells=[
            (["hips", "thigh"], 0.05, (0.13, 0.12, 0.06), 0.0, "kilt"),
            (["belly"], 0.03, LEATHER_D, 0.0, "belt"),
            (["chest"], 0.028, (0.16, 0.1, 0.05), 0.0, "strap"),
            (["calf"], 0.04, (0.14, 0.13, 0.07), 0.0, None),
        ],
        extras=["hair", "face", "boots", "reeds", "axebelt"], hair=(0.08, 0.12, 0.05), boot=(0.1, 0.09, 0.05), brow=(0.12, 0.15, 0.09), jaw=(0.2, 0.24, 0.17),
        weapons={"1H_Axe": ("hand_r", (0.55, 0.55, 0.6)), "1H_Axe_Offhand": ("hand_l", (0.5, 0.5, 0.55))},
    ),
    "goblin_sapper": dict(
        size=0.7,
        skin={"*": (0.2, 0.3, 0.08), "head": (0.24, 0.36, 0.1)},
        bulk={"head": 1.35, "spine_01": 1.1, "hand_l": 1.25, "hand_r": 1.25},
        shells=[
            (["hips", "thigh"], 0.04, (0.22, 0.13, 0.06), 0.0, "kilt"),
            (["chest", "belly"], 0.03, (0.3, 0.2, 0.1), 0.0, "strap"),
            (["belly"], 0.045, LEATHER_D, 0.0, "belt"),
        ],
        extras=["face", "goggles", "bombs", "boots"], boot=LEATHER_D, brow=(0.1, 0.16, 0.04), jaw=(0.16, 0.26, 0.06),
        weapons={"Throwable": ("hand_r", (1.4, 1.4, 1.4))},
    ),
    "lantern_monk": dict(
        skin={"*": (0.16, 0.12, 0.08), "head": (0.03, 0.025, 0.02), "hand": (0.4, 0.38, 0.34)},
        shells=[
            (["chest", "belly", "hips", "upperarm", "lowerarm"], 0.032, (0.16, 0.12, 0.08), 0.0, None),
            (["thigh", "calf"], 0.05, (0.16, 0.12, 0.08), 0.0, None),
            (["belly"], 0.05, (0.36, 0.3, 0.16), 0.0, "belt"),
        ],
        extras=["hood", "lanterns", "lantern_pole", "skirt", "tatters", "wisps"], hood=(0.16, 0.12, 0.08), lantern=(0.55, 1.0, 0.85),
        skirt=(0.16, 0.12, 0.08), skirt_to=0.0, skirt_w=1.15,
        weapons={},
    ),
    # ---- the second bands (15 Dec 2026): a wraith of bones that throws shards, a plague doctor with poison bolts ----
    "bone_wraith": dict(
        skin={"*": (0.03, 0.028, 0.026), "head": (0.68, 0.64, 0.52), "hand": (0.68, 0.64, 0.52), "neck": (0.5, 0.46, 0.37)},
        bulk={"head": 1.1, "spine_01": (0.7, 1, 0.75), "upperarm_l": (0.55, 1, 0.55), "upperarm_r": (0.55, 1, 0.55),
              "lowerarm_l": (0.55, 1, 0.55), "lowerarm_r": (0.55, 1, 0.55)},
        shells=[(["upperarm", "lowerarm"], 0.03, (0.1, 0.095, 0.09), 0.0, None)],
        extras=["hood", "skull", "ribcage", "skirt", "tatters", "boneorbit"], hood=(0.1, 0.095, 0.09),
        bonec=(0.74, 0.7, 0.57), bonec2=(0.52, 0.48, 0.38), teeth=(0.82, 0.78, 0.64), ribgap=(0.7, 0.66, 0.54), eye=(0.75, 0.95, 1.0),
        skirt=(0.1, 0.095, 0.09), skirt_to=0.0, skirt_w=1.15, skirt_r2=0.5, nolegs=True, float=0.1,
        weapons={},
    ),
    "plague_doctor": dict(
        skin={"*": (0.06, 0.055, 0.05), "head": (0.66, 0.6, 0.47), "neck": (0.06, 0.055, 0.05), "hand": LEATHER_D},
        shells=[
            (["chest", "belly", "hips", "upperarm", "lowerarm"], 0.03, (0.08, 0.075, 0.07), 0.0, None),
            (["thigh", "calf"], 0.05, (0.08, 0.075, 0.07), 0.0, None),
            (["belly"], 0.05, LEATHER_D, 0.0, "belt"),
        ],
        extras=["hat", "beak", "skirt", "boots", "vials"], hat=(0.03, 0.03, 0.03), skirt=(0.08, 0.075, 0.07), skirt_to=0.0, skirt_w=1.12,
        boot=LEATHER_D, beak=(0.66, 0.6, 0.47), lens=(0.45, 0.95, 0.25),
        weapons={"2H_Staff": ("hand_r", (0.3, 0.22, 0.14))},
    ),
    "ash_colossus": dict(
        size=1.32,
        skin={"*": (0.07, 0.055, 0.05), "head": (0.06, 0.05, 0.045)},
        bulk={"spine_02": 1.4, "spine_01": 1.2, "upperarm_l": 1.35, "upperarm_r": 1.35, "lowerarm_l": 1.3, "lowerarm_r": 1.3, "thigh_l": 1.25, "thigh_r": 1.25},
        shells=[
            (["chest", "belly"], 0.04, (0.16, 0.15, 0.15), 1.0, None),
            (["hips"], 0.035, (0.12, 0.11, 0.11), 1.0, None),
            (["belly"], 0.06, (0.3, 0.12, 0.04), 0.0, "belt"),
            (["lowerarm", "calf"], 0.03, (0.16, 0.15, 0.15), 1.0, None),
        ],
        extras=["pauldrons", "helm", "boots", "embers"], pauldron=((0.2, 0.18, 0.18), 0.14, True), boot=(0.1, 0.09, 0.09),
        crest=(0.1, 0.09, 0.09), ember=(1.0, 0.45, 0.08),
        weapons={"2H_Axe": ("hand_r", (0.62, 0.62, 0.7))},
    ),
    "orc": dict(
        skin={"*": (0.1, 0.2, 0.06), "head": (0.13, 0.25, 0.07)},
        bulk={"spine_02": 1.3, "head": 1.0},
        shells=[
            (["hips", "thigh"], 0.055, (0.1, 0.055, 0.03), 0.0, "kilt"),
            (["belly"], 0.030, LEATHER_D, 0.0, "belt"),
            (["calf"], 0.045, LEATHER_D, 0.0, None),
            (["lowerarm"], 0.034, STEEL_D, 1.0, None),
            (["chest"], 0.028, LEATHER, 0.0, "strap"),
        ],
        extras=["pauldrons", "face", "tusks", "knees", "boots"],
        boot=LEATHER_D,
        pauldron=(STEEL, 0.135, True),
        weapons={"2H_Axe": ("hand_r", (0.5, 0.5, 0.58))},
    ),
}
kit = KITS[kit_name]
_own = KITS[kit_name]                             # her class's own robe sets her stride in every gear layer (moving_extras.py ROBE)
ROBE_STRIDE = ("skirt" in _own["extras"] and _own.get("skirt_to", 1.0) <= 0.35 and not _own.get("nolegs") and not _own.get("choir"))
if E("SET"):                                      # an armour set (gear_sets.py) in place of the kit's own dress; its poses and weapons kept
    import gear_sets  # noqa: E402
    _set = gear_sets.sets(globals())[E("SET")]
    kit = dict(kit, **{k_: v_ for k_, v_ in _set.items() if k_ not in ("head", "hides")})
    kit["extras"] = list(_set["extras"]) + list(_set["head"])
if E("NOHOLD"):
    kit = dict(kit, hold=None)


def material(name, col, metallic=0.0, rough=0.55):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Metallic"].default_value = metallic * 0.6      # full metal goes black without an environment to reflect
    b.inputs["Roughness"].default_value = 0.42 if metallic else rough
    return m


def dominant_regions(ob):
    """per vertex: the region its heaviest bone weight belongs to."""
    of = {}
    for reg, names in REGION.items():
        for n in names:
            if n in ob.vertex_groups:
                of[ob.vertex_groups[n].index] = reg
    out = []
    for v in ob.data.vertices:
        best, bw = "chest", 0.0
        for g in v.groups:
            if g.weight > bw and g.group in of:
                best, bw = of[g.group], g.weight
        out.append(best)
    return out


def face_filter(kind, ob, poly, lo_hi):
    c = poly.center
    if kind == "right":         # the figure's right half only (the left is x > 0)
        return c.x < 0.01
    if kind == "left":
        return c.x > -0.01
    if kind == "tabard":        # a strip down the middle of the front and the back
        return abs(c.x) < 0.105 * lo_hi["w"]
    if kind == "kilt":          # hips and the top half of the thighs
        return c.z > lo_hi["knee"] + 0.45 * (lo_hi["hip"] - lo_hi["knee"])
    if kind == "belt":
        return c.z < lo_hi["hip"] + 0.11
    if kind == "strap":         # one diagonal band over the chest
        d = (c.x * 0.75 + (c.z - lo_hi["chest"]) * 0.66)
        return abs(d) < 0.06
    return True


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=body_glb)
dst = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
body = [o for o in bpy.data.objects if o.type == "MESH" and o.parent is dst][0]
bpy.ops.import_scene.gltf(filepath=anim_glb)
src = [o for o in bpy.data.objects if o.type == "ARMATURE" and o is not dst][0]
weap = {}
for o in list(bpy.data.objects):
    if o.type != "MESH" or o is body:
        continue
    if o.name in kit["weapons"]:
        weap[o.name] = o
    else:
        bpy.data.objects.remove(o)
vl = bpy.context.view_layer
vl.update()

# ---- colour the body by region
regs = dominant_regions(body)
mats = {}
body.data.materials.clear()
for reg in REGION:
    col = kit["skin"].get(reg, kit["skin"]["*"])
    key = tuple(col)
    if key not in mats:
        mats[key] = len(body.data.materials)
        body.data.materials.append(material("skin%d" % len(mats), col, 0.0, 0.7))
for p in body.data.polygons:
    votes = [regs[i] for i in p.vertices]
    reg = max(set(votes), key=votes.count)
    p.material_index = mats[tuple(kit["skin"].get(reg, kit["skin"]["*"]))]
    p.use_smooth = True

bw = lambda n: (dst.matrix_world @ dst.data.bones[n].matrix_local).translation  # noqa: E731
marks = {"knee": bw("calf_l").z, "hip": bw("thigh_l").z, "chest": bw("spine_03").z, "w": body.dimensions.z / 1.79}

# ---- armour shells
for n, (regions, thick, col, metal, filt) in enumerate(kit["shells"]):
    sh = body.copy()
    sh.data = body.data.copy()
    sh.name = "shell%d" % n
    bpy.context.scene.collection.objects.link(sh)
    keep = []
    for p in sh.data.polygons:
        votes = [regs[i] for i in p.vertices]
        reg = max(set(votes), key=votes.count)
        keep.append(reg in regions and face_filter(filt, sh, p, marks))
    bm = bmesh.new()
    bm.from_mesh(sh.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f, k in zip(bm.faces, keep) if not k], context="FACES")
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * thick
    for _ in range(3):                           # pushed-out creases cross each other; relax them
        bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(sh.data)
    bm.free()
    sh.data.materials.clear()
    sh.data.materials.append(material("shell%d" % n, col, metal))
    so = sh.modifiers.new("rim", "SOLIDIFY")
    so.thickness = thick
    so.offset = -1


def hang(ob, bone, world):
    """parent ob to a bone of the body's rig so that it sits at `world` in the rest pose."""
    ob.parent = dst
    ob.parent_type = "BONE"
    ob.parent_bone = bone
    vl.update()
    ob.matrix_world = world


def prim(kind, name, col, metal=0.0, **kw):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    if kind == "sphere":
        bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=1.0)
    elif kind == "cone":
        bmesh.ops.create_cone(bm, cap_ends=True, segments=10, radius1=1.0, radius2=kw.get("r2", 0.0), depth=2.0)
    elif kind == "cube":
        bmesh.ops.create_cube(bm, size=2.0)
    elif kind == "grid":
        bmesh.ops.create_grid(bm, x_segments=4, y_segments=8, size=1.0)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = False
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(material(name, col, metal))
    return ob


def trs(loc, rot=(0, 0, 0), scale=(1, 1, 1)):
    from mathutils import Euler
    return Matrix.Translation(loc) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4() @ Matrix.Diagonal((*scale, 1))


S = marks["w"] * kit.get("size", 1.0)           # the body's size against a 1.79 m human (a giant: kit size)
ex = list(kit["extras"])
if PARTS:                                         # her hair, beard and cloak are her look's: tiles the game lays on (look_parts.py)
    ex = [e for e in ex if e not in ("hair", "cape")]
if RACE == "orc" and kit_name != "orc":           # an orc in any class kit: bald, its face and tusks when the head shows
    ex = [e for e in ex if e != "hair"] + ([] if "helm" in ex and not PARTS else ["face", "tusks"])
    kit = dict(kit, bulk=dict(kit.get("bulk", {}), spine_02=1.3))
if RACE == "elf" and "helm" not in ex and not PARTS:   # elves go bare-headed with long pale hair, so the race reads at 56 px
    ex = [e for e in ex if e != "hood"] + ([] if "hair" in ex else ["hair"])
    kit = dict(kit, hair=(0.75, 0.66, 0.38))
if "pauldrons" in ex:
    col, r, spikes = kit["pauldron"]
    for s, sg in (("l", 1), ("r", -1)):
        p = bw("upperarm_" + s)
        o = prim("sphere", "pauldron_" + s, col, 1.0)
        hang(o, "clavicle_" + s, trs(p + Vector((sg * 0.035 * S, 0, 0.035 * S)), (0, sg * -20, 0), (r * 1.2 * S, r * 1.15 * S, r * 0.85 * S)))
        if spikes:
            for k, (dx, dy) in enumerate(((0.0, 0.0), (0.05, 0.07), (0.05, -0.07))):
                c = prim("cone", "spike_%s%d" % (s, k), BONE)
                hang(c, "clavicle_" + s, trs(p + Vector((sg * (0.05 + dx) * S, dy * S, (0.17 - dx) * S)), (0, sg * 28, 0), (0.04 * S, 0.04 * S, 0.14 * S)))
if "knees" in ex:
    for s in "lr":
        p = bw("calf_" + s)
        o = prim("sphere", "knee_" + s, kit["pauldron"][0], 1.0)
        hang(o, "calf_" + s, trs(p + Vector((0, -0.055 * S, 0.0)), (0, 0, 0), (0.062 * S, 0.05 * S, 0.075 * S)))
head_top = max((body.matrix_world @ v.co).z for v in body.data.vertices)
hp = bw("head")


def bbox(regions, side=None):
    """world bounding box (min, max) of the body's vertices in these regions, optionally one side (l: x > 0)."""
    pts = [body.matrix_world @ v.co for v, r in zip(body.data.vertices, regs) if r in regions]
    if side:
        pts = [p for p in pts if (p.x > 0) == (side == "l")]
    return (Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))),
            Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts))))


def blob(kind, name, bone, regions, side, col, metal, grow=1.12, **kw):
    lo, hi = bbox(regions, side)
    o = prim(kind, name, col, metal, **kw)
    hang(o, bone, trs((lo + hi) / 2, (0, 0, 0), tuple((hi - lo) * grow / 2)))
    return o


if "helm" in ex:                                 # a great helm: a barrel over the head, a dark eye slit, a crest
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("cone", "helm", STEEL, 1.0, r2=0.86)
    hang(o, "head", trs(c + Vector((0, 0, 0.01 * S)), (0, 0, 0), (half.x * 1.22, half.y * 1.12, half.z * 1.1)))
    o = prim("cube", "visor", (0.015, 0.015, 0.02))
    hang(o, "head", trs(Vector((0, lo.y - half.y * 0.1, c.z + half.z * 0.12)), (0, 0, 0), (half.x * 0.95, half.y * 0.2, 0.011 * S)))
    o = prim("cube", "crest", kit.get("crest", CRIMSON))
    hang(o, "head", trs(Vector((0, c.y + 0.02 * S, hi.z + 0.04 * S)), (-10, 0, 0), (0.014 * S, half.y * 0.95, 0.05 * S)))
if "kettle" in ex:                               # a kettle hat: a shallow steel bowl with a wide brim, the face open under it
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("sphere", "kettle_bowl", STEEL, 1.0)
    hang(o, "head", trs(Vector((c.x, c.y + half.y * 0.05, hi.z - half.z * 0.42)), (-6, 0, 0), (half.x * 1.2, half.y * 1.14, half.z * 0.72)))
    o = prim("cone", "kettle_brim", STEEL_L, 1.0, r2=0.82)
    hang(o, "head", trs(Vector((c.x, c.y + half.y * 0.05, hi.z - half.z * 0.5)), (-6, 0, 0), (half.x * 2.05, half.y * 1.85, half.z * 0.09)))
if "gauntlets" in ex:
    for s_ in "lr":
        blob("sphere", "gauntlet_" + s_, "hand_" + s_, ["hand"], s_, kit["gauntlet"], 1.0, grow=1.0)
if "boots" in ex and RACE == "halfling":           # a halfling goes barefoot: her big feet in her skin, a tuft of hair on each
    for s_ in "lr":
        blob("sphere", "foot_bare_" + s_, "foot_" + s_, ["foot"], s_, SKIN, 0.0, grow=1.16)
        flo, fhi = bbox(["foot"], s_)
        o = prim("sphere", "hair_foot_" + s_, (0.12, 0.07, 0.04))
        hang(o, "foot_" + s_, trs(Vector(((flo.x + fhi.x) / 2, flo.y + (fhi.y - flo.y) * 0.42, fhi.z + 0.004 * S)), (0, 0, 0), ((fhi.x - flo.x) * 0.42, (fhi.y - flo.y) * 0.3, (fhi.z - flo.z) * 0.3)))
elif "boots" in ex:
    for s_ in "lr":
        blob("sphere", "boot_" + s_, "foot_" + s_, ["foot"], s_, kit["boot"], 1.0 if kit_name == "knight" else 0.0, grow=1.22)
if "skirt" in ex:                                # the surcoat's skirt: a flared tube from the waist to above the knee
    lo, hi = bbox(["hips", "thigh"])
    top = marks["hip"] + 0.12 * S
    bot = marks["knee"] + 0.14 * S if "skirt_to" not in kit else kit["skirt_to"] * S
    o = prim("cone", "skirt", kit["skirt"], 0.0, r2=kit.get("skirt_r2", 0.72))
    hang(o, "pelvis", trs(Vector((0, (lo.y + hi.y) / 2, (top + bot) / 2)), (0, 0, 0),
                          ((hi.x - lo.x) * 0.62 * kit.get("skirt_w", 1.0), (hi.y - lo.y) * 0.85 * kit.get("skirt_w", 1.0), (top - bot) / 2)))
if "cross" in ex:                                # a gold cross on the chest of the surcoat
    lo, hi = bbox(["chest"])
    cz, fy = marks["chest"] - 0.02 * S, lo.y - 0.035 * S
    for nm, sx, sz in (("cross_v", 0.016, 0.085), ("cross_h", 0.05, 0.016)):
        o = prim("cube", nm, GOLD, 1.0)
        hang(o, "spine_03", trs(Vector((0, fy, cz + (0.015 * S if nm == "cross_h" else 0))), (0, 0, 0), (sx * S, 0.012 * S, sz * S)))
if "buckle" in ex:
    lo, hi = bbox(["belly"])
    o = prim("cube", "buckle", GOLD, 1.0)
    hang(o, "spine_01", trs(Vector((0, lo.y - 0.06 * S, marks["hip"] + 0.075 * S)), (0, 0, 0), (0.03 * S, 0.012 * S, 0.026 * S)))
if "face" in ex:                                 # features that survive at 8 px and read from the side: brow, lit eyes, jaw, ears
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    eye_z = c.z + half.z * 0.1
    o = prim("cube", "brow", kit.get("brow", (0.03, 0.07, 0.02)))
    hang(o, "head", trs(Vector((0, lo.y + half.y * 0.42, eye_z + half.z * 0.2)), (10, 0, 0), (half.x * 1.04, half.y * 0.5, half.z * 0.1)))
    for sg in (1, -1):
        o = prim("sphere", "eye%d" % sg, (1.0, 0.25, 0.05))
        bs = o.data.materials[0].node_tree.nodes["Principled BSDF"]
        bs.inputs["Emission Color"].default_value = (1.0, 0.3, 0.05, 1)
        bs.inputs["Emission Strength"].default_value = 6.0
        hang(o, "head", trs(Vector((sg * half.x * 0.78, lo.y + half.y * 0.5, eye_z)), (0, 0, 0), (half.x * 0.3, half.y * 0.22, half.z * 0.11)))
        e = prim("cone", "ear%d" % sg, kit["skin"].get("head", kit["skin"]["*"]))
        hang(e, "head", trs(Vector((sg * half.x * 1.1, c.y + half.y * 0.25, eye_z + half.z * 0.05)), (-55, sg * 25, 0), (half.x * 0.16, half.y * 0.1, half.z * 0.34)))
    o = prim("cube", "jaw", kit.get("jaw", (0.07, 0.15, 0.04)))
    hang(o, "head", trs(Vector((0, lo.y + half.y * 0.3, c.z - half.z * 0.5)), (0, 0, 0), (half.x * 0.8, half.y * 0.5, half.z * 0.2)))
if "tusks" in ex:
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    for sg in (1, -1):
        o = prim("cone", "tusk%d" % sg, BONE)
        hang(o, "head", trs(Vector((sg * half.x * 0.7, lo.y - half.y * 0.02, c.z - half.z * 0.2)), (-6, 0, 0), (half.x * 0.17, half.x * 0.17, half.z * 0.26)))
if RACE == "elf" and ("helm" not in ex or PARTS):   # long ears swept back and up, past the hood or hair
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    for sg in (1, -1):
        e = prim("cone", "elfear%d" % sg, SKIN)
        hang(e, "head", trs(Vector((sg * half.x * 1.3, c.y + half.y * 0.75, c.z + half.z * 0.45)), (-60, sg * 20, 0), (half.x * 0.22, half.y * 0.16, half.z * 0.8)))
if RACE == "dwarf" and not PARTS:                # a full beard down to the chest (with PARTS it is a face of her look)
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("cone", "beard", (0.36, 0.13, 0.04))
    hang(o, "head", trs(Vector((0, lo.y + half.y * 0.2, c.z - half.z * 1.0)), (180 - 12, 0, 0), (half.x * 0.85, half.y * 0.5, half.z * 0.75)))
if "hair" in ex:                                 # a cap of hair over the top and back of the head
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("sphere", "hair", kit["hair"])
    hang(o, "head", trs(c + Vector((0, half.y * 0.2, half.z * 0.3)), (-18, 0, 0), (half.x * 1.1, half.y * 1.0, half.z * 0.8)))
if "hair" in ex and RACE == "elf":                # the long part, down the back to the shoulder blades
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("cone", "hair_long", kit["hair"], 0.0, r2=0.7)
    hang(o, "head", trs(Vector((0, hi.y - half.y * 0.1, c.z - half.z * 0.9)), (8, 0, 0), (half.x * 0.95, half.y * 0.42, half.z * 1.3)))
if "witchhat" in ex:                             # a wide brim and a tall bent point
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("cone", "hat_brim", kit["hat"], 0.0, r2=1.0)
    hang(o, "head", trs(Vector((c.x, c.y, hi.z - half.z * 0.3)), (-6, 0, 0), (half.x * 2.5, half.y * 2.2, half.z * 0.07)))
    o = prim("cone", "hat_point", kit["hat"])
    hang(o, "head", trs(Vector((c.x, c.y + half.y * 0.25, hi.z + half.z * 0.75)), (-14, 0, 0), (half.x * 1.1, half.y * 1.0, half.z * 1.1)))
if "horns" in ex:                                # goat horns, swept back
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    for sg in (1, -1):
        o = prim("cone", "horn%d" % sg, BONE)
        hang(o, "head", trs(Vector((sg * half.x * 0.85, c.y + half.y * 0.5, hi.z + half.z * 0.45)), (-40, sg * 22, 0), (half.x * 0.24, half.y * 0.2, half.z * 0.75)))
if "noose" in ex:                                # the rope still on him: a ring at the neck and the cut end down the chest
    lo, hi = bbox(["neck"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("cone", "noose_ring", STRAW, 0.0, r2=1.0)
    hang(o, "neck_01", trs(c, (0, 0, 0), (half.x * 1.5, half.y * 1.5, 0.03 * S)))
    o = prim("cone", "noose_end", STRAW, 0.0, r2=1.0)
    hang(o, "spine_03", trs(Vector((c.x + 0.03 * S, lo.y - 0.05 * S, c.z - 0.2 * S)), (8, 0, 0), (0.022 * S, 0.022 * S, 0.2 * S)))
if "sack" in ex:                                 # a sack over the whole head, two dark holes for eyes
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("sphere", "sack", SACK)
    hang(o, "head", trs(c, (0, 0, 0), (half.x * 1.2, half.y * 1.15, half.z * 1.15)))
    for sg in (1, -1):
        o = prim("cube", "sackeye%d" % sg, (0.01, 0.01, 0.01))
        hang(o, "head", trs(Vector((sg * half.x * 0.62, lo.y - half.y * 0.02, c.z + half.z * 0.1)), (0, 0, 0), (half.x * 0.3, half.y * 0.3, half.z * 0.16)))
if "hat" in ex:                                  # a wide brim and a low crown
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("cone", "hat_brim", kit["hat"], 0.0, r2=1.0)
    hang(o, "head", trs(Vector((c.x, c.y, hi.z - half.z * 0.25)), (-6, 0, 0), (half.x * 2.3, half.y * 2.0, half.z * 0.07)))
    o = prim("cone", "hat_crown", kit["hat"], 0.0, r2=0.75)
    hang(o, "head", trs(Vector((c.x, c.y, hi.z + half.z * 0.1)), (-6, 0, 0), (half.x * 1.15, half.y * 1.05, half.z * 0.4)))
if "capirote" in ex:                             # the penitent's tall pointed hood, covering the face, eye holes
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("sphere", "cap_face", kit["capirote"])
    hang(o, "head", trs(c, (0, 0, 0), (half.x * 1.2, half.y * 1.15, half.z * 1.15)))
    o = prim("cone", "cap_cone", kit["capirote"])
    hang(o, "head", trs(Vector((c.x, c.y, hi.z + half.z * 1.0)), (0, 0, 0), (half.x * 1.05, half.y * 1.0, half.z * 1.5)))
    for sg in (1, -1):
        o = prim("cube", "capeye%d" % sg, (0.01, 0.01, 0.01))
        hang(o, "head", trs(Vector((sg * half.x * 0.62, lo.y - half.y * 0.02, c.z + half.z * 0.1)), (0, 0, 0), (half.x * 0.3, half.y * 0.3, half.z * 0.14)))
if "hood" in ex:                                 # a hood: over the top, sides and back, the face left open
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("sphere", "hood", kit["hood"])
    hang(o, "head", trs(c + Vector((0, half.y * 0.42, half.z * 0.14)), (-12, 0, 0), (half.x * 1.3, half.y * 1.12, half.z * 1.18)))
    o = prim("cone", "hood_tip", kit["hood"])
    hang(o, "head", trs(c + Vector((0, half.y * 1.0, half.z * 0.75)), (-125, 0, 0), (half.x * 0.6, half.y * 0.5, half.z * 0.5)))
if "quiver" in ex:
    back_y = max((body.matrix_world @ v.co).y for v, r in zip(body.data.vertices, regs) if r == "chest")
    o = prim("cone", "quiver", LEATHER, 0.0, r2=0.8)
    hang(o, "spine_03", trs(Vector((-0.07 * S, back_y + 0.05 * S, marks["chest"] - 0.02 * S)), (0, 28, 0), (0.05 * S, 0.05 * S, 0.24 * S)))
    o = prim("cone", "arrows", BONE, 0.0, r2=0.9)
    hang(o, "spine_03", trs(Vector((-0.2 * S, back_y + 0.05 * S, marks["chest"] + 0.23 * S)), (0, 28, 0), (0.04 * S, 0.04 * S, 0.05 * S)))
if "halo" in ex:                                # a dull gold disc standing behind the head
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("cone", "halo", kit["halo"], 1.0, r2=1.0)
    hang(o, "head", trs(Vector((0, hi.y + half.y * 0.5, c.z + half.z * 0.5)), (90, 0, 0), (half.x * 1.9, half.x * 1.9, 0.012 * S)))
if "heads" in ex and kit.get("choir"):          # the choir: one bloated body, three pale heads on short thick necks, dark open mouths
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    PIT = (0.012, 0.0, 0.0)
    clo, chi = bbox(["chest"])
    blo, bhi = bbox(["belly"])
    ycm = (clo.y + chi.y) / 2                                # chest mid-depth (y: -front, +back)

    def mass(name, bone, centre, radii, col, rot=(0, 0, 0)):
        o = prim("sphere", name, col)
        hang(o, bone, trs(centre, rot, radii))

    # the bloated, fused body: a belly, a heavy shoulder yoke (long front to back: the necks grow out of its ends), back lumps
    belly = Vector(((blo.x + bhi.x) / 2, (blo.y + bhi.y) / 2 - 0.1 * S, (blo.z + bhi.z) / 2 + 0.01 * S))
    belly_r = (0.27 * S, 0.25 * S, 0.15 * S)
    mass("belly", "spine_01", belly, belly_r, kit["flesh"])
    yoke = Vector((0, ycm - 0.03 * S, clo.z + (chi.z - clo.z) * 0.72))
    yoke_r = (0.25 * S, 0.35 * S, 0.15 * S)
    mass("yoke", "spine_03", yoke, yoke_r, kit["flesh"])
    mass("lump", "spine_03", Vector((-0.1 * S, chi.y + 0.1 * S, clo.z + (chi.z - clo.z) * 0.45)), (0.17 * S, 0.17 * S, 0.17 * S), kit["flesh2"])
    mass("lump2", "spine_03", Vector((0.12 * S, chi.y + 0.14 * S, clo.z + (chi.z - clo.z) * 0.75)), (0.11 * S, 0.12 * S, 0.11 * S), kit["flesh"])
    for i, (bone, cen, rad, f, tilt) in enumerate((("spine_01", belly, belly_r, 1.04, -12), ("spine_01", belly - Vector((0, 0, 0.09 * S)), belly_r, 0.8, 10),
                                                    ("spine_03", yoke, yoke_r, 1.03, 8))):
        o = prim("cone", "seam%d" % i, (0.02, 0.0, 0.0), 0.0, r2=1.0)     # a dark stitched seam ringing a mass where the bodies join
        hang(o, bone, trs(cen, (tilt, 0, 0), (rad[0] * f, rad[1] * f, 0.011 * S)))

    def sing(name, bone, at, rot, size, tint, neck=False):
        """a pale head (an ellipsoid of `size`) at `at`, turned by `rot`, with a big dark open mouth and two eye pits on its face."""
        base = trs(at, rot)
        o = prim("sphere", name, tint)
        hang(o, bone, base @ Matrix.Diagonal((*size, 1)))
        hx, hy, hz = size
        o = prim("sphere", name + "_mouth", PIT)
        hang(o, bone, base @ trs(Vector((0, -hy * 0.86, -hz * 0.3)), (0, 0, 0), (hx * 0.72, hy * 0.28, hz * 0.62)))
        for sg in (1, -1):
            o = prim("sphere", "%s_eye%d" % (name, sg), PIT)
            hang(o, bone, base @ trs(Vector((sg * hx * 0.5, -hy * 0.84, hz * 0.5)), (0, 0, 0), (hx * 0.22, hy * 0.22, hz * 0.17)))
        if neck:                                   # a short, thick stump between the shoulder mass and the head
            o = prim("cone", name + "_neck", kit["flesh2"], 0.0, r2=0.85)
            hang(o, bone, trs(at + Vector((0, 0, -hz * 0.95)), (0, rot[1], 0), (hx * 0.72, hx * 0.72, hz * 0.62)))

    sing("head0", "head", c + Vector((0, half.y * 0.04, half.z * 0.1)), (-16, 0, 30), (half.x * 1.12, half.y * 1.05, half.z * 1.08), kit["heads"])
    for sg in (1, -1):
        # the camera looks from +x and a little forward, so heads spread along x alone would stack in depth: the near one
        # (x+) sits forward and the far one (x-) back on the long shoulder yoke, so the three clear each other on the screen
        px, py = sg * 0.1 * S, yoke.y - sg * 0.31 * S
        k = 1 - (px / yoke_r[0]) ** 2 - ((py - yoke.y) / yoke_r[1]) ** 2
        top = yoke.z + yoke_r[2] * math.sqrt(max(k, 0.0))      # the yoke's surface under the head
        hz_ = half.z * 1.05
        at = Vector((px, py, top + hz_ * 0.55 + hz_ * 0.95 + (0.04 * S if sg < 0 else -0.01 * S)))
        sing("head%d" % sg, "spine_03", at, (-20, sg * 18, 30), (half.x * 1.05, half.y * 1.05, hz_), (kit["heads"][0] + sg * 0.03, kit["heads"][1], kit["heads"][2]), True)
elif "heads" in ex:                               # the old choir: two more heads on the shoulders, mouths open
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    for sg in (1, -1):
        o = prim("sphere", "head%d" % sg, kit["heads"])
        at = Vector((sg * half.x * 2.3, c.y + half.y * 0.1, lo.z - half.z * 0.1))
        hang(o, "spine_03", trs(at, (0, 0, 0), (half.x * 0.8, half.y * 0.85, half.z * 0.85)))
        o = prim("sphere", "mouth%d" % sg, (0.03, 0.0, 0.0))
        hang(o, "spine_03", trs(at + Vector((0, -half.y * 0.75, -half.z * 0.25)), (0, 0, 0), (half.x * 0.32, half.y * 0.2, half.z * 0.36)))

def seg(name, bone, p0, p1, r0, r1, col, metal=0.0, kind="cone"):
    """a tapering rod from world point p0 (radius r0) to p1 (radius r1), hung on a bone: curved things are chains of these."""
    d = p1 - p0
    o = prim(kind, name, col, metal, r2=r1 / r0)
    hang(o, bone, Matrix.Translation((p0 + p1) / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4() @ Matrix.Diagonal((r0, r0, d.length / 2, 1)))
    return o


def lit(name, bone, col, loc, size, strength=7.0):
    """a glowing bead: an emissive sphere."""
    o = prim("sphere", name, col)
    bs = o.data.materials[0].node_tree.nodes["Principled BSDF"]
    bs.inputs["Emission Color"].default_value = (*col, 1)
    bs.inputs["Emission Strength"].default_value = strength
    hang(o, bone, trs(loc, (0, 0, 0), size))


def glow(o, col, strength=6.0):
    """make a prim's material emit."""
    bs = o.data.materials[0].node_tree.nodes["Principled BSDF"]
    bs.inputs["Emission Color"].default_value = (*col, 1)
    bs.inputs["Emission Strength"].default_value = strength


if any(e_.startswith("gear_") for e_ in ex):     # class gear: shapes that read at 56 px (see the class blocks below)
    hlo, hhi = bbox(["head"])
    hc, hhalf = (hlo + hhi) / 2, (hhi - hlo) / 2
    clo, chi = bbox(["chest"])
    cfy = clo.y - 0.035 * S                       # the front of the chest plate (y: -front, +back)
    cback = chi.y
    cmid = (clo + chi) / 2
    cam_n = Vector((math.sin(math.radians(70)), -math.cos(math.radians(70)), 0))   # the camera's side (YAW -70), for discs that must face it
if "gear_knight" in ex:                          # iron spiked pauldrons, a bone sigil on the oxblood tabard, a plumed great helm
    for s_, sg in (("l", 1), ("r", -1)):
        p = bw("upperarm_" + s_)
        o = prim("cone", "pauld_rim_" + s_, STEEL_D, 1.0, r2=1.0)
        hang(o, "clavicle_" + s_, trs(p + Vector((sg * 0.05 * S, 0, 0.01 * S)), (0, sg * -20, 0), (0.14 * S, 0.13 * S, 0.012 * S)))
        o = prim("cone", "pauld_spike_" + s_, STEEL_L, 1.0)
        hang(o, "clavicle_" + s_, trs(p + Vector((sg * 0.07 * S, 0, 0.16 * S)), (0, sg * 24, 0), (0.035 * S, 0.035 * S, 0.11 * S)))
    o = prim("cube", "sigil", BONE)
    hang(o, "spine_03", trs(Vector((0, cfy - 0.004 * S, marks["chest"] - 0.01 * S)), (0, 45, 0), (0.05 * S, 0.01 * S, 0.05 * S)))
    o = prim("cube", "sigil_bar", OXBLOOD)
    hang(o, "spine_03", trs(Vector((0, cfy - 0.014 * S, marks["chest"] - 0.01 * S)), (0, 0, 0), (0.011 * S, 0.006 * S, 0.075 * S)))
    o = prim("cone", "plume", OXBLOOD, 0.0, r2=0.3)  # a horsehair plume swept back from the crest
    hang(o, "head", trs(Vector((0, hc.y + hhalf.y * 0.9, hhi.z + 0.02 * S)), (-115, 0, 0), (0.035 * S, 0.035 * S, 0.1 * S)))
    o = prim("cube", "visor_bar", (0.015, 0.015, 0.02))
    hang(o, "head", trs(Vector((0, hlo.y - hhalf.y * 0.1, hc.z - hhalf.z * 0.1)), (0, 0, 0), (0.011 * S, hhalf.y * 0.2, hhalf.z * 0.45)))
if "gear_paladin" in ex:                         # a halo-like gold rune disc behind the head, gold-edged white plate, a gold gorget
    dc = hc - cam_n * (hhalf.x * 0.9) + Vector((0, 0, hhalf.z * 0.35))
    o = prim("cone", "halo_disc", GOLD, 1.0, r2=1.0)
    hang(o, "head", trs(dc, (0, 90, -20), (hhalf.z * 1.75, hhalf.z * 1.75, 0.012 * S)))
    o = prim("cone", "halo_core", (0.1, 0.07, 0.03), 0.0, r2=1.0)
    hang(o, "head", trs(dc + cam_n * 0.012 * S, (0, 90, -20), (hhalf.z * 1.3, hhalf.z * 1.3, 0.012 * S)))
    side = Vector((cam_n.y * -1, cam_n.x, 0))     # across the disc, horizontal
    for k in range(8):                            # runes: gold lit beads round the rim
        a_ = math.pi * k / 4
        at = dc + cam_n * 0.02 * S + (side * math.cos(a_) + Vector((0, 0, 1)) * math.sin(a_)) * hhalf.z * 1.55
        lit("rune%d" % k, "head", (1.0, 0.75, 0.25), at, (0.012 * S,) * 3, 5.0)
    o = prim("cone", "gorget", GOLD, 1.0, r2=0.8)
    hang(o, "spine_03", trs(Vector((0, cmid.y, chi.z - 0.005 * S)), (0, 0, 0), ((chi.x - clo.x) * 0.5, (chi.y - clo.y) * 0.62, 0.03 * S)))
    for s_, sg in (("l", 1), ("r", -1)):          # a gold edge ring under each pauldron
        p = bw("upperarm_" + s_)
        o = prim("cone", "pauld_edge_" + s_, TGOLD, 1.0, r2=1.0)
        hang(o, "clavicle_" + s_, trs(p + Vector((sg * 0.05 * S, 0, 0.0)), (0, sg * -20, 0), (0.15 * S, 0.14 * S, 0.012 * S)))
if "gear_mage" in ex:                             # glowing violet rune trim on the robe and a shoulder mantle
    o = prim("cone", "mantle", (0.12, 0.05, 0.22), 0.0, r2=0.5)
    hang(o, "spine_03", trs(Vector((0, cmid.y, chi.z - 0.03 * S)), (0, 0, 0), ((chi.x - clo.x) * 0.8, (chi.y - clo.y) * 0.85, 0.07 * S)))
    glo, ghi = bbox(["hips", "thigh"])
    hem = kit["skirt_to"] * S
    o = prim("cone", "hem_rune", (0.5, 0.25, 1.0), 0.0, r2=1.0)
    glow(o, (0.5, 0.25, 1.0), 5.0)
    hang(o, "pelvis", trs(Vector((0, (glo.y + ghi.y) / 2, hem + 0.01 * S)), (0, 0, 0), ((ghi.x - glo.x) * 0.64, (ghi.y - glo.y) * 0.88, 0.014 * S)))
    for nm, sx, sz, dz in (("rune_v", 0.012, 0.11, -0.12), ("rune_h", 0.05, 0.012, -0.075)):
        o = prim("cube", nm, (0.5, 0.25, 1.0))
        glow(o, (0.5, 0.25, 1.0), 6.0)
        hang(o, "spine_03", trs(Vector((0, cfy - 0.01 * S, marks["chest"] + dz * S)), (0, 0, 0), (sx * S, 0.008 * S, sz * S)))
    for s_ in "lr":                               # glowing cuffs
        lw = bw("lowerarm_" + s_)
        o = prim("cone", "cuff_" + s_, (0.5, 0.25, 1.0), 0.0, r2=1.0)
        glow(o, (0.5, 0.25, 1.0), 5.0)
        hang(o, "lowerarm_" + s_, trs(lw + (bw("hand_" + s_) - lw) * 0.7, (0, 0, 0), (0.05 * S, 0.05 * S, 0.012 * S)))
if "gear_priest" in ex:                          # oxblood mantle edged in gold, a bone rosary with a skull bead, a gold collar
    o = prim("cone", "mantle", OXBLOOD, 0.0, r2=0.55)
    hang(o, "spine_03", trs(Vector((0, cmid.y, chi.z - 0.03 * S)), (0, 0, 0), ((chi.x - clo.x) * 0.82, (chi.y - clo.y) * 0.88, 0.07 * S)))
    o = prim("cone", "mantle_edge", TGOLD, 1.0, r2=1.0)
    hang(o, "spine_03", trs(Vector((0, cmid.y, chi.z - 0.1 * S)), (0, 0, 0), ((chi.x - clo.x) * 0.83, (chi.y - clo.y) * 0.89, 0.01 * S)))
    for k in range(9):                            # a U of bone beads from the collar down the chest
        t_ = k / 8
        o = prim("sphere", "bead%d" % k, BONE)
        hang(o, "spine_03", trs(Vector((math.cos(math.pi * t_) * 0.07 * S, cfy - 0.012 * S, chi.z - 0.04 * S - math.sin(math.pi * t_) * 0.15 * S)), (0, 0, 0), (0.014 * S,) * 3))
    o = prim("sphere", "skull_bead", BONE)
    hang(o, "spine_03", trs(Vector((0, cfy - 0.02 * S, chi.z - 0.215 * S)), (0, 0, 0), (0.026 * S, 0.02 * S, 0.03 * S)))
    for sg in (1, -1):
        o = prim("sphere", "skull_eye%d" % sg, (0.02, 0.01, 0.01))
        hang(o, "spine_03", trs(Vector((sg * 0.009 * S, cfy - 0.037 * S, chi.z - 0.212 * S)), (0, 0, 0), (0.007 * S,) * 3))
if "gear_archer" in ex:                          # a cross-body bandolier, an arm guard, a fan of fletched arrows over the shoulder
    o = prim("cube", "bandolier", LEATHER_D)
    hang(o, "spine_03", trs(Vector((0, cfy + 0.005 * S, marks["chest"] + 0.0 * S)), (0, -40, 0), (0.03 * S, 0.012 * S, 0.19 * S)))
    for sg in (1, -1):
        o = prim("cube", "bandolier_stud%d" % sg, BONE, 1.0)
        hang(o, "spine_03", trs(Vector((sg * 0.03 * S, cfy - 0.004 * S, marks["chest"] + sg * 0.035 * S)), (0, -40, 0), (0.014 * S, 0.008 * S, 0.014 * S)))
    o = prim("cube", "bracer", LEATHER)
    lw = bw("lowerarm_l")
    hang(o, "lowerarm_l", trs(lw + (bw("hand_l") - lw) * 0.55, (0, 0, 0), (0.04 * S, 0.04 * S, 0.07 * S)))
    for k, rz in enumerate((-18, 0, 18)):         # arrow shafts splayed above the quiver, red fletching
        base = Vector((-0.07 * S + rz * 0.0035 * S, cback + 0.05 * S, marks["chest"] + 0.3 * S))
        o = prim("cone", "arrow%d" % k, BONE, 0.0, r2=0.8)
        hang(o, "spine_03", trs(base, (0, 28 + rz, 0), (0.01 * S, 0.01 * S, 0.13 * S)))
        o = prim("sphere", "fletch%d" % k, OXBLOOD)
        hang(o, "spine_03", trs(base + Vector((-0.045 * S - rz * 0.0015 * S, 0, 0.06 * S)), (0, 28 + rz, 0), (0.018 * S, 0.012 * S, 0.035 * S)))
if "gear_halberdier" in ex:                      # a mail collar over the shoulders, quilting on the jack, a sash across the chest in her second colour
    o = prim("cone", "mailcollar", MAIL, 0.2, r2=0.5)
    hang(o, "spine_03", trs(Vector((0, cmid.y, chi.z - 0.03 * S)), (0, 0, 0), ((chi.x - clo.x) * 0.6, (chi.y - clo.y) * 0.8, 0.05 * S)))
    for k, dz in enumerate((0.07, -0.05)):       # quilting ridges round the torso
        o = prim("cone", "jack%d" % k, (0.14, 0.02, 0.025), 0.0, r2=1.0)
        hang(o, "spine_03", trs(Vector((cmid.x, cmid.y, marks["chest"] + dz * S)), (0, 0, 0), ((chi.x - clo.x) * 0.57, (chi.y - clo.y) * 0.6, 0.012 * S)))
    o = prim("cube", "sash", (0.5, 0.42, 0.2))
    hang(o, "spine_03", trs(Vector((0, cfy + 0.004 * S, marks["chest"] - 0.02 * S)), (0, 38, 0), (0.034 * S, 0.014 * S, 0.2 * S)))
if "gear_novice" in ex:                          # patched, quilted gambeson: rope belt, oxblood and bone patches, one leather pauldron, a bedroll
    for k, dz in enumerate((0.1, 0.0, -0.1)):    # quilting ridges round the torso
        o = prim("cone", "quilt%d" % k, (0.2, 0.17, 0.1), 0.0, r2=1.0)
        hang(o, "spine_03", trs(Vector((cmid.x, cmid.y, marks["chest"] + dz * S)), (0, 0, 0), ((chi.x - clo.x) * 0.56, (chi.y - clo.y) * 0.58, 0.012 * S)))
    o = prim("cube", "patch_chest", OXBLOOD)
    hang(o, "spine_03", trs(Vector((0.07 * S, cfy + 0.012 * S, marks["chest"] + 0.03 * S)), (0, 0, 8), (0.05 * S, 0.008 * S, 0.055 * S)))
    o = prim("cube", "patch_belly", BONE)
    hang(o, "spine_01", trs(Vector((-0.06 * S, cfy + 0.03 * S, marks["hip"] + 0.15 * S)), (0, 0, -6), (0.04 * S, 0.008 * S, 0.04 * S)))
    o = prim("cube", "patch_thigh", (0.3, 0.12, 0.06))
    tp = bw("thigh_r")
    hang(o, "thigh_r", trs(tp + Vector((0, -0.06 * S, -0.18 * S)), (0, 0, 0), (0.05 * S, 0.012 * S, 0.055 * S)))
    o = prim("cone", "rope_belt", SACK, 0.0, r2=1.0)
    hang(o, "spine_01", trs(Vector((cmid.x, cmid.y, marks["hip"] + 0.1 * S)), (0, 0, 0), ((chi.x - clo.x) * 0.58, (chi.y - clo.y) * 0.62, 0.016 * S)))
    p = bw("upperarm_l")
    o = prim("sphere", "pauldron_one", LEATHER)
    hang(o, "clavicle_l", trs(p + Vector((0.035 * S, 0, 0.05 * S)), (0, -20, 0), (0.1 * S, 0.09 * S, 0.06 * S)))
    o = prim("cone", "bedroll", SACK, 0.0, r2=1.0)   # slung across the back, one end over each shoulder
    hang(o, "spine_03", trs(Vector((0, cback + 0.07 * S, marks["chest"] + 0.1 * S)), (0, 62, 0), (0.05 * S, 0.05 * S, 0.22 * S)))
    o = prim("cone", "bedroll_strap", LEATHER_D, 0.0, r2=1.0)
    hang(o, "spine_03", trs(Vector((0.02 * S, cback + 0.07 * S, marks["chest"] + 0.1 * S)), (0, 62, 0), (0.054 * S, 0.054 * S, 0.012 * S)))

if "cowl" in ex:                                 # a deep pointed hood that overhangs the face: inside, only darkness
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("sphere", "cowl", kit["hood"])
    hang(o, "head", trs(c + Vector((0, half.y * 0.45, half.z * 0.25)), (-6, 0, 0), (half.x * 1.5, half.y * 1.35, half.z * 1.4)))
    o = prim("cone", "cowl_peak", kit["hood"])                    # the tall point, leaning back
    hang(o, "head", trs(c + Vector((0, half.y * 0.8, half.z * 2.1)), (-14, 0, 0), (half.x * 1.1, half.y * 1.0, half.z * 1.3)))
    o = prim("cone", "cowl_brow", kit["hood"])                    # the hood's lip, jutting out over the face
    hang(o, "head", trs(c + Vector((0, -half.y * 0.95, half.z * 0.72)), (-100, 0, 0), (half.x * 1.25, half.z * 0.7, half.y * 0.9)))
    for sg in (1, -1):                                            # and down the sides, so the face is a tunnel
        o = prim("sphere", "cowl_cheek%d" % sg, kit["hood"])
        hang(o, "head", trs(c + Vector((sg * half.x * 1.05, -half.y * 0.25, -half.z * 0.1)), (0, 0, 0), (half.x * 0.5, half.y * 1.0, half.z * 1.0)))
    o = prim("sphere", "cowl_void", (0.0, 0.0, 0.0))              # the dark inside
    hang(o, "head", trs(c + Vector((0, -half.y * 0.15, -half.z * 0.05)), (0, 0, 0), (half.x * 0.92, half.y * 0.85, half.z * 0.95)))
if "lanterns" in ex:                             # two pale lantern eyes in the dark of the hood
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    for sg in (1, -1):
        lit("lantern%d" % sg, "head", kit["lantern"], Vector((sg * half.x * 0.42, lo.y + half.y * 0.12, c.z - half.z * 0.02)), (half.x * 0.22, half.y * 0.18, half.z * 0.17), 10.0)
if "tatters" in ex:                              # a ragged hem: dark tongues of cloth round the foot of the robe
    lo, hi = bbox(["hips", "thigh"])
    w_ = kit.get("skirt_w", 1.0)
    rx_, ry_ = (hi.x - lo.x) * 0.62 * w_, (hi.y - lo.y) * 0.85 * w_
    cy_ = (lo.y + hi.y) / 2
    zb = kit["skirt_to"] * S
    for k in range(11):
        th = 2 * math.pi * (k + 0.5 * (k % 2)) / 11
        ln_ = (0.2 + 0.1 * ((k * 5) % 3)) * S
        o = prim("cone", "tatter%d" % k, kit["skirt"])
        hang(o, "pelvis", trs(Vector((rx_ * math.cos(th), cy_ + ry_ * math.sin(th), zb + 0.05 * S - ln_ * 0.35)), (180, 0, 0), (0.075 * S, 0.03 * S, ln_ * 0.55)))
if "beltbones" in ex:                            # a few small skulls and bones hung from the belt on short cords
    lo, hi = bbox(["belly"])
    bz = marks["hip"] + 0.07 * S
    for k, (sx, yo, ln_, skull) in enumerate(((1, -0.02, 0.2, True), (-1, 0.0, 0.26, True), (1, 0.1, 0.18, False), (-1, -0.1, 0.18, False))):
        at = Vector((sx * (hi.x - lo.x) * 0.52, (lo.y + hi.y) / 2 + yo * S, bz))
        seg("beltcord%d" % k, "spine_01", at, at + Vector((0, 0, -ln_ * 0.6 * S)), 0.012 * S, 0.012 * S, (0.05, 0.04, 0.03))
        end = at + Vector((0, 0, -ln_ * 0.6 * S))
        if skull:
            o = prim("sphere", "beltskull%d" % k, BONE)
            hang(o, "spine_01", trs(end + Vector((0, 0, -0.05 * S)), (0, 0, 0), (0.05 * S, 0.055 * S, 0.055 * S)))
            o = prim("cube", "beltskull_jaw%d" % k, (0.02, 0.015, 0.012))
            hang(o, "spine_01", trs(end + Vector((0, -0.04 * S, -0.075 * S)), (0, 0, 0), (0.03 * S, 0.012 * S, 0.012 * S)))
        else:
            seg("beltbone%d" % k, "spine_01", end, end + Vector((0, 0, -0.18 * S)), 0.02 * S, 0.016 * S, BONE)
if "bonesack" in ex:                             # a sack of bones on the back: femurs and a skull poking out of the neck
    clo, chi = bbox(["chest"])
    top = marks["chest"] + 0.12 * S
    sk = Vector((0.0, chi.y + 0.2 * S, top - 0.2 * S))
    o = prim("sphere", "sack_body", kit["sack"])
    hang(o, "spine_03", trs(sk, (-8, 0, 0), (0.25 * S, 0.2 * S, 0.3 * S)))
    for k, (dx, dy, dz, rr) in enumerate(((-0.12, 0.1, -0.1, 0.12), (0.1, 0.14, 0.05, 0.1), (0.0, 0.17, -0.22, 0.11), (0.14, 0.06, -0.15, 0.09))):
        o = prim("sphere", "sack_lump%d" % k, (0.27, 0.2, 0.11))      # bones pressing out of the sacking
        hang(o, "spine_03", trs(sk + Vector((dx * S, dy * S, dz * S)), (0, 0, 0), (rr * S, rr * S, rr * S)))
    o = prim("cone", "sack_neck", (0.06, 0.045, 0.03))
    hang(o, "spine_03", trs(sk + Vector((0, 0.02 * S, 0.3 * S)), (0, 0, 0), (0.12 * S, 0.1 * S, 0.07 * S)))
    for k, (dx, ang, ln) in enumerate(((-0.07, -28, 0.3), (0.06, 22, 0.34), (0.0, -4, 0.26))):
        base = sk + Vector((dx * S, 0.0, 0.3 * S))
        a = math.radians(ang)
        seg("sack_bone%d" % k, "spine_03", base, base + Vector((math.sin(a), 0.1, math.cos(a))).normalized() * ln * S, 0.028 * S, 0.02 * S, BONE)
        e = prim("sphere", "sack_knob%d" % k, BONE)
        tip = base + Vector((math.sin(a), 0.1, math.cos(a))).normalized() * ln * S
        hang(e, "spine_03", trs(tip, (0, 0, 0), (0.04 * S, 0.04 * S, 0.04 * S)))
    o = prim("sphere", "sack_skull", BONE)
    hang(o, "spine_03", trs(sk + Vector((0.13 * S, -0.08 * S, 0.2 * S)), (0, 0, 0), (0.07 * S, 0.08 * S, 0.08 * S)))
    o = prim("cone", "sack_strap", (0.04, 0.03, 0.025))      # the strap across the chest
    hang(o, "spine_03", trs(Vector((0, clo.y - 0.045 * S, marks["chest"])), (0, 40, 0), (0.035 * S, 0.012 * S, 0.34 * S)))
if "paunch" in ex:                               # a hanging, bloated belly with a seam of dark veins
    blo, bhi = bbox(["belly"])
    o = prim("sphere", "paunch", kit["paunch"])
    hang(o, "spine_01", trs(Vector(((blo.x + bhi.x) / 2, blo.y - 0.07 * S, blo.z + 0.02 * S)), (0, 0, 0), (0.3 * S, 0.26 * S, 0.24 * S)))
if "lamprey" in ex:                              # the face is one round toothed mouth: a lip ring, rings of teeth, a black throat, tiny eyes
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    R_ = half.z * 1.25
    fy = lo.y - half.y * 0.05
    o = prim("cone", "lip", kit["lip"], 0.0, r2=0.85)
    hang(o, "head", trs(Vector((c.x, fy + half.y * 0.2, c.z - half.z * 0.1)), (90, 0, 0), (R_, R_, half.y * 0.5)))
    o = prim("cone", "throat", (0.02, 0.0, 0.01))
    hang(o, "head", trs(Vector((c.x, fy - half.y * 0.3, c.z - half.z * 0.1)), (90, 0, 0), (R_ * 0.5, R_ * 0.5, half.y * 0.1)))
    for ring, (rr, n, ln) in enumerate(((0.84, 12, 0.5), (0.58, 9, 0.38))):
        for k in range(n):
            th = 2 * math.pi * (k + 0.5 * ring) / n
            at = Vector((c.x + R_ * rr * math.cos(th), fy - half.y * 0.25, c.z - half.z * 0.1 + R_ * rr * math.sin(th)))
            inward = Vector((-math.cos(th) * 0.45, -1.0, -math.sin(th) * 0.45)).normalized()
            seg("tooth%d_%d" % (ring, k), "head", at, at + inward * ln * half.y, 0.1 * R_, 0.012 * R_, (0.85, 0.8, 0.66))
    pivot_ = Vector((c.x, fy, c.z))                # turn the mouth towards the camera, or the side view shows a disc edge on
    turn = Matrix.Translation(pivot_) @ Matrix.Rotation(math.radians(float(E("MOUTH", "40"))), 4, "Z") @ Matrix.Translation(-pivot_)
    for o_ in [o_ for o_ in bpy.data.objects if o_.name.startswith(("lip", "throat", "tooth"))]:
        o_.matrix_world = turn @ o_.matrix_world
    for sg in (1, -1):
        lit("seye%d" % sg, "head", (0.9, 0.85, 0.5), Vector((c.x + sg * half.x * 1.05, lo.y + half.y * 0.8, c.z + half.z * 0.75)), (half.x * 0.14, half.y * 0.12, half.z * 0.12), 3.0)
if "leeches" in ex:                              # fat leeches hung from the arms: dark backs, a pale stripe, hanging straight down from the arm
    for s_ in "lr":
        sgx = 1 if s_ == "l" else -1
        for bone_, nxt, ts in (("upperarm_" + s_, "lowerarm_" + s_, (0.5,)), ("lowerarm_" + s_, "hand_" + s_, (0.25, 0.7))):
            for t in ts:
                p_ = bw(bone_).lerp(bw(nxt), t) + Vector((sgx * 0.09 * S, -0.005 * S, 0.0))
                ln = 0.26 * S
                o = prim("sphere", "leech_%s%s%d" % (bone_, s_, int(t * 10)), kit["leech"])      # a fat bean
                hang(o, bone_, trs(p_ + Vector((0.0, 0.0, -ln * 0.5)), (0, 0, 0), (0.04 * S, 0.04 * S, ln * 0.55)))
                o = prim("sphere", "leech_stripe_%s%s%d" % (bone_, s_, int(t * 10)), kit["leech2"])
                hang(o, bone_, trs(p_ + Vector((0.0, -0.032 * S, -ln * 0.5)), (0, 0, 0), (0.016 * S, 0.016 * S, ln * 0.45)))
if "goat" in ex:                                 # a goat's head on the man's neck: long muzzle, slit eyes, beard, ears, great curved horns
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    fur, horn = kit["fur"], kit["horn"]
    o = prim("sphere", "skull", fur)
    hang(o, "head", trs(c + Vector((0, 0, half.z * 0.1)), (0, 0, 0), (half.x * 1.05, half.y * 1.1, half.z * 1.12)))
    seg("muzzle", "head", c + Vector((0, -half.y * 0.3, -half.z * 0.1)), c + Vector((0, -half.y * 2.3, -half.z * 0.75)), half.x * 0.78, half.x * 0.46, fur)
    o = prim("sphere", "nose", (0.05, 0.04, 0.04))
    hang(o, "head", trs(c + Vector((0, -half.y * 2.3, -half.z * 0.78)), (0, 0, 0), (half.x * 0.5, half.y * 0.28, half.z * 0.28)))
    seg("beard", "head", c + Vector((0, -half.y * 1.9, -half.z * 1.0)), c + Vector((0, -half.y * 1.6, -half.z * 2.6)), half.x * 0.5, half.x * 0.08, (0.3, 0.27, 0.23))
    for sg in (1, -1):
        lit("geye%d" % sg, "head", (1.0, 0.8, 0.12), Vector((sg * half.x * 0.88, c.y - half.y * 0.62, c.z + half.z * 0.32)), (half.x * 0.3, half.y * 0.16, half.z * 0.2), 5.0)
        o = prim("cube", "slit%d" % sg, (0.01, 0.01, 0.01))
        hang(o, "head", trs(Vector((sg * half.x * 0.98, c.y - half.y * 0.7, c.z + half.z * 0.32)), (0, 0, 0), (half.x * 0.28, half.y * 0.07, half.z * 0.04)))
        seg("ear%d" % sg, "head", c + Vector((sg * half.x * 0.95, c.y * 0 + half.y * 0.2, half.z * 0.3)), c + Vector((sg * half.x * 2.6, half.y * 0.5, half.z * 0.05)), half.x * 0.34, half.x * 0.1, fur)
        pts = [c + Vector((sg * half.x * 0.55, half.y * 0.3, half.z * 0.9))]   # the horn: out of the brow, up and back, curling down and forward
        for k in range(7):
            th = math.radians(25 + 40 * k)
            step = half.z * (0.8 - 0.05 * k)
            pts.append(pts[-1] + Vector((sg * half.x * 0.16, step * math.sin(th), step * math.cos(th))))
        for k in range(7):
            seg("horn%d_%d" % (sg, k), "head", pts[k], pts[k + 1], half.x * (0.5 - 0.055 * k), half.x * (0.5 - 0.055 * (k + 1)) + 0.004, horn)

if "cape" in ex:
    o = prim("grid", "cape", kit["cape"])
    back_y = max((body.matrix_world @ v.co).y for v, r in zip(body.data.vertices, regs) if r == "chest")
    top = bw("neck_01").z - 0.02 * S
    length = (top - marks["knee"]) * kit.get("cape_len", 1.0)
    for v in o.data.vertices:                     # a hanging sheet: wider and further from the body towards the hem
        t = (1 - v.co.y) / 2                      # 0 at the collar, 1 at the hem
        v.co = Vector((v.co.x * (0.17 + 0.12 * t) * S, 0.02 * S + 0.16 * S * t * t, -t * length))
    so = o.modifiers.new("thick", "SOLIDIFY")
    so.thickness = 0.02
    hang(o, "spine_03", trs(Vector((0, back_y + 0.03 * S, top))))

if "crown" in ex:                                # a tall gold crown of spikes over the helm
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("cone", "crownband", kit["crownc"], 1.0, r2=1.05)
    hang(o, "head", trs(Vector((c.x, c.y, hi.z + 0.02 * S)), (0, 0, 0), (half.x * 1.3, half.y * 1.25, 0.05 * S * kit.get("crown_h", 1.0))))
    for k in range(9):
        a_ = 2 * math.pi * k / 9
        o = prim("cone", "spike%d" % k, kit["crownc"], 1.0)
        hang(o, "head", trs(Vector((c.x + half.x * 1.2 * math.cos(a_), c.y + half.y * 1.15 * math.sin(a_), hi.z + 0.07 * S + 0.03 * S * (k % 2))), (0, 0, 0), (0.04 * S, 0.04 * S, (0.09 + 0.05 * (k % 2)) * S * kit.get("crown_h", 1.0))))
if "shards" in ex:                               # his left half coming apart: dark shards hanging off the arm, flank and leg
    spots = [("upperarm_l", (0.12, -0.05, 0.0)), ("upperarm_l", (0.2, 0.08, -0.12)), ("lowerarm_l", (0.12, 0.0, -0.1)),
             ("lowerarm_l", (0.2, -0.08, 0.0)), ("spine_02", (0.24, 0.0, 0.05)), ("spine_02", (0.3, 0.1, -0.1)), ("spine_01", (0.2, 0.08, -0.1)),
             ("thigh_l", (0.14, 0.0, 0.0)), ("thigh_l", (0.2, -0.08, -0.15)), ("calf_l", (0.16, 0.05, -0.05)), ("calf_l", (0.1, -0.1, -0.15)),
             ("clavicle_l", (0.12, 0.0, 0.12)), ("hand_l", (0.1, 0.0, -0.15)), ("hand_l", (0.2, 0.05, 0.0))]
    for k, (bn_, off) in enumerate(spots):
        base = bw(bn_)
        o = prim("cone", "shard%d" % k, kit["shard"], 0.0, r2=0.0)
        sz = (0.035 + 0.02 * (k % 3), 0.02, 0.1 + 0.05 * (k % 4))
        hang(o, bn_, trs(base + Vector((off[0] * S, off[1] * S, off[2] * S)), (20 * (k % 3) - 20, 0, 30 * (k % 5) - 60), tuple(v * S for v in sz)))
        bs = o.data.materials[0].node_tree.nodes["Principled BSDF"]
        bs.inputs["Emission Color"].default_value = (*kit["shard"], 1)
        bs.inputs["Emission Strength"].default_value = 1.5
if "keyring" in ex:                              # a great iron ring of keys at the belt
    lo, hi = bbox(["belly"])
    cx_ = hi.x
    base = Vector((cx_ + 0.02 * S, (lo.y + hi.y) / 2 - 0.02 * S, marks["hip"] + 0.13 * S))
    for k in range(10):
        a0, a1 = 2 * math.pi * k / 10, 2 * math.pi * (k + 1) / 10
        p0 = base + Vector((0.1 * S * math.cos(a0), 0, 0.1 * S * math.sin(a0)))
        p1 = base + Vector((0.1 * S * math.cos(a1), 0, 0.1 * S * math.sin(a1)))
        seg("ring%d" % k, "pelvis", p0, p1, 0.016 * S, 0.016 * S, (0.4, 0.42, 0.4), 1.0)
    for k in range(4):                           # five big keys hanging from it
        a_ = math.radians(-90 + (k - 1.5) * 28)
        top_ = base + Vector((0.1 * S * math.cos(a_), 0, 0.1 * S * math.sin(a_)))
        bot_ = top_ + Vector((0.02 * S * (k - 1.5), 0, -0.2 * S))
        seg("key%d" % k, "pelvis", top_, bot_, 0.016 * S, 0.014 * S, (0.45, 0.4, 0.2), 1.0)
        o = prim("cube", "bit%d" % k, (0.45, 0.4, 0.2), 1.0)
        hang(o, "pelvis", trs(bot_ + Vector((0.025 * S, 0, 0.03 * S)), (0, 0, 0), (0.03 * S, 0.01 * S, 0.025 * S)))
        o = prim("sphere", "bow%d" % k, (0.45, 0.4, 0.2), 1.0)
        hang(o, "pelvis", trs(top_, (0, 0, 0), (0.035 * S, 0.012 * S, 0.035 * S)))
if "lantern_pole" in ex:                         # a long pole on the back that rises over the left shoulder, a lit lantern hanging from a hook at its top
    base = bw("spine_03") + Vector((0.1 * S, 0.14 * S, -0.15 * S))
    top = base + Vector((0.05 * S, 0.05 * S, 1.75 * S))
    seg("lpole", "spine_03", base, top, 0.026 * S, 0.02 * S, LEATHER, 0.0)
    hook = top + Vector((0.0, -0.2 * S, 0.02 * S))
    seg("lhook", "spine_03", top, hook, 0.018 * S, 0.014 * S, (0.2, 0.2, 0.22), 1.0)
    lan = hook + Vector((0.0, 0.0, -0.18 * S))
    seg("lchain", "spine_03", hook, lan + Vector((0, 0, 0.1 * S)), 0.008 * S, 0.008 * S, (0.2, 0.2, 0.22), 1.0)
    o = prim("cube", "lcase", (0.15, 0.17, 0.15), 1.0)
    hang(o, "spine_03", trs(lan + Vector((0, 0, -0.1 * S)), (0, 0, 0), (0.07 * S, 0.07 * S, 0.025 * S)))
    lit("lflame", "spine_03", kit["lantern"], lan, (0.1 * S, 0.1 * S, 0.13 * S), 5.0)
    for sx_, sy_ in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
        seg("lbar%d%d" % (sx_ > 0, sy_ > 0), "spine_03", lan + Vector((0.08 * S * sx_, 0.08 * S * sy_, -0.1 * S)), lan + Vector((0.08 * S * sx_, 0.08 * S * sy_, 0.12 * S)), 0.014 * S, 0.014 * S, (0.12, 0.14, 0.12), 1.0)
    o = prim("cone", "lcap", (0.15, 0.17, 0.15), 1.0)
    hang(o, "spine_03", trs(lan + Vector((0, 0, 0.14 * S)), (0, 0, 0), (0.1 * S, 0.1 * S, 0.05 * S)))

if "belly_glow" in ex:                           # the bloat: a huge swollen belly lit from inside, a bright yellow patch on the front
    lo, hi = bbox(["belly"])
    c = (lo + hi) / 2
    o = prim("sphere", "bellymass", kit["flesh"])
    hang(o, "spine_01", trs(Vector((c.x, c.y - 0.1 * S, c.z - 0.03 * S)), (0, 0, 0), (0.3 * S, 0.3 * S, 0.27 * S)))
    nlo, nhi = bbox(["neck"])
    o = prim("sphere", "collar", kit["flesh"])                     # a thick collar of flesh that swallows the neck: the head sits in the shoulders
    hang(o, "spine_03", trs(Vector((0, (nlo.y + nhi.y) / 2, nlo.z - 0.015 * S)), (0, 0, 0), (0.2 * S, 0.16 * S, 0.07 * S)))
    o = prim("sphere", "bellyglow_side", kit["glow"])              # a second patch turned toward the camera (front and +x)
    bs = o.data.materials[0].node_tree.nodes["Principled BSDF"]
    bs.inputs["Emission Color"].default_value = (*kit["glow"], 1)
    bs.inputs["Emission Strength"].default_value = 2.2
    hang(o, "spine_01", trs(Vector((c.x + 0.16 * S, c.y - 0.33 * S, c.z - 0.03 * S)), (0, 0, 30), (0.15 * S, 0.07 * S, 0.2 * S)))
    for nm, rad, dz, st in (("bellyglow", (0.2, 0.09, 0.22), 0.0, 2.2), ("bellyglow2", (0.09, 0.06, 0.1), 0.0, 3.5)):
        o = prim("sphere", nm, kit["glow"])
        bs = o.data.materials[0].node_tree.nodes["Principled BSDF"]
        bs.inputs["Emission Color"].default_value = (*kit["glow"], 1)
        bs.inputs["Emission Strength"].default_value = st
        hang(o, "spine_01", trs(Vector((c.x, c.y - (0.37 if dz == 0 and nm == "bellyglow" else 0.4) * S, c.z - 0.03 * S)), (0, 0, 0), tuple(k * S for k in rad)))
dangle = []                                      # (object, offset below the hand, scale): hung in the world, always straight down
if "censer" in ex:                               # a censer on a short rigid chain from the right hand; the arm is raised by kit["pose"]
    chain = 0.17 * S
    r_ = 0.065 * S
    for nm, col, metal, em, kind, off, sc_ in (
            ("chain", STEEL_D, 1.0, 0, "cube", -chain / 2, (0.008 * S, 0.008 * S, chain / 2)),
            ("censer_lid", STEEL, 1.0, 0, "cone", -chain - 0.01 * S, (0.07 * S, 0.07 * S, 0.035 * S)),
            ("censer_ball", (1.0, 0.4, 0.06), 0.0, 2.2, "sphere", -chain - r_ - 0.03 * S, (r_, r_, r_)),
            ("censer_base", STEEL_D, 1.0, 0, "cone", -chain - 2 * r_ - 0.04 * S, (0.04 * S, 0.04 * S, 0.02 * S))):
        o = prim(kind, nm, col, metal)
        if em:
            bs = o.data.materials[0].node_tree.nodes["Principled BSDF"]
            bs.inputs["Emission Color"].default_value = (1.0, 0.45, 0.08, 1)
            bs.inputs["Emission Strength"].default_value = em
        dangle.append((o, off, sc_))


def place_dangle():
    pb = dst.pose.bones["hand_r"]
    p0 = dst.matrix_world @ ((pb.head + pb.tail) / 2)
    for o, off, sc_ in dangle:
        o.matrix_world = Matrix.Translation(p0 + Vector((0, 0, off))) @ Matrix.Diagonal((*sc_, 1))


if "backblades" in ex:                           # blades fixed fan-like on the back, points up
    back_y = max((body.matrix_world @ v.co).y for v, r in zip(body.data.vertices, regs) if r == "chest")
    base = Vector((0, back_y + 0.05 * S, marks["chest"] - 0.3 * S))
    for k, (ax, ay, ln) in enumerate(((-0.85, -0.3, 1.3), (0.0, -0.6, 1.6), (0.85, -0.3, 1.3))):
        d = Vector((ax, ay, 1.0)).normalized()
        o = prim("cone", "backblade%d" % k, kit["blades"], 1.0, r2=0.3)
        hang(o, "spine_03", Matrix.Translation(base + d * ln * S / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4() @ Matrix.Diagonal((0.15 * S, 0.045 * S, ln * S / 2, 1)))
if "coffin" in ex:                               # the brute: the body is a tall tapered coffin that holds torso and head; legs and arms stick out
    wood, trim = kit["coffin"]
    clo, chi = bbox(["chest"])
    yc = (clo.y + chi.y) / 2 - 0.02 * S
    PHI = math.radians(48)                       # turned 48 degrees toward the camera (which sees the front only at 1/3 width)
    Rz = Matrix.Rotation(PHI, 3, "Z")
    pts = [(-0.2, 0.5), (0.2, 0.5), (0.32, 1.45), (0.22, 1.98), (-0.22, 1.98), (-0.32, 1.45)]   # front outline (x, z) in S
    dep = 0.27 * S

    def at(x, y, z):                             # local (x right, y back, z up) to the rest-pose world, turned by PHI about the box centre
        v = Rz @ Vector((x, y, 0))
        return Vector((v.x, yc + v.y, z))

    me = bpy.data.meshes.new("coffin")
    bm = bmesh.new()
    fr = [bm.verts.new(at(x * S, -dep, z * S)) for x, z in pts]
    bk = [bm.verts.new(at(x * S, dep, z * S)) for x, z in pts]
    bm.faces.new(fr[::-1])
    bm.faces.new(bk)
    for i in range(6):
        j = (i + 1) % 6
        bm.faces.new((fr[i], fr[j], bk[j], bk[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("coffin", me)
    bpy.context.scene.collection.objects.link(o)
    me.materials.append(material("coffin", wood))
    hang(o, "pelvis", Matrix.Identity(4))
    for nm, z_, hw in (("band0", 0.72, 0.245), ("band1", 1.08, 0.28), ("band2", 1.82, 0.235)):    # near-black iron straps round the box
        o = prim("cube", nm, (0.025, 0.025, 0.03), 1.0)
        hang(o, "pelvis", Matrix.Translation(at(0, 0, z_ * S)) @ Rz.to_4x4() @ Matrix.Diagonal(((hw + 0.012) * S, dep + 0.014 * S, 0.04 * S, 1)))
    for nm, c_, sc_ in (("cross_v", (0, 1.38), (0.06, 0.5)), ("cross_h", (0, 1.65), (0.22, 0.06))):   # a bone-pale cross on the lid
        o = prim("cube", nm, trim)
        hang(o, "pelvis", Matrix.Translation(at(c_[0] * S, -dep - 0.02 * S, c_[1] * S)) @ Rz.to_4x4() @ Matrix.Diagonal((sc_[0] * S, 0.018 * S, sc_[1] * S, 1)))

exec(compile(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "moving_extras.py")).read(), "moving_extras.py", "exec"), globals())
if kit.get("nolegs"):                            # a robed, floating boss: no legs under the robe (they would only poke through it)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.faces.ensure_lookup_table()
    gone = [f for f in bm.faces if max(set(regs[v.index] for v in f.verts), key=[regs[v.index] for v in f.verts].count) in ("thigh", "calf", "foot")]
    bmesh.ops.delete(bm, geom=gone, context="FACES_ONLY")
    bm.to_mesh(body.data)
    bm.free()
EXTRA_MESHES = {}                                # held-weapon meshes of boss_extras.py
if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), "boss_extras.py")):
    exec(compile(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "boss_extras.py")).read(), "boss_extras.py", "exec"), globals())
if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), "night_extras.py")):
    exec(compile(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "night_extras.py")).read(), "night_extras.py", "exec"), globals())
if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), "band_extras.py")):
    exec(compile(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "band_extras.py")).read(), "band_extras.py", "exec"), globals())
if PARTS:                                        # heroes by look: the body without its head, or the head or cloak tiles
    exec(compile(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "look_parts.py")).read(), "look_parts.py", "exec"), globals())

# ---- poses from the pack's rig; weapons re-hung on the body's hands
ret = rt.Retarget(src, dst, rt.KAYKIT_TO_GAME)
for m_ in {sl.material for ob in weap.values() for sl in ob.material_slots if sl.material}:
    b_ = m_.node_tree.nodes.get("Principled BSDF") if m_.use_nodes else None
    if b_ and b_.inputs["Base Color"].links:
        src_sock = b_.inputs["Base Color"].links[0].from_socket
        hs = m_.node_tree.nodes.new("ShaderNodeHueSaturation")
        hs.inputs["Saturation"].default_value = 0.9
        hs.inputs["Value"].default_value = float(E("WDARK", "0.6"))
        m_.node_tree.links.new(src_sock, hs.inputs["Color"])
        m_.node_tree.links.new(hs.outputs["Color"], b_.inputs["Base Color"])
def _hammer():
    """a war hammer along +Z, grip at the origin, in the pack sword's size (about 1.8 long before scaling)."""
    me = bpy.data.meshes.new("hammer")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.045, radius2=0.045, depth=1.5, matrix=Matrix.Translation((0, 0, 0.55)))
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 1.25)) @ Matrix.Diagonal((0.46, 0.24, 0.26, 1)))
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material("hammer_shaft", LEATHER))
    me.materials.append(material("hammer_head", STEEL_L, 1.0))
    for p_ in me.polygons:
        p_.material_index = 1 if p_.center.z > 1.0 and abs(p_.center.z - 1.3) > 0.005 else 0
    return me


def _shovel():
    """a spade along +Z, grip at the origin."""
    me = bpy.data.meshes.new("shovel")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.04, radius2=0.04, depth=1.7, matrix=Matrix.Translation((0, 0, 0.6)))
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 1.6)) @ Matrix.Diagonal((0.36, 0.05, 0.5, 1)))
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material("shovel_shaft", LEATHER))
    me.materials.append(material("shovel_blade", STEEL_D, 1.0))
    for p_ in me.polygons:
        p_.material_index = 1 if p_.center.z > 1.34 and abs(p_.center.z - 1.45) > 0.005 else 0
    return me


def _scythe():
    """a scythe along +Z, grip at the origin: a long snath and a curved blade out at +x from the top, tip hooking down."""
    me = bpy.data.meshes.new("scythe")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.04, radius2=0.032, depth=2.3, matrix=Matrix.Translation((0, 0, 0.85)))
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0.0, 0, 2.0)) @ Matrix.Diagonal((0.12, 0.09, 0.1, 1)))
    ring = []
    n = 9
    for i in range(n + 1):
        t = i / n
        cx, cz = 0.06 + 1.05 * t, 2.02 + 0.2 * math.sin(math.pi * 0.8 * t) - 0.62 * t * t
        tx, tz = 1.05, 0.2 * math.pi * 0.8 * math.cos(math.pi * 0.8 * t) - 1.24 * t
        ln = math.hypot(tx, tz)
        nx, nz = -tz / ln, tx / ln                      # normal, pointing up-out of the curve's inside
        w = 0.17 * (1 - t) ** 0.75 + 0.012
        r = []
        for (d, y) in ((w * 0.45, 0.02), (w * 0.45, -0.02), (-w * 0.55, -0.01), (-w * 0.55, 0.01)):
            r.append(bm.verts.new((cx + nx * d, y, cz + nz * d)))
        ring.append(r)
    for i in range(n):
        for k in range(4):
            bm.faces.new((ring[i][k], ring[i][(k + 1) % 4], ring[i + 1][(k + 1) % 4], ring[i + 1][k]))
    bm.faces.new(ring[0])
    bm.faces.new(ring[-1][::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.transform(Matrix.Rotation(math.radians(float(E("SC_DEG", "-90"))), 4, E("SC_AX", "X")))
    me.materials.append(material("scythe_shaft", LEATHER))
    me.materials.append(material("scythe_blade", (0.5, 0.52, 0.56), 1.0))
    for p_ in me.polygons:
        p_.material_index = 1 if p_.center.x > 0.15 else 0
    return me


def _crook():
    """a prophet's staff along +Z: a shaft, a gold ring at the top holding a horned skull's worth of crescent."""
    me = bpy.data.meshes.new("crook")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.045, radius2=0.04, depth=2.2, matrix=Matrix.Translation((0, 0, 0.85)))
    n = 14
    for i in range(n):
        a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
        p0 = Vector((0.22 * math.cos(a0), 0, 2.3 + 0.22 * math.sin(a0)))
        p1 = Vector((0.22 * math.cos(a1), 0, 2.3 + 0.22 * math.sin(a1)))
        d = p1 - p0
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((p0 + p1) / 2) @ d.to_track_quat("X", "Z").to_matrix().to_4x4() @ Matrix.Diagonal((d.length * 1.15, 0.07, 0.07, 1)))
    for sg in (1, -1):
        bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.05, radius2=0.0, depth=0.4, matrix=Matrix.Translation((sg * 0.12, 0, 2.7)) @ Matrix.Rotation(sg * 0.35, 4, "Y"))
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.06, radius2=0.0, depth=0.25, matrix=Matrix.Translation((0, 0, 2.08)) @ Matrix.Rotation(math.pi, 4, "X"))
    bm.to_mesh(me)
    bm.free()
    me.transform(Matrix.Rotation(math.radians(90), 4, "Y"))
    me.materials.append(material("crook_shaft", LEATHER))
    me.materials.append(material("crook_ring", GOLD, 1.0))
    for p_ in me.polygons:
        p_.material_index = 1 if p_.center.z > 1.9 else 0
    return me


def _spade():
    """a gravedigger's spade along +Z, grip at the origin: a long handle with a T grip, a huge flat iron blade at the top."""
    me = bpy.data.meshes.new("spade")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.05, radius2=0.05, depth=2.0, matrix=Matrix.Translation((0, 0, 0.6)))
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, -0.4)) @ Matrix.Diagonal((0.4, 0.07, 0.07, 1)))
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 1.75)) @ Matrix.Diagonal((0.62, 0.035, 0.5, 1)))
    bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=0.44, radius2=0.0, depth=0.5, matrix=Matrix.Translation((0, 0, 2.25)) @ Matrix.Diagonal((1, 0.1, 1, 1)))
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material("spade_shaft", LEATHER))
    me.materials.append(material("spade_blade", (0.3, 0.36, 0.32), 1.0))
    for p_ in me.polygons:
        p_.material_index = 1 if p_.center.z > 1.4 else 0
    return me


def _mace():
    """a judge's mace along +Z: a gold-bound haft and a flanged white-stone head."""
    me = bpy.data.meshes.new("mace")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.05, radius2=0.05, depth=1.5, matrix=Matrix.Translation((0, 0, 0.5)))
    bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.22, matrix=Matrix.Translation((0, 0, 1.45)))
    for k in range(6):
        a_ = math.pi * k / 3
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0.26 * math.cos(a_), 0.26 * math.sin(a_), 1.45)) @ Matrix.Rotation(a_, 4, "Z") @ Matrix.Diagonal((0.16, 0.05, 0.22, 1)))
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material("mace_haft", GOLD, 1.0))
    me.materials.append(material("mace_head", (0.85, 0.83, 0.77), 0.0))
    for p_ in me.polygons:
        p_.material_index = 1 if p_.center.z > 1.1 else 0
    return me


def _gmat(name, col, strength):
    m = material(name, col)
    bs = m.node_tree.nodes["Principled BSDF"]
    bs.inputs["Emission Color"].default_value = (*col, 1)
    bs.inputs["Emission Strength"].default_value = strength
    return m


def _tag(bm, n0, idx):
    """material index idx for the faces added since there were n0."""
    bm.faces.ensure_lookup_table()
    for f_ in bm.faces[n0:]:
        f_.material_index = idx


def _crystalstaff():
    """a mage's staff along +Z: a dark shaft, four iron prongs and a big glowing violet crystal."""
    me = bpy.data.meshes.new("crystalstaff")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.045, radius2=0.04, depth=2.6, matrix=Matrix.Translation((0, 0, 0.9)))
    for k in range(4):
        a_ = math.pi * k / 2
        bmesh.ops.create_cone(bm, cap_ends=True, segments=5, radius1=0.035, radius2=0.015, depth=0.5,
                              matrix=Matrix.Translation((0.17 * math.cos(a_), 0.17 * math.sin(a_), 2.4)))
    n0 = len(bm.faces)
    bmesh.ops.create_cone(bm, cap_ends=False, segments=6, radius1=0.17, radius2=0.0, depth=0.4, matrix=Matrix.Translation((0, 0, 2.7)))
    bmesh.ops.create_cone(bm, cap_ends=False, segments=6, radius1=0.17, radius2=0.0, depth=0.4,
                          matrix=Matrix.Translation((0, 0, 2.3)) @ Matrix.Rotation(math.pi, 4, "X"))
    _tag(bm, n0, 1)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material("cstaff_wood", LEATHER_D))
    me.materials.append(_gmat("cstaff_crystal", (0.55, 0.3, 1.0), 7.0))
    return me


def _censerstaff():
    """a priest's staff along +Z: a bone-white shaft, a gold hook with a chain and a swinging censer with embers."""
    me = bpy.data.meshes.new("censerstaff")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.045, radius2=0.04, depth=2.5, matrix=Matrix.Translation((0, 0, 0.85)))
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0.2, 0, 2.1)) @ Matrix.Diagonal((0.5, 0.07, 0.07, 1)))
    bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=0.015, radius2=0.015, depth=0.4, matrix=Matrix.Translation((0.42, 0, 1.9)))
    n0 = len(bm.faces)
    bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=6, radius=0.2, matrix=Matrix.Translation((0.42, 0, 1.55)) @ Matrix.Diagonal((1, 1, 1.0, 1)))
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.15, radius2=0.0, depth=0.2, matrix=Matrix.Translation((0.42, 0, 1.82)))
    _tag(bm, n0, 1)
    n1 = len(bm.faces)
    for k in range(4):                           # embers glowing through the censer's holes
        a_ = math.pi * k / 2 + 0.4
        bmesh.ops.create_uvsphere(bm, u_segments=5, v_segments=4, radius=0.06, matrix=Matrix.Translation((0.42 + 0.19 * math.cos(a_), 0.19 * math.sin(a_), 1.5)))
    _tag(bm, n1, 2)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material("censer_shaft", (0.7, 0.66, 0.55)))
    me.materials.append(material("censer_gold", TGOLD, 1.0))
    me.materials.append(_gmat("censer_ember", (1.0, 0.4, 0.1), 7.0))
    return me


def _tower():
    """a tower shield in the pack shield's frame as it is held (the long side along x): white face, gold rim, boss and bar."""
    me = bpy.data.meshes.new("tower")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((1.3, 0.1, 0.8, 1)))
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, -0.05, 0)) @ Matrix.Diagonal((1.14, 0.05, 0.64, 1)))
    bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.17, matrix=Matrix.Translation((0.1, -0.1, 0)) @ Matrix.Diagonal((1, 0.5, 1, 1)))
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, -0.1, 0)) @ Matrix.Diagonal((1.0, 0.04, 0.07, 1)))
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material("tower_rim", GOLD, 1.0))
    me.materials.append(material("tower_face", (0.86, 0.84, 0.78), 0.0))
    for p_ in me.polygons:
        p_.material_index = 1 if abs(p_.center.y + 0.075) < 0.004 and abs(p_.center.z) < 0.33 else 0
    return me


def _halberd():
    """a halberd along +Z, grip at the origin: a pole taller than its bearer, an axe blade, a spike over it, a hook behind."""
    me = bpy.data.meshes.new("halberd")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.045, radius2=0.04, depth=3.3, matrix=Matrix.Translation((0, 0, 0.35)))
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.06, radius2=0.0, depth=0.62, matrix=Matrix.Translation((0, 0, 2.3)))                       # the spike
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.33, radius2=0.33, depth=0.05,
                          matrix=Matrix.Translation((0.2, 0, 1.72)) @ Matrix.Rotation(math.radians(90), 4, "X") @ Matrix.Diagonal((0.72, 1.0, 1, 1)))       # the blade: a disc on edge
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.09, radius2=0.0, depth=0.42,
                          matrix=Matrix.Translation((-0.24, 0, 1.68)) @ Matrix.Rotation(math.radians(115), 4, "Y"))                                        # the hook
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 1.72)) @ Matrix.Diagonal((0.16, 0.11, 0.5, 1)))                                    # the socket
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material("halberd_shaft", LEATHER))
    me.materials.append(material("halberd_head", STEEL_L, 1.0))
    for p_ in me.polygons:
        p_.material_index = 1 if p_.center.z > 1.4 else 0
    return me


def _prism(bm, outline, y0, y1):
    """a flat piece standing in the x-z plane: `outline` [(x, z)] round its face, from y0 (toward the viewer of a shield) to y1."""
    front = [bm.verts.new((x_, y0, z_)) for x_, z_ in outline]
    back = [bm.verts.new((x_, y1, z_)) for x_, z_ in outline]
    bm.faces.new(front)
    bm.faces.new(back[::-1])
    for k_ in range(len(outline)):
        bm.faces.new((front[k_], back[k_], back[(k_ + 1) % len(outline)], front[(k_ + 1) % len(outline)]))


def _shield(name, w, h, round_=False):
    """a shield in the pack shield's frame as it is held (its face toward -y): a rim, a field in her first colour and a
    charge in her second (a knight's heater with a bar across it, a paladin's round shield with a cross)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    if round_:
        ring = lambda r_: [(r_ * math.cos(2 * math.pi * k_ / 14), r_ * math.sin(2 * math.pi * k_ / 14)) for k_ in range(14)]  # noqa: E731
        _prism(bm, ring(w), -0.05, 0.05)
        _prism(bm, ring(w * 0.82), -0.08, -0.05)
        _prism(bm, [(-w * 0.14, -w * 0.66), (w * 0.14, -w * 0.66), (w * 0.14, w * 0.66), (-w * 0.14, w * 0.66)], -0.1, -0.08)
        _prism(bm, [(-w * 0.5, w * 0.06), (w * 0.5, w * 0.06), (w * 0.5, w * 0.34), (-w * 0.5, w * 0.34)], -0.1, -0.08)
    else:
        heater = lambda k_: [(-w / 2 * k_, h / 2 * k_), (w / 2 * k_, h / 2 * k_), (w / 2 * k_, -h * 0.08 * k_), (0.0, -h * 0.56 * k_), (-w / 2 * k_, -h * 0.08 * k_)]  # noqa: E731
        _prism(bm, heater(1.0), -0.05, 0.05)
        _prism(bm, heater(0.82), -0.08, -0.05)
        _prism(bm, [(-w * 0.41, h * 0.06), (w * 0.41, h * 0.06), (w * 0.41, h * 0.26), (-w * 0.41, h * 0.26)], -0.1, -0.08)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.transform(Matrix.Rotation(math.radians(float(E("SHIELD_TURN", "90"))), 4, "Y"))    # as it is held the shield's up is the frame's x
    me.materials.append(material("shield_rim", GOLD if round_ else STEEL_L, 1.0))
    me.materials.append(material("shield_face", (0.7, 0.67, 0.58) if round_ else OXBLOOD, 0.0))
    me.materials.append(material("shield_charge", GOLD if round_ else BONE, 0.0))
    for p_ in me.polygons:
        p_.material_index = 2 if p_.center.y < -0.081 else (1 if p_.center.y < -0.051 else 0)
    return me


MESHES = dict(EXTRA_MESHES, **{"halberd": _halberd, "heater": lambda: _shield("heater", 0.82, 1.0), "roundel": lambda: _shield("roundel", 0.46, 0.46, True), "hammer": _hammer, "shovel": _shovel, "scythe": _scythe, "crook": _crook, "spade": _spade, "mace": _mace, "tower": _tower, "crystalstaff": _crystalstaff, "censerstaff": _censerstaff})
if PARTS == "body":                              # gear layers: the body alone, an armour set's layer or a weapon's (gear_layers.py)
    exec(compile(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "gear_layers.py")).read(), "gear_layers.py", "exec"), globals())
held = []                                        # (the pack's weapon on its own rig, our copy, hand bone, palm point, scale)
for name, ob in weap.items():
    bone, scale = kit["weapons"][name][:2]
    cp = ob.copy()
    if len(kit["weapons"][name]) > 2:                         # our own mesh, turned by the pack's weapon
        cp.data = MESHES[kit["weapons"][name][2]]()
    cp.parent = None
    cp.name = "held_" + name
    bpy.context.scene.collection.objects.link(cp)
    ob.hide_render = True
    hb = dst.data.bones[bone]
    palm = hb.matrix_local.inverted() @ (hb.head_local + (hb.tail_local - hb.head_local) * 0.75)
    held.append((ob, cp, bone, palm, tuple(k * S for k in scale)))


CARRY = None                                      # a weapon carried a set way in this clip (kit `carry`): its turn in the world, not the pack animator's
WROT = Matrix.Identity(4)                         # a turn about the world z axis, round the hand (a dropped scythe laid beside the body)
WFIX = Matrix.Identity(4)                         # turns a weapon in its own frame (the scythe's baked hold turn, undone for a fall)


def place_weapons():
    """each weapon turns exactly as the pack's animator turned it, and sits in our hand."""
    vl.update()
    for ob, cp, bone, palm, scale in held:
        m = (CARRY if CARRY is not None else ob.matrix_world.to_3x3().normalized().to_4x4()) @ Matrix.Diagonal((*scale, 1)) @ WFIX
        m = WROT @ m
        m.translation = dst.matrix_world @ dst.pose.bones[bone].matrix @ palm
        cp.matrix_world = m


# ---- camera and lights on a turntable (the rigs stay unturned so world-space pose copying stays simple)
sc = bpy.context.scene
res = int(E("RES", "576"))
sc.render.engine = "CYCLES"
sc.cycles.samples = int(E("SAMPLES", "32"))
sc.cycles.use_denoising = False
if E("THREADS"):                                  # a shared machine: leave cores to others
    sc.render.threads_mode = "FIXED"
    sc.render.threads = int(E("THREADS"))
sc.render.film_transparent = True
sc.render.resolution_x = sc.render.resolution_y = res
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGBA"
sc.view_settings.view_transform = "Standard"
pivot = bpy.data.objects.new("pivot", None)
sc.collection.objects.link(pivot)
pivot.rotation_euler = (0, 0, -math.radians(float(E("YAW", "-70"))))
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
cam.parent = pivot
cam.data.type = "ORTHO"
cam.data.ortho_scale = float(E("ORTHO", "4.59"))
el = math.radians(float(E("ELEV", "20")))
cz = float(E("CAMZ", "1.0"))
cam.location = (0, -12 * math.cos(el), cz + 12 * math.sin(el))
cam.rotation_euler = (math.pi / 2 - el, 0, 0)
sc.camera = cam


def sun(name, rot, power, col):
    l = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN"))
    l.data.energy = power
    l.data.color = col
    l.data.angle = math.radians(4)
    l.rotation_euler = [math.radians(a) for a in rot]
    l.parent = pivot
    sc.collection.objects.link(l)


sun("key", (50, 0, 35), float(E("KEY", "6.0")), (1.0, 0.93, 0.85))
sun("rim", (60, 0, 200), float(E("RIM", "4.5")), (0.55, 0.65, 1.0))
w = bpy.data.worlds.new("w")
sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.3, 0.3, 0.36, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = float(E("AMB", "0.7"))

CURL = math.radians(float(E("CURL", "55")))


def curl_fingers():
    for n in FINGERS:
        pb = dst.pose.bones.get(n)
        if pb and not n.startswith("thumb"):
            pb.matrix_basis = Matrix.Rotation(CURL * (1 if n.endswith("_l") else 1), 4, E("CURLAX", "X"))


ID_MATS = [m_ for m_ in bpy.data.materials if m_.use_nodes and m_.users]
for k_, m_ in enumerate(ID_MATS):
    nt = m_.node_tree
    outn = next(n_ for n_ in nt.nodes if n_.type == "OUTPUT_MATERIAL")
    em = nt.nodes.new("ShaderNodeEmission")
    em.name = "id_em"
    em.inputs["Color"].default_value = (((k_ + 1) * 8 % 256) / 255.0, ((k_ + 1) // 32 * 64 + 40) / 255.0, 0.5, 1)
    m_["id_surface"] = outn.inputs["Surface"].links[0].from_node.name


def id_mode(on):
    """on: every material is one flat colour (which material is where); off: the real shading."""
    for m_ in ID_MATS:
        nt = m_.node_tree
        outn = next(n_ for n_ in nt.nodes if n_.type == "OUTPUT_MATERIAL")
        node = nt.nodes["id_em"] if on else nt.nodes[m_["id_surface"]]
        nt.links.new(node.outputs[0], outn.inputs["Surface"])
    sc.cycles.samples = 1 if on else int(E("SAMPLES", "32"))
    sc.cycles.filter_width = 0.01 if on else 1.5
    sc.view_settings.view_transform = "Raw" if on else "Standard"


os.makedirs(out, exist_ok=True)
src.hide_render = True
if PARTS:
    mats_json()
if PARTS in ("heads", "cloaks"):
    parts_tiles()
    sys.exit(0)
if E("STILL"):
    place_weapons()
    place_moving("Idle", 0, 4)
    sc.render.resolution_x = sc.render.resolution_y = 900
    for nm, yaw in (("front", 0), ("side", -70), ("back", 180)):
        pivot.rotation_euler = (0, 0, -math.radians(yaw))
        sc.render.filepath = os.path.join(out, "still_%s.png" % nm)
        bpy.ops.render.render(write_still=True)
    sys.exit(0)


def _ease(i, n, k=2):
    """0 at the first frame rising to 1 by frame k (an emote's way in)."""
    return min(1.0, i / float(k)) if k else 1.0


# The emotes (realm/client/town/town_emotes.gd, their order there): each, for frame i of n, gives bones bent about
# the world x axis (+ leans forward) and limbs aimed along world directions (x her left, y behind her, z up). The
# clip under them is named in build_looks.sh (`Emote_<name>=<clip>:<frames>`); a clip that does it all gives nothing.
EMOTES = {
    "wave": lambda i, n: ([], [("upperarm_r", (-0.62, -0.12, 0.78)),
                               ("lowerarm_r", (-0.1 - 0.42 * math.sin(2 * math.pi * i / n), -0.15, 0.9))]),
    "bow": lambda i, n: ([("spine_01", 34 * math.sin(math.pi * i / (n - 1))), ("spine_02", 28 * math.sin(math.pi * i / (n - 1))),
                          ("neck_01", 16 * math.sin(math.pi * i / (n - 1)))], []),
    "laugh": lambda i, n: ([("spine_02", -18 - 12 * abs(math.sin(2 * math.pi * i / n))), ("neck_01", -14 - 6 * abs(math.sin(2 * math.pi * i / n)))],
                           [("lowerarm_l", (-0.55, -0.75, 0.1)), ("lowerarm_r", (0.55, -0.75, 0.1))]),
    "salute": lambda i, n: ([], [("upperarm_r", (-0.72 * _ease(i, n) - 0.05, -0.5 * _ease(i, n), 0.45 * _ease(i, n) - 0.9 * (1 - _ease(i, n)))),
                                 ("lowerarm_r", (0.72 * _ease(i, n), -0.25, 0.65 * _ease(i, n) - 0.9 * (1 - _ease(i, n))))]),
    "weep": lambda i, n: ([("neck_01", 26), ("spine_03", 10 + 4 * math.sin(2 * math.pi * i / n))],
                          [("upperarm_l", (0.15, -0.45, -0.88)), ("upperarm_r", (-0.15, -0.45, -0.88)),
                           ("lowerarm_l", (-0.38, -0.45, 0.8)), ("lowerarm_r", (0.38, -0.45, 0.8))]),
}

ad = src.animation_data
meta = {}
if PARTS == "body":
    gear_layer_setup()
for spec in acts.split(","):
    name, n = spec.split(":")
    name, _, clip = name.partition("=")          # "Walking_R=Running_A": the clip Running_A, written out as Walking_R (a walk strip from another clip)
    n = int(n)
    a = bpy.data.actions[clip or name]
    ad.action = a
    if getattr(a, "slots", None):
        ad.action_slot = a.slots[0]
    f0, f1 = a.frame_range
    pivot.rotation_euler = (0, 0, -math.radians(kit.get("yaw", {}).get(name, float(E("YAW", "-70")))))    # a clip seen from another side (a fall along the screen, not into it)
    WFIX = Matrix.Rotation(math.radians(float(E("UNBAKE_TURN", "0"))), 4, "Z") @ Matrix.Rotation(-math.radians(float(E("SC_DEG", "-90"))), 4, E("SC_AX", "X")) if kit.get("unbake") and name.startswith("Death") else Matrix.Identity(4)
    WROT = Matrix.Rotation(math.radians(float(E("DEATH_YAW", "-150"))), 4, "Z") if kit.get("unbake") and name.startswith("Death") else Matrix.Identity(4)
    CARRY = None
    for pre_, (dz_, dx_) in kit.get("carry", {}).items():    # the weapon's long axis and its blade's side, as world directions (x her left, y behind her, z up)
        if name.startswith(pre_):
            az_ = Vector(dz_).normalized()
            ax_ = (Vector(dx_) - az_ * Vector(dx_).dot(az_)).normalized()
            CARRY = Matrix((ax_, az_.cross(ax_), az_)).transposed().to_4x4()
    loop = name.startswith(("Walking", "Running", "Idle"))
    for i in range(n):
        t = f0 + (f1 - f0) * (i / n if loop else i / (n - 1))
        if kit.get("hold"):                      # restore this clip after a hold pose borrowed the previous frame's source pose
            ad.action = a
            if getattr(a, "slots", None):
                ad.action_slot = a.slots[0]
        sc.frame_set(int(t), subframe=t - int(t))
        ret.apply()
        if kit.get("hold") and name.startswith(("Walking", "Idle")):      # both hands on the weapon: the arms (and the weapon) from a 2H idle
            ha = bpy.data.actions[kit["hold"]]
            ad.action = ha
            if getattr(ha, "slots", None):
                ad.action_slot = ha.slots[0]
            th = ha.frame_range[0] + (ha.frame_range[1] - ha.frame_range[0]) * (i / n)
            sc.frame_set(int(th), subframe=th - int(th))
            ret.apply_only({"upperarm_l", "lowerarm_l", "hand_l", "upperarm_r", "lowerarm_r", "hand_r"})
        curl_fingers()
        if (ROBE_STRIDE if E("SET") else ROBE) and name.startswith("Walking"):    # a long robe strides shorter than a runner in hose: the legs part way back to standing
            # (a gear set keeps the stride of her class's own outfit, so all her layers share one pose)
            for bn_ in ("thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r"):
                pb_ = dst.pose.bones[bn_]
                loc_, rot_, sc_ = pb_.matrix_basis.decompose()
                pb_.matrix_basis = Matrix.LocRotScale(loc_, Quaternion().slerp(rot_, 0.65), sc_)
        for bn_, deg_ in kit.get("pose", {}).items():     # an arm raised: turned about its own joint, about the world x axis
            vl.update()
            pb_ = dst.pose.bones[bn_]
            h_ = dst.matrix_world @ pb_.head
            R_ = Matrix.Translation(h_) @ Matrix.Rotation(math.radians(deg_), 4, "X") @ Matrix.Translation(-h_)
            pb_.matrix = dst.matrix_world.inverted() @ R_ @ dst.matrix_world @ pb_.matrix
        if kit.get("armout") and name.startswith(("Walking", "Idle")):    # arms held out of the box's sides, not swinging across the lid
            for bn_ in kit["armout"]:
                dst.pose.bones[bn_].matrix_basis = Matrix()
            for bn_, steps_ in kit["armout"].items():
                for ax_, deg_ in steps_:
                    vl.update()
                    pb_ = dst.pose.bones[bn_]
                    h_ = dst.matrix_world @ pb_.head
                    R_ = Matrix.Translation(h_) @ Matrix.Rotation(math.radians(deg_), 4, ax_) @ Matrix.Translation(-h_)
                    pb_.matrix = dst.matrix_world.inverted() @ R_ @ dst.matrix_world @ pb_.matrix
        for pre_, aims_ in kit.get("aim", {}).items():     # a limb held a set way in these clips: each bone turned about its joint to point along a world direction
            if name.startswith(pre_):
                for bn_, d_ in aims_:
                    vl.update()
                    pb_ = dst.pose.bones[bn_]
                    h_ = dst.matrix_world @ pb_.head
                    q_ = ((dst.matrix_world @ pb_.tail) - h_).rotation_difference(Vector(d_))
                    R_ = Matrix.Translation(h_) @ q_.to_matrix().to_4x4() @ Matrix.Translation(-h_)
                    pb_.matrix = dst.matrix_world.inverted() @ R_ @ dst.matrix_world @ pb_.matrix
        emote_ = EMOTES.get(name[6:]) if name.startswith("Emote_") else None
        if emote_:                                    # an emote (town_emotes.gd): bones bent (about world x: + leans forward) and limbs aimed, by frame
            bends_, aims_ = emote_(i, n)
            for bn_, deg_ in bends_:
                vl.update()
                pb_ = dst.pose.bones[bn_]
                h_ = dst.matrix_world @ pb_.head
                R_ = Matrix.Translation(h_) @ Matrix.Rotation(math.radians(deg_), 4, "X") @ Matrix.Translation(-h_)
                pb_.matrix = dst.matrix_world.inverted() @ R_ @ dst.matrix_world @ pb_.matrix
            for bn_, d_ in aims_:
                vl.update()
                pb_ = dst.pose.bones[bn_]
                h_ = dst.matrix_world @ pb_.head
                q_ = ((dst.matrix_world @ pb_.tail) - h_).rotation_difference(Vector(d_).normalized())
                R_ = Matrix.Translation(h_) @ q_.to_matrix().to_4x4() @ Matrix.Translation(-h_)
                pb_.matrix = dst.matrix_world.inverted() @ R_ @ dst.matrix_world @ pb_.matrix
        for bn, k in dict(kit.get("bulk", {}), **({"spine_02": 1.2} if RACE == "dwarf" else {})).items():
            dst.pose.bones[bn].scale = tuple(k) if isinstance(k, (tuple, list)) else (k, k, k)
        if kit.get("float") and not name.startswith("Death"):                     # a floating boss: the whole body lifted off the ground
            dst.pose.bones[kit.get("float_bone", "pelvis")].location.z += kit["float"] / dst.matrix_world.to_scale().z
        place_weapons()
        vl.update()
        place_dangle()
        place_moving(name, i, n)
        sc.render.filepath = os.path.join(out, "%s_%02d.png" % (name, i))
        bpy.ops.render.render(write_still=True)
        id_mode(True)
        sc.render.filepath = os.path.join(out, "%s_%02d_id.png" % (name, i))
        bpy.ops.render.render(write_still=True)
        id_mode(False)
        if PARTS == "body" and LAYER in ("", "base"):    # a gear layer needs no anchors nor head pass: the body's are its own
            parts_frame(name, i)
    meta[name] = n
json.dump(meta, open(os.path.join(out, "meta.json"), "w"))
if PARTS == "body":
    json.dump(ANCH, open(os.path.join(out, "anchors.json"), "w"))
