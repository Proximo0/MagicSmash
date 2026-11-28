extends TestCase
## HEX (`w_hex`, spell 9, cast kind "hex"), its evolution EVIL EYE (`e_hex`) and THE DEVIL (`devil`): the throw at the
## toughest foe within the hex's range (WorldCasting._toughest_enemy, WorldCastHex), the share a hexed foe takes more
## from every wizard (WorldEnemies._taken_mul), its time, the renew, the jumps (THE STAR, THE EMPRESS), EVIL EYE's
## burst, THE DEVIL's damage by missing hearts (WorldEnemies._devil_mul), the HEXED bit in the snapshot, the credits,
## the rows dealt and the bots. Every number is read from the data (Spells, Upgrades.CATALOG, Tuning).

const DT := 1.0 / 60.0
## Past a reach by this many px: just outside it (minus it: just inside).
const JUST := 2.0
const HEX := World.SP_HEX


## A world past its intro with `n` wizards at fixed spots apart, unhurtable, holding nothing a test does not give.
func _hx_world(n: int = 1) -> World:
	var slots: Array = []
	for i: int in range(n):
		slots.append(i)
	var w := World.new(slots, 11, Tuning.new())
	w.phase = World.PH_FIGHT
	for i: int in range(n):
		var p: World.Player = w.players[i]
		p.pos = Vector2(120 + i * 240, 140)
		p.invuln = 999.0
		p.upgrades.clear()
	w._plist.assign(w.players.values())
	w.take_events()
	return w


## A foe that has walked in, at full health `hp`.
func _hx_foe(w: World, at: Vector2, hp: float = 100000.0, type: int = World.ORC) -> World.Enemy:
	var e: World.Enemy = w.spawn_enemy(type, 0, at)
	e.entering = false
	e.pos = at
	e.hp = hp
	e.maxhp = hp
	return e


## One throw of HEX at level `lv` (evolution `evo`) by `p`, straight to the caster: what it returns.
func _hx_throw(w: World, p: World.Player, lv: int, evo: int) -> int:
	return WorldCastHex._cast_hex(w, p, HEX, lv, evo, Vector2.RIGHT, p.pos, Spells.count(HEX, lv, evo)
		+ WorldCasting._missiles(p), Spells.damage(HEX, lv, evo))


func _hx_life() -> float:
	return Spells.level_value(HEX, "life", Spells.MAX_LEVEL, 0)


func _hx_hexed(e: World.Enemy) -> bool:
	return e.status & World.ST_HEXED != 0


## The EV_HEX events of `evs` of kind `kind` (WorldCastHex.HEX_*).
func _hx_events(evs: Array, kind: int) -> Array:
	return evs.filter(func(ev: Array) -> bool:
		return int(ev[0]) == World.EV_HEX and int(ev[4]) / WorldCastHex.HEX_KIND_STEP == kind)


func _hx_casts(evs: Array, sp: int) -> Array:
	return evs.filter(func(ev: Array) -> bool: return int(ev[0]) == World.EV_CAST and int(ev[3]) == sp)


## Every field of a foe's hex at its default and the bit clear.
func _hx_assert_no_hex(e: World.Enemy, what: String) -> void:
	assert_false(_hx_hexed(e), what + ": the bit")
	assert_eq(e.hex_t, 0.0, what + ": time")
	assert_eq(e.hex_mul, 0.0, what + ": share")
	assert_eq(e.hex_slot, -1, what + ": owner")
	assert_eq(e.hex_jumps, 0, what + ": jumps")
	assert_eq(e.hex_evo, 0, what + ": evolution")


# ------------------------------------------------------------------------------------------------------ the target --

func test_the_toughest_foe_within_reach() -> void:
	var w := _hx_world()
	var at := Vector2(400, 300)
	var reach := 100.0
	var a := _hx_foe(w, at + Vector2(30, 0), 50.0)
	var b := _hx_foe(w, at + Vector2(-40, 0), 80.0)
	var c := _hx_foe(w, at + Vector2(0, 60), 60.0)
	assert_eq(WorldCasting._toughest_enemy(w, at, reach), b, "the most health left")
	c.hp = b.hp
	assert_eq(WorldCasting._toughest_enemy(w, at, reach), b, "a tie on health: the nearer")
	a.hp = b.hp
	a.pos = at + Vector2(40, 0)
	assert_eq(WorldCasting._toughest_enemy(w, at, reach), a, "a tie on both: the first in w.enemies")
	a.hp = 50.0
	var far := _hx_foe(w, at + Vector2(0, -(reach + JUST)), 5000.0)
	assert_eq(WorldCasting._toughest_enemy(w, at, reach), b, "a healthier foe out of reach")
	far.pos = at + Vector2(0, -(reach - JUST))
	assert_eq(WorldCasting._toughest_enemy(w, at, reach), far, "and just inside it")
	far.dead = true
	var walking := _hx_foe(w, at + Vector2(10, 10), 5000.0)
	walking.entering = true
	var wraith := _hx_foe(w, at + Vector2(-10, 10), 5000.0, World.WRAITH)
	wraith.state = 1
	assert_eq(WorldCasting._toughest_enemy(w, at, reach), b, "dead, entering and faded foes are skipped")
	wraith.state = 0
	assert_eq(WorldCasting._toughest_enemy(w, at, reach), wraith, "a solid wraith counts")
	assert_eq(WorldCasting._toughest_enemy(w, Vector2(60, 400), reach), null, "none in reach")


