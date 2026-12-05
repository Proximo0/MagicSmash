extends TestCase
## GREEK FIRE and WINTER VEIL, the second evolutions of FIREBALL and FROST FAN (content list § 40), and the two circle
## kinds they lay (docs/stage3_brief.md § 4.7), both kept by WorldCastCircles: a blast's burning patch
## (Spells.CIRCLE_FIRE) and the mist that stays on its wizard (Spells.CIRCLE_VEIL). Also what they credit, what the
## view gets, the two roads of each spell and the bots' choice between them, and the circles a rune or candle cast
## places (each cluster counted once a cast: the very circles it placed before).

const DT := 1.0 / 60.0
## Past a reach by this many px: just outside it.
const JUST := 2.0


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


## A tough orc that has walked in.
func _orc(w: World, at: Vector2) -> World.Enemy:
	var e: World.Enemy = w.spawn_enemy(World.ORC, 0, at)
	e.entering = false
	e.hp = 100000.0
	e.maxhp = 100000.0
	return e


## A fireball of seat `slot` at `at` flying right: evolution `evo` 2 is GREEK FIRE, 1 THUNDERFIRE, 0 a plain one.
func _fireball(w: World, at: Vector2, evo: int = 2, slot: int = 0) -> World.Shot:
	return WorldCastBolts._shot(w, slot, World.SP_FIRE, evo, at, Vector2(200, 0), 1.0, 0)


## The circles step as World.step steps them (the grid, the wizards' list, the circles, then the filter that takes a
## spent one) for `seconds` of game time.
func _burn(w: World, seconds: float) -> void:
	for _i: int in range(roundi(seconds / DT)):
		w._build_grid()
		w._plist.assign(w.players.values())
		WorldCastCircles._update_runes(w, DT)
		w.runes = w.runes.filter(func(c: World.Rune) -> bool: return c.age < c.life)


## Burns `seconds` and returns each step at which `e` lost hit points, as [step, amount] pairs (steps from 1).
func _ticks(w: World, e: World.Enemy, seconds: float) -> Array:
	var out: Array = []
	for i: int in range(roundi(seconds / DT)):
		var hp := e.hp
		_burn(w, DT)
		if e.hp < hp:
			out.append([i + 1, hp - e.hp])
	return out


func _of_kind(w: World, kind: int) -> Array[World.Rune]:
	var out: Array[World.Rune] = []
	for c: World.Rune in w.runes:
		if c.kind == kind:
			out.append(c)
	return out


## The mists of seat `slot` still on (kind CIRCLE_VEIL, not spent).
func _mists_of(w: World, slot: int) -> Array[World.Rune]:
	var out: Array[World.Rune] = []
	for c: World.Rune in _of_kind(w, Spells.CIRCLE_VEIL):
		if c.owner == slot and c.age < c.life:
			out.append(c)
	return out


func _codes(evs: Array, code: int) -> Array:
	return evs.filter(func(ev: Array) -> bool: return int(ev[0]) == code)


## The damage seat `slot` has dealt as source `src` (Results.slot_source_damage).
func _dealt(w: World, slot: int, src: int) -> float:
	return float((w.record.slot_source_damage.get(slot, {}) as Dictionary).get(src, 0.0))


## How many ticks a GREEK FIRE patch gives a foe that stands in it: patch_life / patch_tick (the first at RUNE_ARM).
func _patch_ticks() -> int:
	return roundi(Spells.evo_value(World.SP_FIRE, "patch_life", 2, 0.0) / Spells.evo_value(World.SP_FIRE, "patch_tick", 2, 0.0))


# ------------------------------------------------------------------------------------------------ the two rows --

func test_the_rows_hold_the_content_list_s_numbers() -> void:
	var greek := Spells.evo_row(World.SP_FIRE, 2)
	assert_eq(str(greek["name"]), "GREEK FIRE")
	for key: String in ["patch_r", "patch_life", "patch_dmg", "patch_tick"]:
		assert_true(greek.has(key), "GREEK FIRE has no " + key)
	assert_eq([greek["patch_r"], greek["patch_life"], greek["patch_dmg"], greek["patch_tick"]], [28.0, 3.0, 0.9, 0.5])
	var veil := Spells.evo_row(World.SP_FROST, 2)
	assert_eq(str(veil["name"]), "WINTER VEIL")
	assert_eq([veil["veil_r"], veil["veil_dmg"], veil["veil_tick"]], [40.0, 1.6, 0.5])
	# WINTER VEIL's fan is FROST FAN's level 5, with the fan's own slow.
	for key: String in ["cd", "dmg", "n"]:
		assert_eq(float(veil[key]), Spells.level_value(World.SP_FROST, key, Spells.MAX_LEVEL, 0), "the fan's level 5 " + key)
	assert_eq(Spells.bolt_value(World.SP_FROST, "slow", 2, 0.0), Spells.FROST_SLOW, "the fan's own slow")
	assert_eq(Upgrades.evo_id(Upgrades.E_GREEK), 2)
	assert_eq(Upgrades.evo_id(Upgrades.E_VEIL), 2)
	assert_false(Upgrades.UNBUILT.has(Upgrades.E_GREEK), "GREEK FIRE is built")
	assert_false(Upgrades.UNBUILT.has(Upgrades.E_VEIL), "WINTER VEIL is built")


