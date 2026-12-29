"""Extra parts for the night creatures (werewolf, vampire, ghost); exec'd by build_hero.py inside its globals, after
boss_extras.py. Everything here uses build_hero's helpers: prim, hang, trs, seg, lit, bbox, bw, marks, S, kit, ex."""

if "wolfhead" in ex:                             # a wolf's head on the man's neck: long muzzle, open jaw with fangs, lit eyes, tall ears, a ruff
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    fur, dark = kit["fur"], kit["fur_dark"]
    o = prim("sphere", "wskull", fur)
    hang(o, "head", trs(c + Vector((0, half.y * 0.1, half.z * 0.05)), (0, 0, 0), (half.x * 1.12, half.y * 1.15, half.z * 1.05)))
    seg("wmuzzle", "head", c + Vector((0, -half.y * 0.4, -half.z * 0.02)), c + Vector((0, -half.y * 2.3, -half.z * 0.4)), half.x * 0.72, half.x * 0.4, fur)
    o = prim("sphere", "wnose", (0.02, 0.02, 0.02))
    hang(o, "head", trs(c + Vector((0, -half.y * 2.32, -half.z * 0.36)), (0, 0, 0), (half.x * 0.34, half.y * 0.22, half.z * 0.22)))
    seg("wmaw", "head", c + Vector((0, -half.y * 0.7, -half.z * 0.5)), c + Vector((0, -half.y * 1.9, -half.z * 0.74)), half.x * 0.4, half.x * 0.22, (0.3, 0.02, 0.03))
    seg("wjaw", "head", c + Vector((0, -half.y * 0.5, -half.z * 0.7)), c + Vector((0, -half.y * 1.95, -half.z * 1.08)), half.x * 0.5, half.x * 0.26, dark)
    for sg in (1, -1):
        lit("weye%d" % sg, "head", kit["eye"], Vector((sg * half.x * 0.82, c.y - half.y * 0.74, c.z + half.z * 0.3)), (half.x * 0.3, half.y * 0.2, half.z * 0.17), 6.0)
        seg("wear%d" % sg, "head", c + Vector((sg * half.x * 0.62, half.y * 0.3, half.z * 0.7)), c + Vector((sg * half.x * 1.2, half.y * 0.8, half.z * 2.15)), half.x * 0.44, half.x * 0.05, dark)
        o = prim("cone", "wfang%d" % sg, BONE)
        hang(o, "head", trs(c + Vector((sg * half.x * 0.3, -half.y * 1.9, -half.z * 0.72)), (180, 0, 0), (half.x * 0.11, half.x * 0.11, half.z * 0.24)))
        seg("wruff%d" % sg, "head", c + Vector((sg * half.x * 0.8, half.y * 0.1, -half.z * 0.3)), c + Vector((sg * half.x * 1.55, half.y * 1.1, -half.z * 0.95)), half.x * 0.5, half.x * 0.06, fur)

if "mane" in ex:                                 # a ridge of fur from the crown down the neck to the shoulder blades
    lo, hi = bbox(["head"])
    clo, chi = bbox(["chest"])
    a_ = Vector((0, hi.y - 0.01 * S, hi.z - 0.03 * S))
    b_ = Vector((0, chi.y, marks["chest"] - 0.06 * S))
    for k in range(6):
        t = k / 5
        p0 = a_.lerp(b_, t)
        seg("mane%d" % k, "head" if k < 2 else "spine_03", p0 + Vector((0, -0.03 * S, 0)), p0 + Vector((0, 0.11 * S, (0.07 - 0.05 * t) * S)), 0.065 * S, 0.008 * S, kit["fur_dark"])

if "wolftail" in ex:                             # a bushy tail from the base of the spine: out, then down, thickest past the middle
    lo, hi = bbox(["hips"])
    p0 = Vector((0, hi.y - 0.03 * S, marks["hip"] + 0.06 * S))
    pts = [p0, p0 + Vector((0, 0.14, 0.01)) * S, p0 + Vector((0, 0.29, -0.09)) * S, p0 + Vector((0, 0.4, -0.27)) * S, p0 + Vector((0, 0.43, -0.48)) * S]
    rad = [0.04, 0.075, 0.088, 0.062, 0.008]
    for k in range(4):
        seg("wtail%d" % k, "pelvis", pts[k], pts[k + 1], rad[k] * S, rad[k + 1] * S, kit["fur"] if k < 3 else kit["fur_dark"])

