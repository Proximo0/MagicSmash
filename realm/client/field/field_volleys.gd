class_name FieldVolleys
extends RefCounted
## How the bands' missiles look (rules 4, the bands): an archer's draw and its arrows (one, or a brigand's fan),
## an arrow stuck where it missed, an axe spinning in its arc to a marked spot and left in the ground, a bomb lobbed
## to a marked spot whose fuse burns before it bursts, a lantern monk's call and the wisps that turn after a hero,
## and a fire line that glows along the ground and then bursts point by point. FieldCasts hands every spell row of
## stage 8 and up here; the row is FieldCasts' (`[10, x, y, stage + 32 x kind, left, total, tx, ty]`).
## Each has its own warning, shape, trail and colour (the caster's, FieldCasts.tint). Stages 20 and up (bone shards,
## poison bolts) are FieldShards'.

## Stages (the core's `S_` numbers of band_cast.rs).
const DRAW: int = 8
const ARROW: int = 9
const THUD: int = 10
const AXE: int = 11
const STUCK: int = 12
const BOMB: int = 13
const FUSE: int = 14
const BOOM: int = 15
const CALL: int = 16
const WISP: int = 17
const FLINE: int = 18
const FLAME: int = 19
## The spells (the core's `CAST_` numbers) for their radii.
const S_ARROW: int = 4
const S_AXE: int = 6
const S_BOMB: int = 7
const S_FIRE: int = 9

## The core's fire line numbers (bands.rs; the field test checks them against RealmLink.spell_info).
const FIRE_GAP_PX: float = 26.0
const FIRE_STEP_TICKS: float = 2.0
const FIRE_TAIL_TICKS: float = 10.0

# ---- sizes (field px)
const ARROW_LEN: float = 15.0
const ARROW_TRAIL: float = 26.0
const AXE_RISE: float = 34.0          # how high an axe climbs, plus RISE_PER_PX of its way
const BOMB_RISE: float = 46.0
const RISE_PER_PX: float = 0.18
const AXE_SPIN: float = 4.0           # turns over its whole flight
const BOMB_R: float = 3.4
const WISP_R: float = 3.2
const CALL_R: float = 18.0
const FLAME_H: float = 26.0

const IRON := Color(0.32, 0.33, 0.36)
const WOOD := Color(0.45, 0.3, 0.16)
const SOOT := Color(0.06, 0.05, 0.05)


static func _rgba(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)


## Where a thrown thing is at `t` (0 thrown, 1 landed): over the ground point by its height.
static func arc_at(from: Vector2, land: Vector2, t: float, rise: float) -> Vector2:
	var h: float = rise + from.distance_to(land) * RISE_PER_PX
	return from.lerp(land, t) - Vector2(0.0, h * 4.0 * t * (1.0 - t))


## Where a fire line's point `k` (1 the first out from the caster) is, and how many points the line has.
static func fire_point(from: Vector2, to: Vector2, k: int) -> Vector2:
	return from + (to - from).normalized() * FIRE_GAP_PX * float(k)


static func fire_points(from: Vector2, to: Vector2) -> int:
	return int(floor(from.distance_to(to) / FIRE_GAP_PX + 0.001))


# ---- what lies on the ground (under the figures)

