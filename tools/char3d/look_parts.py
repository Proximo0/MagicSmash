"""The looks route for heroes (README "Looks"); exec'd by build_hero.py inside its globals when PARTS is set.

A hero's figure is three pictures the game lays over each other by her look: her BODY in her class's outfit (no head,
no cloak: every frame of every action), her HEAD (one tile per way the head is turned: bare, and what each hair, face
and headgear choice changes on it) and her CLOAK (one tile per way the chest is turned). The body frames say where
the head and chest joints are and how they are turned; looks_post.py picks the nearest tile for each frame.

    PARTS=body    the class kit without head pieces or cape; writes <action>_<i>.png, _id.png, _hf.png (which pixels
                  the head is in front of) and anchors.json (per frame: joint px and turn of head and chest)
    PARTS=heads   BUCKETS=<json>: the head alone, turned each way in the list: bare, each hair, each face, the kit's
                  headgear (ONLY=gear renders just bare and gear)
    PARTS=cloaks  BUCKETS=<json>: each cloak alone, turned each way the chest is
Uses build_hero's helpers: prim, hang, trs, seg, bbox, bw, marks, S, kit, ex, material.
"""
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Quaternion

HAIR_GREY, CLOAK_GREY = (0.3, 0.3, 0.3), (0.3, 0.3, 0.3)
RACE_PARTS = ("brow", "eye", "ear", "jaw", "tusk", "elfear", "horn", "tail")
HAIRS = ["cropped", "long", "topknot", "crest", "braid", "wild", "tonsure"]
FACES = ["moustache", "beard", "longbeard", "paint", "patch", "mask"]
CLOAKS = ["cape", "cloak", "ragged"]


def _on(o, bone):
    return o.type == "MESH" and o.parent is dst and o.parent_type == "BONE" and o.parent_bone == bone


head_objs = [o for o in bpy.data.objects if _on(o, "head")]
race_objs = [o for o in head_objs if o.name.startswith(RACE_PARTS)]
gear_objs = [o for o in head_objs if o not in race_objs]
VARIANTS = {}                                    # name -> the objects shown for it (over the bare head, or alone for a cloak)
HF = []                                          # body: the blobs that say where the head is in front
ANCH = {}                                        # body: action -> per frame {head, back: [x px, y px, qw, qx, qy, qz]}


def _head_face(f):
    votes = [regs[v.index] for v in f.verts]
    return max(set(votes), key=votes.count) == "head"


def cut_body(keep_head):
    """the body without its head (or only its head); the cut is capped so nothing is seen into."""
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if _head_face(f) != keep_head], context="FACES_ONLY")
    bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
    bm.to_mesh(body.data)
    bm.free()


def _hair(nm, kind, loc, rot, scale, col=HAIR_GREY, **kw):
    o = prim(kind, nm, col, 0.0, **kw)
    hang(o, "head", trs(loc, rot, scale))
    return o


if PARTS == "body":
    for o_ in head_objs:
        o_.hide_render = True
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    cut_body(False)
    # Where head pieces are drawn over the body: round the head, and down the front of the chest where a beard hangs.
    o_ = prim("sphere", "headfront", (1, 0, 1))
    hang(o_, "head", trs(c + Vector((0, half.y * 0.05, half.z * 0.1)), (0, 0, 0), (half.x * 1.45, half.y * 1.45, half.z * 1.4)))
    HF.append(o_)
    o_ = prim("sphere", "headfront2", (1, 0, 1))
    hang(o_, "head", trs(Vector((0, lo.y + half.y * 0.1, c.z - half.z * 1.5)), (0, 0, 0), (half.x * 0.9, half.y * 0.75, half.z * 0.9)))
    HF.append(o_)
    for o_ in HF:
        o_.hide_render = True

