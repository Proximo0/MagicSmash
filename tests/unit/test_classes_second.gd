extends TestCase
## Class level 5 (docs/content_list.md § 47): each hero's skill gains a second effect at Classes.SECOND_LEVEL. Class
## level 4 plays exactly as before, 5 adds the effect: NOVA slows the foes it leaves standing, a PROVOKE leaves its foes
## taking a quarter more from every wizard, VOLLEY's arrows pierce, SANCTUARY raises the fallen anywhere, AEGIS bursts
## like a nova when it ends (WorldPlayers, WorldEnemies._taken_mul); the second-effect event and its credit; what the
## bots learn (SmashBot); the results screen's level-up lines and the hero sheet's words.

const DT := 1.0 / 60.0


## A world held in its intro (no horde comes) with wizards at fixed spots: `classes` per slot applied as HUMAN heroes
## of class level `levels` (one level for all, or one per slot; -1: no hero).
func _world(classes: Array, levels: Variant, seed_value: int = 5) -> World:
	var slots: Array = []
	for i: int in range(classes.size()):
		slots.append(i)
	var w := World.new(slots, seed_value, Tuning.new())
	w.phase_t = 1e6
	for i: int in range(classes.size()):
		if int(classes[i]) >= 0:
			var h := Hero.make(Races.HUMAN, int(classes[i]))
			h.level = int(levels[i]) if levels is Array else int(levels)
			w.apply_hero(w.players[i], h.to_dict())
		w.players[i].invuln = 0.0
		w.players[i].pos = Vector2(200 + 120 * i, 240)
	return w


## A foe that holds still where it is put, `hp` tough.
func _foe(w: World, at: Vector2, hp: float = 100.0, type: int = World.GOBLIN) -> World.Enemy:
	var e := w.spawn_enemy(type, 0, at)
	e.entering = false
	e.hp = hp
	e.maxhp = hp
	return e


func _codes(evs: Array, code: int) -> Array:
	return evs.filter(func(ev: Array) -> bool: return int(ev[0]) == code)


func _status(w: World, e: World.Enemy) -> int:
	var en: PackedFloat32Array = w.snapshot()["e"]
	for i: int in range(0, en.size(), World.ENEMY_FLOATS):
		if int(en[i + World.E_ID]) == e.id:
			return int(en[i + World.E_STATUS])
	return -1


func test_the_second_level_and_the_rows() -> void:
	assert_eq(Classes.SECOND_LEVEL, 5)
	assert_false(Classes.has_second(Classes.SECOND_LEVEL - 1))
	assert_true(Classes.has_second(Classes.SECOND_LEVEL))
	assert_false(Classes.has_second(0), "a wizard with no hero")
	var keys := {}
	for s: int in range(Classes.skill_count()):
		assert_true((Classes.SKILLS[s] as Dictionary).get("second") is Dictionary, Classes.skill_key(s))
		var k := Classes.second_key(s)
		assert_false(keys.has(k))
		keys[k] = true
		for idx: int in range(Upgrades.count()):
			assert_true(Upgrades.key(idx) != k, "a coverage key no catalog row holds: " + k)
		assert_eq(Classes.second_name(s), Classes.skill_name(s) + " II")
	assert_near(Classes.second_value(Classes.SK_NOVA, "slow"), 3.0)
	assert_near(Classes.second_value(Classes.SK_PROVOKE, "taken"), 0.25)
	assert_eq(int(Classes.second_value(Classes.SK_VOLLEY, "pierce")), Spells.PIERCE_ALL)
	assert_true(Classes.second_value(Classes.SK_SANCTUARY, "radius") > G.ARENA.size.length(), "anywhere in the arena")


func test_nova_two_slows_the_foes_it_leaves_standing() -> void:
	for lv: int in [4, 5]:
		var w := _world([Classes.MAGE, Classes.MAGE], lv)
		var mage: World.Player = w.players[0]
		var tough := _foe(w, mage.pos + Vector2(40, 0))
		var weak := _foe(w, mage.pos + Vector2(-40, 0), 1.0)
		var far := _foe(w, mage.pos + Vector2(0, 160))
		w.take_events()
		WorldPlayers._skill(w, mage)
		var evs := w.take_events()
		var novas := _codes(evs, World.EV_NOVA)
		assert_eq(novas.size(), 1)
		assert_true(weak.dead)
		assert_false(tough.dead)
		assert_near(far.slow, 0.0, 0.0001, "out of the blast")
		var seconds := _codes(evs, World.EV_SECOND)
		if lv == 4:
			assert_near(tough.slow, 0.0, 0.0001, "class level 4: the nova as ever")
			assert_eq(int(novas[0][4]), WorldPlayers.NOVA_PLAIN)
			assert_true(seconds.is_empty())
			assert_eq(w.record.used(Classes.second_key(Classes.SK_NOVA)), 0)
		else:
			assert_near(tough.slow, Classes.second_value(Classes.SK_NOVA, "slow"), 0.0001, "slowed for 3 s")
			assert_eq(int(novas[0][4]), WorldPlayers.NOVA_FROST)
			assert_eq(seconds.size(), 1)
			assert_eq(int(seconds[0][3]), 0)
			assert_eq(int(seconds[0][4]), Classes.SK_NOVA + WorldPlayers.SECOND_FIRST, "the first this run")
			assert_eq(w.record.used_by(0, Classes.second_key(Classes.SK_NOVA)), 1)
			WorldPlayers._skill(w, mage)
			seconds = _codes(w.take_events(), World.EV_SECOND)
			assert_eq(int(seconds[0][4]), Classes.SK_NOVA, "the second nova is not the first")
			assert_eq(w.record.used(Classes.second_key(Classes.SK_NOVA)), 2)