func test_a_hex_with_no_foe_in_range_waits_ready() -> void:
	var w := _hx_world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.W_HEX] = 1
	p.upgrades[Upgrades.W_ARCANE] = 1
	var reach := Spells.level_value(HEX, "range", 1, 0)
	var aim := w.tune.auto_aim_range
	assert_true(reach + JUST < aim, "a foe can stand where the bolts reach and the hex does not")
	var e := _hx_foe(w, p.pos + Vector2((reach + aim) * 0.5, 0))
	for i: int in range(120):
		WorldCasting._auto_cast(w, p, DT, Vector2.ZERO)
	# The aim stick held at it never steers a hex.
	for i: int in range(30):
		WorldCasting._auto_cast(w, p, DT, Vector2.RIGHT)
	var evs := w.take_events()
	assert_eq(p.cds[HEX], 0.0, "it waits, ready")
	assert_eq(_hx_casts(evs, HEX).size(), 0, "no throw")
	assert_eq(_hx_events(evs, WorldCastHex.HEX_THROW).size(), 0, "no hex event")
	assert_true(_hx_casts(evs, World.SP_ARCANE).size() > 1, "ARCANE BOLT keeps casting")
	assert_eq(w.record.used("w_hex"), 0, "no credit while it waits")
	assert_false(_hx_hexed(e))
	assert_eq(WorldCastHex._hex_dir(w, p, HEX, 1, 0), Vector2.ZERO)
	e.pos = p.pos + Vector2(reach - JUST, 0)
	assert_eq(WorldCastHex._hex_dir(w, p, HEX, 1, 0), Vector2.RIGHT, "a unit vector at its foe")
	WorldCasting._auto_cast(w, p, DT, Vector2.ZERO)
	evs = w.take_events()
	assert_eq(_hx_casts(evs, HEX).size(), 1, "thrown on the next step")
	assert_true(_hx_hexed(e))
	var cd := p.cds[HEX]
	assert_true(cd > 0.0, "then its cooldown runs")
	WorldCasting._auto_cast(w, p, DT, Vector2.ZERO)
	assert_near(p.cds[HEX], cd - DT, 0.000001)
	e.pos = p.pos
	assert_eq(WorldCastHex._hex_dir(w, p, HEX, 1, 0), Vector2.RIGHT, "a foe on her feet")


# ------------------------------------------------------------------------------------------------------- the throw --

func test_the_throw_lands_on_the_toughest_and_is_raised_by_its_hex() -> void:
	for row: Array in [[1, 0], [2, 0], [3, 0], [4, 0], [5, 0], [Spells.MAX_LEVEL, 1]]:
		var lv := int(row[0])
		var evo := int(row[1])
		var what := "level %d evolution %d" % [lv, evo]
		var w := _hx_world()
		var p: World.Player = w.players[0]
		var tough := _hx_foe(w, p.pos + Vector2(90, 0), 1000.0)
		var weak := _hx_foe(w, p.pos + Vector2(30, 0), 500.0)
		WorldCasting._cast(w, p, HEX, lv, evo, Vector2.RIGHT)
		var taken := Spells.level_value(HEX, "taken", lv, evo)
		var dealt := Spells.damage(HEX, lv, evo) * (1.0 + taken)
		assert_near(tough.maxhp - tough.hp, dealt, 0.0001, what + ": the throw, raised by its own hex")
		assert_eq(weak.hp, weak.maxhp, what + ": the weaker foe")
		assert_false(_hx_hexed(weak), what + ": the weaker foe")
		assert_true(_hx_hexed(tough), what + ": the bit")
		assert_eq(tough.hex_t, Spells.level_value(HEX, "life", lv, evo), what + ": its time")
		assert_eq(tough.hex_jumps, Spells.count(HEX, lv, evo), what + ": its jumps")
		assert_eq(tough.hex_mul, taken, what + ": its share")
		assert_eq(tough.hex_slot, 0, what + ": its owner")
		assert_eq(tough.hex_evo, evo, what + ": its evolution")
		assert_near(float(w.record.slot_source_damage[0][HEX]), dealt, 0.0001, what + ": HEX's damage")
	# A guard facing her: its shield stops a shove from her side, never a curse (the throw shoves nothing).
	var w2 := _hx_world()
	var p2: World.Player = w2.players[0]
	var guard := _hx_foe(w2, p2.pos + Vector2(60, 0), 1000.0, Bestiary.GUARD)
	guard.dir = Vector2.LEFT
	w2._damage_enemy(guard, 5.0, 0, Vector2.RIGHT * Spells.BLAST_KNOCK)
	assert_eq(guard.hp, guard.maxhp, "the shield holds a shove from her")
	WorldCasting._cast(w2, p2, HEX, 1, 0, Vector2.RIGHT)
	assert_true(guard.hp < guard.maxhp, "a curse passes it")
	# A boss in its phase turn takes nothing from the throw, and is hexed.
	var w3 := _hx_world()
	var p3: World.Player = w3.players[0]
	var boss := _hx_foe(w3, p3.pos + Vector2(80, 0), 5000.0)
	boss.flags |= Bestiary.F_BOSS
	boss.turn = 1.0
	WorldCasting._cast(w3, p3, HEX, 1, 0, Vector2.RIGHT)
	assert_eq(boss.hp, boss.maxhp, "a boss in its phase turn")
	assert_true(_hx_hexed(boss), "is hexed all the same")
	# A throw that slays its foe returns its jumps, and its hex is already on the next foe.
	var w4 := _hx_world()
	var p4: World.Player = w4.players[0]
	var reach := Spells.level_value(HEX, "range", 1, 0)
	var jump := Spells.level_value(HEX, "jump", 1, 0)
	var lone := _hx_foe(w4, p4.pos + Vector2(reach - 10.0, 0), 1.0)
	var next := _hx_foe(w4, lone.pos + Vector2(jump - 10.0, 0), 1000.0)
	assert_true(next.pos.distance_to(p4.pos) > reach, "the next foe is out of her range")
	w4._build_grid()
	var n := Spells.count(HEX, 1, 0)
	assert_eq(_hx_throw(w4, p4, 1, 0), n, "the throw that slew its foe")
	assert_true(lone.dead)
	assert_true(_hx_hexed(next), "the hex jumped at once")
	assert_eq(next.hex_jumps, n - 1)
	assert_eq(next.hp, next.maxhp, "a jump deals nothing")


