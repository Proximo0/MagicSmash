extends TestCase
## SPIRIT BLADES and DANSE MACABRE (WorldCastBlades, content list § 38 and § 40): the ring always out round the
## wizard, turned by her cast speed, cutting each foe at most once each `cd` s per seat; DANSE MACABRE's second ring
## turning the other way; the ORBIT pickup lending blades (Tuning.orbit_blades for Tuning.orbit_time s); the spell
## objects (World.objects, snapshot()["o"]); the arcana credited at a cut; the two rows off the shelf; the bots.

const DT := 1.0 / 60.0
const SP := World.SP_BLADES
## The wire's widths and the two ORBIT columns as main had them before this change: literal copies on purpose (the
## LAN join check and P2's P_KEEP build on them, so a change must be seen here). P2's P_KEEP, after P_CLASS_LEVEL,
## made the wizard row 69 wide, the relics' P_RELICS after it 70; the ORBIT columns stayed where they were.
const MAIN_P_FLOATS := 70
const MAIN_O_FLOATS := 8
const MAIN_P_ORBIT := 15
const MAIN_P_ORBIT_ANG := 16
## Past a reach by this many px: just outside it.
const JUST := 2.0


## A quiet world past its intro (no horde, no elite, no floor powerup) with `n` wizards 200 px apart, unhurtable,
## each holding nothing (no starting spell, so nothing but what a test gives her acts).
func _bl_world(n: int = 1) -> World:
	var t := Tuning.new()
	t.enemy_cap = 0.0
	t.elite_interval = 9999.0
	var slots: Array = []
	for i: int in range(n):
		slots.append(i)
	var w := World.new(slots, 11, t)
	w.phase = World.PH_FIGHT
	w.powerup_timer = 9999.0
	for i: int in range(n):
		var p: World.Player = w.players[i]
		p.pos = Vector2(300 + i * 200, 240)
		p.invuln = 9999.0
		p.upgrades.clear()
	w._plist.assign(w.players.values())
	return w


## A tough orc that has walked in, at `at`.
func _bl_orc(w: World, at: Vector2) -> World.Enemy:
	var e: World.Enemy = w.spawn_enemy(World.ORC, 0, at)
	e.entering = false
	e.hp = 100000.0
	e.maxhp = 100000.0
	return e


## `ticks` steps of the blades alone (the World's clock runs, nothing else moves): each standing wizard's
## WorldCastBlades._update_blades, as WorldPlayers._update_player calls it.
func _bl_tick(w: World, ticks: int = 1) -> void:
	for _k: int in range(ticks):
		w.time += DT
		w._build_grid()
		w._plist.assign(w.players.values())
		for p: World.Player in w._plist:
			if p.alive and not p.down:
				WorldCastBlades._update_blades(w, p, DT)


## The ring's centre: lift px above her feet (the spell's data).
func _bl_centre(p: World.Player, lv: int = 1, evo: int = 0) -> Vector2:
	return p.pos + Vector2(0, -Spells.level_value(SP, "lift", lv, evo))


## A foe's touch reach: its body plus the blade's edge.
func _bl_reach(e: World.Enemy, lv: int = 1, evo: int = 0) -> float:
	return e.r + Spells.level_value(SP, "edge", lv, evo)


## Seconds one turn of her first ring takes now.
func _bl_turn(w: World, p: World.Player, lv: int, evo: int) -> float:
	var together := WorldCasting._lovers_near(w, p)
	return Spells.level_value(SP, "spin", lv, evo) * WorldCastBlades._turn_mul(w, p, together) \
		* WorldCasting._skin_mul(p, SP, "cd_mul")


## Where blade `i` of her first ring (of `m`, at radius `r`) will stand after one more step.
func _bl_next_spot(w: World, p: World.Player, i: int, m: int, r: float, lv: int, evo: int = 0) -> Vector2:
	var a := fposmod(p.orbit_ang + TAU * DT / _bl_turn(w, p, lv, evo) + i * TAU / m, TAU)
	return _bl_centre(p, lv, evo) + Vector2.from_angle(a) * r


func _bl_mine(w: World, slot: int) -> Array:
	return w.objects.filter(func(o: WorldEntities.SpellObject) -> bool: return o.owner == slot)


func _bl_dealt(w: World, slot: int) -> float:
	return float((w.record.slot_source_damage.get(slot, {}) as Dictionary).get(SP, 0.0))


func _bl_rows(w: World) -> PackedFloat32Array:
	return w.snapshot()["o"]


## What _auto_cast multiplies a cooldown by for `p` now: an ARCANE BOLT cast along an aim, its timer read back.
func _bl_auto_mul(w: World, p: World.Player) -> float:
	var keep: Dictionary = p.upgrades.duplicate()
	p.upgrades[Upgrades.W_ARCANE] = 1
	p.cds.fill(0.0)
	w._build_grid()
	WorldCasting._auto_cast(w, p, DT, Vector2.RIGHT)
	var mul: float = p.cds[World.SP_ARCANE] / Spells.cooldown(World.SP_ARCANE, 1, 0)
	p.upgrades = keep
	p.cds.fill(0.0)
	return mul


# ------------------------------------------------------------------------------------------------ never cast --