# ------------------------------------------------------------------------------------------- GREEK FIRE's patch --

func test_a_greek_fire_blast_lays_one_burning_patch_at_its_centre() -> void:
	var w := _world()
	var at := Vector2(400, 150)
	_orc(w, at + Vector2(6, 0))
	w._build_grid()
	w.take_events()
	WorldCastBolts._explode(w, _fireball(w, at))
	assert_eq(w.runes.size(), 1, "one circle a blast")
	var fire := _of_kind(w, Spells.CIRCLE_FIRE)
	assert_eq(fire.size(), 1, "the blast left no burning patch")
	var c: World.Rune = fire[0]
	assert_eq(c.pos, at, "at the blast's centre")
	assert_near(c.r, 28.0, 0.0001, "patch_r")
	assert_near(c.life, 3.0, 0.0001, "patch_life")
	assert_near(c.tick_every, 0.5, 0.0001, "patch_tick")
	assert_near(c.dmg, 0.9, 0.0001, "patch_dmg")
	assert_near(c.tick, Spells.RUNE_ARM, 0.0001, "its first tick comes as a rune's")
	assert_eq(c.pull, 0.0, "it never pulls")
	assert_eq(c.evo, 2)
	assert_eq(c.owner, 0)
	var ev := _codes(w.take_events(), World.EV_RUNE)
	assert_eq(ev.size(), 1, "the view hears it laid")
	assert_near(float(ev[0][3]), c.r, 0.0001, "the radius the view draws")
	# THUNDERFIRE's blast and a plain FIREBALL's leave none.
	for evo: int in [0, 1]:
		var v := _world()
		_orc(v, at + Vector2(6, 0))
		v._build_grid()
		WorldCastBolts._explode(v, _fireball(v, at, evo))
		assert_eq(v.runes.size(), 0, "a blast of evolution %d laid a patch" % evo)


func test_a_patch_is_laid_wherever_the_fireball_bursts() -> void:
	# Its flight ran out mid-air: where it burst.
	var w := _world()
	var s := _fireball(w, Vector2(400, 150))
	s.life = DT * 0.5
	w._build_grid()
	WorldCastBolts._update_shots(w, DT)
	assert_true(s.dead, "the fireball burst")
	var fire := _of_kind(w, Spells.CIRCLE_FIRE)
	assert_eq(fire.size(), 1, "a fireball that ran out laid no patch")
	assert_eq(fire[0].pos, s.pos, "where it burst")
	# It left the arena: its patch stays on the floor, CIRCLE_EDGE inside the edge.
	var v := _world()
	var out := _fireball(v, Vector2(G.ARENA.end.x + 3.0, 150))
	v._build_grid()
	WorldCastBolts._update_shots(v, DT)
	assert_true(out.dead and out.pos.x > G.ARENA.end.x, "the fireball burst outside the arena")
	fire = _of_kind(v, Spells.CIRCLE_FIRE)
	assert_eq(fire.size(), 1, "a fireball that left laid no patch")
	assert_eq(fire[0].pos, Vector2(G.ARENA.end.x - WorldCastCircles.CIRCLE_EDGE, 150), "kept on the floor")


func test_a_patch_burns_a_foe_in_it_from_its_arming_to_its_end() -> void:
	var w := _world()
	var at := Vector2(400, 150)
	var inside := _orc(w, at + Vector2(10, 0))
	var beyond := _orc(w, at)
	beyond.pos = at + Vector2(0, 28.0 + beyond.r * 0.5 + JUST)
	WorldCastCircles._lay_patch(w, _fireball(w, at))
	var got := _ticks(w, inside, 3.5)
	assert_eq(got.size(), _patch_ticks(), "patch_life / patch_tick ticks: %s" % str(got))
	assert_eq(got.size(), 6)
	for t: Array in got:
		assert_near(float(t[1]), 0.9, 0.0001, "patch_dmg a tick")
	assert_true(absi(int(got[0][0]) - roundi(Spells.RUNE_ARM / DT)) <= 1, "the first at RUNE_ARM, not step %d" % int(got[0][0]))
	for k: int in range(1, got.size()):
		assert_true(absi(int(got[k][0]) - int(got[k - 1][0]) - roundi(0.5 / DT)) <= 1, "patch_tick apart: %s" % str(got))
	assert_eq(beyond.hp, beyond.maxhp, "a foe beyond r + e.r / 2 was burnt")
	assert_eq(_of_kind(w, Spells.CIRCLE_FIRE).size(), 0, "the spent patch left the floor")


