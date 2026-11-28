extends TestCase
## THE STAR and THE EMPRESS get a look of their own (job C6). THE STAR's missiles on a bolt cast fly at foes of their
## own, nearest first, and the snapshot marks them (and only them); a chain's added jumps and a cast she added to are
## marked in their events. THE EMPRESS's area events and circle rows carry the size without her beside the size with
## her, a splinter says when it flies the stretch she added, and she is dealt only to a wizard who holds an area spell
## (the bots plan by the same rule). The arena's floating words stack by their real widths and keep off the wizards,
## an empty seat draws nothing in the HUD, and a run with both cards hashes alike from one seed.

const DT := 1.0 / 60.0
## THE EMPRESS's area by level (content list § 39).
const EMPRESS_AREA: Array[float] = [1.0, 1.1, 1.2, 1.3]
## The bolt spells, plain and evolved: every one sends THE STAR's missile at a foe of its own.
const BOLT_SPELLS: Array[int] = [World.SP_ARCANE, World.SP_FIRE, World.SP_FROST, World.SP_STAR, World.SP_BONE]


## A world past its intro with `n` wizards at fixed spots apart, unhurtable.
func _world(n: int = 1) -> World:
	var slots: Array = []
	for i: int in range(n):
		slots.append(i)
	var w := World.new(slots, 11, Tuning.new())
	w.phase = World.PH_FIGHT
	for i: int in range(n):
		var p: World.Player = w.players[i]
		p.pos = Vector2(300 + i * 200, 240)
		p.invuln = 999.0
	w._plist.assign(w.players.values())
	return w


## A tough orc that has walked in, its hit point (where a shot is tested against it) at `hit`.
func _orc_at(w: World, hit: Vector2) -> World.Enemy:
	var e: World.Enemy = w.spawn_enemy(World.ORC, 0, hit)
	e.entering = false
	e.hp = 100000.0
	e.maxhp = 100000.0
	e.pos = hit + Vector2(0, e.r * 0.8)
	return e


## Where a shot aims to hit `e` (WorldCastBolts._update_shots tests a hit there).
func _hit_point(e: World.Enemy) -> Vector2:
	return e.pos + Vector2(0, -e.r * 0.8)


## Where wizard `p` casts from along `dir` (WorldCasting._cast's staff tip).
func _tip(p: World.Player, dir: Vector2) -> Vector2:
	return p.pos + Vector2(0, -7) + dir * WorldCasting.STAFF_REACH


func _codes(evs: Array, code: int) -> Array:
	return evs.filter(func(ev: Array) -> bool: return int(ev[0]) == code)


func _stars(w: World) -> Array:
	return w.shots.filter(func(s: World.Shot) -> bool: return s.star)


func _owns(w: World) -> Array:
	return w.shots.filter(func(s: World.Shot) -> bool: return not s.star)


## True when shot `s` flies from `tip` straight at `e`'s hit point.
func _flies_at(s: World.Shot, tip: Vector2, e: World.Enemy) -> bool:
	return s.vel.normalized().dot((_hit_point(e) - tip).normalized()) > 0.99999


# ------------------------------------------------------------------------------------ THE STAR: foes of their own --

func test_the_star_s_bolts_fly_at_foes_of_their_own_nearest_first() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.STAR] = 2
	var tip := _tip(p, Vector2.RIGHT)
	# The nearest foe is on the volley's own line: the fireball's. Then one below, one behind, one further up.
	_orc_at(w, tip + Vector2(30, 0))
	var below := _orc_at(w, tip + Vector2(0, 50))
	var behind := _orc_at(w, tip + Vector2(-90, 0))
	var up := _orc_at(w, tip + Vector2(0, -120))
	w._build_grid()
	w.shots.clear()
	WorldCasting._cast(w, p, World.SP_FIRE, 1, 0, Vector2.RIGHT)
	assert_eq(w.shots.size(), 3, "a fireball and THE STAR II's two")
	var own := _owns(w)
	var star := _stars(w)
	assert_eq(own.size(), 1, "one bolt of the spell's own")
	assert_eq(star.size(), 2, "two of THE STAR's")
	assert_near((own[0] as World.Shot).vel.angle(), 0.0, 0.000001, "the spell's own bolt flies along the aim")
	assert_true(_flies_at(star[0], tip, below), "the first missile flies at the nearest foe the fireball is not aimed at")
	assert_true(_flies_at(star[1], tip, behind), "the second at the next nearest")
	assert_false(_flies_at(star[0], tip, up) or _flies_at(star[1], tip, up), "the third foe out is nobody's")