func test_the_blades_spend_no_cooldown_and_cast_nothing() -> void:
	var w := _bl_world(2)
	var p: World.Player = w.players[0]
	var ally: World.Player = w.players[1]
	ally.pos = p.pos + Vector2(Upgrades.LOVERS_RANGE * 0.5, 0)
	p.upgrades[Upgrades.W_BLADES] = 3
	p.upgrades[Upgrades.QUICK] = 1
	p.upgrades[Upgrades.LOVERS] = 1
	var far := _bl_orc(w, p.pos + Vector2(150, 0)) # in auto-aim range, out of every ring's reach
	far.spd = 0.0
	assert_true(WorldCasting._lovers_near(w, p), "the ally is near")
	var casts := 0
	for _k: int in range(120):
		w.step(DT, {})
		for ev: Array in w.take_events():
			if int(ev[0]) == World.EV_CAST and int(ev[3]) == SP:
				casts += 1
		assert_eq(p.cds[SP], 0.0, "SPIRIT BLADES spent a cooldown")
	assert_eq(casts, 0, "SPIRIT BLADES was cast")
	assert_eq(w.record.used_by(0, "quick"), 0, "THE MAGICIAN credited with nothing cast")
	assert_eq(w.record.used_by(0, "lovers"), 0, "THE LOVERS credited with nothing cast")
	assert_false(WorldCasting.CASTS.has("blades"), "the blades have a caster")
	assert_true(WorldCasting.ALWAYS_OUT.has(Spells.cast_kind(SP)), "the blades are not always out")
	assert_eq(p.blades.size(), Spells.count(SP, 3, 0), "her ring is out all the same")


# ------------------------------------------------------------------------------------------------- the ring --

func test_the_ring_holds_her_count_and_star_adds_one_a_level() -> void:
	for lv: int in range(1, Spells.MAX_LEVEL + 1):
		for star: int in range(0, 3):
			var w := _bl_world()
			var p: World.Player = w.players[0]
			p.upgrades[Upgrades.W_BLADES] = lv
			if star > 0:
				p.upgrades[Upgrades.STAR] = star
			p.orbit_ang = 0.7
			_bl_tick(w)
			var own := Spells.count(SP, lv, 0)
			var m := own + WorldCasting._missiles(p)
			assert_eq(m, own + star, "THE STAR adds one blade a level")
			assert_eq(p.blades.size(), m, "level %d star %d" % [lv, star])
			assert_eq(w.objects.size(), m, "World.objects holds her ring and nothing else")
			var r := Spells.level_value(SP, "r", lv, 0)
			var c := _bl_centre(p, lv)
			for i: int in range(m):
				var o: WorldEntities.SpellObject = p.blades[i]
				assert_true(o == w.objects[i], "her objects are World.objects' own")
				assert_eq(o.kind, World.O_BLADE)
				assert_eq(o.owner, 0)
				assert_eq(o.ring, 1)
				assert_eq(o.evo, 0)
				assert_near(o.b, r, 0.0001, "the ring's radius")
				assert_true(o.a >= 0.0 and o.a < TAU, "the angle is kept in [0, TAU)")
				assert_near(o.a, fposmod(p.orbit_ang + i * TAU / m, TAU), 0.0001, "evenly spaced from her phase")
				assert_true(o.pos.distance_to(c + Vector2.from_angle(o.a) * r) < 0.001, "at its angle and radius")
				assert_eq(o.star, i >= own, "THE STAR's blades come after her own")
				assert_false(o.lent)


func test_the_empress_widens_the_ring() -> void:
	var r := Spells.level_value(SP, "r", 1, 0)
	for lv: int in range(0, 4):
		var w := _bl_world()
		var p: World.Player = w.players[0]
		p.upgrades[Upgrades.W_BLADES] = 1
		if lv > 0:
			p.upgrades[Upgrades.EMPRESS] = lv
		_bl_tick(w)
		for o: WorldEntities.SpellObject in p.blades:
			assert_near(o.b, r * WorldCasting._area(p), 0.0001, "empress %d" % lv)
			assert_near(o.pos.distance_to(_bl_centre(p)), r * WorldCasting._area(p), 0.001)
	# A foe just inside THE EMPRESS III's reach, past THE EMPRESS II's: cut only at her third level.
	var area2: float = Upgrades.CATALOG[Upgrades.EMPRESS][Upgrades.C_VALUES][1]
	var area3: float = Upgrades.CATALOG[Upgrades.EMPRESS][Upgrades.C_VALUES][2]
	for lv: int in range(0, 4):
		var w := _bl_world()
		var p: World.Player = w.players[0]
		p.upgrades[Upgrades.W_BLADES] = 1
		if lv > 0:
			p.upgrades[Upgrades.EMPRESS] = lv
		var e := _bl_orc(w, Vector2.ZERO)
		var d := r * area3 + _bl_reach(e) - 1.0
		assert_true(d - r * area2 >= _bl_reach(e), "the foe is past THE EMPRESS II's reach")
		e.pos = _bl_centre(p) + Vector2(d, 0)
		_bl_tick(w, ceili(_bl_turn(w, p, 1, 0) / DT) + 2)
		assert_eq(e.hp < e.maxhp, lv == 3, "a foe past the plain ring's reach, THE EMPRESS at %d" % lv)


