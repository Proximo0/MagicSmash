"""Gear layers for heroes (29 Dec 2026); exec'd by build_hero.py inside its globals when PARTS=body, after MESHES.

A hero in the game is her BODY (her race's body in her class's base colours, her shield, no outfit, no weapon), then
the layer of the armour SET she wears (0 her class's own outfit, or CLOTH, LEATHER, MAIL, PLATE of gear_sets.py),
then the layer of her WEAPON (its place in her class's grip list, realm_core::tables::arms CLASS_ARMS; 0 her own).
Every layer is rendered with the same poses and frames as the body, the body as a holdout so only what is in front
of it is kept: drawn over the body in that order they fit it exactly in every frame.

    LAYER=base          the body alone (and her shield): <action>_<i>.png, _id, _hf and anchors.json as PARTS=body
    LAYER=set [SET=x]   the set's pieces alone (no SET: the class kit's own), body and shield as holdouts
    LAYER=weapon [WEAPON=kind]   the weapon alone (no WEAPON: the class kit's own), body, shield and the class
                        kit's outfit as holdouts
Uses build_hero's helpers: prim, hang, trs, bw, bbox, marks, S, kit, ex, material, held, body, HF, _prism.
"""

LAYER = E("LAYER", "")

# ---- the set pieces of gear_sets.py that build_hero's extras do not have
if any(e.startswith("set_") for e in ex):
    _clo, _chi = bbox(["chest"])
    _cm = (_clo + _chi) / 2
    _cfy = _clo.y
    if "set_mantle" in ex:                       # a round shoulder mantle over the robe, to the elbows
        o = prim("cone", "set_mantle", kit.get("mantle", (0.1, 0.08, 0.07)), 0.0, r2=0.52)
        hang(o, "spine_03", trs(Vector((0, _cm.y, _chi.z - 0.035 * S)), (0, 0, 0), ((_chi.x - _clo.x) * 0.86, (_chi.y - _clo.y) * 0.9, 0.085 * S)))
    if "set_cuffs" in ex:                        # wide cuffs at the wrists: the robe's sleeves flare
        for s_ in "lr":
            lw = bw("lowerarm_" + s_)
            o = prim("cone", "set_cuff_" + s_, (0.3, 0.25, 0.2), 0.0, r2=1.35)
            hang(o, "lowerarm_" + s_, trs(lw + (bw("hand_" + s_) - lw) * 0.78, (0, 0, 0), (0.06 * S, 0.06 * S, 0.035 * S)))
    if "set_collar" in ex:                       # a high leather collar standing round the neck
        o = prim("cone", "set_collar", kit.get("collar", (0.06, 0.04, 0.03)), 0.0, r2=1.2)
        hang(o, "spine_03", trs(Vector((0, _cm.y, _chi.z + 0.01 * S)), (0, 0, 0), ((_chi.x - _clo.x) * 0.42, (_chi.y - _clo.y) * 0.62, 0.06 * S)))
    if "set_studs" in ex:                        # brass studs down the jerkin's front
        for k_ in range(4):
            o = prim("sphere", "set_stud%d" % k_, (0.62, 0.48, 0.2), 1.0)
            hang(o, "spine_03", trs(Vector((0.02 * S, _cfy - 0.03 * S, marks["chest"] + (0.06 - 0.07 * k_) * S)), (0, 0, 0), (0.012 * S,) * 3))
    if "set_mailcollar" in ex:                   # a mail cape over the shoulders, its edge in her second colour
        o = prim("cone", "set_mailcollar", MAIL, 0.6, r2=0.5)
        hang(o, "spine_03", trs(Vector((0, _cm.y, _chi.z - 0.03 * S)), (0, 0, 0), ((_chi.x - _clo.x) * 0.66, (_chi.y - _clo.y) * 0.84, 0.055 * S)))
        o = prim("cone", "set_trim", (0.3, 0.25, 0.2), 0.0, r2=1.0)
        hang(o, "spine_03", trs(Vector((0, _cm.y, _chi.z - 0.085 * S)), (0, 0, 0), ((_chi.x - _clo.x) * 0.67, (_chi.y - _clo.y) * 0.85, 0.01 * S)))
    if "set_sash" in ex:                         # a sash across the breastplate in her first colour
        o = prim("cube", "set_sash", (0.3, 0.05, 0.05))
        hang(o, "spine_03", trs(Vector((0, _cfy - 0.035 * S, marks["chest"] - 0.02 * S)), (0, -38, 0), (0.036 * S, 0.014 * S, 0.21 * S)))


