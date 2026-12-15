class_name FieldShards
extends RefCounted
## How the second bands' missiles look (rules 4, the bands; 15 Dec 2026): a bone wraith raising shards of bone over
## its head while the fan they will fly is marked on the ground, the shards spinning out and breaking into splinters,
## and a plague doctor's dripping aim, its slow green poison bolt, the splash where it strikes and the venom that
## goes with the hero it struck (bubbles rising off her, a sickly ring that pulses on each bite).
## FieldVolleys hands every row of stage 20 and up here; the row is FieldCasts' (`[10, x, y, stage + 32 x kind,
## left, total, tx, ty]`). A spark (stage 7) of a bone wraith is drawn here too: splinters, not a flash.

## Stages (the core's `S_` numbers of band_cast.rs).
const RAISE: int = 20
const SHARD: int = 21
const PAIM: int = 22
const PBOLT: int = 23
const VENOM: int = 24
## The spells (the core's CAST_ numbers).
const S_SHARDS: int = 10
const S_POISON: int = 11

## The core's numbers (bands.rs), checked against `RealmLink.spell_info` by the field test.
const SHARDS: int = 3
const SHARD_SPREAD_DEG: float = 18.0
const POISON_BITE_EVERY: float = 10.0

const BONE := Color(0.93, 0.89, 0.76)
const BONE_DARK := Color(0.42, 0.37, 0.28)
const VENOM_GREEN := Color(0.45, 0.95, 0.25)
const VENOM_DARK := Color(0.1, 0.22, 0.05)
const SHARD_LEN: float = 7.0
const SHARD_HALF: float = 1.6
const HALO_UP: float = 24.0          # the shards circle this far over the wraith's feet
const HALO_R: float = 9.0
const ORB_UP: float = 12.0           # a plague doctor's bolt gathers this far over its feet
const PBOLT_R: float = 3.6
const VENOM_SPLASH_TICKS: float = 6.0


static func _rgba(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)


## Whether a spark of the caster `kind` is drawn here (a bone wraith's shard breaking).
static func owns_spark(kind: int) -> bool:
	return kind >= 0 and kind == FieldCasts.kind_named("bone wraith")