static func ground(fx: FieldFx, rows: PackedFloat32Array, o: int, sub: float, wall: float) -> void:
	var stage: int = FieldCasts.stage_of(rows, o)
	if stage >= FieldShards.RAISE:
		FieldShards.ground(fx, rows, o, sub, wall)
		return
	var p := Vector2(rows[o + 1], rows[o + 2])
	var q := Vector2(rows[o + 6], rows[o + 7])
	var col: Color = FieldCasts.tint(FieldCasts.kind_of(rows, o), stage)
	var t: float = FieldCasts.progress(rows, o, sub)
	match stage:
		AXE, BOMB:
			# A shadow runs along the ground to the mark, darker as it comes down; the mark is filled faintly.
			var r: float = FieldCasts.spell_px(S_AXE if stage == AXE else S_BOMB)
			fx.draw_circle(p.lerp(q, t), 1.5 + 2.4 * t, Color(0.0, 0.0, 0.0, 0.2 + 0.18 * t))
			fx._fill_once(q, r, _rgba(col, lerpf(0.04, 0.12, t)))
		FUSE:
			var r2: float = FieldCasts.spell_px(S_BOMB)
			fx._fill_once(p, r2, Color(0.9, 0.2, 0.1, lerpf(0.06, 0.2, t)))
			fx.draw_circle(p + Vector2(0.0, 1.5), BOMB_R + 1.0, Color(0.0, 0.0, 0.0, 0.35))
		BOOM:
			var r3: float = FieldCasts.spell_px(S_BOMB)
			fx.draw_circle(p, r3 * 0.8, Color(0.05, 0.04, 0.03, 0.5 * (1.0 - t)))
		STUCK, THUD:
			fx.draw_circle(p + Vector2(0.0, 1.0), 2.2, Color(0.0, 0.0, 0.0, 0.3 * (1.0 - t)))
		CALL:
			# A ring on the ground round the monk, its marks lighting one by one.
			fx.draw_circle(p, CALL_R, _rgba(col, 0.05 + 0.1 * t))
		FLINE:
			# The strip of ground that will burn, glowing up as the warning runs.
			var dir: Vector2 = (q - p).normalized()
			var side: Vector2 = dir.orthogonal() * FieldCasts.spell_px(S_FIRE)
			FieldCasts._shape(fx, PackedVector2Array([p + side * 0.3, q + side * 0.3, q - side * 0.3, p - side * 0.3]), PackedColorArray([Color(1.0, 0.45, 0.1, 0.03 + 0.1 * t)]))
		FLAME:
			# Scorch where the fire has passed.
			var run: float = rows[o + 5] - rows[o + 4] + sub
			var n: int = fire_points(p, q)
			for k in range(1, n + 1):
				var age: float = run - float(k - 1) * FIRE_STEP_TICKS
				if age >= 0.0:
					fx.draw_circle(fire_point(p, q, k), FieldCasts.spell_px(S_FIRE) * 0.8, Color(0.05, 0.03, 0.02, 0.35 * clampf(1.0 - (run - rows[o + 5] + FIRE_TAIL_TICKS) / FIRE_TAIL_TICKS, 0.0, 1.0)))


# ---- what flies and warns (over the figures)

static func over(fx: FieldFx, rows: PackedFloat32Array, o: int, sub: float, wall: float, w: float) -> void:
	var stage: int = FieldCasts.stage_of(rows, o)
	if stage >= FieldShards.RAISE:
		FieldShards.over(fx, rows, o, sub, wall, w)
		return
	var p := Vector2(rows[o + 1], rows[o + 2])
	var q := Vector2(rows[o + 6], rows[o + 7])
	var col: Color = FieldCasts.tint(FieldCasts.kind_of(rows, o), stage)
	var t: float = FieldCasts.progress(rows, o, sub)
	match stage:
		DRAW:
			_draw_line(fx, p, q, col, t, wall, w)
		ARROW:
			_arrow(fx, p + q * sub, q, col, w)
		THUD:
			_thud(fx, p, q, col, t, w)
		AXE:
			_axe_flight(fx, p, q, col, t, w)
		STUCK:
			_axe_stuck(fx, p, q, t, w)
		BOMB:
			_bomb_flight(fx, p, q, col, t, wall, w)
		FUSE:
			_fuse(fx, p, col, t, wall, w)
		BOOM:
			_boom(fx, p, col, t, w)
		CALL:
			_call(fx, p, col, t, wall, w)
		WISP:
			_wisp(fx, p + q * sub, q, col, wall, w)
		FLINE:
			_fire_warn(fx, p, q, t, wall, w)
		FLAME:
			_flames(fx, p, q, rows[o + 5] - rows[o + 4] + sub, wall, w)


## An archer drawing: a thin taut line down its aim that brightens, and the arrow's head held at the string.
static func _draw_line(fx: FieldFx, from: Vector2, to: Vector2, col: Color, t: float, wall: float, w: float) -> void:
	var dir: Vector2 = (to - from).normalized()
	var start: Vector2 = from + Vector2(0.0, -8.0)
	fx.draw_dashed_line(start, to, _rgba(col, 0.25 + 0.5 * t), (0.8 + 0.6 * t) * w, lerpf(3.0, 9.0, t), true)
	if t > 0.65:
		fx.draw_line(start, start + dir * 120.0, Color(1.0, 0.95, 0.85, 0.6 * (t - 0.65) / 0.35 * (0.7 + 0.3 * sin(wall * 40.0))), 1.0 * w)
	# The nocked arrow, pulled back as the draw runs: a glint on its head.
	var tip: Vector2 = start + dir * (6.0 - 5.0 * t)
	fx.draw_line(tip - dir * ARROW_LEN, tip, WOOD.lightened(0.2), 1.4 * w)
	fx.draw_circle(tip, 1.4, Color(1.0, 1.0, 1.0, 0.6 + 0.4 * t))
	fx.glow(tip, 5.0 + 4.0 * t, _rgba(col, 0.3 + 0.3 * t))