if PARTS == "heads":
    lo, hi = bbox(["head"])
    c, half = (lo + hi) / 2, (hi - lo) / 2
    eye_z = c.z + half.z * 0.1
    cut_body(True)
    if gear_objs:
        VARIANTS["gear"] = gear_objs
    if E("ONLY") != "gear":
        cap = lambda nm, k=1.0: _hair(nm, "sphere", c + Vector((0, half.y * 0.2, half.z * 0.3)), (-18, 0, 0), (half.x * 1.1 * k, half.y * 1.0 * k, half.z * 0.8 * k))  # noqa: E731
        VARIANTS["hair_cropped"] = [cap("hair_cropped")]
        VARIANTS["hair_long"] = [cap("hair_long"), _hair("hair_long_b", "cone", Vector((0, hi.y - half.y * 0.1, c.z - half.z * 0.9)), (8, 0, 0), (half.x * 0.95, half.y * 0.42, half.z * 1.3), r2=0.7)]
        VARIANTS["hair_topknot"] = [
            _hair("hair_topknot", "sphere", c + Vector((0, half.y * 0.22, half.z * 0.34)), (-18, 0, 0), (half.x * 1.06, half.y * 0.96, half.z * 0.7)),
            _hair("hair_topknot_b", "sphere", c + Vector((0, half.y * 0.5, half.z * 1.2)), (0, 0, 0), (half.x * 0.42, half.y * 0.4, half.z * 0.36))]
        # A crest: one tall fin from the brow over the crown to the nape, the sides shaven.
        VARIANTS["hair_crest"] = [_hair("hair_crest", "sphere", c + Vector((0, half.y * 0.12, half.z * 0.72)), (-12, 0, 0), (half.x * 0.26, half.y * 1.12, half.z * 0.92))]
        # A braid: thick, down between the shoulder blades, a knot at its end.
        VARIANTS["hair_braid"] = [cap("hair_braid"), seg("hair_braid_b", "head", Vector((0, hi.y - half.y * 0.1, c.z - half.z * 0.1)), Vector((0, hi.y + half.y * 0.5, c.z - half.z * 2.1)), half.x * 0.44, half.x * 0.28, HAIR_GREY),
                                  _hair("hair_braid_c", "sphere", Vector((0, hi.y + half.y * 0.52, c.z - half.z * 2.2)), (0, 0, 0), (half.x * 0.34, half.x * 0.34, half.z * 0.3))]
        VARIANTS["hair_wild"] = [_hair("hair_wild", "sphere", c + Vector((0, half.y * 0.28, half.z * 0.28)), (-14, 0, 0), (half.x * 1.42, half.y * 1.32, half.z * 1.08))] + [
            _hair("hair_wild%d" % k_, "sphere", c + Vector((sx_ * half.x * 0.9, half.y * (0.75 + 0.2 * abs(sx_)), half.z * dz_)), (0, 0, 0), (half.x * 0.5, half.y * 0.5, half.z * 0.5))
            for k_, (sx_, dz_) in enumerate(((1, -0.45), (-1, -0.45), (0, -0.7), (0.6, 0.95), (-0.6, 0.95)))]
        # A tonsure: hair round the ears and the nape, the crown bare (a cap of her own skin over the hair).
        VARIANTS["hair_tonsure"] = [cap("hair_tonsure"), _hair("crown", "sphere", c + Vector((0, half.y * 0.12, half.z * 0.7)), (-18, 0, 0), (half.x * 0.86, half.y * 0.8, half.z * 0.48), tuple(SKIN[:3]))]
        # A moustache: a bar under the nose, drooping at both ends.
        VARIANTS["face_moustache"] = [_hair("beard_m", "cube", Vector((0, lo.y + half.y * 0.02, c.z - half.z * 0.38)), (0, 0, 0), (half.x * 0.72, half.y * 0.26, half.z * 0.19))] + [
            _hair("beard_m%d" % k_, "cube", Vector((sx_ * half.x * 0.6, lo.y + half.y * 0.06, c.z - half.z * 0.62)), (0, 0, 0), (half.x * 0.16, half.y * 0.22, half.z * 0.3)) for k_, sx_ in enumerate((1, -1))]
        VARIANTS["face_beard"] = [_hair("beard_s", "sphere", Vector((0, lo.y + half.y * 0.42, c.z - half.z * 0.66)), (0, 0, 0), (half.x * 0.9, half.y * 0.62, half.z * 0.46))]
        # A long beard: full at the chin, down to the chest.
        VARIANTS["face_longbeard"] = [_hair("beard_l", "cone", Vector((0, lo.y + half.y * 0.25, c.z - half.z * 1.3)), (180 - 6, 0, 0), (half.x * 0.9, half.y * 0.6, half.z * 0.95), r2=0.32),
                                      _hair("beard_l2", "sphere", Vector((0, lo.y + half.y * 0.42, c.z - half.z * 0.6)), (0, 0, 0), (half.x * 0.9, half.y * 0.62, half.z * 0.42))]
        # War paint: a band across the eyes, in her second colour.
        VARIANTS["face_paint"] = [_hair("paint", "cube", Vector((0, lo.y + half.y * 0.5, eye_z + half.z * 0.02)), (0, 0, 0), (half.x * 1.03, half.y * 0.56, half.z * 0.15), (0.3, 0.05, 0.05))]
        VARIANTS["face_patch"] = [_hair("patch", "cube", Vector((half.x * 0.62, lo.y + half.y * 0.2, eye_z)), (0, 0, 0), (half.x * 0.42, half.y * 0.26, half.z * 0.2), (0.03, 0.025, 0.02)),
                                  _hair("patch_strap", "cube", c + Vector((0, 0, half.z * 0.28)), (0, 24, 0), (half.x * 1.03, half.y * 1.03, half.z * 0.05), (0.03, 0.025, 0.02))]
        # A cloth mask over nose and mouth, in her second colour.
        VARIANTS["face_mask"] = [_hair("mask", "sphere", Vector((0, lo.y + half.y * 0.5, c.z - half.z * 0.42)), (0, 0, 0), (half.x * 1.02, half.y * 0.66, half.z * 0.5), (0.2, 0.2, 0.22))]
    for o_ in bpy.data.objects:                  # everything that is not on the head is out of these pictures
        if o_.type == "MESH" and o_ is not body and not _on(o_, "head"):
            o_.hide_render = True