func test_the_turn_takes_spin_and_her_cast_speed_shortens_it() -> void:
	var w := _bl_world(2)
	var p: World.Player = w.players[0]
	var ally: World.Player = w.players[1]
	var spin := Spells.level_value(SP, "spin", 1, 0)
	assert_near(WorldCastBlades._turn_mul(w, p, false), 1.0, 0.000001, "no cast speed: one turn each spin s")
	# Each way her cooldowns shorten turns her blades faster by the same factor as _auto_cast shortens a cooldown.
	var setups := 9
	for k: int in range(setups):
		p.upgrades.clear()
		p.haste = 0.0
		p.vigil = 0.0
		p.armor = Loot.empty_stats()
		ally.pos = p.pos + Vector2(200, 0)
		_bl_speed_setup(k, p, ally)
		var together := WorldCasting._lovers_near(w, p)
		var mul := WorldCastBlades._turn_mul(w, p, together)
		assert_near(mul, _bl_auto_mul(w, p), 0.000001, "setup %d: the blades' cast speed is _auto_cast's" % k)
		p.upgrades[Upgrades.W_BLADES] = 1
		var before := p.orbit_ang
		WorldCastBlades._update_blades(w, p, DT)
		assert_near(fposmod(p.orbit_ang - before, TAU), TAU * DT / (spin * mul), 0.000001, "setup %d: one step's turn" % k)
		assert_true(p.orbit_ang >= 0.0 and p.orbit_ang < TAU)
		if k == setups - 1:
			assert_near(mul, Spells.CAST_FLOOR * w.tune.spell_cd_mul, 0.000001, "no faster than the cast floor")
		if k == 1:
			assert_true(mul < 1.0, "THE MAGICIAN turns them faster")
	# A whole turn takes spin s to a step.
	var v := _bl_world()
	var q: World.Player = v.players[0]
	q.upgrades[Upgrades.W_BLADES] = 1
	q.orbit_ang = 0.0
	var steps := 0
	var last := 0.0
	while steps < 1000:
		_bl_tick(v)
		steps += 1
		if q.orbit_ang < last:
			break
		last = q.orbit_ang
	assert_true(absf(steps * DT - spin) <= DT * 1.01, "one turn in %.3f s, not %.3f" % [steps * DT, spin])


## Setup `k` of the cast speed test: nothing, THE MAGICIAN I and III, haste, a staff's focus, a vigil candle's light,
## THE LOVERS alone and beside an ally, and the cast floor.
func _bl_speed_setup(k: int, p: World.Player, ally: World.Player) -> void:
	match k:
		1:
			p.upgrades[Upgrades.QUICK] = 1
		2:
			p.upgrades[Upgrades.QUICK] = 3
		3:
			p.haste = 5.0
		4:
			p.armor[Loot.ST_FOCUS] = 0.3
		5:
			p.vigil = 1.0
		6:
			p.upgrades[Upgrades.LOVERS] = 2 # alone: her share of the bonus
		7:
			p.upgrades[Upgrades.LOVERS] = 2
			ally.pos = p.pos + Vector2(10, 0)
		8:
			p.upgrades[Upgrades.QUICK] = 3
			p.armor[Loot.ST_FOCUS] = 0.9


# -------------------------------------------------------------------------------------------------- the cut --

func test_a_cut_deals_the_level_s_damage_and_pushes_away() -> void:
	for lv: int in [1, 4]:
		var w := _bl_world()
		var p: World.Player = w.players[0]
		p.upgrades[Upgrades.W_BLADES] = lv
		_bl_tick(w)
		var m := p.blades.size()
		var r := Spells.level_value(SP, "r", lv, 0)
		var e := _bl_orc(w, _bl_next_spot(w, p, m - 1, m, r, lv))
		var hp := e.hp
		_bl_tick(w)
		var want := Spells.damage(SP, lv, 0) * WorldEnemies._dealt_mul(w, p) * WorldEnemies._taken_mul(w, e)
		assert_near(hp - e.hp, want, 0.0001, "level %d: a cut's damage" % lv)
		assert_near(_bl_dealt(w, 0), want, 0.0001, "the damage goes to SPIRIT BLADES")
		var away := (e.pos - _bl_centre(p, lv)).normalized()
		var push := Spells.level_value(SP, "knock", lv, 0) * WorldEnemies._heft(w, e)
		assert_true(e.knock.distance_to(away * push) < 0.001, "pushed straight away from the ring's centre")
		var cut: WorldEntities.SpellObject = p.blades[m - 1]
		assert_eq(cut.t, 0.0, "the blade that cut: 0 s since its cut")
		var rows := _bl_rows(w)
		assert_eq(rows[(m - 1) * World.O_FLOATS + 6], 0.0, "its row says so")
		assert_eq(rows[0 * World.O_FLOATS + 6], -1.0, "a blade that never cut: -1")
		_bl_tick(w)
		assert_near(cut.t, DT, 0.000001, "and counts from it")


func test_one_foe_is_cut_once_each_cd_by_one_wizard() -> void:
	var w := _bl_world()
	var p: World.Player = w.players[0]
	WorldGrants.give(w, p, Upgrades.E_BLADES)
	p.upgrades[Upgrades.STAR] = 2
	_bl_tick(w)
	var r1 := Spells.level_value(SP, "r", 0, 1) * WorldCasting._area(p)
	var r2 := Spells.evo_value(SP, "r2", 1, 0.0) * WorldCasting._area(p)
	var e := _bl_orc(w, _bl_centre(p, 5, 1) + Vector2((r1 + r2) * 0.5, 0)) # where both rings reach
	assert_true(absf((r1 + r2) * 0.5 - r1) < _bl_reach(e, 5, 1) and absf((r1 + r2) * 0.5 - r2) < _bl_reach(e, 5, 1))
	var cd := Spells.cooldown(SP, 0, 1)
	var cuts: Array[float] = []
	var hp := e.hp
	for _k: int in range(300):
		_bl_tick(w)
		if e.hp < hp:
			cuts.append(w.time)
			hp = e.hp
	assert_true(cuts.size() >= floori(5.0 / cd) / 2, "%d cuts in 5 s: the blades pass it often" % cuts.size())
	assert_true(cuts.size() <= ceili(5.0 / cd) + 1, "%d cuts in 5 s" % cuts.size())
	for i: int in range(1, cuts.size()):
		assert_true(cuts[i] - cuts[i - 1] >= cd - 0.0001, "two cuts %.3f s apart" % (cuts[i] - cuts[i - 1]))