if "tufts" in ex:                                # shag: on the shoulders, the forearms, the calves, a pale ruff down the chest
    clo, chi = bbox(["chest"])
    for s_, sg in (("l", 1), ("r", -1)):
        sh, el, hand = bw("upperarm_" + s_), bw("lowerarm_" + s_), bw("hand_" + s_)
        seg("tuft_sh_" + s_, "clavicle_" + s_, sh + Vector((0, 0.01 * S, 0.02 * S)), sh + Vector((sg * 0.1, 0.08, 0.1)) * S, 0.075 * S, 0.008 * S, kit["fur_dark"])
        seg("tuft_sh2_" + s_, "clavicle_" + s_, sh + Vector((sg * 0.03 * S, 0.02 * S, 0.0)), sh + Vector((sg * 0.15, 0.07, 0.01)) * S, 0.06 * S, 0.006 * S, kit["fur"])
        for k, t in enumerate((0.15, 0.5)):
            q_ = el.lerp(hand, t)
            seg("tuft_arm_%s%d" % (s_, k), "lowerarm_" + s_, q_, q_ + Vector((sg * 0.03, 0.12, 0.0)) * S, 0.055 * S, 0.005 * S, kit["fur"])
        knee, foot = bw("calf_" + s_), bw("foot_" + s_)
        q_ = knee.lerp(foot, 0.3)
        seg("tuft_calf_" + s_, "calf_" + s_, q_, q_ + Vector((0, 0.13, -0.04)) * S, 0.06 * S, 0.005 * S, kit["fur"])
    for k, (dx, dz) in enumerate(((0.0, 0.0), (0.07, 0.04), (-0.07, 0.04), (0.0, -0.11))):
        q_ = Vector((dx * S, clo.y + 0.02 * S, marks["chest"] + dz * S))
        seg("tuft_chest%d" % k, "spine_03", q_, q_ + Vector((0, -0.07, -0.1)) * S, 0.065 * S, 0.006 * S, kit["fur_pale"])

if "claws" in ex:                                # three long claws on each hand, along the fingers
    for s_ in "lr":
        hand = bw("hand_" + s_)
        for k, f_ in enumerate(("index", "middle", "ring")):
            tip = bw("%s_03_%s" % (f_, s_))
            d_ = (tip - hand).normalized()
            seg("claw_%s%d" % (s_, k), "hand_" + s_, tip - d_ * 0.01 * S, tip + d_ * 0.13 * S + Vector((0, -0.02 * S, -0.02 * S)), 0.02 * S, 0.003 * S, kit.get("claw", BONE))

if "vampface" in ex:                             # a pale face under slicked hair: a widow's peak, lit eyes, long pointed ears
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("cone", "peak", kit["hair"])
    hang(o, "head", trs(Vector((0, lo.y + half.y * 0.12, c.z + half.z * 0.56)), (180 + 14, 0, 0), (half.x * 0.42, half.y * 0.22, half.z * 0.28)))
    for sg in (1, -1):
        lit("veye%d" % sg, "head", kit["eye"], Vector((sg * half.x * 0.74, lo.y + half.y * 0.46, c.z + half.z * 0.1)), (half.x * 0.27, half.y * 0.2, half.z * 0.1), 7.0)
        seg("vear%d" % sg, "head", c + Vector((sg * half.x * 0.95, half.y * 0.15, half.z * 0.05)), c + Vector((sg * half.x * 1.5, half.y * 0.75, half.z * 0.9)), half.x * 0.24, half.x * 0.03, kit["skin"]["head"])

if "cloak" in ex:                                # a long cape to the ankles, dark outside and lined: wide, so its lining shows past the legs
    back_y = max((body.matrix_world @ v.co).y for v, r in zip(body.data.vertices, regs) if r == "chest")
    top = bw("neck_01").z - 0.02 * S
    length = top - 0.12 * S
    for nm, col_, off, wide in (("cloak", kit["cloak"][0], 0.0, 1.0), ("cloak_lining", kit["cloak"][1], -0.02 * S, 0.93)):
        o = prim("grid", nm, col_)
        for v in o.data.vertices:
            t = (1 - v.co.y) / 2                  # 0 at the collar, 1 at the hem
            wrap = v.co.x * v.co.x                # the edges come forward round the shoulders
            v.co = Vector((v.co.x * (0.2 + 0.2 * t) * S * wide, 0.02 * S + 0.2 * S * t * t - 0.13 * S * wrap * (1 - 0.6 * t) + off, -t * length * (0.97 if nm != "cloak" else 1.0)))
        so = o.modifiers.new("thick", "SOLIDIFY")
        so.thickness = 0.016
        hang(o, "spine_03", trs(Vector((0, back_y + 0.04 * S, top))))

if "collar" in ex:                               # a high collar standing round the back of the head, tallest behind it, lined
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    base_z = bw("neck_01").z - 0.01 * S
    for nm, col_, grow in (("collar", kit["collar"][0], 1.0), ("collar_lining", kit["collar"][1], 0.9)):
        o = prim("grid", nm, col_)
        for v in o.data.vertices:
            a_ = v.co.y * math.radians(82)        # round the back only (0 is straight behind the head): the face shows from the side
            t = (v.co.x + 1) / 2                  # 0 on the shoulders, 1 at the rim
            r_ = half.x * (1.3 + 0.85 * t) * grow
            v.co = Vector((r_ * math.sin(a_), r_ * math.cos(a_), half.z * (1.75 - 0.55 * abs(v.co.y)) * t * (0.96 if grow < 1 else 1.0)))
        so = o.modifiers.new("thick", "SOLIDIFY")
        so.thickness = 0.014
        hang(o, "spine_03", trs(Vector((c.x, c.y + half.y * 0.15, base_z))))

