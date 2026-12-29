# Parts that move on their own, rebuilt every frame (exec'd inside build_hero.py): a long robe that goes round the
# legs, feathered wings that beat, a longbow drawn by the other hand. place_moving(action, frame, frames) is called
# once the pose of a frame is set.

# ---- a robe that goes with the legs (28 Dec 2026). A long skirt hung stiff on the pelvis stayed where it was while the
# legs ran out of it: it read as a sack or a third leg. Rebuilt every frame from where the legs are: rings from the
# waist to the hem, each drawn round both legs at its height.
ROBE = []                                         # (object, rest heights of its rings, extra radius)
if "skirt" in ex and kit.get("skirt_to", 1.0) <= 0.35 and not kit.get("nolegs") and not kit.get("choir"):
    _lo, _hi = bbox(["hips", "thigh"])
    _rx = (_hi.x - _lo.x) * 0.62 * kit.get("skirt_w", 1.0)
    _ry = (_hi.y - _lo.y) * 0.85 * kit.get("skirt_w", 1.0)
    _top, _hem = marks["hip"] + 0.12 * S, kit["skirt_to"] * S
    _z = {"hip": marks["hip"], "knee": marks["knee"], "ankle": bw("foot_l").z, "legx": abs(bw("thigh_l").x)}
    _q_rest = (dst.matrix_world @ dst.data.bones["pelvis"].matrix_local).to_quaternion()
    ROBE_N = 16

    def _ring_mesh(name, rings):
        me = bpy.data.meshes.new(name)
        faces = [(r * ROBE_N + k, r * ROBE_N + (k + 1) % ROBE_N, (r + 1) * ROBE_N + (k + 1) % ROBE_N, (r + 1) * ROBE_N + k)
                 for r in range(rings - 1) for k in range(ROBE_N)]
        me.from_pydata([(0.0, 0.0, 0.0)] * (rings * ROBE_N), [], faces)
        return me

    for _name, _zs, _grow in (("skirt", [_top + (_hem - _top) * k / 7 for k in range(8)], 0.0),
                              ("hem_rune", [_hem + 0.026 * S, _hem - 0.002 * S], 0.008 * S)):
        o = bpy.data.objects.get(_name)
        if o is None:
            continue
        me = _ring_mesh(_name + "_robe", len(_zs))
        for m_ in o.data.materials:
            me.materials.append(m_)
        o.data, o.parent = me, None
        o.matrix_world = Matrix.Identity(4)
        ROBE.append((o, _zs, _grow))
    TATTERS = sorted((o for o in bpy.data.objects if o.name.startswith("tatter")), key=lambda o: int(o.name[6:]))
    for o in TATTERS:
        o["sz"] = list(o.matrix_world.to_scale())
        o.parent = None


def place_robe():
    if not ROBE:
        return
    M, pb = dst.matrix_world, dst.pose.bones
    turn = (M @ pb["pelvis"].matrix).to_quaternion() @ _q_rest.inverted()
    ax, ay, az = turn @ Vector((1, 0, 0)), turn @ Vector((0, 1, 0)), turn @ Vector((0, 0, 1))
    legs = [[M @ pb[b + s_].head for b in ("thigh_", "calf_", "foot_")] for s_ in "lr"]

    def on_leg(leg, z):
        hip, knee, ankle = leg
        if z >= _z["hip"]:
            return hip + az * (z - _z["hip"])
        if z >= _z["knee"]:
            return hip.lerp(knee, (_z["hip"] - z) / (_z["hip"] - _z["knee"]))
        p = knee.lerp(ankle, (_z["knee"] - z) / max(_z["knee"] - _z["ankle"], 1e-4))
        return p.lerp(knee - az * (_z["knee"] - z), 0.45)          # cloth hangs: it does not follow a kicked-up foot all the way

    def ring(z, grow):
        f = min(1.0, max(0.0, (_top - z) / (_top - _hem)))
        wide = kit.get("skirt_r2", 0.72) + (1.0 - kit.get("skirt_r2", 0.72)) * f
        pl, pr = on_leg(legs[0], z), on_leg(legs[1], z)
        out_ = []
        for k in range(ROBE_N):
            th = 2 * math.pi * k / ROBE_N
            dx, dy = math.cos(th), math.sin(th)
            d = ax * dx + ay * dy
            w = 0.5 + 0.5 * max(-1.0, min(1.0, d.dot(pl - pr) / (0.16 * S)))
            r = math.hypot(max(_rx * wide - _z["legx"], 0.07 * S) * dx, _ry * wide * dy) + grow
            out_.append(pr.lerp(pl, w) + d * r)
        return out_

    for o, zs, grow in ROBE:
        co = [v for z in zs for v in ring(z, grow)]
        for v, p in zip(o.data.vertices, co):
            v.co = p
        o.data.update()
    if TATTERS:
        hem = ring(_hem + 0.03 * S, 0.0)
        for k, o in enumerate(TATTERS):
            i = int(round(k * ROBE_N / len(TATTERS))) % ROBE_N
            sz = o["sz"]
            o.matrix_world = Matrix.Translation(hem[i] - az * sz[2] * 0.4) @ (turn @ Quaternion((1, 0, 0), math.pi)).to_matrix().to_4x4() @ Matrix.Diagonal((*sz, 1))