## An arrow in flight: a dark shaft with a steel head and pale fletching, a thin streak of air behind it.
static func _arrow(fx: FieldFx, at: Vector2, step: Vector2, col: Color, w: float) -> void:
	var dir: Vector2 = step.normalized() if step.length_squared() > 0.0 else Vector2.RIGHT
	var side: Vector2 = dir.orthogonal()
	var tail: Vector2 = at - dir * ARROW_LEN
	FieldCasts._shape(fx, PackedVector2Array([tail + side * 0.8, tail - dir * ARROW_TRAIL, tail - side * 0.8]),
		PackedColorArray([_rgba(col, 0.55), _rgba(col, 0.0), _rgba(col, 0.55)]))
	fx.draw_line(tail, at, WOOD, 1.6 * w)
	FieldCasts._shape(fx, PackedVector2Array([at + dir * 3.2, at + side * 1.6, at - side * 1.6]), PackedColorArray([Color(0.85, 0.86, 0.9)]))
	for s in [1.0, -1.0]:
		fx.draw_line(tail + dir * 2.5, tail - dir * 0.5 + side * 2.0 * s, _rgba(col.lightened(0.3), 0.95), 1.0 * w)
	fx.glow(at, 5.0, _rgba(col, 0.35))


## An arrow that missed: stuck in the ground at a slant, quivering, then gone.
static func _thud(fx: FieldFx, p: Vector2, step: Vector2, col: Color, t: float, w: float) -> void:
	var dir: Vector2 = step.normalized() if step.length_squared() > 0.0 else Vector2.RIGHT
	var shaft: Vector2 = (-dir * 0.6 + Vector2(0.0, -0.8)).normalized() * (ARROW_LEN - 3.0)
	var wob: float = sin(t * 40.0) * (1.0 - t) * 1.5
	var a: float = 1.0 - t * t
	fx.draw_line(p, p + shaft + dir.orthogonal() * wob, _rgba(WOOD, a), 1.5 * w)
	fx.draw_line(p + shaft * 0.8, p + shaft + Vector2(1.5, -1.0), _rgba(col.lightened(0.3), a), 1.0 * w)


## A thrown axe: a ring on the mark closing in as it comes, and the axe turning over and over on its arc.
static func _axe_flight(fx: FieldFx, from: Vector2, land: Vector2, col: Color, t: float, w: float) -> void:
	var r: float = FieldCasts.spell_px(S_AXE)
	fx.draw_arc(land, r, 0.0, TAU, 24, _rgba(col, 0.35 + 0.45 * t), 1.3 * w, true)
	fx.draw_arc(land, r * (1.0 - 0.8 * t), 0.0, TAU, 20, _rgba(col, FieldFx.EDGE_ALPHA_SOFT), 1.0 * w, true)
	# A cross on the mark.
	for s in [1.0, -1.0]:
		fx.draw_line(land + Vector2(-3.0, -3.0 * s), land + Vector2(3.0, 3.0 * s), _rgba(col, 0.6 * t + 0.2), 1.2 * w)
	var at: Vector2 = arc_at(from, land, t, AXE_RISE)
	# A blur behind it: the arc it has come along.
	for k in range(4, 0, -1):
		var tk: float = t - 0.04 * float(k)
		if tk > 0.0:
			fx.draw_circle(arc_at(from, land, tk, AXE_RISE), 2.2 - 0.35 * float(k), _rgba(col, 0.4 - 0.08 * float(k)))
	_axe(fx, at, t * TAU * AXE_SPIN, 1.0, w)


