extends TestCase
## DIES IRAE (`e_dies`, CHAIN LIGHTNING's second road), WHIRLWIND's full circle (`e_cleave`), THE TOWER's refill (`nova`)
## and JUDGEMENT's blast (`life`): jumps that keep their damage and slay the weak (WorldCastChain), a sweep that strikes
## every foe in its reach, a charge that comes back (WorldPlayers._tower), a rise with a free blast
## (WorldPlayers._judgement), their credits, their words and a run's determinism. Every number is read from the data.

const DT := 1.0 / 60.0
const STORM := World.SP_STORM
const CLEAVE := World.SP_CLEAVE
const DIES := 2
const WHIRL := 1


func _world(n: int = 1) -> World:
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


func _foe(w: World, at: Vector2, hp: float) -> World.Enemy:
	var e: World.Enemy = w.spawn_enemy(World.ORC, 0, at)
	e.entering = false
	e.hp = hp
	e.maxhp = hp
	return e


## `n` tough foes in a line to the right of `p`, `gap` px apart, the first `gap` px past her staff.
func _line(w: World, p: World.Player, n: int, gap: float) -> Array:
	var out: Array = []
	for i: int in range(n):
		out.append(_foe(w, p.pos + Vector2(WorldCasting.STAFF_REACH + gap * (i + 1), -7), 100000.0))
	w._build_grid()
	return out


func _codes(evs: Array, code: int) -> Array:
	return evs.filter(func(ev: Array) -> bool: return int(ev[0]) == code)


func _step(w: World, p: World.Player, n: int) -> void:
	for i: int in range(n):
		WorldPlayers._update_player(w, p, DT, PackedFloat32Array())


# ----------------------------------------------------------------------------------------------------- DIES IRAE --

func test_dies_irae_is_built_and_its_jumps_keep_their_damage() -> void:
	assert_false(Upgrades.UNBUILT.has(Upgrades.E_DIES))
	assert_near(Spells.evo_value(STORM, "falloff", DIES, 0.0), 1.0, 0.000001)
	var n := Spells.count(STORM, 0, DIES)
	var w := _world()
	var p: World.Player = w.players[0]
	var foes := _line(w, p, n, 30.0)
	WorldCasting._cast(w, p, STORM, 0, DIES, Vector2.RIGHT)
	var dmg := Spells.damage(STORM, 0, DIES)
	for i: int in range(n):
		var e: World.Enemy = foes[i]
		assert_near(e.maxhp - e.hp, dmg, 0.0001, "jump %d keeps its damage" % i)
	# The plain chain still weakens.
	w = _world()
	p = w.players[0]
	foes = _line(w, p, 3, 30.0)
	WorldCasting._cast(w, p, STORM, Spells.MAX_LEVEL, 0, Vector2.RIGHT)
	var first: float = foes[0].maxhp - foes[0].hp
	var last: float = foes[2].maxhp - foes[2].hp
	assert_near(last, first * Spells.CHAIN_FALLOFF * Spells.CHAIN_FALLOFF, 0.0001, "an unevolved chain weakens")


func test_a_plain_foe_a_jump_leaves_under_a_fifth_dies_and_is_credited_what_it_had_left() -> void:
	var slay := Spells.evo_value(STORM, "slay", DIES, 0.0)
	assert_near(slay, 0.2, 0.000001)
	var dmg := Spells.damage(STORM, 0, DIES)
	var w := _world()
	var p: World.Player = w.players[0]
	var foes := _line(w, p, 3, 30.0)
	var weak: World.Enemy = foes[1]
	weak.maxhp = 10.0
	weak.hp = dmg + 1.0 # the hit leaves 1 of 10: under a fifth
	WorldCasting._cast(w, p, STORM, 0, DIES, Vector2.RIGHT)
	assert_true(weak.dead, "slain")
	assert_eq(w.record.used_by(0, "e_dies"), 1, "credited at the slay")
	assert_eq(_codes(w.take_events(), World.EV_SLAY).size(), 1)
	var credit: float = float((w.record.slot_source_damage[0] as Dictionary).get(STORM, 0.0))
	assert_near(credit, dmg * 2.0 + dmg + 1.0, 0.001, "the hits and the health the slay took, nothing more")


