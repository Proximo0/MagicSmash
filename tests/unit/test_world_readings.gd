extends TestCase
## The rules of the Wands and Cups Readings (docs/content_list.md § 42; job R2a), each through the real World path:
## apply_reading before the first step, then World.step. ACE OF CUPS (merged hearts only) is tests/unit/test_readings.gd.

const DT := 1.0 / 60.0


func _world(key: String, slots: Array = [0, 1], seed_value: int = 7, seats: Dictionary = {}) -> World:
	var w := World.new(slots, seed_value, Tuning.new(), {}, seats)
	w.apply_seal(0)
	w.apply_reading(key)
	return w


func _idle() -> PackedFloat32Array:
	return PackedFloat32Array([0, 0, 0, 0, 0, 0])


func _pick_input(p: World.Player, card: int) -> Dictionary:
	return {p.slot: PackedFloat32Array([0, 0, 0, 0, 0, 0, card, p.offer])}


## The EV_READING events of `kind` (Readings.SHOW_*) among `evs`.
func _shows(evs: Array, kind: int) -> Array:
	var out: Array = []
	for ev: Array in evs:
		if int(ev[0]) == World.EV_READING and int(ev[3]) == kind:
			out.append(ev)
	return out


func _spells(p: World.Player) -> Array[int]:
	return Upgrades.slot_ids(p.upgrades, Upgrades.SPELL)


## Levels the party `n` times (each wizard gets one draw a level).
func _level(w: World, n: int) -> void:
	for _i: int in range(n):
		w.gain_xp(w.players.values()[0], w.xp_needed())


# ------------------------------------------------------------ ACE OF WANDS ---
func test_ace_of_wands_starts_every_wizard_with_a_second_open_spell() -> void:
	var plain := _world("", [0, 1, 2])
	plain.step(DT, {})
	for p: World.Player in plain.players.values():
		assert_eq(_spells(p).size(), 1, "no Reading: one spell")
	var w := _world("r_wands_1", [0, 1, 2])
	assert_eq(w.record.used("r_wands_1"), 0, "nothing given before the run starts")
	w.step(DT, {})
	var shows := _shows(w.take_events(), Readings.SHOW_SPELL)
	assert_eq(shows.size(), 3, "each wizard's second spell is named")
	for p: World.Player in w.players.values():
		var held := _spells(p)
		assert_eq(held.size(), 2, "slot %d: two spells" % p.slot)
		assert_eq(held[0], Upgrades.weapon_entry(Wizards.start_spell(p.wizard)), "her own spell first")
		assert_true(held[1] != held[0])
		assert_eq(Upgrades.level_of(p.upgrades, held[1]), 1, "the second at level 1")
		assert_false(Upgrades.UNBUILT.has(held[1]))
		assert_eq(w.record.used_by(p.slot, "r_wands_1"), 1, "credited for each wizard")
		var named := false
		for ev: Array in shows:
			named = named or ev[4] == Vector2i(p.slot, held[1])
		assert_true(named, "slot %d's spell is the one named" % p.slot)
	# The run's seed draws it: the same seed, the same spells; some other seed, some other spell.
	var again := _world("r_wands_1", [0, 1, 2])
	again.step(DT, {})
	var other_spell := false
	for s: int in range(1, 12):
		var o := _world("r_wands_1", [0], s)
		o.step(DT, {})
		other_spell = other_spell or _spells(o.players[0])[1] != _spells(w.players[0])[1]
	for slot: int in [0, 1, 2]:
		assert_eq(_spells(again.players[slot]), _spells(w.players[slot]))
	assert_true(other_spell, "every seed drew the same second spell")