func test_every_bolt_spell_sends_the_star_s_missile_at_a_foe_of_its_own() -> void:
	for sp: int in BOLT_SPELLS:
		for evo: int in [0, 1]:
			var w := _world()
			var p: World.Player = w.players[0]
			p.upgrades[Upgrades.STAR] = 1
			var tip := _tip(p, Vector2.RIGHT)
			_orc_at(w, tip + Vector2(40, 0))
			var aside := _orc_at(w, tip + Vector2(-20, 60))
			w._build_grid()
			var lv := 1 if evo == 0 else Spells.MAX_LEVEL
			WorldCasting._cast(w, p, sp, lv, evo, Vector2.RIGHT)
			var name := "%s evo %d" % [Spells.spell_name(sp), evo]
			assert_eq(w.shots.size(), Spells.count(sp, lv, evo) + 1, name)
			var star := _stars(w)
			assert_eq(star.size(), 1, name + ": one missile of THE STAR's")
			assert_true(not star.is_empty() and _flies_at(star[0], tip, aside), name + ": it flies at the foe aside")


func test_the_star_s_missile_never_seeks_a_foe_off_the_screen_above_or_below() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.STAR] = 1
	var tip := _tip(p, Vector2.RIGHT)
	_orc_at(w, tip + Vector2(40, 0))
	var far := _orc_at(w, tip + Vector2(30, w.tune.star_seek_height + 10.0))
	w._build_grid()
	WorldCasting._cast(w, p, World.SP_FIRE, 1, 0, Vector2.RIGHT)
	for s: World.Shot in _stars(w):
		assert_true(not _flies_at(s, tip, far), "no missile dives at the foe below the view")
	assert_eq(_stars(w).size(), 1, "the missile joins the fan instead")


func test_with_no_other_foe_in_reach_the_star_s_bolt_flies_in_the_fan() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.STAR] = 1
	var tip := _tip(p, Vector2.RIGHT)
	# The fireball's own foe, and one just past THE STAR's seeking range: nobody else to seek.
	_orc_at(w, tip + Vector2(40, 0))
	_orc_at(w, tip + Vector2(0, w.tune.star_seek_range + 4.0))
	w._build_grid()
	WorldCasting._cast(w, p, World.SP_FIRE, 1, 0, Vector2.RIGHT)
	assert_eq(w.shots.size(), 2)
	# Today's fan of two: half a spread either side of the aim.
	var half := Spells.stat(World.SP_FIRE, "spread") * 0.5
	var angles: Array[float] = []
	for s: World.Shot in w.shots:
		angles.append(s.vel.angle())
	angles.sort()
	assert_near(angles[0], -half, 0.000001, "the fan's upper bolt")
	assert_near(angles[1], half, 0.000001, "the fan's lower bolt")
	assert_eq(_stars(w).size(), 1, "the fan's added bolt is still THE STAR's")
	# With nobody at all: the same fan.
	var bare := _world()
	bare.players[0].upgrades[Upgrades.STAR] = 1
	WorldCasting._cast(bare, bare.players[0], World.SP_FIRE, 1, 0, Vector2.RIGHT)
	var bare_angles: Array[float] = []
	for s: World.Shot in bare.shots:
		bare_angles.append(s.vel.angle())
	bare_angles.sort()
	assert_eq(bare_angles, angles, "an empty arena fans as before")