## The slow is the game's own (FROST FAN's): a slowed foe walks at its share of the speed.
func test_a_foe_nova_two_slowed_walks_slower() -> void:
	var w := _world([Classes.MAGE, Classes.MAGE], 5)
	var mage: World.Player = w.players[0]
	var hit := _foe(w, mage.pos + Vector2(60, 0))
	var free := _foe(w, mage.pos + Vector2(0, 300))
	WorldPlayers._skill(w, mage)
	assert_true(hit.slow > 0.0)
	hit.knock = Vector2.ZERO
	w._build_grid()
	WorldEnemies._sep_fill(w)
	for i: int in range(30):
		WorldEnemies._update_enemy(w, hit, DT)
		WorldEnemies._update_enemy(w, free, DT)
	assert_true(hit.vel.length() < free.vel.length() * 0.6, "slowed: %.1f against %.1f" % [hit.vel.length(), free.vel.length()])


## A paladin's burst is a nova's blast, but NOVA II is the mage's: it slows nothing.
func test_only_the_mage_nova_slows() -> void:
	var w := _world([Classes.PALADIN, Classes.MAGE], 5)
	var pal: World.Player = w.players[0]
	var e := _foe(w, pal.pos + Vector2(40, 0))
	WorldPlayers._blast(w, pal, true)
	assert_true(e.hp < e.maxhp)
	assert_near(e.slow, 0.0)


func test_provoke_two_makes_its_foes_take_a_quarter_more() -> void:
	for lv: int in [4, 5]:
		var w := _world([Classes.KNIGHT, Classes.MAGE], lv)
		var knight: World.Player = w.players[0]
		var mage: World.Player = w.players[1]
		var e := _foe(w, knight.pos + Vector2(30, 0), 1000.0)
		w.take_events()
		WorldPlayers._skill(w, knight)
		assert_eq(e.taunt, knight)
		var evs := w.take_events()
		var want := 1.0 + (Classes.second_value(Classes.SK_PROVOKE, "taken") if lv >= 5 else 0.0)
		for who: World.Player in [mage, knight]:
			var hp := e.hp
			WorldEnemies._damage_enemy(w, e, 10.0, who.slot, Vector2.ZERO)
			assert_near(hp - e.hp, 10.0 * WorldEnemies._dealt_mul(w, who) * want, 0.001, "class level %d, slot %d" % [lv, who.slot])
		var hp_n := e.hp
		WorldEnemies._damage_enemy(w, e, 10.0, -1, Vector2.ZERO)
		assert_near(hp_n - e.hp, 10.0, 0.001, "a hit no wizard made takes nothing more")
		var st := _status(w, e)
		assert_true(st & World.STATUS_TAUNT != 0, "the provoked foe's mark")
		assert_eq(st & World.STATUS_EXPOSED != 0, lv >= 5, "the mark that reads: this one takes more")
		assert_eq(_codes(evs, World.EV_SECOND).size(), 1 if lv >= 5 else 0)
		assert_eq(w.record.used(Classes.second_key(Classes.SK_PROVOKE)), 1 if lv >= 5 else 0)
		e.taunt_t = 0.0
		var hp_after := e.hp
		WorldEnemies._damage_enemy(w, e, 10.0, mage.slot, Vector2.ZERO)
		assert_near(hp_after - e.hp, 10.0 * WorldEnemies._dealt_mul(w, mage), 0.001, "the provoke over: as ever")
		assert_eq(_status(w, e) & (World.STATUS_TAUNT | World.STATUS_EXPOSED), 0)


## While its knight is down the provoke holds nobody, so it exposes nobody; a provoke that catches no foe is no second
## effect.
func test_provoke_two_ends_with_its_knight() -> void:
	var w := _world([Classes.KNIGHT, Classes.MAGE], 5)
	var knight: World.Player = w.players[0]
	var mage: World.Player = w.players[1]
	w.take_events()
	WorldPlayers._skill(w, knight)
	assert_true(_codes(w.take_events(), World.EV_SECOND).is_empty(), "nobody provoked")
	var e := _foe(w, knight.pos + Vector2(30, 0), 1000.0)
	WorldPlayers._skill(w, knight)
	WorldPlayers._fall(w, knight)
	var hp := e.hp
	WorldEnemies._damage_enemy(w, e, 10.0, mage.slot, Vector2.ZERO)
	assert_near(hp - e.hp, 10.0 * WorldEnemies._dealt_mul(w, mage), 0.001)
	assert_eq(_status(w, e) & World.STATUS_EXPOSED, 0)