func test_a_foe_left_over_a_fifth_lives_and_an_elite_or_a_boss_never_dies() -> void:
	var dmg := Spells.damage(STORM, 0, DIES)
	var w := _world()
	var p: World.Player = w.players[0]
	var foes := _line(w, p, 4, 30.0)
	for e: World.Enemy in foes:
		e.maxhp = 10.0
		e.hp = dmg + 1.0
	var over: World.Enemy = foes[0]
	over.hp = dmg + 3.0 # 3 of 10 left: over a fifth
	var elite: World.Enemy = foes[1]
	elite.elite = true
	var boss: World.Enemy = foes[2]
	boss.flags |= Bestiary.F_BOSS
	var last: World.Enemy = foes[3]
	last.final = true
	WorldCasting._cast(w, p, STORM, 0, DIES, Vector2.RIGHT)
	for e: World.Enemy in foes:
		assert_false(e.dead, "a foe that must not be slain was")
	assert_near(over.hp, 3.0, 0.0001)
	assert_near(elite.hp, 1.0, 0.0001)
	assert_eq(w.record.used("e_dies"), 0)
	# Without DIES IRAE a weak foe is not slain either.
	w = _world()
	p = w.players[0]
	foes = _line(w, p, 1, 30.0)
	foes[0].maxhp = 100.0
	foes[0].hp = Spells.damage(STORM, Spells.MAX_LEVEL, 0) + 1.0
	WorldCasting._cast(w, p, STORM, Spells.MAX_LEVEL, 0, Vector2.RIGHT)
	assert_false(foes[0].dead, "a plain chain slays nothing")


func test_the_zap_event_carries_the_evolution_so_the_arena_draws_dies_irae() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	_line(w, p, 2, 30.0)
	WorldCasting._cast(w, p, STORM, 0, DIES, Vector2.RIGHT)
	var zaps := _codes(w.take_events(), World.EV_ZAP)
	assert_eq(zaps.size(), 1)
	assert_eq(int(zaps[0][4]) / World.ZAP_EVO, DIES)
	assert_eq(int(zaps[0][4]) % World.ZAP_EVO, 0, "the slot, and none of THE STAR's jumps")


## THE STAR's jumps (World.ZAP_STAR each) and the evolution (World.ZAP_EVO) share EV_ZAP's b: each reads back as itself,
## on DIES IRAE and on a plain chain (an evolution's bits under ZAP_EVO would read as her jumps, and her jumps as one).
func test_the_zap_event_keeps_the_evolution_apart_from_the_star_s_jumps() -> void:
	for evo: int in [0, DIES]:
		var w := _world()
		var p: World.Player = w.players[0]
		p.upgrades[Upgrades.STAR] = 2
		var added := WorldCasting._missiles(p)
		assert_true(added > 0, "THE STAR adds jumps")
		_line(w, p, Spells.count(STORM, 1, evo) + added + 2, 20.0)
		WorldCasting._cast(w, p, STORM, 1, evo, Vector2.RIGHT)
		var zaps := _codes(w.take_events(), World.EV_ZAP)
		assert_eq(zaps.size(), 1)
		var b := int(zaps[0][4])
		assert_eq(b / World.ZAP_EVO, evo, "the evolution id (evo %d)" % evo)
		assert_eq((b % World.ZAP_EVO) / World.ZAP_STAR, added, "THE STAR's jumps at the end (evo %d)" % evo)
		assert_eq(b & World.SHOT_SLOT_MASK, p.slot, "the slot (evo %d)" % evo)


## A bare arena for the zap's look (built as test_card_looks builds one).
func _zap_arena() -> Arena:
	var a := Arena.new()
	a.fx = Fx.new()
	a.fx.calm = true
	return a


func _free_zap_arena(a: Arena) -> void:
	a.fx.free()
	a.root.free()
	a.free()
	# The events played their sounds on the Sfx pool: stop them (a playback alive at exit is a leak warning).
	for pl: AudioStreamPlayer in Sfx._players:
		pl.stop()


