"""The first town as a tight medieval village: one builder per picture, like town_models.py, rendered by build_town.py.

Every building is seen FACE-ON (turn 0) and stands on the game's own ground: no slab or disc under it. The origin
(0, 0, 0) is the middle of the front wall's foot; the building runs back along +Y. Metres, z up.
A builder returns the render spec plus `anchors`: points the client needs (lit windows, lanterns, fires, chimney tops,
the door), as (kind, x, y, z[, size]). build_town.py projects them into the picture and writes them beside it as
ui_village_<id>.json with the origin's pixel, so the client stands the picture on its plan point exactly.

Style: fieldstone, dark oak frames, dirty plaster, thatch and shingles; warm light only from fire, lamps and windows.
Nothing occult: no runes, skulls or crystal balls."""
import math
import random

import town_lib as L
from town_lib import box, cyl, cone, sph, prim, pyramid, gable, mat, point, lantern, barrel, crate

A = []          # the anchors of the building being built


def anchor(kind, x, y, z, size=1.0):
    A.append((kind, round(x, 3), round(y, 3), round(z, 3), size))


def vmat(name, lo, hi, kind, scale=1.0, emit=0.0, up="z"):
    """The village's own surfaces, laid in courses (town_lib's Voronoi masonry reads as rubble only):
    'shingle' rows of split shingles or slates along the eave (object x) and up the slope (object z);
    'ashlar' dressed stone in courses; 'thatch' strands running down the slope with a dark line at each layer's butt;
    'board' upright boards with dark seams. up='x': the surface is a slab laid along its own x (a roof slope built
    as a tilted box), so the courses and strands follow the object's x and y instead of z and x; up='y': a pent roof (a box tipped about
    x), courses along x stacked along y."""
    ms = L.STATE["mats"]
    if name in ms:
        return ms[name]
    import bpy
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    n = nt.nodes
    b = n["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.8
    tc = n.new("ShaderNodeTexCoord")
    sep = n.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sep.inputs[0])
    lo_l, hi_l = L.lin(lo), L.lin(hi)
    if kind in ("shingle", "ashlar", "board"):
        comb = n.new("ShaderNodeCombineXYZ")
        ax = {"z": ("X", "Z"), "x": ("Y", "X"), "y": ("X", "Y")}[up]
        nt.links.new(sep.outputs[ax[0]], comb.inputs["X"])
        nt.links.new(sep.outputs[ax[1]], comb.inputs["Y"])
        br = n.new("ShaderNodeTexBrick")
        bw, rh, mortar = {"shingle": (0.26, 0.2, 0.012), "ashlar": (0.62, 0.3, 0.028), "board": (0.26, 3.0, 0.02)}[kind]
        br.offset = 0.5
        br.inputs["Scale"].default_value = scale
        br.inputs["Brick Width"].default_value = bw
        br.inputs["Row Height"].default_value = rh
        br.inputs["Mortar Size"].default_value = mortar
        br.inputs["Mortar Smooth"].default_value = 0.0
        br.inputs["Bias"].default_value = 0.0
        br.inputs["Color1"].default_value = (*lo_l, 1)
        br.inputs["Color2"].default_value = (*hi_l, 1)
        br.inputs["Mortar"].default_value = (*[c * 0.3 for c in lo_l], 1)
        nt.links.new(comb.outputs[0], br.inputs["Vector"])
        # a mottle over the courses so no two stones are the same flat tone
        no = n.new("ShaderNodeTexNoise")
        no.inputs["Scale"].default_value = 3.0
        nt.links.new(tc.outputs["Object"], no.inputs["Vector"])
        rp = n.new("ShaderNodeValToRGB")
        rp.color_ramp.elements[0].position = 0.35
        rp.color_ramp.elements[0].color = (0.72, 0.72, 0.72, 1)
        rp.color_ramp.elements[1].position = 0.7
        rp.color_ramp.elements[1].color = (1.12, 1.12, 1.12, 1)
        nt.links.new(no.outputs["Fac"], rp.inputs["Fac"])
        mx = n.new("ShaderNodeMix")
        mx.data_type = "RGBA"
        mx.blend_type = "MULTIPLY"
        mx.inputs[0].default_value = 1.0
        nt.links.new(br.outputs["Color"], mx.inputs[6])
        nt.links.new(rp.outputs["Color"], mx.inputs[7])
        last = mx.outputs[2]
        if kind == "shingle":
            # each course is light at its butt edge and falls into the shadow of the course above it
            mu = n.new("ShaderNodeMath")
            mu.operation = "MULTIPLY"
            mu.inputs[1].default_value = scale / rh
            sy = n.new("ShaderNodeSeparateXYZ")
            nt.links.new(comb.outputs[0], sy.inputs[0])
            nt.links.new(sy.outputs["Y"], mu.inputs[0])
            fr = n.new("ShaderNodeMath")
            fr.operation = "FRACT"
            nt.links.new(mu.outputs[0], fr.inputs[0])
            r2 = n.new("ShaderNodeValToRGB")
            r2.color_ramp.elements[0].position = 0.0
            r2.color_ramp.elements[0].color = (1.12, 1.12, 1.12, 1)
            r2.color_ramp.elements[1].position = 1.0
            r2.color_ramp.elements[1].color = (0.42, 0.42, 0.42, 1)
            mid = r2.color_ramp.elements.new(0.7)
            mid.color = (0.84, 0.84, 0.84, 1)
            nt.links.new(fr.outputs[0], r2.inputs["Fac"])
            m2 = n.new("ShaderNodeMix")
            m2.data_type = "RGBA"
            m2.blend_type = "MULTIPLY"
            m2.inputs[0].default_value = 1.0
            nt.links.new(last, m2.inputs[6])
            nt.links.new(r2.outputs["Color"], m2.inputs[7])
            last = m2.outputs[2]
        nt.links.new(last, b.inputs["Base Color"])
    elif kind == "thatch":
        mp = n.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (0.7, 10.0 * scale, 0.7) if up == "x" else (10.0 * scale, 0.7, 0.7)
        nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
        vo = n.new("ShaderNodeTexVoronoi")
        vo.voronoi_dimensions = "3D"
        vo.feature = "F1"
        vo.inputs["Scale"].default_value = 1.0
        nt.links.new(mp.outputs[0], vo.inputs["Vector"])
        sc = n.new("ShaderNodeSeparateColor")
        nt.links.new(vo.outputs["Color"], sc.inputs[0])
        rp = n.new("ShaderNodeValToRGB")
        rp.color_ramp.elements[0].color = (*lo_l, 1)
        rp.color_ramp.elements[1].color = (*hi_l, 1)
        nt.links.new(sc.outputs[0], rp.inputs["Fac"])
        # layers: a dark line where each layer's butt ends lie, every 0.62 m of height
        mu = n.new("ShaderNodeMath")
        mu.operation = "MULTIPLY"
        mu.inputs[1].default_value = 1.6
        nt.links.new(sep.outputs["X" if up == "x" else "Z"], mu.inputs[0])
        fr = n.new("ShaderNodeMath")
        fr.operation = "FRACT"
        nt.links.new(mu.outputs[0], fr.inputs[0])
        r2 = n.new("ShaderNodeValToRGB")
        r2.color_ramp.elements[0].position = 0.0
        r2.color_ramp.elements[0].color = (0.5, 0.5, 0.5, 1)
        r2.color_ramp.elements[1].position = 0.16
        r2.color_ramp.elements[1].color = (1, 1, 1, 1)
        nt.links.new(fr.outputs[0], r2.inputs["Fac"])
        mx = n.new("ShaderNodeMix")
        mx.data_type = "RGBA"
        mx.blend_type = "MULTIPLY"
        mx.inputs[0].default_value = 1.0
        nt.links.new(rp.outputs["Color"], mx.inputs[6])
        nt.links.new(r2.outputs["Color"], mx.inputs[7])
        nt.links.new(mx.outputs[2], b.inputs["Base Color"])
    if emit:
        b.inputs["Emission Color"].default_value = (*lo_l, 1)
        b.inputs["Emission Strength"].default_value = emit
    ms[name] = m
    return m


def pal():
    P = {}
    P["st"] = mat("v_stone", (66, 62, 62), (116, 108, 100), tex="stone", scale=2.4)
    P["sd"] = mat("v_stone_dk", (44, 42, 46), (78, 74, 74), tex="stone", scale=2.2)
    P["sl"] = mat("v_stone_lt", (92, 88, 84), (140, 132, 120), tex="stone", scale=2.8)
    P["pl"] = mat("v_plaster", (118, 108, 92), (150, 140, 120), tex="stone", scale=0.9, edge=0.86)
    P["pd"] = mat("v_plaster_dk", (92, 84, 74), (120, 110, 96), tex="stone", scale=0.9, edge=0.86)
    P["wd"] = mat("v_oak", (40, 29, 23), (66, 47, 34), tex="plank", scale=3.5)
    P["wl"] = mat("v_oak_lt", (74, 54, 38), (106, 80, 54), tex="plank", scale=3.5)
    P["th"] = vmat("v_thatch", (70, 58, 36), (128, 108, 66), "thatch")
    P["td"] = vmat("v_thatch_dk", (46, 38, 26), (84, 68, 44), "thatch")
    P["sh"] = vmat("v_shingle", (52, 42, 36), (98, 78, 62), "shingle")
    P["slate"] = vmat("v_slate", (38, 42, 56), (74, 80, 102), "shingle")
    P["tile"] = vmat("v_tile", (86, 40, 32), (136, 70, 50), "shingle")
    P["ash"] = vmat("v_ashlar", (70, 68, 72), (118, 114, 112), "ashlar")
    P["ashd"] = vmat("v_ashlar_dk", (48, 46, 52), (84, 80, 82), "ashlar")
    P["bd"] = vmat("v_board", (46, 33, 25), (76, 54, 38), "board")
    P["th_s"] = vmat("v_thatch_s", (70, 58, 36), (128, 108, 66), "thatch", up="x")
    P["sh_s"] = vmat("v_shingle_s", (52, 42, 36), (98, 78, 62), "shingle", up="x")
    P["sh_p"] = vmat("v_shingle_p", (52, 42, 36), (98, 78, 62), "shingle", up="y")
    P["fl"] = mat("v_flag", (54, 50, 52), (94, 88, 84), tex="stone", scale=1.5)
    P["coal"] = mat("v_coal", (200, 64, 18), emit=1.3)
    P["log"] = mat("v_log", (44, 30, 22), (70, 48, 34), tex="plank", scale=4.0)
    P["rope"] = mat("v_rope", (150, 126, 84))
    P["leaf"] = mat("v_leaf", (26, 46, 30), (58, 88, 48), tex="stone", scale=4.5, edge=0.7)
    P["leaf2"] = mat("v_leaf2", (22, 38, 34), (46, 72, 56), tex="stone", scale=4.5, edge=0.7)
    P["pine"] = mat("v_pine", (16, 32, 28), (36, 60, 46), tex="stone", scale=5.5, edge=0.7)
    P["bark"] = mat("v_bark", (42, 34, 30), (70, 56, 46), tex="plank", scale=5.0)
    P["birch"] = mat("v_birch", (120, 116, 106), (170, 166, 150), tex="plank", scale=2.0, edge=0.3)
    P["hay"] = vmat("v_hay", (120, 98, 54), (176, 148, 86), "thatch")
    P["earth"] = mat("v_earth", (48, 40, 32), (74, 62, 48), tex="stone", scale=2.0)
    P["door"] = mat("v_door", (58, 40, 28), (84, 58, 40), tex="plank", scale=4.0)
    P["iron"] = mat("iron", (34, 36, 44), rough=0.5)
    P["steel"] = mat("steel", (96, 104, 124), rough=0.45)
    P["gold"] = mat("gold", (176, 134, 54), rough=0.4)
    P["bone"] = mat("bone", (206, 196, 166))
    P["black"] = mat("black", (8, 8, 12))
    P["dark"] = mat("v_dark", (20, 20, 28))
    P["crim"] = mat("crim", (104, 24, 34))
    P["blue"] = mat("v_blue", (40, 52, 96))
    P["green"] = mat("v_green", (44, 78, 50))
    P["glass"] = mat("v_glass", (255, 186, 92), emit=1.5)
    P["glass2"] = mat("v_glass2", (236, 150, 70), emit=1.2)
    P["straw"] = mat("v_straw", (150, 122, 70), (196, 164, 98), tex="plank", scale=6.0)
    P["cloth"] = mat("v_cloth", (150, 138, 112))
    return P


