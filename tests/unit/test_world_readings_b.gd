extends TestCase
## The Readings of Swords and Pentacles (job R2b, docs/content_list.md § 42) through the real World path: each rule as
## the content list words it, where it is credited (Results.use) and what it tells the arena (World.EV_READING), and
## the SmashBot's lessons for them.


func _world(level: int, key: String, slots: Array = [0, 1], seed_value: int = 7) -> World:
	var w := World.new(slots, seed_value, Tuning.new())
	w.apply_seal(level)
	w.apply_reading(key)
	return w


## The EV_READING events of row `key` waiting in w.events.
func _told(w: World, key: String) -> Array:
	var out: Array = []
	for ev: Array in w.events:
		if int(ev[0]) == World.EV_READING and int(ev[3]) == Readings.SHOW_ROW + Readings.index_of(key):
			out.append(ev)
	return out


func _count(w: World, code: int) -> int:
	var n := 0
	for ev: Array in w.events:
		if int(ev[0]) == code:
			n += 1
	return n


func _pickup(kind: int, at: Vector2 = Vector2.ZERO, value: int = 0) -> World.Pickup:
	var k := World.Pickup.new()
	k.kind = kind
	k.pos = at
	k.value = value
	return k


func _fight(w: World) -> void:
	w.phase = World.PH_FIGHT
	w.phase_t = 0.0


# ------------------------------------------------------------ ACE OF SWORDS ---
func test_ace_of_swords_gives_two_novas_and_each_boss_fills_them_back() -> void:
	var plain := _world(0, "")
	var w := _world(0, "r_swords_1")
	for s: int in [0, 1]:
		assert_eq(w.players[s].bombs, plain.players[s].bombs + 2, "+2 nova charges")
		assert_eq(w.record.used_by(s, "r_swords_1"), 1, "credited as they are given")
	var given := _told(w, "r_swords_1")
	assert_eq(given.size(), 2, "the arena is told for each wizard")
	assert_eq(given[0][4], Vector3i(0, 2, World.READ_START))
	var start: int = w.players[0].bombs
	w.players[0].bombs = 1 # she spent them
	w.players[1].bombs = start + 1 # a card gave her one more: she keeps it
	w.events.clear()
	WorldWaves.spawn_enemy(w, Bestiary.CHANDELIER, 0)
	assert_eq(w.players[0].bombs, start, "a boss's arrival fills them back to her start")
	assert_eq(w.players[1].bombs, start + 1, "and never takes one away")
	var back := _told(w, "r_swords_1")
	assert_eq(back.size(), 2, "the arena is told for each wizard as the boss comes")
	assert_eq(back[0][4], Vector3i(0, start - 1, World.READ_ACTS), "the charges given back")
	assert_eq(back[1][4], Vector3i(1, 0, World.READ_IDLE), "hers were full: her charges flash, none given")
	assert_eq(w.record.used_by(0, "r_swords_1"), 2)
	assert_eq(w.record.used_by(1, "r_swords_1"), 1)
	w.players[0].bombs = 0
	Bosses._spawn_boss(w, World.LICH, true)
	assert_eq(w.players[0].bombs, start, "every boss: the Archlich too")
	plain.players[0].bombs = 0
	WorldWaves.spawn_enemy(plain, Bestiary.CHANDELIER, 0)
	assert_eq(plain.players[0].bombs, 0, "without the Reading a boss gives nothing back")


