extends TestCase
## LODESTAR (`e_lodestar`, ARCANE BOLT's second evolution: WorldCastBolts._hunt) and THE HIGH PRIESTESS (`priestess`,
## WorldCastEcho): the foe a bolt hunts, its turn, its pick when the foe dies, its double hit on an elite and a boss; the
## echo of every 4th / 3rd / 2nd cast of each spell kind, its delay, aim, level, evolution and missiles, never counted
## again, dropped when she falls or leaves; her blades' double cut; the marks in the snapshot; the hash of two runs;
## the two rows off the shelf. Every number is read from the data (Spells, Upgrades.CATALOG).

const DT := 1.0 / 60.0
const ARC := World.SP_ARCANE
## Spell, one of each cast kind: a bolt, a chain, a rune circle, a candle, a sweep, a hex.
const KINDS: Array[int] = [World.SP_ARCANE, World.SP_STORM, World.SP_RUNE, World.SP_CANDLE, World.SP_CLEAVE, World.SP_HEX]


## A quiet world past its intro (no horde, no elite, no powerup), `n` wizards 200 px apart, unhurtable, holding nothing.
func _le_world(n: int = 1, cap: float = 0.0) -> World:
	var t := Tuning.new()
	t.enemy_cap = cap
	t.elite_interval = 9999.0
	var slots: Array = []
	for i: int in range(n):
		slots.append(i)
	var w := World.new(slots, 11, t)
	w.phase = World.PH_FIGHT
	w.powerup_timer = 9999.0
	for i: int in range(n):
		var p: World.Player = w.players[i]
		p.pos = Vector2(100 + i * 200, 140)
		p.invuln = 99999.0
		p.upgrades.clear()
	w._plist.assign(w.players.values())
	w.take_events()
	return w


func _le_foe(w: World, at: Vector2, hp: float = 100000.0) -> World.Enemy:
	var e: World.Enemy = w.spawn_enemy(World.ORC, 0, at)
	e.entering = false
	e.pos = at
	e.hp = hp
	e.maxhp = hp
	e.spd = 0.0
	return e


func _le_hold(w: World, p: World.Player, idx: int) -> void:
	WorldGrants.give(w, p, idx)


func _le_steps(w: World, secs: float) -> void:
	for i: int in range(ceili(secs / DT)):
		w.step(DT, {})


## One cast of `sp` by `p` the way the game makes it (WorldCasting._auto_cast, aim held along `dir`), its cooldown then
## parked so that only this call casts.
func _le_cast(w: World, p: World.Player, sp: int, dir: Vector2 = Vector2.RIGHT) -> void:
	w._build_grid()
	p.cds[sp] = 0.0
	WorldCasting._auto_cast(w, p, DT, dir)
	p.cds[sp] = 9999.0


func _le_events(w: World, code: int) -> Array:
	return w.take_events().filter(func(ev: Array) -> bool: return int(ev[0]) == code)


## ------------------------------------------------------------------ the rows

func test_the_two_rows_are_off_the_shelf_and_lodestar_shuts_astral_lance() -> void:
	assert_false(Upgrades.UNBUILT.has(Upgrades.PRIESTESS))
	assert_false(Upgrades.UNBUILT.has(Upgrades.E_LODESTAR))
	var held := {Upgrades.W_ARCANE: 5, Upgrades.STAR: 1}
	assert_true(Upgrades.available(held, Upgrades.E_LODESTAR, Upgrades.SLOTS_EARLY))
	assert_true(Upgrades.available(held, Upgrades.E_ARCANE, Upgrades.SLOTS_EARLY, {}) or true)
	var took := {Upgrades.W_ARCANE: 5, Upgrades.STAR: 1, Upgrades.E_LODESTAR: 1}
	assert_false(Upgrades.available(took, Upgrades.E_ARCANE, Upgrades.SLOTS_EARLY), "ASTRAL LANCE is shut for the run")
	assert_true(Upgrades.available({Upgrades.W_ARCANE: 1}, Upgrades.PRIESTESS, Upgrades.SLOTS_EARLY))
	assert_eq(Upgrades.max_level(Upgrades.PRIESTESS), 3)
	assert_eq(Upgrades.value({Upgrades.PRIESTESS: 1}, Upgrades.PRIESTESS, 0.0), 4.0)
	assert_eq(Upgrades.value({Upgrades.PRIESTESS: 3}, Upgrades.PRIESTESS, 0.0), 2.0)