func test_the_snapshot_marks_the_star_s_shots_and_only_them() -> void:
	var w := _world(2)
	for slot: int in [0, 1]:
		var p: World.Player = w.players[slot]
		p.upgrades[Upgrades.STAR] = 1 if slot == 0 else 0
		var tip := _tip(p, Vector2.RIGHT)
		_orc_at(w, tip + Vector2(40, 0))
		_orc_at(w, tip + Vector2(0, 60))
	w._build_grid()
	for slot: int in [0, 1]:
		WorldCasting._cast(w, w.players[slot], World.SP_FROST, 1, 0, Vector2.RIGHT)
	var sh: PackedFloat32Array = w.snapshot()["s"]
	var marked := {0: 0, 1: 0}
	var plain := {0: 0, 1: 0}
	var i := 0
	while i + 6 <= sh.size():
		var col := int(sh[i + 5])
		var slot := col & World.SHOT_SLOT_MASK
		if col & World.SHOT_STAR != 0:
			marked[slot] += 1
		else:
			plain[slot] += 1
		assert_eq(col & World.SHOT_WIDE, 0, "no splinter flies here")
		i += 6
	assert_eq(sh.size(), w.shots.size() * 6, "the shot rows keep their width")
	var own := Spells.count(World.SP_FROST, 1, 0)
	assert_eq(marked[0], 1, "THE STAR's shard is marked")
	assert_eq(plain[0], own, "the fan's own shards are not")
	assert_eq(marked[1], 0, "a wizard without THE STAR has no marked shot")
	assert_eq(plain[1], own)


func test_a_cast_she_added_to_and_a_chain_s_added_jumps_are_marked() -> void:
	# EV_CAST: the staff's glint.
	for m: int in [0, 1]:
		var w := _world()
		var p: World.Player = w.players[0]
		p.upgrades[Upgrades.STAR] = m
		w.take_events()
		WorldCasting._cast(w, p, World.SP_ARCANE, 1, 0, Vector2.RIGHT)
		var casts := _codes(w.take_events(), World.EV_CAST)
		assert_eq(casts.size(), 1)
		assert_eq(int(casts[0][4]), p.slot + (World.CAST_STAR if m > 0 else 0), "EV_CAST's b with THE STAR %d" % m)
	# EV_ZAP: a line of foes 20 px apart, more than any chain here strikes.
	for m: int in [0, 1, 2]:
		var w := _world()
		var p: World.Player = w.players[0]
		p.upgrades[Upgrades.STAR] = m
		var tip := _tip(p, Vector2.RIGHT)
		for k: int in range(8):
			_orc_at(w, tip + Vector2(20 + k * 20, 0))
		w._build_grid()
		w.take_events()
		WorldCasting._cast(w, p, World.SP_STORM, 1, 0, Vector2.RIGHT)
		var zaps := _codes(w.take_events(), World.EV_ZAP)
		assert_eq(zaps.size(), 1)
		var pts: PackedVector2Array = zaps[0][3]
		assert_eq(pts.size() - 1, Spells.count(World.SP_STORM, 1, 0) + m, "the jumps struck")
		assert_eq(int(zaps[0][4]) & World.SHOT_SLOT_MASK, p.slot, "the slot")
		assert_eq(int(zaps[0][4]) / World.ZAP_STAR, m, "the jumps at the chain's end that THE STAR added")
	# A chain that ran out of foes before her jumps: none of hers to draw.
	var short := _world()
	var q: World.Player = short.players[0]
	q.upgrades[Upgrades.STAR] = 2
	for k: int in range(2):
		_orc_at(short, _tip(q, Vector2.RIGHT) + Vector2(20 + k * 20, 0))
	short._build_grid()
	short.take_events()
	WorldCasting._cast(short, q, World.SP_STORM, 1, 0, Vector2.RIGHT)
	assert_eq(int(_codes(short.take_events(), World.EV_ZAP)[0][4]), q.slot, "two foes: the spell's own jumps only")


# ---------------------------------------------------------------------------------- THE EMPRESS: both sizes --

## Reads an area event's b: [the b as it always was, the size without THE EMPRESS in whole px (0: she did not widen it)].
func _band(b: int) -> Array[int]:
	return [b % World.AREA_PLAIN, b / World.AREA_PLAIN]