## An axe drawn at `at` turned by `a` (radians): a haft and a broad iron head with a bright edge.
static func _axe(fx: FieldFx, at: Vector2, a: float, alpha: float, w: float) -> void:
	var u := Vector2(cos(a), sin(a))
	var v: Vector2 = u.orthogonal()
	fx.draw_line(at - u * 5.5, at + u * 5.5, _rgba(WOOD, alpha), 1.6 * w)
	var head: Vector2 = at + u * 4.0
	FieldCasts._shape(fx, PackedVector2Array([head - u * 1.6, head + v * 4.2 - u * 2.2, head + v * 4.6 + u * 2.4, head + u * 1.8]),
		PackedColorArray([_rgba(IRON, alpha)]))
	fx.draw_line(head + v * 4.2 - u * 2.2, head + v * 4.6 + u * 2.4, Color(0.9, 0.92, 0.95, alpha), 1.0 * w)


## An axe that landed: its head bitten into the ground, its haft standing out, a puff of dirt at first.
static func _axe_stuck(fx: FieldFx, p: Vector2, from: Vector2, t: float, w: float) -> void:
	var lean: float = -0.5 if from.x < p.x else 0.5
	var a: float = 1.0 - clampf((t - 0.7) / 0.3, 0.0, 1.0)
	_axe(fx, p + Vector2(0.0, -3.0), -PI / 2.0 + lean, a, w)
	if t < 0.4:
		for k in 5:
			var ang: float = PI + PI * float(k) / 4.0
			fx.draw_circle(p + Vector2(cos(ang), sin(ang) * 0.5) * (3.0 + 14.0 * t), 1.4 * (1.0 - t / 0.4), Color(0.4, 0.33, 0.24, 0.8 * (1.0 - t / 0.4)))


## A lobbed bomb: the circle it will burst in, marked, and the bomb on its arc with its fuse sputtering.
static func _bomb_flight(fx: FieldFx, from: Vector2, land: Vector2, col: Color, t: float, wall: float, w: float) -> void:
	var r: float = FieldCasts.spell_px(S_BOMB)
	fx.draw_arc(land, r, 0.0, TAU, 32, Color(1.0, 0.4, 0.2, 0.3 + 0.45 * t), 1.4 * w, true)
	fx.draw_arc(land, r * (1.0 - 0.85 * t), 0.0, TAU, 28, Color(1.0, 0.7, 0.4, FieldFx.EDGE_ALPHA_SOFT), 1.0 * w, true)
	var at: Vector2 = arc_at(from, land, t, BOMB_RISE)
	# Smoke from the fuse along its way.
	for k in range(5, 0, -1):
		var tk: float = t - 0.045 * float(k)
		if tk > 0.0:
			fx.draw_circle(arc_at(from, land, tk, BOMB_RISE) + Vector2(0.0, -2.0), 1.0 + 0.4 * float(k), Color(0.5, 0.48, 0.45, 0.35 - 0.05 * float(k)))
	_bomb(fx, at, col, wall, w)


## A bomb: a black ball with a shine and a fuse that spits sparks.
static func _bomb(fx: FieldFx, at: Vector2, col: Color, wall: float, w: float) -> void:
	fx.draw_circle(at, BOMB_R + 0.7, Color(0.0, 0.0, 0.0, 0.9))
	fx.draw_circle(at, BOMB_R, SOOT.lightened(0.12))
	fx.draw_circle(at + Vector2(-1.1, -1.2), 1.0, Color(0.7, 0.7, 0.75, 0.8))
	var fuse: Vector2 = at + Vector2(1.6, -BOMB_R - 1.6)
	fx.draw_line(at + Vector2(0.8, -BOMB_R), fuse, WOOD.lightened(0.3), 1.0 * w)
	var flick: float = 0.6 + 0.4 * sin(wall * 47.0)
	fx.draw_circle(fuse, 1.2 + 0.6 * flick, Color(1.0, 0.85, 0.3, 0.95))
	fx.glow(fuse, 6.0 + 3.0 * flick, _rgba(col, 0.7))


## A bomb lying on its mark: the ring quickens and the circle reddens as the fuse burns down.
static func _fuse(fx: FieldFx, p: Vector2, col: Color, t: float, wall: float, w: float) -> void:
	var r: float = FieldCasts.spell_px(S_BOMB)
	var beat: float = 0.5 + 0.5 * sin(wall * (14.0 + 40.0 * t))
	fx.draw_arc(p, r, 0.0, TAU, 32, Color(1.0, 0.3, 0.15, 0.55 + 0.4 * beat), (1.4 + 1.0 * t) * w, true)
	fx.draw_arc(p, r * (0.2 + 0.8 * t), 0.0, TAU, 28, Color(1.0, 0.65, 0.3, 0.5 * beat + 0.2), 1.0 * w, true)
	_bomb(fx, p + Vector2(0.0, -BOMB_R), col, wall, w)


