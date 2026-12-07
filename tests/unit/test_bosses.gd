extends TestCase
## Bosses: the schedule, when a boss is due, its health by party size and its phases (game/logic/bosses.gd).


func test_default_tuning_builds_the_schedule_table() -> void:
	assert_eq(Bosses.schedule_from(Tuning.new()), Bosses.SCHEDULE)
	var t := Tuning.new()
	t.run_minutes = 3.0
	t.boss_every_min = 1.0
	assert_eq(Bosses.schedule_from(t), [[60.0, Bestiary.CHANDELIER, false], [120.0, Bestiary.GHOSTWRITER, false], [180.0, World.LICH, true]])
	t.run_minutes = 4.0
	assert_eq(Bosses.schedule_from(t)[2], [180.0, World.LICH, false], "visits past the act bosses are the Lich's")
	assert_eq(Bosses.SCHEDULE, ACT_SCHEDULE)


func test_due_finds_the_row_in_the_window() -> void:
	assert_eq(Bosses.due(0.0, 299.0), -1)
	assert_eq(Bosses.due(240.0, 300.0), 0)
	assert_eq(Bosses.due(300.0, 360.0), -1, "a row is due once")
	assert_eq(Bosses.due(540.0, 600.0), 1)
	assert_eq(Bosses.due(840.0, 900.0), 2)
	assert_true(Bosses.SCHEDULE[2][2], "the last row is the final")
	assert_eq(Bosses.final_time(), 900.0)


func test_health_grows_with_the_party_and_each_visit() -> void:
	var hp: float = Bestiary.KINDS[World.LICH][Bestiary.K_HP]
	for n: int in range(1, 5):
		assert_near(Bosses.health(World.LICH, 6, n, 1.0, 0.0), hp * Bosses.PARTY_HP[n - 1], 0.001)
	var lich_twice: Array = [[300.0, World.LICH, false], [600.0, World.LICH, false], [900.0, World.LICH, true]]
	assert_near(Bosses.health(World.LICH, 11, 1, 1.0, 0.0, lich_twice), hp * (1.0 + Bosses.CYCLE_HP), 0.001, "second visit")
	assert_near(Bosses.health(World.LICH, 16, 1, 1.0, 0.0), hp, 0.001, "the act schedule's Lich comes once")
	assert_near(Bosses.health(World.LICH, 6, 2, 1.5, 0.06), hp * Bosses.PARTY_HP[1] * 1.5 * 0.94, 0.001, "seal and wounds")
	assert_near(Bosses.health(Bestiary.CHANDELIER, 6, 1, 1.0, 0.0), float(Bestiary.KINDS[Bestiary.CHANDELIER][Bestiary.K_HP]), 0.001)


func test_the_final_health_is_written_out() -> void:
	for n: int in [1, 2, 4]:
		var w := World.new(range(n), 3)
		w.phase = World.PH_FIGHT
		w.wave = 16
		w.wave_time = 900.0
		var e: World.Enemy = w._spawn_boss(World.LICH, true)
		var want: float = float(Bestiary.KINDS[World.LICH][Bestiary.K_HP]) * w.tune.boss_hp_mul * Bosses.PARTY_HP[n - 1] \
			* Bosses.FINAL_HP * w.tune.final_hp_mul * (1.0 + w.tune.final_hp_per_player * (n - 1)) \
			* (1.0 + w.tune.final_hp_past_two * maxi(0, n - 2))
		assert_near(e.maxhp, want, 0.01, "%d wizards" % n)