func test_volley_two_arrows_pierce() -> void:
	for lv: int in [4, 5]:
		var w := _world([Classes.ARCHER, Classes.MAGE], lv)
		var archer: World.Player = w.players[0]
		archer.moving = true
		archer.vel = Vector2(100, 0)
		w.take_events()
		WorldPlayers._skill(w, archer)
		var evs := w.take_events()
		assert_eq(w.shots.size(), int(Classes.skill_value(Classes.SK_VOLLEY, "arrows")))
		for s: World.Shot in w.shots:
			assert_eq(s.pierce, Spells.PIERCE_ALL if lv >= 5 else 0)
			assert_eq(s.volley, lv >= 5)
			assert_eq(WorldCastBolts._owner_column(s) & World.SHOT_VOLLEY != 0, lv >= 5)
		assert_eq(_codes(evs, World.EV_SECOND).size(), 1 if lv >= 5 else 0)
		assert_eq(w.record.used(Classes.second_key(Classes.SK_VOLLEY)), 1 if lv >= 5 else 0)
		# One arrow, two foes on its line: it passes through the first at level 5, each hit once.
		var s: World.Shot = w.shots[0]
		w.shots.clear()
		w.shots.append(s)
		var dn := s.vel.normalized()
		var a := _foe(w, s.pos + dn * 14.0 + Vector2(0, 4.0))
		var b := _foe(w, s.pos + dn * 44.0 + Vector2(0, 4.0))
		for i: int in range(20):
			w._build_grid()
			WorldCastBolts._update_shots(w, DT)
		var one := s.dmg * WorldEnemies._dealt_mul(w, archer)
		assert_near(a.maxhp - a.hp, one, 0.001, "the first foe, hit once")
		if lv >= 5:
			assert_near(b.maxhp - b.hp, one, 0.001, "pierced: the second foe, hit once too")
			assert_false(s.dead)
		else:
			assert_near(b.maxhp - b.hp, 0.0, 0.001, "class level 4: the arrow stops at the first")
			assert_true(s.dead)


func test_sanctuary_two_raises_the_fallen_anywhere() -> void:
	for lv: int in [4, 5]:
		var w := _world([Classes.PRIEST, Classes.MAGE, Classes.MAGE], lv)
		var priest: World.Player = w.players[0]
		var near: World.Player = w.players[1]
		var far: World.Player = w.players[2]
		near.pos = priest.pos + Vector2(40, 0)
		far.pos = priest.pos + Vector2(300, 100)
		WorldPlayers._fall(w, near)
		WorldPlayers._fall(w, far)
		w.take_events()
		WorldPlayers._skill(w, priest)
		var evs := w.take_events()
		assert_true(near.alive, "within its 80 px: risen at every level")
		assert_eq(far.alive, lv >= 5, "class level %d" % lv)
		var seconds := _codes(evs, World.EV_SECOND)
		assert_eq(seconds.size(), 1 if lv >= 5 else 0)
		if lv >= 5:
			assert_near(float(seconds[0][1]), far.pos.x, 0.01, "the light reaches her where she lies")
			assert_eq(int(seconds[0][4]), Classes.SK_SANCTUARY + WorldPlayers.SECOND_FIRST)
			assert_eq(w.record.used(Classes.second_key(Classes.SK_SANCTUARY)), 1)
			assert_eq(int(w.record.stat(0, "revives")), 2)


## Only a fallen past the first radius is the second effect's: a level 5 priest raising one near her is SANCTUARY as ever.
func test_sanctuary_two_credits_only_the_far_fallen() -> void:
	var w := _world([Classes.PRIEST, Classes.MAGE], 5)
	w.players[1].pos = w.players[0].pos + Vector2(30, 0)
	WorldPlayers._fall(w, w.players[1])
	w.take_events()
	WorldPlayers._skill(w, w.players[0])
	assert_true(w.players[1].alive)
	assert_true(_codes(w.take_events(), World.EV_SECOND).is_empty())
	assert_eq(w.record.used(Classes.second_key(Classes.SK_SANCTUARY)), 0)


