class_name FieldArms
extends RefCounted
## How the heroes' own attacks look, each weapon and skill its own (trail, size, the flash where it lands): the
## mage's fireball flies with a tail of flame and bursts; the archer's arrow is a slim shaft with a pale streak
## that goes on through what it hits; a volley is a fan of them loosed in a ripple and a pin a few heavy bolts;
## the knight's cleave is a wide steel crescent and the novice's dirk a quick thin slash; the priest's holy
## light opens as a ring of rays; a smite comes down as a shaft of gold and a meteor as a burning rock.
## FieldFx calls these while it draws (one call draws one effect on it). In the core a hero's strike lands the
## tick it is made, so a flight here is short: it shows whose blow it was and where, never when.

## The core's class numbers.
const NOVICE: int = 0
const KNIGHT: int = 1
const MAGE: int = 2
const ARCHER: int = 3
const PRIEST: int = 4
const PALADIN: int = 5
## The core's skill numbers that have a look of their own, and their names there (the field test compares).
const S_NOVA: int = 3
const S_VOLLEY: int = 5
const S_HAMMERFALL: int = 10
const S_WHIRL: int = 21
const S_SWEEP: int = 22
const S_FROST_RING: int = 25
const S_PIN: int = 26
const S_HOLY_BURST: int = 28
const SKILL_NAMES: Dictionary = {
	S_NOVA: "NOVA", S_VOLLEY: "VOLLEY", S_HAMMERFALL: "HAMMERFALL", S_WHIRL: "WHIRL", S_SWEEP: "SWEEP",
	S_FROST_RING: "FROST RING", S_PIN: "PIN", S_HOLY_BURST: "HOLY BURST"}
## Those of them that come as a ring row (the other two come as bolts).
const RING_SKILLS: Array[int] = [S_NOVA, S_WHIRL, S_SWEEP, S_HAMMERFALL, S_FROST_RING, S_HOLY_BURST]

# ---- how long each lasts (s) and the part of it spent in flight
const FIREBALL_LIFE_S: float = 0.46
const FIREBALL_FLY: float = 0.3
const ARROW_LIFE_S: float = 0.3
const ARROW_FLY: float = 0.42
const VOLLEY_LIFE_S: float = 0.36
const VOLLEY_WAIT: float = 0.3        # the last arrow of a volley leaves this far into its life
const PIN_LIFE_S: float = 0.4
const DIRK_LIFE_S: float = 0.17
const CLEAVE_LIFE_S: float = 0.3
const SWEEP_PART: float = 0.6         # a blade crosses its arc in this part of the swing's life
const HOLY_LIFE_S: float = 0.36
const SKILL_RING_LIFE_S: float = 0.5
const IMPACT_LIFE_S: float = 0.45

# ---- sizes (field px)
const HAND_UP: float = 9.0            # a shot leaves from the hand, not the feet
const BODY_UP: float = 6.0            # and strikes a body, not the ground under it
const FIRE_R: float = 3.6
const FIRE_TAIL_PX: float = 30.0
const FIRE_PUFFS: int = 7
const EMBERS: int = 9
const BURST_MIN_PX: float = 14.0
const ARROW_LEN: float = 11.0
const ARROW_STREAK_PX: float = 46.0
const ARROW_PAST_PX: float = 22.0     # an arrow goes on this far through what it hits
const PIN_LEN: float = 15.0
const PIN_RING_PX: float = 9.0
const DIRK_THICK: float = 3.6
const CLEAVE_THICK: float = 9.5
const CRESCENT_STEPS: int = 14
const SECTOR_STEPS: int = 8
const HOLY_RAYS: int = 12
const NOVA_POINTS: int = 40
const QUAKE_CRACKS: int = 7
const FROST_SPIKES: int = 14
const BURST_RAYS: int = 16
const FALL_PX: float = 110.0          # a meteor comes down from this high
const FALL_TICKS: float = 12.0        # over its last ticks
const SHAFT_PX: float = 120.0         # a smite's shaft of light is this tall

# ---- colours
const FIRE: Color = Color(1.0, 0.55, 0.15)
const FIRE_CORE: Color = Color(1.0, 0.95, 0.7)
const FIRE_COOL: Color = Color(0.75, 0.16, 0.06)
const SHAFT: Color = Color(0.93, 0.88, 0.72)
const FLETCH: Color = Color(0.65, 0.95, 0.4)
const PIN: Color = Color(0.84, 0.7, 1.0)
const STEEL: Color = Color(0.82, 0.9, 1.0)
const DIRK: Color = Color(0.92, 0.92, 0.88)
const HOLY: Color = Color(1.0, 0.93, 0.55)
const FROST: Color = Color(0.66, 0.9, 1.0)
const GOLD: Color = Color(1.0, 0.82, 0.32)