def _fill(me, pts):
    for v, p in zip(me.vertices, pts):
        v.co = p
    me.update()


def _loose(name, mat, pts, faces):
    """a mesh in world coordinates that is moved by writing its points."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in pts], [], faces)
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ---- wings: a leading arm, a row of coverts and a row of long flight feathers, scalloped at the trailing edge
_UPPER = [(0.0, 0.04), (0.3, 0.36), (0.55, 0.5), (0.85, 0.46), (1.15, 0.36)]                     # the leading edge, shoulder to tip (u out, v up)
_MID = [(0.0, -0.1), (0.3, 0.1), (0.55, 0.22), (0.82, 0.24), (1.15, 0.36)]                       # where the flight feathers start
_TIPS = [(0.08, -0.46), (0.2, -0.24), (0.36, -0.44), (0.45, -0.18), (0.66, -0.28), (0.68, -0.02), (0.92, -0.08), (0.9, 0.14), (1.15, 0.36)]
WINGS = []
if "wings" in ex:
    _back = max((body.matrix_world @ v.co).y for v, r in zip(body.data.vertices, regs) if r == "chest")
    _wq = (dst.matrix_world @ dst.data.bones["spine_03"].matrix_local).to_quaternion()
    _wp = (dst.matrix_world @ dst.data.bones["spine_03"].matrix_local).translation
    _root = Vector((0, _back + 0.02 * S, bw("neck_01").z - 0.16 * S)) - _wp
    for sg in (1, -1):
        nu = len(_UPPER)
        cov = [(0, 0, 0)] * (2 * nu)
        cf = [(k, k + 1, nu + k + 1, nu + k) for k in range(nu - 1)]
        a_ = _loose("wing_cov%d" % sg, material("wing%d" % sg, kit["wing"]), cov, cf)
        fl = [(0, 0, 0)] * (nu + len(_TIPS))
        ff = [(0, 1, nu + 2, nu + 1, nu), (1, 2, nu + 4, nu + 3, nu + 2), (2, 3, nu + 6, nu + 5, nu + 4), (3, 4, nu + 8, nu + 7, nu + 6)]
        b_ = _loose("wing_fly%d" % sg, material("wingtip%d" % sg, kit["wing_tip"]), fl, ff)
        WINGS.append((sg, a_, b_))


def place_wings(name, i, n):
    pb = dst.pose.bones["spine_03"]
    turn = (dst.matrix_world @ pb.matrix).to_quaternion() @ _wq.inverted()
    at = dst.matrix_world @ pb.head
    if name.startswith(("Walking", "Running", "Idle")):
        lift = 14 + 30 * math.sin(2 * math.pi * i / n)
    elif name.startswith("Death"):
        lift = 30 - 80 * i / max(n - 1, 1)
    elif name.startswith("Hit"):
        lift = -14
    else:                                             # an attack: raised high, then swept down
        lift = 52 - 70 * max(0.0, i / max(n - 1, 1) - 0.4) / 0.6
    for sg, cov, fly in WINGS:
        out_ = Vector((sg * 0.5, 0.87, 0.0)).normalized()
        a = math.radians(lift + 6 * sg)
        u_, v_ = out_ * math.cos(a) + Vector((0, 0, 1)) * math.sin(a), Vector((0, 0, 1)) * math.cos(a) - out_ * math.sin(a)
        span = 0.92 * S

        def pt(u, v):
            return at + turn @ (_root + Vector((sg * 0.07 * S, 0, 0)) + (u_ * u + v_ * v) * span)

        _fill(cov.data, [pt(*q) for q in _UPPER] + [pt(*q) for q in _MID])
        _fill(fly.data, [pt(*q) for q in _MID] + [pt(*q) for q in _TIPS])


# ---- the longbow: a bent stave in the left hand, its string drawn back to the right one in an attack
BOW = None
if "longbow" in ex:
    _dq = dst.matrix_world.to_quaternion()         # as she stands before any turn: facing -y
    _BK = 10
    _stave = material("bow_stave", (0.16, 0.08, 0.03))
    _cord = material("bow_string", (0.75, 0.72, 0.6))
    _bolt = material("arrow_shaft", (0.45, 0.33, 0.18))
    _head = material("arrow_head", STEEL_L, 1.0)

    def _quads(rings, sides=4):
        return [(r * sides + k, r * sides + (k + 1) % sides, (r + 1) * sides + (k + 1) % sides, (r + 1) * sides + k) for r in range(rings - 1) for k in range(sides)]

    BOW = (_loose("bow", _stave, [(0, 0, 0)] * (4 * _BK), _quads(_BK)), _loose("string", _cord, [(0, 0, 0)] * 12, _quads(3)),
           _loose("arrow", _bolt, [(0, 0, 0)] * 8, _quads(2)), _loose("arrowhead", _head, [(0, 0, 0)] * 8, _quads(2)))


def _rod(points, radius):
    """rings of four round each point of a path."""
    out_ = []
    for k, p in enumerate(points):
        d = (points[min(k + 1, len(points) - 1)] - points[max(k - 1, 0)]).normalized()
        x = d.orthogonal().normalized()
        y = d.cross(x)
        r = radius[k] if isinstance(radius, list) else radius
        out_ += [p + x * r, p + y * r, p - x * r, p - y * r]
    return out_


def place_bow(name, i, n):
    pb = dst.pose.bones
    M = dst.matrix_world
    left, right = M @ pb["hand_l"].tail, M @ pb["hand_r"].tail
    ahead = (M.to_quaternion() @ _dq.inverted()) @ Vector((0, -1, 0))          # the way she faces
    up = Vector((0, 0, 1))
    if name.startswith("Death"):
        up = ((ahead * 1.0 + Vector((0, 0, 1.0 - i / max(n - 1, 1))))).normalized()
    shoot = "Shoot" in name
    half = 0.62 * S
    stave, tips = [], []
    for k in range(10):
        t = -1 + 2 * k / 9
        stave.append(left + up * (t * half) + ahead * (0.14 * S - 0.3 * S * t * t))
    top, low = stave[-1], stave[0]
    mid = (top + low) / 2
    if shoot:                                         # drawn back over the first half, loosed, then drawn again
        u = i / max(n - 1, 1)
        draw = min(1.0, u / 0.55) if u <= 0.7 else 0.0
        nock = mid.lerp(right, 0.9)                   # to the drawing hand, never past it
        mid = mid.lerp(Vector((nock.x, nock.y, mid.z)), draw)
    _fill(BOW[0].data, _rod(stave, [0.02 * S if k in (0, 9) else 0.033 * S for k in range(10)]))
    _fill(BOW[1].data, _rod([top, mid, low], 0.009 * S))
    nocked = shoot and i / max(n - 1, 1) <= 0.7
    tip = mid + ((top + low) / 2 + ahead * 0.24 * S - mid).normalized() * 0.62 * S
    for ob in BOW[2:]:
        ob.hide_render = not nocked
    _fill(BOW[2].data, _rod([mid, tip], 0.014 * S))
    _fill(BOW[3].data, _rod([tip, tip + ahead * 0.1 * S], [0.05 * S, 0.002 * S]))


def place_moving(name, i, n):
    place_robe()
    if WINGS:
        place_wings(name, i, n)
    if BOW:
        place_bow(name, i, n)
