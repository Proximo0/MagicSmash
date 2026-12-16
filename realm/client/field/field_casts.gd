class_name FieldCasts
extends RefCounted
## How monster attacks look: the spitters' bolts, the lobbers' throws, the bursters' swelling, and the three
## spells of the casters (rules 4): acid spat in an arc that lies as a bubbling pool, a bolt loosed after an aimed
## line, and a rune that fills up and erupts. FieldFx calls these while it draws; every call draws one effect row
## on it. What lies on the ground (a pool's body, a rune's fill, a scorch) is drawn by the instance under the
## figures; warnings are thin lines over them, so a crowd never hides where a strike will land.
##
## A spell's row (`FieldFx.FX_SPELL`): `[10, x, y, stage + 32 x caster kind, ticks left, ticks at start, tx, ty]`.
## The bands' missiles (arrows, axes, bombs, wisps, fire lines: stages 8 and up) are drawn by FieldVolleys, and
## bone shards and poison bolts (20 and up) by FieldShards.
## Rows arrive once a tick; `sub` is the part of a tick since they came (0..1), so flight is smooth between two.

## Stages (the core's `S_` numbers).
const GLOB: int = 1
const POOL: int = 2
const AIM: int = 3
const BOLT: int = 4
const RUNE: int = 5
const BLAST: int = 6
const SPARK: int = 7
## Stage + KIND_STEP x kind is a spell row's fourth float (the bridge's SPELL_KIND_STEP).
const KIND_STEP: int = 32
## Spells (the core's `CAST_` numbers) and the spell of each stage.
const ACID: int = 1
const DART: int = 2
const SIGIL: int = 3
const SPELL_OF: Array[int] = [0, ACID, ACID, DART, DART, SIGIL, SIGIL, DART, 4, 4, 4, 6, 6, 7, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 11]

## The colour of a spell by its caster's kind (its name in the core), and of a spell whose caster has no row here.
const KIND_TINT: Dictionary = {
	"bloated pilgrim": Color(0.72, 0.86, 0.22), "bark wight": Color(0.96, 0.66, 0.16),
	"corpse barge": Color(0.52, 0.7, 0.3), "bloat": Color(0.45, 0.95, 0.38), "flesh choir": Color(0.92, 0.3, 0.42),
	"penitent": Color(1.0, 0.9, 0.55), "marsh light": Color(0.5, 1.0, 0.85), "frost revenant": Color(0.6, 0.86, 1.0),
	"censor": Color(1.0, 0.56, 0.16), "void eye": Color(0.78, 0.42, 1.0), "vampire": Color(0.95, 0.12, 0.2),
	"wood witch": Color(0.56, 0.92, 0.42), "bog hag": Color(0.72, 0.46, 0.95), "rune carver": Color(0.5, 0.92, 1.0),
	"blood priest": Color(1.0, 0.26, 0.2), "ghost": Color(0.7, 0.95, 1.0),
	"skeleton archer": Color(0.95, 0.88, 0.7), "brigand": Color(0.62, 0.95, 0.35), "bog reaver": Color(0.78, 0.8, 0.86),
	"goblin sapper": Color(1.0, 0.62, 0.18), "lantern monk": Color(0.55, 1.0, 0.86), "ash colossus": Color(1.0, 0.45, 0.1),
	"bone wraith": Color(0.93, 0.89, 0.76), "plague doctor": Color(0.45, 0.95, 0.25),
}
const SPELL_TINT: Array[Color] = [Color(1, 1, 1), Color(0.6, 0.9, 0.3), Color(1.0, 0.7, 0.3), Color(0.7, 0.5, 1.0),
	Color(0.95, 0.88, 0.7), Color(0.62, 0.95, 0.35), Color(0.78, 0.8, 0.86), Color(1.0, 0.62, 0.18), Color(0.55, 1.0, 0.86), Color(1.0, 0.45, 0.1),
	Color(0.93, 0.89, 0.76), Color(0.45, 0.95, 0.25)]
## A spitter's bolt and a lobber's throw by field (the six fields, then a spare).
const SHOT_TINT: Array[Color] = [
	Color(0.86, 0.78, 1.0), Color(0.62, 0.9, 0.45), Color(0.66, 0.74, 0.36), Color(0.55, 0.9, 1.0),
	Color(1.0, 0.6, 0.22), Color(0.82, 0.45, 1.0), Color(0.9, 0.7, 1.0)]
