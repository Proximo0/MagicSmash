"""Extra parts for the bands (14 Dec 2026: the skeleton archer, the brigand, the bog reaver, the goblin sapper, the
lantern monk, the ash colossus; 15 Dec 2026: the bone wraith, the plague doctor); exec'd by build_hero.py inside its globals, after night_extras.py. Everything here
uses build_hero's helpers: prim, hang, trs, seg, lit, bbox, bw, marks, S, kit, ex."""

if "bonejoints" in ex:                           # a skeleton's knobbed joints at elbows and knees, and a cinder in each socket
    for s_ in "lr":
        for bone_ in ("lowerarm_", "calf_", "hand_"):
            o = prim("sphere", "knob_%s%s" % (bone_, s_), kit["bonec"])
            hang(o, bone_ + s_, trs(bw(bone_ + s_), (0, 0, 0), (0.042 * S, 0.042 * S, 0.042 * S)))
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    fy = lo.y + half.y * 0.2
    for sg in (1, -1):
        lit("sockeye%d" % sg, "head", kit["eye"], Vector((c.x + sg * half.x * 0.42, fy - half.y * 0.02, lo.z + (hi.z - lo.z) * 0.6)),
            (half.x * 0.12, half.y * 0.08, half.z * 0.08), 9.0)

if "mask" in ex:                                 # a brigand's cloth over mouth and nose, the eyes left in the hood's shadow
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("sphere", "mask", kit["mask"])
    hang(o, "head", trs(Vector((c.x, lo.y + half.y * 0.55, c.z - half.z * 0.35)), (0, 0, 0), (half.x * 1.06, half.y * 0.62, half.z * 0.55)))
    o = prim("cone", "mask_tail", kit["mask"])
    hang(o, "head", trs(Vector((c.x - half.x * 0.5, hi.y + half.y * 0.1, c.z - half.z * 0.5)), (60, 0, 20), (half.x * 0.2, half.y * 0.1, half.z * 0.5)))