# -------------------------------------------------------------------------------------------------------- the share --

func test_the_share_on_a_plain_foe_an_elite_and_a_boss() -> void:
	var w := _hx_world()
	var big := Spells.level_value(HEX, "big_share", Spells.MAX_LEVEL, 0)
	assert_true(big > 0.0 and big < 1.0)
	for row: Array in [[1, 0], [Spells.MAX_LEVEL, 0], [Spells.MAX_LEVEL, 1]]:
		var share := Spells.level_value(HEX, "taken", int(row[0]), int(row[1]))
		var plain := _hx_foe(w, Vector2(400, 300))
		var elite := _hx_foe(w, Vector2(500, 300))
		elite.elite = true
		var boss := _hx_foe(w, Vector2(600, 300))
		boss.flags |= Bestiary.F_BOSS
		for e: World.Enemy in [plain, elite, boss]:
			assert_eq(WorldEnemies._taken_mul(w, e), 1.0, "no hex: exactly 1")
			WorldCastHex._lay_hex(e, share, 0, 0, int(row[1]), _hx_life())
		assert_near(WorldEnemies._taken_mul(w, plain), 1.0 + share, 0.000001, "a plain foe")
		assert_near(WorldEnemies._taken_mul(w, elite), 1.0 + share * big, 0.000001, "an elite")
		assert_near(WorldEnemies._taken_mul(w, boss), 1.0 + share * big, 0.000001, "a boss")
		WorldCastHex._lift_hex(plain)
		assert_eq(WorldEnemies._taken_mul(w, plain), 1.0, "after it ends")


func test_every_wizard_hits_harder_and_nobody_does_not() -> void:
	var w := _hx_world(3)
	w.players[2].ai = true # an apprentice is a wizard too
	var share := Spells.level_value(HEX, "taken", 3, 0)
	var e := _hx_foe(w, Vector2(400, 300))
	WorldCastHex._lay_hex(e, share, 0, 0, 0, _hx_life())
	var hit := 10.0
	var was := e.hp
	w._damage_enemy(e, hit, 1, Vector2.ZERO)
	assert_near(was - e.hp, hit * (1.0 + share), 0.0001, "another wizard's hit")
	was = e.hp
	w._damage_enemy(e, hit, 2, Vector2.ZERO)
	assert_near(was - e.hp, hit * w.tune.apprentice_damage * (1.0 + share), 0.0001, "an apprentice's hit")
	was = e.hp
	w._damage_enemy(e, hit, -1, Vector2.ZERO)
	assert_near(was - e.hp, hit, 0.0001, "a hit nobody made (a hazard's, a boss's)")
	was = e.hp
	w._damage_enemy(e, hit, 3, Vector2.ZERO)
	assert_near(was - e.hp, hit, 0.0001, "a seat that left")


func test_the_hex_holds_for_its_life_and_shows_in_the_snapshot() -> void:
	var w := _hx_world()
	var p: World.Player = w.players[0]
	var e := _hx_foe(w, p.pos + Vector2(60, 0))
	var other := _hx_foe(w, p.pos + Vector2(-60, 0), 10.0)
	w._build_grid()
	WorldCasting._cast(w, p, HEX, 1, 0, Vector2.RIGHT)
	assert_eq(World.ENEMY_FLOATS, 10, "no row changes width")
	var en: PackedFloat32Array = w.snapshot()["e"]
	assert_eq(en.size(), World.ENEMY_FLOATS * w.enemies.size())
	var ie := w.enemies.find(e) * World.ENEMY_FLOATS
	var io := w.enemies.find(other) * World.ENEMY_FLOATS
	assert_eq(int(en[ie + World.E_STATUS]) & World.ST_HEXED, World.ST_HEXED, "the bit in the snapshot")
	assert_eq(int(en[io + World.E_STATUS]) & World.ST_HEXED, 0, "not on the other foe")
	var steps := 0
	while e.hex_t > 0.0 and steps < 1000:
		WorldEnemies._update_enemy(w, e, DT)
		steps += 1
		if e.hex_t > 0.0:
			assert_true(_hx_hexed(e), "the bit while it holds")
	var life := Spells.level_value(HEX, "life", 1, 0)
	assert_true(steps >= floori(life / DT) and steps <= floori(life / DT) + 1, "gone after its life: %d steps" % steps)
	_hx_assert_no_hex(e, "after its life")
	en = w.snapshot()["e"]
	assert_eq(int(en[w.enemies.find(e) * World.ENEMY_FLOATS + World.E_STATUS]) & World.ST_HEXED, 0, "the snapshot")