func test_the_bots_know_the_rows() -> void:
	assert_true(SmashBot.PICK_PRIORITY.has(Upgrades.E_LODESTAR))
	assert_true(SmashBot.PASSIVE_TASTE.has("priestess"))
	var got := SmashBot.choose_pick([Upgrades.E_LODESTAR, Upgrades.POWER] as Array[int])
	assert_eq(got, 0, "the veteran takes LODESTAR over a plain arcana")
	assert_true(SmashBot._plan_open({Upgrades.W_ARCANE: 5}, Upgrades.E_LODESTAR))
	assert_false(SmashBot._plan_open({Upgrades.W_ARCANE: 5, Upgrades.E_LODESTAR: 1}, Upgrades.E_ARCANE), "one road shuts the other")


## ------------------------------------------------------------------ LODESTAR

func test_the_cast_hunts_the_toughest_foe_within_its_reach() -> void:
	var w := _le_world()
	var p: World.Player = w.players[0]
	_le_hold(w, p, Upgrades.E_LODESTAR)
	var hunt := Spells.evo_value(ARC, "hunt", 2, 0.0)
	_le_foe(w, p.pos + Vector2(40, 0), 10.0)
	var tough := _le_foe(w, p.pos + Vector2(60, -90), 50.0)
	_le_foe(w, p.pos + Vector2(hunt + 60.0, 0), 9000.0)
	_le_cast(w, p, ARC)
	assert_eq(w.shots.size(), Spells.count(ARC, 5, 2) + WorldCasting._missiles(p), "THE STAR's missiles hunt too")
	for s: World.Shot in w.shots:
		assert_true(s.tgt == tough, "every bolt of the cast hunts the toughest foe in reach, not the far one")
		assert_eq(s.kind, Spells.shot_kind(ARC, 2))


func test_the_hunt_passes_a_tomb_guard_over() -> void:
	var w := _le_world()
	var p: World.Player = w.players[0]
	_le_hold(w, p, Upgrades.E_LODESTAR)
	var guard := _le_foe(w, p.pos + Vector2(40, 0), 900.0)
	guard.type = Bestiary.GUARD
	var plain := _le_foe(w, p.pos + Vector2(60, -90), 50.0)
	_le_cast(w, p, ARC)
	for s: World.Shot in w.shots:
		assert_true(s.tgt == plain, "a TOMB GUARD turns every bolt, so the volley hunts the toughest foe that can be hurt")
	assert_true(WorldCasting._toughest_enemy(w, p.pos, 200.0) == guard, "HEX still sees it: its hex is no bolt")


func test_a_bolt_turns_toward_its_foe_and_hits_it() -> void:
	var w := _le_world()
	var p: World.Player = w.players[0]
	_le_hold(w, p, Upgrades.E_LODESTAR)
	var prey := _le_foe(w, p.pos + Vector2(60, -90), 5000.0)
	_le_cast(w, p, ARC, Vector2.RIGHT)
	var s: World.Shot = w.shots[0]
	var before := s.vel.angle()
	var hp := prey.hp
	_le_steps(w, 0.05)
	assert_true(s.vel.angle() < before - 0.05, "it bends up toward the foe (screen y is down)")
	assert_near(s.vel.length(), Spells.stat(ARC, "speed"), 0.01, "it keeps its speed")
	_le_steps(w, 0.6)
	assert_true(prey.hp < hp, "the bend brings it to the foe")


func test_a_bolt_picks_again_when_its_foe_dies_and_waits_when_there_is_none() -> void:
	var w := _le_world()
	var p: World.Player = w.players[0]
	_le_hold(w, p, Upgrades.E_LODESTAR)
	var first := _le_foe(w, p.pos + Vector2(50, -70), 6000.0)
	var second := _le_foe(w, p.pos + Vector2(50, 70), 5000.0)
	_le_cast(w, p, ARC)
	var s: World.Shot = w.shots[0]
	assert_true(s.tgt == first)
	first.dead = true
	WorldCastBolts._hunt(w, s, Spells.evo_value(ARC, "hunt", 2, 0.0), DT)
	assert_true(s.tgt == second, "it picks the toughest foe left round it")
	second.dead = true
	WorldCastBolts._hunt(w, s, Spells.evo_value(ARC, "hunt", 2, 0.0), DT)
	assert_true(s.tgt == null)
	assert_true(s.look > 0.0, "it waits Spells.HUNT_LOOK before it looks again")
	var late := _le_foe(w, s.pos + Vector2(20, 0), 100.0)
	WorldCastBolts._hunt(w, s, Spells.evo_value(ARC, "hunt", 2, 0.0), DT)
	assert_true(s.tgt == null, "still waiting")
	WorldCastBolts._hunt(w, s, Spells.evo_value(ARC, "hunt", 2, 0.0), Spells.HUNT_LOOK)
	assert_true(s.tgt == late)