func test_aegis_two_bursts_like_a_nova_when_it_ends() -> void:
	var safe := Classes.skill_value(Classes.SK_AEGIS, "safe")
	var idle := PackedFloat32Array([0, 0, 0, 0, 0, 0])
	for lv: int in [4, 5]:
		var w := _world([Classes.PALADIN, Classes.MAGE], lv)
		var pal: World.Player = w.players[0]
		var e := _foe(w, pal.pos + Vector2(50, 0))
		var out := _foe(w, pal.pos + Vector2(0, 170))
		w.take_events()
		WorldPlayers._skill(w, pal)
		assert_near(pal.aegis_t, safe if lv >= 5 else 0.0)
		# Her own updates run the shield's clock (the foes and her shots stand still: only the burst can hurt them).
		var evs: Array = []
		for i: int in range(roundi((safe - 0.1) / DT)):
			WorldPlayers._update_player(w, pal, DT, idle)
			evs.append_array(w.take_events())
		assert_true(_codes(evs, World.EV_NOVA).is_empty(), "nothing while the shield holds")
		for i: int in range(roundi(0.5 / DT)):
			WorldPlayers._update_player(w, pal, DT, idle)
			evs.append_array(w.take_events())
		var novas := _codes(evs, World.EV_NOVA)
		if lv == 4:
			assert_true(novas.is_empty(), "class level 4: AEGIS as ever")
			assert_near(e.hp, e.maxhp)
			continue
		assert_eq(novas.size(), 1, "one burst as the shield ends")
		assert_eq(int(novas[0][4]), WorldPlayers.NOVA_AEGIS, "drawn in the shield's colour")
		assert_true(e.hp < e.maxhp, "the nova's own blast")
		assert_true(e.knock.x > 0.0, "and its push, away from her")
		assert_near(out.hp, out.maxhp, 0.0001, "out of reach")
		assert_near(e.slow, 0.0, 0.0001, "a paladin's burst slows nothing")
		var seconds := _codes(evs, World.EV_SECOND)
		assert_eq(seconds.size(), 1)
		assert_eq(int(seconds[0][4]), Classes.SK_AEGIS + WorldPlayers.SECOND_FIRST)
		assert_eq(w.record.used(Classes.second_key(Classes.SK_AEGIS)), 1)
		assert_near(pal.aegis_t, 0.0)


## A paladin down when her shield would end bursts nothing (it is not hers to hold any more); nor does a run that is over.
func test_aegis_two_bursts_only_while_she_stands() -> void:
	var w := _world([Classes.PALADIN, Classes.MAGE], 5)
	var pal: World.Player = w.players[0]
	var e := _foe(w, pal.pos + Vector2(50, 0))
	WorldPlayers._skill(w, pal)
	WorldPlayers._fall(w, pal)
	w.take_events()
	for i: int in range(roundi((Classes.skill_value(Classes.SK_AEGIS, "safe") + 0.5) / DT)):
		WorldPlayers._aegis_tick(w, pal, DT)
	assert_true(_codes(w.take_events(), World.EV_NOVA).is_empty())
	assert_near(e.hp, e.maxhp)
	assert_near(pal.aegis_t, 0.0)


# ========================================================= THE LOOKS ===
## The Sfx pool's sounds while a look's arena stands: none (Sfx.play plays only what it holds), so a look plays no
## voice that could still be alive when the test process quits (a leak warning).
var _quiet_sounds := {}


## A bare arena for the second effects' looks (as test_cast_dies_tower builds one): seat 0 a hero at (200, 150).
func _look_arena(lv: int = Classes.SECOND_LEVEL) -> Arena:
	if not Sfx._streams.is_empty():
		_quiet_sounds = Sfx._streams
		Sfx._streams = {}
	var a := Arena.new()
	a.fx = Fx.new()
	a.fx.calm = true
	a.time = 10.0
	a.vp[0] = {"slot": 0, "pos": Vector2(200, 150), "alive": true, "down": false, "cls_level": lv, "invuln": 0.0}
	return a


func _free_look_arena(a: Arena) -> void:
	a.fx.free()
	a.root.free()
	a.free()
	if not _quiet_sounds.is_empty():
		Sfx._streams = _quiet_sounds
		_quiet_sounds = {}


func _words(a: Arena) -> Array:
	return a.fx.texts.map(func(t: Array) -> String: return String(t[1]))


## The first time a second effect acts its name rises in place of the cast's word, on its plate; a later cast says
## its word as ever, and so does a level 4 hero's.
func test_the_first_second_effect_s_name_takes_the_cast_word_s_place() -> void:
	var a := _look_arena()
	var sk := Classes.SK_PROVOKE
	ArenaEvents._handle_events(a, [[World.EV_SKILL, 200.0, 144.0, 0, sk],
		[World.EV_SECOND, 200.0, 150.0, 0, sk + WorldPlayers.SECOND_FIRST]])
	assert_true(_words(a).has(Classes.second_name(sk)), str(_words(a)))
	assert_false(_words(a).has(Classes.skill_name(sk) + "!"), "one cast raises one word: " + str(_words(a)))
	assert_eq((a.get_meta(ArenaDrawSkills.BANNERS_META) as Array).size(), 1, "its plate")
	a.fx.texts.clear()
	ArenaEvents._handle_events(a, [[World.EV_SKILL, 200.0, 144.0, 0, sk], [World.EV_SECOND, 200.0, 150.0, 0, sk]])
	assert_eq(_words(a), [Classes.skill_name(sk) + "!"], "a later cast says its word")
	_free_look_arena(a)
	a = _look_arena(4)
	ArenaEvents._handle_events(a, [[World.EV_SKILL, 200.0, 144.0, 0, sk]])
	assert_eq(_words(a), [Classes.skill_name(sk) + "!"], "level 4: as ever")
	_free_look_arena(a)