func test_a_second_hex_keeps_the_larger_share() -> void:
	var w := _hx_world(2)
	var a: World.Player = w.players[0]
	var b: World.Player = w.players[1]
	b.pos = a.pos + Vector2(0, 40)
	var e := _hx_foe(w, a.pos + Vector2(80, 20))
	var life := _hx_life()
	var t1 := Spells.level_value(HEX, "taken", 1, 0)
	var t5 := Spells.level_value(HEX, "taken", 5, 0)
	var n1 := Spells.count(HEX, 1, 0)
	var n5 := Spells.count(HEX, 5, 0)
	assert_eq(_hx_throw(w, a, 1, 0), n1)
	e.hex_t = life * 0.5
	assert_eq(_hx_throw(w, b, 5, 0), n5, "seat 1's larger hex takes the foe")
	assert_eq([e.hex_slot, e.hex_jumps, e.hex_mul, e.hex_t], [1, n5, t5, life], "whole, with its full time")
	e.hex_t = life * 0.5
	e.hex_jumps = 1
	assert_eq(_hx_throw(w, a, 1, 0), 0, "a smaller hex does not take it")
	assert_eq([e.hex_slot, e.hex_jumps, e.hex_mul, e.hex_evo], [1, 1, t5, 0], "the larger hex stays whole")
	assert_eq(e.hex_t, life, "and only its time starts again")
	assert_true(e.hex_mul < t1 + t5, "shares never add")
	# EVIL EYE's share is larger still; a hex of the same share takes the foe whole.
	assert_eq(_hx_throw(w, a, Spells.MAX_LEVEL, 1), Spells.count(HEX, Spells.MAX_LEVEL, 1))
	assert_eq([e.hex_slot, e.hex_evo], [0, 1])
	assert_eq(_hx_throw(w, b, Spells.MAX_LEVEL, 1), Spells.count(HEX, Spells.MAX_LEVEL, 1), "the same share")
	assert_eq(e.hex_slot, 1)


# -------------------------------------------------------------------------------------------------------- the jumps --

func test_a_hex_jumps_to_the_nearest_unhexed_foe() -> void:
	var w := _hx_world()
	var jump := Spells.level_value(HEX, "jump", 1, 0)
	var life := _hx_life()
	var at := Vector2(500, 300)
	var slain := _hx_foe(w, at, 1.0)
	var hexed := _hx_foe(w, at + Vector2(0, 20))
	var walking := _hx_foe(w, at + Vector2(-20, 0))
	walking.entering = true
	var near := _hx_foe(w, at + Vector2(30, 0))
	var mid := _hx_foe(w, at + Vector2(-45, 0))
	var out := _hx_foe(w, at + Vector2(0, jump + JUST))
	w._build_grid()
	WorldCastHex._lay_hex(hexed, 0.1, 0, 0, 0, life * 0.5)
	WorldCastHex._lay_hex(slain, 0.35, 0, 3, 0, life)
	slain.hex_t = life * 0.25
	w._damage_enemy(slain, 10.0, 0, Vector2.ZERO)
	assert_true(slain.dead)
	_hx_assert_no_hex(slain, "the slain foe")
	assert_eq([near.hex_slot, near.hex_jumps, near.hex_mul, near.hex_evo, near.hex_t], [0, 2, 0.35, 0, life],
		"the nearest unhexed foe: a jump fewer, its full time, the same share, owner and evolution")
	assert_eq([hexed.hex_mul, hexed.hex_t], [0.1, life * 0.5], "a nearer hexed foe is passed over")
	assert_false(_hx_hexed(walking), "an entering foe is passed over")
	assert_false(_hx_hexed(mid))
	assert_false(_hx_hexed(out))
	# Out of reach, no jump; with no jumps left, or after its time ran out, nothing jumps.
	var w2 := _hx_world()
	var lone := _hx_foe(w2, at, 1.0)
	var far := _hx_foe(w2, at + Vector2(jump + JUST, 0))
	var none := _hx_foe(w2, at + Vector2(0, 200), 1.0)
	var by := _hx_foe(w2, none.pos + Vector2(20, 0))
	var faded := _hx_foe(w2, at + Vector2(0, -200), 1.0)
	var beside := _hx_foe(w2, faded.pos + Vector2(20, 0))
	w2._build_grid()
	WorldCastHex._lay_hex(lone, 0.25, 0, 2, 0, life)
	WorldCastHex._lay_hex(none, 0.25, 0, 0, 0, life)
	WorldCastHex._lay_hex(faded, 0.25, 0, 2, 0, DT * 0.5)
	WorldEnemies._update_enemy(w2, faded, DT)
	_hx_assert_no_hex(faded, "a hex whose time ran out")
	for e: World.Enemy in [lone, none, faded]:
		w2._damage_enemy(e, 10.0, 0, Vector2.ZERO)
		assert_true(e.dead)
	assert_false(_hx_hexed(far), "out of its reach")
	assert_false(_hx_hexed(by), "no jumps left")
	assert_false(_hx_hexed(beside), "its time ran out")
	# A chain of kills hexes at most count + 1 foes in all.
	var w3 := _hx_world()
	var n := Spells.count(HEX, 1, 0)
	var line: Array = []
	for i: int in range(n + 3):
		line.append(_hx_foe(w3, at + Vector2(i * jump * 0.6, 0), 1.0))
	w3._build_grid()
	WorldCastHex._lay_hex(line[0], 0.25, 0, n, 0, life)
	var hexed_in_all := 0
	for k: int in range(n + 3):
		var cur: World.Enemy = null
		for e: World.Enemy in line:
			if not e.dead and _hx_hexed(e):
				cur = e
		if cur == null:
			break
		hexed_in_all += 1
		w3._damage_enemy(cur, 10.0, 0, Vector2.ZERO)
	assert_eq(hexed_in_all, n + 1, "the throw's foe and one for each jump")