func test_ace_of_wands_draws_only_an_open_spell() -> void:
	# The table's mask (World.locked) shuts every spell but STARFALL: that is the one she is given.
	var locked: Array = []
	for sp: int in Spells.COUNT:
		if sp != World.SP_STAR and sp != Wizards.start_spell(0):
			locked.append(Upgrades.weapon_entry(sp))
	var w := World.new([0], 5, Tuning.new())
	w.apply_meta({"locked": locked})
	w.apply_seal(0)
	w.apply_reading("r_wands_1")
	w.step(DT, {})
	assert_eq(_spells(w.players[0]), [Upgrades.weapon_entry(Wizards.start_spell(0)), Upgrades.W_STAR] as Array[int])
	# A knight's class weapon stays hers and an apprentice seated as a knight keeps CLEAVE: the second spell comes
	# after the class (World.apply_hero for a human, WorldApprentices.take_class on the first step).
	var k := _world("r_wands_1", [0, 1], 7, {1: {"ai": true, "cls": Classes.KNIGHT, "race": 0, "cls_level": 1}})
	k.step(DT, {0: _idle()})
	var knight: World.Player = k.players[1]
	assert_eq(_spells(knight)[0], Upgrades.W_CLEAVE, "the class weapon first")
	assert_eq(_spells(knight).size(), 2)
	assert_true(_spells(knight)[1] != Upgrades.W_CLEAVE)


# ----------------------------------------------------------- FOUR OF WANDS ---
func test_four_of_wands_seats_an_apprentice_for_the_run() -> void:
	var w := _world("r_wands_4", [0], 7)
	assert_eq(w.players.size(), 1, "the table as it was until the run starts")
	w.step(DT, {0: _idle()})
	assert_eq(w.players.size(), 2, "an apprentice joins")
	assert_eq(w.reading_seat, 1, "the lowest free seat")
	var ap: World.Player = w.players[1]
	assert_true(ap.ai)
	assert_false(ap.away)
	assert_eq(w.humans().size(), 1)
	assert_eq(ap.cls, Classes.KNIGHT, "a solo mage's first apprentice is a KNIGHT (Net.APPRENTICE_ROLES)")
	assert_eq(ap.skill, Classes.SK_PROVOKE, "a level 1 hero of its class from the first step")
	assert_eq(_spells(ap)[0], Upgrades.W_CLEAVE)
	assert_true(ap.wizard != w.players[0].wizard, "a robe of its own")
	assert_true(bool(w.record.ai.get(1, false)), "its own apprentice column in the results")
	assert_eq(w.record.used("r_wands_4"), 1)
	var shows := _shows(w.take_events(), Readings.SHOW_JOIN)
	assert_eq(shows.size(), 1, "the arrival shows")
	assert_eq(int(shows[0][4]), 1)
	# The World plays it with no input, as any apprentice (once it has left its bower).
	var at := ap.pos
	while w.time < float(Readings.values("r_wands_4").bower) + 4.0:
		w.step(DT, {0: _idle()})
	assert_true(w.apprentice_bots.has(1), "the apprentice's own brain")
	assert_true(ap.pos.distance_to(at) > 1.0 or not ap.alive, "it moved by itself")
	assert_eq(w.players.size(), 2, "it sits for the whole run")


func test_four_of_wands_apprentice_is_seated_as_the_lobby_seats_one() -> void:
	# A solo mage with the shop's hearts and novas under ARCHMAGE, and the same table with an apprentice from the lobby.
	var meta := {"hearts": 1.0, "novas": 1.0, "locked": [Upgrades.W_BONE]}
	var a := World.new([0], 9, Tuning.new())
	a.apply_meta(meta)
	a.apply_seal(1)
	a.apply_reading("r_wands_4")
	var b := World.new([0, 1], 9, Tuning.new(), {0: 0, 1: Wizards.first_free(1, [0])},
		{1: {"ai": true, "away": false, "race": 0, "cls": Classes.KNIGHT, "look": 0, "cls_level": 1}})
	b.apply_meta(meta)
	b.apply_seal(1)
	for _i: int in range(300):
		a.step(DT, {0: _idle()})
		b.step(DT, {0: _idle()})
	var pa: World.Player = a.players[1]
	var pb: World.Player = b.players[1]
	# Only where it stands differs: the Reading's sits in its bower (test_four_of_wands_apprentice_waits_in_its_bower).
	for f: String in ["max_hp", "hp", "bombs", "lives", "redraws", "banishes", "wizard", "cls", "cls_level", "race",
			"skill", "threat", "armor", "banned", "upgrades"]:
		assert_eq(pa.get(f), pb.get(f), "the Reading's apprentice: %s" % f)
	assert_eq(a.rng.state, b.rng.state, "the same run")