const BURST_TINT: Color = Color(1.0, 0.42, 0.25)

# ---- sizes (field px) and times
const GLOB_R: float = 3.8
const GLOB_RISE: float = 20.0         # how high a glob climbs, plus GLOB_RISE_PER_PX of its way
const GLOB_RISE_PER_PX: float = 0.2
const POOL_SPREAD_TICKS: float = 5.0  # a pool is full size this long after the splash
const POOL_DRY_TICKS: float = 16.0    # and dries away over its last ticks
const POOL_LOBES: int = 6
const BUBBLES: int = 4
const SPLASH_DROPS: int = 9
const AIM_ORB_UP: float = 9.0         # the charge gathers this far above the caster's feet
const BOLT_LEN: float = 30.0
const BOLT_HALF: float = 2.4
const RUNE_TICKS: int = 12            # marks round a rune that light up one by one as it fills
const RUNE_SPIKES: int = 9
const LOB_FALL: float = 72.0          # a lobber's throw comes down from this high
const LOB_TICKS: float = 20.0
const BURST_TICKS: float = 10.0
## The core's radii when its table cannot be asked (a test without the bridge's class).
const PX_DEFAULT: Array[float] = [0.0, 26.0, 10.0, 44.0, 9.0, 9.0, 16.0, 38.0, 9.0, 13.0, 8.0, 9.0]

static var _px: PackedFloat32Array = PackedFloat32Array()
static var _tint: Array[Color] = []


## The strike's radius of a spell (1 acid, 2 bolt, 3 rune, then the bands' 4 arrow to 11 poison), from the core's table.
static func spell_px(spell: int) -> float:
	if _px.is_empty():
		for s in PX_DEFAULT.size():
			var info: Dictionary = RealmLink.spell_info(s)
			_px.append(float(info.get("px", PX_DEFAULT[s])) if s > 0 else 0.0)
	return _px[clampi(spell, 0, _px.size() - 1)]


## The colour of the spell a monster of `kind` casts at `stage`.
static func tint(kind: int, stage: int) -> Color:
	if _tint.is_empty():
		for k in RealmLink.kind_count():
			var info: Dictionary = RealmLink.kind_info(k)
			_tint.append(KIND_TINT.get(String(info.get("name", "")), SPELL_TINT[clampi(int(info.get("cast", 0)), 0, SPELL_TINT.size() - 1)]))
	if kind >= 0 and kind < _tint.size():
		return _tint[kind]
	return SPELL_TINT[SPELL_OF[clampi(stage, 0, SPELL_OF.size() - 1)]]


## The stage and the caster's kind of a spell row.
static func stage_of(rows: PackedFloat32Array, o: int) -> int:
	return int(rows[o + 3]) % KIND_STEP


static func kind_of(rows: PackedFloat32Array, o: int) -> int:
	return int(rows[o + 3]) / KIND_STEP


## How far through its stage a row is (0 at its start, 1 at its end).
static func progress(rows: PackedFloat32Array, o: int, sub: float) -> float:
	var total: float = maxf(rows[o + 5], 1.0)
	return clampf((total - rows[o + 4] + sub) / total, 0.0, 1.0)


## Where a glob is on its arc at `t` (0 spat, 1 landed): over the ground point by its height.
static func glob_at(from: Vector2, land: Vector2, t: float) -> Vector2:
	var rise: float = GLOB_RISE + from.distance_to(land) * GLOB_RISE_PER_PX
	return from.lerp(land, t) - Vector2(0.0, rise * 4.0 * t * (1.0 - t))


static func _rgba(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)


## A triangle or a quad (three or four points; one colour, or one a point). Never a polygon: far from the field's
## corner Godot cannot triangulate a thin one ("triangulation failed", an error a frame while a spike is short).
static func _shape(fx: FieldFx, pts: PackedVector2Array, cols: PackedColorArray) -> void:
	fx.draw_primitive(pts, cols, PackedVector2Array())


## A number in 0..1 that is always the same for the same place and index (bubbles, lobes, spikes).
static func _hash01(p: Vector2, k: int) -> float:
	return fposmod(sin(p.x * 12.9898 + p.y * 78.233 + float(k) * 37.719) * 43758.5453, 1.0)