# ---------------------------------------------------------- THREE OF SWORDS ---
func test_three_of_swords_caps_hearts_at_three() -> void:
	var w := _world(0, "r_swords_3")
	for s: int in [0, 1]:
		assert_eq(w.players[s].max_hp, 3)
		assert_eq(w.players[s].hp, 3)
	assert_eq(w.record.used("r_swords_3"), 2, "credited for each wizard it caps")
	assert_eq(_told(w, "r_swords_3")[0][4], Vector3i(0, 3, World.READ_START))
	assert_eq(_world(World.SEAL_EASY, "r_swords_3").players[0].max_hp, 3, "APPRENTICE's two more: capped as well")
	var vigor := -1
	for i: int in range(Loot.count()):
		if Loot.kind(i) == Loot.KIND_ARMOR and Loot.effect(i) == Loot.ST_VIGOR:
			vigor = i
	var p: World.Player = w.players[0]
	WorldDrops._chest_item(w, p, vigor, Loot.LEGENDARY)
	assert_eq(p.max_hp, 3, "a heart's armour lifts her no higher")
	assert_eq(p.hp, 3)
	p.hp = 1
	WorldDrops._collect(w, p, _pickup(World.PK_POTION))
	assert_eq(p.hp, 3, "a potion heals to the cap")
	var plain := _world(0, "")
	WorldDrops._chest_item(plain, plain.players[0], vigor, Loot.LEGENDARY)
	assert_true(plain.players[0].max_hp > World.BASE_HEARTS, "without the Reading the armour adds hearts")


func test_three_of_swords_all_damage_is_x1_6_and_its_bite_is_credited() -> void:
	var lost := {}
	for key: String in ["", "r_swords_3"]:
		var w := _world(0, key)
		var e := WorldWaves.spawn_enemy(w, World.ORC, 0, Vector2(300, 200))
		var before := e.hp
		w.damage_enemy(e, 2.0, 0, Vector2.ZERO)
		lost[key] = before - e.hp
	assert_near(float(lost["r_swords_3"]) / float(lost[""]), 1.6, 0.0001, "a wizard's hit x1.6")
	var w3 := _world(0, "r_swords_3")
	var capped := w3.record.used_by(0, "r_swords_3")
	var g := WorldWaves.spawn_enemy(w3, World.GOBLIN, 0, Vector2(300, 200))
	g.hp = 1.5
	w3.damage_enemy(g, 1.0, 0, Vector2.ZERO)
	assert_true(g.dead, "1.6 kills a foe 1.0 would have left")
	assert_eq(w3.record.used_by(0, "r_swords_3"), capped + 1, "the bite is credited at the kill it made")
	var bites := _told(w3, "r_swords_3").filter(func(ev: Array) -> bool: return (ev[4] as Vector3i).z == World.READ_ACTS)
	assert_eq(bites.size(), 1, "the arena is told of the kill the bite made")
	assert_eq(bites[0][4], Vector3i(0, 0, World.READ_ACTS))
	assert_near(Vector2(bites[0][1], bites[0][2]).distance_to(g.pos), 0.0, 0.5, "at the foe it slew")
	w3.events.clear()
	var g2 := WorldWaves.spawn_enemy(w3, World.GOBLIN, 0, Vector2(300, 200))
	g2.hp = 0.5
	w3.damage_enemy(g2, 1.0, 0, Vector2.ZERO)
	assert_true(g2.dead)
	assert_eq(w3.record.used_by(0, "r_swords_3"), capped + 1, "a kill the plain hit made too is no bite")
	assert_eq(_told(w3, "r_swords_3").size(), 0, "and the arena is not told of it")
	var o := WorldWaves.spawn_enemy(w3, World.ORC, 0, Vector2(300, 200))
	var ob := o.hp
	w3.damage_enemy(o, 2.0, -1, Vector2.ZERO, true)
	assert_near(ob - o.hp, 2.0, 0.0001, "a hit no wizard made is not raised")


# ---------------------------------------------------------- SEVEN OF SWORDS ---
func test_seven_of_swords_elites_come_twice_as_often() -> void:
	var elites := {}
	for key: String in ["", "r_swords_7"]:
		var w := _world(0, key, [0], 5)
		_fight(w)
		var n := 0
		var marks: Array[int] = []
		for i: int in range(roundi(w.tune.elite_interval / 0.25) + 1):
			w.events.clear()
			WorldWaves._direct_horde(w, 0.25)
			if _count(w, World.EV_ELITE) > 0:
				n += _count(w, World.EV_ELITE)
				marks.append(i)
		elites[key] = [n, marks, w.record.used("r_swords_7")]
	assert_eq(int(elites[""][0]), 1, "one elite in an interval as built")
	assert_eq(int(elites["r_swords_7"][0]), 2, "two under SEVEN OF SWORDS")
	assert_true(int(elites["r_swords_7"][1][0]) < int(elites[""][1][0]), "the first comes at half the interval")
	assert_eq(int(elites["r_swords_7"][2]), 2, "credited for each elite it brings")