## FOUR OF WANDS's apprentice sits down in its bower (WorldApprentices.BOWER_AT off the table's centre, clear of every
## seat, where the arena plants the four wands round it) and stands there for the run's first read_bower seconds while
## the table sees it join; then it walks out to fight like any apprentice.
func test_four_of_wands_apprentice_waits_in_its_bower() -> void:
	for table: Array in [[0], [0, 1], [0, 1, 2]]:
		var w := _world("r_wands_4", table, 7)
		w.step(DT, {})
		var ap: World.Player = w.players[w.reading_seat]
		var bower := G.ARENA.get_center() + WorldApprentices.BOWER_AT
		assert_eq(ap.pos, bower, "it sits in its bower beside %s" % [table])
		for s: int in range(G.MAX_PLAYERS):
			var seat := G.ARENA.get_center() + World.SEAT_OFFSETS[s]
			assert_true(seat.distance_to(bower) > WorldApprentices.BOWER_CLEAR, "clear of seat %d" % s)
	var w := _world("r_wands_4", [0, 1], 7)
	var hold := float(Readings.values("r_wands_4").bower)
	assert_true(hold > 0.0, "the bower is a number of the row")
	w.step(DT, {})
	var ap: World.Player = w.players[w.reading_seat]
	var at := ap.pos
	while w.time < hold - DT:
		w.step(DT, {0: _idle(), 1: _idle()})
	assert_eq(ap.pos, at, "it stands in its bower for read_bower seconds")
	for _i: int in range(240):
		w.step(DT, {0: _idle(), 1: _idle()})
	assert_true(ap.pos.distance_to(at) > 1.0, "then walks out by itself")


## FOUR OF WANDS's apprentice takes the class the lobby's would (Net.apprentice_class): the same roles in the same
## order, and the same class beside every table of up to three classes.
func test_four_of_wands_apprentice_takes_the_lobby_apprentices_class() -> void:
	assert_eq(WorldApprentices.ROLES, Net.APPRENTICE_ROLES, "the roles and their order")
	var tables: Array = [[]]
	for _seat: int in range(3):
		var more: Array = []
		for t: Array in tables:
			for c: int in range(Classes.count()):
				more.append(t + [c])
		tables.append_array(more)
	for t: Array in tables:
		var have: Array[int] = []
		var roles: Array[int] = []
		for c: int in t:
			have.append(c)
			roles.append(Net._party_role(c))
		assert_eq(WorldApprentices.role_class(have), Net._missing_role_class(roles), "beside %s" % [t])


func test_four_of_wands_at_a_full_table_gives_every_wizard_a_heart() -> void:
	var plain := _world("", [0, 1, 2, 3])
	var w := _world("r_wands_4", [0, 1, 2, 3])
	plain.step(DT, {})
	w.step(DT, {})
	assert_eq(w.players.size(), 4, "no fifth seat")
	assert_eq(w.reading_seat, -1)
	for s: int in [0, 1, 2, 3]:
		assert_eq(w.players[s].max_hp, plain.players[s].max_hp + 1, "slot %d: +1 heart" % s)
		assert_eq(w.players[s].hp, plain.players[s].hp + 1, "slot %d: starts full" % s)
	assert_eq(_shows(w.take_events(), Readings.SHOW_HEART).size(), 4)
	assert_eq(w.record.used("r_wands_4"), 1)
	# Three seats with a gap: the apprentice takes the free seat, and no heart is given.
	var gap := _world("r_wands_4", [0, 1, 3])
	gap.step(DT, {})
	assert_eq(gap.reading_seat, 2)
	assert_true(gap.players[2].ai)
	assert_eq(gap.players[0].max_hp, plain.players[0].max_hp)


# ---------------------------------------------------------- EIGHT OF WANDS ---
func test_eight_of_wands_plays_a_fifth_more_of_every_second() -> void:
	# EIGHT OF WANDS stepped DT plays exactly as no Reading stepped DT x 1.2: wizards, foes, bolts, the clock, XP.
	var a := _world("", [0, 1], 11)
	var b := _world("r_wands_8", [0, 1], 11)
	var walk := PackedFloat32Array([1, 0, 0, 0, 0, 0])
	for _i: int in range(900):
		a.step(DT * 1.2, {0: walk})
		b.step(DT, {0: walk})
	assert_near(b.time, a.time, 0.0001, "the World's clock")
	assert_near(b.wave_time, a.wave_time, 0.0001, "the horde's clock")
	assert_near(b.time, 900 * DT * 1.2, 0.001, "a fifth more than the seconds given")
	assert_eq(b.snapshot()["p"], a.snapshot()["p"], "the wizards")
	assert_eq(b.snapshot()["e"], a.snapshot()["e"], "the foes")
	assert_eq(b.snapshot()["s"], a.snapshot()["s"], "the bolts")
	assert_eq(b.party_xp, a.party_xp, "the XP")
	assert_eq(b.rng.state, a.rng.state)
	assert_eq(b.record.used("r_wands_8"), 1, "credited once, on the first step it played")