# ---- what lies on the ground (under the figures)

static func ground(fx: FieldFx, rows: PackedFloat32Array, o: int, sub: float, wall: float) -> void:
	var stage: int = stage_of(rows, o)
	var p := Vector2(rows[o + 1], rows[o + 2])
	var col: Color = tint(kind_of(rows, o), stage)
	var t: float = progress(rows, o, sub)
	if stage > SPARK:
		FieldVolleys.ground(fx, rows, o, sub, wall)
		return
	match stage:
		GLOB:
			# Its shadow runs along the ground to where it will land.
			var at: Vector2 = p.lerp(Vector2(rows[o + 6], rows[o + 7]), t)
			fx.draw_circle(at, 1.6 + 2.2 * t, Color(0.0, 0.0, 0.0, 0.22 + 0.14 * t))
		POOL:
			_pool_body(fx, p, col, rows[o + 4] - sub, rows[o + 5], wall)
		RUNE:
			fx._fill_once(p, spell_px(SIGIL), _rgba(col, lerpf(0.04, 0.15, t)))
		BLAST:
			var r: float = spell_px(SIGIL)
			fx.draw_circle(p, r * 0.92, Color(0.05, 0.04, 0.06, 0.4 * (1.0 - t)))
			fx.draw_circle(p, r * 0.5, _rgba(col, 0.3 * (1.0 - t)))


static func _pool_body(fx: FieldFx, p: Vector2, col: Color, left: float, total: float, wall: float) -> void:
	var r: float = spell_px(ACID)
	var grow: float = clampf((total - left) / POOL_SPREAD_TICKS, 0.15, 1.0)
	var fade: float = clampf(left / POOL_DRY_TICKS, 0.0, 1.0)
	var deep := Color(col.r * 0.28, col.g * 0.34, col.b * 0.22, 0.62 * fade)
	var wet := Color(col.r * 0.62, col.g * 0.7, col.b * 0.5, 0.5 * fade)
	# A ragged shape: lobes round the middle, the same for the same place.
	for k in POOL_LOBES:
		var a: float = TAU * (float(k) + _hash01(p, k)) / float(POOL_LOBES)
		var d: float = r * (0.34 + 0.2 * _hash01(p, k + 11)) * grow
		fx.draw_circle(p + Vector2(cos(a), sin(a)) * d, r * (0.4 + 0.16 * _hash01(p, k + 23)) * grow, deep)
	fx.draw_circle(p, r * 0.6 * grow, deep)
	fx.draw_circle(p + Vector2(0.0, 1.0), r * 0.44 * grow, wet)
	# Bubbles swell and burst.
	for k in BUBBLES:
		var ph: float = fposmod(wall * (0.7 + 0.5 * _hash01(p, k + 31)) + _hash01(p, k + 41), 1.0)
		var a2: float = TAU * _hash01(p, k + 51)
		var q: Vector2 = p + Vector2(cos(a2), sin(a2)) * r * 0.5 * _hash01(p, k + 61) * grow
		var br: float = 1.0 + 2.4 * ph
		fx.draw_circle(q, br, _rgba(col, 0.5 * (1.0 - ph) * fade))
		fx.draw_circle(q + Vector2(-0.3, -0.4) * br, br * 0.35, Color(1.0, 1.0, 1.0, 0.45 * (1.0 - ph) * fade))


# ---- what flies and warns (over the figures)

static func over(fx: FieldFx, rows: PackedFloat32Array, o: int, sub: float, wall: float, w: float) -> void:
	var stage: int = stage_of(rows, o)
	var p := Vector2(rows[o + 1], rows[o + 2])
	var q := Vector2(rows[o + 6], rows[o + 7])
	var col: Color = tint(kind_of(rows, o), stage)
	var t: float = progress(rows, o, sub)
	if stage > SPARK:
		FieldVolleys.over(fx, rows, o, sub, wall, w)
		return
	match stage:
		GLOB:
			_glob(fx, p, q, col, t, w)
		POOL:
			_pool_edge(fx, p, col, rows[o + 4] - sub, rows[o + 5], w)
		AIM:
			_aim(fx, p, q, col, t, wall, w)
		BOLT:
			_bolt(fx, p + q * sub, q, col, wall, w)
		RUNE:
			_rune(fx, p, col, t, wall, w)
		BLAST:
			_blast(fx, p, col, t, w)
		SPARK:
			if FieldShards.owns_spark(kind_of(rows, o)):
				FieldShards.splinters(fx, p, t, w)
			else:
				_spark(fx, p, col, t, w)