## The fours job (7 Dec): the Archlich's health grows final_hp_past_two for each human wizard past the second, so a
## party of three or four meets her heavier and one or two wizards (with or without apprentices) are untouched.
func test_the_archlich_grows_tougher_for_each_human_past_two() -> void:
	var t := Tuning.new()
	assert_near(t.final_hp_past_two, 0.5, 0.0001, "the default")
	var base: Dictionary = {}
	for n: int in [1, 2, 3, 4]:
		var w := World.new(range(n), 3, t)
		w.phase = World.PH_FIGHT
		w.wave = 16
		w.wave_time = 900.0
		var e: World.Enemy = w._spawn_boss(World.LICH, true)
		var plain := Tuning.new()
		plain.set_value("final_hp_past_two", 0.0)
		var w0 := World.new(range(n), 3, plain)
		w0.phase = World.PH_FIGHT
		w0.wave = 16
		w0.wave_time = 900.0
		var e0: World.Enemy = w0._spawn_boss(World.LICH, true)
		base[n] = e.maxhp / e0.maxhp
	assert_near(float(base[1]), 1.0, 0.0001, "solo")
	assert_near(float(base[2]), 1.0, 0.0001, "a pair")
	assert_near(float(base[3]), 1.5, 0.0001, "three: 1 + 0.5 x 1")
	assert_near(float(base[4]), 2.0, 0.0001, "four: 1 + 0.5 x 2")
	var wa := World.new([0, 1, 2], 3, t, {}, {2: {"ai": true}})
	assert_near(wa.humans_past_two(), 0.0, 0.0001, "a pair's apprentice is no human past two")


func test_the_tuning_levers_give_the_tables() -> void:
	var t := Tuning.new()
	assert_eq(Bosses.party_hp_from(t), Bosses.PARTY_HP, "bit for bit, so the Lich's health is today's")
	assert_eq(t.boss_hp_per_cycle, Bosses.CYCLE_HP)


## The party rule reaches the bosses (6 Dec, job "party"): past two wizards a boss's health grows enemy_hp_past_two
## more a wizard, as a foe's does (World.horde_hp_share), so a pair's bosses can be light while a four's stay heavy.
func test_party_rule_past_two_wizards_the_bosses_grow_tougher() -> void:
	var t := Tuning.new()
	assert_true(t.set_value("boss_hp_per_player", 0.1))
	assert_true(t.set_value("enemy_hp_past_two", 0.3))
	var table: Array = Bosses.party_hp_from(t)
	assert_near(float(table[0]), 1.0, 0.0001, "one wizard")
	assert_near(float(table[1]), 1.1, 0.0001, "a pair: the per-wizard step alone")
	assert_near(float(table[2]), 1.5, 0.0001, "three: 1 + 0.1 x 2 + 0.3")
	assert_near(float(table[3]), 1.9, 0.0001, "four: 1 + 0.1 x 3 + 0.3 x 2")
	assert_near(Bosses.party_share(World.new(range(4), 3, t)), 1.9, 0.0001, "a four's bosses read the row")
	assert_near(Bosses.party_share(World.new([0, 1, 2], 3, t, {}, {2: {"ai": true}})), lerpf(1.1, 1.2, t.apprentice_scale),
		0.0001, "two humans and an apprentice: the first step counts her, the rule only humans past the second")
	assert_near(Bosses.party_share(World.new([0, 1, 2, 3], 3, t, {}, {3: {"ai": true}})), lerpf(1.2, 1.3, t.apprentice_scale) + 0.3,
		0.0001, "three humans and an apprentice: one human past the second")
	t.set_value("enemy_hp_past_two", 0.0)
	assert_near(float(Bosses.party_hp_from(t)[3]), 1.3, 0.0001, "at 0 the line is straight")


func test_phases_turn_at_their_lines() -> void:
	assert_eq(Bosses.phase(World.LICH, 0.51), 0)
	assert_eq(Bosses.phase(World.LICH, 0.49), 1)
	assert_eq(Bosses.phase(World.LICH, 0.76, true), 0)
	assert_eq(Bosses.phase(World.LICH, 0.74, true), 1, "ASCENDANT under 75%")
	assert_eq(Bosses.phase(World.LICH, 0.36, true), 1)
	assert_eq(Bosses.phase(World.LICH, 0.34, true), 2, "THE NINTH PAGE under 35%")
	assert_eq(Bosses.phase(Bestiary.GHOSTWRITER, 0.49), 1, "the act bosses turn at half")


func test_world_spawns_and_kills_a_boss_through_bosses() -> void:
	var w := World.new([0, 1], 3)
	w.phase = World.PH_FIGHT
	var e: World.Enemy = w._spawn_boss(World.LICH, false)
	assert_true(w.boss == e)
	assert_near(e.maxhp, Bosses.health(World.LICH, 1, 2, 1.0, 0.0) * w.tune.boss_hp_mul, 0.001)
	w.spawn_enemy(World.GOBLIN, 0, Vector2(200, 200))
	w._kill_enemy(e, 0)
	assert_true(w.boss == null, "the boss stayed")
	assert_eq(w.liches_slain, 1)
	for o: World.Enemy in w.enemies:
		assert_true(o.dead, "the field was not cleared")