func test_tick_every_is_a_circle_s_beat() -> void:
	# A rune made by hand: RUNE_TICK is 0.5 too, so 0.25 is what tells the field from the constant.
	var counts: Array[int] = []
	for every: float in [0.25, 0.5]:
		var w := _world()
		var e := _orc(w, Vector2(400, 150))
		var c := World.Rune.new()
		c.pos = e.pos
		c.r = 20.0
		c.life = 10.0
		c.tick = 0.0
		c.tick_every = every
		w.runes.append(c)
		counts.append(_ticks(w, e, 2.9).size())
	assert_eq(counts[0], 12, "a beat of 0.25 s")
	assert_eq(counts[1], 6, "a beat of 0.5 s")
	assert_eq(World.Rune.new().tick_every, Spells.RUNE_TICK, "a rune circle and a light keep RUNE_TICK")


func test_a_patch_never_pulls() -> void:
	var w := _world()
	var at := Vector2(400, 150)
	var e := _orc(w, at + Vector2(27.0, 0))
	var was := e.pos
	WorldCastCircles._lay_patch(w, _fireball(w, at))
	_burn(w, 3.0)
	assert_eq(e.pos, was, "the patch moved the foe at its edge")
	assert_true(e.hp < e.maxhp, "and never burnt it")


func test_the_empress_widens_a_patch_at_its_blast_and_never_later() -> void:
	for lv: int in [0, 3]:
		var w := _world()
		var p: World.Player = w.players[0]
		if lv > 0:
			p.upgrades[Upgrades.EMPRESS] = lv
		var at := Vector2(400, 150)
		var edge := _orc(w, at)
		edge.pos = at + Vector2(28.0 + edge.r * 0.5 + JUST, 0) # just outside the plain patch
		w._build_grid()
		WorldCastBolts._explode(w, _fireball(w, at))
		var c: World.Rune = _of_kind(w, Spells.CIRCLE_FIRE)[0]
		assert_near(c.r, 36.4 if lv == 3 else 28.0, 0.0001, "THE EMPRESS %d" % lv)
		assert_near(c.life, 3.0, 0.000001, "its time is never scaled")
		var hp := edge.hp
		var got := _ticks(w, edge, 3.5)
		assert_eq(got.size(), _patch_ticks() if lv == 3 else 0, "the foe at the plain edge, THE EMPRESS %d" % lv)
		if lv == 0:
			assert_eq(edge.hp, hp)
	# THE EMPRESS taken once a patch burns leaves it as it was laid.
	var v := _world()
	WorldCastCircles._lay_patch(v, _fireball(v, Vector2(400, 150)))
	(v.players[0] as World.Player).upgrades[Upgrades.EMPRESS] = 3
	_burn(v, 1.0)
	assert_near(_of_kind(v, Spells.CIRCLE_FIRE)[0].r, 28.0, 0.0001, "widened after it was laid")


func test_overlapping_patches_each_burn_for_their_own_wizard() -> void:
	var w := _world(2)
	var at := Vector2(400, 150)
	var e := _orc(w, at)
	WorldCastCircles._lay_patch(w, _fireball(w, at, 2, 0))
	WorldCastCircles._lay_patch(w, _fireball(w, at + Vector2(8, 0), 2, 1))
	WorldCastCircles._lay_patch(w, _fireball(w, at + Vector2(-8, 0), 2, 0))
	assert_eq(_of_kind(w, Spells.CIRCLE_FIRE).size(), 3, "patches are never merged")
	_burn(w, 3.5)
	var tick := 0.9 * _patch_ticks()
	assert_near(e.maxhp - e.hp, 3.0 * tick, 0.001, "each patch burns")
	assert_near(_dealt(w, 0, World.SP_FIRE), 2.0 * tick, 0.001, "seat 0's two patches, as FIREBALL's damage")
	assert_near(_dealt(w, 1, World.SP_FIRE), tick, 0.001, "seat 1's")
	for slot: int in [0, 1]:
		assert_eq(_dealt(w, slot, World.SP_RUNE), 0.0, "a patch credited to RUNE CIRCLE")


func test_a_patch_of_a_seat_that_left_burns_on() -> void:
	var w := _world(2)
	var e := _orc(w, Vector2(400, 150))
	WorldCastCircles._lay_patch(w, _fireball(w, e.pos, 2, 1))
	w.remove_player(1)
	_burn(w, 3.5)
	assert_near(e.maxhp - e.hp, 0.9 * _patch_ticks(), 0.001, "it burns as a rune circle does")
	assert_near(_dealt(w, 1, World.SP_FIRE), 0.9 * _patch_ticks(), 0.001, "for the seat that laid it")