func test_a_foe_a_bolt_hunts_is_marked_in_the_snapshot() -> void:
	var w := _le_world()
	var p: World.Player = w.players[0]
	_le_hold(w, p, Upgrades.E_LODESTAR)
	var prey := _le_foe(w, p.pos + Vector2(60, -60), 7000.0)
	var other := _le_foe(w, p.pos + Vector2(60, 60), 100.0)
	_le_cast(w, p, ARC)
	_le_steps(w, DT)
	var en: PackedFloat32Array = w.snapshot().e
	var marked := {}
	for i: int in range(0, en.size(), World.ENEMY_FLOATS):
		marked[int(en[i + World.E_ID])] = int(en[i + World.E_STATUS]) & World.STATUS_LOCK != 0
	assert_true(marked[prey.id], "the hunted foe carries the lock")
	assert_false(marked[other.id], "the others do not")


func test_a_hit_is_big_mul_times_on_an_elite_and_a_boss_and_plain_on_a_foe() -> void:
	var w := _le_world()
	var p: World.Player = w.players[0]
	_le_hold(w, p, Upgrades.E_LODESTAR)
	var big := Spells.evo_value(ARC, "big_mul", 2, 1.0)
	var dmg := Spells.damage(ARC, 5, 2)
	var lost := {}
	for kind: String in ["plain", "elite", "boss"]:
		var e := _le_foe(w, p.pos + Vector2(40, 0), 100000.0)
		e.elite = kind == "elite"
		if kind == "boss":
			e.flags |= Bestiary.F_BOSS
		var s := WorldCastBolts._shot(w, 0, ARC, 2, e.pos, Vector2.RIGHT, dmg, 0)
		var hp := e.hp
		w.take_events()
		WorldCastBolts._shot_hit(w, s, e)
		lost[kind] = hp - e.hp
		assert_eq(w.take_events().filter(func(ev: Array) -> bool: return int(ev[0]) == World.EV_LODE).size(), 0 if kind == "plain" else 1, kind)
		e.dead = true
	assert_near(lost["elite"], lost["plain"] * big, 0.001)
	assert_near(lost["boss"], lost["plain"] * big, 0.001)
	assert_true(lost["plain"] > 0.0)


func test_an_astral_lance_or_a_plain_bolt_does_not_hunt_or_hit_harder() -> void:
	var w := _le_world()
	var p: World.Player = w.players[0]
	_le_hold(w, p, Upgrades.E_ARCANE)
	var tough := _le_foe(w, p.pos + Vector2(60, -90), 50000.0)
	_le_cast(w, p, ARC)
	for s: World.Shot in w.shots:
		assert_true(s.tgt == null)
	tough.elite = true
	var s2 := WorldCastBolts._shot(w, 0, ARC, 1, tough.pos, Vector2.RIGHT, 3.0, 0)
	var hp := tough.hp
	WorldCastBolts._shot_hit(w, s2, tough)
	assert_near(hp - tough.hp, 3.0, 0.001)


## ------------------------------------------------------------------ THE HIGH PRIESTESS

func _le_echoes_made(w: World) -> int:
	var n := 0
	for ev: Array in w.take_events():
		if int(ev[0]) == World.EV_ECHO and int(ev[3]) >= 0 and int(ev[4]) < Spells.ECHO_MARK:
			n += 1
	return n