if PARTS == "cloaks":
    back_y = max((body.matrix_world @ v.co).y for v, r in zip(body.data.vertices, regs) if r == "chest")
    top = bw("neck_01").z - 0.02 * S
    full = top - marks["knee"]
    for nm_, ln_, wide_, rag_ in (("cape", 0.55, 1.0, 0.0), ("cloak", 1.12, 1.08, 0.0), ("ragged", 1.02, 0.94, 1.0)):
        o_ = prim("grid", "cloak_" + nm_, CLOAK_GREY)
        for v in o_.data.vertices:                # a hanging slab: wider and further from the body towards the hem
            t = (1 - v.co.y) / 2                  # 0 at the collar, 1 at the hem
            d = t * ln_                           # how far down, against collar to knee
            cut = rag_ * (0.16 if int(round((v.co.x + 1) * 2)) % 2 else 0.0) * (1 if t > 0.99 else 0)   # a ragged hem: every other point of it hangs lower
            v.co = Vector((v.co.x * (0.17 + 0.12 * t) * wide_ * S, S * (0.035 + 0.10 * d + 0.06 * d * d), -(t + cut) * full * ln_))
        # Thick: the game draws a cloak behind the body, so only what stands out past her back is ever seen.
        so_ = o_.modifiers.new("thick", "SOLIDIFY")
        so_.thickness = 0.06 * S
        so_.offset = 0.0
        hang(o_, "spine_03", trs(Vector((0, back_y + 0.03 * S, top))))
        VARIANTS["cloak_" + nm_] = [o_]
    for o_ in bpy.data.objects:
        if o_.type == "MESH" and not o_.name.startswith("cloak_"):
            o_.hide_render = True


def mat_role(m):
    """what colours a material in the game: her skin, her hair, her two colours, her cloak, or its own (fixed)."""
    base = m.name.split(".")[0]
    for slot in ("a", "b"):
        if any(base == n or (n.endswith("*") and base.startswith(n[:-1])) for n in kit.get("dye", {}).get(slot, [])):
            return "dye_" + slot
    if base in ("paint", "mask"):
        return "dye_b"
    if base.startswith(("hair", "beard")):
        return "hair"
    if base.startswith("cloak_"):
        return "cloak"
    if base.startswith("headfront"):
        return "front"
    b = m.node_tree.nodes.get("Principled BSDF")
    if b and not b.inputs["Base Color"].links and all(abs(b.inputs["Base Color"].default_value[k] - SKIN[k]) < 1e-4 for k in range(3)):
        return "skin"
    return ""


def mats_json():
    """one row per material id of the id pictures: its name, its colour key, what colours it."""
    rows = []
    for k, m in enumerate(ID_MATS):
        b = m.node_tree.nodes.get("Principled BSDF")
        if b and not b.inputs["Base Color"].links:
            col = b.inputs["Base Color"].default_value
            em = b.inputs["Emission Strength"].default_value
            key = "%.3f,%.3f,%.3f,%.1f,%d" % (col[0], col[1], col[2], b.inputs["Metallic"].default_value, round(em))
        else:
            key = "tex:" + m.name.split(".")[0]
        rows.append({"id": k + 1, "name": m.name, "key": key, "role": mat_role(m)})
    json.dump(rows, open(os.path.join(out, "mats.json"), "w"))