# ---- the weapon kinds' meshes: along +Z, the grip at the origin, in the pack sword's size (as `_hammer`)
def _bar(bm, p0, p1, w, d):
    """a box from p0 to p1 (in the x-z plane), w across and d deep."""
    c_ = (Vector(p0) + Vector(p1)) / 2
    dz = Vector(p1) - Vector(p0)
    ang = math.atan2(dz.x, dz.z)
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation(c_) @ Matrix.Rotation(ang, 4, "Y") @ Matrix.Diagonal((w, d, dz.length, 1)))


def _kinded(name, parts, metal_from):
    """a mesh of bmesh `parts` (a function filling bm), its faces above `metal_from` (a test on the face centre) steel."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    parts(bm)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material(name + "_grip", LEATHER))
    me.materials.append(material(name + "_steel", STEEL_L, 1.0))
    for p_ in me.polygons:
        p_.material_index = 1 if metal_from(p_.center) else 0
    return me


def _sword():
    def parts(bm):
        bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.05, radius2=0.045, depth=0.42, matrix=Matrix.Translation((0, 0, -0.09)))
        bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=5, radius=0.075, matrix=Matrix.Translation((0, 0, -0.33)))
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 0.14)) @ Matrix.Diagonal((0.56, 0.09, 0.07, 1)))
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 0.78)) @ Matrix.Diagonal((0.15, 0.04, 1.2, 1)))
        bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=0.1, radius2=0.0, depth=0.22, matrix=Matrix.Translation((0, 0, 1.49)) @ Matrix.Diagonal((1, 0.3, 1, 1)))
    return _kinded("k_sword", parts, lambda c_: c_.z > 0.1 or c_.z < -0.27)


def _cleaver():
    def parts(bm):
        bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.05, radius2=0.045, depth=1.4, matrix=Matrix.Translation((0, 0, 0.38)))
        _prism(bm, [(-0.02, 0.62), (-0.42, 0.5), (-0.62, 0.78), (-0.44, 1.12), (-0.02, 1.0)], -0.035, 0.035)
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0.06, 0, 0.84)) @ Matrix.Diagonal((0.14, 0.07, 0.16, 1)))
    return _kinded("k_cleaver", parts, lambda c_: c_.x < -0.06 or c_.x > 0.03)


def _dirk():
    def parts(bm):
        bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.045, radius2=0.04, depth=0.3, matrix=Matrix.Translation((0, 0, -0.06)))
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 0.12)) @ Matrix.Diagonal((0.3, 0.07, 0.06, 1)))
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 0.47)) @ Matrix.Diagonal((0.13, 0.035, 0.62, 1)))
        bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=0.09, radius2=0.0, depth=0.16, matrix=Matrix.Translation((0, 0, 0.86)) @ Matrix.Diagonal((1, 0.3, 1, 1)))
    return _kinded("k_dirk", parts, lambda c_: c_.z > 0.08)


def _spear():
    def parts(bm):
        bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.045, radius2=0.04, depth=3.5, matrix=Matrix.Translation((0, 0, 0.45)))
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 2.25)) @ Matrix.Diagonal((0.1, 0.1, 0.16, 1)))
        _prism(bm, [(0.0, 2.3), (0.15, 2.55), (0.0, 3.05), (-0.15, 2.55)], -0.03, 0.03)
        for sg in (1, -1):                        # a crossbar under the blade (a boar spear's lugs)
            bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((sg * 0.1, 0, 2.18)) @ Matrix.Diagonal((0.14, 0.05, 0.04, 1)))
    return _kinded("k_spear", parts, lambda c_: c_.z > 2.1)


def _longbow():
    """a longbow in the pack crossbow's frame (it shoots toward -y): limbs up and down along z, bellied forward, a string."""
    def parts(bm):
        n_ = 8
        pts = [(0.0 - 0.0, -0.26 * (1 - (t_ / n_ * 2 - 1) ** 2) + 0.08 * (t_ / n_ * 2 - 1) ** 2, 1.0 * (t_ / n_ * 2 - 1)) for t_ in range(n_ + 1)]
        for a_, b_ in zip(pts, pts[1:]):
            c_ = (Vector(a_) + Vector(b_)) / 2
            d_ = Vector(b_) - Vector(a_)
            ang = math.atan2(-d_.y, d_.z)
            bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation(c_) @ Matrix.Rotation(ang, 4, "X") @ Matrix.Diagonal((0.07, 0.06, d_.length * 1.08, 1)))
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0.08, 0)) @ Matrix.Diagonal((0.016, 0.016, 2.0, 1)))
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, -0.27, 0)) @ Matrix.Diagonal((0.1, 0.1, 0.22, 1)))
    me = _kinded("k_longbow", parts, lambda c_: c_.y > 0.05)
    me.materials[0] = material("k_longbow_wood", (0.22, 0.13, 0.06))
    me.materials[1] = material("k_longbow_string", BONE)
    return me