func test_seven_of_swords_every_elite_drops_a_party_tome() -> void:
	for key: String in ["", "r_swords_7"]:
		var w := _world(0, key, [0], 5)
		w.tune.party_tome_elite = 0.0 # as built, none of these would
		w.wave = 3
		WorldWaves._spawn_elite(w)
		var e: World.Enemy = w.enemies[-1]
		w.events.clear()
		WorldEnemies._kill_enemy(w, e, 0)
		var tomes := w.pickups.filter(func(k: World.Pickup) -> bool: return k.kind == World.PK_TOME_PARTY)
		assert_eq(tomes.size(), 1 if key != "" else 0, key)
		if key != "":
			var chest: World.Pickup = w.pickups.filter(func(k: World.Pickup) -> bool: return k.kind == World.PK_CHEST)[0]
			var tome: World.Pickup = tomes[0]
			assert_true(tome.pos.distance_to(chest.pos) >= WorldDrops.ELITE_TOME_ASIDE.length() - 0.5,
				"the tome falls beside the elite's chest, not on it")
		assert_eq(w.record.used("r_swords_7"), 1 if key != "" else 0, key)
		assert_eq(_told(w, "r_swords_7").size(), 1 if key != "" else 0, "the arena makes it glow as it falls")


# ------------------------------------------------------------ TEN OF SWORDS ---
func test_ten_of_swords_foes_join_the_horde_from_one_minute() -> void:
	var w := _world(0, "r_swords_10", [0], 11)
	_fight(w)
	w.wave_time = 59.0
	for i: int in range(200):
		assert_true(int(WorldWaves._roll_group(w)[1][0][0]) != Bestiary.SWORDS, "none before 1:00")
	w.wave_time = 61.0
	var swords := 0
	var cap := Bestiary.cap_of(Bestiary.horde_row(Bestiary.SWORDS), 1)
	for i: int in range(200):
		var g := WorldWaves._roll_group(w)
		if int(g[1][0][0]) == Bestiary.SWORDS:
			swords += 1
			assert_eq(int(g[0]), Bestiary.GROUP)
			assert_true(int(g[1][0][1]) >= 1 and int(g[1][0][1]) <= cap, "its row's size, under its cap")
	assert_true(swords > 25 and swords < 80, "about a quarter of the rolls: %d in 200" % swords)
	assert_eq(w.record.used("r_swords_10"), swords, "credited for each group")
	assert_eq(_told(w, "r_swords_10").size(), 1, "the first group is announced once")
	var plain := _world(0, "", [0], 11)
	_fight(plain)
	plain.wave_time = 61.0
	for i: int in range(200):
		assert_true(int(WorldWaves._roll_group(plain)[1][0][0]) != Bestiary.SWORDS, "as built: not in act I")
	WorldWaves.spawn_enemy(w, Bestiary.CHANDELIER, 0)
	for i: int in range(100):
		assert_true(int(WorldWaves._roll_group(w)[1][0][0]) != Bestiary.SWORDS, "never while a boss is up")