static func _rgba(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, clampf(a, 0.0, 1.0))


## The same number (0..1) for the same place and `k`, so an effect's specks hold still between frames.
static func _hash01(p: Vector2, k: int) -> float:
	return fposmod(sin(p.x * 12.9898 + p.y * 78.233 + float(k) * 37.719) * 43758.5453, 1.0)


static func _ease(t: float) -> float:
	return 1.0 - (1.0 - t) * (1.0 - t)


## A triangle or a quad in one colour. Never a polygon: far from the field's corner Godot cannot triangulate a
## thin one, and a blade's point is thin.
static func _shape(fx: FieldFx, pts: PackedVector2Array, col: Color) -> void:
	fx.draw_primitive(pts, PackedColorArray([col]), PackedVector2Array())


## How long (s) the look of a bolt row lasts, by the hero's class and the skill it came of (-1 her weapon).
static func bolt_life(cls: int, skill: int) -> float:
	if skill == S_PIN:
		return PIN_LIFE_S
	if skill == S_VOLLEY:
		return VOLLEY_LIFE_S
	return FIREBALL_LIFE_S if cls == MAGE else ARROW_LIFE_S


static func swing_life(cls: int) -> float:
	return CLEAVE_LIFE_S if cls == KNIGHT else DIRK_LIFE_S


## A ring row's life: the weapon's ring (`skill` -1), a skill's with its own look, or zero for the plain look.
static func ring_life(skill: int) -> float:
	if skill == -1:
		return HOLY_LIFE_S
	return SKILL_RING_LIFE_S if RING_SKILLS.has(skill) else 0.0


# ---- bolts

## A bolt row's item (`a`, `b` its end, `c` the class, `d` the burst's radius, `e` 1 + the skill, 0 the weapon).
static func bolt(fx: FieldFx, it: Dictionary, f: float, w: float) -> void:
	var from := Vector2(float(it["x"]), float(it["y"]) - HAND_UP)
	var to := Vector2(float(it["a"]), float(it["b"]) - BODY_UP)
	if from.distance_squared_to(to) < 1.0:
		return
	var cls: int = int(float(it["c"]))
	var skill: int = int(float(it.get("e", 0.0))) - 1
	if skill == S_PIN:
		_pin(fx, from, to, f, w)
	elif skill == S_VOLLEY:
		# A ripple: each arrow of the fan leaves a little after the one before (by where it is bound).
		var wait: float = VOLLEY_WAIT * _hash01(to, 3)
		if f > wait:
			_arrow(fx, from, to, (f - wait) / (1.0 - wait), w, false)
	elif cls == MAGE:
		_fireball(fx, from, to, float(it["d"]), f, w)
	else:
		_arrow(fx, from, to, f, w, true)


static func _fireball(fx: FieldFx, from: Vector2, to: Vector2, burst: float, f: float, w: float) -> void:
	if f >= FIREBALL_FLY:
		fire_burst(fx, to, maxf(burst, BURST_MIN_PX), (f - FIREBALL_FLY) / (1.0 - FIREBALL_FLY), w)
		return
	var dir: Vector2 = (to - from).normalized()
	var side := Vector2(-dir.y, dir.x)
	var gone: float = from.distance_to(to) * f / FIREBALL_FLY
	var head: Vector2 = from + dir * gone
	# The tail: puffs behind the head, cooler and smaller the farther back.
	for k in FIRE_PUFFS:
		var back: float = float(k + 1) / float(FIRE_PUFFS)
		var d: float = minf(FIRE_TAIL_PX * back, gone)
		var q: Vector2 = head - dir * d + side * sin(back * 9.0 + from.x * 0.7) * 1.8 * back
		fx.draw_circle(q, FIRE_R * (1.0 - 0.72 * back), _rgba(FIRE.lerp(FIRE_COOL, back), 0.8 * (1.0 - back)))
	fx.draw_circle(head, FIRE_R, FIRE)
	fx.draw_circle(head + dir * 0.6, FIRE_R * 0.55, FIRE_CORE)
	fx.glow(head, FIRE_R * 5.5, _rgba(FIRE, 0.85))
	fx.glow(head - dir * FIRE_TAIL_PX * 0.4, FIRE_R * 3.5, _rgba(FIRE_COOL, 0.5))