## A bomb bursting: a white flash, a ball of fire, a ring of smoke rolling out and earth thrown up.
static func _boom(fx: FieldFx, p: Vector2, col: Color, t: float, w: float) -> void:
	var r: float = FieldCasts.spell_px(S_BOMB)
	var fade: float = 1.0 - t
	if t < 0.3:
		fx.draw_circle(p, r * (0.4 + 1.5 * t), Color(1.0, 0.95, 0.75, 0.85 * (1.0 - t / 0.3)))
	fx.draw_circle(p + Vector2(0.0, -6.0 * t), r * (0.5 + 0.3 * t), Color(1.0, 0.45 + 0.3 * fade, 0.1, 0.5 * fade))
	for k in 5:
		var a2: float = TAU * float(k) / 5.0 + 0.6
		fx.draw_circle(p + Vector2(cos(a2), sin(a2) * 0.6) * r * (0.35 + 0.4 * t) + Vector2(0.0, -10.0 * t), r * (0.2 + 0.15 * t), Color(0.28, 0.25, 0.24, 0.6 * fade))
	fx.draw_arc(p, r * (0.6 + 0.5 * t), 0.0, TAU, 32, Color(0.35, 0.32, 0.3, 0.8 * fade), (4.0 * fade + 1.0) * w, true)
	for k in 8:
		var a: float = TAU * (float(k) + FieldCasts._hash01(p, k)) / 8.0
		var out: float = r * (0.3 + 0.9 * t) * (0.7 + 0.5 * FieldCasts._hash01(p, k + 3))
		var up: float = 22.0 * 4.0 * t * (1.0 - t) * FieldCasts._hash01(p, k + 9)
		fx.draw_circle(p + Vector2(cos(a) * out, sin(a) * out * 0.7 - up), 1.6 * fade + 0.4, Color(0.35, 0.27, 0.18, fade))
	fx.glow(p, r * 2.0, _rgba(col, 0.9 * fade))
	fx.glow(p, r * 0.9, Color(1.0, 1.0, 0.9, 0.6 * fade * fade))


## A lantern monk calling: motes drawn in round it, a ring of marks lighting, two lights gathering at its sides.
static func _call(fx: FieldFx, p: Vector2, col: Color, t: float, wall: float, w: float) -> void:
	fx.draw_arc(p, CALL_R, 0.0, TAU, 32, _rgba(col, 0.35 + 0.4 * t), 1.2 * w, true)
	var lit: int = int(t * 8.0 + 0.001)
	for k in 8:
		var a: float = -PI / 2.0 + TAU * float(k) / 8.0 + wall * 0.6
		var u := Vector2(cos(a), sin(a) * 0.6)
		fx.draw_circle(p + u * CALL_R, 1.6 if k < lit else 0.9, _rgba(col, 0.95 if k < lit else 0.3))
	for k in 6:
		var ph: float = fposmod(wall * 1.4 + float(k) / 6.0, 1.0)
		var a2: float = TAU * float(k) / 6.0 + wall
		fx.draw_circle(p + Vector2(cos(a2), sin(a2) * 0.6) * CALL_R * (1.0 - ph) + Vector2(0.0, -10.0 * ph), 0.9, _rgba(col.lightened(0.4), ph))
	for s in [1.0, -1.0]:
		var orb: Vector2 = p + Vector2(9.0 * s, -14.0)
		fx.draw_circle(orb, 1.0 + 2.2 * t, _rgba(col.lightened(0.5), 0.6 + 0.4 * t))
		fx.glow(orb, 5.0 + 8.0 * t, _rgba(col, 0.3 + 0.4 * t))