# ------------------------------------------------------------ TEN OF WANDS ---
func test_ten_of_wands_gives_five_spell_slots_and_two_arcana_from_the_first_second() -> void:
	var w := _world("r_wands_10")
	w.step(DT, {})
	assert_eq(w.slot_cap(), Vector2i(5, 2))
	var hdr: PackedFloat32Array = w.snapshot()["w"]
	assert_eq([int(hdr[World.W_CAP_SPELLS]), int(hdr[World.W_CAP_PASSIVES])], [5, 2], "every seat's tray reads it")
	var evs := w.take_events()
	var slots_ev := false
	for ev: Array in evs:
		slots_ev = slots_ev or (int(ev[0]) == World.EV_SLOTS and int(ev[3]) == 5 and int(ev[4]) == 2)
	assert_true(slots_ev, "EV_SLOTS carries the Reading's cap")
	assert_eq(_shows(evs, Readings.SHOW_SLOTS).size(), 2, "it shows at each wizard")
	assert_eq(w.record.used("r_wands_10"), 1)
	# Five spells fit and a sixth does not; two arcana fit and a third does not.
	var p: World.Player = w.players[0]
	for idx: int in [Upgrades.W_FIRE, Upgrades.W_FROST, Upgrades.W_STORM, Upgrades.W_STAR, Upgrades.W_RUNE]:
		if Upgrades.slots_used(p.upgrades).x < 5 and Upgrades.level_of(p.upgrades, idx) == 0:
			assert_true(Upgrades.available(p.upgrades, idx, w.slot_cap(), p.banned), "spell %d has room" % idx)
			p.upgrades[idx] = 1
	assert_eq(Upgrades.slots_used(p.upgrades).x, 5)
	assert_false(Upgrades.available(p.upgrades, Upgrades.W_BONE, w.slot_cap(), p.banned), "no sixth spell")
	p.upgrades[Upgrades.SWIFT] = 1
	p.upgrades[Upgrades.MAGNET] = 1
	assert_false(Upgrades.available(p.upgrades, Upgrades.POWER, w.slot_cap(), p.banned), "no third arcana")
	# The burden holds when the first boss falls.
	w.liches_slain = 1
	w.step(DT, {})
	assert_eq(w.slot_cap(), Vector2i(5, 2))
	var plain := _world("")
	plain.step(DT, {})
	assert_eq(plain.slot_cap(), Upgrades.SLOTS_EARLY, "no Reading: the slots as built")


# ------------------------------------------------------------- TWO OF CUPS ---
func _bond_world(hp0: int, hp1: int, key: String = "r_cups_2") -> World:
	var w := _world(key, [0, 1])
	w.step(DT, {})
	for p: World.Player in w.players.values():
		p.invuln = 0.0
		p.armor[Loot.ST_WARD] = 0.0
	w.players[0].hp = hp0
	w.players[1].hp = hp1
	w.take_events()
	return w


func test_two_of_cups_takes_the_heart_from_who_holds_the_most() -> void:
	var w := _bond_world(3, 5)
	var hit: World.Player = w.players[0]
	var giver: World.Player = w.players[1]
	w.hurt_player(hit, 1)
	assert_eq(hit.hp, 3, "the one hit keeps her heart")
	assert_eq(giver.hp, 4, "the one who holds the most gives it")
	assert_true(hit.invuln > 0.0, "the one hit is the one kept safe after it")
	var evs := w.take_events()
	var hurt := false
	for ev: Array in evs:
		hurt = hurt or (int(ev[0]) == World.EV_HURT and int(ev[3]) == 0)
	assert_true(hurt, "the hit still lands on her")
	var bond := _shows(evs, Readings.SHOW_BOND)
	assert_eq(bond.size(), 1, "the heart flies")
	assert_eq(bond[0][4], Vector4(hit.pos.x, hit.pos.y - 6.0, 1, 0), "from the giver (slot 1) to the one hit (slot 0)")
	assert_eq(w.record.used("r_cups_2"), 1)
	# A tie: the one hit pays.
	var t := _bond_world(4, 4)
	t.hurt_player(t.players[0], 1)
	assert_eq([t.players[0].hp, t.players[1].hp], [3, 4])
	assert_eq(_shows(t.take_events(), Readings.SHOW_BOND).size(), 0)
	assert_eq(t.record.used("r_cups_2"), 0, "nothing given, nothing credited")