## A burst of fire of radius `r` at `p`, `t` (0..1) through its life: a flash, a ring that opens, embers.
static func fire_burst(fx: FieldFx, p: Vector2, r: float, t: float, w: float) -> void:
	var fade: float = 1.0 - t
	var rr: float = r * (0.35 + 0.65 * _ease(t))
	fx.draw_circle(p, rr, _rgba(FIRE, FieldFx.OVER_FILL_ALPHA * 1.6 * fade))
	fx.draw_arc(p, rr, 0.0, TAU, 28, _rgba(FIRE, FieldFx.EDGE_ALPHA * fade), 1.5 * w, true)
	fx.draw_arc(p, rr * 0.72, 0.0, TAU, 22, _rgba(FIRE_CORE, FieldFx.EDGE_ALPHA_SOFT * fade), 1.0 * w, true)
	if t < 0.3:
		var flash: float = 1.0 - t / 0.3
		fx.draw_circle(p, 3.0 + minf(r * 0.12, 9.0) * flash, _rgba(FIRE_CORE, 0.9 * flash))
	for k in EMBERS:
		var a: float = TAU * (float(k) + _hash01(p, k)) / float(EMBERS)
		var d: float = rr * (0.45 + 0.55 * _hash01(p, k + 31))
		var q: Vector2 = p + Vector2(cos(a), sin(a) * 0.8) * d + Vector2(0.0, -7.0 * sin(t * PI))
		fx.draw_rect(Rect2(q.round() - Vector2.ONE, Vector2(2, 2)), Color(1.0, 0.75 - 0.4 * t, 0.2, fade))
	fx.glow(p, r * 1.15, _rgba(FIRE, 0.75 * fade * fade))


## An arrow: a streak, a shaft with its head and (the weapon's, `feathers`) its fletching; past the mark it
## flies on a little and fades, and a small star shows where it struck.
static func _arrow(fx: FieldFx, from: Vector2, to: Vector2, f: float, w: float, feathers: bool) -> void:
	var dir: Vector2 = (to - from).normalized()
	var side := Vector2(-dir.y, dir.x)
	var past: float = clampf((f - ARROW_FLY) / (1.0 - ARROW_FLY), 0.0, 1.0)
	var gone: float = from.distance_to(to) * minf(f / ARROW_FLY, 1.0) + ARROW_PAST_PX * _ease(past)
	var head: Vector2 = from + dir * gone
	var fade: float = 1.0 - past * past
	var streak: float = ARROW_STREAK_PX if feathers else ARROW_STREAK_PX * 1.4
	fx.draw_line(head - dir * minf(streak, gone), head, _rgba(FLETCH, 0.28 * fade), 1.0 * w)
	fx.draw_line(head - dir * minf(streak * 0.45, gone), head, _rgba(FLETCH, 0.55 * fade), 1.0 * w)
	var nock: Vector2 = head - dir * minf(ARROW_LEN, gone)
	fx.draw_line(nock, head, _rgba(SHAFT, fade), (1.4 if feathers else 1.0) * w)
	_shape(fx, PackedVector2Array([head + dir * 2.0, head - dir * 2.2 + side * 1.7, head - dir * 2.2 - side * 1.7]), _rgba(Color(1, 1, 1), fade))
	if feathers and gone > ARROW_LEN:
		fx.draw_line(nock, nock - dir * 2.4 + side * 2.0, _rgba(FLETCH, fade), 1.0 * w)
		fx.draw_line(nock, nock - dir * 2.4 - side * 2.0, _rgba(FLETCH, fade), 1.0 * w)
	if f >= ARROW_FLY and past < 0.7:
		_star(fx, to, 5.0 * (1.0 - past / 0.7) + 1.5, _rgba(Color(1, 1, 1), 0.9 * (1.0 - past / 0.7)), w)
		fx.glow(to, 9.0, _rgba(FLETCH, 0.5 * (1.0 - past / 0.7)))


## Four short rays about `p`.
static func _star(fx: FieldFx, p: Vector2, r: float, col: Color, w: float) -> void:
	fx.draw_line(p - Vector2(r, 0.0), p + Vector2(r, 0.0), col, 1.0 * w)
	fx.draw_line(p - Vector2(0.0, r), p + Vector2(0.0, r), col, 1.0 * w)
	fx.draw_line(p - Vector2(r, r) * 0.5, p + Vector2(r, r) * 0.5, col, 1.0 * w)
	fx.draw_line(p - Vector2(r, -r) * 0.5, p + Vector2(r, -r) * 0.5, col, 1.0 * w)