## The plate keeps clear of the words around it: its name lands with room for the plate under a word already up, and
## a word that rises later goes over the whole plate (diamonds and seat line too), never touching it.
func test_the_second_effect_s_plate_keeps_clear_of_other_words() -> void:
	var a := _look_arena()
	var sk := Classes.SK_NOVA
	var hero: Vector2 = a.vp[0].pos
	a.fx.text(hero + Vector2(0, -ArenaDrawSkills.SECOND_RISE + 9.0), "LEGENDARY!", Color.WHITE, 1.0)
	var before := Fx.word_rect(a.fx.texts[0][0], String(a.fx.texts[0][1]), 1)
	ArenaEvents._handle_events(a, [[World.EV_SECOND, hero.x, hero.y, 0, sk + WorldPlayers.SECOND_FIRST]])
	var row: Array = (a.get_meta(ArenaDrawSkills.BANNERS_META) as Array)[0]
	var plate := ArenaDrawSkills.banner_box(row[0])
	assert_false(plate.grow(Fx.TEXT_GAP).intersects(before), "the plate clears the word already up: %s %s" % [plate, before])
	ArenaDrawSkills.keep_banners_clear(a)
	a.fx.text(Vector2(plate.get_center().x, plate.end.y - 3.0), "THE TOWER!", Color.WHITE, 1.0)
	var after := Fx.word_rect(a.fx.texts.back()[0], "THE TOWER!", 1)
	assert_false(plate.grow(Fx.TEXT_GAP).intersects(after), "a later word clears the plate: %s %s" % [plate, after])
	_free_look_arena(a)


## A skill's own unhurt seconds keep the hero it covers steady (drawn, not blinking out) while they run.
func test_a_skill_s_unhurt_seconds_keep_its_hero_steady() -> void:
	var a := _look_arena()
	a.vp[1] = {"slot": 1, "pos": Vector2(230, 150), "alive": true}
	a.vp[2] = {"slot": 2, "pos": Vector2(400, 150), "alive": true}
	assert_false(ArenaDrawSkills.skill_steady(a, a.vp[0]), "no skill cast: a hit's blink is as ever")
	ArenaEvents._handle_events(a, [[World.EV_SKILL, 200.0, 144.0, 0, Classes.SK_PROVOKE]])
	a.time += Classes.skill_value(Classes.SK_PROVOKE, "safe") - 0.1
	assert_true(ArenaDrawSkills.skill_steady(a, a.vp[0]), "the knight stays drawn while PROVOKE keeps her unhurt")
	assert_false(ArenaDrawSkills.skill_steady(a, a.vp[1]), "PROVOKE covers only her")
	a.time += 0.2
	assert_false(ArenaDrawSkills.skill_steady(a, a.vp[0]), "after it, as ever")
	ArenaEvents._handle_events(a, [[World.EV_SKILL, 200.0, 144.0, 0, Classes.SK_AEGIS]])
	a.time += 1.0
	assert_true(ArenaDrawSkills.skill_steady(a, a.vp[1]), "AEGIS covers a hero in its radius")
	assert_false(ArenaDrawSkills.skill_steady(a, a.vp[2]), "and not one past it")
	_free_look_arena(a)


## AEGIS II's burst is a nova's in the shield's gold with no pale disc over the room, and it washes the screen less.
func test_aegis_two_s_burst_keeps_the_fight_in_view() -> void:
	var a := _look_arena()
	ArenaEvents._handle_events(a, [[World.EV_NOVA, 200.0, 144.0, 0, WorldPlayers.NOVA_AEGIS]])
	assert_true(a.screen_flash.a <= ArenaDrawSkills.AEGIS_WASH + 0.0001, "its wash: %.2f" % a.screen_flash.a)
	for f: Array in a.fx.flashes:
		assert_true(float(f[1]) <= ArenaDrawSkills.AEGIS_FLASH, "no flash over the room: %.0f px" % float(f[1]))
	var gold := false
	for r: Array in a.fx.rings:
		gold = gold or (r[5] as Color) == ArenaDrawSkills.AEGIS_GOLD
	assert_true(gold, "a ring in the shield's gold")
	_free_look_arena(a)
	a = _look_arena()
	ArenaEvents._handle_events(a, [[World.EV_NOVA, 200.0, 144.0, 0, WorldPlayers.NOVA_PLAIN]])
	assert_eq(a.screen_flash, ArenaDrawArcana.nova_wash(a, G.player_fx(0)), "a plain nova washes as ever")
	_free_look_arena(a)