func test_two_wizards_cut_one_foe_each_on_her_own_timer() -> void:
	var w := _bl_world(2)
	var p: World.Player = w.players[0]
	var q: World.Player = w.players[1]
	q.pos = p.pos + Vector2(60, 0)
	for x: World.Player in [p, q]:
		WorldGrants.give(w, x, Upgrades.E_BLADES)
		x.upgrades[Upgrades.STAR] = 2
	var e := _bl_orc(w, _bl_centre(p, 5, 1) + Vector2(30, 0)) # half way: both wizards' rings reach it
	var cd := Spells.cooldown(SP, 0, 1)
	var cuts: Array = [[], []]
	var dealt: Array[float] = [0.0, 0.0]
	for _k: int in range(300):
		_bl_tick(w)
		for s: int in [0, 1]:
			if _bl_dealt(w, s) > dealt[s]:
				(cuts[s] as Array).append(w.time)
				dealt[s] = _bl_dealt(w, s)
	var both := false
	for s: int in [0, 1]:
		var mine: Array = cuts[s]
		assert_true(mine.size() >= 3, "seat %d cut it %d times" % [s, mine.size()])
		for i: int in range(1, mine.size()):
			assert_true(float(mine[i]) - float(mine[i - 1]) >= cd - 0.0001, "seat %d: two cuts too close" % s)
	for a: float in cuts[0]:
		for b: float in cuts[1]:
			if absf(a - b) < cd - 0.0001:
				both = true
	assert_true(both, "the two seats cut it within one cd of each other: one timer each")
	# The seat that leaves takes her blades with her and cuts no more; the other still does.
	var had := _bl_mine(w, 0).size()
	w.remove_player(1)
	var rows := _bl_rows(w)
	for i: int in range(0, rows.size(), World.O_FLOATS):
		assert_eq(int(rows[i + 1]), 0, "a row of the seat that left")
	_bl_tick(w)
	assert_eq(_bl_mine(w, 1).size(), 0, "her objects stay in World.objects")
	assert_eq(_bl_mine(w, 0).size(), had, "the other seat's blades went with her")
	var left: float = dealt[1]
	var stays: float = dealt[0]
	_bl_tick(w, 120)
	assert_eq(_bl_dealt(w, 1), left, "the seat that left still cuts")
	assert_true(_bl_dealt(w, 0) > stays, "the seat that stays cuts no more")


func test_the_timer_is_set_even_when_nothing_is_dealt() -> void:
	# A foe whose damage is filtered to nothing (a boss turning a phase: Brains.filter_damage) is still touched:
	# her timer starts at the touch, and once the filter lifts her next cut waits for it.
	var w := _bl_world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.W_BLADES] = 1
	_bl_tick(w)
	var m := p.blades.size()
	var e := _bl_orc(w, _bl_next_spot(w, p, 0, m, Spells.level_value(SP, "r", 1, 0), 1))
	e.turn = 999.0
	_bl_tick(w)
	assert_eq(e.hp, e.maxhp, "the turning foe took damage")
	assert_eq(e.blade_next.size(), G.MAX_PLAYERS, "one timer a seat")
	var due := w.time + Spells.cooldown(SP, 1, 0)
	assert_near(e.blade_next[0], due, 0.000001, "her timer starts at the touch")
	e.turn = 0.0
	var first := -1.0
	for _k: int in range(200):
		_bl_tick(w)
		if e.hp < e.maxhp:
			first = w.time
			break
	assert_true(first >= due - 0.000001, "cut at %.3f, before her timer's %.3f" % [first, due])


func test_dead_entering_and_faded_foes_are_not_cut() -> void:
	var w := _bl_world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.W_BLADES] = 5
	_bl_tick(w)
	var r := Spells.level_value(SP, "r", 5, 0)
	var dead := _bl_orc(w, _bl_centre(p, 5) + Vector2(r, 0))
	var entering := _bl_orc(w, _bl_centre(p, 5) + Vector2(-r, 0))
	var faded := _bl_orc(w, _bl_centre(p, 5) + Vector2(0, r))
	var plain := _bl_orc(w, _bl_centre(p, 5) + Vector2(0, -r))
	dead.dead = true
	entering.entering = true
	faded.cloak = true
	var hp := dead.hp
	_bl_tick(w, ceili(_bl_turn(w, p, 5, 0) / DT) + 2)
	for e: World.Enemy in [dead, entering, faded]:
		assert_eq(e.hp, hp, "a foe that may not be cut was")
		assert_true(e.blade_next.is_empty(), "its timer was set")
		assert_eq(e.knock, Vector2.ZERO, "it was pushed")
	assert_true(plain.hp < plain.maxhp, "the plain foe beside them was not cut")