## A pin: a heavy bolt with a bright point, and a ring that closes on the mark it nails down.
static func _pin(fx: FieldFx, from: Vector2, to: Vector2, f: float, w: float) -> void:
	var dir: Vector2 = (to - from).normalized()
	var side := Vector2(-dir.y, dir.x)
	var fly: float = minf(f / ARROW_FLY, 1.0)
	var gone: float = from.distance_to(to) * fly
	var head: Vector2 = from + dir * gone
	var held: float = clampf((f - ARROW_FLY) / (1.0 - ARROW_FLY), 0.0, 1.0)
	var fade: float = 1.0 - held * held
	fx.draw_line(head - dir * minf(ARROW_STREAK_PX, gone), head, _rgba(PIN, 0.4 * fade), 2.0 * w)
	fx.draw_line(head - dir * minf(PIN_LEN, gone), head, _rgba(SHAFT, fade), 2.0 * w)
	_shape(fx, PackedVector2Array([head + dir * 3.0, head - dir * 2.6 + side * 2.4, head - dir * 2.6 - side * 2.4]), _rgba(PIN, fade))
	fx.glow(head, 8.0, _rgba(PIN, 0.3 * fade))
	if f >= ARROW_FLY:
		var rr: float = PIN_RING_PX * (1.6 - 0.6 * _ease(held))
		fx.draw_arc(to, rr, 0.0, TAU, 16, _rgba(PIN, FieldFx.EDGE_ALPHA * fade), 1.2 * w, true)
		_star(fx, to, 4.0 + 3.0 * (1.0 - held), _rgba(Color(1, 1, 1), 0.85 * fade), w)


# ---- swings

## A swing row's item (`a` its angle, `b` the arc's degrees, `c` its reach, `d` the class).
static func swing(fx: FieldFx, it: Dictionary, f: float, w: float) -> void:
	var p := Vector2(float(it["x"]), float(it["y"]))
	var ang: float = float(it["a"])
	var half: float = deg_to_rad(float(it["b"])) / 2.0
	var r: float = float(it["c"])
	var heavy: bool = int(float(it["d"])) == KNIGHT
	var col: Color = STEEL if heavy else DIRK
	var fade: float = 1.0 - f
	# The ground it covers, faint, so the reach reads; then the blade crossing it.
	var rim: Vector2 = p + Vector2(cos(ang - half), sin(ang - half)) * r
	for s in SECTOR_STEPS:
		var a: float = ang - half + 2.0 * half * float(s + 1) / float(SECTOR_STEPS)
		var next: Vector2 = p + Vector2(cos(a), sin(a)) * r
		_shape(fx, PackedVector2Array([p, rim, next]), _rgba(col, FieldFx.OVER_FILL_ALPHA * fade))
		rim = next
	fx.draw_arc(p, r, ang - half, ang + half, 14, _rgba(col, FieldFx.EDGE_ALPHA_SOFT * fade), 1.0 * w, true)
	var lead: float = ang - half + 2.0 * half * minf(f / SWEEP_PART, 1.0)
	var tail: float = maxf(ang - half, lead - 2.0 * half * (0.85 if heavy else 0.6))
	crescent(fx, p, r, tail, lead, CLEAVE_THICK if heavy else DIRK_THICK, _rgba(col, 0.9 * fade))
	if heavy:
		crescent(fx, p, r * 0.8, maxf(ang - half, tail - 0.25), lead - 0.2, CLEAVE_THICK * 0.45, _rgba(col, 0.35 * fade))
	if f < SWEEP_PART:
		var edge := Vector2(cos(lead), sin(lead))
		fx.draw_line(p + edge * r * (0.45 if heavy else 0.6), p + edge * r, _rgba(Color(1, 1, 1), 0.9), (1.6 if heavy else 1.0) * w)
		fx.glow(p + edge * r, 10.0 if heavy else 6.0, _rgba(col, 0.6))