func test_the_empress_s_events_carry_the_size_without_her_and_with_her() -> void:
	for lv: int in range(EMPRESS_AREA.size()):
		var area: float = EMPRESS_AREA[lv]
		var w := _world(2)
		var p: World.Player = w.players[1]
		p.upgrades[Upgrades.EMPRESS] = lv
		if lv == 0:
			p.upgrades.erase(Upgrades.EMPRESS)
		var at := Vector2(300, 150)
		w._build_grid()
		w.take_events()
		# A blast: a the radius with her, b the slot and the radius without her.
		var blast := Spells.stat(World.SP_FIRE, "blast")
		WorldCastBolts._explode(w, WorldCastBolts._shot(w, 1, World.SP_FIRE, 0, at, Vector2(200, 0), 1.0, 0))
		var ev: Array = _codes(w.take_events(), World.EV_EXPLODE)[0]
		assert_eq(int(ev[3]), int(blast * area), "the blast's radius with her (lv %d)" % lv)
		assert_eq(_band(int(ev[4])), [1, int(blast) if lv > 0 else 0], "the blast's b (lv %d)" % lv)
		# COMET RAIN's frost burst.
		var burst := Spells.evo_value(World.SP_STAR, "burst", 1, 0.0)
		var star := WorldCastBolts._shot(w, 1, World.SP_STAR, 1, at, Vector2(175, 0), 3.0, 0)
		WorldCastBolts._frost_burst(w, star, _orc_at(w, at))
		ev = _codes(w.take_events(), World.EV_FROST)[0]
		assert_near(float(ev[3]), burst * area, 0.0001, "the burst's radius with her (lv %d)" % lv)
		assert_eq(_band(int(ev[4])), [1 if lv > 0 else 0, int(burst) if lv > 0 else 0], "the burst's b (lv %d)" % lv)
		# A rune circle and a candle light, in their events and in the snapshot's circle rows.
		for sp: int in [World.SP_RUNE, World.SP_CANDLE]:
			w.runes.clear()
			WorldCasting._cast(w, p, sp, 1, 0, Vector2.RIGHT)
			var plain := Spells.level_value(sp, "r", 1, 0)
			var kind := Spells.CIRCLE_CANDLE if sp == World.SP_CANDLE else Spells.CIRCLE_RUNE
			ev = _codes(w.take_events(), World.EV_RUNE)[0]
			assert_near(float(ev[3]), plain * area, 0.0001, "%s's radius with her" % Spells.spell_name(sp))
			assert_eq(_band(int(ev[4])), [1 + 16 * kind, int(plain) if lv > 0 else 0], "%s's b (lv %d)" % [Spells.spell_name(sp), lv])
			var rn: PackedFloat32Array = w.snapshot()["r"]
			assert_eq(rn.size(), World.RUNE_FLOATS, "the circle row keeps its width")
			assert_near(rn[2], plain * area, 0.0001, "the row's radius")
			assert_eq(_band(int(rn[5])), [1, int(plain) if lv > 0 else 0], "the row's owner column (lv %d)" % lv)
		# A sweep: a = Vector3(angle, reach with her, half arc), b the slot and the reach without her.
		var reach := Spells.stat(World.SP_CLEAVE, "r")
		WorldCasting._cast(w, p, World.SP_CLEAVE, 1, 0, Vector2.RIGHT)
		ev = _codes(w.take_events(), World.EV_SWEEP)[0]
		assert_near((ev[3] as Vector3).y, reach * area, 0.0001, "the sweep's reach with her")
		assert_eq(_band(int(ev[4])), [1, int(reach) if lv > 0 else 0], "the sweep's b (lv %d)" % lv)


func test_a_splinter_says_when_it_flies_the_stretch_she_added() -> void:
	for lv: int in [0, 3]:
		var w := _world()
		var p: World.Player = w.players[0]
		if lv > 0:
			p.upgrades[Upgrades.EMPRESS] = lv
		var at := Vector2(300, 250)
		var first := _orc_at(w, at)
		var spear := WorldCastBolts._shot(w, 0, World.SP_BONE, 1, at, Vector2(Spells.stat(World.SP_BONE, "speed"), 0), 5.0,
			Spells.PIERCE_ALL)
		w._build_grid()
		WorldCastBolts._shot_hit(w, spear, first)
		var splinters: Array = w.shots.filter(func(x: World.Shot) -> bool: return x.splinter)
		assert_false(splinters.is_empty())
		for x: World.Shot in splinters:
			assert_near(x.wide, Spells.SPLINTER_LIFE * (EMPRESS_AREA[lv] - 1.0), 0.000001, "the flight she added (lv %d)" % lv)
		w.shots = splinters
		var seen_wide := false
		var seen_plain := false
		for _i: int in range(int(Spells.SPLINTER_LIFE * 1.3 / DT) + 2):
			var sh: PackedFloat32Array = w.snapshot()["s"]
			if sh.size() >= 6:
				if int(sh[5]) & World.SHOT_WIDE != 0:
					seen_wide = true
				else:
					assert_false(seen_wide, "a splinter came back from her stretch")
					seen_plain = true
			w._build_grid()
			WorldCastBolts._update_shots(w, DT)
			w.shots = w.shots.filter(func(x: World.Shot) -> bool: return not x.dead)
		assert_true(seen_plain, "the splinter's own flight")
		assert_eq(seen_wide, lv > 0, "the stretch she added (lv %d)" % lv)