static func _glob(fx: FieldFx, from: Vector2, land: Vector2, col: Color, t: float, w: float) -> void:
	var r: float = spell_px(ACID)
	# Where it will land: a ring, and a second one closing in on it as the glob comes down.
	fx.draw_arc(land, r, 0.0, TAU, 28, _rgba(col, 0.3 + 0.4 * t), 1.3 * w, true)
	fx.draw_arc(land, r * (1.0 - 0.85 * t), 0.0, TAU, 24, _rgba(col, FieldFx.EDGE_ALPHA_SOFT), 1.0 * w, true)
	# Drops strung out behind it, then the glob with a wet light on it.
	for k in range(4, 0, -1):
		var tk: float = t - 0.05 * float(k)
		if tk > 0.0:
			fx.draw_circle(glob_at(from, land, tk), GLOB_R * (0.8 - 0.14 * float(k)), _rgba(col, 0.75 - 0.15 * float(k)))
	var at: Vector2 = glob_at(from, land, t)
	fx.draw_circle(at, GLOB_R + 0.8, Color(col.r * 0.25, col.g * 0.3, col.b * 0.2, 0.9))
	fx.draw_circle(at, GLOB_R, col)
	fx.draw_circle(at + Vector2(-1.0, -1.1), GLOB_R * 0.34, col.lightened(0.65))
	fx.glow(at, GLOB_R * 3.0, _rgba(col, 0.4))


static func _pool_edge(fx: FieldFx, p: Vector2, col: Color, left: float, total: float, w: float) -> void:
	var r: float = spell_px(ACID)
	var age: float = total - left
	var fade: float = clampf(left / POOL_DRY_TICKS, 0.0, 1.0)
	fx.draw_arc(p, r * clampf(age / POOL_SPREAD_TICKS, 0.15, 1.0), 0.0, TAU, 28, _rgba(col, FieldFx.EDGE_ALPHA_SOFT * fade), 1.0 * w, true)
	fx.glow(p, r * 1.2, _rgba(col, 0.1 * fade))
	if age >= POOL_SPREAD_TICKS + 2.0:
		return
	# The splash: a ring bursting out and drops thrown up round it.
	var s: float = clampf(age / (POOL_SPREAD_TICKS + 2.0), 0.0, 1.0)
	fx.draw_arc(p, r * (0.3 + 0.8 * s), 0.0, TAU, 28, _rgba(col.lightened(0.4), 0.9 * (1.0 - s)), (2.5 * (1.0 - s) + 1.0) * w, true)
	fx.glow(p, r * 1.5, _rgba(col, 0.5 * (1.0 - s)))
	for k in SPLASH_DROPS:
		var a: float = TAU * (float(k) + _hash01(p, k)) / float(SPLASH_DROPS)
		var out: float = r * (0.5 + 0.7 * _hash01(p, k + 7)) * s
		var up: float = (8.0 + 9.0 * _hash01(p, k + 13)) * 4.0 * s * (1.0 - s)
		fx.draw_circle(p + Vector2(cos(a) * out, sin(a) * out * 0.7 - up), 1.3 * (1.0 - 0.5 * s), _rgba(col, 1.0 - s * s))