func test_the_star_adds_jumps_and_the_empress_widens_them() -> void:
	var n := Spells.count(HEX, 1, 0)
	for star: int in [1, 2]:
		var w := _hx_world()
		var p: World.Player = w.players[0]
		p.upgrades[Upgrades.STAR] = star
		assert_eq(WorldCasting._missiles(p), star)
		var e := _hx_foe(w, p.pos + Vector2(60, 0))
		WorldCasting._cast(w, p, HEX, 1, 0, Vector2.RIGHT)
		assert_eq(e.hex_jumps, n + star, "THE STAR %d" % star)
		assert_eq(w.record.used_by(0, "star"), 1, "THE STAR credited")
		assert_eq(_hx_throw(w, p, 1, 0), n + star, "the caster returns her jumps")
	var area := float(Upgrades.CATALOG[Upgrades.EMPRESS][Upgrades.C_VALUES][2])
	var jump := Spells.level_value(HEX, "jump", 1, 0)
	var at := Vector2(500, 300)
	for empress: bool in [false, true]:
		var w := _hx_world()
		var p: World.Player = w.players[0]
		if empress:
			p.upgrades[Upgrades.EMPRESS] = 3
		var slain := _hx_foe(w, at, 1.0)
		var wide := _hx_foe(w, at + Vector2(jump * area - JUST, 0))
		w._build_grid()
		WorldCastHex._lay_hex(slain, 0.25, 0, 2, 0, _hx_life())
		w._damage_enemy(slain, 10.0, 0, Vector2.ZERO)
		assert_eq(_hx_hexed(wide), empress, "a foe just inside THE EMPRESS's reach, with her: %s" % empress)
		# Her range is not widened.
		var reach := Spells.level_value(HEX, "range", 1, 0)
		var lone := _hx_foe(w, p.pos + Vector2(reach + JUST, 0))
		assert_eq(WorldCastHex._hex_dir(w, p, HEX, 1, 0), Vector2.ZERO, "out of range, with her or not")
		assert_false(_hx_hexed(lone))


# -------------------------------------------------------------------------------------------------------- the burst --

func test_evil_eye_bursts_before_it_jumps() -> void:
	var share := Spells.evo_value(HEX, "burst_share", 1, 0.0)
	var cap := Spells.evo_value(HEX, "burst_max", 1, 0.0)
	var radius := Spells.evo_value(HEX, "burst_r", 1, 0.0)
	var taken := Spells.level_value(HEX, "taken", Spells.MAX_LEVEL, 1)
	assert_true(share > 0.0 and cap > 0.0 and radius > 0.0, "EVIL EYE's row")
	var at := Vector2(500, 300)
	# [the slain foe's full health, THE EMPRESS's level]
	for row: Array in [[20.0, 0], [1000.0, 0], [20.0, 3]]:
		var full: float = row[0]
		var w := _hx_world()
		var p: World.Player = w.players[0]
		if int(row[1]) > 0:
			p.upgrades[Upgrades.EMPRESS] = int(row[1])
		var reach := radius * WorldCasting._area(p)
		var slain := _hx_foe(w, at, full)
		var weak := _hx_foe(w, at + Vector2(10, 0), 1.0)
		var inside := _hx_foe(w, at)
		inside.pos = at + Vector2(0, reach + inside.r - JUST)
		var outside := _hx_foe(w, at)
		outside.pos = at + Vector2(0, -(reach + outside.r + JUST))
		var past_plain := _hx_foe(w, at)
		past_plain.pos = at + Vector2(-(radius + past_plain.r + JUST), 0)
		w._build_grid()
		WorldCastHex._lay_hex(slain, taken, 0, 2, 1, _hx_life())
		w.stat_src = -1
		w._damage_enemy(slain, full * 10.0, 0, Vector2.ZERO)
		var burst := minf(share * full, cap)
		var what := "health %d, THE EMPRESS %d" % [int(full), int(row[1])]
		assert_true(weak.dead, what + ": the burst slew the nearest foe")
		assert_near(inside.maxhp - inside.hp, burst, 0.0001, what + ": a foe whose body is in the burst")
		assert_eq(outside.hp, outside.maxhp, what + ": a foe just past it")
		assert_eq(past_plain.hp < past_plain.maxhp, int(row[1]) > 0, what + ": past the plain burst")
		assert_near(float(w.record.slot_source_damage[0][HEX]), burst * (2.0 if int(row[1]) > 0 else 1.0) + 1.0,
			0.0001, what + ": HEX's damage (the weak foe's one point of health too)")
		_hx_assert_no_hex(weak, what + ": never on a foe the burst slew")
		var left: Array = [inside, outside, past_plain]
		left.sort_custom(func(x: World.Enemy, y: World.Enemy) -> bool: return x.pos.distance_to(at) < y.pos.distance_to(at))
		assert_true(_hx_hexed(left[0]), what + ": then the hex jumps to the nearest foe the burst left alive")
		assert_eq((left[0] as World.Enemy).hex_evo, 1)
	# A plain HEX never bursts.
	var w2 := _hx_world()
	var plain := _hx_foe(w2, at, 20.0)
	var next := _hx_foe(w2, at + Vector2(10, 0))
	w2._build_grid()
	WorldCastHex._lay_hex(plain, 0.25, 0, 0, 0, _hx_life())
	w2._damage_enemy(plain, 100.0, 0, Vector2.ZERO)
	assert_eq(next.hp, next.maxhp, "a plain HEX")
	assert_eq(_hx_events(w2.take_events(), WorldCastHex.HEX_BURST).size(), 0)