func test_ten_of_swords_xp_is_x1_3_even_on_the_smallest_gems() -> void:
	var got := {}
	for key: String in ["", "r_swords_10"]:
		var w := _world(0, key, [0], 3)
		w.tune.xp_first_level = 100000.0 # no level-up: the pool holds every point
		var p: World.Player = w.players[0]
		for i: int in range(100):
			WorldDrops._collect(w, p, _pickup(World.PK_XP, p.pos, 1))
		got[key] = [w.party_xp, w.record.used("r_swords_10")]
	assert_eq(int(got[""][0]), 100)
	assert_true(int(got["r_swords_10"][0]) >= 129 and int(got["r_swords_10"][0]) <= 130, "x1.3 on gems of 1: %d" % int(got["r_swords_10"][0]))
	assert_true(int(got["r_swords_10"][1]) >= 29, "credited for each point it adds")


# --------------------------------------------------------- ACE OF PENTACLES ---
func test_ace_of_pentacles_gives_150_gold_and_a_shrine_at_the_door() -> void:
	var w := _world(0, "r_pent_1")
	for s: int in [0, 1]:
		assert_near(w.players[s].gold, 150.0)
		assert_eq(w.record.used_by(s, "r_pent_1"), 1)
	assert_eq(_told(w, "r_pent_1")[0][4], Vector3i(0, 150, World.READ_START))
	assert_eq(w.shrines.size(), 1, "a shrine stands at the door")
	var sh: World.Shrine = w.shrines[0]
	assert_eq(sh.kind, Gamble.SOLO)
	var off := sh.pos - w.party_center()
	assert_true(absf(off.x) >= w.tune.reading_door_shrine - 0.5, "beside the start, off the ring the party stands in")
	assert_true(absf(off.x) <= G.SCREEN.x / 2.0 - 24.0 and absf(off.y) <= 24.0, "in view from the first second")
	assert_eq(sh.cost, Gamble.cost(Gamble.SOLO, 1, w.tune.shrine_cost_base, w.tune.shrine_cost_per_min, w.tune.team_cost_mul))
	assert_true(sh.cost <= 150, "her gold pays it")
	var p: World.Player = w.players[0]
	p.pos = sh.pos
	for i: int in range(roundi((w.phase_t + w.tune.shrine_hold + 0.3) * 60.0)):
		w.step(1.0 / 60.0, {})
	assert_near(p.gold, 150.0 - sh.cost, 0.001, "she bet at the door")
	var plain := _world(0, "")
	assert_eq(plain.shrines.size(), 0)
	assert_near(plain.players[0].gold, 0.0)


# -------------------------------------------------------- FOUR OF PENTACLES ---
func test_four_of_pentacles_no_shrines_appear() -> void:
	var shrines := {}
	for key: String in ["", "r_pent_4"]:
		var w := _world(0, key)
		_fight(w)
		w.events.clear()
		var seen := 0
		for i: int in range(roundi((w.tune.team_shrine_first + 1.0) / 0.5)):
			WorldShrines._update_shrines(w, 0.5)
			seen = maxi(seen, w.shrines.size())
		var told := _told(w, "r_pent_4").filter(func(ev: Array) -> bool: return ev[4] == Vector3i(-1, 0, World.READ_IDLE))
		shrines[key] = [seen, w.record.used("r_pent_4"), told.size()]
	assert_true(int(shrines[""][0]) > 0, "shrines as built")
	assert_eq(int(shrines["r_pent_4"][0]), 0, "none under the miser")
	assert_true(int(shrines["r_pent_4"][1]) >= 2, "credited each time one was due")
	assert_true(int(shrines["r_pent_4"][2]) >= 2, "and the arena is told each time (it says so the first time)")