static func _aim(fx: FieldFx, from: Vector2, to: Vector2, col: Color, t: float, wall: float, w: float) -> void:
	var dir: Vector2 = (to - from).normalized()
	var side: Vector2 = dir.orthogonal() * spell_px(DART)
	# The band the bolt will sweep, then its line: dashes that close up to a bright stroke as it is loosed.
	_shape(fx, PackedVector2Array([from + side, to + side, to - side, from - side]), PackedColorArray([_rgba(col, 0.03 + 0.07 * t)]))
	var hot: float = clampf((t - 0.7) / 0.3, 0.0, 1.0)
	fx.draw_dashed_line(from, to, _rgba(col, 0.4 + 0.45 * t), (1.0 + 1.2 * t) * w, lerpf(5.0, 14.0, t), true)
	if hot > 0.0:
		fx.draw_line(from, to, Color(1.0, 1.0, 1.0, 0.75 * hot * (0.6 + 0.4 * sin(wall * 40.0))), 1.2 * w)
	# The charge gathering over the caster: a growing light with sparks falling into it.
	var orb: Vector2 = from + Vector2(0.0, -AIM_ORB_UP)
	fx.draw_circle(orb, 1.4 + 2.6 * t, col.lightened(0.5))
	fx.draw_circle(orb, 0.6 + 1.3 * t, Color(1.0, 1.0, 1.0, 0.9))
	fx.glow(orb, 6.0 + 11.0 * t, _rgba(col, 0.35 + 0.5 * t))
	for k in 4:
		var ph: float = fposmod(wall * 2.2 + float(k) * 0.25, 1.0)
		var a: float = float(k) * 1.7 + wall * 1.3
		fx.draw_circle(orb + Vector2(cos(a), sin(a)) * 13.0 * (1.0 - ph), 0.9, _rgba(col.lightened(0.3), ph))


static func _bolt(fx: FieldFx, at: Vector2, step: Vector2, col: Color, wall: float, w: float) -> void:
	var dir: Vector2 = step.normalized() if step.length_squared() > 0.0 else Vector2.RIGHT
	var side: Vector2 = dir.orthogonal()
	# A tail that thins to nothing, a bright head, a white heart.
	var tail: Vector2 = at - dir * BOLT_LEN
	_shape(fx, PackedVector2Array([at + side * BOLT_HALF, tail, at - side * BOLT_HALF]),
		PackedColorArray([_rgba(col, 0.85), _rgba(col, 0.0), _rgba(col, 0.85)]))
	_shape(fx, PackedVector2Array([at + dir * 7.0, at + side * (BOLT_HALF + 0.6), at - dir * 5.0, at - side * (BOLT_HALF + 0.6)]), PackedColorArray([col.lightened(0.45)]))
	fx.draw_line(at - dir * 8.0, at + dir * 5.0, Color(1.0, 1.0, 1.0, 0.95), 1.3 * w)
	for k in 3:
		var back: float = 9.0 + 7.0 * float(k)
		fx.draw_circle(at - dir * back + side * sin(wall * 26.0 + float(k) * 2.1) * 3.0, 0.9, _rgba(col.lightened(0.3), 0.8 - 0.2 * float(k)))
	fx.glow(at, 12.0, _rgba(col, 0.85))
	fx.glow(at - dir * 13.0, 8.0, _rgba(col, 0.4))


static func _spark(fx: FieldFx, p: Vector2, col: Color, t: float, w: float) -> void:
	var fade: float = 1.0 - t
	fx.draw_arc(p, 3.0 + 11.0 * t, 0.0, TAU, 20, _rgba(col.lightened(0.4), fade), (2.0 * fade + 1.0) * w, true)
	for k in 6:
		var a: float = TAU * (float(k) + _hash01(p, k)) / 6.0
		var u := Vector2(cos(a), sin(a))
		fx.draw_line(p + u * (3.0 + 6.0 * t), p + u * (6.0 + 13.0 * t), _rgba(col.lightened(0.6), fade), 1.3 * w)
	fx.glow(p, 16.0 * (0.5 + 0.5 * fade), _rgba(col, 0.9 * fade))