func test_danse_macabre_has_two_rings_turning_opposite_ways() -> void:
	var w := _bl_world()
	var p: World.Player = w.players[0]
	WorldGrants.give(w, p, Upgrades.E_BLADES) # SPIRIT BLADES 5 and THE EMPRESS I with it
	p.upgrades[Upgrades.STAR] = 1
	_bl_tick(w)
	var area := WorldCasting._area(p)
	assert_true(area > 1.0, "THE EMPRESS came with DANSE MACABRE")
	var m1 := Spells.count(SP, 0, 1) + WorldCasting._missiles(p)
	var m2 := int(Spells.evo_value(SP, "n2", 1, 0.0)) + WorldCasting._missiles(p)
	assert_eq(p.blades.size(), m1 + m2)
	var before: Array[float] = []
	for i: int in range(m1 + m2):
		var o: WorldEntities.SpellObject = p.blades[i]
		assert_eq(o.ring, 1 if i < m1 else 2)
		assert_eq(o.evo, 1, "the evolution id on every blade")
		assert_eq(o.star, (i >= Spells.count(SP, 0, 1) and i < m1) or i >= m1 + m2 - WorldCasting._missiles(p))
		var r := Spells.level_value(SP, "r", 0, 1) if i < m1 else Spells.evo_value(SP, "r2", 1, 0.0)
		assert_near(o.b, r * area, 0.0001)
		before.append(o.a)
	for j: int in range(m2):
		assert_near((p.blades[m1 + j] as WorldEntities.SpellObject).a, fposmod(-p.orbit_ang + j * TAU / m2, TAU), 0.0001)
	_bl_tick(w)
	var step := TAU * DT / _bl_turn(w, p, 5, 1)
	for i: int in range(m1 + m2):
		var moved := fposmod((p.blades[i] as WorldEntities.SpellObject).a - before[i] + PI, TAU) - PI
		assert_near(moved, step if i < m1 else -step, 0.000001, "blade %d turned the wrong way" % i)
	# A foe on the outer ring alone takes the evolution's damage.
	var e := _bl_orc(w, Vector2.ZERO)
	var d := Spells.evo_value(SP, "r2", 1, 0.0) * area + _bl_reach(e, 5, 1) * 0.5
	assert_true(d - Spells.level_value(SP, "r", 0, 1) * area > _bl_reach(e, 5, 1), "the foe is past the first ring")
	e.pos = _bl_centre(p, 5, 1) + Vector2(d, 0)
	var hp := e.hp
	for _k: int in range(ceili(_bl_turn(w, p, 5, 1) / DT) + 2):
		_bl_tick(w)
		if e.hp < hp:
			break
	assert_near(hp - e.hp, Spells.damage(SP, 0, 1) * WorldEnemies._dealt_mul(w, p), 0.0001, "one cut of DANSE MACABRE")


# ------------------------------------------------------------------------------------------------- the ORBIT --

## Takes an ORBIT pickup at her feet, as the floor's would be taken.
func _bl_take_orbit(w: World, p: World.Player) -> void:
	var k := World.Pickup.new()
	k.kind = World.PK_ORBIT
	k.pos = p.pos
	WorldDrops._collect(w, p, k)


func test_the_orbit_lends_three_blades_and_ends_after_its_time() -> void:
	var w := _bl_world()
	var p: World.Player = w.players[0]
	_bl_take_orbit(w, p)
	assert_near(p.orbit, w.tune.orbit_time, 0.000001, "the lend's seconds")
	w.step(DT, {})
	var lent := int(w.tune.orbit_blades)
	assert_eq(p.blades.size(), lent, "the ORBIT lends its blades to a wizard without the spell")
	for o: WorldEntities.SpellObject in p.blades:
		assert_true(o.lent and not o.star)
		assert_eq(o.evo, 0)
		assert_near(o.b, Spells.level_value(SP, "r", 1, 0), 0.0001, "level 1's ring")
	var rows := _bl_rows(w)
	assert_eq(rows.size(), lent * World.O_FLOATS)
	# A cut by a lent blade is SPIRIT BLADES' at level 1.
	var e := _bl_orc(w, _bl_next_spot(w, p, 0, lent, Spells.level_value(SP, "r", 1, 0), 1))
	e.spd = 0.0
	var hp := e.hp
	w.step(DT, {})
	assert_near(hp - e.hp, Spells.damage(SP, 1, 0) * WorldEnemies._dealt_mul(w, p), 0.0001, "a lent blade's cut")
	assert_near(_bl_dealt(w, 0), hp - e.hp, 0.0001, "credited to SPIRIT BLADES")
	e.dead = true
	# A second ORBIT at 6 s starts the time again and lends no more blades.
	while w.time < 6.0:
		w.step(DT, {})
	_bl_take_orbit(w, p)
	var again := w.time
	w.step(DT, {})
	assert_eq(p.blades.size(), lent, "a second ORBIT added blades")
	while w.time < again + w.tune.orbit_time - 0.1:
		w.step(DT, {})
		assert_eq(p.blades.size(), lent, "the lend ended early at %.2f" % w.time)
		assert_eq(p.orbit > 0.0, true)
	for _k: int in range(12):
		w.step(DT, {})
	assert_eq(p.orbit, 0.0)
	assert_true(p.blades.is_empty() and w.objects.is_empty(), "the lend outlived its time")
	assert_eq(_bl_rows(w).size(), 0)
	# THE STAR adds none to a lend; THE EMPRESS widens it.
	p.upgrades[Upgrades.STAR] = 2
	p.upgrades[Upgrades.EMPRESS] = 3
	_bl_take_orbit(w, p)
	w.step(DT, {})
	assert_eq(p.blades.size(), lent, "THE STAR added to the lend")
	for o: WorldEntities.SpellObject in p.blades:
		assert_false(o.star)
		assert_near(o.b, Spells.level_value(SP, "r", 1, 0) * WorldCasting._area(p), 0.0001, "THE EMPRESS's lend")


func test_the_orbit_joins_her_own_ring() -> void:
	var w := _bl_world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.W_BLADES] = 3
	w.step(DT, {})
	var own := Spells.count(SP, 3, 0)
	assert_eq(p.blades.size(), own)
	_bl_take_orbit(w, p)
	w.step(DT, {})
	var m := own + int(w.tune.orbit_blades)
	assert_eq(p.blades.size(), m, "the lent blades join her ring")
	for i: int in range(m):
		var o: WorldEntities.SpellObject = p.blades[i]
		assert_eq(o.lent, i >= own, "her own first, the lent last")
		assert_near(o.b, Spells.level_value(SP, "r", 3, 0), 0.0001, "at her numbers")
		assert_near(o.a, fposmod(p.orbit_ang + i * TAU / m, TAU), 0.0001, "evenly spaced with her own")
	# A lent blade cuts at her level's damage.
	var e := _bl_orc(w, _bl_next_spot(w, p, m - 1, m, Spells.level_value(SP, "r", 3, 0), 3))
	e.spd = 0.0
	var hp := e.hp
	w.step(DT, {})
	assert_near(hp - e.hp, Spells.damage(SP, 3, 0) * WorldEnemies._dealt_mul(w, p), 0.0001, "a lent blade at her level")
	e.dead = true
	while p.orbit > 0.0:
		w.step(DT, {})
	w.step(DT, {})
	assert_eq(p.blades.size(), own, "her count again after the lend")
	for o: WorldEntities.SpellObject in p.blades:
		assert_false(o.lent)