func test_a_greek_fire_cast_credits_the_empress_once() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	WorldGrants.give(w, p, Upgrades.E_GREEK)
	p.upgrades[Upgrades.EMPRESS] = 1
	_orc(w, p.pos + Vector2(60, 0))
	w._build_grid()
	var was := w.record.used_by(0, "empress")
	WorldCasting._cast(w, p, World.SP_FIRE, Spells.MAX_LEVEL, 2, Vector2.RIGHT)
	assert_eq(w.record.used_by(0, "empress") - was, 1, "one cast, one credit")
	for _i: int in range(roundi(2.0 / DT)):
		w._build_grid()
		WorldCastBolts._update_shots(w, DT)
		WorldCastCircles._update_runes(w, DT)
	assert_eq(_of_kind(w, Spells.CIRCLE_FIRE).size(), Spells.count(World.SP_FIRE, 0, 2), "a patch a fireball")
	assert_eq(w.record.used_by(0, "empress") - was, 1, "a patch laid credits her no more")


func test_a_greek_fire_wizard_leaves_burning_ground_in_play() -> void:
	var w := World.new([0], 7, Tuning.new())
	var p: World.Player = w.players[0]
	WorldGrants.give(w, p, Upgrades.E_GREEK)
	w.phase = World.PH_FIGHT
	p.invuln = 999.0
	for i: int in range(6):
		_orc(w, p.pos + Vector2(70 + (i % 3) * 14, -20 + (i / 3) * 40))
	var laid := 0
	var most := 0
	for _i: int in range(roundi(4.0 / DT)):
		w.step(DT, {})
		for ev: Array in _codes(w.take_events(), World.EV_RUNE):
			if int(ev[4]) >> 4 == Spells.CIRCLE_FIRE:
				laid += 1
		most = maxi(most, _of_kind(w, Spells.CIRCLE_FIRE).size())
	assert_true(laid >= 2 * 3, "GREEK FIRE's blasts laid %d patches in 4 s" % laid)
	assert_true(most >= 4, "patches burn side by side: at most %d at once" % most)
	assert_true(_dealt(w, 0, World.SP_FIRE) > 0.0)


# ------------------------------------------------------------------------------------------- WINTER VEIL's mist --

func test_winter_veil_wraps_her_in_a_mist_that_follows_her() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	WorldGrants.give(w, p, Upgrades.E_VEIL)
	assert_eq(Upgrades.evo_of(p.upgrades, World.SP_FROST), 2, "WINTER VEIL is FROST FAN's second road")
	w.take_events()
	_burn(w, DT)
	var mists := _mists_of(w, 0)
	assert_eq(mists.size(), 1, "one mist after one step")
	var c: World.Rune = mists[0]
	assert_eq(c.pos, p.pos, "at her feet")
	assert_near(c.r, 40.0, 0.0001, "veil_r")
	assert_near(c.dmg, 1.6, 0.0001, "veil_dmg")
	assert_near(c.tick_every, 0.5, 0.0001, "veil_tick")
	assert_eq(c.evo, 2)
	assert_eq(c.pull, 0.0)
	var ev := _codes(w.take_events(), World.EV_RUNE)
	assert_eq(ev.size(), 1, "the view hears it laid")
	assert_eq(int(ev[0][4]), 0 + 60, "slot + 4 (id 2) + 8 (evolved) + 16 x CIRCLE_VEIL")
	# It walks with her.
	for k: int in range(5):
		p.pos += Vector2(9, -4)
		_burn(w, DT)
		assert_eq(c.pos, p.pos, "it follows her, step %d" % k)
	# THE EMPRESS taken later widens it on the next step.
	p.upgrades[Upgrades.EMPRESS] = 3
	_burn(w, DT)
	assert_near(c.r, 52.0, 0.0001, "THE EMPRESS III")
	_burn(w, 10.0)
	assert_eq(_mists_of(w, 0).size(), 1, "still one, ten seconds on")
	assert_eq(w.runes.size(), 1)
	assert_eq(_codes(w.take_events(), World.EV_RUNE).size(), 0, "no new mist while she stands")


func test_blizzard_wears_no_mist() -> void:
	var w := _world()
	WorldGrants.give(w, w.players[0], Upgrades.E_FROST)
	_burn(w, 1.0)
	assert_eq(w.runes.size(), 0, "BLIZZARD, FROST FAN's first road, has no mist")