func test_the_band_bits_are_nothing_without_her() -> void:
	assert_eq(WorldCasting._band_bits(28.0, 1.0), 0, "no EMPRESS: the event is as it always was")
	assert_eq(WorldCasting._band_bits(28.0, 1.1), 28 * World.AREA_PLAIN)
	assert_eq(WorldCasting._band_bits(27.6, 1.3), 28 * World.AREA_PLAIN, "whole px")


# ------------------------------------------------------------------------------- THE EMPRESS: who is dealt her --

func test_the_empress_is_dealt_only_to_a_wizard_who_holds_an_area_spell() -> void:
	var cap := Upgrades.SLOTS_EARLY
	assert_false(Upgrades.available({Upgrades.W_ARCANE: 1}, Upgrades.EMPRESS, cap), "ARCANE BOLT has no area")
	assert_false(Upgrades.take({Upgrades.W_ARCANE: 1}, Upgrades.EMPRESS), "nor can she be taken")
	for bolts: int in [Upgrades.W_FROST, Upgrades.W_STORM, Upgrades.W_STAR, Upgrades.W_BONE]:
		assert_false(Upgrades.available({Upgrades.W_ARCANE: 1, bolts: 3}, Upgrades.EMPRESS, cap), Upgrades.key(bolts))
	for area: int in [Upgrades.W_FIRE, Upgrades.W_RUNE, Upgrades.W_CANDLE, Upgrades.W_CLEAVE]:
		assert_true(Upgrades.available({Upgrades.W_ARCANE: 1, area: 1}, Upgrades.EMPRESS, cap), Upgrades.key(area))
	# STARFALL and BONE SPEAR have an area once evolved: COMET RAIN's burst, OSSUARY LANCE's splinters; FROST FAN once it
	# wears WINTER VEIL's mist (she widens it: WorldCastCircles._keep_veil), never as BLIZZARD.
	assert_true(Upgrades.available({Upgrades.W_STAR: 5, Upgrades.WISDOM: 1, Upgrades.E_STAR: 1}, Upgrades.EMPRESS, cap))
	assert_true(Upgrades.available({Upgrades.W_BONE: 5, Upgrades.JUSTICE: 1, Upgrades.E_BONE: 1}, Upgrades.EMPRESS, cap))
	assert_true(Upgrades.available({Upgrades.W_FROST: 5, Upgrades.PRIESTESS: 1, Upgrades.E_VEIL: 1}, Upgrades.EMPRESS, cap))
	assert_false(Upgrades.available({Upgrades.W_FROST: 5, Upgrades.W_ARCANE: 1, Upgrades.E_FROST: 1}, Upgrades.EMPRESS, cap))
	# A thousand hands each: never without one, often with one.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var without := 0
	var with := 0
	for _k: int in range(1000):
		without += Upgrades.roll(rng, {Upgrades.W_ARCANE: 1}, 3, cap).count(Upgrades.EMPRESS)
		with += Upgrades.roll(rng, {Upgrades.W_FIRE: 1}, 3, cap).count(Upgrades.EMPRESS)
	assert_eq(without, 0, "THE EMPRESS was dealt to ARCANE BOLT alone")
	assert_true(with > 0, "THE EMPRESS never came to FIREBALL")
	# THE STAR is dealt to everyone.
	assert_true(Upgrades.available({Upgrades.W_ARCANE: 1}, Upgrades.STAR, cap))