## A hit by one of VOLLEY II's arrows is drawn as the arrow passing through: a slash along its flight; a hit on a foe
## whose guard PROVOKE II broke throws a crimson spark. A plain arrow's hit, or a plain foe's, has neither.
func test_a_pierce_and_a_broken_guard_show_at_their_hits() -> void:
	var a := _look_arena()
	a.vs = [[World.SP_ARCANE, Vector2(100, 100), Vector2(200, 0), 0, false, 0, false, false, false, true],
		[World.SP_ARCANE, Vector2(100, 200), Vector2(0, 200), 0, false, 0, false, false, false, false]]
	ArenaDrawSkills._hits_frame = -1
	ArenaDrawSkills.on_hit(a, Vector2(104, 100), 0)
	var streaks: Array = a.get_meta(ArenaDrawSkills.STREAKS_META, [])
	assert_eq(streaks.size(), 1, "the volley arrow's pierce")
	assert_true((streaks[0][1] as Vector2).is_equal_approx(Vector2.RIGHT), "along its flight")
	ArenaDrawSkills.on_hit(a, Vector2(100, 204), 0)
	assert_eq((a.get_meta(ArenaDrawSkills.STREAKS_META) as Array).size(), 1, "a plain arrow's hit is no pierce")
	a.ve = {7: {"pos": Vector2(300, 200), "status": World.STATUS_TAUNT | World.STATUS_EXPOSED},
		8: {"pos": Vector2(300, 260), "status": World.STATUS_TAUNT}}
	ArenaDrawSkills._hits_frame = -1
	var n := a.fx.parts.size()
	ArenaDrawSkills.on_hit(a, Vector2(300, 194), 1)
	assert_eq(a.fx.parts.size(), n + 4, "its crimson star")
	ArenaDrawSkills.on_hit(a, Vector2(300, 254), 1)
	assert_eq(a.fx.parts.size(), n + 4, "a level 4 provoke's foe takes no more, so no spark")
	_free_look_arena(a)


## SANCTUARY II's light runs to the fallen it raises across the room: a beam that knows both of them (so its ends
## follow them), a column on her, and her fall's words go.
func test_sanctuary_two_s_beam_reaches_the_fallen() -> void:
	var a := _look_arena()
	a.vp[1] = {"slot": 1, "pos": Vector2(460, 150), "alive": true, "down": false} # the snapshot she rose in comes first
	a.fx.text(Vector2(460, 134), "P2 DOWN!", Color.RED, 1.8, 1)
	ArenaEvents._handle_events(a, [[World.EV_SECOND, 460.0, 150.0, 0, Classes.SK_SANCTUARY + WorldPlayers.SECOND_FIRST]])
	var beams: Array = a.get_meta(ArenaDrawSkills.BEAMS_META, [])
	assert_eq(beams.size(), 1)
	assert_eq([int(beams[0][0]), int(beams[0][1])], [0, 1], "from the priest to the fallen")
	assert_true(a.fx.pillars.has(beams[0][5]), "its column on her")
	for t: Array in a.fx.texts:
		if String(t[1]) == "P2 DOWN!":
			assert_true(float(t[3]) <= 0.15, "her fall's words go")
	assert_true(_words(a).has(Classes.second_name(Classes.SK_SANCTUARY)))
	_free_look_arena(a)


# ================================================================ BOTS ===
func _sensed(w: World, slot: int, persona: int = SmashBot.VETERAN) -> SmashBot:
	var bot := SmashBot.new(7, persona)
	w._build_grid()
	bot._sense_world(w, w.players[slot])
	return bot


func test_the_priest_bot_raises_a_fallen_anywhere_at_level_five() -> void:
	for lv: int in [4, 5]:
		var w := _world([Classes.PRIEST, Classes.MAGE], lv)
		w.players[1].pos = w.players[0].pos + Vector2(300, 0)
		WorldPlayers._fall(w, w.players[1])
		var bot := _sensed(w, 0)
		assert_eq(bot._sanctuary_worth(w.players[0].pos), lv >= 5, "class level %d" % lv)
	# In play: at level 5 she casts it from where she stands, well before she could walk within 80 px.
	for lv: int in [4, 5]:
		var w := _world([Classes.PRIEST, Classes.MAGE], lv)
		w.players[1].pos = w.players[0].pos + Vector2(300, 0)
		WorldPlayers._fall(w, w.players[1])
		var b := SmashBot.new(3, SmashBot.VETERAN)
		for i: int in range(100):
			w.step(DT, {0: b.decide_in_world(w, 0)})
		assert_eq(w.players[1].alive, lv >= 5, "class level %d: raised from 300 px away" % lv)


func test_the_paladin_bot_bursts_aegis_on_a_crowd_at_level_five() -> void:
	for lv: int in [4, 5]:
		var w := _world([Classes.PALADIN, Classes.MAGE], lv)
		var pal: World.Player = w.players[0]
		w.players[1].pos = pal.pos + Vector2(-200, 0)
		for i: int in range(8):
			_foe(w, pal.pos + Vector2.from_angle(i * TAU / 8.0) * 45.0)
		var bot := _sensed(w, 0)
		assert_eq(bot._aegis_worth(pal.pos), lv >= 5, "class level %d: nobody is about to be hit" % lv)