func test_the_mist_slows_as_the_fan_does_and_burns_each_tick() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	WorldGrants.give(w, p, Upgrades.E_VEIL)
	var inside := _orc(w, p.pos + Vector2(20, 0))
	var outside := _orc(w, p.pos)
	outside.pos = p.pos + Vector2(0, 40.0 + outside.r * 0.5 + JUST)
	var ghost: World.Enemy = w.spawn_enemy(World.WRAITH, 0, p.pos + Vector2(-15, 0))
	ghost.entering = false
	ghost.state = 1 # faded: nothing touches it
	ghost.slow = 0.3
	var ghost_hp := ghost.hp
	var ticks := 0
	for i: int in range(roundi(2.4 / DT)): # ticks at 0.2, 0.7, 1.2, 1.7 and 2.2 s
		if i == roundi(1.0 / DT):
			inside.slow = 3.5 # a BLIZZARD shard's slow: the mist's overwrites it, as a FROST FAN shard's does
		var hp := inside.hp
		_burn(w, DT)
		if inside.hp < hp:
			ticks += 1
			assert_near(hp - inside.hp, 1.6, 0.0001, "veil_dmg a tick")
			assert_near(inside.slow, Spells.FROST_SLOW, 0.0001, "slowed as by a shard of the fan")
	assert_eq(ticks, 5, "a tick each veil_tick from RUNE_ARM")
	assert_eq(outside.slow, 0.0, "a foe outside the mist was slowed")
	assert_eq(outside.hp, outside.maxhp, "a foe outside the mist was hurt")
	assert_eq(ghost.slow, 0.3, "a faded wraith keeps the slow it had")
	assert_eq(ghost.hp, ghost_hp, "and its hit points")


func test_one_mist_a_wizard() -> void:
	var w := _world(2)
	for p: World.Player in w.players.values():
		WorldGrants.give(w, p, Upgrades.E_VEIL)
	_burn(w, 10.0)
	assert_eq(_mists_of(w, 0).size(), 1)
	assert_eq(_mists_of(w, 1).size(), 1)
	assert_eq(w.runes.size(), 2, "nothing else on the floor")


func test_the_mist_goes_when_she_falls_and_comes_back_when_she_rises() -> void:
	var w := _world(2)
	var p: World.Player = w.players[0]
	WorldGrants.give(w, p, Upgrades.E_VEIL)
	_burn(w, 1.0)
	var e := _orc(w, p.pos + Vector2(10, 0))
	WorldPlayers._fall(w, p)
	assert_true(p.down)
	w.take_events()
	_burn(w, DT)
	assert_eq(_mists_of(w, 0).size(), 0, "gone the step she fell")
	assert_eq(w.runes.size(), 0, "and off the floor")
	_burn(w, 2.0)
	assert_eq(e.hp, e.maxhp, "a mist burnt while she was down")
	assert_eq(e.slow, 0.0, "a mist slowed while she was down")
	WorldPlayers.raise_fallen(w, 1)
	assert_true(p.alive and not p.down)
	_burn(w, DT)
	var mists := _mists_of(w, 0)
	assert_eq(mists.size(), 1, "back when she rises")
	assert_eq(mists[0].pos, p.pos)
	assert_eq(_codes(w.take_events(), World.EV_RUNE).size(), 1, "with its own EV_RUNE")


func test_the_mist_goes_at_a_lone_death_and_comes_back_at_her_respawn() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	WorldGrants.give(w, p, Upgrades.E_VEIL)
	_burn(w, 0.5)
	p.invuln = 0.0
	WorldPlayers.hurt_player(w, p, p.hp)
	assert_false(p.alive, "she died")
	assert_false(p.down, "alone she dies, she does not fall")
	_burn(w, DT)
	assert_eq(_mists_of(w, 0).size(), 0, "gone when she died")
	w.take_events()
	var steps := 0
	while not p.alive and steps < 600:
		WorldPlayers._update_player(w, p, DT, PackedFloat32Array())
		_burn(w, DT)
		steps += 1
	assert_true(p.alive, "she came back")
	var mists := _mists_of(w, 0)
	assert_eq(mists.size(), 1, "and her mist with her")
	assert_eq(mists[0].pos, p.pos, "at her feet where she came back")
	assert_eq(_codes(w.take_events(), World.EV_RUNE).size(), 1)


func test_the_mist_goes_when_she_leaves_or_no_longer_holds_the_veil() -> void:
	var w := _world(2)
	for p: World.Player in w.players.values():
		WorldGrants.give(w, p, Upgrades.E_VEIL)
	_burn(w, 0.5)
	w.remove_player(1)
	_burn(w, DT)
	assert_eq(_mists_of(w, 1).size(), 0, "a seat that left keeps no mist")
	assert_eq(_mists_of(w, 0).size(), 1, "hers stays")
	(w.players[0] as World.Player).upgrades.erase(Upgrades.E_VEIL)
	_burn(w, DT)
	assert_eq(_mists_of(w, 0).size(), 0, "gone with the veil")
	assert_eq(w.runes.size(), 0)