func test_a_phase_turn_holds_the_boss_and_shields_it() -> void:
	var w := World.new([0], 3)
	w.phase = World.PH_FIGHT
	var e: World.Enemy = w._spawn_boss(World.LICH, false)
	w.eshot(World.ES_ORB, Vector2(100, 100), Vector2.ZERO, 3.0)
	w.phase_turn(e, 1.0)
	assert_true(w.eshots[0].dead, "the turn clears enemy shots")
	var hp := e.hp
	w._damage_enemy(e, 5.0, 0, Vector2.ZERO)
	assert_eq(e.hp, hp, "hurt while turning")
	var found := false
	for ev: Array in w.take_events():
		found = found or ev[0] == World.EV_PHASE
	assert_true(found, "no EV_PHASE")
	for _i: int in range(70):
		Bosses.think(w, e, 1.0 / 60.0, null, Vector2.RIGHT, 50.0)
	assert_eq(e.turn, 0.0)


## The act-boss schedule job L will switch to.
const ACT_SCHEDULE: Array = [[300.0, Bestiary.CHANDELIER, false], [600.0, Bestiary.GHOSTWRITER, false], [900.0, Bestiary.LICH, true]]


func test_the_header_starts_empty_for_each_boss() -> void:
	var w := World.new([0], 3)
	w.phase = World.PH_FIGHT
	w.boss_t = 2.0
	w.boss_arg = 9
	w.boss_meter = 0.5
	var e: World.Enemy = w._spawn_boss(World.LICH, false)
	assert_eq([w.boss_t, w.boss_arg, w.boss_meter], [0.0, 0, 0.0], "an arrival clears the header")
	w.boss_t = 1.0
	w.boss_arg = 3
	w.boss_meter = 0.2
	w._kill_enemy(e, 0)
	assert_eq([w.boss_t, w.boss_arg, w.boss_meter], [0.0, 0, 0.0], "a death clears the header")


func test_a_non_lich_boss_end_to_end() -> void:
	var w := World.new([0, 1, 2], 3)
	w.schedule = ACT_SCHEDULE
	w.phase = World.PH_FIGHT
	w.wave = 6
	w.wave_time = 300.0
	var e: World.Enemy = w._spawn_boss(Bestiary.CHANDELIER, false)
	assert_true(w.boss == e)
	assert_near(e.maxhp, Bosses.health_in(w, Bestiary.CHANDELIER), 0.001)
	assert_near(e.maxhp, float(Bestiary.KINDS[Bestiary.CHANDELIER][Bestiary.K_HP]) * Bosses.PARTY_HP[2] * w.tune.boss_hp_mul, 0.001, "first visit, three wizards")
	assert_near(e.spd, float(Bestiary.KINDS[Bestiary.CHANDELIER][Bestiary.K_SPD]), 0.001, "a fixed speed")
	var p0: World.Player = w.players[0]
	var d0 := e.pos.distance_to(p0.pos)
	for _i: int in range(60):
		WorldEnemies._update_enemy(w, e, 1.0 / 60.0)
	assert_true(e.pos.distance_to(p0.pos) < d0 or not e.entering, "it should come in")
	assert_eq(Bosses.phase(e.type, 0.51), 0)
	assert_eq(Bosses.phase(e.type, 0.49), 1)
	e.hp = e.maxhp * 0.4
	assert_eq(int(w.snapshot().w[World.W_BOSS_PHASE]), 1)
	assert_eq(int(w.snapshot().w[World.W_BOSS_TYPE]), Bestiary.CHANDELIER)
	w.add_hazard(Hazards.FIRE, Vector2(100, 100), Vector2(100, 100), 20.0, 1.0, 1.0, -1, e.id)
	w._kill_enemy(e, 0)
	assert_true(w.boss == null)
	assert_true(w.hazards.is_empty(), "its death clears the floor")
	assert_true(w.lull_left > 0.0, "a lull follows a boss that is not the final")
	assert_eq(int(w.snapshot().w[World.W_BOSS_TYPE]), -1)


