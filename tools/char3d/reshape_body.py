"""A race's body made from another's: the same mesh, rig and weights, its proportions moved (README "Looks").

    python3 -I reshape_body.py -- <in body.glb> <out body.glb> <plan>

The station route (make_body.py, MPFB) makes a body from scratch; this one needs only bpy and a body that exists, so a
new race can be tried where no station is at hand. The mesh keeps its vertices and weights, so every kit, shell and
pose of build_hero.py fits the new body as it fits the old.
A plan (PLANS): `k` the whole body's scale; `legs` and `torso` stretch the heights under the hips and between hips
and neck; then parts are scaled about their joint by their bone weights: `head` (about the neck), `feet` (x, y, z about
the ankle), `hands` (about the wrist), `belly` (x and y about the spine).
"""
import sys

import bpy
from mathutils import Vector

PLANS = {
    # A halfling: 1.14 m against the human's 1.79, a head nearly a human's size on it, short legs, big bare feet.
    "halfling": dict(k=0.62, legs=0.92, torso=1.08, head=1.35, feet=(1.3, 1.4, 1.15), hands=1.2, belly=1.1),
}
FINGERS = ["%s_0%d_%%s" % (f, i) for f in ("index", "middle", "ring", "pinky", "thumb") for i in (1, 2, 3)]

src, out, plan_name = sys.argv[sys.argv.index("--") + 1:]
plan = PLANS[plan_name]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
body = [o for o in bpy.data.objects if o.type == "MESH" and o.parent is arm][0]
for o in list(bpy.data.objects):
    if o is not arm and o is not body:
        bpy.data.objects.remove(o)
bpy.context.view_layer.update()
rest = {b.name: (arm.matrix_world @ b.head_local, arm.matrix_world @ b.tail_local) for b in arm.data.bones}
hip, neck = rest["thigh_l"][0].z, rest["neck_01"][0].z


def heights(p):
    """the legs and the torso stretched, what is over the neck carried along."""
    z = p.z
    if z <= hip:
        z2 = z * plan["legs"]
    elif z <= neck:
        z2 = hip * plan["legs"] + (z - hip) * plan["torso"]
    else:
        z2 = hip * plan["legs"] + (neck - hip) * plan["torso"] + (z - neck)
    return Vector((p.x, p.y, z2))


def scaled(p, pivot, s, w):
    s = Vector((s, s, s)) if isinstance(s, (int, float)) else Vector(s)
    d = p - pivot
    return p + Vector((d.x * (s.x - 1), d.y * (s.y - 1), d.z * (s.z - 1))) * w


# The parts scaled about a joint: (bones and their weight's share, the joint, the scale).
PARTS = [({"head": 1.0, "neck_01": 0.5}, heights(rest["neck_01"][0]), plan["head"])]
for s in "lr":
    PARTS.append(({"foot_" + s: 1.0, "ball_" + s: 1.0}, heights(rest["foot_" + s][0]), plan["feet"]))
    PARTS.append((dict({"hand_" + s: 1.0}, **{f % s: 1.0 for f in FINGERS}), heights(rest["hand_" + s][0]), plan["hands"]))
spine = heights(rest["spine_01"][0])
BELLY = ({"spine_01": 1.0, "pelvis": 0.5}, plan["belly"])


def moved(p, weights):
    """a point of the body with its bone weights {bone: weight}, in the new body."""
    q = heights(p)
    for bones, pivot, s in PARTS:
        w = min(1.0, sum(weights.get(b, 0.0) * share for b, share in bones.items()))
        if w > 0:
            q = scaled(q, pivot, s, w)
    w = min(1.0, sum(weights.get(b, 0.0) * share for b, share in BELLY[0].items()))
    if w > 0:
        q = scaled(q, Vector((spine.x, spine.y, q.z)), (BELLY[1], BELLY[1], 1.0), w)
    return q * plan["k"]


names = {g.index: g.name for g in body.vertex_groups}
mw, mwi = body.matrix_world.copy(), body.matrix_world.inverted()
new = []
for v in body.data.vertices:
    tot = sum(g.weight for g in v.groups) or 1.0
    new.append(moved(mw @ v.co, {names[g.group]: g.weight / tot for g in v.groups}))
low = min(p.z for p in new)                       # her soles on the ground again
for v, p in zip(body.data.vertices, new):
    v.co = mwi @ Vector((p.x, p.y, p.z - low))
body.data.update()

bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
awi = arm.matrix_world.inverted()
for eb in arm.data.edit_bones:
    roll = eb.roll
    h, t = rest[eb.name]
    # A bone's own joint moves with its parent's part (a head's joint sits on the neck), its tip with its own.
    up = eb.parent.name if eb.parent else eb.name
    hq, tq = moved(h, {up: 1.0}), moved(t, {eb.name: 1.0})
    eb.use_connect = False
    eb.head = awi @ Vector((hq.x, hq.y, hq.z - low))
    eb.tail = awi @ Vector((tq.x, tq.y, tq.z - low))
    eb.roll = roll
bpy.ops.object.mode_set(mode="OBJECT")
bpy.context.view_layer.update()
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, export_skins=True, export_yup=True)
print("RESHAPED %s -> %s height %.3f m" % (plan_name, out, body.dimensions.z))