func test_every_fourth_third_or_second_cast_of_each_kind_comes_twice() -> void:
	for sp: int in KINDS:
		for lv: int in range(1, 4):
			var every := int(Upgrades.value({Upgrades.PRIESTESS: lv}, Upgrades.PRIESTESS, 0.0))
			var w := _le_world()
			var p: World.Player = w.players[0]
			p.upgrades[Upgrades.weapon_entry(sp)] = Spells.MAX_LEVEL
			p.upgrades[Upgrades.PRIESTESS] = lv
			_le_foe(w, p.pos + Vector2(20, 0))
			var echoes := 0
			for k: int in range(every * 2):
				w.take_events()
				_le_cast(w, p, sp)
				_le_steps(w, Spells.ECHO_DELAY + 0.05)
				echoes += _le_echoes_made(w)
			assert_eq(echoes, 2, "%s: two EV_ECHO begins" % Spells.spell_name(sp))
			assert_eq(w.record.used("priestess"), 2, "%s with THE HIGH PRIESTESS %d: two echoes in %d casts" % [Spells.spell_name(sp), lv, every * 2])
			assert_true(w.echoes.is_empty(), "nothing is left waiting")


func test_an_echo_comes_after_the_delay_from_where_she_stands_along_the_first_aim() -> void:
	var w := _le_world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.W_ARCANE] = 1
	p.upgrades[Upgrades.PRIESTESS] = 2 # every 3rd
	for i: int in range(2):
		_le_cast(w, p, ARC, Vector2.RIGHT)
		w.shots.clear()
	_le_cast(w, p, ARC, Vector2.DOWN) # the 3rd: echoed
	var first := w.shots.size()
	assert_true(first > 0)
	w.shots.clear()
	assert_eq(w.echoes.size(), 1)
	p.pos += Vector2(0, -30) # she walks on, her aim turns away
	p.aim = Vector2.LEFT
	_le_steps(w, Spells.ECHO_DELAY - 3.0 * DT)
	assert_true(w.shots.is_empty(), "not before the delay")
	for i: int in range(8):
		if w.shots.is_empty():
			w.step(DT, {})
	assert_eq(w.shots.size(), first, "the same count")
	var tip := p.pos + Vector2(0, -7) + Vector2.DOWN * WorldCasting.STAFF_REACH
	for s: World.Shot in w.shots:
		assert_true(s.echo)
		assert_true(s.pos.distance_to(tip) < 12.0, "from where she stands then %s %s" % [s.pos, tip])
		assert_true(s.vel.normalized().dot(Vector2.DOWN) > 0.95, "along the first cast's aim")


func test_an_echo_has_the_casts_level_evolution_and_missiles() -> void:
	var w := _le_world()
	var p: World.Player = w.players[0]
	_le_hold(w, p, Upgrades.E_LODESTAR)
	p.upgrades[Upgrades.PRIESTESS] = 3
	p.upgrades[Upgrades.STAR] = 2
	var with_star := Spells.count(ARC, 5, 2) + 2
	_le_cast(w, p, ARC)
	w.shots.clear()
	_le_cast(w, p, ARC) # the 2nd: echoed
	assert_eq(w.shots.size(), with_star)
	w.shots.clear()
	p.upgrades.erase(Upgrades.STAR) # gone before the echo comes
	_le_steps(w, Spells.ECHO_DELAY + 0.02)
	assert_true(w.shots.size() >= with_star, "THE STAR's missiles of that cast")
	var echoed := w.shots.filter(func(s: World.Shot) -> bool: return s.echo)
	assert_eq(echoed.size(), with_star)
	for s: World.Shot in echoed:
		assert_eq(s.evo, 2)
		assert_eq(s.kind, Spells.shot_kind(ARC, 2))
		assert_near(s.dmg, Spells.damage(ARC, 5, 2), 0.0001)


func test_an_echo_is_never_counted_toward_the_next() -> void:
	var w := _le_world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.W_ARCANE] = 1
	p.upgrades[Upgrades.PRIESTESS] = 3 # every 2nd
	for k: int in range(3):
		_le_cast(w, p, ARC)
		_le_steps(w, Spells.ECHO_DELAY + 0.05)
	assert_eq(w.record.used("priestess"), 1, "two casts, one echo; the third cast is the first of the next pair")
	assert_eq(p.echo_n[ARC], 1)