func test_the_final_minute_with_another_kind_of_boss_up() -> void:
	var w := World.new([0], 3)
	w.schedule = ACT_SCHEDULE
	w.phase = World.PH_FIGHT
	w.wave = 15
	w.wave_time = 899.0
	var ghost: World.Enemy = w._spawn_boss(Bestiary.GHOSTWRITER, false)
	w.wave_time = 900.0
	w._tick_minute()
	assert_true(ghost.dead, "the other boss gives way")
	assert_true(w.boss == null)
	var queued := false
	for s: Dictionary in w.spawn_queue:
		queued = queued or (int(s.type) == World.LICH and s.get("final", false))
	assert_true(queued, "the scheduled final boss comes")
	assert_false(ghost.final)


## Runs the boss and the rows only for `secs`; `rows` gathers every row it lays.
func _arch_run(w: World, e: World.Enemy, secs: float, rows: Dictionary = {}) -> void:
	w._plist.assign(w.players.values())
	for _i: int in int(secs * 60.0):
		if e.dead:
			return
		WorldEnemies._update_enemy(w, e, 1.0 / 60.0)
		w._update_hazards(1.0 / 60.0)
		for h: Hazards.Hazard in w.hazards:
			rows[h.id] = h


func test_the_archlich_turns_at_75_and_35() -> void:
	var w := World.new([0, 1], 3, _no_pace())
	w.phase = World.PH_FIGHT
	w.wave = 16
	w.wave_time = 900.0
	for p: World.Player in w.players.values():
		p.invuln = 999.0
	var e: World.Enemy = w._spawn_boss(World.LICH, true)
	e.entering = false
	e.pos = G.ARENA.get_center() + Vector2(0, -80)
	_arch_run(w, e, 0.1)
	e.hp = e.maxhp * 0.76
	_arch_run(w, e, 0.1)
	assert_eq(e.turn, 0.0, "turned above 75%")
	var gob := w.spawn_enemy(World.GOBLIN, 0, Vector2(200, 200))
	w.players[0].hp = 1
	e.hp = e.maxhp * 0.74
	_arch_run(w, e, 1.0 / 60.0)
	assert_true(e.turn > 2.0, "THE ASCENSION holds 3 s")
	assert_true(gob.dead, "the field clears")
	assert_eq(w.players[0].hp, 1 + BossLich.ASCEND_HEAL, "the wizards heal")
	var rows := {}
	_arch_run(w, e, 40.0, rows)
	var comets := 0
	for h: Hazards.Hazard in rows.values():
		if h.kind == Hazards.BLAST and h.r == BossLich.COMET_R:
			comets += 1
			assert_true(h.warn0 >= Hazards.min_warn(h.r))
	assert_true(comets >= BossLich.COMETS, "no COMETFALL while ASCENDANT")
	e.hp = e.maxhp * 0.34
	_arch_run(w, e, 1.0 / 60.0)
	assert_true(e.turn > 2.0, "THE NINTH PAGE turns")
	rows = {}
	_arch_run(w, e, BossLich.PAGE_TURN + 0.2, rows)
	var safe := 0
	for h: Hazards.Hazard in rows.values():
		safe += 1 if h.kind == Hazards.SAFE else 0
	assert_eq(safe, 1, "LAST CANDLE as the page turns")
	_arch_run(w, e, 60.0, rows)
	var named := false
	for h: Hazards.Hazard in rows.values():
		named = named or h.follow >= 0
	assert_true(named, "no NAME on the last page")


func test_every_attack_table_passes_min_warn() -> void:
	for table: Array in [BossLich.ATTACKS, BossChandelier.ATTACKS, BossGhostwriter.ATTACKS]:
		for row: Array in table:
			if int(row[2]) >= 0:
				assert_true(float(row[1]) >= Hazards.min_warn(float(row[3])), "row %s" % [row])


