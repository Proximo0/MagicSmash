class_name ArenaDrawArcana
extends RefCounted
## Arena: what DIES IRAE, THE TOWER and JUDGEMENT put on screen. Static helpers; `a` is the Arena that owns the state.
## DIES IRAE is white-gold lightning that never fades along a chain and a pillar of light on a slain foe; THE TOWER's
## returning charge is a gold glint over her and a flash in her HUD pip; JUDGEMENT's rise is a column of gold light.

const GOLD := Color("ffd45a")
const PALE := Color("fff6d0")
const DEEP := Color("c98a1a")
## DIES IRAE's bolt hangs this long (a plain chain lightning hangs 0.14 s), s.
const DIES_LIFE := 0.22
## A slain foe's pillar of light, s; JUDGEMENT's, s.
const SLAY_LIFE := 0.32
const JUDGE_LIFE := 0.8
## A slain foe's column is this many times as wide as a level-up's.
const SLAY_WIDE := 1.8
## JUDGEMENT's column is this many times as wide as a level-up's.
const JUDGE_WIDE := 3.0
## THE TOWER's glint hangs this high over her, px, and its HUD pip flashes this long, s.
const TOWER_GLINT := 42.0
const PIP_FLASH := 0.7

## slot -> Arena.time when THE TOWER last gave that wizard a charge back (HUD pip flash; ArenaHud reads it).
static var tower_flash := {}
## Arena.time of the last JUDGEMENT rise (its nova's screen wash is gold, small, and the column leads).
static var judge_time := -10.0


## DIES IRAE's jumps: gold-white bolts, every segment as bright as the first, a spark flaring at each foe it strikes.
static func dies_bolt(a: Arena, pts: PackedVector2Array) -> void:
	a.fx.bolt(pts, GOLD, DIES_LIFE, true)
	for pt in pts:
		a.fx.flash(pt, 7.0, PALE, DIES_LIFE)
		a.fx.burst(pt, 3, 70.0, 0.22, 1.0, Color.WHITE, GOLD, true)
	Sfx.play("zap", -4.0, a._fx_rng.randf_range(0.8, 0.95), 0.05)


## A plain foe slain: white-gold light falls on it from above and it breaks apart in gold shards; a heavy toll.
static func dies_slay(a: Arena, pos: Vector2) -> void:
	a.fx.pillars.append([pos + Vector2(0, 2), SLAY_LIFE, SLAY_LIFE, GOLD, SLAY_WIDE])
	a.fx.flash(pos + Vector2(0, -4), 18.0, PALE, 0.2)
	a.fx.ring(pos, 2.0, 20.0, 0.3, GOLD, 2.0)
	for i in 14:
		var d := Vector2.from_angle(a._fx_rng.randf() * TAU)
		a.fx.spawn(pos + Vector2(0, -3), d * a._fx_rng.randf_range(40.0, 110.0) + Vector2(0, -30), a._fx_rng.randf_range(0.3, 0.55),
			2.0, PALE, DEEP, true, 2.0, 220.0)
	Sfx.play("gong", -9.0, 1.5, 0.04)
	Sfx.play("explode", -8.0, a._fx_rng.randf_range(0.55, 0.7), 0.04)
	a._add_shake(2.0)


## THE TOWER gives a charge back: a bolt of gold lightning strikes over her, sparks fall on her, and her HUD pip flashes.
static func tower_refill(a: Arena, pos: Vector2, slot: int, _held: int) -> void:
	var top := pos + Vector2(a._fx_rng.randf_range(-4.0, 4.0), -TOWER_GLINT)
	a.fx.bolt(PackedVector2Array([top, top.lerp(pos, 0.5) + Vector2(3, 0), pos + Vector2(0, -2)]), GOLD, 0.4, true)
	a.fx.flash(pos, 22.0, PALE, 0.3)
	a.fx.flash(top, 10.0, GOLD, 0.3)
	a.fx.pillars.append([pos + Vector2(0, 2), 0.3, 0.3, GOLD])
	a.fx.ring(pos + Vector2(0, 6), 2.0, 16.0, 0.3, GOLD, 1.0)
	for i in 8:
		a.fx.spawn(pos + Vector2(a._fx_rng.randf_range(-6.0, 6.0), -TOWER_GLINT * 0.7), Vector2(a._fx_rng.randf_range(-20.0, 20.0), 50.0),
			a._fx_rng.randf_range(0.3, 0.5), 1.0, Color.WHITE, GOLD, true, 1.0)
	Sfx.play("charge", -4.0, 1.25, 0.05)
	Sfx.play("zap", -8.0, 1.3, 0.05)
	a.fx.text(pos + Vector2(0, -TOWER_GLINT - 10.0), "+NOVA", GOLD, 1.0, 1)
	tower_flash[slot] = a.time


## The screen wash of a nova: the wizard's colour, or a faint gold one when JUDGEMENT's rise made the blast.
static func nova_wash(a: Arena, col: Color) -> Color:
	if absf(a.time - judge_time) < 0.05:
		return Color(GOLD.r, GOLD.g, GOLD.b, 0.2)
	return Color(col.r, col.g, col.b, 0.55)


## How lit a wizard's newest nova pip is, 1 at the charge and 0 after PIP_FLASH s (ArenaHud.vitals).
static func pip_flash(a: Arena, slot: int) -> float:
	var t: float = tower_flash.get(slot, -10.0)
	if t > a.time:
		return 0.0 # an older arena's clock
	return clampf(1.0 - (a.time - t) / PIP_FLASH, 0.0, 1.0)


## JUDGEMENT: a wizard rises in a pillar of gold light with rings opening on the floor; the nova's blast follows.
static func judgement_rise(a: Arena, pos: Vector2, _slot: int) -> void:
	judge_time = a.time
	a.fx.pillars.append([pos + Vector2(0, 2), JUDGE_LIFE, JUDGE_LIFE, GOLD, JUDGE_WIDE])
	a.fx.pillars.append([pos + Vector2(0, 2), JUDGE_LIFE * 0.6, JUDGE_LIFE * 0.6, PALE, JUDGE_WIDE * 0.5])
	a.fx.flash(pos + Vector2(0, -8), 26.0, PALE, 0.3)
	a.fx.ring(pos, 2.0, 34.0, 0.5, GOLD, 2.0)
	a.fx.ring(pos, 2.0, 22.0, 0.7, PALE, 1.0)
	for i in 16:
		a.fx.spawn(pos + Vector2(a._fx_rng.randf_range(-10.0, 10.0), a._fx_rng.randf_range(-2.0, 3.0)),
			Vector2(0, a._fx_rng.randf_range(-110.0, -40.0)), a._fx_rng.randf_range(0.5, 0.9), 1.0, Color.WHITE, GOLD, true, 1.0)
	Sfx.play("bell_toll", -3.0, 1.1)
	Sfx.play("revive", -4.0, 1.2)