# ---------------------------------------------------------------- parts
def tri(m, pts, y0, y1):
    """A prism whose section is the triangle or quad `pts` [(x, z), ...] (counter-clockwise seen from the front),
    from y0 (front) to y1."""
    import bpy
    import bmesh
    me = bpy.data.meshes.new("tri")
    bm = bmesh.new()
    n = len(pts)
    fr = [bm.verts.new((x, y0, z)) for x, z in pts]
    bk = [bm.verts.new((x, y1, z)) for x, z in pts]
    bm.faces.new(fr)
    bm.faces.new(bk[::-1])
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([fr[i], bk[i], bk[j], fr[j]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    for f in me.polygons:
        f.use_smooth = False
    ob = bpy.data.objects.new("tri", me)
    me.materials.append(m)
    L._link(ob)
    return ob


def slab(m, x0, z0, x1, z1, y0, y1, thick=0.3):
    """A tilted board or roof slope: from (x0, z0) to (x1, z1) in section, running y0..y1."""
    ln = math.hypot(x1 - x0, z1 - z0)
    ang = math.degrees(math.atan2(z1 - z0, x1 - x0))
    return prim("box", m, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (ln, y1 - y0, thick), rot=(0, -ang, 0))


def beam(m, x0, z0, x1, z1, y, w=0.16, d=0.12):
    """A timber on a wall face at y, from (x0, z0) to (x1, z1)."""
    ln = math.hypot(x1 - x0, z1 - z0)
    ang = math.degrees(math.atan2(z1 - z0, x1 - x0))
    return prim("box", m, ((x0 + x1) / 2, y, (z0 + z1) / 2), (ln, d, w), rot=(0, -ang, 0))


def disc(m, x, y, z, dia, thick=0.08, seg=12):
    """A disc facing the camera (a shield, a sign's coin, a wheel)."""
    c = cyl(m, x, y, z - thick / 2, dia, thick, seg=seg)
    c.rotation_euler = (math.pi / 2, 0, 0)
    return c


def window(P, x, y, z, w=0.8, h=1.0, lit=True, shutters=True, bars=True, glass=None):
    """A small window on a wall whose face is at y (the wall is behind, +y). z is its sill."""
    box(P["wd"], x, y - 0.06, z - 0.08, w + 0.24, 0.16, h + 0.2)
    box((glass or P["glass"]) if lit else P["dark"], x, y - 0.12, z, w, 0.08, h)
    if bars:
        box(P["wd"], x, y - 0.16, z, 0.07, 0.06, h)
        box(P["wd"], x, y - 0.16, z + h * 0.5 - 0.035, w, 0.06, 0.07)
    box(P["wl"], x, y - 0.14, z - 0.12, w + 0.36, 0.26, 0.08)
    if shutters:
        for sx in (-1, 1):
            box(P["wl"], x + sx * (w / 2 + 0.26), y - 0.1, z, 0.34, 0.07, h)
            box(P["iron"], x + sx * (w / 2 + 0.26), y - 0.14, z + h * 0.25, 0.3, 0.04, 0.06)
            box(P["iron"], x + sx * (w / 2 + 0.26), y - 0.14, z + h * 0.72, 0.3, 0.04, 0.06)
    if lit:
        anchor("window", x, y - 0.2, z + h / 2, max(w, h))
        point(x, y - 0.6, z + h / 2, 26 * w * h, (1.0, 0.66, 0.32), 0.3)


def arch_window(P, x, y, z, w=0.9, h=2.0, lit=True, frame="sl"):
    """A tall round-headed window (the guild hall, the bank): stone frame, leaded light."""
    box(P[frame], x, y - 0.06, z - 0.1, w + 0.3, 0.16, h - w / 2 + 0.1)
    disc(P[frame], x, y - 0.06, z + h - w / 2, w + 0.3, 0.16, 14)
    g = P["glass2"] if lit else P["dark"]
    box(g, x, y - 0.12, z, w, 0.08, h - w / 2)
    disc(g, x, y - 0.12, z + h - w / 2, w, 0.08, 14)
    box(P["iron"], x, y - 0.17, z, 0.06, 0.05, h - 0.05)
    for k in (0.3, 0.62):
        box(P["iron"], x, y - 0.17, z + (h - w / 2) * k, w, 0.05, 0.05)
    if lit:
        anchor("window", x, y - 0.2, z + h * 0.5, h)
        point(x, y - 0.7, z + h / 2, 40 * w * h, (1.0, 0.62, 0.3), 0.3)


def door(P, x, y, w=1.1, h=1.95, stone=True, step=True, arch=False, mat_door=None, z=0.0):
    """A plank door with strap hinges in a frame; y is the wall's face."""
    fr = P["sl"] if stone else P["wd"]
    box(fr, x, y - 0.08, z, w + 0.4, 0.22, h + 0.22)
    box(mat_door or P["door"], x, y - 0.16, z, w, 0.14, h)
    for hz in (0.42, 1.5):
        box(P["iron"], x - 0.12, y - 0.25, z + hz, w * 0.74, 0.04, 0.09)
    sph(P["iron"], x + w * 0.32, y - 0.27, z + 1.0, 0.14, 0.1, 0.14, seg=6)
    if arch:
        disc(fr, x, y - 0.08, z + h + 0.02, w + 0.4, 0.22, 14)
        disc(mat_door or P["door"], x, y - 0.16, z + h - 0.03, w, 0.14, 14)
    if step:
        box(P["sd"], x, y - 0.42, z, w + 0.7, 0.6, 0.16)
    anchor("door", x, y - 0.5, z)


def frame_wall(P, x0, x1, y, z0, z1, posts=None, braces=True, rail=True):
    """Oak framing on a plaster wall whose face is at y: sill and plate, posts, a mid rail and corner braces."""
    w = x1 - x0
    cx = (x0 + x1) / 2
    t = 0.17
    box(P["wd"], cx, y - 0.05, z0, w + 0.04, 0.14, t)
    box(P["wd"], cx, y - 0.05, z1 - t, w + 0.04, 0.14, t)
    n = posts if posts is not None else max(2, int(round(w / 1.25)) + 1)
    xs = [x0 + t / 2 + i * (w - t) / (n - 1) for i in range(n)]
    for px in xs:
        box(P["wd"], px, y - 0.05, z0, t, 0.14, z1 - z0)
    if rail and z1 - z0 > 1.7:
        box(P["wd"], cx, y - 0.05, z0 + (z1 - z0) * 0.5, w, 0.12, t * 0.8)
    if braces and len(xs) >= 2:
        hh = (z1 - z0) * 0.5
        beam(P["wd"], xs[0], z0 + t, xs[1], z0 + hh, y - 0.05, t * 0.75, 0.11)
        beam(P["wd"], xs[-1], z0 + t, xs[-2], z0 + hh, y - 0.05, t * 0.75, 0.11)
    return xs


def gable_front(P, w, z0, rise, y, wall, boards=False):
    """The triangular gable wall of a ridge-back house, with its framing and the barge boards along the roof's edge."""
    a = w / 2 - 0.2
    h = rise * (a / (w / 2))
    tri(P["bd"] if boards else wall, [(-a, z0), (a, z0), (0, z0 + h)], y - 0.07, y + 0.2)
    box(P["wd"], 0, y - 0.12, z0, a * 2, 0.12, 0.16)
    if not boards:
        box(P["wd"], 0, y - 0.12, z0, 0.16, 0.12, h - 0.1)
        if h > 1.6:
            box(P["wd"], 0, y - 0.12, z0 + h * 0.5, a, 0.12, 0.14)
            beam(P["wd"], -a * 0.5, z0 + 0.1, -0.1, z0 + h * 0.5, y - 0.12, 0.12, 0.1)
            beam(P["wd"], a * 0.5, z0 + 0.1, 0.1, z0 + h * 0.5, y - 0.12, 0.12, 0.1)
    for sg in (-1, 1):
        beam(P["wd"], sg * (w / 2 + 0.12), z0 - 0.1, 0, z0 + rise + 0.03, y - 0.22, 0.26, 0.14)
    return h


def chimney(P, x, y, z0, h, w=0.8, smoke=True, m=None):
    m = m or P["st"]
    box(m, x, y, z0, w, w, h)
    box(P["sd"], x, y, z0 + h, w + 0.24, w + 0.24, 0.18)
    box(P["black"], x, y, z0 + h + 0.18, w * 0.55, w * 0.55, 0.06)
    if smoke:
        anchor("smoke", x, y, z0 + h + 0.3)


def sign(P, x, y, z, kind, side=1):
    """A board hung from an iron bracket, reaching `side` (1 right, -1 left); a plain emblem by trade."""
    box(P["iron"], x + side * 0.55, y - 0.2, z + 0.86, 1.1, 0.07, 0.07)
    beam(P["iron"], x, z + 0.44, x + side * 0.6, z + 0.84, y - 0.2, 0.05, 0.05)
    bx = x + side * 0.72
    for dx in (-0.28, 0.28):
        box(P["iron"], bx + dx, y - 0.2, z + 0.62, 0.04, 0.04, 0.26)
    box(P["wl"], bx, y - 0.2, z - 0.12, 0.86, 0.1, 0.76)
    box(P["wd"], bx, y - 0.2, z - 0.16, 0.94, 0.12, 0.07)
    f = y - 0.27
    if kind == "coin":
        disc(P["gold"], bx, f, z + 0.26, 0.48, 0.05)
    elif kind == "tankard":
        box(P["bone"], bx - 0.04, f, z + 0.02, 0.3, 0.05, 0.42)
        box(P["bone"], bx + 0.17, f, z + 0.12, 0.12, 0.05, 0.22)
        box(P["wl"], bx - 0.04, f - 0.01, z + 0.4, 0.34, 0.05, 0.08)
    elif kind == "anvil":
        box(P["steel"], bx, f, z + 0.3, 0.56, 0.05, 0.14)
        box(P["steel"], bx, f, z + 0.14, 0.22, 0.05, 0.18)
        box(P["steel"], bx, f, z + 0.04, 0.42, 0.05, 0.12)
    elif kind == "letter":
        box(P["bone"], bx, f, z + 0.06, 0.58, 0.05, 0.38)
        sph(P["crim"], bx, f - 0.03, z + 0.25, 0.14, 0.05, 0.14, seg=6)
    elif kind == "scales":
        box(P["gold"], bx, f, z + 0.42, 0.56, 0.05, 0.06)
        box(P["gold"], bx, f, z + 0.06, 0.06, 0.05, 0.4)
        for dx in (-0.22, 0.22):
            box(P["gold"], bx + dx, f, z + 0.16, 0.2, 0.05, 0.05)
    elif kind == "shield":
        box(P["blue"], bx, f, z + 0.2, 0.44, 0.05, 0.3)
        disc(P["blue"], bx, f, z + 0.2, 0.44, 0.05)
        box(P["gold"], bx, f - 0.02, z + 0.04, 0.08, 0.05, 0.44)
    elif kind == "card":
        prim("box", P["bone"], (bx - 0.1, f, z + 0.26), (0.26, 0.05, 0.4), rot=(0, 12, 0))
        prim("box", P["cloth"], (bx + 0.12, f - 0.02, z + 0.24), (0.26, 0.05, 0.4), rot=(0, -10, 0))
        box(P["crim"], bx + 0.12, f - 0.05, z + 0.2, 0.1, 0.04, 0.1)
    elif kind == "sword":
        prim("box", P["steel"], (bx, f, z + 0.26), (0.07, 0.05, 0.6), rot=(0, 40, 0))
        prim("box", P["steel"], (bx, f - 0.02, z + 0.26), (0.07, 0.05, 0.6), rot=(0, -40, 0))
    elif kind == "house":
        box(P["bone"], bx, f, z + 0.02, 0.36, 0.05, 0.26)
        tri(P["crim"], [(bx - 0.26, z + 0.28), (bx + 0.26, z + 0.28), (bx, z + 0.52)], f - 0.03, f + 0.02)
    elif kind == "stall":
        box(P["bone"], bx, f, z + 0.02, 0.5, 0.05, 0.14)
        for k in range(4):
            box(P["crim"] if k % 2 else P["cloth"], bx - 0.21 + k * 0.14, f, z + 0.3, 0.14, 0.05, 0.2)


def wall_lantern(P, x, y, z, side=1, energy=70):
    box(P["iron"], x + side * 0.2, y - 0.14, z + 0.5, 0.42, 0.06, 0.06)
    lantern(x + side * 0.38, y - 0.16, z + 0.08, 0.9, energy)
    anchor("lantern", x + side * 0.38, y - 0.3, z + 0.22)


def torch(P, x, y, z, energy=220):
    """An iron cresset on a bracket: the client lights the flame over it."""
    box(P["iron"], x, y + 0.14, z - 0.1, 0.08, 0.34, 0.08)
    cyl(P["iron"], x, y - 0.06, z, 0.34, 0.3, top=1.5, seg=7)
    box(P["coal"], x, y - 0.06, z + 0.26, 0.3, 0.3, 0.06)
    point(x, y - 0.35, z + 0.6, energy, (1.0, 0.55, 0.22), 0.3)
    anchor("torch", x, y - 0.1, z + 0.36)


def banner(P, x, y, z, w=0.7, h=1.5, m=None, emblem=True):
    """A cloth hung from a rod; z is its top."""
    box(P["wd"], x, y, z, w + 0.24, 0.08, 0.08)
    box(m or P["crim"], x, y, z - h, w, 0.05, h)
    tri(m or P["crim"], [(x - w / 2, z - h), (x, z - h - 0.3), (x + w / 2, z - h)], y - 0.025, y + 0.025)
    if emblem:                                                         # a gold flame: the town's badge
        tri(P["gold"], [(x - 0.17, z - h * 0.62), (x + 0.17, z - h * 0.62), (x, z - h * 0.25)], y - 0.06, y - 0.02)
        disc(P["gold"], x, y - 0.04, z - h * 0.62, 0.34, 0.04, 10)


def roof_eaves(P, key, w, d, z0, rise, over=0.45, y0=0.0):
    """A roof whose ridge runs across (x): the front slope faces the camera. y0 is the front wall's face.
    Thatch gets a thick butt edge at the eave and a roll along the ridge; shingles a board and a ridge pole."""
    cy = y0 + d / 2
    gable(P[key], 0, cy, z0, w + over * 2, d + over * 2, rise, ridge="x")
    if key in ("th", "td"):
        box(P["td"], 0, y0 - over + 0.02, z0 - 0.2, w + over * 2 + 0.06, 0.2, 0.34)
        c = cyl(P["td"], 0, cy, z0 + rise - 0.16, 0.5, w + over * 2 + 0.16, seg=8)
        c.rotation_euler = (0, math.pi / 2, 0)
        c.location.z = z0 + rise - 0.02
    else:
        box(P["wd"], 0, y0 - over + 0.04, z0 - 0.1, w + over * 2 + 0.04, 0.12, 0.2)
        box(P["wd"], 0, cy, z0 + rise - 0.06, w + over * 2 + 0.1, 0.22, 0.2)
    for sx in (-1, 1):
        box(P["td"] if key in ("th", "td") else P["wd"], sx * (w / 2 + over), y0 - over + 0.04, z0 - 0.1, 0.12, 0.14, 0.22)
    return z0 + rise


def roof_back(P, key, w, d, z0, rise, over=0.4, y0=0.0):
    """A roof whose ridge runs back (y): the gable end faces the camera and the two slopes recede behind it.
    It starts at the wall's face, so the gable wall and its barge boards stand in front of it."""
    cy = y0 + (d + over) / 2
    top = rise * (w + over * 2) / w
    gable(P[key], 0, cy, z0 - (top - rise), d + over, w + over * 2, top, ridge="y")
    if key in ("th", "td"):
        c = cyl(P["td"], 0, cy, 0, 0.5, d + over + 0.16, seg=8)
        c.rotation_euler = (math.pi / 2, 0, 0)
        c.location.z = z0 + rise - 0.02
    else:
        box(P["wd"], 0, cy, z0 + rise - 0.06, 0.24, d + over + 0.1, 0.2)


def dormer(P, x, y, z, key="sh", lit=True):
    box(P["pl"], x, y, z, 1.2, 1.2, 0.95)
    box(P["wd"], x, y - 0.6, z, 1.24, 0.08, 0.12)
    window(P, x, y - 0.6, z + 0.2, 0.6, 0.6, lit=lit, shutters=False)
    gable(P[key], x, y, z + 0.95, 1.5, 1.5, 0.7, ridge="y")


# ---------------------------------------------------------------- the house generator
H0 = 2.5
H1 = 2.1


def house(w=6.0, d=4.4, floors=1, ridge="x", roof="th", ground="st", upper="pl", jetty=0.28, door_x=None, wins=(),
          up_wins=(), chim=None, rise=None, lamp=None, sign_kind=None, sign_x=None, gable_win=False, arch=False,
          boards=False, door_w=1.1):
    """A village house. ground / upper: material keys of the two storeys' walls ('st' fieldstone, 'ash' dressed
    stone, 'pl' / 'pd' plaster in an oak frame, 'bd' boards). wins / up_wins: (x, lit) on each storey.
    ridge 'x': the eaves face the camera; 'y': the gable does."""
    P = pal()
    box(P[ground], 0, d / 2, 0, w, d, H0)
    if ground in ("pl", "pd"):
        frame_wall(P, -w / 2, w / 2, 0.0, 0.0, H0)
        box(P["sd"], 0, d / 2 - 0.02, 0, w + 0.12, d + 0.12, 0.3)
    elif ground in ("st", "ash", "ashd", "sd"):
        box(P["sd"], 0, d / 2 - 0.02, 0, w + 0.16, d + 0.16, 0.34)
        for sx in (-1, 1):
            for k in range(4):
                box(P["sl"], sx * (w / 2 - 0.14), 0.0, 0.4 + k * 0.56, 0.42 if k % 2 else 0.3, 0.12, 0.28)
    top = H0
    yf = 0.0
    if floors == 2:
        yf = -jetty
        nj = max(1, int(w / 0.7))
        for k in range(nj + 1):
            box(P["wd"], -w / 2 + 0.1 + k * (w - 0.2) / nj, yf / 2 + 0.02, H0 - 0.2, 0.16, jetty + 0.2, 0.2)
        box(P[upper], 0, (d + jetty) / 2 + yf, H0, w + 0.1, d + jetty, H1)
        if upper in ("pl", "pd"):
            frame_wall(P, -w / 2 - 0.05, w / 2 + 0.05, yf, H0, H0 + H1)
        top = H0 + H1
    dd = d + (jetty if floors == 2 else 0)
    rs = rise if rise is not None else (w * 0.56 if ridge == "y" else d * 0.5)
    if ridge == "x":
        roof_eaves(P, roof, w, dd, top, rs, y0=yf)
    else:
        roof_back(P, roof, w, dd, top, rs, y0=yf)
        gw = upper if floors == 2 else ("pl" if ground not in ("pl", "pd", "bd") else ground)
        gable_front(P, w + 0.8, top, rs * (w + 0.8) / w, yf, P[gw], boards=boards)
        if gable_win:
            window(P, 0.0, yf - 0.1, top + 0.45, 0.6, 0.7, lit=True, shutters=False)
    apex = top + rs
    if door_x is not None:
        door(P, door_x, 0.0, w=door_w, stone=(ground not in ("pl", "pd", "bd")), arch=arch)
    for wx, lit in wins:
        window(P, wx, 0.0, 1.0, 0.8, 0.9, lit=lit)
    for wx, lit in up_wins:
        window(P, wx, yf, H0 + 0.7, 0.75, 0.85, lit=lit)
    if chim is not None:
        cx, cy = chim
        zc = top + rs * (0.45 if ridge == "x" else 0.4)
        chimney(P, cx, cy, zc - 0.7, apex - zc + 1.5)
    if lamp is not None:
        wall_lantern(P, lamp, 0.0, 1.7, 1 if lamp >= (door_x or 0) else -1)
    if sign_kind:
        sx = sign_x if sign_x is not None else (door_x or 0) + 1.0
        sign(P, sx, yf, H0 - 0.55 if floors == 2 else 1.9, sign_kind, 1 if sx >= 0 else -1)
    return dict(P=P, top=top, apex=apex, yf=yf, rise=rs)


def spec(w, hgt, cz=None, **kw):
    """The render spec: the picture is w x hgt metres (plus a margin), centred on cz."""
    px = 576 / 4.59
    res = (int((w + 1.6) * px), int((hgt + 1.6) * px))
    out = dict(res=res, cz=cz if cz is not None else hgt / 2 - 0.3, turn=0, amb=kw.pop("amb", 0.9), key=kw.pop("key", 3.6),
               anchors=list(A))
    out.update(kw)
    return out


def begin():
    A.clear()
    return pal()


def pent(P, x, y0, y1, z_front, z_back, w, key="sh_p", thick=0.2):
    """A lean-to roof over x +- w/2: low at the front (y0, z_front), high at the back (y1, z_back)."""
    d = math.hypot(y1 - y0, z_back - z_front)
    ang = math.degrees(math.atan2(z_back - z_front, y1 - y0))
    prim("box", P[key], (x, (y0 + y1) / 2, (z_front + z_back) / 2), (w, d, thick), rot=(ang, 0, 0))
    box(P["wd"], x, y0 + 0.02, z_front - thick / 2 - 0.12, w + 0.04, 0.14, 0.16)


def bottles(P, x0, y, z, n, seed=1):
    r = random.Random(seed)
    cols = [mat("v_bt1", (70, 140, 84), emit=0.35), mat("v_bt2", (150, 96, 60), emit=0.35), mat("v_bt3", (190, 150, 70), emit=0.35)]
    for k in range(n):
        cyl(cols[k % 3], x0 + k * 0.3, y, z, 0.17, 0.26 + r.random() * 0.14, seg=6)


def sack(P, x, y, z0, s=1.0):
    m = mat("v_sack", (136, 118, 86), (176, 156, 116), tex="stone", scale=5)
    sph(m, x, y, z0 + 0.36 * s, 0.8 * s, 0.7 * s, 0.72 * s)
    sph(m, x, y, z0 + 0.74 * s, 0.26 * s)


def bench(P, x, y, z0=0.0, w=1.8, rot=0.0):
    prim("box", P["wl"], (x, y, z0 + 0.46), (w, 0.36, 0.08), rot=(0, 0, rot))
    for sx in (-1, 1):
        cs, sn = math.cos(math.radians(rot)), math.sin(math.radians(rot))
        prim("box", P["wd"], (x + sx * (w / 2 - 0.2) * cs, y + sx * (w / 2 - 0.2) * sn, z0 + 0.21), (0.1, 0.3, 0.42), rot=(0, 0, rot))


def table(P, x, y, w=2.0, d=0.9):
    box(P["wl"], x, y, 0.72, w, d, 0.08)
    for sx in (-1, 1):
        box(P["wd"], x + sx * (w / 2 - 0.25), y, 0, 0.12, d - 0.2, 0.72)
    box(P["wd"], x, y, 0.3, w - 0.5, 0.08, 0.08)


def tankard(P, x, y, z):
    cyl(P["wl"], x, y, z, 0.16, 0.2, seg=7)
    cyl(P["bone"], x, y, z + 0.2, 0.15, 0.03, seg=7)


def shield(P, x, y, z, m, dia=0.8):
    disc(m, x, y, z, dia, 0.08, 12)
    disc(P["gold"], x, y - 0.05, z, dia * 0.3, 0.06, 8)
    disc(P["iron"], x, y + 0.02, z, dia + 0.08, 0.05, 12)


# ---------------------------------------------------------------- THE HEARTH: the great hall
def hearth():
    """A great open hall. The front gable is open below its tie beam; the fire burns in a stone pit on the floor
    inside and the roof's two slopes of thatch run back behind. The client draws the flames, sparks and smoke
    (anchors fire, smoke, torch)."""
    P = begin()
    W, WP, RZ = 5.5, 2.4, 8.3
    DR, DI, TIE = 7.4, 4.6, 3.9
    sl = (RZ - WP) / W
    oak = P["wd"]
    box(P["fl"], 0, DI / 2 + 0.1, 0, 2 * W - 0.3, DI + 0.2, 0.14)
    box(P["sd"], 0, -0.3, 0, 2 * W + 0.5, 0.6, 0.2)
    # the inner wall the eye stops at, its posts and rail, kept under the roof's line
    box(P["pd"], 0, DI + 0.2, 0.14, 2 * W - 0.2, 0.3, WP - 0.14)
    hw = W * (RZ - 4.4) / (RZ - WP)
    box(P["pd"], 0, DI + 0.2, WP, 2 * hw, 0.3, 4.4 - WP)
    for px in (-4.6, -2.3, 0.0, 2.3, 4.6):
        box(oak, px, DI + 0.02, 0.14, 0.24, 0.14, (4.2 if abs(px) < 2.5 else WP) - 0.14)
    box(oak, 0, DI + 0.02, 1.15, 2 * W - 0.3, 0.12, 0.16)
    box(oak, 0, DI + 0.02, WP - 0.1, 2 * W - 0.3, 0.12, 0.18)
    for sx in (-1, 1):
        box(P["pd"], sx * (W - 0.12), DR / 2, 0, 0.24, DR, WP)
    box(P["bd"], 0, DR, 0, 2 * W, 0.24, WP)
    tri(P["bd"], [(-W, WP), (W, WP), (0, RZ)], DR - 0.12, DR + 0.12)
    # the roof: two slopes of thatch, hollow under them; a ridge roll and the smoke louvre
    ex, ez = W + 0.5, WP - 0.5 * sl
    for sg in (-1, 1):
        slab(P["th_s"], sg * ex, ez, 0, RZ, -0.6, DR + 0.3, 0.42)
    c = cyl(P["td"], 0, DR / 2 + 0.3, 0, 0.52, DR - 0.2, seg=8)
    c.rotation_euler = (math.pi / 2, 0, 0)
    c.location.z = RZ + 0.1
    ly = 2.6
    box(P["bd"], 0, ly, RZ + 0.1, 1.5, 1.3, 0.6)
    box(P["black"], 0, ly - 0.66, RZ + 0.24, 1.1, 0.05, 0.34)
    for sg in (-1, 1):
        slab(P["sh_s"], sg * 1.05, RZ + 0.56, 0, RZ + 1.2, ly - 0.85, ly + 0.85, 0.12)
    anchor("smoke", 0, ly, RZ + 1.0, 2.0)
    # the open front: posts on stone pads, the tie beam and its braces
    for sx in (-1, 1):
        box(P["sd"], sx * 5.1, -0.02, 0.2, 0.84, 0.84, 0.3)
        box(oak, sx * 5.1, -0.02, 0.5, 0.5, 0.5, WP - 0.35)
        box(P["wl"], sx * 5.1, -0.02, 1.55, 0.56, 0.56, 0.16)
        box(P["sd"], sx * 2.7, -0.02, 0.2, 0.78, 0.78, 0.3)
        box(oak, sx * 2.7, -0.02, 0.5, 0.46, 0.46, TIE - 0.5)
        box(P["wl"], sx * 2.7, -0.02, 2.05, 0.52, 0.52, 0.16)
        box(P["wl"], sx * 2.7, -0.02, 0.75, 0.52, 0.52, 0.12)
        beam(oak, sx * 2.7, 2.85, sx * 1.55, TIE + 0.05, -0.02, 0.22, 0.3)
        beam(oak, sx * 2.7, 2.85, sx * 3.75, TIE + 0.05, -0.02, 0.22, 0.3)
        box(oak, sx * 3.9, -0.02, 0.95, 2.0, 0.12, 0.12)                 # a rail across each side bay
    tw = W * (RZ - TIE) / (RZ - WP)
    box(oak, 0, -0.02, TIE, 2 * tw + 0.3, 0.46, 0.38)
    box(P["wl"], 0, -0.27, TIE + 0.11, 2 * tw - 0.7, 0.05, 0.16)
    # rafters along the gable's edges, crossing above the ridge
    ln = math.hypot(ex, RZ - ez)
    t = 1.15 / ln
    for sg in (-1, 1):
        beam(oak, sg * (ex + 0.12), ez - 0.36, -sg * ex * t, RZ - 0.36 + (RZ - ez) * t, -0.68, 0.34, 0.2)
        beam(P["wl"], -sg * ex * (t - 0.035), RZ - 0.3 + (RZ - ez) * (t - 0.035), -sg * (ex * t + 0.34), RZ - 0.2 + (RZ - ez) * t, -0.68, 0.2, 0.16)
    # the gable above the tie: boards, a king post, struts; a shield over crossed spears
    tri(P["bd"], [(-tw + 0.1, TIE + 0.36), (tw - 0.1, TIE + 0.36), (0, RZ - 0.4)], -0.08, 0.12)
    box(P["wl"], 0, -0.14, TIE + 0.36, 0.26, 0.12, RZ - TIE - 1.1)
    for sg in (-1, 1):
        beam(P["wl"], sg * tw * 0.56, TIE + 0.42, sg * 0.14, TIE + 0.36 + (RZ - TIE) * 0.5, -0.14, 0.2, 0.12)
        beam(P["wl"], -sg * 1.25, TIE + 0.62, sg * 1.25, TIE + 2.55, -0.22, 0.08, 0.06)
        beam(P["steel"], sg * 1.25, TIE + 2.55, sg * 1.46, TIE + 2.88, -0.22, 0.16, 0.05)
    shield(P, 0, -0.28, TIE + 1.55, P["crim"], 1.15)
    # the fire pit: a kerb of fieldstone, ash, coals and logs
    fy = 2.1
    box(P["st"], 0, fy, 0.14, 3.1, 1.9, 0.36)
    box(P["black"], 0, fy, 0.14, 2.6, 1.4, 0.4)
    box(P["coal"], 0, fy, 0.5, 2.4, 1.2, 0.06)
    for k, (lx, ly2, rz) in enumerate([(-0.5, 0.1, 25), (0.5, -0.1, -30), (0.0, 0.25, 80), (-0.1, -0.3, 5), (0.3, 0.1, -65)]):
        prim("cyl", P["log"], (lx, fy + ly2, 0.66 + 0.07 * k), (0.24, 0.24, 1.7), rot=(90, 0, rz), seg=7, r2=0.85)
    for sx in (-1, 1):
        box(P["iron"], sx * 1.42, fy - 0.5, 0.5, 0.08, 0.08, 0.7)
        box(P["iron"], sx * 1.42, fy + 0.5, 0.5, 0.08, 0.08, 0.7)
        box(P["iron"], sx * 1.42, fy, 1.14, 0.07, 1.1, 0.07)
    anchor("fire", 0, fy, 0.62, 2.4)
    point(0, fy - 0.4, 1.7, 3400, (1.0, 0.55, 0.22), 0.8)
    point(0, fy, 3.2, 700, (1.0, 0.5, 0.2), 0.6)
    # benches and boards each side, the high seat behind the fire, shields on the wall, banners from the tie
    for sx in (-1, 1):
        bench(P, sx * 3.75, 1.5, 0.14, 2.0, 90)
        table(P, sx * 4.35, 3.3, 1.5, 0.8)
        tankard(P, sx * 4.2, 3.2, 0.8)
        tankard(P, sx * 4.6, 3.45, 0.8)
        shield(P, sx * 1.75, DI, 1.7, P["blue"] if sx < 0 else P["green"], 0.85)
        shield(P, sx * 3.6, DI, 1.6, P["crim"], 0.85)
        banner(P, sx * 2.0, 0.26, TIE - 0.05, 0.8, 1.45)
        box(P["iron"], sx * 1.2, -0.02, TIE - 0.5, 0.04, 0.04, 0.5)
        lantern(sx * 1.2, -0.02, TIE - 0.84, 0.9, 40)
        anchor("lantern", sx * 1.2, -0.2, TIE - 0.68)
        torch(P, sx * 5.1, -0.42, 1.95)
    box(oak, 0, DI - 0.35, 0.14, 1.0, 0.6, 0.5)
    box(oak, 0, DI - 0.1, 0.64, 1.0, 0.12, 1.5)
    box(P["wl"], 0, DI - 0.17, 1.9, 1.16, 0.1, 0.24)
    return spec(2 * ex + 0.8, 11.3, cz=5.6)


# ---------------------------------------------------------------- THE FIELD GATES: the north gatehouse
def gate():
    """Dressed stone below with the way through, a timber fighting gallery above under shingles; two cressets and
    the portcullis drawn up into the arch. The far side is open: the road shows through."""
    P = begin()
    w, d, h = 9.6, 4.2, 4.5
    aw, ah = 3.3, 3.7
    L.arch_wall(P["ash"], 0, 0.5, 0, w, 1.0, h, [0.0], aw, ah)
    L.arch_wall(P["ashd"], 0, d - 0.5, 0, w, 1.0, h, [0.0], aw, ah)
    for sx in (-1, 1):
        box(P["ashd"], sx * (aw / 2 + (w - aw) / 4), d / 2, 0, (w - aw) / 2, d - 1.9, h)
    box(P["sd"], 0, d / 2, ah - 0.35, aw + 0.2, d - 1.9, h - ah + 0.35)
    box(P["fl"], 0, d / 2, 0, aw, d, 0.08)
    box(P["sd"], 0, d / 2 - 0.02, 0, w + 0.2, d + 0.2, 0.36)
    box(P["black"], 0, d - 0.9, 0.0, aw + 0.1, 0.3, ah)                 # night beyond the wall
    box(P["dark"], 0, d / 2 + 0.4, 0.08, aw, d - 1.4, 0.02)
    for k in range(7):                                                # the portcullis, drawn up
        bx = -1.26 + k * 0.42
        box(P["iron"], bx, 0.62, ah - 1.55 + abs(k - 3) * 0.0, 0.09, 0.09, 1.5)
        cone(P["iron"], bx, 0.62, ah - 1.85, 0.16, 0.3, seg=4).rotation_euler = (math.pi, 0, 0)
    box(P["iron"], 0, 0.62, ah - 1.2, aw - 0.3, 0.09, 0.09)
    box(P["sl"], 0, -0.06, ah - 0.2, 0.62, 0.2, 0.8)                  # keystone
    box(P["sl"], 0, -0.06, h - 0.34, w + 0.24, 0.24, 0.34)            # string course
    for sx in (-1, 1):                                                # piers beside the arch, with cressets
        box(P["ash"], sx * (aw / 2 + 0.55), -0.28, 0, 0.9, 0.56, 3.0)
        prim("box", P["sl"], (sx * (aw / 2 + 0.55), -0.2, 3.1), (0.9, 0.7, 0.3), rot=(24, 0, 0))
        torch(P, sx * (aw / 2 + 0.55), -0.62, 2.2)
        banner(P, sx * 3.5, -0.1, 4.05, 0.9, 1.9)
        box(P["dark"], sx * 3.5, -0.02, 1.2, 0.22, 0.1, 0.8)          # an arrow slit under each banner
    # the gallery: a jettied oak frame, shuttered slits, two lit windows; a shingle roof
    gz = h
    gw, gd = w + 0.9, d + 0.6
    nj = 14
    for k in range(nj + 1):
        box(P["wd"], -gw / 2 + 0.15 + k * (gw - 0.3) / nj, -0.2, gz - 0.22, 0.18, 0.7, 0.22)
    box(P["pl"], 0, gd / 2 - 0.5, gz, gw, gd, 2.0)
    frame_wall(P, -gw / 2, gw / 2, -0.5, gz, gz + 2.0, posts=9)
    for wx, lit in ((-3.9, False), (-1.3, True), (1.3, True), (3.9, False)):
        window(P, wx, -0.5, gz + 0.72, 0.62, 0.74, lit=lit, shutters=False)
    roof_eaves(P, "sh", gw, gd, gz + 2.0, 2.1, y0=-0.5)
    for sx in (-1, 1):
        dormer(P, sx * 2.6, 0.5, gz + 2.55, "sh", lit=False)
    anchor("door", 0, -0.5, 0)
    return spec(gw + 1.4, 9.7, cz=4.5)


# ---------------------------------------------------------------- the stations
def bank():
    """THE BANK: a squat strongroom of dressed stone under a hipped slate roof; an iron door, barred lights."""
    P = begin()
    w, d, h = 6.6, 4.6, 3.3
    box(P["ash"], 0, d / 2, 0, w, d, h)
    box(P["sd"], 0, d / 2 - 0.02, 0, w + 0.2, d + 0.2, 0.4)
    for sx in (-1, 1):
        box(P["sl"], sx * (w / 2 - 0.2), -0.04, 0.4, 0.5, 0.14, h - 0.4)
    box(P["sl"], 0, d / 2 - 0.05, h, w + 0.5, d + 0.5, 0.3)
    pyramid(P["slate"], 0, d / 2, h + 0.3, w + 0.9, d + 0.9, 2.3, tip=0.22)
    sph(P["gold"], 0, d / 2, h + 2.75, 0.4)
    box(P["iron"], 0, d / 2, h + 2.5, 0.07, 0.07, 0.3)
    idoor = mat("v_irondoor", (40, 42, 52), rough=0.5)
    door(P, 0, 0.0, w=1.4, h=2.1, stone=True, arch=True, mat_door=idoor)
    for i in range(3):
        for j in range(3):
            sph(P["steel"], -0.42 + j * 0.42, -0.27, 0.5 + i * 0.62, 0.13, 0.08, 0.13, seg=6)
    disc(P["gold"], 0.36, -0.3, 1.1, 0.36, 0.06, 10)
    for sx in (-1, 1):
        window(P, sx * 2.1, 0.0, 1.25, 0.8, 0.9, lit=True, shutters=False, bars=False, glass=P["glass2"])
        for k in range(4):
            box(P["iron"], sx * 2.1 - 0.3 + k * 0.2, -0.19, 1.25, 0.06, 0.06, 0.9)
        wall_lantern(P, sx * 1.1, 0.0, 1.9, sx, 60)
    disc(P["gold"], 0, -0.1, 2.85, 0.7, 0.1, 14)
    disc(P["black"], 0, -0.16, 2.85, 0.4, 0.06, 14)
    disc(P["gold"], 0, -0.2, 2.85, 0.2, 0.06, 8)
    box(P["wd"], -2.7, -0.75, 0, 1.2, 0.75, 0.7)
    box(P["iron"], -2.7, -0.75, 0, 1.26, 0.2, 0.74)
    box(P["gold"], -2.7, -1.14, 0.36, 0.16, 0.06, 0.2)
    return spec(w + 1.4, 6.6, cz=3.0)


def smith():
    """THE SMITH: an open forge under a lean-to: the forge block and its stack, the anvil on its stump, the quench
    tub, the grindstone, the tools on the wall. The client draws the forge's flames and sparks (anchor forge)."""
    P = begin()
    w = 8.6
    box(P["st"], 0, 3.45, 0, w, 0.5, 3.1)
    box(P["sd"], 0, 3.45, 0, w + 0.14, 0.64, 0.36)
    for sx in (-1, 1):
        box(P["st"], sx * (w / 2 - 0.25), 2.2, 0, 0.5, 2.6, 2.7 if sx < 0 else 3.0)
    for px in (-4.1, -0.9, 4.1):
        box(P["sd"], px, 0.0, 0, 0.6, 0.6, 0.24)
        box(P["wd"], px, 0.0, 0.24, 0.3, 0.3, 2.56)
    pent(P, 0, -0.35, 3.8, 2.85, 3.75, w + 0.8)
    beam(P["wd"], -4.1, 2.1, -3.2, 2.75, 0.0, 0.16, 0.2)
    beam(P["wd"], 4.1, 2.1, 3.2, 2.75, 0.0, 0.16, 0.2)
    # the forge and its stack
    fx, fy = 2.3, 2.2
    box(P["st"], fx, fy, 0, 2.9, 1.9, 1.05)
    box(P["sd"], fx, fy - 0.92, 1.05, 3.0, 0.24, 0.2)
    box(P["coal"], fx, fy - 0.1, 1.05, 2.3, 1.3, 0.08)
    box(P["st"], fx, 2.75, 1.05, 2.0, 1.0, 1.9)
    prim("box", P["sd"], (fx, 2.4, 2.75), (2.3, 1.5, 0.3), rot=(-18, 0, 0))
    box(P["st"], fx, 2.85, 2.95, 1.3, 1.1, 3.5)
    box(P["sd"], fx, 2.85, 6.45, 1.6, 1.4, 0.22)
    box(P["black"], fx, 2.85, 6.67, 0.8, 0.7, 0.06)
    anchor("forge", fx, fy - 0.2, 1.2, 1.8)
    anchor("smoke", fx, 2.85, 6.9)
    point(fx, fy - 0.9, 1.9, 1100, (1.0, 0.5, 0.18), 0.5)
    box(P["wl"], fx - 2.0, fy + 0.1, 0.5, 0.9, 0.5, 0.36)             # bellows
    cone(P["iron"], fx - 1.4, fy + 0.1, 0.6, 0.16, 0.5, seg=5).rotation_euler = (0, math.pi / 2, 0)
    # anvil, hot iron, hammer
    ax, ay = 0.1, 0.55
    cyl(P["log"], ax, ay, 0, 0.95, 0.66, seg=9)
    box(P["iron"], ax, ay, 0.66, 0.62, 0.42, 0.22)
    box(P["iron"], ax, ay, 0.88, 0.36, 0.3, 0.16)
    box(P["steel"], ax, ay, 1.04, 1.3, 0.46, 0.22)
    cone(P["steel"], ax - 0.9, ay, 1.04, 0.4, 0.6, seg=6).rotation_euler = (0, math.pi / 2, 0)
    box(mat("v_hot", (255, 130, 40), emit=1.2), ax + 0.1, ay, 1.27, 0.8, 0.1, 0.08, rot=(0, 0, 14))
    box(P["wl"], ax - 0.3, ay - 0.1, 1.27, 0.5, 0.07, 0.07, rot=(0, 0, -30))
    box(P["iron"], ax - 0.52, ay + 0.02, 1.25, 0.2, 0.2, 0.14)
    anchor("anvil", ax + 0.1, ay, 1.3)
    # the quench tub, grindstone, ingots, tools and horseshoes on the wall, a made sword and shield
    barrel(-1.75, 1.0, 0, 1.0)
    box(mat("v_water", (46, 72, 104)), -1.75, 1.0, 1.0, 0.72, 0.72, 0.05)
    box(P["wd"], -3.35, 0.9, 0, 0.14, 1.0, 0.95)
    box(P["wd"], -2.85, 0.9, 0, 0.14, 1.0, 0.95)
    c = cyl(P["sl"], -3.1, 0.9, 0.3, 1.2, 0.3, seg=14)
    c.rotation_euler = (0, math.pi / 2, 0)
    c.location.z = 0.9
    box(P["wd"], -2.4, 3.16, 1.5, 3.0, 0.1, 0.14)
    for k, (tw_, th_) in enumerate([(0.1, 1.1), (0.32, 0.7), (0.12, 0.9), (0.28, 0.55), (0.1, 1.0)]):
        box(P["iron"], -3.6 + k * 0.56, 3.12, 1.56 - th_, tw_, 0.08, th_)
    for k in range(3):
        disc(P["iron"], -0.9 + k * 0.5, 3.14, 2.2, 0.36, 0.06, 8)
        disc(P["st"], -0.9 + k * 0.5, 3.1, 2.2, 0.2, 0.08, 8)
    for k in range(6):
        box(P["steel"], 0.9 + (k % 3) * 0.5, 1.2 - (k // 3) * 0.36, (k // 3) * 0.18, 0.44, 0.28, 0.18)
    prim("box", P["steel"], (-4.0, -0.3, 0.9), (0.14, 0.06, 1.5), rot=(0, 8, 0))
    box(P["gold"], -4.0, -0.3, 0.42, 0.5, 0.08, 0.08)
    shield(P, -3.3, -0.2, 0.62, P["blue"], 0.9)
    sign(P, -0.9, -0.16, 2.0, "anvil", -1)
    wall_lantern(P, -4.1, -0.16, 1.7, 1, 80)
    return spec(w + 1.6, 7.6, cz=3.5)


def market():
    """THE MARKET: a market hall. An open arcade of oak posts below with the counters in its bays, a jettied
    chamber above with lit windows, a tiled roof."""
    P = begin()
    w, d = 10.4, 5.2
    h0, h1 = 2.9, 2.1
    xs = [-5.0, -2.5, 0.0, 2.5, 5.0]
    box(P["fl"], 0, d / 2, 0, w, d, 0.1)
    box(P["bd"], 0, 2.7, 0.1, w - 0.3, 0.24, h0 - 0.1)                 # the wall behind the bays
    for sx in (-1, 1):
        box(P["bd"], sx * (w / 2 - 0.12), 1.4, 0.1, 0.24, 2.7, h0 - 0.1)
    for px in xs:
        box(P["sd"], px, 0.0, 0, 0.66, 0.66, 0.3)
        box(P["wd"], px, 0.0, 0.3, 0.36, 0.36, h0 - 0.3)
    for a, b in zip(xs, xs[1:]):
        beam(P["wd"], a + 0.1, h0 - 0.95, a + 0.85, h0 - 0.1, 0.0, 0.18, 0.2)
        beam(P["wd"], b - 0.1, h0 - 0.95, b - 0.85, h0 - 0.1, 0.0, 0.18, 0.2)
        cx = (a + b) / 2
        box(P["wd"], cx, 1.5, 0.1, 1.9, 0.8, 0.9)                      # a counter in each bay
        box(P["wl"], cx, 1.5, 1.0, 2.1, 0.95, 0.08)
        lantern(cx, 0.5, h0 - 0.8, 0.9, 110)
        box(P["iron"], cx, 0.5, h0 - 0.44, 0.04, 0.04, 0.34)
        anchor("lantern", cx, 0.3, h0 - 0.64)
    crate(-3.75 - 0.4, 1.45, 1.08, 0.5, 8)
    barrel(-3.75 + 0.5, 1.5, 1.08, 0.42)
    bottles(P, -1.9, 1.3, 1.08, 5, 2)
    for k in range(3):
        c = cyl(P["crim"] if k % 2 else P["cloth"], 1.25, 1.2 + k * 0.26, 1.08 + 0.13, 0.26, 1.3, seg=8)
        c.rotation_euler = (0, math.pi / 2, 0)
    sack(P, 3.4, 1.45, 1.08, 0.6)
    sack(P, 4.05, 1.5, 1.08, 0.55)
    box(P["gold"], 0.25, 1.2, 1.5, 0.7, 0.05, 0.05)
    box(P["gold"], 0.25, 1.2, 1.08, 0.06, 0.06, 0.45)
    # the chamber above
    yf = -0.3
    nj = 15
    for k in range(nj + 1):
        box(P["wd"], -w / 2 + 0.1 + k * (w - 0.2) / nj, yf / 2, h0 - 0.2, 0.16, 0.5, 0.2)
    box(P["pl"], 0, (d + 0.3) / 2 + yf, h0, w + 0.2, d + 0.3, h1)
    frame_wall(P, -w / 2 - 0.1, w / 2 + 0.1, yf, h0, h0 + h1, posts=9)
    for wx, lit in ((-3.9, True), (-1.3, True), (1.3, False), (3.9, True)):
        window(P, wx, yf, h0 + 0.68, 0.8, 0.86, lit=lit)
    roof_eaves(P, "tile", w + 0.2, d + 0.3, h0 + h1, 2.5, y0=yf)
    chimney(P, -3.6, 3.4, h0 + h1 + 1.0, 2.6)
    for dx in (-2.2, 2.2):
        dormer(P, dx, 0.75, h0 + h1 + 0.7, "tile", lit=True)
    sign(P, 5.0, yf, h0 - 0.55, "scales", 1)
    crate(-5.6, -0.5, 0, 0.9, 6)
    barrel(5.9, -0.3, 0, 0.9)
    anchor("door", 0, -0.5, 0)
    return spec(w + 2.6, 8.8, cz=4.0)


def merchants():
    """THE MERCHANTS: a trader's wagon made into a stall: a striped awning on poles, shelves of bottles, bolts of
    cloth, sacks, crates and casks round it."""
    P = begin()
    box(P["wd"], 0, 1.2, 0.85, 4.8, 2.3, 0.28)
    box(P["wl"], 0, 2.3, 1.13, 4.8, 0.14, 0.6)
    for sx in (-1, 1):
        box(P["wl"], sx * 2.35, 1.2, 1.13, 0.14, 2.3, 0.6)
    for wx in (-1.55, 1.55):
        disc(P["wl"], wx, 0.0, 0.85, 1.6, 0.18, 14)
        disc(P["iron"], wx, -0.1, 0.85, 0.38, 0.14, 8)
        for k in range(3):
            prim("box", P["wd"], (wx, -0.12, 0.85), (1.5, 0.08, 0.11), rot=(0, k * 60, 0))
        c = cyl(P["steel"], wx, -0.02, 0.85, 1.7, 0.1, seg=14)
        c.rotation_euler = (math.pi / 2, 0, 0)
        c.location.z = 0.85
    prim("box", P["wd"], (-3.9, 1.2, 0.5), (3.4, 0.18, 0.16), rot=(0, -11, 0))
    for px in (-2.3, 2.3):
        for py in (0.15, 2.25):
            box(P["wd"], px, py, 1.13, 0.18, 0.18, 2.6)
    c1, c2 = mat("v_aw1", (112, 40, 44)), P["cloth"]
    for k in range(6):
        x = -2.55 + k * 0.85 + 0.42
        prim("box", c1 if k % 2 else c2, (x, 0.5, 4.02), (0.85, 1.9, 0.08), rot=(22, 0, 0))
        prim("box", c1 if k % 2 else c2, (x, 2.0, 4.02), (0.85, 1.9, 0.08), rot=(-22, 0, 0))
        box(c1 if k % 2 else c2, x, -0.38, 3.36, 0.85, 0.06, 0.34)
    box(P["wd"], 0, 1.2, 4.36, 5.3, 0.14, 0.14)
    box(P["wd"], 0, 2.1, 1.75, 4.2, 0.24, 0.1)
    box(P["wd"], 0, 2.1, 2.55, 4.2, 0.24, 0.1)
    bottles(P, -1.9, 2.0, 1.85, 13, 4)
    bottles(P, -1.7, 2.0, 2.65, 11, 5)
    for k in range(3):
        c = cyl(c1 if k % 2 else P["blue"], -1.1 + k * 1.1, 0.7, 1.13 + 0.16, 0.34, 1.0, seg=8)
        c.rotation_euler = (math.pi / 2, 0, 0)
    for lx in (-1.5, 1.5):
        box(P["iron"], lx, -0.3, 3.0, 0.04, 0.04, 0.4)
        lantern(lx, -0.3, 2.66, 0.9, 100)
        anchor("lantern", lx, -0.45, 2.82)
    crate(-3.2, -0.3, 0, 1.0, 10)
    crate(-3.1, -0.2, 0.8, 0.75, -8)
    crate(-2.6, -0.9, 0, 0.8, 4)
    barrel(3.1, -0.4, 0, 1.0)
    barrel(3.75, 0.5, 0, 0.9)
    sack(P, 2.6, -1.0, 0, 1.0)
    sack(P, 3.5, -1.2, 0, 0.9)
    point(0, 0.3, 2.6, 500, (1.0, 0.62, 0.3), 0.6)
    anchor("door", 0, -0.9, 0)
    return spec(8.2, 5.4, cz=2.3)


def jeweller():
    """THE JEWELLER (the card reader's house until the per-field deck left): a narrow house with a boarded gable and
    a card on its sign."""
    P = begin()
    house(w=4.8, d=4.4, floors=2, ridge="y", roof="sh", ground="pd", upper="pd", door_x=0.95, wins=[(-1.1, True)],
          up_wins=[(-1.1, False), (1.1, True)], chim=(1.3, 3.0), lamp=-0.2, sign_kind="card", sign_x=-1.6, boards=True)
    box(P["wl"], -1.9, -0.5, 0, 0.9, 0.5, 0.5)
    box(P["bone"], -1.9, -0.52, 0.5, 0.3, 0.2, 0.03)
    return spec(6.6, 9.4)


def post():
    """THE POST: a narrow post house; a dovecote rides its ridge and the letter rack stands by the door."""
    P = begin()
    r = house(w=4.8, d=4.4, floors=2, ridge="y", roof="sh", ground="st", upper="pl", door_x=-0.95, wins=[(1.1, True)],
              up_wins=[(-1.1, True), (1.1, True)], lamp=0.0, sign_kind="letter", sign_x=1.6, gable_win=True)
    cz = r["apex"]
    cy = 1.6
    box(P["bd"], 0, cy, cz - 0.3, 1.5, 1.5, 1.3)
    for dx in (-0.42, 0.0, 0.42):
        box(P["black"], dx, cy - 0.76, cz + 0.3, 0.26, 0.05, 0.36)
    box(P["wl"], 0, cy - 0.9, cz + 0.16, 1.7, 0.36, 0.07)
    pyramid(P["sh"], 0, cy, cz + 1.0, 2.0, 2.0, 1.0, tip=0.06)
    box(P["iron"], 0, cy, cz + 2.0, 0.06, 0.06, 0.6)
    dove = mat("v_dove", (150, 150, 158), (196, 196, 200), tex="stone", scale=7)
    beak = mat("v_beak", (176, 130, 70))
    for dx, dy, dz in ((0.45, -0.92, cz + 0.23), (-0.6, -0.92, cz + 0.23), (1.5, 0.2, cz - 0.9)):
        sph(dove, dx, cy + dy, dz + 0.14, 0.26, 0.4, 0.26)
        sph(dove, dx, cy + dy - 0.17, dz + 0.3, 0.17)
        cone(beak, dx, cy + dy - 0.3, dz + 0.3, 0.07, 0.14, seg=4).rotation_euler = (math.pi / 2, 0, 0)
    box(P["wd"], 1.3, -0.14, 0.8, 1.3, 0.16, 1.1)                     # the letter rack
    for i in range(3):
        for j in range(2):
            box(P["wl"], 0.9 + i * 0.4, -0.25, 0.88 + j * 0.5, 0.34, 0.1, 0.4)
            box(P["bone"], 0.9 + i * 0.4, -0.32, 1.1 + j * 0.5, 0.22, 0.04, 0.14)
    return spec(6.6, 11.0, cz=4.9)


def trade():
    """THE TRADE TABLE: a shingled shelter on four posts over a trestle table, its benches, scales and a lamp."""
    P = begin()
    for px in (-2.3, 2.3):
        for py in (0.0, 2.3):
            box(P["sd"], px, py, 0, 0.5, 0.5, 0.2)
            box(P["wd"], px, py, 0.2, 0.26, 0.26, 2.5)
    box(P["wd"], 0, 0.0, 2.6, 5.0, 0.2, 0.2)
    for sx in (-1, 1):
        beam(P["wd"], sx * 2.3, 1.9, sx * 1.6, 2.62, 0.0, 0.14, 0.16)
    roof_eaves(P, "sh", 4.8, 2.5, 2.8, 1.25, over=0.4, y0=-0.1)
    table(P, 0, 1.15, 2.6, 1.0)
    bench(P, 0, 0.35, 0, 2.2)
    bench(P, 0, 1.95, 0, 2.2)
    box(P["crim"], 0.0, 1.15, 0.8, 1.2, 1.02, 0.02)
    box(P["gold"], -0.7, 1.1, 1.2, 0.6, 0.05, 0.05)
    box(P["gold"], -0.7, 1.1, 0.8, 0.06, 0.06, 0.42)
    for dx in (-0.26, 0.26):
        disc(P["gold"], -0.7 + dx, 1.1, 1.02, 0.22, 0.04, 8)
    for k in range(3):
        cyl(P["gold"], 0.5 + k * 0.16, 1.0 + k * 0.08, 0.82, 0.16, 0.05 + k * 0.03, seg=8)
    box(P["bone"], 0.9, 1.35, 0.82, 0.4, 0.3, 0.02, rot=(0, 0, 18))
    box(P["iron"], 0, 0.0, 2.2, 0.04, 0.04, 0.4)
    lantern(0, 0.0, 1.86, 0.9, 160)
    anchor("lantern", 0, -0.15, 2.0)
    barrel(-2.9, 1.6, 0, 0.8)
    crate(2.95, 1.5, 0, 0.8, 12)
    anchor("door", 0, -0.6, 0)
    return spec(7.2, 5.0, cz=2.1)


def board():
    """THE WORLD BOARD: a notice board under a little roof, bills pinned to it, a lamp on its arm."""
    P = begin()
    for px in (-1.55, 1.55):
        box(P["sd"], px, 0.1, 0, 0.5, 0.5, 0.22)
        box(P["wd"], px, 0.1, 0.22, 0.26, 0.26, 3.0)
    box(P["wl"], 0, 0.14, 0.95, 2.9, 0.16, 1.75)
    for z in (0.95, 2.62):
        box(P["wd"], 0, 0.02, z, 3.1, 0.14, 0.14)
    roof_eaves(P, "sh", 3.3, 0.9, 3.2, 0.6, over=0.3, y0=-0.2)
    r = random.Random(5)
    paper = [P["bone"], P["cloth"], mat("v_pp3", (176, 160, 124)), mat("v_pp4", (150, 78, 64))]
    ink = mat("v_ink", (40, 32, 30))
    spots = [(-1.05, 2.0), (-0.3, 2.1), (0.5, 1.95), (1.1, 2.05), (-1.0, 1.22), (-0.25, 1.15), (1.05, 1.2)]
    for k, (x, z) in enumerate(spots):
        pw, ph = r.uniform(0.42, 0.56), r.uniform(0.5, 0.66)
        rot = r.uniform(-7, 7)
        prim("box", paper[k % 4], (x, 0.02, z + ph / 2), (pw, 0.03, ph), rot=(0, rot, 0))
        for ln in range(2):
            prim("box", ink, (x, -0.01, z + 0.16 + ln * 0.16), (pw * 0.66, 0.02, 0.05), rot=(0, rot, 0))
        sph(P["crim"], x, -0.02, z + ph - 0.07, 0.09, 0.06, 0.09, seg=6)
    box(paper[0], 0.42, 0.0, 1.1, 0.62, 0.03, 0.78)
    disc(P["crim"], 0.42, -0.04, 1.58, 0.3, 0.03, 10)
    for ln in range(3):
        box(ink, 0.42, -0.03, 1.18 + ln * 0.1, 0.44, 0.02, 0.04)
    box(P["iron"], 2.0, 0.1, 2.75, 0.7, 0.06, 0.06)
    lantern(2.25, 0.1, 2.3, 0.9, 110)
    anchor("lantern", 2.25, -0.05, 2.45)
    anchor("door", 0, -0.5, 0)
    return spec(5.2, 4.8, cz=2.0)


def trainer():
    """THE TRAINER: an armourer's lean-to: racks of swords, spears and axes, shields on the boards, a straw man
    and a target beside it."""
    P = begin()
    w = 6.2
    box(P["bd"], -0.6, 2.5, 0, w, 0.3, 3.0)
    for px in (-3.6, -0.6, 2.4):
        box(P["sd"], px, 0.1, 0, 0.5, 0.5, 0.2)
        box(P["wd"], px, 0.1, 0.2, 0.26, 0.26, 2.4)
    pent(P, -0.6, -0.3, 2.8, 2.6, 3.4, w + 0.7)
    rx, ry = -0.6, 1.9
    for x in (-2.2, 2.2):
        box(P["wd"], rx + x, ry, 0, 0.2, 0.2, 2.0)
    for z in (0.5, 1.4, 2.0):
        box(P["wd"], rx, ry, z, 4.6, 0.2, 0.14)
    bright = mat("v_steel_b", (176, 184, 204), rough=0.35)
    for k in range(9):
        x = rx - 2.0 + k * 0.5
        tilt = (k - 4) * 2.0
        if k % 3 == 0:
            prim("box", P["wl"], (x, ry - 0.14, 1.4), (0.09, 0.09, 2.3), rot=(0, tilt, 0))
            cone(bright, x - math.sin(math.radians(tilt)) * 1.1, ry - 0.14, 2.5, 0.22, 0.5, seg=4)
        elif k % 3 == 1:
            prim("box", bright, (x, ry - 0.14, 1.35), (0.16, 0.06, 1.3), rot=(0, tilt, 0))
            box(P["gold"], x, ry - 0.14, 0.62, 0.46, 0.08, 0.09)
            box(P["wd"], x, ry - 0.14, 0.22, 0.09, 0.09, 0.42)
        else:
            prim("box", P["wl"], (x, ry - 0.14, 1.1), (0.09, 0.09, 1.6), rot=(0, tilt, 0))
            box(bright, x + 0.18, ry - 0.14, 1.5, 0.46, 0.07, 0.4)
    shield(P, -2.9, 2.3, 2.3, P["crim"], 0.9)
    shield(P, 1.6, 2.3, 2.3, P["blue"], 0.9)
    wall_lantern(P, -0.6, 0.0, 1.75, 1, 100)
    sign(P, -3.6, -0.06, 1.85, "sword", -1)
    # the straw man and the target, in the open to the right
    dx_, dy_ = 3.7, 0.5
    box(P["wd"], dx_, dy_, 0, 1.0, 0.18, 0.14)
    box(P["wd"], dx_, dy_, 0, 0.18, 1.0, 0.14)
    cyl(P["wl"], dx_, dy_, 0, 0.26, 1.9, seg=8)
    box(P["wl"], dx_, dy_, 1.45, 1.4, 0.13, 0.13)
    cyl(P["straw"], dx_, dy_, 0.7, 0.76, 1.05, seg=10)
    cyl(P["crim"], dx_, dy_, 1.1, 0.82, 0.12, seg=10)
    sph(P["straw"], dx_, dy_, 2.05, 0.5)
    cone(P["iron"], dx_, dy_, 2.2, 0.52, 0.28, seg=8)
    for lx in (-0.4, 0.4):
        prim("box", P["wd"], (2.85 + lx, 2.3, 0.65), (0.12, 0.12, 1.3), rot=(lx * 12, 0, 0))
    for r_, m_ in [(1.3, P["bone"]), (0.95, P["crim"]), (0.6, P["bone"]), (0.26, P["crim"])]:
        disc(m_, 2.85, 2.05 - (1.3 - r_) * 0.03, 1.4, r_, 0.08, 14)
    box(P["straw"], -3.9, -0.7, 0, 1.0, 0.64, 0.56)
    anchor("door", -0.6, -0.5, 0)
    return spec(9.6, 5.0, cz=2.0)


def trial():
    """THE CLASS TRIAL: the foot of an old watchtower across the water; a barred archway between two cressets."""
    P = begin()
    w, d, h = 6.4, 4.4, 6.0
    aw, ah = 2.3, 3.3
    L.arch_wall(P["ashd"], 0, 0.5, 0, w, 1.0, h, [0.0], aw, ah)
    box(P["ashd"], 0, d / 2 + 0.5, 0, w, d - 1.0, h)
    box(P["sd"], 0, d / 2 - 0.02, 0, w + 0.24, d + 0.24, 0.44)
    box(P["black"], 0, 1.02, 0.1, aw, 0.1, ah)
    glow = mat("v_trial_glow", (150, 74, 30), emit=0.7)
    box(glow, 0, 1.0, 0.1, aw - 0.5, 0.05, ah - 1.2)
    for k in range(6):
        box(P["iron"], -0.95 + k * 0.38, 0.5, 0.1, 0.1, 0.1, ah - 0.3)
    for z in (0.9, 2.0):
        box(P["iron"], 0, 0.5, z, aw, 0.1, 0.1)
    box(P["sl"], 0, -0.06, ah - 0.2, 0.56, 0.2, 0.74)
    box(P["sl"], 0, -0.05, h - 0.3, w + 0.3, 0.24, 0.3)
    r = random.Random(3)
    for k in range(5):                                                # merlons, two of them broken
        mh = 0.9 if k not in (1, 4) else r.uniform(0.25, 0.5)
        box(P["ashd"], -2.6 + k * 1.3, 0.4, h, 0.8, 0.8, mh)
    for sx in (-1, 1):
        box(P["ash"], sx * (aw / 2 + 0.5), -0.25, 0, 0.8, 0.5, 2.6)
        torch(P, sx * (aw / 2 + 0.5), -0.6, 1.9)
        banner(P, sx * 2.45, -0.08, 5.2, 0.8, 1.9, emblem=False)
        beam(P["gold"], sx * 2.45, 3.7, sx * 2.45, 4.8, -0.12, 0.08, 0.04)
        box(P["gold"], sx * 2.45, -0.12, 4.42, 0.36, 0.04, 0.08)
        box(P["dark"], sx * 2.45, -0.02, 1.3, 0.2, 0.1, 0.8)
    box(P["dark"], 0, -0.02, 4.4, 0.22, 0.1, 0.9)
    for i in range(3):
        box(P["sd"], 0, -0.5 - i * 0.4, 0, aw + 1.4 - i * 0.3, 0.44, 0.3 - i * 0.09)
    anchor("door", 0, -1.4, 0)
    point(0, 0.2, 1.6, 120, (1.0, 0.5, 0.2), 0.4)
    return spec(w + 1.4, 8.8, cz=4.0)


# ---------------------------------------------------------------- the doors to the other places
def to_tavern():
    """THE TAVERN: a broad thatched inn, lit at every window, a tankard on its sign, a bench and casks outside."""
    P = begin()
    r = house(w=9.0, d=4.8, floors=2, ridge="x", roof="th", ground="st", upper="pl", door_x=-0.6, arch=True, door_w=1.3,
              wins=[(-3.2, True), (1.6, True), (3.4, True)], up_wins=[(-3.3, True), (-1.1, False), (1.1, True), (3.3, True)],
              lamp=0.5, sign_kind="tankard", sign_x=-4.5)
    chimney(P, -3.4, 3.0, r["top"] + 0.6, 3.2)
    chimney(P, 3.3, 3.2, r["top"] + 0.6, 3.0, smoke=False)
    bench(P, 2.5, -0.7, 0, 2.2)
    barrel(-2.6, -0.6, 0, 0.9)
    barrel(-3.4, -0.5, 0, 1.0)
    tankard(P, 2.1, -0.7, 0.5)
    crate(4.0, -0.7, 0, 0.8, 8)
    return spec(11.6, 8.6, cz=3.9)


def to_hall():
    """THE GUILD HALL: a hall of dressed stone, tall leaded lights, a great door up three steps, slate above."""
    P = begin()
    w, d, h = 10.0, 5.2, 4.4
    box(P["ash"], 0, d / 2, 0, w, d, h)
    box(P["sd"], 0, d / 2 - 0.02, 0, w + 0.2, d + 0.2, 0.5)
    for bx in (-4.9, -2.45, 2.45, 4.9):                                # buttresses
        box(P["ash"], bx, -0.22, 0, 0.6, 0.5, 3.3)
        prim("box", P["sl"], (bx, -0.14, 3.4), (0.6, 0.66, 0.26), rot=(26, 0, 0))
    box(P["sl"], 0, -0.03, h - 0.3, w + 0.3, 0.2, 0.3)
    for wx in (-3.7, -1.25 - 0.0, 1.25, 3.7):
        if abs(wx) > 2:
            arch_window(P, wx, 0.0, 1.2, 0.95, 2.3, lit=True)
    idoor = P["door"]
    for i in range(3):
        box(P["sd"], 0, -0.4 - i * 0.36, 0, 3.4 - i * 0.3, 0.4, 0.36 - i * 0.12)
    box(P["sl"], 0, -0.08, 0.36, 2.5, 0.24, 2.5)
    disc(P["sl"], 0, -0.08, 2.86, 2.5, 0.24, 16)
    for sx in (-1, 1):
        box(idoor, sx * 0.5, -0.18, 0.36, 0.98, 0.14, 2.5)
        for hz in (0.9, 2.2):
            box(P["iron"], sx * 0.5, -0.27, hz, 0.8, 0.04, 0.1)
        sph(P["gold"], sx * 0.16, -0.3, 1.55, 0.15, 0.1, 0.15, seg=6)
    disc(idoor, 0, -0.18, 2.84, 1.98, 0.14, 16)
    box(P["iron"], 0, -0.26, 0.36, 0.05, 0.05, 3.4)
    shield(P, 0, -0.14, 3.75, P["blue"], 0.0)
    box(P["blue"], 0, -0.16, 3.72, 0.62, 0.08, 0.42)
    tri(P["blue"], [(-0.31, 3.72), (0, 3.38), (0.31, 3.72)], -0.2, -0.12)
    box(P["gold"], 0, -0.22, 3.5, 0.1, 0.05, 0.6)
    box(P["gold"], 0, -0.22, 3.86, 0.44, 0.05, 0.1)
    for sx in (-1, 1):
        wall_lantern(P, sx * 1.6, 0.0, 2.0, sx, 80)
        banner(P, sx * 2.45, -0.5, 3.2, 0.5, 1.2, m=P["blue"], emblem=False)
    roof_eaves(P, "slate", w, d, h, 2.9, y0=0.0)
    box(P["bd"], 0, d / 2, h + 2.5, 0.9, 0.9, 1.2)                     # a fleche on the ridge
    box(P["dark"], 0, d / 2 - 0.46, h + 2.9, 0.5, 0.05, 0.5)
    pyramid(P["slate"], 0, d / 2, h + 3.7, 1.3, 1.3, 1.5)
    box(P["gold"], 0, d / 2, h + 5.2, 0.08, 0.08, 0.5)
    anchor("door", 0, -1.3, 0)
    return spec(w + 1.4, 10.2, cz=4.7)


def lych(P, kind, w=3.0):
    """A timber gateway in the palisade: two posts, a beam, a little roof, a sign hung under it; logs each side."""
    for sx in (-1, 1):
        box(P["sd"], sx * (w / 2 + 0.2), 0.1, 0, 0.7, 0.7, 0.26)
        box(P["wd"], sx * (w / 2 + 0.2), 0.1, 0.26, 0.4, 0.4, 3.1)
        beam(P["wd"], sx * (w / 2 + 0.05), 2.5, sx * (w / 2 - 0.75), 3.3, 0.1, 0.2, 0.26)
        palis(P, sx * (w / 2 + 0.55), sx * (w / 2 + 1.75), 0.3, seed=7 + int(sx))
        wall_lantern(P, sx * (w / 2 + 0.2), -0.1, 1.7, -sx, 80)
    box(P["wd"], 0, 0.1, 3.3, w + 1.1, 0.4, 0.3)
    roof_eaves(P, "sh", w + 0.9, 1.3, 3.6, 0.9, over=0.35, y0=-0.55)
    box(P["iron"], -0.3, -0.1, 2.98, 0.04, 0.04, 0.34)
    box(P["iron"], 0.3, -0.1, 2.98, 0.04, 0.04, 0.34)
    box(P["wl"], 0, -0.1, 2.2, 0.96, 0.1, 0.8)
    box(P["wd"], 0, -0.1, 2.16, 1.04, 0.12, 0.07)
    bx, f, z = 0.0, -0.17, 2.32
    if kind == "house":
        box(P["bone"], bx, f, z + 0.02, 0.36, 0.05, 0.26)
        tri(P["crim"], [(bx - 0.26, z + 0.28), (bx + 0.26, z + 0.28), (bx, z + 0.52)], f - 0.03, f + 0.02)
    else:
        box(P["bone"], bx, f, z + 0.02, 0.5, 0.05, 0.14)
        for k in range(4):
            box(P["crim"] if k % 2 else P["cloth"], bx - 0.21 + k * 0.14, f, z + 0.3, 0.14, 0.05, 0.2)
    anchor("door", 0, -0.4, 0)


def palis(P, x0, x1, y, seed=1, h=3.0):
    """A run of sharpened logs from x0 to x1 at depth y, lashed with two poles."""
    r = random.Random(seed)
    a, b = min(x0, x1), max(x0, x1)
    n = max(1, int(round((b - a) / 0.36)))
    for k in range(n):
        x = a + (k + 0.5) * (b - a) / n
        hh = h + r.uniform(-0.2, 0.25)
        cyl(P["log"] if k % 3 else P["bark"], x, y, 0, 0.36, hh, seg=7)
        cone(P["log"], x, y, hh, 0.36, 0.42, seg=7)
    for z in (1.0, 2.2):
        box(P["wd"], (a + b) / 2, y - 0.2, z, b - a, 0.1, 0.12)


def to_street():
    """THE HOUSES: the gateway in the north wall that leads to the streets of houses."""
    P = begin()
    lych(P, "house")
    return spec(7.0, 5.4, cz=2.3)


def to_market():
    """MARKET SQUARE: the gateway in the north wall to the square where heroes keep their stalls."""
    P = begin()
    lych(P, "stall")
    for sx in (-1, 1):
        box(P["crim"] if sx > 0 else P["cloth"], sx * 0.9, -0.5, 3.1, 0.5, 0.05, 0.34)
    return spec(7.0, 5.4, cz=2.3)


def to_yard():
    """THE TRAINING YARD: a timber gateway under a little shingled roof in a palisade of stakes, the yard's sign of
    crossed swords hung from its beam; inside, over the stakes, a straw man, a rack of spears and a butt with arrows."""
    P = begin()
    # what shows over the stakes: the straw man and a spear rack to the left, the archery butt to the right
    dx_, dy_ = -2.3, 2.2
    cyl(P["wl"], dx_, dy_, 0, 0.26, 2.0, seg=8)
    box(P["wl"], dx_, dy_, 1.55, 1.4, 0.13, 0.13)
    cyl(P["straw"], dx_, dy_, 0.8, 0.76, 1.05, seg=10)
    cyl(P["crim"], dx_, dy_, 1.2, 0.82, 0.12, seg=10)
    sph(P["straw"], dx_, dy_, 2.15, 0.5)
    cone(P["iron"], dx_, dy_, 2.3, 0.52, 0.28, seg=8)
    bright = mat("v_steel_b", (176, 184, 204), rough=0.35)
    for k in range(4):
        x = -3.4 + k * 0.32
        prim("box", P["wl"], (x, 2.6, 1.3), (0.08, 0.08, 2.6), rot=(0, (k - 1.5) * 3, 0))
        cone(bright, x, 2.6, 2.6, 0.2, 0.45, seg=4)
    for lx in (-0.4, 0.4):
        prim("box", P["wd"], (2.5 + lx, 2.5, 0.8), (0.12, 0.12, 1.7), rot=(lx * 12, 0, 0))
    for r_, m_ in [(1.3, P["bone"]), (0.95, P["crim"]), (0.6, P["bone"]), (0.26, P["crim"])]:
        disc(m_, 2.5, 2.25 - (1.3 - r_) * 0.03, 1.6, r_, 0.08, 14)
    for ax, az in ((2.6, 1.7), (2.2, 1.4)):
        prim("box", P["wl"], (ax, 1.9, az), (0.04, 0.6, 0.04), rot=(8, 0, 10))
    # the stakes each side of the way in, lashed, a little lower than the town's wall
    for sx in (-1, 1):
        palis(P, sx * 1.55, sx * 3.6, 0.3, seed=21 + int(sx), h=1.6)
        box(P["sd"], sx * 1.35, 0.1, 0, 0.6, 0.6, 0.24)
        box(P["wd"], sx * 1.35, 0.1, 0.24, 0.36, 0.36, 2.9)
        beam(P["wd"], sx * 1.2, 2.3, sx * 0.55, 2.9, 0.1, 0.18, 0.22)
        prim("box", P["wl"], (sx * 0.95, 0.45, 0.75), (0.1, 0.8, 1.35), rot=(0, 0, sx * 25))   # a leaf, swung back
    box(P["wd"], 0, 0.1, 2.9, 3.4, 0.36, 0.28)
    roof_eaves(P, "sh", 3.2, 1.1, 3.18, 0.75, over=0.3, y0=-0.45)
    # the sign: two crossed swords on a board, hung under the beam
    for sx in (-0.35, 0.35):
        box(P["iron"], sx, -0.15, 2.5, 0.04, 0.04, 0.4)
    box(P["wl"], 0, -0.15, 1.9, 1.0, 0.1, 0.62)
    box(P["wd"], 0, -0.15, 1.86, 1.08, 0.12, 0.06)
    for sg in (-1, 1):
        beam(P["steel"], -sg * 0.32, 1.98, sg * 0.32, 2.42, -0.22, 0.07, 0.04)
        box(P["gold"], -sg * 0.28, -0.24, 2.0, 0.18, 0.04, 0.05)
    box(P["straw"], 3.0, -0.4, 0, 1.0, 0.64, 0.56)
    box(P["straw"], 3.1, -0.4, 0.56, 0.9, 0.6, 0.5)
    wall_lantern(P, -1.35, -0.1, 1.6, -1, 90)
    anchor("door", 0, -0.4, 0)
    return spec(7.4, 4.2, cz=1.7)


# ---------------------------------------------------------------- homes and outbuildings
def cottage_a():
    """A thatched fieldstone cottage, its eaves to the lane."""
    begin()
    house(w=6.0, d=4.4, roof="th", ground="st", door_x=-0.5, wins=((-2.1, True), (1.7, False)), chim=(2.1, 2.5), lamp=0.5)
    return spec(7.4, 6.8)


def cottage_b():
    """A jettied house, its plastered gable to the lane."""
    begin()
    house(w=4.6, d=5.0, floors=2, ridge="y", roof="sh", ground="st", upper="pl", door_x=-0.9, wins=((1.1, True),),
          up_wins=((-1.1, False), (1.1, True)), gable_win=True, lamp=-0.1)
    return spec(6.4, 9.6)


def cottage_c():
    """A low plastered cottage under shingles, a wood store against its side."""
    P = begin()
    house(w=5.2, d=4.0, roof="sh", ground="pl", door_x=1.0, wins=((-1.2, True),), chim=(-1.7, 2.2))
    for px in (-3.3, -4.3):
        box(P["wd"], px, 0.3, 0, 0.16, 0.16, 1.5)
    pent(P, -3.6, 0.0, 1.5, 1.55, 2.0, 2.1)
    for row in range(3):
        for k in range(4 - row % 2):
            x = -4.15 + k * 0.36 + (0.18 if row % 2 else 0)
            prim("cyl", P["log"] if (k + row) % 3 else P["bark"], (x, 0.75, 0.2 + row * 0.31), (0.34, 0.34, 1.0), rot=(90, 0, 0), seg=7, r2=1.0)
            disc(P["wl"], x, 0.24, 0.2 + row * 0.31, 0.24, 0.03, 7)
    return spec(9.4, 6.4)


def stable():
    """An open cart shed: oak posts, a shingled lean-to roof, hay, a trough."""
    P = begin()
    w, d = 6.6, 3.4
    box(P["bd"], 0, d, 0, w, 0.2, 3.1)
    for sx in (-1, 1):
        box(P["bd"], sx * (w / 2 - 0.1), d / 2 + 0.3, 0, 0.2, d - 0.6, 2.4)
    for px in (-w / 2 + 0.15, -0.6, w / 2 - 0.15):
        box(P["sd"], px, 0.1, 0, 0.5, 0.5, 0.24)
        box(P["wd"], px, 0.1, 0.24, 0.26, 0.26, 2.0)
        beam(P["wd"], px - 0.5, 2.2, px, 1.7, 0.1, 0.12, 0.12)
        beam(P["wd"], px + 0.5, 2.2, px, 1.7, 0.1, 0.12, 0.12)
    box(P["wd"], 0, 0.1, 2.2, w + 0.2, 0.3, 0.24)
    pent(P, 0, -0.5, d + 0.3, 2.5, 3.4, w + 0.8)
    sph(P["hay"], -2.0, 2.2, 0.5, 2.4, 1.8, 1.9)
    sph(P["hay"], -1.0, 2.7, 0.3, 1.6, 1.4, 1.3)
    box(P["hay"], -1.6, 1.3, 0, 2.6, 1.2, 0.16)
    box(P["wd"], 1.7, 2.3, 0.3, 2.0, 0.6, 0.4)                       # the trough
    box(mat("v_trough", (30, 44, 66)), 1.7, 2.3, 0.64, 1.8, 0.44, 0.04)
    for sx in (-1, 1):
        box(P["wd"], 1.7 + sx * 0.8, 2.3, 0, 0.14, 0.5, 0.3)
    prim("box", P["wl"], (2.7, 1.2, 0.95), (0.08, 0.08, 1.9), rot=(-14, 0, 0))      # a hay fork
    box(P["iron"], 2.7, 1.0, 1.85, 0.3, 0.04, 0.04)
    wall_lantern(P, -0.6, 0.1, 1.5, 1, 60)
    return spec(8.4, 5.4)


# ---------------------------------------------------------------- props of the lanes
def well():
    """The well on the green: a fieldstone ring, a windlass under a little shingle roof, a bucket."""
    P = begin()
    cyl(P["st"], 0, 0, 0, 1.9, 0.9, seg=12)
    cyl(P["sd"], 0, 0, 0.86, 2.0, 0.1, seg=12)
    cyl(P["black"], 0, 0, 0.9, 1.4, 0.07, seg=12)
    cyl(mat("v_wellwater", (34, 52, 78)), 0, 0.1, 0.92, 1.0, 0.06, seg=10)
    for sx in (-1, 1):
        box(P["wd"], sx * 0.98, 0, 0.3, 0.2, 0.2, 2.35)
    prim("cyl", P["wl"], (0, 0, 2.0), (0.3, 0.3, 1.8), rot=(0, 90, 0), seg=8, r2=1.0)
    box(P["iron"], 1.2, 0, 1.75, 0.06, 0.06, 0.5)
    box(P["iron"], 1.2, -0.15, 1.75, 0.06, 0.3, 0.06)
    box(P["rope"], 0.1, 0, 1.3, 0.05, 0.05, 0.72)
    cyl(P["wl"], 0.1, 0, 0.98, 0.4, 0.36, top=1.15, seg=8)
    gable(P["sh"], 0, 0, 2.6, 2.8, 2.0, 0.95, ridge="x")
    box(P["wd"], 0, 0, 2.52, 2.5, 0.16, 0.12)
    cyl(P["wl"], 1.35, -0.55, 0, 0.42, 0.4, top=1.15, seg=8)
    box(P["black"], 1.35, -0.55, 0.4, 0.3, 0.3, 0.02)
    return spec(4.0, 4.6)


def cart():
    """A hand cart, its shafts on the ground, loaded with sacks and a keg."""
    P = begin()
    cy = 0.85
    box(P["wl"], 0, cy, 0.62, 2.4, 1.3, 0.12)
    for sy in (-1, 1):
        box(P["wd"], 0, cy + sy * 0.62, 0.74, 2.4, 0.08, 0.42)
        disc(P["wd"], -0.15, cy + sy * 0.8, 0.56, 1.12, 0.1, 12)
        disc(P["wl"], -0.15, cy + sy * 0.8 - 0.03, 0.56, 0.84, 0.1, 12)
        disc(P["iron"], -0.15, cy + sy * 0.8 - 0.06, 0.56, 0.26, 0.1, 8)
        for a in (0, 45, 90, 135):
            prim("box", P["wd"], (-0.15, cy + sy * 0.8 - 0.05, 0.56), (0.98, 0.05, 0.08), rot=(0, a, 0))
        beam(P["wl"], 1.2, 0.66, 2.8, 0.1, cy + sy * 0.5, 0.1, 0.1)
    for sx in (-1.18, 1.18):
        box(P["wd"], sx, cy, 0.74, 0.08, 1.3, 0.42)
    box(P["wd"], -1.0, cy, 0.0, 0.1, 0.1, 0.62)
    sack(P, -0.6, cy - 0.1, 0.74, 0.9)
    sack(P, 0.15, cy + 0.2, 0.74, 1.0)
    sack(P, 0.75, cy - 0.15, 0.74, 0.8)
    barrel(-0.2, cy - 0.2, 0.74, 0.5)
    return spec(5.0, 2.8)


def woodpile():
    """Split logs stacked between two stakes, the chopping block and its axe."""
    P = begin()
    for row in range(4):
        n = 7 - row
        for k in range(n):
            x = (k - (n - 1) / 2) * 0.36
            z = 0.18 + row * 0.31
            prim("cyl", P["log"] if (k + row) % 3 else P["bark"], (x, 0.62, z), (0.34, 0.34, 1.2), rot=(90, 0, 0), seg=7, r2=1.0)
            disc(P["wl"], x, 0.01, z, 0.25, 0.03, 7)
    for sx in (-1, 1):
        box(P["wd"], sx * 1.36, 0.6, 0, 0.14, 0.14, 1.5)
    cyl(P["log"], 2.3, 0.4, 0, 0.62, 0.5, seg=8)
    cyl(P["wl"], 2.3, 0.4, 0.5, 0.56, 0.03, seg=8)
    prim("box", P["wl"], (2.42, 0.4, 0.86), (0.07, 0.07, 0.8), rot=(0, 24, 0))
    prim("box", P["steel"], (2.27, 0.4, 0.62), (0.3, 0.06, 0.2), rot=(0, 24, 0))
    return spec(5.0, 2.6)


def barrels():
    """Barrels, a crate and a sack stood against a wall."""
    P = begin()
    barrel(-0.8, 0.5, 0, 1.0)
    barrel(0.15, 0.6, 0, 1.0)
    barrel(-0.3, 0.55, 1.05, 0.8)
    crate(1.15, 0.55, 0, 1.0, 8)
    sack(P, 1.9, 0.5, 0, 1.0)
    return spec(4.0, 2.8)


def crates():
    P = begin()
    crate(-0.5, 0.5, 0, 1.1, -6)
    crate(0.55, 0.55, 0, 1.0, 10)
    crate(0.0, 0.5, 0.88, 0.8, 20)
    sack(P, -1.4, 0.4, 0, 0.9)
    return spec(3.6, 2.6)


def lamp():
    """A lantern on an oak post: the light of the lanes."""
    P = begin()
    box(P["sd"], 0, 0, 0, 0.5, 0.5, 0.26)
    box(P["wd"], 0, 0, 0.26, 0.2, 0.2, 2.7)
    box(P["wd"], 0.3, 0, 2.78, 0.86, 0.12, 0.12)
    beam(P["wd"], 0.06, 2.4, 0.5, 2.8, 0, 0.1, 0.1)
    box(P["iron"], 0.56, 0, 2.52, 0.04, 0.04, 0.26)
    lantern(0.56, 0, 2.14, 1.0, 90)
    anchor("lantern", 0.56, -0.15, 2.3)
    return spec(2.0, 3.8)


def pier():
    """A low stone pier with a lantern: the ends of the bridge and the jetty."""
    P = begin()
    box(P["st"], 0, 0, 0, 0.6, 0.6, 1.1)
    box(P["sl"], 0, 0, 1.1, 0.74, 0.74, 0.14)
    lantern(0, 0, 1.24, 1.0, 80)
    anchor("lantern", 0, -0.15, 1.4)
    return spec(1.4, 2.4)


def mooring():
    P = begin()
    cyl(P["log"], 0, 0, 0, 0.3, 1.0, seg=7)
    cyl(P["rope"], 0, 0, 0.6, 0.36, 0.14, seg=7)
    return spec(1.0, 1.8)


def campfire():
    """A fire ring by the water: stones, a heap of logs, a pot on its iron. The client lights it (anchor fire)."""
    P = begin()
    for k in range(9):
        a = k / 9 * math.tau
        sph(P["st"] if k % 2 else P["sl"], math.cos(a) * 0.85, 0.85 + math.sin(a) * 0.85, 0.12, 0.5, 0.46, 0.34, seg=6)
    cyl(P["black"], 0, 0.85, 0.02, 1.4, 0.06, seg=10)
    box(P["coal"], 0, 0.85, 0.08, 0.8, 0.8, 0.05)
    for k, rz in enumerate((20, 80, 140)):
        prim("cyl", P["log"], (0, 0.85, 0.2 + 0.05 * k), (0.2, 0.2, 1.3), rot=(90, 0, rz), seg=6, r2=0.85)
    anchor("fire", 0, 0.85, 0.3, 1.1)
    point(0, 0.5, 0.9, 500, (1.0, 0.55, 0.22), 0.4)
    return spec(2.6, 1.8)


def log_seat():
    P = begin()
    prim("cyl", P["bark"], (0, 0.3, 0.28), (0.56, 0.56, 2.0), rot=(0, 90, 0), seg=8, r2=0.92)
    for sx in (-1, 1):
        prim("cyl", P["wl"], (sx * 1.0, 0.3, 0.28), (0.5, 0.5, 0.03), rot=(0, 90, 0), seg=8, r2=1.0)
    return spec(3.0, 1.4)


def haystack():
    P = begin()
    sph(P["hay"], 0, 1.0, 0.7, 2.6, 2.2, 2.6)
    cone(P["hay"], 0, 1.0, 1.4, 2.0, 1.2, seg=9)
    box(P["wd"], 0, 1.0, 2.3, 0.08, 0.08, 0.7)
    return spec(3.8, 4.0)


def fence():
    """Four metres of post-and-rail fence."""
    P = begin()
    for k in range(4):
        box(P["wd"], -2.0 + k * 1.333, 0.08, 0, 0.16, 0.16, 1.15 + (0.06 if k % 2 else 0))
    for z, dz in ((0.42, 0.03), (0.86, -0.02)):
        beam(P["wl"], -2.1, z, 2.1, z + dz, 0.02, 0.12, 0.08)
    return spec(5.0, 1.9)


def palisade():
    """Eight metres of the town's wall of sharpened logs."""
    P = begin()
    palis(P, -4.0, 4.0, 0.2, 3, 3.3)
    return spec(9.0, 4.6)


def palisade_b():
    P = begin()
    palis(P, -4.0, 4.0, 0.2, 8, 3.3)
    box(P["wd"], 1.0, -0.1, 0, 0.3, 0.3, 3.9)                        # a taller post with a cresset
    torch(P, 1.0, -0.35, 3.1)
    return spec(9.0, 5.2)


def signpost():
    P = begin()
    box(P["wd"], 0, 0, 0, 0.18, 0.18, 2.6)
    for k, (sg, z) in enumerate(((1, 2.2), (-1, 1.85), (1, 1.5))):
        box(P["wl"], sg * 0.55, -0.1, z, 1.0, 0.06, 0.26)
        tri(P["wl"], [(sg * 1.05, z), (sg * 1.25, z + 0.13), (sg * 1.05, z + 0.26)][::sg], -0.13, -0.07)
    return spec(3.2, 3.4)


def boat():
    """A rowing boat, moored: tarred boards, two thwarts, the oars shipped."""
    P = begin()
    tar = mat("v_tar", (36, 30, 28), (62, 50, 42), tex="plank", scale=4.0)
    side = [(-1.7, 0.56), (-1.25, 0.0), (1.2, 0.0), (1.9, 0.62)]
    tri(tar, side, 0.0, 0.08)
    tri(tar, side, 1.02, 1.1)
    box(tar, -0.02, 0.55, 0.0, 2.45, 1.1, 0.08)
    slab(tar, 1.2, 0.0, 1.9, 0.62, 0.0, 1.1, 0.08)
    slab(tar, -1.7, 0.56, -1.25, 0.0, 0.0, 1.1, 0.08)
    for tx in (-0.5, 0.5):
        box(P["wl"], tx, 0.55, 0.34, 0.26, 1.0, 0.06)
    box(P["wl"], 0, 0.0, 0.5, 3.3, 0.06, 0.08)
    prim("box", P["wl"], (0.1, 0.4, 0.44), (2.6, 0.07, 0.06), rot=(0, -3, 6))
    prim("box", P["wl"], (0.0, 0.75, 0.44), (2.6, 0.07, 0.06), rot=(0, 2, -5))
    box(P["rope"], 1.45, 0.55, 0.1, 0.3, 0.3, 0.1)
    return spec(4.6, 2.0)


# ---------------------------------------------------------------- trees, bushes, stones
def crown(m, cx, cy, cz, rx, ry, rz, n, seed, s0, s1, m2=None):
    """A low crown of foliage (bushes): n overlapping clumps scattered in an ellipsoid."""
    r = random.Random(seed)
    for k in range(n):
        a = r.uniform(0, math.tau)
        u = r.uniform(0.2, 1.0)
        s = r.uniform(s0, s1)
        sph(m2 if (m2 is not None and k % 3 == 0) else m, cx + math.cos(a) * rx * u, cy + math.sin(a) * ry * u,
            cz + r.uniform(-rz, rz) * (1.0 - u * 0.5), s, s, s * 0.8, seg=8)


def lobe(m, cx, cy, cz, r, n, seed, s0=0.9, s1=1.5, squash=0.82):
    """One bough's mass of leaves: a core ball with n small clumps over its upper surface, all one material so the
    picture's seams fall between boughs, not between clumps."""
    rnd = random.Random(seed)
    sph(m, cx, cy, cz, r * 1.7, r * 1.5, r * 1.45 * squash, seg=9)
    for _k in range(n):
        u = rnd.uniform(-0.5, 1.0)
        a = rnd.uniform(0, math.tau)
        rr = math.sqrt(max(0.0, 1.0 - u * u))
        s = rnd.uniform(s0, s1)
        sph(m, cx + math.cos(a) * rr * r, cy + math.sin(a) * rr * r * 0.8, cz + u * r * squash, s, s, s * 0.84, seg=8)


def leaves():
    return [mat("v_leaf", (26, 46, 30), (58, 88, 48), tex="stone", scale=4.5, edge=0.7),
            mat("v_leaf2", (22, 38, 34), (46, 72, 56), tex="stone", scale=4.5, edge=0.7),
            mat("v_leaf3", (34, 54, 30), (70, 100, 50), tex="stone", scale=5.0, edge=0.7)]


def _oak(seed, s, lean):
    P = begin()
    lv = leaves()
    cone(P["bark"], 0, 0, 0, 1.4 * s, 0.9 * s, seg=8)
    prim("cyl", P["bark"], (lean * 0.5, 0, 1.8 * s), (0.78 * s, 0.78 * s, 3.6 * s), rot=(0, lean * 9, 0), seg=8, r2=0.62)
    for bx, bz, ang in ((-1.0, 3.7, -48), (1.0, 3.9, 44), (0.2, 4.3, 8), (-0.4, 3.2, -70)):
        prim("cyl", P["bark"], (lean + bx * s, 0, bz * s), (0.3 * s, 0.3 * s, 2.4 * s), rot=(0, ang, 0), seg=6, r2=0.5)
    rnd = random.Random(seed)
    spots = [(0.0, 0.2, 6.3, 1.7), (-2.0, 0.2, 5.2, 1.35), (1.9, 0.1, 5.4, 1.45), (0.5, -0.7, 4.9, 1.25),
             (-0.9, 0.9, 6.9, 1.2), (1.1, 0.9, 6.7, 1.15), (-2.6, 0.5, 4.3, 0.9), (2.7, 0.4, 4.5, 0.95)]
    for k, (x, y, z, r) in enumerate(spots):
        lobe(lv[(k + seed) % 3], lean + (x + rnd.uniform(-0.25, 0.25)) * s, y, (z + rnd.uniform(-0.2, 0.2)) * s, r * s,
             11, seed * 31 + k, 0.8 * s, 1.35 * s)
    return spec(9.4 * s, 10.2 * s)


def tree_oak():
    return _oak(3, 1.0, 0.3)


def tree_oak_b():
    return _oak(11, 0.8, -0.4)


def _pine(seed, s):
    """A fir: tier on tier of drooping boughs, each tier a ring of tapering sprays round a core."""
    P = begin()
    rnd = random.Random(seed)
    ms = [P["pine"], mat("v_pine2", (14, 28, 30), (30, 52, 48), tex="stone", scale=5.5, edge=0.7)]
    cyl(P["bark"], 0, 0, 0, 0.5 * s, 3.0 * s, top=0.6, seg=7)
    tiers = 8
    for k in range(tiers):
        f = k / (tiers - 1)
        z = (1.9 + 7.3 * f ** 0.92) * s
        r = (2.35 * (1.0 - f) ** 0.85 + 0.32) * s
        m = ms[k % 2]
        cone(m, 0, 0, z - 0.5 * s, r * 1.25, (1.5 + 0.9 * (1.0 - f)) * s, seg=8)
        n = max(5, int(9 - k * 0.5))
        for j in range(n):
            a = (j + 0.5 * (k % 2) + rnd.uniform(-0.15, 0.15)) / n * 360.0
            ln = r * rnd.uniform(0.95, 1.2)
            cx = math.cos(math.radians(a)) * ln * 0.45
            cy = math.sin(math.radians(a)) * ln * 0.45
            prim("cyl", m, (cx, cy, z - 0.12 * s - 0.1 * ln), (0.85 * s * (1.0 - 0.4 * f), 0.5 * s, ln * 1.15),
                 rot=(0, 104 + rnd.uniform(-4, 6), a), seg=6, r2=0.08)
    cone(ms[0], 0, 0, 9.0 * s, 0.5 * s, 1.3 * s, seg=6)
    return spec(6.4 * s, 12.0 * s)


def tree_pine():
    return _pine(1, 1.0)


def tree_pine_b():
    return _pine(5, 0.76)


def tree_birch():
    P = begin()
    lv = [mat("v_leaf_lt", (50, 74, 40), (98, 126, 64), tex="stone", scale=5.0, edge=0.7),
          mat("v_leaf_lt2", (44, 68, 44), (86, 116, 70), tex="stone", scale=5.0, edge=0.7)]
    prim("cyl", P["birch"], (0.14, 0, 2.8), (0.28, 0.28, 5.6), rot=(0, 3, 0), seg=7, r2=0.5)
    for k, z in enumerate((0.7, 1.5, 2.2, 3.0, 3.7)):
        box(P["dark"], 0.04 + z * 0.052 + (0.05 if k % 2 else -0.05), -0.13, z, 0.16, 0.04, 0.07)
    prim("cyl", P["birch"], (0.8, 0, 4.3), (0.12, 0.12, 1.6), rot=(0, 44, 0), seg=5, r2=0.4)
    prim("cyl", P["birch"], (-0.35, 0, 4.6), (0.12, 0.12, 1.4), rot=(0, -36, 0), seg=5, r2=0.4)
    for k, (x, y, z, r) in enumerate(((0.3, 0.1, 6.0, 0.95), (1.2, 0.0, 5.1, 0.75), (-0.6, 0.1, 5.3, 0.8), (0.2, -0.4, 4.9, 0.6))):
        lobe(lv[k % 2], x, y, z, r, 9, 40 + k, 0.5, 0.85)
    return spec(5.0, 8.6)


def tree_willow():
    """A willow leaning over the water, its withies hanging."""
    P = begin()
    r = random.Random(7)
    ms = [mat("v_willow", (40, 62, 40), (86, 114, 62), tex="stone", scale=6.0, edge=0.7),
          mat("v_willow2", (34, 54, 40), (72, 100, 62), tex="stone", scale=6.0, edge=0.7)]
    cone(P["bark"], 0, 0, 0, 1.5, 0.9, seg=8)
    prim("cyl", P["bark"], (0.12, 0, 1.5), (0.86, 0.86, 3.1), rot=(0, 6, 0), seg=8, r2=0.6)
    for k, (x, y, z, rr) in enumerate(((0.25, 0.2, 4.6, 1.7), (-1.5, 0.2, 4.2, 1.2), (1.9, 0.1, 4.2, 1.25), (0.3, -0.8, 4.1, 1.2))):
        lobe(ms[0], x, y, z, rr, 10, 70 + k, 0.8, 1.3, 0.7)
    for k in range(44):
        a = k / 44 * math.tau + r.uniform(-0.1, 0.1)
        u = r.uniform(0.55, 1.04)
        ln = r.uniform(1.6, 3.5) * (0.6 + 0.4 * u)
        prim("cyl", ms[k % 2], (0.25 + math.cos(a) * 2.7 * u, 0.2 + math.sin(a) * 2.0 * u, 4.4 - ln / 2),
             (0.42, 0.36, ln), rot=(180, 0, 0), seg=5, r2=0.25)
    return spec(7.8, 7.6)


def bush():
    begin()
    lv = leaves()
    lobe(lv[0], -0.35, 0.5, 0.5, 0.55, 8, 2, 0.5, 0.8)
    lobe(lv[1], 0.45, 0.55, 0.42, 0.5, 8, 3, 0.45, 0.75)
    return spec(3.4, 2.4)


def bush_b():
    P = begin()
    lt = mat("v_leaf_lt", (50, 74, 40), (98, 126, 64), tex="stone", scale=5.0, edge=0.7)
    crown(lt, 0, 0.5, 0.5, 0.5, 0.25, 0.15, 4, 9, 0.8, 1.2, P["leaf"])
    for k, (bx, bz) in enumerate(((-0.4, 0.9), (0.1, 1.05), (0.5, 0.8), (-0.1, 0.6))):
        sph(P["crim"] if k % 2 else P["bone"], bx, 0.1, bz, 0.14)
    return spec(2.8, 2.2)


def reeds():
    """Bulrushes at the water's edge."""
    P = begin()
    r = random.Random(4)
    g = mat("v_reed", (56, 78, 44), (104, 126, 66))
    hd = mat("v_reedhead", (74, 50, 34))
    for k in range(13):
        x = r.uniform(-0.8, 0.8)
        y = r.uniform(0.0, 0.5)
        h = r.uniform(0.9, 1.7)
        ln = r.uniform(-9, 9)
        prim("box", g, (x + math.sin(math.radians(ln)) * h / 2, y, h / 2), (0.05, 0.05, h), rot=(0, ln, 0))
        if k % 3 == 0:
            prim("cyl", hd, (x + math.sin(math.radians(ln)) * h, y, h + 0.05), (0.12, 0.12, 0.34), rot=(0, ln, 0), seg=5, r2=0.8)
    return spec(2.6, 2.6)


def _rock(seed):
    P = begin()
    r = random.Random(seed)
    moss = mat("v_moss", (44, 66, 40), (78, 104, 56), tex="stone", scale=6.0, edge=0.7)
    for k in range(3):
        s = r.uniform(0.8, 1.5)
        x = r.uniform(-0.6, 0.6)
        sph(P["st"] if k else P["sd"], x, 0.5 + r.uniform(-0.1, 0.2), s * 0.24, s, s * 0.8, s * 0.7, seg=6)
        if k == 0:
            sph(moss, x - 0.05, 0.5, s * 0.5, s * 0.74, s * 0.6, s * 0.26, seg=6)
    return spec(3.0, 2.0)


def rock():
    return _rock(2)


def rock_b():
    return _rock(6)


def stump():
    P = begin()
    cone(P["bark"], 0, 0.3, 0, 1.0, 0.5, seg=8)
    cyl(P["bark"], 0, 0.3, 0, 0.66, 0.6, seg=8)
    cyl(P["wl"], 0, 0.3, 0.6, 0.6, 0.03, seg=8)
    return spec(1.8, 1.4)


# ---------------------------------------------------------------- animals (side-on, facing +x; the client flips them)
def _sheep(pose):
    P = begin()
    wool = mat("v_wool", (146, 140, 124), (206, 200, 180), tex="stone", scale=7.0, edge=0.75)
    face = mat("v_sheepface", (40, 36, 36))
    d = {"a": 0.1, "b": -0.1, "g": 0.0}[pose]
    for lx, ly, k in ((0.34, -0.13, 1), (0.3, 0.13, -1), (-0.3, -0.13, -1), (-0.36, 0.13, 1)):
        prim("box", face, (lx + d * k, 0.3 + ly, 0.2), (0.09, 0.09, 0.42), rot=(0, d * k * 130, 0))
    sph(wool, 0, 0.3, 0.62, 1.12, 0.62, 0.64)
    for tx, tz in ((-0.3, 0.9), (0.1, 0.94), (0.36, 0.86), (-0.5, 0.7)):
        sph(wool, tx, 0.3, tz, 0.34, 0.4, 0.22, seg=7)
    if pose == "g":
        prim("cyl", wool, (0.56, 0.3, 0.48), (0.26, 0.26, 0.5), rot=(0, 130, 0), seg=6, r2=0.8)
        sph(face, 0.72, 0.3, 0.22, 0.36, 0.24, 0.26, seg=7)
        ez = 0.34
    else:
        sph(face, 0.64, 0.3, 0.8, 0.36, 0.24, 0.28, seg=7)
        ez = 0.9
    for sy in (-1, 1):
        box(face, 0.56, 0.3 + sy * 0.14, ez, 0.08, 0.1, 0.05)
    sph(wool, -0.58, 0.3, 0.66, 0.16, 0.14, 0.2, seg=6)
    return spec(2.2, 1.6)


def _hen(pose):
    P = begin()
    body = mat("v_hen", (116, 74, 42), (176, 124, 72), tex="stone", scale=9.0)
    d = {"a": 0.05, "b": -0.05, "p": 0.0}[pose]
    for k, sy in ((1, -0.05), (-1, 0.05)):
        box(P["gold"], 0.02 + d * k, 0.2 + sy, 0, 0.04, 0.04, 0.16)
    sph(body, 0, 0.2, 0.27, 0.4, 0.26, 0.28, seg=7)
    prim("box", body, (-0.22, 0.2, 0.38), (0.2, 0.08, 0.2), rot=(0, -40, 0))
    if pose == "p":
        hx, hz = 0.26, 0.14
    else:
        hx, hz = 0.2, 0.46
    sph(body, hx, 0.2, hz, 0.17, seg=6)
    box(P["crim"], hx, 0.2, hz + 0.07, 0.1, 0.04, 0.07)
    box(P["gold"], hx + 0.11, 0.2, hz - 0.03, 0.08, 0.05, 0.05)
    return spec(1.2, 1.1)


def duck():
    P = begin()
    body = mat("v_duck", (92, 70, 50), (140, 112, 78), tex="stone", scale=9.0)
    head = mat("v_duckhead", (30, 70, 52))
    sph(body, 0, 0.2, 0.06, 0.5, 0.28, 0.26, seg=7)
    prim("box", body, (-0.26, 0.2, 0.14), (0.16, 0.1, 0.12), rot=(0, -35, 0))
    cyl(P["bone"], 0.17, 0.2, 0.12, 0.1, 0.12, seg=6)
    sph(head, 0.2, 0.2, 0.3, 0.17, seg=6)
    box(P["gold"], 0.31, 0.2, 0.26, 0.1, 0.07, 0.04)
    return spec(1.2, 0.9, cz=0.2)


def cat():
    """A cat sat by the fire."""
    P = begin()
    fur = mat("v_cat", (34, 32, 36), (64, 60, 62))
    sph(fur, 0, 0.2, 0.2, 0.3, 0.34, 0.42, seg=7)
    sph(fur, 0.02, 0.12, 0.5, 0.24, seg=7)
    for sx in (-1, 1):
        cone(fur, 0.02 + sx * 0.08, 0.12, 0.58, 0.1, 0.12, seg=4)
        box(mat("v_cateye", (200, 220, 90), emit=1.0), 0.02 + sx * 0.055, 0.0, 0.5, 0.035, 0.02, 0.035)
    prim("cyl", fur, (-0.2, 0.25, 0.06), (0.07, 0.07, 0.4), rot=(0, 80, 20), seg=5, r2=0.6)
    return spec(1.0, 1.2)


def _deer(pose):
    """A red hind, side-on, for the glades and the vale: a and b walk, g grazes."""
    begin()
    coat = mat("v_deer", (98, 68, 46), (142, 102, 68), tex="stone", scale=8.0, edge=0.8)
    pale = mat("v_deerpale", (176, 158, 128))
    dark = mat("v_deerdark", (38, 28, 26))
    d = {"a": 0.13, "b": -0.13, "g": 0.0}[pose]
    # Each leg hangs from its hip and swings by where its hoof lands.
    for lx, ly, k in ((0.4, -0.1, 1), (0.36, 0.1, -1), (-0.38, -0.1, -1), (-0.42, 0.1, 1)):
        prim("box", coat, (lx + d * k / 2, 0.3 + ly, 0.37), (0.08, 0.08, 0.76), rot=(0, -math.degrees(math.atan(d * k / 0.74)), 0))
        box(dark, lx + d * k, 0.3 + ly, 0.0, 0.09, 0.09, 0.07)
    sph(coat, 0, 0.3, 0.92, 1.1, 0.42, 0.5)
    sph(pale, -0.5, 0.3, 0.98, 0.2, 0.2, 0.26, seg=6)
    if pose == "g":
        prim("cyl", coat, (0.6, 0.3, 0.7), (0.2, 0.2, 0.7), rot=(0, 125, 0), seg=6, r2=0.7)
        sph(coat, 0.86, 0.3, 0.42, 0.34, 0.2, 0.22, seg=7)
        hx, hz = 0.86, 0.42
    else:
        prim("cyl", coat, (0.56, 0.3, 1.22), (0.22, 0.22, 0.66), rot=(0, 28, 0), seg=6, r2=0.7)
        sph(coat, 0.76, 0.3, 1.56, 0.36, 0.2, 0.22, seg=7)
        hx, hz = 0.76, 1.56
    box(dark, hx + 0.17, 0.3, hz - 0.05, 0.06, 0.1, 0.07)
    for sy in (-1, 1):
        prim("box", coat, (hx - 0.12, 0.3 + sy * 0.13, hz + 0.14), (0.07, 0.05, 0.2), rot=(sy * 25, -20, 0))
        box(dark, hx + 0.06, 0.3 + sy * 0.1, hz + 0.02, 0.04, 0.03, 0.04)
    return spec(2.4, 2.2)


def _rabbit(pose):
    """A rabbit, side-on: a sits up, b is stretched in a hop."""
    begin()
    fur = mat("v_rabbit", (112, 98, 82), (158, 142, 120), tex="stone", scale=9.0, edge=0.8)
    pale = mat("v_rabbitpale", (204, 196, 180))
    dark = mat("v_rabbitdark", (24, 22, 26))
    if pose == "a":
        sph(fur, 0, 0.2, 0.2, 0.42, 0.3, 0.38, seg=7)
        hx, hz, ear = 0.16, 0.46, -14
        sph(pale, -0.22, 0.2, 0.12, 0.13, seg=5)
    else:
        sph(fur, 0, 0.2, 0.3, 0.58, 0.26, 0.26, seg=7)
        prim("box", fur, (-0.3, 0.2, 0.16), (0.3, 0.1, 0.08), rot=(0, 28, 0))
        prim("box", fur, (0.3, 0.2, 0.14), (0.22, 0.08, 0.06), rot=(0, -32, 0))
        hx, hz, ear = 0.32, 0.4, -52
        sph(pale, -0.3, 0.2, 0.36, 0.13, seg=5)
    sph(fur, hx, 0.2, hz, 0.24, 0.2, 0.22, seg=7)
    for sy in (-1, 1):
        prim("box", fur, (hx - 0.07, 0.2 + sy * 0.05, hz + 0.2), (0.07, 0.04, 0.26), rot=(0, ear, 0))
        box(dark, hx + 0.08, 0.2 + sy * 0.1, hz, 0.03, 0.02, 0.03)
    return spec(1.1, 1.0)


def heron():
    """A grey heron stood in the shallows, still as a post."""
    P = begin()
    grey = mat("v_heron", (122, 128, 138), (172, 178, 186), tex="stone", scale=9.0, edge=0.8)
    dark = mat("v_herondark", (36, 38, 48))
    for sx in (-0.04, 0.06):
        box(P["gold"], sx, 0.2, 0.0, 0.03, 0.03, 0.52)
    sph(grey, 0, 0.2, 0.64, 0.5, 0.24, 0.3, seg=7)
    prim("box", dark, (-0.26, 0.2, 0.58), (0.24, 0.06, 0.12), rot=(0, 30, 0))
    prim("cyl", grey, (0.2, 0.2, 0.92), (0.09, 0.09, 0.5), rot=(0, 20, 0), seg=5)
    sph(grey, 0.3, 0.2, 1.18, 0.16, 0.12, 0.13, seg=6)
    prim("box", P["gold"], (0.46, 0.2, 1.15), (0.26, 0.03, 0.04), rot=(0, 8, 0))
    prim("box", dark, (0.24, 0.2, 1.24), (0.18, 0.05, 0.03), rot=(0, -10, 0))
    return spec(1.3, 1.8)


def jetty():
    """THE JETTY's fishing stand, at the jetty's end: a post with a lantern on its arm, two rods leaned on it out
    over the water with their lines down, a creel and a keep net. The river's fish are caught here."""
    P = begin()
    cyl(P["log"], 0, 0, 0, 0.3, 2.3, seg=7)
    cyl(P["rope"], 0, 0, 0.7, 0.36, 0.14, seg=7)
    box(P["wd"], 0.3, 0, 2.2, 0.8, 0.1, 0.1)
    box(P["iron"], 0.6, 0, 1.96, 0.04, 0.04, 0.24)
    lantern(0.6, 0, 1.6, 0.9, 70)
    anchor("lantern", 0.6, -0.15, 1.75)
    # the rods: from the post's foot up and out to the west, a line and a float under each tip
    for cx, cy, cz, ln, tilt in ((-0.75, 0.0, 1.55, 3.4, -32), (-0.46, 0.12, 1.5, 3.0, -20)):
        prim("cyl", P["wl"], (cx, cy, cz), (0.07, 0.07, ln), rot=(0, tilt, 0), seg=5, r2=0.4)
        tx = cx + math.sin(math.radians(tilt)) * ln / 2
        tz = cz + math.cos(math.radians(tilt)) * ln / 2
        box(P["cloth"], tx, cy, 0.12, 0.035, 0.035, tz - 0.12)
        sph(P["crim"], tx, cy, 0.1, 0.16, seg=6)
    # the creel with a fish on its lid, the keep net hung from a peg
    cyl(P["straw"], 0.62, -0.12, 0, 0.62, 0.46, top=0.85, seg=8)
    cyl(P["wl"], 0.62, -0.12, 0.46, 0.56, 0.06, seg=8)
    sph(P["steel"], 0.62, -0.14, 0.56, 0.5, 0.14, 0.12, seg=6)
    box(P["wd"], -0.2, -0.05, 1.3, 0.3, 0.06, 0.06)
    cyl(P["rope"], -0.34, -0.05, 0.62, 0.34, 0.66, top=0.3, seg=7)
    return spec(3.4, 3.6)


def forge():
    """THE FURNACE: a bloomery of fieldstone and clay in iron hoops, its mouth glowing at the foot (anchor forge:
    the client draws the flames and sparks), the bellows on their frame, a heap of ore, a basket of charcoal, the
    anvil on its stump, the bars it made and a quench bucket."""
    P = begin()
    clay = mat("v_clay", (92, 62, 46), (136, 96, 70), tex="stone", scale=1.6, edge=0.8)
    cyl(P["st"], 0, 1.2, 0, 2.3, 1.0, seg=10)
    cyl(clay, 0, 1.2, 1.0, 2.0, 1.7, top=0.62, seg=10)
    cyl(P["iron"], 0, 1.2, 1.46, 1.86, 0.1, seg=10)
    cyl(P["iron"], 0, 1.2, 2.16, 1.54, 0.1, seg=10)
    cyl(P["sd"], 0, 1.2, 2.7, 1.38, 0.16, seg=10)
    cyl(P["black"], 0, 1.2, 2.86, 0.9, 0.04, seg=10)
    cyl(P["coal"], 0, 1.2, 2.88, 0.56, 0.03, seg=8)
    anchor("smoke", 0, 1.2, 3.0)
    # the mouth at the foot
    for sx in (-1, 1):
        box(P["sd"], sx * 0.52, 0.02, 0.0, 0.22, 0.26, 0.74)
    box(P["sd"], 0, 0.02, 0.74, 1.26, 0.26, 0.18)
    box(P["black"], 0, 0.1, 0.0, 0.82, 0.2, 0.74)
    box(P["coal"], 0, 0.04, 0.0, 0.7, 0.12, 0.4)
    anchor("forge", 0, 0.0, 0.32, 1.0)
    point(0, -0.7, 0.6, 800, (1.0, 0.5, 0.18), 0.4)
    # the bellows, to the west
    for bx in (-1.95, -1.3):
        box(P["wd"], bx, 0.9, 0, 0.12, 0.6, 0.72)
    prim("box", P["door"], (-1.62, 0.9, 0.88), (0.95, 0.6, 0.3), rot=(0, 8, 0))
    prim("cyl", P["iron"], (-0.98, 0.9, 0.78), (0.16, 0.16, 0.5), rot=(0, 90, 0), seg=5, r2=0.4)
    prim("box", P["wd"], (-2.1, 0.9, 1.28), (0.8, 0.08, 0.08), rot=(0, -30, 0))
    # ore heaped before it, a basket of charcoal
    for k, (ox, oy, s) in enumerate([(-1.0, -0.5, 0.52), (-0.58, -0.64, 0.42), (-0.8, -0.3, 0.38), (-1.34, -0.44, 0.36)]):
        sph(P["sd"] if k % 2 else P["st"], ox, oy, s * 0.4, s, s * 0.9, s * 0.8, seg=6)
    for ox, oy, oz in ((-0.92, -0.7, 0.3), (-0.5, -0.78, 0.2), (-1.3, -0.6, 0.2)):
        sph(mat("v_orefleck", (196, 112, 58)), ox, oy, oz, 0.13, seg=5)
    cyl(P["wd"], 0.95, -0.42, 0, 0.66, 0.46, top=1.15, seg=8)
    cyl(P["black"], 0.95, -0.42, 0.42, 0.7, 0.1, seg=8)
    # the anvil on its stump, the hammer on it
    ax, ay = 1.85, 0.4
    cyl(P["log"], ax, ay, 0, 0.95, 0.66, seg=9)
    box(P["iron"], ax, ay, 0.66, 0.62, 0.42, 0.22)
    box(P["iron"], ax, ay, 0.88, 0.36, 0.3, 0.16)
    box(P["steel"], ax, ay, 1.04, 1.2, 0.46, 0.22)
    prim("cyl", P["steel"], (ax + 0.86, ay, 1.15), (0.22, 0.4, 0.56), rot=(0, 90, 0), seg=6, r2=0.0)
    box(P["wl"], ax - 0.1, ay - 0.1, 1.27, 0.5, 0.07, 0.07, rot=(0, 0, -30))
    box(P["iron"], ax - 0.32, ay + 0.02, 1.25, 0.2, 0.2, 0.14)
    anchor("anvil", ax, ay, 1.3)
    # bars and the quench bucket
    cu = mat("v_copperbar", (156, 88, 52))
    for k in range(5):
        box(P["steel"] if k % 2 else cu, 2.55 + (k % 2) * 0.2, -0.45, (k // 2) * 0.16, 0.5, 0.26, 0.15)
    cyl(P["wl"], 2.7, 0.9, 0, 0.62, 0.56, top=1.1, seg=8)
    box(mat("v_water", (46, 72, 104)), 2.7, 0.9, 0.53, 0.44, 0.44, 0.03)
    return spec(6.0, 3.8)


def altar():
    """THE BINDING STONE: an old standing stone across the water, leaning a little, cord wound round it and bone
    tablets hung on the cord to dry; a slab at its foot with the bowl the essence is poured in, tablets, candles."""
    P = begin()
    old = mat("v_oldstone", (50, 52, 60), (96, 98, 104), tex="stone", scale=1.3, edge=0.75)
    prim("box", old, (0.0, 0.5, 1.0), (1.3, 0.7, 2.0), rot=(0, 4, 0))
    prim("box", old, (0.1, 0.5, 2.3), (1.1, 0.6, 0.9), rot=(0, 7, 0))
    prim("box", old, (0.2, 0.5, 2.95), (0.72, 0.5, 0.5), rot=(0, 12, 8))
    box(P["crim"], 0.04, 0.5, 1.78, 1.44, 0.8, 0.07)
    box(P["crim"], 0.12, 0.5, 2.46, 1.22, 0.7, 0.06)
    for k, tx in enumerate((-0.48, -0.2, 0.3, 0.56)):
        box(P["rope"], tx, 0.1, 1.5 + (k % 2) * 0.06, 0.03, 0.03, 0.28 - (k % 2) * 0.06)
        box(P["bone"], tx, 0.1, 1.28 + (k % 2) * 0.06, 0.15, 0.04, 0.22)
    box(P["sd"], 0, -0.4, 0, 1.8, 0.86, 0.28)
    box(P["bone"], -0.5, -0.45, 0.28, 0.2, 0.3, 0.04, rot=(0, 0, 20))
    box(P["bone"], -0.2, -0.34, 0.28, 0.2, 0.3, 0.04, rot=(0, 0, -12))
    cyl(P["iron"], 0.42, -0.4, 0.28, 0.42, 0.14, top=1.2, seg=8)
    cyl(mat("v_essence", (150, 222, 232), emit=1.3), 0.42, -0.4, 0.41, 0.32, 0.03, seg=8)
    for cx, cy, h in ((-1.02, -0.2, 0.34), (1.0, -0.12, 0.26), (1.14, -0.52, 0.4)):
        cyl(P["bone"], cx, cy, 0, 0.12, h, seg=6)
        sph(P["glass"], cx, cy, h + 0.07, 0.09, 0.09, 0.15, seg=5)
    anchor("lantern", 1.08, -0.4, 0.5)
    point(0, -0.9, 0.7, 130, (1.0, 0.7, 0.4), 0.3)
    point(0.42, -0.6, 0.9, 50, (0.6, 0.9, 1.0), 0.3)
    return spec(3.6, 3.8)


BUILDERS = {
    "hearth": hearth, "gate": gate, "bank": bank, "smith": smith, "market": market, "merchants": merchants,
    "jeweller": jeweller, "post": post, "trade": trade, "board": board, "trainer": trainer, "trial": trial,
    "to_tavern": to_tavern, "to_hall": to_hall, "to_street": to_street, "to_market": to_market, "to_yard": to_yard,
    "cottage_a": cottage_a, "cottage_b": cottage_b, "cottage_c": cottage_c, "stable": stable,
    "well": well, "cart": cart, "woodpile": woodpile, "barrels": barrels, "crates": crates, "lamp": lamp,
    "pier": pier, "mooring": mooring, "campfire": campfire, "log_seat": log_seat, "haystack": haystack,
    "fence": fence, "palisade": palisade, "palisade_b": palisade_b, "signpost": signpost, "boat": boat,
    "tree_oak": tree_oak, "tree_oak_b": tree_oak_b, "tree_pine": tree_pine, "tree_pine_b": tree_pine_b,
    "tree_birch": tree_birch, "tree_willow": tree_willow, "bush": bush, "bush_b": bush_b, "reeds": reeds,
    "rock": rock, "rock_b": rock_b, "stump": stump,
    "sheep_a": lambda: _sheep("a"), "sheep_b": lambda: _sheep("b"), "sheep_g": lambda: _sheep("g"),
    "hen_a": lambda: _hen("a"), "hen_b": lambda: _hen("b"), "hen_p": lambda: _hen("p"), "duck": duck, "cat": cat,
    "deer_a": lambda: _deer("a"), "deer_b": lambda: _deer("b"), "deer_g": lambda: _deer("g"),
    "rabbit_a": lambda: _rabbit("a"), "rabbit_b": lambda: _rabbit("b"), "heron": heron,
    "jetty": jetty, "forge": forge, "altar": altar,
}