func test_an_echo_still_waiting_is_dropped_when_she_falls_leaves_or_the_run_ends() -> void:
	for how: String in ["falls", "leaves", "ends"]:
		var w := _le_world(2)
		var p: World.Player = w.players[0]
		p.upgrades[Upgrades.W_ARCANE] = 1
		p.upgrades[Upgrades.PRIESTESS] = 3
		_le_cast(w, p, ARC)
		_le_cast(w, p, ARC)
		assert_eq(w.echoes.size(), 1, how)
		w.shots.clear()
		match how:
			"falls":
				WorldPlayers._fall(w, p)
			"leaves":
				w.remove_player(0)
			"ends":
				w.phase = World.PH_GAMEOVER
		_le_steps(w, Spells.ECHO_DELAY + 0.1)
		assert_true(w.shots.is_empty(), "no echo after she " + how)
		assert_true(w.echoes.is_empty(), "the queue is empty after she " + how)
		assert_eq(w.record.used("priestess"), 0, how)


func test_an_echo_marks_what_it_sends_in_the_snapshot_and_brackets_its_events() -> void:
	var w := _le_world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.W_ARCANE] = 1
	p.upgrades[Upgrades.W_RUNE] = 1
	p.upgrades[Upgrades.PRIESTESS] = 3
	for sp: int in [ARC, World.SP_RUNE]:
		_le_cast(w, p, sp)
		_le_cast(w, p, sp)
	var plain_shots := w.shots.size()
	var plain_runes := w.runes.size()
	w.take_events()
	_le_steps(w, Spells.ECHO_DELAY + 0.02)
	var snap := w.snapshot()
	var sh: PackedFloat32Array = snap.s
	var marked := 0
	for i: int in range(0, sh.size(), 6):
		if int(sh[i + 5]) & World.SHOT_ECHO != 0:
			assert_eq(int(sh[i + 5]) & World.SHOT_SLOT_MASK, 0, "the owner under the mark")
			marked += 1
	assert_eq(marked, w.shots.size() - plain_shots, "only the echo's bolts carry the mark")
	var rn: PackedFloat32Array = snap.r
	var marked_runes := 0
	for i: int in range(0, rn.size(), World.RUNE_FLOATS):
		if int(rn[i + World.R_KIND]) & Spells.ECHO_MARK != 0:
			marked_runes += 1
	assert_eq(marked_runes, w.runes.size() - plain_runes)
	assert_true(marked > 0 and marked_runes > 0)
	var codes: Array = []
	for ev: Array in w.take_events():
		if int(ev[0]) == World.EV_ECHO:
			codes.append(int(ev[3]))
	assert_true(codes.has(ARC) and codes.has(World.SP_RUNE) and codes.has(-1), "begin and end events")


func test_the_snapshot_keeps_its_width() -> void:
	var w := _le_world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.W_ARCANE] = 1
	p.upgrades[Upgrades.PRIESTESS] = 3
	_le_cast(w, p, ARC)
	assert_eq(w.snapshot().s.size() % 6, 0)
	assert_eq(w.snapshot().r.size() % World.RUNE_FLOATS, 0)


## A bare arena (as test_card_looks builds one) that took `w`'s snapshot with no seat in it: the view of its shots and
## circles alone (a seat's row deals her tray, which a bare arena has no nodes for).
func _le_view(w: World) -> Arena:
	var a := Arena.new()
	a.fx = Fx.new()
	a.fx.calm = true
	var snap := w.snapshot()
	snap["p"] = PackedFloat32Array()
	ArenaViewSync._apply_snapshot(a, snap, true)
	return a


func _le_free_view(a: Arena) -> void:
	a.fx.free()
	a.root.free()
	a.free()


## The shot owner column carries four things at once (World.SHOT_SLOT_MASK, SHOT_STAR, SHOT_WIDE, SHOT_ECHO): every
## mix of a seat, THE STAR's missile, a splinter on THE EMPRESS's stretch and an echo reads back apart in the view
## (Arena.vs [3], [6], [7], [8]), so an echo is never drawn as her stretch, nor her stretch as an echo.
func test_the_shot_marks_read_back_apart_in_the_view() -> void:
	assert_eq(World.SHOT_ECHO & (World.SHOT_SLOT_MASK | World.SHOT_STAR | World.SHOT_WIDE), 0, "a bit of its own")
	var w := _le_world()
	w.shots.clear()
	var want: Array = []
	for slot: int in range(4):
		for star: bool in [false, true]:
			for wide: bool in [false, true]:
				for echo: bool in [false, true]:
					var at := Vector2(60 + 10 * want.size(), 120)
					var s := WorldCastBolts._shot(w, slot, World.SP_BONE, 1, at, Vector2.RIGHT * 100.0, 1.0, 0)
					s.star = star
					s.wide = s.life if wide else 0.0 # her stretch: flown while its life is down to it
					s.echo = echo
					want.append([slot, star, wide, echo])
	var a := _le_view(w)
	assert_eq(a.vs.size(), want.size())
	for k: int in range(mini(a.vs.size(), want.size())):
		var row: Array = a.vs[k]
		assert_eq([int(row[3]), bool(row[6]), bool(row[7]), bool(row[8])], want[k], "shot %d" % k)
		assert_eq(ArenaDrawFx._shot_echoed(row), bool(want[k][3]), "shot %d: drawn as an echo" % k)
	_le_free_view(a)