func test_a_burst_chains_only_through_hexed_foes() -> void:
	var w := _hx_world()
	var radius := Spells.evo_value(HEX, "burst_r", 1, 0.0)
	var at := Vector2(500, 300)
	# Each foe's burst is its share of its full health: enough to slay a foe left with one point.
	var full := 20.0
	var a := _hx_foe(w, at, full)
	var reach := radius + a.r
	var b := _hx_foe(w, at + Vector2(reach * 0.6, 0), full)
	var c := _hx_foe(w, at + Vector2(reach * 1.4, 0), full)
	var d := _hx_foe(w, at + Vector2(reach * 2.2, 0), full)
	assert_true(minf(Spells.evo_value(HEX, "burst_share", 1, 0.0) * full, Spells.evo_value(HEX, "burst_max", 1, 0.0)) > 1.0)
	for e: World.Enemy in [b, c, d]:
		e.hp = 1.0
	w._build_grid()
	WorldCastHex._lay_hex(a, 0.5, 0, 0, 1, _hx_life())
	WorldCastHex._lay_hex(b, 0.5, 0, 0, 1, _hx_life())
	w.take_events()
	w._damage_enemy(a, full * 2.0, 0, Vector2.ZERO)
	assert_true(a.dead)
	assert_true(b.dead, "A's burst slew B")
	assert_true(c.dead, "B, hexed, burst in turn and slew C")
	assert_false(d.dead, "C held no hex: it did not burst")
	assert_eq(d.hp, 1.0, "D untouched")
	assert_eq(_hx_events(w.take_events(), WorldCastHex.HEX_BURST).size(), 2, "each hexed foe bursts once")


func test_a_burst_puts_back_the_damage_source() -> void:
	var w := _hx_world()
	var at := Vector2(500, 300)
	var e := _hx_foe(w, at, 20.0)
	var o := _hx_foe(w, at + Vector2(12, 0))
	w._build_grid()
	WorldCastHex._lay_hex(e, 0.5, 0, 0, 1, _hx_life())
	w.stat_src = World.SP_ARCANE
	w._damage_enemy(e, 100.0, 0, Vector2.ZERO)
	assert_eq(w.stat_src, World.SP_ARCANE, "put back")
	var by: Dictionary = w.record.slot_source_damage[0]
	assert_near(float(by[World.SP_ARCANE]), 20.0, 0.0001, "the killing hit is the bolt's")
	assert_near(float(by[HEX]), o.maxhp - o.hp, 0.0001, "the burst is HEX's")
	assert_true(o.hp < o.maxhp)


# -------------------------------------------------------------------------------------------------------- THE DEVIL --

func test_the_devil_by_missing_hearts() -> void:
	var w := _hx_world()
	var p: World.Player = w.players[0]
	p.max_hp = 6
	var cap := w.tune.devil_hearts
	assert_true(cap > 0.0 and cap < float(p.max_hp), "the cap counts fewer hearts than she can miss")
	assert_eq(WorldEnemies._devil_mul(w, p), 1.0, "without the card")
	for lv: int in range(1, Upgrades.max_level(Upgrades.DEVIL) + 1):
		p.upgrades[Upgrades.DEVIL] = lv
		var per := float(Upgrades.CATALOG[Upgrades.DEVIL][Upgrades.C_VALUES][lv - 1])
		for missing: int in range(0, 6):
			p.hp = p.max_hp - missing
			assert_near(WorldEnemies._devil_mul(w, p), 1.0 + per * minf(float(missing), cap), 0.000001,
				"level %d, %d missing" % [lv, missing])
		for hp: int in [0, -2]:
			p.hp = hp
			assert_near(WorldEnemies._devil_mul(w, p), 1.0 + per * cap, 0.000001, "fallen: the cap at most")
	p.hp = p.max_hp
	assert_eq(WorldEnemies._devil_mul(w, p), 1.0, "at full hearts: exactly 1")
	# _dealt_mul is A4's product times it.
	p.upgrades[Upgrades.POWER] = 2
	p.armor[Loot.ST_MIGHT] = 0.1
	p.hp = 3
	var a4 := Upgrades.damage_mul(p.upgrades) * (1.0 + 0.1 + w.meta_damage)
	assert_near(WorldEnemies._dealt_mul(w, p), a4 * WorldEnemies._devil_mul(w, p), 0.000001)
	assert_true(WorldEnemies._devil_mul(w, p) > 1.0)
	# The cap is Tuning's.
	w.tune.devil_hearts = 2.0
	p.hp = 1
	var per3 := float(Upgrades.CATALOG[Upgrades.DEVIL][Upgrades.C_VALUES][2])
	assert_near(WorldEnemies._devil_mul(w, p), 1.0 + per3 * 2.0, 0.000001, "a lower cap")


# ------------------------------------------------------------------------------------------------------ the credits --