## Upgrades.AREA_ROWS is the list of what WorldCasting._has_area widens: a built spell or evolution is on it exactly
## when its cast has an area (a new area spell joins by a line there).
func test_the_area_list_is_what_the_empress_widens() -> void:
	for sp: int in range(Spells.COUNT):
		var own := Upgrades.weapon_entry(sp)
		if Upgrades.UNBUILT.has(own):
			continue
		for evo: int in range(Upgrades.evo_rows(sp).size() + 1):
			var levels := {own: Spells.MAX_LEVEL}
			if evo > 0:
				var e := Upgrades.evo_entry(sp, evo)
				if Upgrades.UNBUILT.has(e):
					continue
				levels[e] = 1
			assert_eq(Upgrades.holds_area(levels), WorldCasting._has_area(sp, evo), "%s evo %d" % [Spells.spell_name(sp), evo])


func test_the_bots_plan_her_only_where_she_is_dealt() -> void:
	# Were she the need of an evolution of a spell with no area (ASTRAL LANCE's ARCANE BOLT), she would be out of a
	# veteran's reach with no area spell held, and in it with FIREBALL; a row with no such rule is in reach for anyone.
	assert_false(SmashBot._dealable({Upgrades.W_ARCANE: 1}, Upgrades.EMPRESS, Upgrades.E_ARCANE))
	assert_true(SmashBot._dealable({Upgrades.W_ARCANE: 1, Upgrades.W_FIRE: 1}, Upgrades.EMPRESS, Upgrades.E_ARCANE))
	assert_true(SmashBot._dealable({Upgrades.W_ARCANE: 1}, Upgrades.POWER, Upgrades.E_CLEAVE))
	# An evolution whose own spell is an area spell: taking that spell, as the plan does, deals her.
	assert_true(SmashBot._dealable({}, Upgrades.EMPRESS, Upgrades.E_FIRE))


# --------------------------------------------------------------------------------------- the arena: what is drawn --

## An arena built bare (as test_cast_hooks builds it), with seats `slots` standing at x = 100, 200, ...
func _arena(slots: Array) -> Arena:
	var a := Arena.new()
	a.fx = Fx.new()
	a.fx.calm = true
	for s: int in slots:
		a.vp[s] = {"slot": s, "pos": Vector2(100 + 100 * s, 150), "alive": true, "cls": 0, "ai": false}
	return a


func _free_arena(a: Arena) -> void:
	a.fx.free()
	a.root.free()
	a.free()
	# The events played their sounds on the Sfx pool: stop them (a playback alive at exit is a leak warning).
	for pl: AudioStreamPlayer in Sfx._players:
		pl.stop()


func test_the_arena_draws_her_band_from_the_size_without_her_to_the_size_with_her() -> void:
	var a := _arena([0])
	var plain := Spells.stat(World.SP_FIRE, "blast")
	var wide := int(plain * 1.3)
	ArenaEvents._handle_events(a, [[World.EV_EXPLODE, 200.0, 100.0, wide, 0 + int(plain) * World.AREA_PLAIN]])
	assert_eq(a.fx.bands.size(), 1, "one band for the blast")
	var band: Array = a.fx.bands[0]
	assert_near(float(band[1]), plain, 0.0001, "the band starts at the edge without her")
	assert_near(float(band[2]), float(wide), 0.0001, "and ends at the edge with her")
	# A blast without her draws no band.
	ArenaEvents._handle_events(a, [[World.EV_EXPLODE, 200.0, 100.0, int(plain), 0]])
	assert_eq(a.fx.bands.size(), 1, "no band without her")
	_free_arena(a)


func test_taking_the_empress_pulses_her_circles_and_pops_her_words() -> void:
	var a := _arena([0, 1])
	# One circle of hers (slot 0), one of the other wizard's.
	a.vr = [[Vector2(120, 160), 20.0, 1.0, 2.5, 0, false, Spells.CIRCLE_RUNE, 0],
		[Vector2(220, 160), 20.0, 1.0, 2.5, 1, false, Spells.CIRCLE_RUNE, 0]]
	var rings := a.fx.rings.size()
	ArenaEvents._handle_events(a, [[World.EV_PICK, 100.0, 136.0, 0, Upgrades.EMPRESS]])
	var hers := 0
	var theirs := 0
	for r: Array in a.fx.rings.slice(rings):
		var at: Vector2 = r[0]
		if at.distance_to(Vector2(120, 160)) < 0.5 and float(r[2]) > float(r[1]) and float(r[1]) >= 20.0:
			hers += 1
		if at.distance_to(Vector2(220, 160)) < 0.5:
			theirs += 1
	assert_eq(hers, 1, "her circle pulses outward once")
	assert_eq(theirs, 0, "the other wizard's circle does not")
	var popped := a.fx.texts.filter(func(t: Array) -> bool: return str(t[1]).begins_with("THE EMPRESS") and float(t[6]) > 0.0)
	assert_eq(popped.size(), 1, "her words pop")
	_free_arena(a)