func test_four_of_pentacles_every_100_gold_heals_a_heart() -> void:
	var w := _world(0, "r_pent_4", [0])
	var p: World.Player = w.players[0]
	assert_eq(_told(w, "r_pent_4")[0][4], Vector3i(0, 100, World.READ_START), "the arena says the rule as she starts")
	p.hp = p.max_hp - 2
	for i: int in range(99):
		WorldDrops._collect(w, p, _pickup(World.PK_COIN, p.pos))
	assert_eq(p.hp, p.max_hp - 2, "99 gold: not yet")
	w.events.clear()
	WorldDrops._collect(w, p, _pickup(World.PK_COIN, p.pos))
	assert_eq(p.hp, p.max_hp - 1, "the hundredth gold heals a heart")
	assert_eq(_told(w, "r_pent_4")[0][4], Vector3i(0, 100, World.READ_ACTS), "the arena names the gold that bought it")
	assert_eq(w.record.used("r_pent_4"), 1)
	for i: int in range(20):
		WorldDrops._collect(w, p, _pickup(World.PK_GEM, p.pos))
	assert_eq(p.hp, p.max_hp, "gems count: 200 heals the next")
	w.events.clear()
	for i: int in range(20):
		WorldDrops._collect(w, p, _pickup(World.PK_GEM, p.pos))
	assert_eq(p.hp, p.max_hp)
	assert_eq(_told(w, "r_pent_4")[0][4], Vector3i(0, 300, World.READ_IDLE), "at full hearts the mark passes")
	assert_eq(w.record.used("r_pent_4"), 2, "credited only for a heart healed")
	var plain := _world(0, "", [0])
	plain.players[0].hp = 1
	for i: int in range(150):
		WorldDrops._collect(plain, plain.players[0], _pickup(World.PK_COIN))
	assert_eq(plain.players[0].hp, 1, "without the Reading gold heals nothing")


# -------------------------------------------------------- NINE OF PENTACLES ---
func test_nine_of_pentacles_chests_hold_two_items() -> void:
	for key: String in ["", "r_pent_9"]:
		var w := _world(0, key, [0], 3)
		var p: World.Player = w.players[0]
		w.events.clear()
		WorldDrops._collect(w, p, _pickup(World.PK_CHEST, p.pos))
		var chests := w.events.filter(func(ev: Array) -> bool: return int(ev[0]) == World.EV_CHEST)
		assert_eq(chests.size(), 2 if key != "" else 1, key)
		assert_eq(int(w.record.stat(0, "chests")), 1, "one chest opened")
		if key != "":
			assert_eq(int(chests[0][3]), 0)
			assert_eq(int(chests[1][3]), WorldDrops.CHEST_MORE, "the second item's reel")
			assert_eq(int(chests[0][4]) % 8, int(chests[1][4]) % 8, "both of the chest's tier")
			assert_eq(w.record.used("r_pent_9"), 1)


# --------------------------------------------------------- TEN OF PENTACLES ---
func test_ten_of_pentacles_plays_the_next_step() -> void:
	for level: int in range(Seals.MIN, Seals.MAX):
		var w := _world(level, "r_pent_10")
		var next := _world(level + 1, "")
		var step_name := Seals.title(level)
		assert_eq(w.seal, level, step_name + ": the table's step stays (the header, the booking)")
		assert_eq(int((w.snapshot()["w"] as PackedFloat32Array)[World.W_SEAL]), level)
		assert_eq(w.seal_played, level + 1)
		assert_eq(w.seal_card, Seals.card(level), step_name + ": its own Seal card")
		for f: String in ["seal_hp", "seal_horde", "seal_boss", "seal_speed", "seal_potions", "seal_luck", "seal_rift",
				"seal_omen", "seal_potion_heal", "seal_group", "seal_cap", "seal_elite_hp", "seal_escort", "seal_hand",
				"seal_ritual", "seal_boss_fate", "seal_ultra", "fate_cruel"]:
			assert_eq(w.get(f), next.get(f), "%s plays the next step's %s" % [step_name, f])
		for s: int in [0, 1]:
			assert_eq(w.players[s].max_hp, next.players[s].max_hp, step_name + ": the next step's hearts")
			assert_eq(w.players[s].hp, next.players[s].hp)
			assert_eq(w.players[s].lives, next.players[s].lives)
			assert_eq(w.players[s].banned, next.players[s].banned)
		assert_eq(w.record.used("r_pent_10"), 1)
		assert_eq(_told(w, "r_pent_10")[0][4], Vector3i(-1, level + 1, World.READ_START), "the arena names the step")
	var top := _world(Seals.MAX, "r_pent_10")
	var viii := Seals.values(Seals.MAX)
	assert_eq(top.seal_played, Seals.MAX)
	for k: String in Seals.PER_SEAL:
		assert_near(float(top.get("seal_" + k)), float(viii[k]) + float(Seals.PER_SEAL[k]), 0.0001, "SEAL VIII: one more " + k)
	assert_eq(top.players[0].lives, 1, "and SEAL VIII's rules")
	assert_near(top.seal_ritual, 2.0)