# ------------------------------------------------------------------------------------- falling, dying, leaving --

func test_falling_dying_and_leaving_take_her_blades() -> void:
	var w := _bl_world(2)
	var p: World.Player = w.players[0]
	var q: World.Player = w.players[1]
	p.upgrades[Upgrades.W_BLADES] = 2
	q.upgrades[Upgrades.W_BLADES] = 4
	_bl_take_orbit(w, p)
	w.step(DT, {})
	assert_eq(p.blades.size(), Spells.count(SP, 2, 0) + int(w.tune.orbit_blades))
	var phase := p.orbit_ang
	WorldPlayers._fall(w, p)
	assert_true(p.blades.is_empty(), "a fallen wizard kept her blades")
	assert_eq(_bl_mine(w, 0).size(), 0, "her objects stayed in World.objects")
	assert_eq(p.orbit, 0.0, "the lend outlived the fall")
	for _k: int in range(30):
		w.step(DT, {})
		assert_eq(_bl_mine(w, 0).size(), 0, "a spirit has blades")
	assert_eq(p.orbit_ang, phase, "her phase turned while she was down")
	WorldPlayers._rise(w, p, 1)
	w.step(DT, {})
	assert_eq(p.blades.size(), Spells.count(SP, 2, 0), "back up: her own ring, no lend")
	assert_near(p.blades[0].a, fposmod(phase + TAU * DT / _bl_turn(w, p, 2, 0), TAU), 0.0001, "at the phase she kept")
	# The seat that leaves: her objects go with her, the other's stay.
	var had := q.blades.size()
	w.remove_player(0)
	for i: int in range(0, _bl_rows(w).size(), World.O_FLOATS):
		assert_eq(int(_bl_rows(w)[i + 1]), 1, "a row of the seat that left")
	w.step(DT, {})
	assert_eq(_bl_mine(w, 0).size(), 0, "World.objects kept the leaver's blades")
	assert_eq(_bl_mine(w, 1).size(), had)
	assert_eq(w.objects.size(), had)
	# Alone, she dies: gone; she comes back: her ring again.
	q.invuln = 0.0
	q.hp = 1
	WorldPlayers.hurt_player(w, q, 1)
	assert_false(q.alive)
	assert_true(q.blades.is_empty() and w.objects.is_empty(), "a dead wizard kept her blades")
	var waited := 0
	while not q.alive and waited < 600:
		w.step(DT, {})
		waited += 1
		if not q.alive:
			assert_true(w.objects.is_empty(), "blades while she waits to come back")
	w.step(DT, {})
	assert_eq(q.blades.size(), had, "back from the dead: her ring")


func test_nothing_is_cut_at_game_over() -> void:
	var w := _bl_world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.W_BLADES] = 5
	p.upgrades[Upgrades.QUICK] = 1
	p.upgrades[Upgrades.EMPRESS] = 1
	w.step(DT, {})
	var r := Spells.level_value(SP, "r", 5, 0) * WorldCasting._area(p)
	var e := _bl_orc(w, _bl_centre(p, 5) + Vector2(r, 0))
	e.spd = 0.0
	w.phase = World.PH_GAMEOVER
	var start := p.orbit_ang
	for _k: int in range(120):
		w.step(DT, {})
	assert_eq(e.hp, e.maxhp, "a cut after the game over")
	assert_true(e.blade_next.is_empty(), "a timer after the game over")
	assert_true(p.orbit_ang != start, "the blades stopped turning")
	assert_eq(p.blades.size(), Spells.count(SP, 5, 0), "the blades left at the game over")
	assert_eq(w.record.used("quick") + w.record.used("empress"), 0, "credited after the game over")
	assert_eq(_bl_dealt(w, 0), 0.0)


# ------------------------------------------------------------------------------------------ the spell objects --

func test_the_snapshot_carries_the_objects() -> void:
	var quiet := _bl_world()
	for _k: int in range(60):
		quiet.step(DT, {})
	assert_true(quiet.objects.is_empty(), "objects in a run with no blades and no ORBIT")
	assert_eq(_bl_rows(quiet).size(), 0)
	var w := _bl_world(2)
	for x: World.Player in w.players.values():
		WorldGrants.give(w, x, Upgrades.E_BLADES)
		_bl_take_orbit(w, x)
	w.step(DT, {})
	var e := _bl_orc(w, Vector2.ZERO)
	var p: World.Player = w.players[0]
	e.pos = (p.blades[0] as WorldEntities.SpellObject).pos
	e.spd = 0.0
	w.step(DT, {})
	var rows := _bl_rows(w)
	assert_eq(World.O_FLOATS, MAIN_O_FLOATS)
	assert_eq(rows.size(), w.objects.size() * World.O_FLOATS, "one row an object")
	var cut := false
	for i: int in range(w.objects.size()):
		var o: WorldEntities.SpellObject = w.objects[i]
		var at := i * World.O_FLOATS
		assert_eq(rows[at], float(World.O_BLADE), "kind")
		assert_eq(int(rows[at + 1]), o.owner, "owner")
		assert_near(rows[at + 2], o.pos.x, 0.001, "x")
		assert_near(rows[at + 3], o.pos.y, 0.001, "y")
		assert_near(rows[at + 4], o.a, 0.0001, "a: the angle")
		assert_near(rows[at + 5], o.b, 0.0001, "b: the ring's radius")
		assert_near(rows[at + 6], o.t, 0.0001, "t: seconds since its last cut")
		assert_eq(int(rows[at + 7]), 1, "evolved: DANSE MACABRE's id, the lent blades in it too")
		cut = cut or o.t == 0.0
	assert_true(cut, "no row of a blade that cut this step")
	assert_eq(w.objects.size(), 2 * (Spells.count(SP, 0, 1) + int(Spells.evo_value(SP, "n2", 1, 0.0)) + int(w.tune.orbit_blades)))
	# The objects are in the hash.
	var h := w.state_hash()
	(w.objects[3] as WorldEntities.SpellObject).pos.x += 1.0
	assert_true(w.state_hash() != h, "a blade moved and the hash did not")