## A fight with the Archlich in at 15:00 and `n` invulnerable wizards; its first think has run. With no `tune`, her
## pace rule is off (_no_pace): the phases' own tests bring her to a line at once and read the turns' own lengths.
func _arch_world(n: int, tune: Tuning = null) -> Array:
	var w := World.new(range(n), 3, tune if tune != null else _no_pace())
	w.phase = World.PH_FIGHT
	w.wave = 16
	w.wave_time = 900.0
	for p: World.Player in w.players.values():
		p.invuln = 999.0
	var e: World.Enemy = w._spawn_boss(World.LICH, true)
	e.entering = false
	e.pos = G.ARENA.get_center() + Vector2(0, -80)
	_arch_run(w, e, 0.1)
	return [w, e]


func test_the_archlich_spells_a_name_then_attacks_again() -> void:
	var made: Array = _arch_world(2)
	var w: World = made[0]
	var e: World.Enemy = made[1]
	e.hp = e.maxhp * 0.7
	_arch_run(w, e, BossLich.ASCEND_TURN + 0.2)
	e.hp = e.maxhp * 0.3
	_arch_run(w, e, BossLich.PAGE_TURN + 0.2)
	e.state = 0
	BossLich._arch_name(w, e)
	assert_eq(e.state, BossLich.NAME)
	_arch_run(w, e, 1.0)
	assert_true(int(w.boss_t) > 1, "the letters advance")
	_arch_run(w, e, 3.0)
	assert_true(e.state != BossLich.NAME, "stuck spelling")
	assert_eq(w.boss_arg, 0, "the word clears")
	var attacked := false
	for _i: int in 600:
		_arch_run(w, e, 1.0 / 60.0)
		attacked = attacked or (e.state != 0 and e.state != BossLich.NAME)
	assert_true(attacked, "no attack after the name")


func test_a_hit_past_both_lines_ascends_first() -> void:
	var made: Array = _arch_world(1)
	var w: World = made[0]
	var e: World.Enemy = made[1]
	var gob := w.spawn_enemy(World.GOBLIN, 0, Vector2(200, 200))
	w.players[0].hp = 1
	e.hp = e.maxhp * 0.3
	_arch_run(w, e, 1.0 / 60.0)
	assert_eq(int(e.enter_dir.y), 1, "THE ASCENSION first")
	assert_true(gob.dead, "the field clears")
	assert_eq(w.players[0].hp, 1 + BossLich.ASCEND_HEAL, "the wizards heal")
	_arch_run(w, e, BossLich.ASCEND_TURN + 0.1)
	assert_eq(int(e.enter_dir.y), 2, "then THE NINTH PAGE")


func test_the_archlich_turn_cancels_its_warnings() -> void:
	var made: Array = _arch_world(1)
	var w: World = made[0]
	var e: World.Enemy = made[1]
	var h := w.add_hazard(Hazards.BLAST, Vector2(300, 200), Vector2(300, 200), 30.0, 5.0, 0.15, -1, e.id)
	assert_true(h != null and h.boss)
	e.hp = e.maxhp * 0.7
	_arch_run(w, e, 1.0 / 60.0)
	assert_true(Bosses.row(w, h.id) == null, "a warning outlived the turn")


## A Tuning with the Archlich's pace rule off: no turn waits for her clock, no doom (THE LAST PAGE) ends her fight.
func _no_pace() -> Tuning:
	var t := Tuning.new()
	assert_true(t.set_value("arch_pace_secs", 0.0))
	assert_true(t.set_value("arch_doom_secs", 0.0))
	return t


## THE LAST PAGE takes a solo wizard between a death and her return too (not alive, not down, lives left, her respawn
## running): she does not come back, her one death stays booked once, and the run is lost (the pace check, 7 Dec).
func test_pace_rule_the_last_page_takes_a_solo_wizard_waiting_to_return() -> void:
	var t := _no_pace()
	assert_true(t.set_value("arch_doom_secs", 240.0))
	var made: Array = _arch_world(1, t)
	var w: World = made[0]
	var e: World.Enemy = made[1]
	var p: World.Player = w.players[0]
	p.lives = 3
	p.invuln = 0.0
	WorldPlayers.hurt_player(w, p, p.hp + 5)
	assert_true(not p.alive and not p.down and p.lives == 2 and p.respawn > 0.0, "she died with lives left")
	assert_eq(int(w.record.stat(0, "deaths")), 1, "her death, booked as she fell")
	e.t = e.final_t + 239.9
	for _i: int in 18: # 0.3 s of whole steps, through the page's turn at 240 s
		w.step(1.0 / 60.0, {})
	assert_eq(int(e.enter_dir.y), BossLich.LAST_PAGE, "THE LAST PAGE turned")
	assert_eq(w.phase, World.PH_GAMEOVER, "the run is lost at the doom")
	assert_eq(p.lives, 0, "no life left to return with")
	assert_eq(int(w.record.stat(0, "deaths")), 1, "still one death: the doom found her already fallen")
	for _i: int in 180:
		w.step(1.0 / 60.0, {})
	assert_false(p.alive, "she does not come back after the doom")