def _scythe_kind():
    me = _scythe()
    me.transform(Matrix.Rotation(-math.radians(float(E("SC_DEG", "-90"))), 4, E("SC_AX", "X")))   # undo the harvester's hold turn
    return me


MESHES.update({"k_sword": _sword, "k_cleaver": _cleaver, "k_dirk": _dirk, "k_spear": _spear, "k_longbow": _longbow, "k_scythe": _scythe_kind})
# A kind as each class holds it: our mesh and its scale (the class kit's own weapon keeps the kit's spec).
KIND_MESH = {
    "dirk": ("k_dirk", (0.5, 0.5, 0.6)), "sword": ("k_sword", (0.42, 0.6, 0.74)), "cleaver": ("k_cleaver", (0.55, 0.55, 0.68)),
    "mace": ("mace", (0.6, 0.6, 0.72)), "staff": ("crystalstaff", (0.65, 0.65, 0.7)), "censer": ("censerstaff", (0.65, 0.65, 0.7)),
    "scythe": ("k_scythe", (0.62, 0.62, 0.6)), "spear": ("k_spear", (0.62, 0.62, 0.54)), "longbow": ("k_longbow", (0.6, 0.6, 0.6)),
}
if E("WEAPON") and E("WEAPON") in KIND_MESH:
    for wn_, spec_ in list(kit["weapons"].items()):
        if spec_[0] == "hand_r":
            mesh_, sc_ = KIND_MESH[E("WEAPON")]
            import gear_sets as _gs
            sc_ = tuple(v * _gs.ARM_FIT.get((kit_name, E("WEAPON")), 1.0) for v in sc_)
            kit = dict(kit, weapons=dict(kit["weapons"], **{wn_: ("hand_r", sc_, mesh_)}))


def gear_layer_setup():
    """hide, show and hold out what this layer's picture is not."""
    if not LAYER:
        return
    copies = {cp for _ob, cp, *_r in held}
    main = {cp for _ob, cp, bone, *_r in held if bone == "hand_r"}
    shields = copies - main
    outfit = [o for o in bpy.data.objects if o.type == "MESH" and not o.hide_render and o is not body and o not in copies and o not in HF
              and o.name not in weap]
    if LAYER == "base":
        for o in outfit + list(main):
            o.hide_render = True
    elif LAYER == "set":
        body.is_holdout = True
        for o in shields:
            o.is_holdout = True
        for o in main:
            o.hide_render = True
    elif LAYER == "weapon":
        for o in [body] + outfit + list(shields):
            o.is_holdout = True
    print("gear layer %s: %d outfit pieces, %d weapons, %d shields" % (LAYER, len(outfit), len(main), len(shields)))