## A crescent on the circle of radius `r` about `p` from angle `tail` to `lead`: nothing at the tail, thickest
## near the lead, a point at it. Drawn as short lines (never a polygon: a sliver would not triangulate).
static func crescent(fx: FieldFx, p: Vector2, r: float, tail: float, lead: float, thick: float, col: Color) -> void:
	if lead - tail < 0.02:
		return
	var prev: Vector2 = p + Vector2(cos(tail), sin(tail)) * r
	for s in CRESCENT_STEPS:
		var u: float = float(s + 1) / float(CRESCENT_STEPS)
		var a: float = lerpf(tail, lead, u)
		var th: float = thick * pow(u, 1.4) * (1.0 - pow(u, 10.0))
		var at: Vector2 = p + Vector2(cos(a), sin(a)) * (r - th * 0.5)
		if th > 0.3:
			fx.draw_line(prev, at, _rgba(col, col.a * (0.25 + 0.75 * u)), th)
		prev = at


# ---- rings

## A ring row's item with a look of its own (`a` its radius, `b` the skill or -1 the weapon's): false when it has
## none, and FieldFx draws the plain ring.
static func ring(fx: FieldFx, it: Dictionary, f: float, w: float) -> bool:
	var p := Vector2(float(it["x"]), float(it["y"]))
	var r: float = float(it["a"])
	match int(float(it["b"])):
		-1:
			_holy(fx, p, r, f, w, HOLY, HOLY_RAYS)
		S_HOLY_BURST:
			_holy(fx, p, r, f, w, FIRE_CORE, BURST_RAYS)
		S_NOVA:
			_nova(fx, p, r, f, w)
		S_WHIRL:
			_whirl(fx, p, r, f, w, 2, DIRK)
		S_SWEEP:
			_whirl(fx, p, r, f, w, 3, STEEL)
		S_HAMMERFALL:
			_quake(fx, p, r, f, w)
		S_FROST_RING:
			_frost(fx, p, r, f, w)
		_:
			return false
	return true


## Holy light: a ring that opens with rays across its rim and motes rising inside it.
static func _holy(fx: FieldFx, p: Vector2, r: float, f: float, w: float, col: Color, rays: int) -> void:
	var fade: float = 1.0 - f
	var rr: float = r * (0.3 + 0.7 * _ease(f))
	fx.draw_circle(p, rr, _rgba(col, FieldFx.OVER_FILL_ALPHA * fade))
	fx.draw_arc(p, rr, 0.0, TAU, 40, _rgba(col, FieldFx.EDGE_ALPHA * fade), 1.5 * w, true)
	var long: bool = rays > HOLY_RAYS
	for k in rays:
		var a: float = TAU * float(k) / float(rays) + 0.26
		var d := Vector2(cos(a), sin(a))
		var inner: float = rr * (0.35 if long and k % 2 == 0 else 0.86)
		fx.draw_line(p + d * inner, p + d * (rr + 4.0), _rgba(col, 0.6 * fade), 1.0 * w)
	for k in 7:
		var q: Vector2 = p + Vector2((_hash01(p, k) - 0.5) * 1.5 * rr, (_hash01(p, k + 9) - 0.5) * rr - 16.0 * f)
		fx.draw_rect(Rect2(q.round(), Vector2(1, 1) * maxf(w, 1.0)), _rgba(Color(1, 1, 1), fade))
	fx.glow(p + Vector2(0.0, -BODY_UP), minf(rr * 0.5, 40.0), _rgba(col, 0.5 * fade))


## A nova: a ring of flame, ragged, a hotter one inside it.
static func _nova(fx: FieldFx, p: Vector2, r: float, f: float, w: float) -> void:
	var fade: float = 1.0 - f
	var rr: float = r * (0.2 + 0.8 * _ease(f))
	fx.draw_circle(p, rr, _rgba(FIRE, FieldFx.OVER_FILL_ALPHA * fade))
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for k in NOVA_POINTS + 1:
		var a: float = TAU * float(k % NOVA_POINTS) / float(NOVA_POINTS)
		var d := Vector2(cos(a), sin(a))
		var lick: float = 1.0 + 0.07 * sin(float(k % NOVA_POINTS) * 2.4 + f * 22.0)
		outer.append(p + d * rr * lick)
		inner.append(p + d * rr * (0.84 - 0.05 * lick))
	fx.draw_polyline(outer, _rgba(FIRE, 0.85 * fade), 2.0 * w, true)
	fx.draw_polyline(inner, _rgba(FIRE_CORE, 0.5 * fade), 1.0 * w, true)
	for k in EMBERS + 5:
		var a2: float = TAU * (float(k) + _hash01(p, k)) / float(EMBERS + 5)
		var q: Vector2 = p + Vector2(cos(a2), sin(a2)) * rr * (0.6 + 0.4 * _hash01(p, k + 5)) + Vector2(0.0, -8.0 * f)
		fx.draw_rect(Rect2(q.round() - Vector2.ONE, Vector2(2, 2)), Color(1.0, 0.75 - 0.35 * f, 0.2, fade))
	fx.glow(p, rr * 0.8, _rgba(FIRE, 0.55 * fade))