func test_the_knight_bot_provokes_a_crowd_for_the_party_at_level_five() -> void:
	for lv: int in [4, 5]:
		var w := _world([Classes.KNIGHT, Classes.MAGE], lv)
		var knight: World.Player = w.players[0]
		w.players[1].pos = knight.pos + Vector2(-120, 0)
		for i: int in range(6):
			_foe(w, knight.pos + Vector2(60, -40 + 16 * i))
		var bot := _sensed(w, 0)
		assert_eq(bot._provoke_worth(knight.pos), lv >= 5, "class level %d: none of them is on her ally" % lv)


func test_the_archer_bot_volleys_through_a_crowd_at_level_five() -> void:
	for lv: int in [4, 5]:
		var w := _world([Classes.ARCHER, Classes.MAGE], lv)
		var archer: World.Player = w.players[0]
		for i: int in range(7):
			_foe(w, archer.pos + Vector2(55, -36 + 12 * i))
		var bot := _sensed(w, 0)
		assert_eq(bot._volley_worth(archer.pos, false), lv >= 5, "class level %d, not cornered" % lv)


## The arena's play-bots (ArenaSeats: the view state, no World) play the class too once the seat says it.
func test_the_view_bot_reads_its_class_from_the_seat() -> void:
	var bot := SmashBot.new(4, SmashBot.VETERAN)
	var me := Vector2(300, 240)
	var no_enemies: Array[Vector2] = []
	var none: Array[Vector2] = []
	bot.decide(0, me, Vector2(400, 240), 0.0, no_enemies, none, none, Vector2.INF, {"mates": [me + Vector2(40, 0)]})
	assert_eq(bot._skill, Classes.SK_NOVA, "no class in the seat: plays as before")
	assert_false(bot._class_play)
	for lv: int in [4, 5]:
		var seat := {"skill": Classes.SK_SANCTUARY, "cls_level": lv, "role": Classes.ROLE_HEALER,
			"mates": [me + Vector2(40, 0)], "mate_hp": [5], "mate_max": [5], "fallen": [me + Vector2(300, 0)], "bombs": 2,
			"hp": 6, "max_hp": 6}
		bot.decide(0, me, Vector2(400, 240), 1.0 + lv, no_enemies, none, none, Vector2.INF, seat)
		assert_eq(bot._skill, Classes.SK_SANCTUARY)
		assert_true(bot._class_play)
		assert_eq(bot._sanctuary_worth(me), lv >= 5, "a fallen 300 px away, class level %d" % lv)


# ======================================================= THE SCREENS ===
func test_the_results_name_each_class_level_up_and_the_second_effect() -> void:
	var prof := Profile.new()
	prof.heroes = [Hero.make(Races.ORC, Classes.KNIGHT, 0, "GRAKK"), Hero.make(Races.ELF, Classes.ARCHER, 0, "SYL"),
		Hero.make(Races.HUMAN, Classes.MAGE, 0, "ANN")]
	(prof.heroes[0] as Hero).level = 5
	(prof.heroes[1] as Hero).level = 3
	(prof.heroes[2] as Hero).level = 6
	prof.last_hero_levels = {0: 1, 1: 1, 2: 1}
	var lines: Array = ArenaResultsView.class_lines(prof, {0: 0, 1: 1})
	var text := " | ".join(lines.map(func(l: Array) -> String: return String(l[0])))
	assert_true(text.contains("P1 GRAKK REACHES CLASS LEVEL 5"), "her seat names her: " + text)
	assert_true(text.contains(Classes.second_name(Classes.SK_PROVOKE) + ": " + HeroSheet.second_words(Classes.SK_PROVOKE)), text)
	assert_true(text.contains("P2 SYL REACHES CLASS LEVEL 3"), text)
	assert_true(text.contains("ANN REACHES CLASS LEVEL 6") and not text.contains("P3 ANN"), "no seat known, no P<n>: " + text)
	assert_false(text.contains(Classes.second_name(Classes.SK_NOVA)), "level 6 is no news for her skill: " + text)
	assert_eq(int((lines[0] as Array)[2]), 0, "the row knows her seat, for her colour")
	assert_eq(int((lines[1] as Array)[3]), Classes.SK_PROVOKE, "the second effect's row carries her skill, for its plate and icon")
	assert_eq(int((lines[0] as Array)[3]), -1, "a level row is no second effect's")
	for l: Array in lines:
		assert_true(PixelFont.text_width(String(l[0]), 1) + ArenaResultsView.CLASS_ICON + 4 + 2 * ArenaResultsView.CLASS_PAD
			<= G.SCREEN.x - 16, String(l[0]))
	assert_eq(ArenaResultsView.class_lines(prof).size(), lines.size(), "the same rows with no seats known")
	prof.last_hero_levels = {}
	assert_true(ArenaResultsView.class_lines(prof).is_empty(), "no hero played, or none levelled")
	prof.last_hero_levels = {1: 0}
	assert_true(ArenaResultsView.class_lines(prof).is_empty(), "no level gained")