## A wisp: a pale flame-like light with a wavering tail and a dark eye, bobbing as it hunts.
static func _wisp(fx: FieldFx, at: Vector2, step: Vector2, col: Color, wall: float, w: float) -> void:
	var dir: Vector2 = step.normalized() if step.length_squared() > 0.0 else Vector2.RIGHT
	var side: Vector2 = dir.orthogonal()
	var bob: Vector2 = Vector2(0.0, -6.0 + 1.5 * sin(wall * 6.0 + at.x * 0.1))
	var c: Vector2 = at + bob
	for k in 6:
		var back: float = 3.0 + 3.2 * float(k)
		var q: Vector2 = c - dir * back + side * sin(wall * 9.0 - float(k) * 0.9) * (0.6 + 0.4 * float(k))
		fx.draw_circle(q, WISP_R * (0.9 - 0.13 * float(k)), _rgba(col, 0.6 - 0.09 * float(k)))
	fx.draw_circle(c, WISP_R + 1.0, _rgba(col, 0.45))
	fx.draw_circle(c, WISP_R, col.lightened(0.45))
	fx.draw_circle(c, WISP_R * 0.5, Color(1.0, 1.0, 1.0, 0.95))
	fx.draw_circle(c + dir * 1.2, 0.7, Color(0.05, 0.15, 0.15, 0.9))
	fx.draw_circle(at, 2.0, Color(0.0, 0.0, 0.0, 0.18))
	fx.glow(c, 12.0, _rgba(col, 0.75))


## A fire line about to run: embers rise along it, its edges dashed and brightening, a heat shimmer at the far end.
static func _fire_warn(fx: FieldFx, from: Vector2, to: Vector2, t: float, wall: float, w: float) -> void:
	var dir: Vector2 = (to - from).normalized()
	var side: Vector2 = dir.orthogonal() * FieldCasts.spell_px(S_FIRE)
	var hot := Color(1.0, 0.5, 0.12)
	fx.draw_dashed_line(from + side, to + side, _rgba(hot, 0.3 + 0.5 * t), 1.0 * w, lerpf(4.0, 10.0, t), true)
	fx.draw_dashed_line(from - side, to - side, _rgba(hot, 0.3 + 0.5 * t), 1.0 * w, lerpf(4.0, 10.0, t), true)
	var n: int = fire_points(from, to)
	for k in range(1, n + 1):
		var pk: Vector2 = fire_point(from, to, k)
		var ph: float = fposmod(wall * 1.8 + FieldCasts._hash01(pk, k), 1.0)
		fx.draw_circle(pk + Vector2(0.0, -8.0 * ph), 0.8 + 0.6 * t, _rgba(hot.lightened(0.3), (1.0 - ph) * (0.4 + 0.6 * t)))
		if k % 2 == 0:
			fx.glow(pk, 5.0 + 5.0 * t, _rgba(hot, 0.12 + 0.25 * t))


## A fire line running: tongues of flame leap up at each point as the front reaches it, then die to embers.
static func _flames(fx: FieldFx, from: Vector2, to: Vector2, run: float, wall: float, w: float) -> void:
	var n: int = fire_points(from, to)
	for k in range(1, n + 1):
		var age: float = run - float(k - 1) * FIRE_STEP_TICKS
		if age < 0.0 or age > FIRE_TAIL_TICKS:
			continue
		var pk: Vector2 = fire_point(from, to, k)
		var a: float = age / FIRE_TAIL_TICKS
		var h: float = FLAME_H * sin(minf(a * 2.4, 1.0) * PI * 0.5) * (1.0 - a * 0.6)
		fx.draw_circle(pk, 7.0 * (1.0 - a * 0.5), Color(1.0, 0.4, 0.08, 0.55 * (1.0 - a)))
		for j in 4:
			var off: float = (float(j) - 1.5) * 4.5
			var hj: float = h * (0.6 + 0.4 * FieldCasts._hash01(pk, j)) * (0.8 + 0.2 * sin(wall * 30.0 + float(j) * 2.0))
			var base: Vector2 = pk + Vector2(off, 1.0)
			var sway: float = sin(wall * 12.0 + float(j)) * 2.0
			FieldCasts._shape(fx, PackedVector2Array([base + Vector2(-4.5, 0.0), base + Vector2(sway, -hj), base + Vector2(4.5, 0.0)]),
				PackedColorArray([Color(0.95, 0.25, 0.04, 0.95 * (1.0 - a)), Color(1.0, 0.95, 0.55, 1.0 - a), Color(0.95, 0.25, 0.04, 0.95 * (1.0 - a))]))
		# Sparks thrown up off the top.
		fx.draw_circle(pk + Vector2(sin(wall * 7.0 + float(k)) * 4.0, -h - 6.0 * a), 1.0, Color(1.0, 0.85, 0.4, 1.0 - a))
		fx.glow(pk + Vector2(0.0, -h * 0.4), 10.0 + h * 0.5, Color(1.0, 0.5, 0.1, 0.7 * (1.0 - a)))