if "ghosthood" in ex:                            # a shroud's hood set back on the head: the face is a dark hollow with two lights in it
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    o = prim("sphere", "ghood", kit["shroud"])
    hang(o, "head", trs(c + Vector((0, half.y * 0.42, half.z * 0.12)), (-8, 0, 0), (half.x * 1.3, half.y * 1.3, half.z * 1.32)))
    seg("ghood_tail", "head", c + Vector((0, half.y * 0.9, half.z * 0.9)), c + Vector((0, half.y * 2.6, -half.z * 0.5)), half.x * 0.7, half.x * 0.05, kit["shroud"])
    o = prim("sphere", "gface", (0.0, 0.0, 0.0))
    hang(o, "head", trs(c + Vector((0, -half.y * 0.38, -half.z * 0.02)), (0, 0, 0), (half.x * 0.98, half.y * 0.82, half.z * 1.0)))
    seg("gjaw", "head", c + Vector((0, -half.y * 0.5, -half.z * 0.7)), c + Vector((0, -half.y * 0.75, -half.z * 1.5)), half.x * 0.62, half.x * 0.18, (0.0, 0.0, 0.0))
    for sg in (1, -1):
        lit("geye%d" % sg, "head", kit["lantern"], Vector((sg * half.x * 0.72, lo.y + half.y * 0.2, c.z + half.z * 0.12)), (half.x * 0.3, half.y * 0.24, half.z * 0.2), 10.0)

if "shroud" in ex:                               # the sheet over the body: a loose bell from the shoulders to the hips, loose upper sleeves
    clo, chi = bbox(["chest", "belly", "hips"])
    top = bw("neck_01").z + 0.01 * S
    bot = marks["hip"] + 0.02 * S
    o = prim("cone", "shroud", kit["shroud"], 0.0, r2=0.62)
    hang(o, "spine_02", trs(Vector((0, (clo.y + chi.y) / 2 + 0.01 * S, (top + bot) / 2)), (0, 0, 0), ((chi.x - clo.x) * 0.5, (chi.y - clo.y) * 0.72, (top - bot) / 2)))
    for s_ in "lr":
        sh, el = bw("upperarm_" + s_), bw("lowerarm_" + s_)
        seg("shroud_arm_" + s_, "upperarm_" + s_, sh, el, 0.085 * S, 0.07 * S, kit["shroud"])

if "sleeves" in ex:                              # long ragged sleeves that hide the hands: wider at the cuff, three tongues of cloth past it
    for s_ in "lr":
        el, hand = bw("lowerarm_" + s_), bw("hand_" + s_)
        d_ = (hand - el).normalized()
        end = hand + d_ * 0.16 * S
        seg("sleeve_" + s_, "lowerarm_" + s_, el - d_ * 0.03 * S, end, 0.05 * S, 0.1 * S, kit["shroud"])
        for k in range(3):
            a_ = 2 * math.pi * k / 3
            off = Vector((math.cos(a_), 0, math.sin(a_))) * 0.06 * S
            seg("sleeve_%s_rag%d" % (s_, k), "lowerarm_" + s_, end + off - d_ * 0.02 * S, end + off * 0.6 + d_ * (0.13 + 0.05 * k) * S, 0.045 * S, 0.004 * S, kit["shroud"])

if "ghosttail" in ex:                            # no legs: the shroud narrows below the waist to a wisp that trails behind
    lo, hi = bbox(["hips"])
    p0 = Vector((0, (lo.y + hi.y) / 2, marks["hip"] + 0.1 * S))
    pts = [p0, p0 + Vector((0, 0.04, -0.3)) * S, p0 + Vector((0, 0.15, -0.56)) * S, p0 + Vector((0, 0.33, -0.74)) * S, p0 + Vector((0, 0.52, -0.8)) * S]
    rad = [(hi.x - lo.x) * 0.56, 0.15 * S, 0.1 * S, 0.055 * S, 0.006 * S]
    for k in range(4):
        seg("gtail%d" % k, "pelvis", pts[k], pts[k + 1], rad[k], rad[k + 1], kit["shroud"])
    for k in range(5):                            # rags off the first length
        a_ = 2 * math.pi * (k + 0.5) / 5
        q_ = pts[1] + Vector((math.cos(a_) * 0.13 * S, math.sin(a_) * 0.1 * S, 0.06 * S))
        seg("grag%d" % k, "pelvis", q_, q_ + Vector((math.cos(a_) * 0.04, 0.05 + 0.03 * (k % 2), -0.2 - 0.05 * (k % 3))) * S, 0.05 * S, 0.004 * S, kit["shroud"])

if isinstance(kit.get("glow"), float):                              # a thing that is its own light: every unlit surface glows a little in its own colour
    for m_ in bpy.data.materials:
        b_ = m_.node_tree.nodes.get("Principled BSDF") if m_.use_nodes else None
        if b_ and b_.inputs["Emission Strength"].default_value == 0.0:
            b_.inputs["Emission Color"].default_value = b_.inputs["Base Color"].default_value
            b_.inputs["Emission Strength"].default_value = kit["glow"]