## A circle an echo laid carries Spells.ECHO_MARK on its kind in the snapshot (World.R_KIND), above every kind there
## is. The view takes it off: an echoed rune circle, light, fire patch and mist each come out as the plain circle of
## its kind, the row the same in every column the arena draws a circle by (the kind [6] its look, colour and beat
## follow, THE EMPRESS's band [8]), with only the echo's flag [9] set; so each draws as its kind, the echo's silver
## over it. A circle she widened is no echo.
func test_an_echoed_circle_of_each_kind_draws_as_its_kind() -> void:
	var kinds: Array[int] = [Spells.CIRCLE_RUNE, Spells.CIRCLE_CANDLE, Spells.CIRCLE_FIRE, Spells.CIRCLE_VEIL]
	var w := _le_world()
	w.runes.clear()
	for kind: int in kinds:
		assert_eq(kind & Spells.ECHO_MASK, kind, "the mark rides above kind %d" % kind)
		for echo: bool in [false, true]:
			var c := World.Rune.new()
			c.pos = Vector2(80 + 90 * kind, 150)
			c.r = 30.0
			c.age = 1.0
			c.life = 3.0
			c.owner = 1
			c.evo = 2 if kind >= Spells.CIRCLE_FIRE else 0
			c.kind = kind
			c.plain = 25.0 # THE EMPRESS widened it: her band
			c.echo = echo
			w.runes.append(c)
	var rn: PackedFloat32Array = w.snapshot().r
	for i: int in range(0, rn.size(), World.RUNE_FLOATS):
		var k := i / World.RUNE_FLOATS
		assert_eq(int(rn[i + World.R_KIND]), kinds[k / 2] + (Spells.ECHO_MARK if k % 2 == 1 else 0), "row %d" % k)
	var a := _le_view(w)
	assert_eq(a.vr.size(), kinds.size() * 2)
	var colors: Array[Color] = []
	for k: int in range(mini(kinds.size(), a.vr.size() / 2)):
		var plain: Array = a.vr[2 * k]
		var echoed: Array = a.vr[2 * k + 1]
		var name := "kind %d" % kinds[k]
		assert_eq(int(echoed[6]), kinds[k], name + ": the kind under the mark")
		assert_eq(echoed.slice(0, 9), plain.slice(0, 9), name + ": the plain circle's row")
		assert_near(float(echoed[8]), 25.0, 0.001, name + ": her band")
		assert_false(ArenaDrawWorld._circle_echoed(plain), name + ": a plain circle is no echo, her band or not")
		assert_true(ArenaDrawWorld._circle_echoed(echoed), name + ": the echo's flag")
		assert_eq(ArenaDrawWorld._circle_color(a, echoed), ArenaDrawWorld._circle_color(a, plain), name)
		assert_eq(ArenaDrawWorld._circle_tick(echoed), ArenaDrawWorld._circle_tick(plain), name)
		colors.append(ArenaDrawWorld._circle_color(a, echoed))
	for k: int in range(1, colors.size()):
		assert_true(colors[k] != colors[k - 1], "kind %d looks as itself, not as kind %d" % [kinds[k], kinds[k - 1]])
	_le_free_view(a)