func test_the_mist_is_frost_fan_s_damage_and_credits_the_empress_a_tick() -> void:
	for lv: int in [0, 1]:
		var w := _world()
		var p: World.Player = w.players[0]
		WorldGrants.give(w, p, Upgrades.E_VEIL)
		if lv > 0:
			p.upgrades[Upgrades.EMPRESS] = lv
		for i: int in range(20):
			_orc(w, p.pos + Vector2.from_angle(i * TAU / 20.0) * (10.0 + (i % 3) * 8.0))
		_burn(w, 2.4) # ticks at 0.2, 0.7, 1.2, 1.7 and 2.2 s
		assert_near(_dealt(w, 0, World.SP_FROST), 20.0 * 5.0 * 1.6, 0.01, "FROST FAN's damage, THE EMPRESS %d" % lv)
		assert_eq(_dealt(w, 0, World.SP_RUNE), 0.0, "credited to RUNE CIRCLE")
		assert_eq(w.record.used_by(0, "empress"), 5 if lv > 0 else 0, "THE EMPRESS once a tick, never once a foe")


# --------------------------------------------------------------------------------------------- what the view gets --

func test_both_kinds_reach_the_snapshot_and_ev_rune() -> void:
	var w := _world(4)
	for p: World.Player in w.players.values():
		p.pos = Vector2(150 + p.slot * 150, 300)
		WorldGrants.give(w, p, Upgrades.E_VEIL)
	w.take_events()
	_burn(w, DT)
	var evs := _codes(w.take_events(), World.EV_RUNE)
	assert_eq(evs.size(), 4, "a mist each")
	for ev: Array in evs:
		var b := int(ev[4])
		var slot := b & Spells.EVO_SLOT_MASK
		assert_eq(b, slot + 60, "a mist's b")
		assert_eq(b >> 4, Spells.CIRCLE_VEIL)
		assert_eq(Spells.bits_evo(b), 2)
		assert_eq(Vector2(ev[1], ev[2]), (w.players[slot] as World.Player).pos, "at her feet")
	for slot: int in range(4):
		WorldCastCircles._lay_patch(w, _fireball(w, Vector2(200, 100 + slot * 30), 2, slot))
	evs = _codes(w.take_events(), World.EV_RUNE)
	assert_eq(evs.size(), 4, "a patch each")
	for k: int in range(4):
		var b := int(evs[k][4])
		assert_eq(b, k + 44, "a patch's b")
		assert_eq(b >> 4, Spells.CIRCLE_FIRE)
		assert_eq(Spells.bits_evo(b), 2)
		assert_eq(b & Spells.EVO_SLOT_MASK, k)
	# The rune row: the kind at R_KIND, the id at column 6, no width changed; the mist's place each step.
	var p0: World.Player = w.players[0]
	for step: int in range(3):
		p0.pos += Vector2(11, 7)
		_burn(w, DT)
		var rows: PackedFloat32Array = w.snapshot()["r"]
		assert_eq(rows.size(), w.runes.size() * World.RUNE_FLOATS)
		var fires := 0
		var mist := -1
		for i: int in range(0, rows.size(), World.RUNE_FLOATS):
			assert_eq(rows[i + 6], 2.0, "the evolution id at column 6")
			if int(rows[i + World.R_KIND]) == Spells.CIRCLE_FIRE:
				fires += 1
			elif int(rows[i + World.R_KIND]) == Spells.CIRCLE_VEIL and int(rows[i + 5]) == 0:
				mist = i
		assert_eq(fires, 4)
		assert_true(mist >= 0, "seat 0's mist is in the row")
		assert_eq(Vector2(rows[mist], rows[mist + 1]), p0.pos, "the mist's x and y, step %d" % step)


func test_the_arena_rings_each_kind_out_to_its_radius() -> void:
	var a := Arena.new()
	a.fx = Fx.new()
	for row: Array in [[Spells.CIRCLE_FIRE, 36.4], [Spells.CIRCLE_VEIL, 52.0]]:
		var before := a.fx.rings.size()
		var b: int = 2 + Spells.evo_bits(2) + 16 * int(row[0])
		ArenaEvents._handle_events(a, [[World.EV_RUNE, 200.0, 150.0, float(row[1]), b]])
		var widest := 0.0
		for ring: Array in a.fx.rings.slice(before):
			widest = maxf(widest, float(ring[2]))
		assert_near(widest, float(row[1]), 0.0001, "kind %d rings out to its radius" % int(row[0]))
		# Its colour on the floor and in the light: FIREBALL's flame, FROST FAN's ice; never the rune's gold.
		var c: Array = [Vector2(200, 150), float(row[1]), 1.0, 3.0, 2, true, int(row[0]), 2]
		var want: Color = a.SPELL_COLORS[World.SP_FIRE if int(row[0]) == Spells.CIRCLE_FIRE else World.SP_FROST]
		assert_eq(ArenaDrawWorld._circle_color(a, c), want, "kind %d's colour" % int(row[0]))
	a.fx.free()
	a.root.free()
	a.free()
	for pl: AudioStreamPlayer in Sfx._players:
		pl.stop()