# ---- a test card: every missile at a few moments of its life (screenshots and the field test)

static func card(mid: Vector2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var archer: int = FieldCasts.kind_named("skeleton archer")
	var brigand: int = FieldCasts.kind_named("brigand")
	var reaver: int = FieldCasts.kind_named("bog reaver")
	var sapper: int = FieldCasts.kind_named("goblin sapper")
	var monk: int = FieldCasts.kind_named("lantern monk")
	var colossus: int = FieldCasts.kind_named("ash colossus")
	var a: Vector2 = mid + Vector2(-210.0, -100.0)
	out.append_array(FieldCasts.row(DRAW, archer, a, a + Vector2(320.0, 0.0), 4.0, 14.0))
	for k in 3:
		out.append_array(FieldCasts.row(ARROW, brigand, a + Vector2(90.0 + 40.0 * k, 22.0 + 14.0 * (k - 1)), Vector2(16.5, 4.0 * (k - 1)), 10.0, 19.0))
	out.append_array(FieldCasts.row(ARROW, archer, a + Vector2(230.0, 0.0), Vector2(16.5, 0.0), 6.0, 19.0))
	out.append_array(FieldCasts.row(THUD, archer, a + Vector2(330.0, 6.0), Vector2(16.5, 0.0), 8.0, 12.0))
	var b: Vector2 = mid + Vector2(-200.0, -30.0)
	out.append_array(FieldCasts.row(AXE, reaver, b, b + Vector2(110.0, 10.0), 9.0, 22.0))
	out.append_array(FieldCasts.row(STUCK, reaver, b + Vector2(150.0, 10.0), b, 12.0, 16.0))
	out.append_array(FieldCasts.row(BOMB, sapper, b + Vector2(190.0, 0.0), b + Vector2(290.0, 20.0), 8.0, 20.0))
	out.append_array(FieldCasts.row(FUSE, sapper, b + Vector2(330.0, 60.0), b, 4.0, 14.0))
	out.append_array(FieldCasts.row(BOOM, sapper, b + Vector2(380.0, -20.0), b, 7.0, 10.0))
	var c: Vector2 = mid + Vector2(-190.0, 60.0)
	out.append_array(FieldCasts.row(CALL, monk, c, c + Vector2(120.0, 0.0), 6.0, 20.0))
	out.append_array(FieldCasts.row(WISP, monk, c + Vector2(60.0, -20.0), Vector2(2.6, 2.6), 80.0, 120.0))
	out.append_array(FieldCasts.row(WISP, monk, c + Vector2(75.0, 25.0), Vector2(3.4, -1.5), 80.0, 120.0))
	var d: Vector2 = mid + Vector2(-210.0, 120.0)
	out.append_array(FieldCasts.row(FLINE, colossus, d, d + Vector2(200.0, 0.0), 6.0, 22.0))
	out.append_array(FieldCasts.row(FLAME, colossus, d + Vector2(150.0, -40.0), d + Vector2(450.0, -40.0), 14.0, 32.0))
	return out


## The bands as figures round `mid` (RealmBatch.figure rows, deepest first), each walking in place, for
## `--fake=bands` screenshots: three archers, two brigands, two reavers, four sappers, a monk and a colossus.
const BAND_CARD: Array = [
	["ash colossus", Vector2(-20, -70), false, 3], ["lantern monk", Vector2(70, -56), true, 8],
	["skeleton archer", Vector2(-120, -40), false, 1], ["skeleton archer", Vector2(-150, -18), false, 6],
	["brigand", Vector2(120, -26), true, 4], ["goblin sapper", Vector2(-40, -18), false, 2], ["goblin sapper", Vector2(-20, -10), false, 9],
	["skeleton archer", Vector2(-124, 4), false, 12], ["brigand", Vector2(146, 0), true, 7], ["goblin sapper", Vector2(-48, 8), false, 5],
	["goblin sapper", Vector2(-28, 16), false, 13], ["bog reaver", Vector2(60, 26), true, 10], ["bog reaver", Vector2(96, 40), true, 15],
]


static func band_card(mid: Vector2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for row: Array in BAND_CARD:
		var k: int = FieldCasts.kind_named(String(row[0]))
		if k >= 0:
			out.append_array(RealmBatch.figure(mid + (row[1] as Vector2), k, bool(row[2]), int(row[3])))
	return out