## A whirl or a sweep: blades going round her, steel on a faint ring.
static func _whirl(fx: FieldFx, p: Vector2, r: float, f: float, w: float, blades: int, col: Color) -> void:
	var fade: float = 1.0 - f
	var rr: float = r * (0.7 + 0.3 * _ease(f))
	fx.draw_circle(p, rr, _rgba(col, FieldFx.OVER_FILL_ALPHA * fade))
	fx.draw_arc(p, rr, 0.0, TAU, 36, _rgba(col, FieldFx.EDGE_ALPHA_SOFT * fade), 1.0 * w, true)
	var turn: float = TAU * 1.1 * _ease(f)
	for b in blades:
		var lead: float = turn + TAU * float(b) / float(blades)
		crescent(fx, p, rr, lead - TAU * 0.3, lead, CLEAVE_THICK * 0.8, _rgba(col, 0.9 * fade))
		fx.glow(p + Vector2(cos(lead), sin(lead)) * rr, 8.0, _rgba(col, 0.5 * fade))


## Hammerfall: a heavy gold ring and cracks running out through the ground.
static func _quake(fx: FieldFx, p: Vector2, r: float, f: float, w: float) -> void:
	var fade: float = 1.0 - f
	var rr: float = r * (0.3 + 0.7 * _ease(f))
	fx.draw_circle(p, rr, _rgba(GOLD, FieldFx.OVER_FILL_ALPHA * fade))
	fx.draw_arc(p, rr, 0.0, TAU, 36, _rgba(GOLD, FieldFx.EDGE_ALPHA * fade), 3.0 * w, true)
	fx.draw_arc(p, rr * 0.6, 0.0, TAU, 28, _rgba(GOLD, FieldFx.EDGE_ALPHA_SOFT * fade), 1.0 * w, true)
	for k in QUAKE_CRACKS:
		var a: float = TAU * (float(k) + 0.6 * _hash01(p, k)) / float(QUAKE_CRACKS)
		var line := PackedVector2Array()
		for s in 4:
			var u: float = 0.15 + 0.85 * float(s) / 3.0
			var bend: float = (_hash01(p, k * 7 + s) - 0.5) * 0.3
			line.append(p + Vector2(cos(a + bend), sin(a + bend) * 0.85) * rr * u)
		fx.draw_polyline(line, _rgba(Color(1.0, 0.95, 0.75), 0.75 * fade), 1.0 * w)
	if f < 0.3:
		fx.draw_circle(p, 4.0 + 6.0 * (1.0 - f / 0.3), _rgba(Color(1, 1, 1), 0.85 * (1.0 - f / 0.3)))
	fx.glow(p, rr * 0.6, _rgba(GOLD, 0.6 * fade))


## A frost ring: a pale ring set with spikes of ice, glints inside it.
static func _frost(fx: FieldFx, p: Vector2, r: float, f: float, w: float) -> void:
	var fade: float = 1.0 - f * f
	var rr: float = r * (0.25 + 0.75 * _ease(minf(f * 1.6, 1.0)))
	fx.draw_circle(p, rr, _rgba(FROST, FieldFx.OVER_FILL_ALPHA * 1.4 * fade))
	fx.draw_arc(p, rr, 0.0, TAU, 40, _rgba(FROST, FieldFx.EDGE_ALPHA * fade), 1.5 * w, true)
	for k in FROST_SPIKES:
		var a: float = TAU * float(k) / float(FROST_SPIKES) + 0.2
		var d := Vector2(cos(a), sin(a))
		var side := Vector2(-d.y, d.x)
		var tip: Vector2 = p + d * (rr + 5.0 + 4.0 * _hash01(p, k))
		var base: Vector2 = p + d * (rr - 4.0)
		fx.draw_line(base + side * 2.2, tip, _rgba(Color(1, 1, 1), 0.8 * fade), 1.0 * w)
		fx.draw_line(base - side * 2.2, tip, _rgba(FROST, 0.8 * fade), 1.0 * w)
	for k in 10:
		var q: Vector2 = p + Vector2(_hash01(p, k) - 0.5, (_hash01(p, k + 13) - 0.5) * 0.8) * 1.7 * rr
		if fposmod(f * 3.0 + _hash01(p, k + 3), 1.0) < 0.5:
			fx.draw_rect(Rect2(q.round(), Vector2(1, 1) * maxf(w, 1.0)), _rgba(Color(1, 1, 1), fade))
	fx.glow(p, rr * 0.7, _rgba(FROST, 0.4 * fade))