func test_the_wizard_row_keeps_its_columns() -> void:
	assert_eq(World.P_FLOATS, MAIN_P_FLOATS, "the wizard row's width")
	assert_eq(World.P_ORBIT, MAIN_P_ORBIT)
	assert_eq(World.P_ORBIT_ANG, MAIN_P_ORBIT_ANG)
	assert_eq(World.O_BLADE, 0)
	var w := _bl_world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.W_BLADES] = 1
	_bl_take_orbit(w, p)
	for _k: int in range(30):
		w.step(DT, {})
	var row: PackedFloat32Array = w.snapshot()["p"]
	assert_near(row[World.P_ORBIT], p.orbit, 0.0001, "P_ORBIT: the lend's seconds left")
	assert_true(row[World.P_ORBIT] > 0.0 and row[World.P_ORBIT] < w.tune.orbit_time)
	assert_near(row[World.P_ORBIT_ANG], p.orbit_ang, 0.0001, "P_ORBIT_ANG: her ring's phase")
	# With no ring the phase holds still.
	var v := _bl_world()
	for _k: int in range(30):
		v.step(DT, {})
	assert_eq((v.snapshot()["p"] as PackedFloat32Array)[World.P_ORBIT_ANG], 0.0, "the phase turns with no ring")


# --------------------------------------------------------------------------------------------- the credits --

## One cut by blade `i` of her first ring in a fresh world, `setup` run first; returns the world after it.
func _bl_one_cut(setup: Callable, i: int = 0, lv: int = 1) -> World:
	var w := _bl_world(2)
	var p: World.Player = w.players[0]
	var ally: World.Player = w.players[1]
	p.upgrades[Upgrades.W_BLADES] = lv
	setup.call(p, ally)
	w._plist.assign(w.players.values())
	WorldCastBlades._update_blades(w, p, DT)
	var m := p.blades.size()
	var e := _bl_orc(w, _bl_next_spot(w, p, i, m, (p.blades[0] as WorldEntities.SpellObject).b, lv))
	var hp := e.hp
	w.time += DT
	w._build_grid()
	WorldCastBlades._update_blades(w, p, DT)
	assert_true(e.hp < hp, "the staged cut missed")
	return w


func test_the_credits_come_at_a_cut() -> void:
	var none := func(_p: World.Player, _q: World.Player) -> void: pass
	# THE STAR: a cut by a blade she added, not by one of her own.
	var star := func(p: World.Player, _q: World.Player) -> void: p.upgrades[Upgrades.STAR] = 1
	assert_eq(_bl_one_cut(star, Spells.count(SP, 1, 0)).record.used_by(0, "star"), 1, "THE STAR's blade cut")
	assert_eq(_bl_one_cut(star, 0).record.used("star"), 0, "her own blade's cut credits THE STAR")
	# THE EMPRESS: a cut on a ring she widened.
	var empress := func(p: World.Player, _q: World.Player) -> void: p.upgrades[Upgrades.EMPRESS] = 1
	assert_eq(_bl_one_cut(empress).record.used_by(0, "empress"), 1, "THE EMPRESS's ring cut")
	assert_eq(_bl_one_cut(none).record.used("empress"), 0)
	# THE MAGICIAN: a cut while he turns her blades faster; at the cast floor he does not.
	var quick := func(p: World.Player, _q: World.Player) -> void: p.upgrades[Upgrades.QUICK] = 1
	assert_eq(_bl_one_cut(quick).record.used_by(0, "quick"), 1, "THE MAGICIAN's turn cut")
	var floor_ := func(p: World.Player, _q: World.Player) -> void:
		p.upgrades[Upgrades.QUICK] = 1
		p.armor[Loot.ST_FOCUS] = 0.9
	assert_eq(_bl_one_cut(floor_).record.used("quick"), 0, "credited at the cast floor")
	# THE LOVERS: a cut near an ally; alone, none.
	var near := func(p: World.Player, q: World.Player) -> void:
		p.upgrades[Upgrades.LOVERS] = 1
		q.pos = p.pos + Vector2(Upgrades.LOVERS_RANGE * 0.5, 0)
	assert_eq(_bl_one_cut(near).record.used_by(0, "lovers"), 1, "THE LOVERS near an ally")
	var alone := func(p: World.Player, _q: World.Player) -> void: p.upgrades[Upgrades.LOVERS] = 1
	assert_eq(_bl_one_cut(alone).record.used("lovers"), 0, "THE LOVERS alone")
	# Flat with every card held and no foe near: credits come at a cut, never at a step.
	var w := _bl_world(2)
	var p: World.Player = w.players[0]
	var ally: World.Player = w.players[1]
	ally.pos = p.pos + Vector2(10, 0)
	for x: World.Player in [p, ally]:
		for idx: int in [Upgrades.W_BLADES, Upgrades.STAR, Upgrades.EMPRESS, Upgrades.QUICK, Upgrades.LOVERS]:
			x.upgrades[idx] = 1
	for _k: int in range(300):
		w.step(DT, {})
	for key: String in ["star", "empress", "quick", "lovers"]:
		assert_eq(w.record.used(key), 0, key + " credited with no cut")
	# To the seat whose blades cut: seat 1 cuts, seat 0 holds the same cards with nobody near her ring.
	var e := _bl_orc(w, Vector2.ZERO)
	ally.pos = p.pos + Vector2(Upgrades.LOVERS_RANGE * 0.9, 0)
	_bl_tick(w)
	# Her STAR's blade (her last) one step short of the side away from seat 0, so it cuts there on the next step.
	var m := ally.blades.size()
	ally.orbit_ang = fposmod(-(m - 1) * TAU / m - TAU * DT / _bl_turn(w, ally, 1, 0), TAU)
	e.pos = _bl_next_spot(w, ally, m - 1, m, (ally.blades[0] as WorldEntities.SpellObject).b, 1)
	assert_true(e.pos.distance_to(_bl_centre(p)) > (p.blades[0] as WorldEntities.SpellObject).b + _bl_reach(e) + JUST)
	_bl_tick(w)
	for key: String in ["star", "empress", "quick", "lovers"]:
		assert_eq(w.record.used_by(1, key), 1, key + ": the seat whose blade cut")
		assert_eq(w.record.used_by(0, key), 0, key + ": credited to the seat that did not cut")