## The arena reads EV_ZAP's b back into its parts: DIES IRAE draws its bold gold chain and a plain chain its storm
## bolt, and either draws THE STAR's jumps at its end in her gold on top.
func test_the_arena_draws_dies_irae_and_the_star_s_jumps_from_one_zap() -> void:
	var pts := PackedVector2Array([Vector2(100, 100), Vector2(130, 100), Vector2(160, 100), Vector2(190, 100)])
	for evo: int in [0, DIES]:
		for stars: int in [0, 2]:
			var a := _zap_arena()
			ArenaEvents._handle_events(a, [[World.EV_ZAP, 100.0, 100.0, pts, 1 + World.ZAP_STAR * stars + World.ZAP_EVO * evo]])
			var what := "evo %d, %d of her jumps" % [evo, stars]
			assert_eq(a.fx.bolts.size(), 2 if stars > 0 else 1, what)
			assert_eq(bool(a.fx.bolts[0][5]), evo == DIES, "DIES IRAE's chain is bold, a plain one is not: " + what)
			if stars > 0:
				var hers: Array = a.fx.bolts[1]
				assert_eq(hers[3], ArenaDrawFx.STAR_GOLD, "her jumps in her gold: " + what)
				assert_eq((hers[4] as PackedVector2Array).size(), stars + 1, "over her jumps at its end: " + what)
			_free_zap_arena(a)


# ------------------------------------------------------------------------------------------------------ WHIRLWIND --

## Its damage is the content list's (§ 2): 10.2 every 0.7 s since the spread job of stage 5 (it was 24 every 0.55 s).
func test_whirlwind_strikes_every_foe_in_its_reach_at_its_damage() -> void:
	var row := Spells.evo_row(CLEAVE, WHIRL)
	assert_near(float(row["dmg"]), 10.2, 0.000001)
	assert_near(float(row["cd"]), 0.7, 0.000001)
	assert_false(row.has("most"), "the cap is gone")
	var w := _world()
	var p: World.Player = w.players[0]
	var reach: float = Spells.level_value(CLEAVE, "r", Spells.MAX_LEVEL, WHIRL)
	var foes: Array = []
	for i: int in range(10): # ten foes all round her, well inside its reach
		var f := _foe(w, p.pos + Vector2(0, -4) + Vector2.from_angle(i * TAU / 10.0) * reach * 0.6, 100000.0)
		foes.append(f)
	var far := _foe(w, p.pos + Vector2(reach + 40.0, 0), 100000.0)
	w._build_grid()
	WorldCasting._cast(w, p, CLEAVE, Spells.MAX_LEVEL, WHIRL, Vector2.RIGHT)
	for f: World.Enemy in foes:
		assert_near(f.maxhp - f.hp, 10.2, 0.0001, "every foe in reach takes 10.2")
	assert_near(far.hp, far.maxhp, 0.0001, "a foe out of reach is spared")


# ------------------------------------------------------------------------------------------------------ THE TOWER --

func test_the_tower_gives_a_charge_back_after_its_seconds_at_each_level() -> void:
	var vals: Array = Upgrades.CATALOG[Upgrades.NOVA][Upgrades.C_VALUES]
	assert_eq(vals, [75.0, 60.0, 45.0])
	for lv: int in range(1, vals.size() + 1):
		var w := _world()
		var p: World.Player = w.players[0]
		p.upgrades[Upgrades.NOVA] = lv
		p.bombs = 0
		var steps := int(ceilf(float(vals[lv - 1]) / DT))
		_step(w, p, steps - 2)
		assert_eq(p.bombs, 0, "level %d: not yet" % lv)
		_step(w, p, 3)
		assert_eq(p.bombs, 1, "level %d: a charge" % lv)
		assert_eq(w.record.used_by(0, "nova"), 1)
		assert_near(p.tower_t, 0.0, 0.0001, "the clock starts again from its full time")
		var ev := _codes(w.take_events(), World.EV_TOWER)
		assert_eq(ev.size(), 1)
		assert_eq(int(ev[0][4]), 1, "the event says how many she holds")
		_step(w, p, steps - 2)
		assert_eq(p.bombs, 1, "level %d: the next is a full time away" % lv)