## The fan's ways from (`from`) toward `to`: the middle one first, then the pairs outward.
static func fan(from: Vector2, to: Vector2, n: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var dir: Vector2 = (to - from).normalized() if to != from else Vector2.RIGHT
	for k in n:
		var side: float = 1.0 if k % 2 == 1 else -1.0
		out.append(dir.rotated(deg_to_rad(float((k + 1) / 2) * SHARD_SPREAD_DEG * side)))
	return out


# ---- what lies on the ground (under the figures)

static func ground(fx: FieldFx, rows: PackedFloat32Array, o: int, sub: float, wall: float) -> void:
	var stage: int = FieldCasts.stage_of(rows, o)
	var p := Vector2(rows[o + 1], rows[o + 2])
	var q := Vector2(rows[o + 6], rows[o + 7])
	var t: float = FieldCasts.progress(rows, o, sub)
	match stage:
		RAISE:
			# The fan the shards will fly, faint wedges on the ground growing as the raise runs.
			var reach: float = p.distance_to(q)
			for d: Vector2 in fan(p, q, SHARDS):
				var side: Vector2 = d.orthogonal() * (2.0 + 3.0 * t)
				var end: Vector2 = p + d * reach * (0.4 + 0.6 * t)
				FieldCasts._shape(fx, PackedVector2Array([p + side * 0.4, end + side, end - side, p - side * 0.4]),
					PackedColorArray([_rgba(BONE, 0.03 + 0.08 * t)]))
		PAIM:
			# Poison already dripping under the line.
			var n: int = 6
			for k in n:
				var u: float = (float(k) + 0.5) / float(n)
				if u <= t:
					fx.draw_circle(p.lerp(q, u) + Vector2(0.0, 2.0), 1.4 + 1.6 * (t - u), _rgba(VENOM_DARK, 0.35))
		VENOM:
			# A sickly stain under her feet.
			fx.draw_circle(p + Vector2(0.0, 1.0), 9.0, _rgba(VENOM_GREEN, 0.12 + 0.06 * sin(wall * 5.0)))


# ---- what flies and warns (over the figures)

static func over(fx: FieldFx, rows: PackedFloat32Array, o: int, sub: float, wall: float, w: float) -> void:
	var stage: int = FieldCasts.stage_of(rows, o)
	var p := Vector2(rows[o + 1], rows[o + 2])
	var q := Vector2(rows[o + 6], rows[o + 7])
	var t: float = FieldCasts.progress(rows, o, sub)
	match stage:
		RAISE:
			_raise(fx, p, q, t, wall, w)
		SHARD:
			_shard(fx, p + q * sub, q, wall, w)
		PAIM:
			_aim(fx, p, q, t, wall, w)
		PBOLT:
			_pbolt(fx, p + q * sub, q, wall, w)
		VENOM:
			_venom(fx, p, rows[o + 5] - rows[o + 4] + sub, t, wall, w)


## A shard breaking (a bone wraith's spark): bone splinters thrown out and falling, a puff of dust.
static func splinters(fx: FieldFx, p: Vector2, t: float, w: float) -> void:
	var fade: float = 1.0 - t
	fx.draw_circle(p, 3.0 + 8.0 * t, Color(0.75, 0.7, 0.6, 0.35 * fade))
	for k in 7:
		var a: float = TAU * (float(k) + FieldCasts._hash01(p, k)) / 7.0
		var u := Vector2(cos(a), sin(a) * 0.7)
		var at: Vector2 = p + u * (2.0 + 12.0 * t) + Vector2(0.0, 10.0 * t * t)
		fx.draw_line(at, at + u.rotated(t * 6.0 + float(k)) * 2.6, _rgba(BONE, fade), 1.3 * w)
	fx.glow(p, 8.0 * fade + 2.0, _rgba(BONE, 0.45 * fade))


## A bone wraith raising its shards: they rise off the ground and circle over its head, closing in and turning to
## face the fan as the raise runs; the fan's lines dashed and brightening.
static func _raise(fx: FieldFx, p: Vector2, q: Vector2, t: float, wall: float, w: float) -> void:
	var reach: float = p.distance_to(q)
	for d: Vector2 in fan(p, q, SHARDS):
		fx.draw_dashed_line(p + d * 10.0, p + d * reach, _rgba(BONE, 0.15 + 0.45 * t), (0.8 + 0.5 * t) * w, lerpf(3.0, 8.0, t), true)
	var top: Vector2 = p + Vector2(0.0, -HALO_UP)
	var aim: Vector2 = (q - p).normalized() if q != p else Vector2.RIGHT
	fx.draw_arc(top, HALO_R + 2.0, 0.0, TAU, 24, _rgba(BONE, 0.12 + 0.25 * t), 1.0 * w, true)
	var n: int = 5
	for k in n:
		var a: float = TAU * float(k) / float(n) + wall * (2.0 + 4.0 * t)
		var rise: float = clampf(t * 1.6 - float(k) * 0.12, 0.0, 1.0)
		var from: Vector2 = p + Vector2(cos(a) * 12.0, 4.0)
		var at: Vector2 = from.lerp(top + Vector2(cos(a), sin(a) * 0.45) * HALO_R * (1.0 - 0.3 * t), rise)
		var face: Vector2 = Vector2(cos(a + PI / 2.0), sin(a + PI / 2.0)).lerp(aim, t * t).normalized()
		_sliver(fx, at, face, 0.4 + 0.6 * rise, w)
	fx.glow(top, 8.0 + 8.0 * t, _rgba(BONE, 0.2 + 0.35 * t))


## One sliver of bone pointing along `dir`: a long pale diamond with a dark edge.
static func _sliver(fx: FieldFx, at: Vector2, dir: Vector2, alpha: float, w: float) -> void:
	var side: Vector2 = dir.orthogonal() * SHARD_HALF
	var pts := PackedVector2Array([at + dir * SHARD_LEN * 0.6, at + side, at - dir * SHARD_LEN * 0.4, at - side])
	FieldCasts._shape(fx, pts, PackedColorArray([_rgba(BONE, alpha), _rgba(BONE.darkened(0.15), alpha), _rgba(BONE_DARK, alpha), _rgba(BONE.darkened(0.15), alpha)]))
	fx.draw_line(at - dir * SHARD_LEN * 0.4, at + dir * SHARD_LEN * 0.6, _rgba(Color(1, 1, 1), 0.7 * alpha), 0.6 * w)


## A shard in flight: turning end over end along its way, a trail of bone dust.
static func _shard(fx: FieldFx, at: Vector2, step: Vector2, wall: float, w: float) -> void:
	var dir: Vector2 = step.normalized() if step.length_squared() > 0.0 else Vector2.RIGHT
	var lift: Vector2 = Vector2(0.0, -8.0)
	for k in 4:
		var back: float = 4.0 + 4.0 * float(k)
		fx.draw_circle(at + lift - dir * back, 1.2 - 0.2 * float(k), _rgba(BONE, 0.45 - 0.1 * float(k)))
	var spin: Vector2 = dir.rotated(wall * 22.0 + at.x * 0.05)
	_sliver(fx, at + lift, spin, 1.0, w)
	fx.draw_circle(at, 1.6, Color(0.0, 0.0, 0.0, 0.2))
	fx.glow(at + lift, 6.0, _rgba(BONE, 0.35))


## A plague doctor aiming: a dripping green line to the far end, beads of poison sliding down it, and a bolt
## gathering at its hand.
static func _aim(fx: FieldFx, from: Vector2, to: Vector2, t: float, wall: float, w: float) -> void:
	var dir: Vector2 = (to - from).normalized() if to != from else Vector2.RIGHT
	var hand: Vector2 = from + Vector2(0.0, -ORB_UP) + dir * 5.0
	fx.draw_dashed_line(hand, to, _rgba(VENOM_GREEN, 0.2 + 0.5 * t), (0.9 + 0.6 * t) * w, lerpf(2.5, 7.0, t), true)
	for k in 5:
		var u: float = fposmod(wall * 0.5 + float(k) / 5.0, 1.0)
		var bead: Vector2 = hand.lerp(to, u)
		var drip: float = fposmod(wall * 1.7 + FieldCasts._hash01(from, k), 1.0)
		fx.draw_circle(bead, 1.1, _rgba(VENOM_GREEN.lightened(0.3), 0.4 + 0.4 * t))
		fx.draw_circle(bead + Vector2(0.0, 7.0 * drip), 0.8, _rgba(VENOM_GREEN, (1.0 - drip) * (0.3 + 0.5 * t)))
	fx.draw_circle(hand, 1.0 + PBOLT_R * t, _rgba(VENOM_GREEN, 0.6 + 0.4 * t))
	fx.draw_circle(hand, 0.6 + PBOLT_R * 0.4 * t, _rgba(VENOM_DARK, 0.9))
	fx.glow(hand, 5.0 + 9.0 * t, _rgba(VENOM_GREEN, 0.3 + 0.4 * t))


## A poison bolt: a wobbling green glob with a dark heart, dripping as it goes, a thin smoke behind it.
static func _pbolt(fx: FieldFx, at: Vector2, step: Vector2, wall: float, w: float) -> void:
	var dir: Vector2 = step.normalized() if step.length_squared() > 0.0 else Vector2.RIGHT
	var side: Vector2 = dir.orthogonal()
	var c: Vector2 = at + Vector2(0.0, -ORB_UP * 0.7)
	for k in 5:
		var back: float = 4.0 + 4.5 * float(k)
		var q: Vector2 = c - dir * back + side * sin(wall * 11.0 - float(k)) * 1.2
		fx.draw_circle(q, PBOLT_R * (0.8 - 0.13 * float(k)), _rgba(VENOM_GREEN.darkened(0.2), 0.5 - 0.09 * float(k)))
	for k in 3:
		var drip: float = fposmod(wall * 2.2 + float(k) / 3.0, 1.0)
		fx.draw_circle(c - dir * (6.0 * float(k)) + Vector2(0.0, ORB_UP * 0.7 * drip), 0.8, _rgba(VENOM_GREEN, 1.0 - drip))
	var wob: float = 1.0 + 0.15 * sin(wall * 18.0)
	fx.draw_circle(c, PBOLT_R * wob + 1.0, _rgba(VENOM_DARK, 0.9))
	fx.draw_circle(c, PBOLT_R * wob, VENOM_GREEN)
	fx.draw_circle(c - side * 1.0 - dir * 0.6, PBOLT_R * 0.45, VENOM_DARK)
	fx.draw_circle(c + side * 1.2 + dir * 1.0, 0.8, Color(0.9, 1.0, 0.8, 0.95))
	fx.draw_circle(at, 2.0, Color(0.0, 0.0, 0.0, 0.2))
	fx.glow(c, 11.0, _rgba(VENOM_GREEN, 0.7))


## The venom on a hero: a green splash as the bolt strikes, then bubbles rising off her and a sickly ring round her
## feet that swells on each bite, fading as the poison runs out.
static func _venom(fx: FieldFx, p: Vector2, run: float, t: float, wall: float, w: float) -> void:
	var fade: float = 1.0 - t * t
	if run < VENOM_SPLASH_TICKS:
		var s: float = run / VENOM_SPLASH_TICKS
		for k in 8:
			var a: float = TAU * (float(k) + FieldCasts._hash01(p, k)) / 8.0
			var u := Vector2(cos(a), sin(a) * 0.6)
			fx.draw_circle(p + Vector2(0.0, -12.0) + u * (3.0 + 14.0 * s) + Vector2(0.0, 8.0 * s * s), 1.6 * (1.0 - s) + 0.6, _rgba(VENOM_GREEN, 1.0 - s))
		fx.glow(p + Vector2(0.0, -12.0), 18.0 * (1.0 - s) + 4.0, _rgba(VENOM_GREEN, 0.8 * (1.0 - s)))
	var bite: float = fposmod(run, POISON_BITE_EVERY) / POISON_BITE_EVERY
	var pulse: float = 1.0 - bite
	fx.draw_arc(p + Vector2(0.0, 1.0), 8.0 + 3.0 * pulse * pulse, 0.0, TAU, 24, _rgba(VENOM_GREEN, (0.25 + 0.5 * pulse * pulse) * fade), (1.0 + pulse) * w, true)
	for k in 6:
		var ph: float = fposmod(wall * 0.9 + float(k) / 6.0 + FieldCasts._hash01(p, k) * 0.3, 1.0)
		var x: float = (FieldCasts._hash01(Vector2(float(k), 3.0), k) - 0.5) * 14.0 + sin(wall * 3.0 + float(k)) * 1.5
		fx.draw_circle(p + Vector2(x, -4.0 - 26.0 * ph), 0.7 + 1.1 * ph, _rgba(VENOM_GREEN.lightened(0.2), (1.0 - ph) * 0.85 * fade))
	fx.glow(p + Vector2(0.0, -10.0), 12.0 + 4.0 * pulse, _rgba(VENOM_GREEN, (0.15 + 0.3 * pulse) * fade))


# ---- the test cards (`--fake=shards` screenshots and the field test)

## Effect rows of every stage round `mid`: a wraith raising, a fan of shards flying, two breaking; a doctor aiming,
## a bolt flying, a miss, and a hero poisoned just now and a while ago.
static func card(mid: Vector2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var wraith: int = FieldCasts.kind_named("bone wraith")
	var doctor: int = FieldCasts.kind_named("plague doctor")
	var a: Vector2 = mid + Vector2(-200.0, -80.0)
	out.append_array(FieldCasts.row(RAISE, wraith, a, a + Vector2(240.0, 0.0), 6.0, 20.0))
	for d: Vector2 in fan(a, a + Vector2(1.0, 0.0), SHARDS):
		out.append_array(FieldCasts.row(SHARD, wraith, a + Vector2(130.0, 30.0) + d * 50.0, d * 13.0, 10.0, 18.0))
	out.append_array(FieldCasts.row(FieldCasts.SPARK, wraith, a + Vector2(250.0, 20.0), Vector2.ZERO, 3.0, 5.0))
	out.append_array(FieldCasts.row(FieldCasts.SPARK, wraith, a + Vector2(280.0, 50.0), Vector2.ZERO, 1.5, 5.0))
	var b: Vector2 = mid + Vector2(-200.0, 50.0)
	out.append_array(FieldCasts.row(PAIM, doctor, b, b + Vector2(260.0, 0.0), 5.0, 18.0))
	out.append_array(FieldCasts.row(PBOLT, doctor, b + Vector2(140.0, 46.0), Vector2(8.0, 0.0), 20.0, 32.0))
	out.append_array(FieldCasts.row(FieldCasts.SPARK, doctor, b + Vector2(270.0, 46.0), Vector2.ZERO, 3.0, 5.0))
	out.append_array(FieldCasts.row(VENOM, doctor, mid + Vector2(150.0, -40.0), Vector2.ZERO, 58.0, 60.0))
	out.append_array(FieldCasts.row(VENOM, doctor, mid + Vector2(190.0, 10.0), Vector2.ZERO, 31.0, 60.0))
	return out


## The two bands as figures round `mid` (RealmBatch.figure rows, deepest first), each walking in place.
const BAND_CARD: Array = [
	["bone wraith", Vector2(-60, -50), false, 2], ["bone wraith", Vector2(-20, -40), true, 9],
	["plague doctor", Vector2(40, -20), true, 4], ["plague doctor", Vector2(80, -6), false, 11],
]


static func band_card(mid: Vector2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for row: Array in BAND_CARD:
		var k: int = FieldCasts.kind_named(String(row[0]))
		if k >= 0:
			out.append_array(RealmBatch.figure(mid + (row[1] as Vector2), k, bool(row[2]), int(row[3])))
	return out