if "reeds" in ex:                                # marsh weed hung over the shoulders and down the back, and a cord of reeds at the neck
    for s_, sg in (("l", 1), ("r", -1)):
        p = bw("upperarm_" + s_)
        for k in range(3):
            a_ = p + Vector((sg * (0.02 + 0.03 * k) * S, (0.05 - 0.05 * k) * S, 0.05 * S))
            seg("reed_%s%d" % (s_, k), "clavicle_" + s_, a_, a_ + Vector((sg * 0.03 * S, 0.02 * S, -(0.22 + 0.06 * (k % 2)) * S)), 0.022 * S, 0.004 * S, (0.12, 0.2, 0.07))
    lo, hi = bbox(["neck"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("cone", "reed_collar", (0.18, 0.2, 0.08), 0.0, r2=1.0)
    hang(o, "neck_01", trs(c - Vector((0, 0, 0.02 * S)), (0, 0, 0), (half.x * 1.7, half.y * 1.7, 0.035 * S)))

if "axebelt" in ex:                              # two spare axe heads at the belt: what he throws
    lo, hi = bbox(["belly"])
    for sg in (1, -1):
        base = Vector((sg * (hi.x - lo.x) * 0.45, (lo.y + hi.y) / 2, marks["hip"] + 0.03 * S))
        seg("bhaft%d" % sg, "spine_01", base + Vector((0, 0, 0.08 * S)), base + Vector((0, 0, -0.2 * S)), 0.014 * S, 0.012 * S, LEATHER)
        o = prim("cube", "bhead%d" % sg, (0.4, 0.42, 0.46), 1.0)
        hang(o, "spine_01", trs(base + Vector((sg * 0.03 * S, 0, -0.16 * S)), (0, 0, 0), (0.04 * S, 0.012 * S, 0.05 * S)))

if "goggles" in ex:                              # a sapper's brass goggles pushed up on the brow
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    for sg in (1, -1):
        o = prim("cone", "goggle%d" % sg, (0.62, 0.44, 0.14), 1.0, r2=1.0)
        hang(o, "head", trs(Vector((sg * half.x * 0.42, lo.y + half.y * 0.2, c.z + half.z * 0.55)), (70, 0, 0), (half.x * 0.32, half.x * 0.32, half.y * 0.18)))
        lit("glens%d" % sg, "head", (0.9, 0.7, 0.2), Vector((sg * half.x * 0.42, lo.y + half.y * 0.08, c.z + half.z * 0.6)), (half.x * 0.2, half.y * 0.05, half.z * 0.14), 2.0)
    seg("gstrap", "head", Vector((-half.x * 1.0, c.y, c.z + half.z * 0.55)), Vector((half.x * 1.0, c.y, c.z + half.z * 0.55)), half.x * 0.12, half.x * 0.12, LEATHER_D)

if "bombs" in ex:                                # black bombs on the belt and a sack of them on the back, fuses lit
    lo, hi = bbox(["belly"])
    for k, ang_ in enumerate((-60, -20, 25, 65)):
        r_ = math.radians(ang_)
        p = Vector((math.sin(r_) * (hi.x - lo.x) * 0.6, (lo.y + hi.y) / 2 - math.cos(r_) * (hi.y - lo.y) * 0.62, marks["hip"] + 0.04 * S))
        o = prim("sphere", "bomb%d" % k, (0.04, 0.04, 0.05), 0.6)
        hang(o, "spine_01", trs(p, (0, 0, 0), (0.06 * S, 0.06 * S, 0.06 * S)))
        lit("fuse%d" % k, "spine_01", (1.0, 0.6, 0.1), p + Vector((0, 0, 0.075 * S)), (0.018 * S, 0.018 * S, 0.018 * S), 8.0)
    back_y = max((body.matrix_world @ v.co).y for v, r in zip(body.data.vertices, regs) if r == "chest")
    o = prim("sphere", "bombsack", (0.32, 0.24, 0.12))
    hang(o, "spine_03", trs(Vector((0, back_y + 0.1 * S, marks["chest"] - 0.04 * S)), (0, 0, 0), (0.16 * S, 0.11 * S, 0.17 * S)))
    for k in range(3):
        o = prim("sphere", "sackbomb%d" % k, (0.04, 0.04, 0.05), 0.6)
        hang(o, "spine_03", trs(Vector(((k - 1) * 0.07 * S, back_y + 0.1 * S, marks["chest"] + 0.13 * S)), (0, 0, 0), (0.055 * S, 0.055 * S, 0.055 * S)))

if "wisps" in ex:                                # the wisps a lantern monk keeps: pale lights at his hands, the next ones he sends
    for s_ in "lr":
        p = bw("hand_" + s_)
        lit("wisp_" + s_, "hand_" + s_, kit["lantern"], p + Vector((0, -0.06 * S, 0.06 * S)), (0.05 * S, 0.05 * S, 0.06 * S), 9.0)

if "embers" in ex:                               # a colossus of ash: cracks of fire across the chest, down the arms, in the helm's slit
    clo, chi = bbox(["chest"])
    fy = clo.y - 0.045 * S
    for k, (x_, z_, l_) in enumerate(((0.0, 0.05, 0.16), (-0.08, -0.02, 0.1), (0.07, -0.06, 0.12), (0.02, -0.14, 0.09))):
        seg("crack%d" % k, "spine_03", Vector((x_ * S, fy, marks["chest"] + z_ * S)), Vector(((x_ + 0.04) * S, fy, marks["chest"] + (z_ - l_) * S)), 0.012 * S, 0.006 * S, kit["ember"])
        for m_ in bpy.data.objects["crack%d" % k].data.materials:
            b_ = m_.node_tree.nodes["Principled BSDF"]
            b_.inputs["Emission Color"].default_value = (*kit["ember"], 1)
            b_.inputs["Emission Strength"].default_value = 8.0
    for s_ in "lr":
        p = bw("lowerarm_" + s_)
        lit("armember_" + s_, "lowerarm_" + s_, kit["ember"], p + Vector((0, -0.05 * S, -0.06 * S)), (0.025 * S, 0.02 * S, 0.05 * S), 7.0)
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    lit("slitglow", "head", kit["ember"], Vector((c.x, lo.y - half.y * 0.12, c.z + half.z * 0.05)), (half.x * 0.7, half.y * 0.06, half.z * 0.07), 9.0)

if "ribcage" in ex:                              # a skeleton's ribs, thick enough to read at the game's size: pale hoops over a dark chest, a spine
    clo, chi = bbox(["chest"])
    cx_, cy_ = (clo.x + chi.x) / 2, (clo.y + chi.y) / 2
    wx, wy = (chi.x - clo.x) / 2 * 1.02, (chi.y - clo.y) / 2 * 1.04
    zt = marks["chest"] + 0.08 * S - (0.035 * S if "ribgap" in kit else 0.0)
    for k in range(4):
        z_ = zt - k * 0.075 * S
        sc_ = 1.0 - 0.08 * k
        for sg_ in (1, -1):
            ang = [10, 45, 80, 115, 150]
            ps = [Vector((cx_ + sg_ * wx * sc_ * math.sin(math.radians(a_)), cy_ - wy * sc_ * math.cos(math.radians(a_)), z_ - 0.03 * S * (a_ / 150.0))) for a_ in ang]
            for j in range(len(ps) - 1):
                seg("rcage%d_%d_%d" % (k, sg_ > 0, j), "spine_03", ps[j], ps[j + 1], 0.026 * S, 0.024 * S, kit.get("ribgap", kit["bonec"]))
    seg("rsternum", "spine_03", Vector((cx_, cy_ - wy - 0.01 * S, zt + 0.03 * S)), Vector((cx_, cy_ - wy * 0.9, zt - 0.24 * S)), 0.028 * S, 0.02 * S, kit["bonec"])
    blo, bhi = bbox(["belly"])
    seg("rspine", "spine_01", Vector((cx_, (blo.y + bhi.y) / 2, bhi.z)), Vector((cx_, (blo.y + bhi.y) / 2, blo.z)), 0.035 * S, 0.035 * S, kit["bonec"])

if "beak" in ex:                                 # a plague doctor's mask: a long curved beak forward and down, two round green lenses
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    base = Vector((c.x, lo.y + half.y * 0.25, c.z - half.z * 0.1))
    mid_ = base + Vector((0, -half.y * 0.9, -half.z * 0.35))
    tip = base + Vector((0, -half.y * 1.6, -half.z * 0.95))
    seg("beak0", "head", base, mid_, half.x * 0.42, half.x * 0.26, kit["beak"])
    seg("beak1", "head", mid_, tip, half.x * 0.26, half.x * 0.04, kit["beak"])
    for sg in (1, -1):
        lp = Vector((c.x + sg * half.x * 0.42, lo.y + half.y * 0.15, c.z + half.z * 0.2))
        o = prim("sphere", "lensrim%d" % sg, (0.25, 0.2, 0.12), 0.8)
        hang(o, "head", trs(lp + Vector((0, half.y * 0.04, 0)), (0, 0, 0), (half.x * 0.27, half.y * 0.08, half.z * 0.24)))
        lit("lens%d" % sg, "head", kit["lens"], lp - Vector((0, half.y * 0.03, 0)), (half.x * 0.19, half.y * 0.05, half.z * 0.17), 6.0)

if "vials" in ex:                                # green vials of poison on the belt, glowing
    lo, hi = bbox(["belly"])
    for k, ang_ in enumerate((-50, -15, 30)):
        r_ = math.radians(ang_)
        p = Vector((math.sin(r_) * (hi.x - lo.x) * 0.62, (lo.y + hi.y) / 2 - math.cos(r_) * (hi.y - lo.y) * 0.64, marks["hip"] + 0.03 * S))
        lit("vial%d" % k, "spine_01", kit["lens"], p, (0.025 * S, 0.025 * S, 0.045 * S), 5.0)
        o = prim("cube", "cork%d" % k, LEATHER)
        hang(o, "spine_01", trs(p + Vector((0, 0, 0.05 * S)), (0, 0, 0), (0.016 * S, 0.016 * S, 0.012 * S)))

if "boneorbit" in ex:                            # shards of bone hanging in the air round a wraith's head and shoulders: what it throws
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    for k in range(5):
        a_ = 2 * math.pi * k / 5 + 0.4
        p = Vector((c.x + math.cos(a_) * half.x * 2.3, c.y + math.sin(a_) * half.y * 1.6, c.z + half.z * (0.2 + 0.5 * (k % 2))))
        q = p + Vector((math.cos(a_ + 1.2) * 0.06 * S, math.sin(a_ + 1.2) * 0.06 * S, 0.1 * S))
        seg("orbit%d" % k, "head", p, q, 0.022 * S, 0.003 * S, kit["bonec"])