## Two heroes of a co-op run both reaching level 5: their four rows all show, two plates of two rows, and with the
## moments under them they still end over the pay line (the moments give way: ArenaResultsView._draw_game_over).
func test_two_heroes_reaching_level_five_fit_the_results() -> void:
	var prof := Profile.new()
	prof.heroes = [Hero.make(Races.ORC, Classes.KNIGHT, 0, "GRAKK"), Hero.make(Races.DWARF, Classes.PRIEST, 0, "BRUNA")]
	for h: Hero in prof.heroes:
		h.level = Classes.SECOND_LEVEL
	prof.last_hero_levels = {0: 1, 1: 2}
	var lines: Array = ArenaResultsView.class_lines(prof, {0: 0, 1: 1})
	assert_eq(lines.size(), 4)
	assert_true(lines.size() <= ArenaResultsView.CLASS_LINES_MAX, "every row shows")
	var plate := ArenaResultsView.CLASS_LINE_STEP + PixelFont.H - 2 * ArenaResultsView.PLATE_TOP + ArenaResultsView.PLATE_GAP
	assert_true(147 + 2 * plate <= ArenaResultsView.DEED_FOOT_Y, "two plates end over the pay line")
	var moments := Results.SHOWN_MOMENTS - ceili(2.0 * plate / ArenaResultsView.CLASS_LINE_STEP)
	assert_true(moments <= 0, "no moment is drawn under two plates")
	var one := Results.SHOWN_MOMENTS - ceili(float(plate) / ArenaResultsView.CLASS_LINE_STEP)
	assert_true(150 + plate + 14 + (one - 1) * 10 + PixelFont.H < ArenaResultsView.DEED_FOOT_Y, "under one plate the moments that show end over the pay line")


func test_the_sheet_names_the_second_effect() -> void:
	assert_eq(HeroSheet.SKILL_WIDTH, int(HeroSheet.WEAPON_PANEL.size.x) - 12, "the skill's lines wrap at the panel's inside")
	assert_true(HeroSheet.WEAPON_PANEL.end.x < HeroSheet.TRAIT_PANEL.position.x, "the two panels do not touch")
	assert_true(HeroSheet.TRAIT_PANEL.end.x <= G.SCREEN.x, "on the screen")
	for s: int in range(Classes.skill_count()):
		var key := Classes.skill_key(s)
		var words := HeroSheet.second_words(s)
		assert_false(words.is_empty(), key)
		assert_eq(HeroSheet.wrap_words(words, HeroSheet.SKILL_WIDTH).size(), 1, words + ": one line of the weapon panel")
		assert_true(HeroSheet.wrap_words(String(HeroSheet.SKILL_WORDS[key]), HeroSheet.SKILL_WIDTH).size() <= 2,
			key + ": the skill's own words in two lines, so its second effect fits the panel")
		assert_false(HeroSheet.skill_line(s).contains("SECOND"), "the skill line shows the skill's own numbers")
		var fit := HeroSheet.skill_line(s, HeroSheet.SKILL_WIDTH)
		assert_true(PixelFont.text_width(fit) <= HeroSheet.SKILL_WIDTH, fit + ": the numbers fit the panel")
		assert_true(HeroSheet.skill_line(s).begins_with(fit), fit + ": whole numbers, in order, none cut")
		assert_true(HeroSheet.skill_block_end(s) <= int(HeroSheet.WEAPON_PANEL.size.y) - HeroSheet.GEAR_MARGIN,
			"%s: its block ends %d px under the panel's top, clear of its frame" % [key, HeroSheet.skill_block_end(s)])
	for tr: int in range(HeroSheet.TRAIT_WORDS.size()):
		assert_true(HeroSheet.trait_block_end(tr) <= int(HeroSheet.TRAIT_PANEL.size.y) - HeroSheet.GEAR_MARGIN,
			"trait %d ends %d px under its panel's top, clear of its frame" % [tr, HeroSheet.trait_block_end(tr)])
	assert_eq(HeroSheet.skill_line(Classes.SK_PROVOKE, HeroSheet.SKILL_WIDTH), "RADIUS 100PX  TAUNT 5S  SAFE 2S",
		"how long she is unhurt is on the sheet")
	assert_eq(HeroSheet.second_words(Classes.SK_PROVOKE), "PROVOKED FOES TAKE +25% DAMAGE")
	assert_true(HeroSheet.second_words(Classes.SK_NOVA).contains("3"))
	assert_true(String(HeroSheet.SKILL_WORDS["provoke"]).begins_with("THE HORDE WANTS"), "the sheet's own voice")