# ----------------------------------------------------------------------------------------- the roads and the bots --

func test_one_road_of_a_spell_shuts_the_other() -> void:
	var fire := {Upgrades.W_FIRE: Spells.MAX_LEVEL, Upgrades.NOVA: 1, Upgrades.POWER: 1}
	assert_true(Upgrades.available(fire, Upgrades.E_FIRE), "THUNDERFIRE open")
	assert_true(Upgrades.available(fire, Upgrades.E_GREEK), "GREEK FIRE open")
	var thunder := fire.duplicate()
	thunder[Upgrades.E_FIRE] = 1
	assert_false(Upgrades.available(thunder, Upgrades.E_GREEK), "THUNDERFIRE shuts GREEK FIRE")
	var greek := fire.duplicate()
	greek[Upgrades.E_GREEK] = 1
	assert_false(Upgrades.available(greek, Upgrades.E_FIRE), "GREEK FIRE shuts THUNDERFIRE")
	var frost := {Upgrades.W_FROST: Spells.MAX_LEVEL, Upgrades.REGEN: 1, Upgrades.PRIESTESS: 1} # THE HIGH PRIESTESS by force
	assert_true(Upgrades.available(frost, Upgrades.E_FROST), "BLIZZARD open")
	assert_true(Upgrades.available(frost, Upgrades.E_VEIL), "WINTER VEIL open")
	var blizzard := frost.duplicate()
	blizzard[Upgrades.E_FROST] = 1
	assert_false(Upgrades.available(blizzard, Upgrades.E_VEIL), "BLIZZARD shuts WINTER VEIL")
	var veil := frost.duplicate()
	veil[Upgrades.E_VEIL] = 1
	assert_false(Upgrades.available(veil, Upgrades.E_FROST), "WINTER VEIL shuts BLIZZARD")
	# STRENGTH now completes FIREBALL's pair, both ways round.
	assert_true(Upgrades.pairs_with({Upgrades.W_FIRE: 2}, Upgrades.POWER), "STRENGTH pairs with a FIREBALL wizard")
	assert_true(Upgrades.pairs_with({Upgrades.POWER: 1}, Upgrades.W_FIRE), "FIREBALL pairs with a STRENGTH wizard")


func test_the_bots_know_both_roads() -> void:
	for idx: int in range(Upgrades.count()):
		if Upgrades.kind(idx) == Upgrades.EVOLUTION and not Upgrades.UNBUILT.has(idx):
			assert_true(SmashBot.PICK_PRIORITY.has(idx), Upgrades.key(idx) + " is not in PICK_PRIORITY")
	var hand: Array[int] = [Upgrades.E_GREEK, Upgrades.E_FIRE]
	assert_eq(SmashBot.choose_pick(hand), 1, "a hand with both of FIREBALL's roads: THUNDERFIRE first")
	hand = [Upgrades.E_VEIL, Upgrades.E_FROST]
	assert_eq(SmashBot.choose_pick(hand), 1, "BLIZZARD first")
	hand = [Upgrades.POWER, Upgrades.E_GREEK]
	assert_eq(SmashBot.choose_pick(hand), 1, "an evolution over an arcana")
	# The veteran plans the road she has come furthest along, the first road on a tie.
	var vet := SmashBot.new(1, SmashBot.VETERAN)
	assert_eq(vet._plan_target({Upgrades.W_FIRE: 5}), Upgrades.E_FIRE, "FIREBALL 5 alone: THUNDERFIRE")
	assert_eq(vet._plan_target({Upgrades.W_FIRE: 5, Upgrades.POWER: 1}), Upgrades.E_GREEK, "with STRENGTH: GREEK FIRE")
	assert_eq(vet._plan_target({Upgrades.W_FROST: 5}), Upgrades.E_FROST, "FROST FAN 5 alone: BLIZZARD")
	assert_eq(vet._plan_target({Upgrades.W_FROST: 5, Upgrades.PRIESTESS: 1}), Upgrades.E_VEIL,
		"with THE HIGH PRIESTESS (by force): WINTER VEIL")


func test_two_worlds_of_one_seed_play_both_roads_alike() -> void:
	var hashes: Array[int] = []
	for _k: int in range(2):
		var w := World.new([0, 1], 5, Tuning.new())
		WorldGrants.give(w, w.players[0], Upgrades.E_GREEK)
		WorldGrants.give(w, w.players[1], Upgrades.E_VEIL)
		var kinds := {}
		for _i: int in range(roundi(20.0 / DT)):
			w.step(DT, {})
			for ev: Array in _codes(w.take_events(), World.EV_RUNE):
				kinds[int(ev[4]) >> 4] = true
		assert_true(kinds.has(Spells.CIRCLE_FIRE) and kinds.has(Spells.CIRCLE_VEIL), "both kinds were laid: %s" % str(kinds))
		hashes.append(w.state_hash())
	assert_eq(hashes[0], hashes[1], "one seed, one game")