func test_two_of_cups_each_heart_of_a_hit_asks_again() -> void:
	# A three-heart hit on a wizard of 2 beside one of 4: the first two hearts come from the 4, the third (2 and 2) is hers.
	var w := _bond_world(2, 4)
	w.hurt_player(w.players[0], 3)
	assert_eq([w.players[0].hp, w.players[1].hp], [1, 2])
	assert_eq(_shows(w.take_events(), Readings.SHOW_BOND).size(), 2)
	# The fallen give nothing; with nobody to give, the hit falls her as ever.
	var d := _bond_world(1, 5)
	d.players[1].alive = false
	d.players[1].down = true
	d.hurt_player(d.players[0], 1)
	assert_eq(d.players[0].hp, 0)
	assert_true(d.players[0].down, "she falls")
	# No Reading: her own heart.
	var plain := _bond_world(3, 5, "")
	plain.hurt_player(plain.players[0], 1)
	assert_eq([plain.players[0].hp, plain.players[1].hp], [2, 5])


func test_two_of_cups_never_takes_a_givers_last_heart() -> void:
	# A two-heart hit on a wizard of 1 beside one of 1: the first heart is hers (a tie); the second would leave the
	# other at 0 hearts and standing, so it is hers too, and she falls.
	var w := _bond_world(1, 1)
	w.hurt_player(w.players[0], 2)
	assert_true(w.players[0].down, "she falls")
	assert_eq(w.players[1].hp, 1, "the other keeps her last heart")
	assert_true(w.players[1].alive and not w.players[1].down)
	assert_eq(_shows(w.take_events(), Readings.SHOW_BOND).size(), 0, "no heart flew")
	# A giver of 2 gives one heart of a three-heart hit and keeps the other.
	var g := _bond_world(1, 2)
	g.hurt_player(g.players[0], 3)
	assert_eq(g.players[1].hp, 1, "she gives one and keeps one")
	assert_true(g.players[0].down, "the hit falls the one it struck")
	assert_eq(_shows(g.take_events(), Readings.SHOW_BOND).size(), 1)


# ------------------------------------------------------------ FIVE OF CUPS ---
func test_five_of_cups_drops_no_potions() -> void:
	var w := _world("r_cups_5")
	w.step(DT, {})
	w.take_events()
	var at := Vector2(200, 150)
	var before := w.pickups.size()
	WorldDrops._drop(w, World.PK_POTION, at, Vector2.ZERO)
	assert_eq(w.pickups.size(), before, "no potion lies on the floor")
	var dry := _shows(w.take_events(), Readings.SHOW_DRY)
	assert_eq(dry.size(), 1, "the potion it kept shows where it would have fallen")
	assert_eq(Vector2(dry[0][1], dry[0][2]), at)
	assert_eq(w.record.used("r_cups_5"), 1)
	WorldDrops._drop(w, World.PK_COIN, at, Vector2.ZERO)
	assert_eq(w.pickups.size(), before + 1, "every other drop falls")
	# A boss's death drops none either (Bosses._boss_died drops one through the same path).
	var plain := _world("")
	plain.step(DT, {})
	WorldDrops._drop(plain, World.PK_POTION, at, Vector2.ZERO)
	assert_eq(plain.pickups.size(), before + 1, "no Reading: the potion drops")