func test_ten_of_pentacles_pays_double_crystals() -> void:
	var run := {"seconds": 600.0, "kills": 900, "liches": 2, "won": false, "seal": 2}
	var a := Profile.new()
	var paid := a.finish_run(run)
	var b := Profile.new()
	var doubled := run.duplicate()
	doubled["reading"] = "r_pent_10"
	assert_eq(b.finish_run(doubled), roundi(paid * 2.0))
	assert_true(Seals.pay_line(b.last_pay).ends_with("CRYSTALS X2"), Seals.pay_line(b.last_pay))
	assert_false(Seals.pay_line(a.last_pay).contains("CRYSTALS X"))
	assert_true(PixelFont.text_width(Seals.pay_line({"seal": 9, "mul": 10.0, "bounty": 9999, "prize": Seals.prize(9),
		"card": Seals.card(9), "reading": 2.0}), 1) <= 470, "the longest line fits")
	var won := {"seconds": 900.0, "kills": 1200, "liches": 2, "won": true, "seal": 3}
	var c := Profile.new()
	c.seal_unlocked = 3
	var plain_win := c.finish_run(won)
	var d := Profile.new()
	d.seal_unlocked = 3
	var read_win := won.duplicate()
	read_win["reading"] = "r_pent_10"
	assert_eq(d.finish_run(read_win) - Seals.prize(3), roundi((plain_win - Seals.prize(3)) * 2.0), "the first win's prize is the step's own")
	assert_eq(d.seal_unlocked, c.seal_unlocked, "the win opens what the table's step opens")
	assert_eq(d.seal_unlocked, 4, "the step after the table's, not one more")


# ------------------------------------------------------------------ the bot ---
func test_the_bot_learns_what_the_swords_and_pentacles_ask() -> void:
	var worth := {}
	for key: String in ["", "r_swords_7", "r_pent_9", "r_pent_4", "r_swords_3", "r_swords_1"]:
		var w := _world(0, key, [0])
		w.players[0].hp = w.players[0].max_hp - 2
		var bot := SmashBot.new(1)
		bot._sense_world(w, w.players[0])
		worth[key] = [bot._pickup_worth(World.PK_TOME_PARTY), bot._pickup_worth(World.PK_CHEST), bot._pickup_worth(World.PK_COIN),
			bot._read_careful, bot._read_novas]
	assert_near(float(worth["r_swords_7"][0]), float(worth[""][0]) * SmashBot.READ_TOME, 0.0001, "SEVEN OF SWORDS: it fetches the tome")
	assert_near(float(worth["r_pent_9"][1]), float(worth[""][1]) * SmashBot.READ_CHEST, 0.0001, "NINE OF PENTACLES: chests")
	assert_near(float(worth["r_pent_4"][2]), float(worth[""][2]) + SmashBot.READ_GOLD_HURT * 2.0, 0.0001, "FOUR OF PENTACLES: gold heals")
	assert_true(bool(worth["r_swords_3"][3]) and not bool(worth[""][3]), "THREE OF SWORDS: it plays three hearts carefully")
	assert_true(bool(worth["r_swords_1"][4]) and not bool(worth[""][4]), "ACE OF SWORDS: novas are free before a boss")
	var boss := _world(0, "r_swords_1", [0])
	WorldWaves.spawn_enemy(boss, Bestiary.CHANDELIER, 0)
	var held := SmashBot.new(1)
	held._sense_world(boss, boss.players[0])
	assert_false(held._read_novas, "with the boss up they are not given back again")