func test_floating_words_stack_by_their_widths_and_keep_off_the_wizards() -> void:
	var fx := Fx.new()
	fx.calm = true
	# Two words 40 px apart, each wider than that: today's 30 px test let them run into each other.
	fx.text(Vector2(200, 100), "RUNE SHIELD", Color.WHITE, 1.0, 1)
	fx.text(Vector2(240, 100), "POTION +2", Color.WHITE, 1.0, 1)
	var first := Fx.word_rect(fx.texts[0][0], fx.texts[0][1], fx.texts[0][5])
	var second := Fx.word_rect(fx.texts[1][0], fx.texts[1][1], fx.texts[1][5])
	assert_false(first.intersects(second), "the words overlap: %s and %s" % [first, second])
	assert_true(second.end.y <= first.position.y, "the later words go above the first, never under them")
	# Words far apart keep their places.
	fx.text(Vector2(420, 100), "LEVEL UP!", Color.WHITE, 1.0, 1)
	assert_near((fx.texts[2][0] as Vector2).y, 100.0, 0.0001, "words with room keep their place")
	# Two wizards picking at once, side by side: each name keeps off both wizards and off the other name.
	var pick := Fx.new()
	pick.calm = true
	pick.keep_clear.append(Rect2(91, 126, 18, 26))
	pick.keep_clear.append(Rect2(116, 126, 18, 26))
	pick.text(Vector2(100, 136), "THE STAR!", Color.WHITE, 1.0, 1)
	pick.text(Vector2(125, 136), "THE EMPRESS!", Color.WHITE, 1.0, 1)
	var rects: Array[Rect2] = []
	for t: Array in pick.texts:
		rects.append(Fx.word_rect(t[0], t[1], t[5]))
	assert_false(rects[0].intersects(rects[1]), "the two names overlap")
	for r: Rect2 in rects:
		for box: Rect2 in pick.keep_clear:
			assert_false(r.intersects(box), "a name sits on a wizard: %s over %s" % [r, box])
	fx.free()
	pick.free()


func test_an_empty_seat_draws_nothing_in_the_hud() -> void:
	var seats := {0: {"ai": false}, 1: {"ai": true}}
	assert_eq(ArenaHud.seat_tag(seats, 0), "P1")
	assert_eq(ArenaHud.seat_tag(seats, 1), "A2", "an apprentice")
	assert_eq(ArenaHud.seat_tag(seats, 2), "", "an empty seat blinks no P3")
	assert_eq(ArenaHud.seat_tag(seats, 3), "", "nor a P4")


# ---------------------------------------------------------------------------------------------- determinism --

func _hash_run(seed_value: int) -> int:
	var w := World.new([0, 1], seed_value, Tuning.new())
	for p: World.Player in w.players.values():
		p.invuln = 99999.0
		p.upgrades[Upgrades.W_FIRE] = 3
		p.upgrades[Upgrades.W_RUNE] = 3
		p.upgrades[Upgrades.W_CLEAVE] = 3
		p.upgrades[Upgrades.STAR] = 2
		p.upgrades[Upgrades.EMPRESS] = 3
	w.phase = World.PH_FIGHT
	for i: int in range(30):
		var e: World.Enemy = w.spawn_enemy(World.GOBLIN, 0, Vector2(200 + (i % 6) * 40, 120 + (i / 6) * 30))
		e.entering = false
	var inp := PackedFloat32Array([0, 0, 0, 0, 0, 0])
	for _i: int in range(240):
		w.step(DT, {0: inp, 1: inp})
		w.take_events()
	return w.state_hash()


func test_two_runs_of_one_seed_hash_alike_with_both_cards() -> void:
	assert_eq(_hash_run(41), _hash_run(41), "one seed, two hashes")