static func _rune(fx: FieldFx, p: Vector2, col: Color, t: float, wall: float, w: float) -> void:
	var r: float = spell_px(SIGIL)
	# About to erupt: it flickers.
	var blink: float = 1.0 if t < 0.8 else 0.65 + 0.35 * sin(wall * 34.0)
	var edge: Color = _rgba(col, (0.45 + 0.4 * t) * blink)
	var soft: Color = _rgba(col, FieldFx.EDGE_ALPHA_SOFT * (0.5 + 0.5 * t) * blink)
	fx.draw_arc(p, r, 0.0, TAU, 40, edge, 1.5 * w, true)
	fx.draw_arc(p, r * 0.74, 0.0, TAU, 32, soft, 1.0 * w, true)
	# Marks round the rim light up one by one: the clock of its charge.
	var lit: int = int(t * float(RUNE_TICKS) + 0.001)
	for k in RUNE_TICKS:
		var a: float = -PI / 2.0 + TAU * float(k) / float(RUNE_TICKS)
		var u := Vector2(cos(a), sin(a))
		fx.draw_line(p + u * r * 0.8, p + u * r * 0.95, edge if k < lit else _rgba(col, 0.18), (1.6 if k < lit else 1.0) * w)
	# The sign in the middle: a triangle turning one way, a second the other way once it is half full.
	var turn: float = wall * 0.5
	for tri in 2:
		if tri == 1 and t < 0.5:
			break
		var pts := PackedVector2Array()
		for k in 4:
			var a2: float = (turn if tri == 0 else -turn + PI) + TAU * float(k % 3) / 3.0
			pts.append(p + Vector2(cos(a2), sin(a2)) * r * 0.7)
		fx.draw_polyline(pts, soft if tri == 0 else edge, 1.1 * w, true)
	fx.glow(p, r * (0.5 + 0.6 * t), _rgba(col, 0.08 + 0.22 * t))
	# Motes drawn up out of the ground.
	for k in 5:
		var ph: float = fposmod(wall * 0.9 + _hash01(p, k), 1.0)
		var a3: float = TAU * _hash01(p, k + 5)
		var q: Vector2 = p + Vector2(cos(a3) * r * 0.62, sin(a3) * r * 0.5 - 16.0 * ph)
		fx.draw_circle(q, 0.9, _rgba(col.lightened(0.4), (1.0 - ph) * t))


static func _blast(fx: FieldFx, p: Vector2, col: Color, t: float, w: float) -> void:
	var r: float = spell_px(SIGIL)
	var fade: float = 1.0 - t
	fx.draw_circle(p, r, _rgba(col.lightened(0.5), 0.3 * fade * fade))
	fx.draw_arc(p, r * (0.75 + 0.4 * t), 0.0, TAU, 40, _rgba(col.lightened(0.3), 0.95 * fade), (3.5 * fade + 1.0) * w, true)
	# Spikes shoot up out of the circle and fall back.
	var up: float = sin(minf(t * 1.7, 1.0) * PI)
	for k in RUNE_SPIKES:
		var a: float = TAU * (float(k) + _hash01(p, k)) / float(RUNE_SPIKES)
		var base: Vector2 = p + Vector2(cos(a), sin(a) * 0.8) * r * (0.25 + 0.6 * _hash01(p, k + 3))
		var h: float = (16.0 + 16.0 * _hash01(p, k + 9)) * up
		if h < 1.0:
			continue
		_shape(fx, PackedVector2Array([base + Vector2(-2.6, 0.0), base + Vector2(0.0, -h), base + Vector2(2.6, 0.0)]), PackedColorArray([_rgba(col.lightened(0.25), 0.9 * fade + 0.1)]))
		fx.draw_line(base + Vector2(0.0, -h), base, Color(1.0, 1.0, 1.0, 0.7 * fade), 1.0 * w)
	fx.glow(p, r * 1.7, _rgba(col, 0.75 * fade))
	fx.glow(p, r * 0.8, Color(1.0, 1.0, 1.0, 0.5 * fade * fade))


# ---- the older attacks: spit, lob, burst (`FieldFx.FX_SHOT`: `[7, x, y, radius, ticks left, vx, vy, lob]`)

static func shot(fx: FieldFx, rows: PackedFloat32Array, o: int, sub: float, wall: float, w: float) -> void:
	var p := Vector2(rows[o + 1], rows[o + 2])
	var r: float = rows[o + 3]
	var left: float = rows[o + 4] - sub
	if r <= 0.0:
		_spit(fx, p + Vector2(rows[o + 5], rows[o + 6]) * sub, Vector2(rows[o + 5], rows[o + 6]), SHOT_TINT[clampi(fx.field, 0, SHOT_TINT.size() - 1)], wall)
	elif rows[o + 7] > 0.5:
		_lob(fx, p, r, left, SHOT_TINT[clampi(fx.field, 0, SHOT_TINT.size() - 1)], w)
	else:
		_swell(fx, p, r, left, wall, w)


