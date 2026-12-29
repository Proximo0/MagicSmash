"""The armour sets a hero can wear over her class's body (29 Dec 2026, realm_core::tables::arms WEIGHT_NAMES): each is
a kit's dress (shells, extras and their colours, which materials take her two colours) that build_hero.py puts on in
place of the class kit's own when SET=<name> is set; the class kit keeps its poses and weapons. `gear_layers.py`
renders it as a layer over her body; PARTS=heads with SET renders its helm as a head tile row.

Each set must read apart from the others at 56 px: CLOTH a long robe with wide cuffs and a shoulder mantle; LEATHER a
lean jerkin, bracers and a high collar; MAIL a grey hauberk under a surcoat in her first colour with its skirt; PLATE
bright plate with big round pauldrons, knee cops and gauntlets. The metal of MAIL and PLATE takes the finish of her
armour's tier (looks_palette.py WORN): rusty to ashen.
"""

NAMES = ["cloth", "leather", "mail", "plate"]
# The weapon layers of each class kit, in realm_core::tables::arms CLASS_ARMS order: the first is the kit's own weapon
# (rendered as the kit has it), each other a kind of gear_layers.py KIND_MESH in the kit's grip.
ARMS = {
    "novice": ["dirk", "sword", "cleaver", "mace"],
    "knight": ["sword", "cleaver", "mace", "dirk"],
    "mage": ["staff", "scythe", "censer"],
    "archer": ["crossbow", "longbow"],
    "priest": ["censer", "staff", "scythe"],
    "paladin": ["mace", "sword", "cleaver"],
    "halberdier": ["halberd", "spear", "scythe"],
}

# A weapon kind too long for a class's strips (its frames are cut to her own weapon's reach, and they keep their size)
# is held smaller: its KIND_MESH scale times this. gear_post.py prints a layer's pixels that fall past her frame.
ARM_FIT = {
    ("novice", "sword"): 0.55, ("novice", "cleaver"): 0.65, ("novice", "mace"): 0.48, ("knight", "mace"): 0.8,
    ("archer", "longbow"): 0.84, ("priest", "staff"): 0.75, ("halberdier", "spear"): 0.8, ("halberdier", "scythe"): 0.74,
}


def sets(c):
    """the four sets' dress, from build_hero's colours (`c` is its globals)."""
    steel, steel_d, steel_l, mail = c["STEEL"], c["STEEL_D"], c["STEEL_L"], c["MAIL"]
    leather, leather_d = c["LEATHER"], c["LEATHER_D"]
    robe, robe_d, rope = (0.2, 0.16, 0.13), (0.11, 0.09, 0.08), (0.45, 0.38, 0.24)
    return {
        "cloth": dict(
            shells=[
                (["chest", "belly", "hips", "upperarm", "lowerarm"], 0.036, robe, 0.0, None),
                (["thigh"], 0.034, robe, 0.0, None),
                (["calf"], 0.034, robe, 0.0, None),
                (["chest", "belly"], 0.05, robe_d, 0.0, "tabard"),
                (["belly"], 0.058, rope, 0.0, "belt"),
            ],
            extras=["boots", "set_mantle", "set_cuffs"], boot=leather_d, hood=robe,
            mantle=robe_d,
            dye=dict(a=["shell0", "shell1", "shell2", "set_mantle*"], b=["shell3", "set_cuff*"]),     # the robe and its mantle; the stole and the cuffs
            head=["hood"], hides=1,
        ),
        "leather": dict(
            shells=[
                (["chest", "belly", "hips"], 0.032, leather, 0.0, None),
                (["upperarm"], 0.024, leather_d, 0.0, None),
                (["lowerarm"], 0.036, leather, 0.0, None),
                (["thigh"], 0.024, (0.16, 0.13, 0.1), 0.0, None),
                (["calf"], 0.04, leather_d, 0.0, None),
                (["belly"], 0.05, leather_d, 0.0, "belt"),
                (["chest"], 0.04, leather_d, 0.0, "strap"),
            ],
            extras=["boots", "buckle", "set_collar", "set_studs"], boot=leather_d, hood=leather,
            collar=leather_d,
            dye=dict(a=["shell3"], b=["shell6", "set_collar*"]),                                  # the hose; the strap and the collar
            head=["hat"], hides=1, hat=leather_d,
        ),
        "mail": dict(
            shells=[
                (["chest", "belly", "hips", "upperarm"], 0.03, mail, 0.6, None),
                (["lowerarm"], 0.028, mail, 0.6, None),
                (["thigh"], 0.026, mail, 0.6, None),
                (["calf"], 0.034, leather_d, 0.0, None),
                (["chest", "belly"], 0.046, (0.42, 0.4, 0.36), 0.0, "tabard"),
                (["belly"], 0.056, leather_d, 0.0, "belt"),
            ],
            extras=["boots", "skirt", "set_mailcollar"], boot=leather_d, skirt=(0.42, 0.4, 0.36), skirt_w=0.98,
            dye=dict(a=["shell4", "skirt"], b=["set_trim*"]),                                     # the surcoat and its skirt; its edge
            head=["kettle"], hides=1,
        ),
        "plate": dict(
            shells=[
                (["chest", "belly"], 0.04, steel_l, 1.0, None),
                (["hips"], 0.036, steel, 1.0, None),
                (["upperarm"], 0.03, steel, 1.0, None),
                (["lowerarm"], 0.036, steel_l, 1.0, None),
                (["thigh"], 0.032, steel, 1.0, None),
                (["calf"], 0.04, steel_l, 1.0, None),
                (["neck"], 0.034, steel_d, 1.0, None),
                (["belly"], 0.05, leather_d, 0.0, "belt"),
            ],
            extras=["pauldrons", "knees", "gauntlets", "boots", "set_sash"], boot=steel_d, gauntlet=steel,
            pauldron=(steel_l, 0.15, False), crest=steel_d,
            dye=dict(a=["set_sash*"], b=["shell7"]),                                              # a sash across the breastplate; the belt
            head=["helm"], hides=3,
        ),
    }
