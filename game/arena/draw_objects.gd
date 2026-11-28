class_name ArenaDrawObjects
extends RefCounted
## Arena: the World's spell objects (snapshot()["o"], World.O_FLOATS floats each: WorldCastBlades). Today every one
## is a spirit blade: a small spectral sword circling its wizard point first, a fading wake behind it along its ring
## and a soft glow round it; its guard wears her seat's colour. DANSE MACABRE's blades are the grown form of the
## same sword, and its outer ring is paler and turns the other way. A blade an ORBIT lent blinks in the lend's last
## seconds. A cut (the row's t starts again) shines the blade white, throws sparks along its path and rings a short
## "shing" over the hit the World's EV_HIT already shows.
## Static helpers: `a` is the Arena that owns the state. Each wizard's view dict keeps her blades' last t, the first
## blade's angle and the turn rate measured from them, so a client draws the blades turning between snapshots.

## A row's columns (World.O_FLOATS: kind, owner, x, y, a, b, t, evolved).
const O_KIND := 0
const O_OWNER := 1
const O_X := 2
const O_Y := 3
const O_A := 4
const O_B := 5
const O_T := 6
const O_EVO := 7
## A blade's length, px, and DANSE MACABRE's; the px its wake trails behind it along the ring, and in how many
## lines it is drawn (the one next to the blade two px thick).
const BLADE_LEN := 10.0
const BLADE_LEN_EVO := 13.0
const WAKE := 14.0
const WAKE_EVO := 20.0
const WAKE_PARTS := 3
## The wake's and the glow's strength, and the glow's size, px.
const WAKE_ALPHA := 0.7
const GLOW_ALPHA := 0.4
const GLOW_R := 9.0
const GLOW_R_EVO := 10.0
## The glow breathes: by this share, this fast (rad/s), each blade out of step with the next.
const SHIMMER := 0.25
const SHIMMER_HZ := 9.0
## How far the outer ring's colour goes toward white, and the faint path each ring leaves (dots round it, their
## alpha).
const OUTER_PALE := 0.35
const PATH_DOTS := 24
const PATH_ALPHA := 0.18
## Seconds a blade shines after a cut, and the cut's sparks: how many, how fast along the blade's path (px/s).
const GLINT := 0.12
const CUT_SPARKS := 3
const CUT_SPEED := 110.0
## The cut's "shing": the rune shield's old whoosh-ping, high and quiet, at most one every CUT_GAP s.
const CUT_DB := -10.0
const CUT_PITCH := Vector2(1.4, 1.75)
const CUT_GAP := 0.08
## Seconds left of an ORBIT's lend under which its blades blink, and how fast.
const LEND_BLINK := 2.0
const BLINK_HZ := 10.0
## The longest a blade is drawn turned ahead of its last snapshot, s (a client between snapshots), and the fastest
## turn rate believed, rad/s.
const LEAD_MAX := 0.1
const TURN_MAX := 30.0


## Reads the snapshot's objects (ArenaViewSync, after the wizards' rows): a blade whose t started again cut since the
## last snapshot and flashes; each wizard's turn rate is measured from her first blade.
static func sync(a: Arena) -> void:
	var i := 0
	while i < a.vo.size():
		var owner := int((a.vo[i] as PackedFloat32Array)[O_OWNER])
		var j := i
		while j < a.vo.size() and int((a.vo[j] as PackedFloat32Array)[O_OWNER]) == owner:
			j += 1
		_sync_owner(a, owner, i, j)
		i = j
	# A wizard whose blades are gone forgets them: her next ring starts fresh.
	for p: Dictionary in a.vp.values():
		if p.has("o_t") and not _has_rows(a, int(p.slot)):
			p.erase("o_t")
			p.erase("o_a")