## A spitter's bolt: a drop with a tail, turning as it flies.
static func _spit(fx: FieldFx, at: Vector2, step: Vector2, col: Color, wall: float) -> void:
	var dir: Vector2 = step.normalized() if step.length_squared() > 0.0 else Vector2.RIGHT
	var side: Vector2 = dir.orthogonal()
	_shape(fx, PackedVector2Array([at + side * 2.1, at - dir * 10.0, at - side * 2.1]), PackedColorArray([_rgba(col, 0.8), _rgba(col, 0.0), _rgba(col, 0.8)]))
	fx.draw_circle(at, 2.9, Color(col.r * 0.3, col.g * 0.25, col.b * 0.4, 0.9))
	fx.draw_circle(at, 2.2, col)
	fx.draw_circle(at + Vector2(-0.6, -0.7), 0.8, col.lightened(0.7))
	fx.draw_circle(at - dir * 6.0 + side * sin(wall * 22.0 + at.x) * 1.6, 0.8, _rgba(col, 0.7))
	fx.glow(at, 7.5, _rgba(col, 0.55))


## A lobber's throw: the circle it will strike, a ring closing in on it, and the throw itself coming down.
static func _lob(fx: FieldFx, p: Vector2, r: float, left: float, col: Color, w: float) -> void:
	var k: float = clampf(1.0 - left / LOB_TICKS, 0.0, 1.0)
	fx.draw_arc(p, r, 0.0, TAU, 28, Color(0.95, 0.4, 0.3, FieldFx.EDGE_ALPHA), 1.5 * w, true)
	fx.draw_arc(p, r * (1.0 - 0.9 * k), 0.0, TAU, 24, Color(1.0, 0.7, 0.45, FieldFx.EDGE_ALPHA_SOFT), 1.0 * w, true)
	fx._fill_once(p, r, Color(0.95, 0.3, 0.2, lerpf(FieldFx.FILL_ALPHA * 0.6, FieldFx.FILL_ALPHA_MAX, k)))
	var at: Vector2 = p - Vector2(0.0, LOB_FALL * (1.0 - k) * (1.0 - k))
	fx.draw_circle(p, 2.0 + 3.0 * k, Color(0.0, 0.0, 0.0, 0.16 + 0.18 * k))
	fx.draw_line(at - Vector2(0.0, 9.0 * (1.0 - k)), at, _rgba(col, 0.5), 2.0 * w)
	fx.draw_circle(at, 4.0, Color(col.r * 0.3, col.g * 0.3, col.b * 0.25, 0.95))
	fx.draw_circle(at, 3.2, col)
	fx.draw_circle(at + Vector2(-0.9, -1.0), 1.1, col.lightened(0.6))
	fx.glow(at, 9.0, _rgba(col, 0.4))
	if left <= 1.5:
		fx.draw_circle(p, r, _rgba(col.lightened(0.4), 0.22))
		fx.glow(p, r * 1.3, _rgba(col, 0.6))


## A burster's death: its circle swells and quickens until it goes off.
static func _swell(fx: FieldFx, p: Vector2, r: float, left: float, wall: float, w: float) -> void:
	var k: float = clampf(1.0 - left / BURST_TICKS, 0.0, 1.0)
	var beat: float = 0.5 + 0.5 * sin(wall * (18.0 + 30.0 * k))
	fx.draw_arc(p, r, 0.0, TAU, 28, _rgba(BURST_TINT, FieldFx.EDGE_ALPHA), 1.5 * w, true)
	fx.draw_arc(p, r * (0.25 + 0.75 * k), 0.0, TAU, 24, _rgba(BURST_TINT.lightened(0.3), 0.4 + 0.4 * beat), (1.0 + 1.5 * k) * w, true)
	fx._fill_once(p, r, _rgba(BURST_TINT, lerpf(FieldFx.FILL_ALPHA * 0.6, FieldFx.FILL_ALPHA_MAX, k)))
	fx.glow(p, r * (0.5 + 0.7 * k), _rgba(BURST_TINT, 0.2 + 0.4 * k * beat))


# ---- a test card: every attack at a few moments of its life (screenshots and the tests)