## Seat 1 acts, seat 0 stands by: every credit lands on the seat whose card acted.
func test_each_credit_at_its_event() -> void:
	var w := _hx_world(2)
	var p: World.Player = w.players[1]
	var reach := Spells.level_value(HEX, "range", 1, 0)
	var first := _hx_foe(w, p.pos + Vector2(reach - 10.0, 0), 1.0)
	var next := _hx_foe(w, first.pos + Vector2(40, 0), 50.0)
	w._build_grid()
	WorldCasting._cast(w, p, HEX, 1, 0, Vector2.RIGHT)
	assert_true(first.dead and _hx_hexed(next))
	assert_eq(w.record.used_by(1, "w_hex"), 2, "a throw and a jump")
	assert_eq(w.record.used_by(0, "w_hex"), 0, "seat 0")
	w._damage_enemy(next, 1.0, 1, Vector2.ZERO)
	w._damage_enemy(next, 1.0, 0, Vector2.ZERO)
	assert_eq(w.record.used("w_hex"), 2, "never at a hit")
	# EVIL EYE: e_hex at its throw and its jump, w_hex flat.
	var w2 := _hx_world(2)
	var q: World.Player = w2.players[1]
	var lone := _hx_foe(w2, q.pos + Vector2(reach - 10.0, 0), 1.0)
	var by := _hx_foe(w2, lone.pos + Vector2(Spells.evo_value(HEX, "burst_r", 1, 0.0) * 2.0, 0))
	w2._build_grid()
	WorldCasting._cast(w2, q, HEX, Spells.MAX_LEVEL, 1, Vector2.RIGHT)
	assert_true(_hx_hexed(by))
	assert_eq(w2.record.used_by(1, "e_hex"), 2, "EVIL EYE's throw and jump")
	assert_eq(w2.record.used("w_hex"), 0, "not HEX's")
	# A burst that hits ten foes and slays none adds no use.
	var at := Vector2(500, 300)
	var burster := _hx_foe(w2, at, 20.0)
	for i: int in range(10):
		_hx_foe(w2, at + Vector2.from_angle(i * TAU / 10.0) * 12.0)
	w2._build_grid()
	WorldCastHex._lay_hex(burster, 0.5, 1, 0, 1, _hx_life())
	w2.take_events()
	w2._damage_enemy(burster, 100.0, 1, Vector2.ZERO)
	assert_eq(_hx_events(w2.take_events(), WorldCastHex.HEX_BURST).size(), 1, "one burst")
	assert_eq(w2.record.used("e_hex"), 2, "the burst adds no use")
	# THE DEVIL: at a cast she makes while she lacks a heart; not at full hearts, not without the card, never at a hit.
	var w3 := _hx_world(2)
	var r: World.Player = w3.players[1]
	r.upgrades[Upgrades.DEVIL] = 1
	WorldCasting._cast(w3, r, World.SP_ARCANE, 1, 0, Vector2.RIGHT)
	assert_eq(w3.record.used("devil"), 0, "at full hearts")
	r.hp = r.max_hp - 1
	WorldCasting._cast(w3, r, World.SP_ARCANE, 1, 0, Vector2.RIGHT)
	assert_eq(w3.record.used_by(1, "devil"), 1, "a cast while she lacks a heart")
	var foe := _hx_foe(w3, Vector2(500, 300))
	w3._damage_enemy(foe, 1.0, 1, Vector2.ZERO)
	assert_eq(w3.record.used("devil"), 1, "never at a hit")
	var s0: World.Player = w3.players[0]
	s0.hp = s0.max_hp - 2
	WorldCasting._cast(w3, s0, World.SP_ARCANE, 1, 0, Vector2.RIGHT)
	assert_eq(w3.record.used_by(0, "devil"), 0, "without the card")


# ---------------------------------------------------------------------------------------------- dealt, run, the hash --

func test_hex_is_dealt_and_cast_in_a_run() -> void:
	for idx: int in [Upgrades.W_HEX, Upgrades.DEVIL, Upgrades.E_HEX]:
		assert_false(Upgrades.UNBUILT.has(idx), Upgrades.key(idx) + " off the shelf")
	assert_true(Upgrades.available({}, Upgrades.W_HEX), "HEX dealt from nothing")
	assert_true(Upgrades.available({}, Upgrades.DEVIL), "THE DEVIL dealt from nothing")
	assert_false(Upgrades.available({Upgrades.W_HEX: Spells.MAX_LEVEL}, Upgrades.E_HEX), "EVIL EYE wants THE DEVIL")
	assert_true(Upgrades.available({Upgrades.W_HEX: Spells.MAX_LEVEL, Upgrades.DEVIL: 1}, Upgrades.E_HEX))
	assert_true(WorldCasting.CASTS.has("hex"))
	assert_true(WorldCasting._has_area(HEX, 0) and WorldCasting._has_area(HEX, 1), "THE EMPRESS widens its jump")
	var w := _hx_world()
	var p: World.Player = w.players[0]
	WorldGrants.give(w, p, Upgrades.W_HEX)
	var foes: Array = []
	for i: int in range(3):
		foes.append(_hx_foe(w, p.pos + Vector2(50 + i * 15, -20 + i * 20), 500.0 + i * 100.0))
	w.take_events()
	var evs: Array = []
	for i: int in range(30):
		w.step(DT, {})
		evs.append_array(w.take_events())
	assert_eq(_hx_casts(evs, HEX).filter(func(ev: Array) -> bool: return int(ev[4]) == 0).size(), 1, "her cast")
	var throws := _hx_events(evs, WorldCastHex.HEX_THROW)
	assert_eq(throws.size(), 1)
	assert_eq(int(throws[0][4]) & Spells.EVO_SLOT_MASK, 0, "her slot")
	assert_true(_hx_hexed(foes[2]), "the toughest of them")


## Four wizards given HEX, EVIL EYE (with its requirements) and THE DEVIL; still inputs, the horde as it comes.
func _hx_run() -> World:
	var w := World.new([0, 1, 2, 3], 7, Tuning.new())
	w.phase = World.PH_FIGHT
	for p: World.Player in w.players.values():
		p.invuln = 999.0
		if p.slot % 2 == 0:
			WorldGrants.give(w, p, Upgrades.E_HEX)
		else:
			for i: int in range(3):
				WorldGrants.give(w, p, Upgrades.W_HEX)
			WorldGrants.give(w, p, Upgrades.DEVIL)
		p.hp = p.max_hp - p.slot
		_hx_foe(w, p.pos + Vector2(40, 30), 3000.0)
	return w