## Rows `from` .. `to` - 1 of a.vo are wizard `owner`'s, first ring then second.
static func _sync_owner(a: Arena, owner: int, from: int, to: int) -> void:
	var p: Dictionary = a.vp.get(owner, {})
	if p.is_empty():
		return
	var was: PackedFloat32Array = p.get("o_t", PackedFloat32Array())
	var now := PackedFloat32Array()
	var b1 := float((a.vo[from] as PackedFloat32Array)[O_B])
	for k: int in range(from, to):
		var row: PackedFloat32Array = a.vo[k]
		var t := row[O_T]
		now.append(t)
		var before := was[k - from] if k - from < was.size() else -1.0
		if t >= 0.0 and (before < 0.0 or t < before):
			var outer := row[O_B] > b1 + 0.01
			var ang := row[O_A]
			_cut(a, Vector2(row[O_X], row[O_Y]), Vector2.from_angle(ang + (-PI if outer else PI) * 0.5), _blade_color(a, owner, outer))
	p["o_t"] = now
	# The turn rate, from the first blade's angle (it turns with her first ring; the second turns the other way).
	var ang0 := float((a.vo[from] as PackedFloat32Array)[O_A])
	if p.has("o_a") and a.time > float(p.get("o_at", a.time)):
		var rate := wrapf(ang0 - float(p.o_a), -PI, PI) / (a.time - float(p.o_at))
		p["o_w"] = lerpf(float(p.get("o_w", rate)), clampf(rate, -TURN_MAX, TURN_MAX), 0.5)
	p["o_a"] = ang0
	p["o_at"] = a.time


static func _has_rows(a: Arena, slot: int) -> bool:
	for row: PackedFloat32Array in a.vo:
		if int(row[O_OWNER]) == slot:
			return true
	return false


## A cut at `at`: a blink, sparks thrown along the blade's path `f`, and the "shing".
static func _cut(a: Arena, at: Vector2, f: Vector2, col: Color) -> void:
	a.fx.flash(at, GLOW_R, col.lerp(Color.WHITE, 0.5), 0.08)
	for _k: int in CUT_SPARKS:
		var v := f * a._fx_rng.randf_range(CUT_SPEED * 0.6, CUT_SPEED) + Vector2.from_angle(a._fx_rng.randf() * TAU) * 20.0
		a.fx.spawn(at, v, a._fx_rng.randf_range(0.1, 0.18), 1.0, Color.WHITE, col, true, 5.0)
	Sfx.play("orbit", CUT_DB, a._fx_rng.randf_range(CUT_PITCH.x, CUT_PITCH.y), CUT_GAP)


## The spell's colour for `owner`'s blades (a class skin's when one dresses them), paler on the outer ring.
static func _blade_color(a: Arena, owner: int, outer: bool) -> Color:
	var col := ArenaDrawFx._spell_color(a, World.SP_BLADES, owner)
	return col.lerp(Color.WHITE, OUTER_PALE) if outer else col


## The wizards' layer, under the wizards: every blade, with its ring's faint path, its wake and its glow.
static func draw(a: Arena, ci: CanvasItem) -> void:
	var i := 0
	while i < a.vo.size():
		var first: PackedFloat32Array = a.vo[i]
		var owner := int(first[O_OWNER])
		var j := i
		while j < a.vo.size() and int((a.vo[j] as PackedFloat32Array)[O_OWNER]) == owner:
			j += 1
		if int(first[O_KIND]) == World.O_BLADE:
			_draw_ring(a, ci, owner, i, j)
		i = j


## Wizard `owner`'s blades, rows `from` .. `to` - 1 of a.vo.
static func _draw_ring(a: Arena, ci: CanvasItem, owner: int, from: int, to: int) -> void:
	var p: Dictionary = a.vp.get(owner, {})
	var first: PackedFloat32Array = a.vo[from]
	var b1 := first[O_B]
	# Her ring's centre as the World has it, moved to where her wizard is drawn (a client smooths her walk).
	var centre := Vector2(first[O_X], first[O_Y]) - Vector2.from_angle(first[O_A]) * b1
	var lead := 0.0
	var rate := 0.0
	if not p.is_empty():
		centre += (p.pos as Vector2) - (p.target as Vector2)
		lead = clampf(a.time - float(p.get("o_at", a.time)), 0.0, LEAD_MAX)
		rate = float(p.get("o_w", 0.0))
	# The blades an ORBIT lent are the last of her first ring while the lend runs; they blink as it ends.
	var lend := float(p.get("lend", 0.0))
	var lent := int(Tuning.shared().orbit_blades) if lend > 0.0 else 0
	var ring1 := 0
	while from + ring1 < to and (a.vo[from + ring1] as PackedFloat32Array)[O_B] <= b1 + 0.01:
		ring1 += 1
	var blink := lend > 0.0 and lend < LEND_BLINK and int(a.time * BLINK_HZ) % 2 == 1
	var shown := {}
	for k: int in range(from, to):
		var row: PackedFloat32Array = a.vo[k]
		var outer := k - from >= ring1
		if blink and not outer and k - from >= ring1 - lent:
			continue
		var b := row[O_B]
		if not shown.has(outer):
			shown[outer] = true
			_draw_path(ci, centre, b, _blade_color(a, owner, outer))
		var sgn := -1.0 if outer else 1.0
		var ang := row[O_A] + sgn * rate * lead
		_draw_blade(a, ci, owner, centre, b, ang, sgn, row[O_T], row[O_EVO] > 0.5, outer)