func test_the_tower_stops_at_the_cap_and_waits_from_zero() -> void:
	var cap := int(Tuning.new().tower_cap)
	assert_eq(cap, 3)
	var w := _world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.NOVA] = 3
	p.bombs = cap - 1
	_step(w, p, int(ceilf(45.0 / DT)) + 2)
	assert_eq(p.bombs, cap)
	_step(w, p, int(ceilf(200.0 / DT)))
	assert_eq(p.bombs, cap, "no charge past the cap")
	assert_near(p.tower_t, 0.0, 0.0001, "the clock waits at zero while she is full")
	p.bombs = cap + 1 # swords and picks may hold more: nothing comes back
	_step(w, p, int(ceilf(100.0 / DT)))
	assert_eq(p.bombs, cap + 1)
	# She spends one: the full time starts then.
	p.bombs = cap - 1
	_step(w, p, int(ceilf(40.0 / DT)))
	assert_eq(p.bombs, cap - 1)


func test_the_tower_holds_while_she_is_down_and_without_the_card_nothing_returns() -> void:
	var w := _world(2)
	var p: World.Player = w.players[1]
	p.upgrades[Upgrades.NOVA] = 1
	p.bombs = 0
	p.lives = 1 # with one life only a ritual raises her
	_step(w, p, int(ceilf(30.0 / DT)))
	var t := p.tower_t
	assert_true(t > 25.0)
	WorldPlayers._fall(w, p)
	p.down_left = -1.0
	_step(w, p, int(ceilf(100.0 / DT)))
	assert_near(p.tower_t, t, 0.0001, "the clock holds while she is down")
	assert_eq(p.bombs, 0)
	WorldPlayers._stand(w, p)
	_step(w, p, int(ceilf(50.0 / DT)))
	assert_eq(p.bombs, 1, "30 s kept and the rest after she stands: 75 s in all")
	# Without the card nothing comes back, whatever the time.
	var bare := _world()
	var q: World.Player = bare.players[0]
	q.bombs = 0
	_step(bare, q, int(ceilf(100.0 / DT)))
	assert_eq(q.bombs, 0)


func test_the_tower_does_not_credit_a_pick_only_its_charges() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	WorldGrants.give(w, p, Upgrades.NOVA)
	assert_eq(w.record.used("nova"), 0, "the pick is not a use")
	WorldLevels._pick(w, p, Upgrades.LIFE)
	assert_eq(w.record.used("life"), 0)


# ------------------------------------------------------------------------------------------------------ JUDGEMENT --

func _near_foes(w: World, p: World.Player) -> Array:
	var out: Array = []
	for i: int in range(4):
		out.append(_foe(w, p.pos + Vector2.from_angle(i * TAU / 4.0) * 40.0, 100000.0))
	w._build_grid()
	return out


func test_judgement_rises_with_a_free_blast_for_each_life_it_spends() -> void:
	# A solo wizard falls and respawns.
	var w := _world()
	var p: World.Player = w.players[0]
	p.upgrades[Upgrades.LIFE] = 1
	p.lives = 2
	var foes := _near_foes(w, p)
	var bombs := p.bombs
	p.alive = false
	p.hp = 0
	p.lives = 1
	p.respawn = 0.01
	_step(w, p, 2)
	assert_true(p.alive)
	assert_eq(p.bombs, maxi(bombs, 2), "the blast costs no charge")
	assert_eq(_codes(w.take_events(), World.EV_NOVA).size(), 1)
	assert_eq(w.record.used_by(0, "life"), 1)
	for e: World.Enemy in foes:
		assert_near(e.maxhp - e.hp, 14.0, 0.0001, "the nova's blast")
	var src: float = float((w.record.slot_source_damage[0] as Dictionary).get(Results.SRC_NOVA, 0.0))
	assert_near(src, 14.0 * foes.size(), 0.01, "credited to the nova")
	# A party's wizard gets up by herself for a life; a ritual rise spends none and blasts nothing.
	w = _world(2)
	p = w.players[1]
	(w.players[0] as World.Player).pos = p.pos # she gets up beside the standing wizard
	p.upgrades[Upgrades.LIFE] = 2
	foes = _near_foes(w, p)
	WorldPlayers._fall(w, p)
	WorldPlayers._rise(w, p, 0)
	assert_eq(_codes(w.take_events(), World.EV_JUDGE).size(), 0, "a ritual rise is no judgement")
	assert_eq(w.record.used("life"), 0)
	WorldPlayers._fall(w, p)
	WorldPlayers._get_up(w, p)
	assert_eq(_codes(w.take_events(), World.EV_JUDGE).size(), 1)
	assert_eq(w.record.used_by(1, "life"), 1)
	for e: World.Enemy in foes:
		assert_near(e.maxhp - e.hp, 14.0, 0.0001)