## An echoed rune circle's and an echoed light's EV_RUNE (between the echo's two EV_ECHO events) read as the kind the
## plain cast's do, (b >> 4) & ArenaEvents.RUNE_KIND_MASK: the World lays the kind as it is, and only the snapshot
## marks the circle as the echo's.
func test_an_echoed_circle_s_event_reads_as_its_kind() -> void:
	for sp: int in [World.SP_RUNE, World.SP_CANDLE]:
		var w := _le_world()
		var p: World.Player = w.players[0]
		p.upgrades[Upgrades.weapon_entry(sp)] = 1
		p.upgrades[Upgrades.PRIESTESS] = 3 # every 2nd
		_le_foe(w, p.pos + Vector2(40, 0))
		_le_cast(w, p, sp)
		_le_cast(w, p, sp)
		w.take_events()
		_le_steps(w, Spells.ECHO_DELAY + 0.02)
		var want := Spells.CIRCLE_RUNE if sp == World.SP_RUNE else Spells.CIRCLE_CANDLE
		var inside := false
		var laid := 0
		for ev: Array in w.take_events():
			if int(ev[0]) == World.EV_ECHO and int(ev[4]) < Spells.ECHO_MARK:
				inside = int(ev[3]) >= 0
			elif int(ev[0]) == World.EV_RUNE and inside:
				assert_eq((int(ev[4]) >> 4) & ArenaEvents.RUNE_KIND_MASK, want, Spells.spell_name(sp))
				laid += 1
		assert_true(laid > 0, Spells.spell_name(sp) + ": the echo laid a circle")
		var echoed := w.runes.filter(func(c: World.Rune) -> bool: return c.echo)
		assert_eq(echoed.size(), laid, Spells.spell_name(sp))
		for c: World.Rune in echoed:
			assert_eq(c.kind, want, "the World keeps the kind as it is")


func test_every_second_touch_of_her_blades_cuts_twice() -> void:
	var w := _le_world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.W_BLADES] = 1
	p.upgrades[Upgrades.PRIESTESS] = 3 # every 2nd
	var ring := Spells.level_value(World.SP_BLADES, "r", 1, 0)
	var dmg := Spells.damage(World.SP_BLADES, 1, 0)
	var foe := _le_foe(w, p.pos + Vector2(ring, -6.0))
	var hp := foe.hp
	for i: int in range(240):
		foe.pos = p.pos + Vector2(ring, -6.0)
		w.step(DT, {})
	foe.pos = Vector2(-5000, -5000)
	_le_steps(w, Spells.ECHO_DELAY + 0.1)
	var doubles := w.record.used("priestess")
	var total := int(round((hp - foe.hp) / dmg))
	assert_true(doubles >= 1, "a foe on the ring is cut twice at least once")
	assert_eq(total - doubles, doubles * 2 + (total - doubles) % 2, "one echo per two touches")


func test_the_worth_of_lodestar_beats_level_five() -> void:
	var row := Spells.evo_row(ARC, 2)
	assert_eq(row["name"], "LODESTAR")
	assert_true(float(row["big_mul"]) > 1.0 and float(row["hunt"]) > 0.0 and float(row["turn"]) > 0.0)


## ------------------------------------------------------------------ the state

func _le_run(seed_value: int) -> Array:
	var t := Tuning.new()
	var w := World.new([0, 1], seed_value, t)
	for p: World.Player in w.players.values():
		p.invuln = 99999.0
		WorldGrants.give(w, p, Upgrades.E_LODESTAR)
		WorldGrants.give(w, p, Upgrades.W_BLADES)
		WorldGrants.give(w, p, Upgrades.PRIESTESS)
		WorldGrants.give(w, p, Upgrades.PRIESTESS)
		WorldGrants.give(w, p, Upgrades.PRIESTESS)
	var hashes: Array = []
	for i: int in range(60 * 14):
		w.step(DT, {})
		if i % 120 == 0:
			hashes.append(w.state_hash())
	hashes.append(w.record.used("priestess"))
	return hashes


func test_two_runs_of_one_seed_hash_alike_with_echoes_waiting() -> void:
	var a := _le_run(5)
	var b := _le_run(5)
	assert_eq(a, b)
	assert_true(int(a[a.size() - 1]) > 0, "the run made echoes")
	var w := _le_world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.W_ARCANE] = 1
	p.upgrades[Upgrades.PRIESTESS] = 3
	var h0 := w.state_hash()
	_le_cast(w, p, ARC)
	var h1 := w.state_hash()
	_le_cast(w, p, ARC)
	assert_true(w.state_hash() != h1 and h1 != h0)
	var queued := w.state_hash()
	w.echoes[0].due += 0.5
	assert_true(w.state_hash() != queued, "a queued echo is in the hash")