func test_two_runs_of_one_seed_hash_alike() -> void:
	var a := _hx_run()
	var b := _hx_run()
	var hexed := 0
	for s: int in range(12):
		for i: int in range(60):
			a.step(DT, {})
			b.step(DT, {})
		assert_eq(a.state_hash(), b.state_hash(), "second %d" % (s + 1))
	for e: World.Enemy in a.enemies:
		if _hx_hexed(e):
			hexed += 1
	assert_true(hexed > 0, "hexes held")
	assert_true(a.record.used("e_hex") > 0 and a.record.used("w_hex") > 0 and a.record.used("devil") > 0)
	# A hex's time changed in one of them: the runs part within a second.
	for i: int in range(b.enemies.size()):
		if _hx_hexed(b.enemies[i]):
			b.enemies[i].hex_t = DT * 0.5
			break
	var parted := false
	for i: int in range(60):
		a.step(DT, {})
		b.step(DT, {})
		if a.state_hash() != b.state_hash():
			parted = true
			break
	assert_true(parted, "a hex's time is in the run")


# -------------------------------------------------------------------------------------------------------- the bots --

func test_the_bots_know_hex_and_the_devil() -> void:
	var taste: Dictionary = SmashBot.PASSIVE_TASTE
	assert_true(taste.has("devil"))
	assert_true(float(taste["devil"]) < float(taste["power"]), "under STRENGTH")
	assert_true(float(taste["devil"]) < float(taste["swift"]), "under THE CHARIOT")
	var pri: Array[int] = SmashBot.PICK_PRIORITY
	var e_at := pri.find(Upgrades.E_HEX)
	var w_at := pri.find(Upgrades.W_HEX)
	assert_true(e_at >= 0 and w_at >= 0, "both in PICK_PRIORITY")
	var last_evo := -1
	for i: int in range(pri.size()):
		if Upgrades.is_weapon(pri[i]):
			assert_true(e_at < i, "EVIL EYE before every spell")
		if Upgrades.is_evolution(pri[i]):
			last_evo = i
	assert_eq(pri[last_evo], Upgrades.E_BLADES, "DANSE MACABRE the last evolution (job C2)")
	assert_true(w_at < pri.find(Upgrades.W_ARCANE), "the support spells before the single bolt")
	var near := {Upgrades.W_HEX: SmashBot.PAIR_FROM_LEVEL}
	var low := {Upgrades.W_HEX: SmashBot.PAIR_FROM_LEVEL - 1}
	for s: int in range(1, 30):
		assert_eq(SmashBot.new(s, SmashBot.NOVICE).pick_card([Upgrades.MAGNET, Upgrades.DEVIL], {Upgrades.W_HEX: 1}), 1,
			"the novice completes the pair, seed %d" % s)
		assert_eq(SmashBot.new(s, SmashBot.NOVICE).pick_card([Upgrades.W_FIRE, Upgrades.W_HEX], {Upgrades.DEVIL: 1}), 1,
			"from either side, seed %d" % s)
		assert_eq(SmashBot.new(s, SmashBot.CASUAL).pick_card([Upgrades.POWER, Upgrades.DEVIL], near), 1,
			"the casual at PAIR_FROM_LEVEL, seed %d" % s)
		assert_eq(SmashBot.new(s, SmashBot.CASUAL).pick_card([Upgrades.POWER, Upgrades.DEVIL], low), 0,
			"and not below it, seed %d" % s)
	var vet := SmashBot.new(1, SmashBot.VETERAN)
	var top := {Upgrades.W_HEX: Spells.MAX_LEVEL}
	assert_eq(vet._plan_target(top), Upgrades.E_HEX, "the veteran plans EVIL EYE")
	assert_eq(vet.pick_card([Upgrades.QUICK, Upgrades.DEVIL], top), 1, "and takes THE DEVIL for it")
	assert_eq(vet.pick_card([Upgrades.QUICK, Upgrades.E_HEX], {Upgrades.W_HEX: Spells.MAX_LEVEL, Upgrades.DEVIL: 1}), 1)


## A hurt casual on an empty floor with a potion on it plays the same with THE DEVIL as without: no bot seeks hurt.
func test_no_bot_seeks_hurt_for_the_devil() -> void:
	var seen: Array = []
	var healed: Array = []
	for held: bool in [false, true]:
		var w := World.new([0], 5, Tuning.new())
		w.phase = World.PH_INTRO
		w.phase_t = 999.0
		var p: World.Player = w.players[0]
		p.hp = p.max_hp - 2
		if held:
			p.upgrades[Upgrades.DEVIL] = 1
		WorldDrops._drop(w, World.PK_POTION, p.pos + Vector2(70, 30), Vector2.ZERO, 999.0)
		var bot := SmashBot.new(3, SmashBot.CASUAL)
		var inputs: Array = []
		for i: int in range(180):
			var inp := bot.decide_in_world(w, 0)
			inputs.append(inp)
			w.step(DT, {0: inp})
		seen.append(inputs)
		healed.append(p.hp)
	assert_eq(seen[0].size(), seen[1].size())
	var same := true
	for i: int in range(seen[0].size()):
		same = same and seen[0][i] == seen[1][i]
	assert_true(same, "the same inputs with THE DEVIL and without")
	assert_eq(healed[0], healed[1], "the same hearts after")