func test_five_of_cups_heals_all_at_a_boss_phase_and_at_its_death() -> void:
	var w := _world("r_cups_5", [0, 1, 2])
	w.step(DT, {})
	var boss := w._spawn_boss(Bestiary.CHANDELIER, false)
	w.players[0].hp = 1
	w.players[1].hp = 2
	WorldPlayers._fall(w, w.players[2])
	w.take_events()
	w.phase_turn(boss, 1.0)
	assert_eq(w.players[0].hp, w.players[0].max_hp, "a phase turn heals her to full")
	assert_eq(w.players[1].hp, w.players[1].max_hp)
	assert_true(w.players[2].down, "the fallen stay down until the boss dies")
	var waves := _shows(w.take_events(), Readings.SHOW_HEAL)
	assert_eq(waves.size(), 1, "one wave")
	assert_eq(Vector2(waves[0][1], waves[0][2]), boss.pos, "from the boss")
	assert_eq(int(waves[0][4]), w.players[0].max_hp - 1 + w.players[1].max_hp - 2, "the hearts it gave back")
	assert_eq(w.record.used("r_cups_5"), 1)
	w.players[0].hp = 1
	var at := boss.pos
	w._kill_enemy(boss, 0)
	assert_false(w.players[2].down, "the boss's death raises the fallen ...")
	for s: int in [0, 1, 2]:
		assert_eq(w.players[s].hp, w.players[s].max_hp, "... and heals every wizard to full: slot %d" % s)
	var death := _shows(w.take_events(), Readings.SHOW_HEAL)
	assert_eq(death.size(), 1)
	assert_eq(Vector2(death[0][1], death[0][2]), at, "the wave starts where the boss fell")
	assert_eq(w.record.used("r_cups_5"), 3, "the phase's wave, the boss's potion kept from the floor, the death's wave")
	# No Reading: a phase turn heals nobody.
	var plain := _world("", [0])
	plain.step(DT, {})
	var b2 := plain._spawn_boss(Bestiary.CHANDELIER, false)
	plain.players[0].hp = 1
	plain.phase_turn(b2, 1.0)
	assert_eq(plain.players[0].hp, 1)


# ------------------------------------------------------------ NINE OF CUPS ---
func test_nine_of_cups_first_two_hands_hold_only_arcana() -> void:
	for s: int in range(1, 9):
		var w := _world("r_cups_9", [0], s)
		w.step(DT, {})
		var p: World.Player = w.players[0]
		_level(w, 3)
		for hand: int in [1, 2]:
			w.step(DT, {})
			assert_eq(p.choices.size(), 3, "seed %d hand %d: a full hand" % [s, hand])
			for idx: int in p.choices:
				assert_eq(Upgrades.kind(idx), Upgrades.PASSIVE, "seed %d hand %d: arcana only" % [s, hand])
			w.step(DT, _pick_input(p, 0))
		assert_eq(w.record.used("r_cups_9"), 2, "credited at each wish hand")
	# The third hand is dealt as ever: over a few seeds it offers a spell.
	var spell_seen := false
	for s: int in range(1, 9):
		var w := _world("r_cups_9", [0], s)
		w.step(DT, {})
		var p: World.Player = w.players[0]
		_level(w, 3)
		for hand: int in [1, 2]:
			w.step(DT, {})
			w.step(DT, _pick_input(p, 0))
		w.step(DT, {})
		for idx: int in p.choices:
			spell_seen = spell_seen or Upgrades.kind(idx) == Upgrades.SPELL
	assert_true(spell_seen, "the third hand never offered a spell")


func test_nine_of_cups_redraws_are_free_in_those_hands() -> void:
	var w := _world("r_cups_9", [0], 3)
	w.step(DT, {})
	var p: World.Player = w.players[0]
	_level(w, 3)
	w.step(DT, {})
	p.redraws = 0
	var hands := {}
	for k: int in range(6):
		var offer := p.offer
		w.step(DT, _pick_input(p, Upgrades.REDRAW_INPUT))
		assert_eq(p.offer, offer + 1, "a free redraw deals a new hand, none left")
		hands[p.choices.duplicate()] = true
		for idx: int in p.choices:
			assert_eq(Upgrades.kind(idx), Upgrades.PASSIVE, "the redrawn hand is the wish's too")
	assert_eq(p.redraws, 0, "nothing spent")
	assert_true(hands.size() > 1, "the free redraws dealt the same hand every time")
	assert_eq(_shows(w.take_events(), Readings.SHOW_FREE).size(), 6)
	assert_true(w.record.used("r_cups_9") >= 7, "each wish hand and each free redraw")
	# The view agrees: the snapshot's level and draws name the hand.
	var row: PackedFloat32Array = w.snapshot()["p"]
	assert_true(WorldLevels.free_redraw(w.reading, int(row[World.P_LEVEL]), int(row[World.P_DRAWS])), "the tray says FREE")
	# Past the second hand a redraw costs one again.
	w.step(DT, _pick_input(p, 0))
	w.step(DT, {})
	w.step(DT, _pick_input(p, 0))
	w.step(DT, {})
	p.redraws = 1
	assert_false(WorldLevels.free_redraw(w.reading, w.party_level, p.pending + 1))
	w.step(DT, _pick_input(p, Upgrades.REDRAW_INPUT))
	assert_eq(p.redraws, 0, "the third hand's redraw is paid")
	assert_false(WorldLevels.free_redraw("", 2, 1), "no Reading, never free")