# ------------------------------------------------------------------------------- the circles a cast places --

## The centres _place_circles chose before it kept each candidate's cluster for the cast, as A4 left it: each pick
## counted every uncovered candidate's cluster again. The reference the cheaper code must match circle for circle.
func _centres_as_before(w: World, p: World.Player, radius: float, reach: float, n: int, dir: Vector2, aim_dist: float) -> Array[Vector2]:
	var near: Array[World.Enemy] = []
	for e: World.Enemy in w._query(p.pos, reach):
		if not e.entering and not WorldEnemies._faded(w, e) and e.pos.distance_to(p.pos) <= reach:
			near.append(e)
	var centres: Array[Vector2] = []
	for _i: int in range(n):
		var best := Vector2.INF
		var best_n := 0
		var best_d := INF
		for e: World.Enemy in near:
			var covered := false
			for c: Vector2 in centres:
				if c.distance_to(e.pos) < radius * Spells.RUNE_SPACING:
					covered = true
					break
			if covered:
				continue
			var sum := Vector2.ZERO
			var cnt := 0
			for o: World.Enemy in w._query(e.pos, radius):
				if not o.entering and o.pos.distance_to(e.pos) <= radius:
					sum += o.pos
					cnt += 1
			var d := e.pos.distance_squared_to(p.pos)
			if cnt > best_n or (cnt == best_n and d < best_d):
				best_n = cnt
				best_d = d
				best = sum / maxf(1.0, float(cnt))
		if best == Vector2.INF:
			break
		centres.append(best)
	if centres.is_empty():
		centres.append(p.pos + dir * aim_dist)
	var out: Array[Vector2] = []
	for c: Vector2 in centres:
		out.append(Vector2(clampf(c.x, G.ARENA.position.x + 4.0, G.ARENA.end.x - 4.0),
			clampf(c.y, G.ARENA.position.y + 4.0, G.ARENA.end.y - 4.0)))
	return out


func test_a_cast_places_the_circles_it_always_did() -> void:
	var casts := 0
	var many := 0
	for k: int in range(8):
		var rng := RandomNumberGenerator.new()
		rng.seed = 1000 + k
		var w := _world()
		var p: World.Player = w.players[0]
		p.pos = Vector2(rng.randf_range(G.ARENA.position.x + 10, G.ARENA.end.x - 10), rng.randf_range(G.ARENA.position.y + 10, G.ARENA.end.y - 10))
		p.upgrades[Upgrades.EMPRESS] = k % 4
		for i: int in range(rng.randi_range(0, 70)):
			var kind: int = [World.GOBLIN, World.ORC, World.BAT, World.WRAITH][i % 4]
			var e: World.Enemy = w.spawn_enemy(kind, 0, p.pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 170.0))
			e.entering = rng.randf() < 0.1
			if kind == World.WRAITH and rng.randf() < 0.5:
				e.state = 1 # faded: never a candidate
		w._build_grid()
		# [spell, reach, aim, kind]
		for row: Array in [[World.SP_RUNE, Spells.RUNE_RANGE, Spells.RUNE_AIM_DIST, Spells.CIRCLE_RUNE],
				[World.SP_CANDLE, Spells.CANDLE_RANGE, Spells.CANDLE_AIM_DIST, Spells.CIRCLE_CANDLE]]:
			var sp := int(row[0])
			for evo: int in [0, 1]:
				var radius := Spells.level_value(sp, "r", 3, evo) * WorldCasting._area(p)
				for n: int in range(1, 7):
					var want := _centres_as_before(w, p, radius, float(row[1]), n, Vector2.RIGHT, float(row[2]))
					w.runes.clear()
					var sent := WorldCastCircles._place_circles(w, p, sp, 3, evo, Vector2.RIGHT, n, 1.0, float(row[1]),
						float(row[2]), int(row[3]))
					var got: Array[Vector2] = []
					for c: World.Rune in w.runes:
						got.append(c.pos)
					assert_eq(sent, want.size(), "seed %d %s evo %d n %d: how many" % [k, Spells.spell_name(sp), evo, n])
					assert_eq(got, want, "seed %d %s evo %d n %d: where" % [k, Spells.spell_name(sp), evo, n])
					casts += 1
					if want.size() >= 3:
						many += 1
	assert_eq(casts, 8 * 2 * 2 * 6)
	assert_true(many > 20, "only %d casts placed three circles or more" % many)