# ---- drops

## The colour of a drop's circle on the ground: fire for a mage's, gold for any other.
static func drop_tint(cls: int) -> Color:
	return FIRE if cls == MAGE else GOLD


## What comes down on a drop row (`[4, x, y, radius, ticks left, the hero's class, 0, 0]`), over the figures: a
## mage's is a burning rock on a slant, any other a shaft of gold with a blade of light sliding down it. The
## circle on the ground is FieldFx's.
static func falling(fx: FieldFx, rows: PackedFloat32Array, o: int, sub: float, w: float) -> void:
	var p := Vector2(rows[o + 1], rows[o + 2])
	var r: float = rows[o + 3]
	var left: float = maxf(rows[o + 4] - sub, 0.0)
	if int(rows[o + 5]) == MAGE:
		if left > FALL_TICKS:
			return
		var up: float = left / FALL_TICKS
		var slant := Vector2(0.42, -1.0) * FALL_PX
		var at: Vector2 = p + slant * up
		var size: float = clampf(r * 0.06, 3.0, 8.0)
		for k in FIRE_PUFFS:
			var back: float = float(k + 1) / float(FIRE_PUFFS)
			fx.draw_circle(at + slant * 0.3 * back, size * (1.0 - 0.7 * back), _rgba(FIRE.lerp(FIRE_COOL, back), 0.8 * (1.0 - back)))
		fx.draw_circle(at, size, Color(0.45, 0.16, 0.08))
		fx.draw_circle(at + Vector2(-0.3, 0.6) * size * 0.4, size * 0.62, FIRE)
		fx.glow(at, size * 5.0, _rgba(FIRE, 0.8))
		return
	var k2: float = clampf(1.0 - left / 8.0, 0.0, 1.0)
	var half: float = lerpf(r * 0.3, 2.0, k2)
	fx.draw_rect(Rect2(p + Vector2(-half, -SHAFT_PX), Vector2(half * 2.0, SHAFT_PX)), _rgba(GOLD, 0.05 + 0.2 * k2))
	fx.draw_line(p + Vector2(0.0, -SHAFT_PX), p, _rgba(FIRE_CORE, 0.25 + 0.6 * k2), 1.0 * w)
	var blade: Vector2 = p + Vector2(0.0, -SHAFT_PX * (1.0 - k2))
	_shape(fx, PackedVector2Array([blade + Vector2(0, 5), blade + Vector2(2.5, -3), blade + Vector2(0, -9), blade + Vector2(-2.5, -3)]), _rgba(Color(1, 1, 1), 0.9))
	fx.glow(blade, 10.0, _rgba(GOLD, 0.8))


## Where a drop has landed (`a` its radius, `c` the class): a mage's bursts in fire, any other in gold with a
## cross of light.
static func impact(fx: FieldFx, it: Dictionary, f: float, w: float) -> void:
	var p := Vector2(float(it["x"]), float(it["y"]))
	var r: float = float(it["a"])
	if int(float(it["c"])) == MAGE:
		fire_burst(fx, p, r, f, w)
		return
	var fade: float = 1.0 - f
	var rr: float = r * (0.4 + 0.6 * _ease(f))
	fx.draw_circle(p, rr, _rgba(GOLD, FieldFx.OVER_FILL_ALPHA * 1.6 * fade))
	fx.draw_arc(p, rr, 0.0, TAU, 28, _rgba(GOLD, FieldFx.EDGE_ALPHA * fade), 2.0 * w, true)
	var arm: float = rr * (0.5 + 0.5 * fade)
	fx.draw_line(p + Vector2(-arm, 0.0), p + Vector2(arm, 0.0), _rgba(FIRE_CORE, 0.8 * fade), 1.5 * w)
	fx.draw_line(p + Vector2(0.0, -arm * 1.3), p + Vector2(0.0, arm * 0.7), _rgba(FIRE_CORE, 0.8 * fade), 1.5 * w)
	if f < 0.3:
		fx.draw_circle(p, 3.0 + 6.0 * (1.0 - f / 0.3), _rgba(Color(1, 1, 1), 0.9 * (1.0 - f / 0.3)))
	fx.glow(p, r * 0.9, _rgba(GOLD, 0.7 * fade * fade))