# ------------------------------------------------------------------------------------- the shelf and the bots --

func test_the_rows_leave_the_shelf_and_pair() -> void:
	assert_false(Upgrades.UNBUILT.has(Upgrades.W_BLADES), "SPIRIT BLADES is still on the shelf")
	assert_false(Upgrades.UNBUILT.has(Upgrades.E_BLADES), "DANSE MACABRE is still on the shelf")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var seen := false
	for _k: int in range(1000):
		seen = seen or Upgrades.roll(rng, {Upgrades.W_ARCANE: 1}, 3, Upgrades.SLOTS_EARLY).has(Upgrades.W_BLADES)
	assert_true(seen, "SPIRIT BLADES never rolled")
	assert_true(Upgrades.pairs_with({Upgrades.W_BLADES: 5}, Upgrades.EMPRESS), "THE EMPRESS completes DANSE MACABRE")
	assert_true(Upgrades.pairs_with({Upgrades.EMPRESS: 1}, Upgrades.W_BLADES), "SPIRIT BLADES completes it")
	assert_true(Upgrades.available({Upgrades.W_BLADES: 5, Upgrades.EMPRESS: 1}, Upgrades.E_BLADES), "DANSE MACABRE offered")
	assert_false(Upgrades.available({Upgrades.W_BLADES: 4, Upgrades.EMPRESS: 1}, Upgrades.E_BLADES), "below level 5")


func test_the_bots_know_the_blades() -> void:
	var order: Array[int] = SmashBot.PICK_PRIORITY
	assert_eq(order.find(Upgrades.E_BLADES), order.find(Upgrades.E_CLEAVE) + 1, "DANSE MACABRE after the evolutions")
	assert_true(order.find(Upgrades.W_BLADES) > order.find(Upgrades.W_CANDLE), "SPIRIT BLADES after the area spells")
	assert_eq(order.find(Upgrades.W_BLADES), order.find(Upgrades.W_ARCANE) - 1, "SPIRIT BLADES before the single bolt")
	var lv := {Upgrades.W_BLADES: SmashBot.PAIR_FROM_LEVEL}
	for s: int in range(1, 30):
		# The casual takes the pair's arcana ahead of STRENGTH once SPIRIT BLADES is at PAIR_FROM_LEVEL.
		assert_eq(SmashBot.new(s, SmashBot.CASUAL).pick_card([Upgrades.POWER, Upgrades.EMPRESS], lv), 1, "casual seed %d" % s)
		# The novice takes the card that completes a pair over one that completes none.
		assert_eq(SmashBot.new(s, SmashBot.NOVICE).pick_card([Upgrades.STAR, Upgrades.EMPRESS], lv), 1, "novice seed %d" % s)
	var vet := SmashBot.new(1, SmashBot.VETERAN)
	assert_eq(vet._plan_target({Upgrades.W_BLADES: 1}), Upgrades.E_BLADES, "the veteran plans DANSE MACABRE")
	assert_eq(vet.pick_card([Upgrades.POWER, Upgrades.EMPRESS], {Upgrades.W_BLADES: 5}), 1, "the veteran's plan")


# ------------------------------------------------------------------------------------------------ repeatable --

func _bl_run(seed_value: int) -> Array:
	var w := World.new([0, 1], seed_value, Tuning.new())
	for p: World.Player in w.players.values():
		p.invuln = 99999.0
	WorldGrants.give(w, w.players[0], Upgrades.W_BLADES)
	WorldCastBlades._lend_orbit(w, w.players[1])
	var out: Array = []
	for k: int in range(1, 20 * 60 + 1):
		if k == 10 * 60:
			WorldGrants.give(w, w.players[0], Upgrades.E_BLADES)
		w.step(DT, {})
		w.take_events()
		if k % 60 == 0:
			out.append([w.state_hash(), _bl_rows(w)])
	return out


func test_two_runs_of_one_seed_are_the_same() -> void:
	var a := _bl_run(9)
	var b := _bl_run(9)
	assert_eq(a.size(), b.size())
	var blades := 0
	for i: int in range(a.size()):
		assert_eq(a[i][0], b[i][0], "the hash at second %d" % (i + 1))
		assert_eq(a[i][1], b[i][1], "the objects at second %d" % (i + 1))
		blades = maxi(blades, (a[i][1] as PackedFloat32Array).size() / World.O_FLOATS)
	assert_true(blades >= Spells.count(SP, 0, 1) + int(Spells.evo_value(SP, "n2", 1, 0.0)), "DANSE MACABRE never showed")