func test_a_rise_without_the_card_has_no_blast() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	var foes := _near_foes(w, p)
	p.alive = false
	p.lives = 1
	p.respawn = 0.01
	_step(w, p, 2)
	assert_true(p.alive)
	assert_eq(_codes(w.take_events(), World.EV_NOVA).size(), 0)
	for e: World.Enemy in foes:
		assert_near(e.hp, e.maxhp, 0.0001)
	assert_eq(w.record.used("life"), 0)


func test_seal_viii_bans_judgement() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	assert_false(bool(Seals.values(Seals.MAX).judgement), "the last seal bans it")
	assert_true(Upgrades.available(p.upgrades, Upgrades.LIFE, w.slot_cap(), p.banned), "offered without the seal")
	w.apply_seal(Seals.MAX)
	assert_true(p.banned.has(Upgrades.LIFE))
	assert_false(Upgrades.available(p.upgrades, Upgrades.LIFE, w.slot_cap(), p.banned))


# ------------------------------------------------------------------------------------------------ words and bots --

func test_the_words_and_the_rows() -> void:
	assert_eq(Upgrades.description(Upgrades.NOVA), "NOVAS REFILL")
	assert_eq(Upgrades.description(Upgrades.LIFE), "+1 LIFE, BLAST")
	assert_true(Upgrades.description(Upgrades.LIFE).length() <= 14)
	assert_eq(Upgrades.description(Upgrades.E_DIES), "SLAYS THE WEAK")
	assert_true(SmashBot.PICK_PRIORITY.has(Upgrades.E_DIES))
	assert_true(SmashBot.PICK_PRIORITY.find(Upgrades.E_DIES) > SmashBot.PICK_PRIORITY.find(Upgrades.E_STORM), "TEMPEST first")
	assert_true(float(SmashBot.PASSIVE_TASTE["nova"]) > 14.0, "THE TOWER is worth more than a one-off")


## A bot that holds THE TOWER spends a charge a heart sooner, and one at the cap spends it whatever her hearts.
func test_a_bot_with_the_tower_spends_a_charge_sooner() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	var bot := SmashBot.new(1)
	bot._nova_forget = 0.0
	bot._nova_hp = 2
	bot._max_hp = 5
	bot._bombs = 2
	bot._hp = 3
	bot._tower = false
	assert_false(bot._decide_nova(SmashBot.CORNERED + 1.0), "three hearts: she keeps it")
	bot._panic = false
	bot._tower = true
	assert_true(bot._decide_nova(SmashBot.CORNERED + 1.0), "with the tower she spends it a heart sooner")
	assert_true(p != null)


# ------------------------------------------------------------------------------------------------- determinism --

func _run_hash(seed_n: int) -> int:
	var w := World.new([0, 1], seed_n, Tuning.new())
	w.phase = World.PH_FIGHT
	for i: int in range(2):
		var p: World.Player = w.players[i]
		for idx: int in [Upgrades.W_STORM, Upgrades.E_DIES, Upgrades.NOVA, Upgrades.LIFE]:
			WorldGrants.give(w, p, idx)
		p.bombs = 0
	for i: int in range(600):
		w.step(DT, {})
	return w.state_hash()


func test_two_runs_of_one_seed_give_one_hash() -> void:
	assert_eq(_run_hash(5), _run_hash(5))