## The pace rule (7 Dec, job "pace"), its first end: the Archlich cannot be hurried past a phase. She turns to
## ASCENDANT (her 75% line) no sooner than (1 - 0.75) x arch_pace_secs into her fight and to THE NINTH PAGE (35%) no
## sooner than (1 - 0.35) x it. A party that brings her to a line sooner sees her turn at once and hold the turn
## (untouchable, as in any turn) until then; a party that is not ahead of her sees the turns' own 3 and 2.5 s. At the
## default 100 s her last third waits for 65 s into her fight: no won fight lasts under a minute.
func test_pace_rule_she_cannot_be_hurried_past_a_phase() -> void:
	var t0 := Tuning.new()
	assert_near(t0.arch_pace_secs, 100.0, 0.0001, "the pace, 100 s")
	assert_true((1.0 - Bosses.ARCH_PAGE) * t0.arch_pace_secs >= 60.0, "THE NINTH PAGE no sooner than 1:00 in")
	var t := _no_pace()
	assert_true(t.set_value("arch_pace_secs", 80.0))
	var made: Array = _arch_world(1, t)
	var w: World = made[0]
	var e: World.Enemy = made[1]
	_arch_run(w, e, 4.9)
	assert_near(Bosses.fight_secs(e), 5.0, 0.02, "5 s into her fight")
	e.hp = e.maxhp * 0.74
	_arch_run(w, e, 1.0 / 60.0)
	assert_eq(int(e.enter_dir.y), 1, "at 74% she turns to ASCENDANT at once")
	assert_near(e.turn, 15.0, 0.05, "and holds her turn 15 s, to 20 s into her fight (0.25 x 80)")
	_arch_run(w, e, 14.8)
	var hp := e.hp
	w._damage_enemy(e, 100.0, 0, Vector2.ZERO)
	assert_eq(e.hp, hp, "untouchable while she waits (19.8 s)")
	_arch_run(w, e, 0.3)
	assert_eq(e.turn, 0.0, "ASCENDANT at 20 s")
	w._damage_enemy(e, 100.0, 0, Vector2.ZERO)
	assert_near(e.hp, hp - 100.0, 0.01, "a hit lands again")
	_arch_run(w, e, 30.0 - Bosses.fight_secs(e))
	e.hp = e.maxhp * 0.34
	_arch_run(w, e, 1.0 / 60.0)
	assert_eq(int(e.enter_dir.y), 2, "at 34%, 30 s in: THE NINTH PAGE")
	assert_near(e.turn, 22.0, 0.05, "held 22 s, to 52 s into her fight (0.65 x 80)")
	# A party that is not ahead of her pace: the turns' own lengths.
	var late: Array = _arch_world(1, t)
	var w2: World = late[0]
	var e2: World.Enemy = late[1]
	_arch_run(w2, e2, 29.9)
	e2.hp = e2.maxhp * 0.74
	_arch_run(w2, e2, 1.0 / 60.0)
	assert_near(e2.turn, BossLich.ASCEND_TURN, 0.02, "at 74% 30 s in (past 20 s): THE ASCENSION's own 3 s")
	_arch_run(w2, e2, 30.0)
	e2.hp = e2.maxhp * 0.34
	_arch_run(w2, e2, 1.0 / 60.0)
	assert_eq(int(e2.enter_dir.y), 2)
	assert_near(e2.turn, BossLich.PAGE_TURN, 0.02, "at 34% 60 s in (past 52 s): THE NINTH PAGE's own 2.5 s")
	# A Lich that ascends at 15:00 (Bosses._make_final on a standing Lich) starts her clock then, not at its coming.
	var w3 := World.new([0], 3, t)
	w3.phase = World.PH_FIGHT
	var lich: World.Enemy = w3._spawn_boss(World.LICH, false)
	lich.t = 70.0
	Bosses._make_final(w3, lich)
	assert_near(Bosses.fight_secs(lich), 0.0, 0.0001, "her fight starts as she ascends")