## ACE OF PENTACLES's shrine at the door: two bots on it would reset each other's hold, so the nearer bets and the
## other leaves it to her; within the first seconds one of them has bet.
func test_the_bots_bet_at_the_door_shrine() -> void:
	var w := _world(0, "r_pent_1", [0, 1], 7)
	var bots := {0: SmashBot.new(1), 1: SmashBot.new(2)}
	var bet := false
	for i: int in range(60 * 12):
		var inputs := {}
		for s: int in bots:
			inputs[s] = (bots[s] as SmashBot).decide_in_world(w, s)
		w.step(1.0 / 60.0, inputs)
		bet = bet or w.players[0].gold < 150.0 or w.players[1].gold < 150.0
	assert_true(bet, "a bot bet at the door")
	var sh: World.Shrine = World.Shrine.new()
	sh.kind = Gamble.SOLO
	sh.pos = Vector2(300, 200)
	sh.cost = 60
	w.shrines.clear()
	w.shrines.append(sh)
	w.players[0].pos = sh.pos + Vector2(4, 0)
	w.players[1].pos = sh.pos + Vector2(20, 0)
	assert_false(SmashBot._door_shrine_mate(w, w.players[0], sh.pos), "the nearer keeps it")
	assert_true(SmashBot._door_shrine_mate(w, w.players[1], sh.pos), "the other leaves it to her")
	w.players[0].gold = 0.0
	assert_false(SmashBot._door_shrine_mate(w, w.players[1], sh.pos), "unless she cannot pay")
	# The same lesson for the arena's own bots, fed from the view (ArenaSeats._bot_input): each other wizard as
	# [feet, seat, gold, standing, apprentice].
	var at := Vector2(300, 200)
	assert_true(SmashBot.solo_shrine_mate(at + Vector2(20, 0), 1, at, 60.0, [[at + Vector2(4, 0), 0, 150.0, true, false]]))
	assert_false(SmashBot.solo_shrine_mate(at + Vector2(4, 0), 0, at, 60.0, [[at + Vector2(20, 0), 1, 150.0, true, false]]))
	assert_true(SmashBot.solo_shrine_mate(at, 1, at, 60.0, [[at, 0, 150.0, true, false]]), "a tie: the lower seat bets")
	assert_false(SmashBot.solo_shrine_mate(at, 0, at, 60.0, [[at, 1, 150.0, true, false]]))
	assert_false(SmashBot.solo_shrine_mate(at + Vector2(20, 0), 1, at, 60.0, [[at, 0, 30.0, true, false]]), "she cannot pay")
	assert_false(SmashBot.solo_shrine_mate(at + Vector2(20, 0), 1, at, 60.0, [[at, 0, 150.0, false, false]]), "she is down")
	assert_false(SmashBot.solo_shrine_mate(at + Vector2(20, 0), 1, at, 60.0, [[at, 0, 150.0, true, true]]), "an apprentice")


## Two bots play the first seconds of a run under each of the eight without an engine error.
func test_each_reading_plays() -> void:
	for key: String in ["r_swords_1", "r_swords_3", "r_swords_7", "r_swords_10", "r_pent_1", "r_pent_4", "r_pent_9", "r_pent_10"]:
		var w := _world(0, key, [0, 1], 9)
		var bots := {0: SmashBot.new(1), 1: SmashBot.new(2)}
		for i: int in range(60 * 5):
			var inputs := {}
			for s: int in bots:
				var inp: PackedFloat32Array = (bots[s] as SmashBot).decide_in_world(w, s)
				var p: World.Player = w.players[s]
				if not p.choices.is_empty():
					inp = SmashBot.with_pick(inp, p.choices, p.offer)
				inputs[s] = inp
			w.step(1.0 / 60.0, inputs)
		assert_true(w.wave_time > 2.0, key)
		assert_eq(int((w.snapshot()["w"] as PackedFloat32Array)[World.W_READING]), Readings.index_of(key))