# ---- the test card (`--fake=arms`)

## Each look on the card begins again after this many ticks, one look CARD_STEP ticks after the one before, so a
## still picture catches them at different moments; a drop on it counts down from CARD_DROP_TICKS.
const CARD_EVERY: int = 10
const CARD_STEP: int = 3
const CARD_DROP_TICKS: int = 24


static func _fan(out: PackedFloat32Array, from: Vector2, n: int, deg: float, reach: float, cls: int, skill: int) -> void:
	for k in n:
		var a: float = deg_to_rad(deg) * (float(k) / float(n - 1) - 0.5)
		out.append_array(PackedFloat32Array([FieldFx.FX_BOLT, from.x, from.y, from.x + cos(a) * reach, from.y + sin(a) * reach, cls, 0.0, skill + 1]))


## Effect rows that show every hero attack round `mid` at tick `tick`: the weapons along the top, the volleys and
## the holy light under them, then the skills' rings, then a meteor and a smite coming down.
static func card(mid: Vector2, tick: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var a: Vector2 = mid + Vector2(0.0, -150.0)
	var b: Vector2 = mid + Vector2(0.0, -75.0)
	var c: Vector2 = mid + Vector2(0.0, 30.0)
	var d: Vector2 = mid + Vector2(0.0, 115.0)
	var looks: Array[PackedFloat32Array] = [
		PackedFloat32Array([FieldFx.FX_SWING, a.x - 215.0, a.y, 0.0, 90.0, 48.0, NOVICE, 0.0]),
		PackedFloat32Array([FieldFx.FX_SWING, a.x - 150.0, a.y, 0.0, 110.0, 72.0, KNIGHT, 0.0]),
		PackedFloat32Array([FieldFx.FX_BOLT, a.x - 60.0, a.y, a.x + 40.0, a.y, MAGE, 40.0, 0.0]),
		PackedFloat32Array([FieldFx.FX_BOLT, a.x + 70.0, a.y, a.x + 210.0, a.y, ARCHER, 0.0, 0.0]),
		PackedFloat32Array(),
		PackedFloat32Array(),
		PackedFloat32Array([FieldFx.FX_RING, b.x + 180.0, b.y, 50.0, -1.0, PRIEST, 0.0, 0.0]),
		PackedFloat32Array([FieldFx.FX_RING, c.x - 200.0, c.y, 45.0, S_NOVA, MAGE, 0.0, 0.0]),
		PackedFloat32Array([FieldFx.FX_RING, c.x - 105.0, c.y, 38.0, S_WHIRL, NOVICE, 0.0, 0.0]),
		PackedFloat32Array([FieldFx.FX_RING, c.x - 10.0, c.y, 40.0, S_SWEEP, KNIGHT, 0.0, 0.0]),
		PackedFloat32Array([FieldFx.FX_RING, c.x + 85.0, c.y, 40.0, S_HAMMERFALL, PALADIN, 0.0, 0.0]),
		PackedFloat32Array([FieldFx.FX_RING, c.x + 180.0, c.y, 42.0, S_FROST_RING, MAGE, 0.0, 0.0]),
		PackedFloat32Array([FieldFx.FX_RING, d.x - 200.0, d.y, 40.0, S_HOLY_BURST, PRIEST, 0.0, 0.0]),
	]
	_fan(looks[4], b + Vector2(-215.0, 0.0), 12, 120.0, 110.0, ARCHER, S_VOLLEY)
	_fan(looks[5], b + Vector2(-60.0, 0.0), 5, 30.0, 150.0, ARCHER, S_PIN)
	for k in looks.size():
		if posmod(tick + k * CARD_STEP, CARD_EVERY) == 0:
			out.append_array(looks[k])
	for k in 2:
		var left: float = float(CARD_DROP_TICKS - posmod(tick + k * 9, CARD_DROP_TICKS))
		out.append_array(PackedFloat32Array([FieldFx.FX_DROP, d.x - 60.0 + 120.0 * k, d.y, 45.0 - 10.0 * k, left, MAGE if k == 0 else PALADIN, 0.0, 0.0]))
	return out