## The pace rule's other end, THE LAST PAGE: arch_doom_secs (240) into her fight the Archlich turns a last time (her
## phase-change look: a turn, untouchable) and the party falls: every wizard is out, and World.step's end check loses
## the run as any loss. Till then World.snapshot's "boss_doom" counts the seconds down from arch_doom_secs; it is -1
## with no doom pending: no Archlich (a Lich that is not her), the doom off (0), the run decided.
func test_pace_rule_the_last_page_at_her_doom_the_party_falls() -> void:
	assert_near(Tuning.new().arch_doom_secs, 240.0, 0.0001, "her doom, 4:00 into her fight")
	var t := _no_pace()
	assert_true(t.set_value("arch_doom_secs", 240.0))
	var made: Array = _arch_world(2, t)
	var w: World = made[0]
	var e: World.Enemy = made[1]
	assert_near(float(w.snapshot()["boss_doom"]), 240.0 - Bosses.fight_secs(e), 0.0001, "the countdown from 4:00")
	assert_true(float(w.snapshot()["boss_doom"]) > 239.8)
	e.t = e.final_t + 238.0
	_arch_run(w, e, 1.5)
	assert_near(float(w.snapshot()["boss_doom"]), 0.5, 0.02, "half a second left at 239.5 s")
	for p: World.Player in w.players.values():
		assert_true(p.alive and p.lives > 0, "wizard %d stands before her doom" % p.slot)
	assert_eq(int(e.enter_dir.y), 0)
	_arch_run(w, e, 0.6)
	assert_eq(int(e.enter_dir.y), BossLich.LAST_PAGE, "THE LAST PAGE at 240 s")
	assert_true(e.turn > 0.0, "she turns a last time")
	for p: World.Player in w.players.values():
		assert_true(not p.alive and not p.down and p.lives == 0, "wizard %d is out" % p.slot)
		assert_eq(int(w.record.stat(p.slot, "deaths")), 1, "booked as her fall")
	assert_eq(w.phase, World.PH_FIGHT)
	w.step(1.0 / 60.0, {})
	assert_eq(w.phase, World.PH_GAMEOVER, "the run is lost")
	assert_false(w.won)
	assert_near(float(w.snapshot()["boss_doom"]), -1.0, 0.0001, "no doom pending once the run is decided")
	# A solo wizard with lives to spare falls too.
	var solo: Array = _arch_world(1, t)
	var ws: World = solo[0]
	var es: World.Enemy = solo[1]
	ws.players[0].lives = 3
	es.t = es.final_t + 240.0
	_arch_run(ws, es, 1.0 / 60.0)
	assert_true(not ws.players[0].alive and ws.players[0].lives == 0, "out, her lives left or not")
	ws.step(1.0 / 60.0, {})
	assert_eq(ws.phase, World.PH_GAMEOVER)
	# No doom: with it off, for a Lich that is not the Archlich, with no boss.
	var off: Array = _arch_world(1)
	var wo: World = off[0]
	var eo: World.Enemy = off[1]
	assert_near(float(wo.snapshot()["boss_doom"]), -1.0, 0.0001, "the doom off: none pending")
	eo.t = eo.final_t + 300.0
	_arch_run(wo, eo, 0.1)
	assert_true(wo.players[0].alive, "the doom off: she stands at 300 s")
	var w2 := World.new([0], 3, t)
	w2.phase = World.PH_FIGHT
	assert_near(float(w2.snapshot()["boss_doom"]), -1.0, 0.0001, "no boss, no doom")
	var lich: World.Enemy = w2._spawn_boss(World.LICH, false)
	lich.t = 300.0
	assert_near(float(w2.snapshot()["boss_doom"]), -1.0, 0.0001, "a Lich that is not the Archlich has none")