def _joint(bone):
    """a joint on the picture and how its bone is turned from rest, as the camera sees it: [x px, y px, qw, qx, qy, qz]."""
    pb = dst.pose.bones[bone]
    u = world_to_camera_view(sc, cam, dst.matrix_world @ pb.head)
    q_pose = (dst.matrix_world @ pb.matrix).to_quaternion()
    q_rest = (dst.matrix_world @ dst.data.bones[bone].matrix_local).to_quaternion()
    g = pivot.matrix_world.to_quaternion().inverted() @ (q_pose @ q_rest.inverted())
    return [u.x * res, (1 - u.y) * res, g.w, g.x, g.y, g.z]


def parts_frame(name, i):
    """body: write down this frame's joints, and render which pixels the head is in front of."""
    vl.update()
    ANCH.setdefault(name, []).append({"head": _joint("head"), "back": _joint("spine_03")})
    for o in HF:
        o.hide_render = False
    id_mode(True)
    sc.render.filepath = os.path.join(out, "%s_%02d_hf.png" % (name, i))
    bpy.ops.render.render(write_still=True)
    id_mode(False)
    for o in HF:
        o.hide_render = True


def parts_tiles():
    """heads, cloaks: the part alone, its joint at the picture's middle, turned each way of the bucket list."""
    bone = "head" if PARTS == "heads" else "spine_03"
    buckets = json.load(open(E("BUCKETS")))["head" if PARTS == "heads" else "back"]
    half_px = int(E("TILE", "80" if PARTS == "heads" else "176"))      # raw px each side of the joint (a multiple of 4)
    if not VARIANTS:                             # ONLY=gear and a class with a bare head: nothing to render
        json.dump({"tile": half_px // 2, "variants": [], "buckets": len(buckets), "part": PARTS}, open(os.path.join(out, "meta.json"), "w"))
        return
    for _ob, cp, *_rest in held:
        cp.hide_render = True
    for pb in dst.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    for bn, k in dict(kit.get("bulk", {}), **({"spine_02": 1.2} if RACE == "dwarf" else {})).items():
        dst.pose.bones[bn].scale = tuple(k) if isinstance(k, (tuple, list)) else (k, k, k)
    vl.update()
    m0 = dst.matrix_world.copy()
    p0 = pivot.matrix_world.to_quaternion()
    sc.render.use_border = True
    sc.render.use_crop_to_border = True
    sc.render.border_min_x = sc.render.border_min_y = (res / 2 - half_px) / res
    sc.render.border_max_x = sc.render.border_max_y = (res / 2 + half_px) / res
    target = Vector((0, 0, cz))
    names = [n for n in VARIANTS if not E("VARIANT") or n in E("VARIANT").split(",")]
    every = [o for objs in VARIANTS.values() for o in objs]
    for b, g in enumerate(buckets):
        if E("BUCKET_FROM") and b < int(E("BUCKET_FROM")):
            continue
        dst.matrix_world = (p0 @ Quaternion(g)).to_matrix().to_4x4() @ m0
        vl.update()
        dst.matrix_world = Matrix.Translation(target - dst.matrix_world @ dst.pose.bones[bone].head) @ dst.matrix_world
        vl.update()
        for vn in ([""] if PARTS == "heads" else []) + names:
            shown = VARIANTS.get(vn, [])
            for o in every:
                o.hide_render = o not in shown
            helm = any(o.name.split(".")[0] == "helm" for o in shown)
            for o in race_objs:                   # nothing of the face sticks out through a great helm: ears, horns, tusks
                o.hide_render = helm
            sc.render.filepath = os.path.join(out, "%s_b%02d.png" % (vn or "bare", b))
            bpy.ops.render.render(write_still=True)
            id_mode(True)
            sc.render.filepath = os.path.join(out, "%s_b%02d_id.png" % (vn or "bare", b))
            bpy.ops.render.render(write_still=True)
            id_mode(False)
    json.dump({"tile": half_px // 2, "variants": names, "buckets": len(buckets), "part": PARTS}, open(os.path.join(out, "meta.json"), "w"))