## A ring's faint path: dots round it, so the reach of the blades reads even between them.
static func _draw_path(ci: CanvasItem, centre: Vector2, r: float, col: Color) -> void:
	var c := Color(col, PATH_ALPHA)
	for d: int in PATH_DOTS:
		var at := centre + Vector2.from_angle(d * TAU / PATH_DOTS) * r
		Sprites.rect(ci, Rect2(at.floor(), Vector2.ONE), c)


## One blade at angle `ang` on the ring of radius `b` round `centre`, turning `sgn` (1: the first ring's way), `t`
## seconds after its last cut (-1: none yet): its wake, its glow, then the sword, point first, its guard and pommel
## in her seat's colour.
static func _draw_blade(a: Arena, ci: CanvasItem, owner: int, centre: Vector2, b: float, ang: float, sgn: float,
		t: float, evo: bool, outer: bool) -> void:
	var col := _blade_color(a, owner, outer)
	var at := centre + Vector2.from_angle(ang) * b
	var f := Vector2.from_angle(ang + sgn * PI * 0.5) # the way it moves: point first
	var s := Vector2.from_angle(ang) # outward
	var shine := clampf(1.0 - t / GLINT, 0.0, 1.0) if t >= 0.0 else 0.0
	var n := BLADE_LEN_EVO if evo else BLADE_LEN
	# The wake: WAKE_PARTS short lines along the ring behind its pommel, each fainter than the last, the first two px
	# thick, white just after a cut.
	var wake := WAKE_EVO if evo else WAKE
	var wc := col.lerp(Color.WHITE, 0.25 + 0.6 * shine)
	var from := centre + Vector2.from_angle(ang - sgn * n * 0.35 / b) * b
	for d: int in WAKE_PARTS:
		var k := 1.0 - float(d) / float(WAKE_PARTS)
		var to := centre + Vector2.from_angle(ang - sgn * (n * 0.35 + wake * float(d + 1) / WAKE_PARTS) / b) * b
		var c := Color(wc, minf(1.0, WAKE_ALPHA * k * (1.0 + shine)))
		Sprites.line(ci, from, to, c)
		if d == 0:
			Sprites.line(ci, from - s, to - s, Color(c, c.a * 0.6))
		from = to
	var shimmer := 1.0 + SHIMMER * sin(a.time * SHIMMER_HZ + ang * 3.0)
	Sprites.glow(ci, at, (GLOW_R_EVO if evo else GLOW_R) + 4.0 * shine, Color(col, GLOW_ALPHA * shimmer + 0.3 * shine))
	var tip := at + f * (n * 0.55)
	var hilt := at - f * (n * 0.2)
	var pommel := at - f * (n * 0.45)
	# The pixel beside a line's pixel shares an edge with it (a diagonal one would make a checkerboard).
	var side := Vector2(0, 1) if absf(f.x) >= absf(f.y) else Vector2(1, 0)
	if side.dot(s) < 0.0:
		side = -side
	var dark := Color(col.darkened(0.65), 0.8)
	var seat := G.player_color(owner).lerp(Color.WHITE, 0.25)
	# A dark line round the sword, then its body two px wide: the spell's colour, its outer edge white.
	Sprites.line(ci, pommel, tip, dark, 1)
	Sprites.line(ci, hilt, tip, col.lerp(Color.WHITE, 0.35 + 0.65 * shine))
	Sprites.line(ci, hilt + side, tip - f * 1.5 + side, Color.WHITE.lerp(col, 0.2 * (1.0 - shine)))
	Sprites.rect(ci, Rect2(tip.floor(), Vector2.ONE), Color.WHITE)
	var guard := 2.5 if evo else 2.0
	Sprites.line(ci, hilt - s * guard, hilt + s * guard, seat)
	Sprites.line(ci, pommel, hilt - f, dark.lightened(0.2))
	Sprites.rect(ci, Rect2(pommel.floor(), Vector2.ONE), seat)