# ---------------------------------------------------------------- SmashBot ---
func test_smash_bot_redraws_a_free_hand_for_its_pair() -> void:
	# FROST FAN's arcana is TEMPERANCE (BLIZZARD): a free hand without it is redrawn, one with it is taken.
	var w := _world("r_cups_9", [0], 4, {})
	w.step(DT, {})
	var p: World.Player = w.players[0]
	p.upgrades = {Upgrades.W_FROST: 1}
	_level(w, 2)
	w.step(DT, {})
	p.choices = [Upgrades.SWIFT, Upgrades.MAGNET, Upgrades.WISDOM] as Array[int]
	var bot := SmashBot.new(3, SmashBot.CASUAL)
	var inp := bot.decide_in_world(w, 0)
	assert_eq(int(inp[6]), Upgrades.REDRAW_INPUT, "it wishes again")
	p.choices = [Upgrades.SWIFT, Upgrades.REGEN, Upgrades.WISDOM] as Array[int]
	p.offer += 1
	inp = bot.decide_in_world(w, 0)
	assert_eq(int(inp[6]), 1, "it takes the pair's arcana")
	# Its wish has an end: a hand it keeps redrawing is taken after SmashBot.WISH_TRIES.
	p.choices = [Upgrades.SWIFT, Upgrades.MAGNET, Upgrades.WISDOM] as Array[int]
	var fresh := SmashBot.new(5, SmashBot.CASUAL)
	var redraws := 0
	for _i: int in range(SmashBot.WISH_TRIES + 3):
		p.offer += 1
		if int(fresh.decide_in_world(w, 0)[6]) == Upgrades.REDRAW_INPUT:
			redraws += 1
	assert_eq(redraws, SmashBot.WISH_TRIES)
	# A paid redraw is never spent this way.
	var paid := _world("", [0], 4)
	paid.step(DT, {})
	var q: World.Player = paid.players[0]
	q.upgrades = {Upgrades.W_FROST: 1}
	q.choices = [Upgrades.SWIFT, Upgrades.MAGNET, Upgrades.WISDOM] as Array[int]
	assert_true(int(SmashBot.new(3, SmashBot.CASUAL).decide_in_world(paid, 0)[6]) >= 0, "no free hand, no wish")


func test_smash_bot_fills_five_spell_slots_under_ten_of_wands() -> void:
	# Three spells held, a hand of a new spell, a level of a held one and a fresh arcana: under TEN OF WANDS the new
	# spell (the slots are the point); without it the casual bot levels what she has.
	var hand: Array[int] = [Upgrades.W_RUNE, Upgrades.W_FIRE, Upgrades.WISDOM]
	var held := {Upgrades.W_ARCANE: 2, Upgrades.W_FIRE: 2, Upgrades.W_FROST: 1}
	var w := _world("r_wands_10", [0], 4)
	w.step(DT, {})
	w.players[0].upgrades = held.duplicate()
	w.players[0].choices = hand.duplicate()
	assert_eq(int(SmashBot.new(3, SmashBot.CASUAL).decide_in_world(w, 0)[6]), 0, "TEN OF WANDS: the fourth spell")
	assert_eq(int(SmashBot.new(3, SmashBot.VETERAN).decide_in_world(w, 0)[6]), 0, "the veteran fills them too")
	var plain := _world("", [0], 4)
	plain.step(DT, {})
	plain.players[0].upgrades = held.duplicate()
	plain.players[0].choices = hand.duplicate()
	assert_eq(int(SmashBot.new(3, SmashBot.CASUAL).decide_in_world(plain, 0)[6]), 1, "no Reading: as before")