## One spell row.
static func row(stage: int, kind: int, p: Vector2, q: Vector2, left: float, total: float) -> PackedFloat32Array:
	return PackedFloat32Array([FieldFx.FX_SPELL, p.x, p.y, float(stage + KIND_STEP * kind), left, total, q.x, q.y])


## The kind with this name in the core's table, or -1.
static func kind_named(kind_name: String) -> int:
	for k in RealmLink.kind_count():
		if String(RealmLink.kind_info(k).get("name", "")) == kind_name:
			return k
	return -1


## Effect rows that show every monster attack round `mid`, each at fixed moments: acid in the air and lying, an
## aim, bolts and their ends, runes filling and erupting, and the older spit, lob and burst.
static func card(mid: Vector2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var acid: Array[String] = ["bloated pilgrim", "bark wight", "corpse barge", "bloat", "flesh choir"]
	var dart: Array[String] = ["penitent", "marsh light", "frost revenant", "censor", "void eye"]
	var sigil: Array[String] = ["wood witch", "bog hag", "rune carver", "blood priest"]
	var top: Vector2 = mid + Vector2(-200.0, -92.0)
	for k in acid.size():
		var land: Vector2 = top + Vector2(96.0 * k, 0.0)
		var kind: int = kind_named(acid[k])
		if k < 3:
			# In the air, a quarter, a half and most of the way.
			out.append_array(row(GLOB, kind, land + Vector2(-70.0, -18.0), land, 24.0 * (0.75 - 0.25 * k), 24.0))
		else:
			# Just landed (the splash), and lying.
			out.append_array(row(POOL, kind, land, land, 80.0 - (3.0 if k == 3 else 40.0), 80.0))
	out.append_array(row(POOL, kind_named(acid[0]), top + Vector2(96.0 * 5, 0.0), Vector2.ZERO, 6.0, 80.0))
	var row2: Vector2 = mid + Vector2(-210.0, -20.0)
	for k in dart.size():
		var from: Vector2 = row2 + Vector2(0.0, 17.0 * k)
		var kind2: int = kind_named(dart[k])
		if k < 2:
			out.append_array(row(AIM, kind2, from, from + Vector2(260.0, 0.0), 16.0 * (0.7 - 0.6 * k), 16.0))
		else:
			out.append_array(row(BOLT, kind2, from + Vector2(60.0 + 55.0 * k, 0.0), Vector2(11.0, 0.0), 12.0, 23.0))
			out.append_array(row(SPARK, kind2, from + Vector2(300.0 + 30.0 * k, 0.0), Vector2.ZERO, 5.0 - (k - 2) * 1.5, 5.0))
	var row3: Vector2 = mid + Vector2(-190.0, 96.0)
	for k in sigil.size():
		var at: Vector2 = row3 + Vector2(100.0 * k, 0.0)
		out.append_array(row(RUNE, kind_named(sigil[k]), at, at, 30.0 * (0.85 - 0.27 * k), 30.0))
	out.append_array(row(BLAST, kind_named(sigil[3]), row3 + Vector2(400.0, 0.0), Vector2.ZERO, 6.0, 8.0))
	out.append_array(row(BLAST, kind_named(sigil[1]), row3 + Vector2(400.0, -96.0), Vector2.ZERO, 3.0, 8.0))
	# The older attacks: two spits, a throw high and one nearly down, a burster about to go.
	var old: Vector2 = mid + Vector2(120.0, -30.0)
	out.append_array(PackedFloat32Array([FieldFx.FX_SHOT, old.x, old.y, 0.0, 40.0, 4.5, 0.0, 0.0]))
	out.append_array(PackedFloat32Array([FieldFx.FX_SHOT, old.x + 30.0, old.y + 14.0, 0.0, 40.0, 3.2, 3.2, 0.0]))
	out.append_array(PackedFloat32Array([FieldFx.FX_SHOT, old.x - 20.0, old.y + 70.0, 50.0, 15.0, 0.0, 0.0, 1.0]))
	out.append_array(PackedFloat32Array([FieldFx.FX_SHOT, old.x + 95.0, old.y + 70.0, 50.0, 3.0, 0.0, 0.0, 1.0]))
	out.append_array(PackedFloat32Array([FieldFx.FX_SHOT, old.x + 95.0, old.y - 40.0, 40.0, 3.0, 0.0, 0.0, 0.0]))
	return out
