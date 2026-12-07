extends TestCase
## The boss phase rewards (docs/content_list.md § 49, the first table; Bosses.give_gifts): THE BONE CHANDELIER turning
## to THE WHEEL gives each standing wizard a potion (none while THE HIEROPHANT holds), THE GHOST WRITER's page gives
## every wizard a nova charge, THE ARCHLICH's NINTH PAGE raises the fallen and gives every wizard a nova charge. A gift
## leaves the boss (EV_GIFT at the boss), flies tune.gift_flight s and lands on its wizard (EV_GIFT + GIFT_LANDS at her),
## where it heals or adds the charge and is credited (Results.use: gift_wheel, gift_page, gift_ninth).

const DT := 1.0 / 60.0


## A fight with `n` wizards round the middle (hurt to 1 heart, 2 novas) and boss `type` in, its first think run. The
## Archlich (`final`) plays without her pace rule (her turns at once and their own length; test_bosses.gd tests it).
func _gift_world(n: int, type: int, final: bool = false) -> Array:
	var pace_off := Tuning.new()
	assert_true(pace_off.set_value("arch_pace_secs", 0.0))
	var w := World.new(range(n), 5, pace_off if final else null)
	w.phase = World.PH_FIGHT
	w.wave = 16 if final else 6
	w.wave_time = 900.0 if final else 300.0
	var c := G.ARENA.get_center()
	for p: World.Player in w.players.values():
		p.pos = c + Vector2.from_angle(TAU * p.slot / maxi(n, 1)) * 30.0
		p.invuln = 999.0
		p.hp = 1
		p.bombs = 2
	var e: World.Enemy = w._spawn_boss(type, final)
	e.entering = false
	e.pos = c + Vector2(0, -90)
	_gift_run(w, e, DT)
	w.take_events()
	return [w, e]


## Steps the boss, its rows and the gifts in flight for `secs`; returns the events in order.
func _gift_run(w: World, e: World.Enemy, secs: float) -> Array:
	var evs: Array = []
	w._plist.assign(w.players.values())
	for _i: int in int(round(secs / DT)):
		if not e.dead:
			WorldEnemies._update_enemy(w, e, DT)
		w._update_hazards(DT)
		Bosses._update_gifts(w, DT)
		evs.append_array(w.take_events())
	return evs


## The EV_GIFT events of `evs`: launches (at the boss) or landings (+ GIFT_LANDS, at the wizard).
func _gifts(evs: Array, landed: bool) -> Array:
	var out: Array = []
	for ev: Array in evs:
		if int(ev[0]) == World.EV_GIFT and (int(ev[4]) & Bosses.GIFT_LANDS != 0) == landed:
			out.append(ev)
	return out


func test_the_wheel_gives_each_wizard_a_potion() -> void:
	var made: Array = _gift_world(2, Bestiary.CHANDELIER)
	var w: World = made[0]
	var e: World.Enemy = made[1]
	e.hp = e.maxhp * 0.45
	var evs := _gift_run(w, e, DT)
	var out := _gifts(evs, false)
	assert_eq(out.size(), 2, "a potion leaves the boss for each wizard")
	for ev: Array in out:
		assert_eq(int(ev[4]), Bosses.GIFT_POTION + Bosses.GIFT_MOMENT * Bosses.AT_WHEEL)
		assert_true(Vector2(ev[1], ev[2]).distance_to(e.pos) < 1.0, "it leaves from the boss")
	assert_eq(w.players[0].hp, 1, "not before it lands")
	evs = _gift_run(w, e, w.tune.gift_flight - 0.1)
	assert_eq(_gifts(evs, true).size(), 0, "still in flight")
	evs = _gift_run(w, e, 0.2)
	var landed := _gifts(evs, true)
	assert_eq(landed.size(), 2, "each potion lands")
	for p: World.Player in w.players.values():
		assert_eq(p.hp, 1 + w.seal_potion_heal, "a potion heals")
		assert_eq(w.record.used_by(p.slot, "gift_wheel"), 1, "credited where it lands")
		var hers: Array = landed.filter(func(ev: Array) -> bool: return int(ev[3]) == p.slot)
		assert_eq(hers.size(), 1)
		assert_true(Vector2(hers[0][1], hers[0][2]).distance_to(p.pos) < 16.0, "it lands on her")
	assert_eq(w.record.used("gift_wheel"), 2)
	assert_eq(_gifts(_gift_run(w, e, 1.0), true).size(), 0, "a gift lands once")
	assert_true(w.gifts.is_empty())


func test_no_potion_while_the_hierophant_holds() -> void:
	var made: Array = _gift_world(2, Bestiary.CHANDELIER)
	var w: World = made[0]
	var e: World.Enemy = made[1]
	w.no_potions = 60.0
	e.hp = e.maxhp * 0.45
	var evs := _gift_run(w, e, w.tune.gift_flight + 0.2)
	assert_true(e.enter_dir.y >= 1.0, "THE WHEEL turned")
	assert_eq(_gifts(evs, false).size(), 0, "no potion leaves")
	assert_eq(w.players[0].hp, 1)
	assert_eq(w.record.used("gift_wheel"), 0)


func test_a_fallen_wizard_gets_no_potion() -> void:
	var made: Array = _gift_world(2, Bestiary.CHANDELIER)
	var w: World = made[0]
	var e: World.Enemy = made[1]
	WorldPlayers._fall(w, w.players[1])
	w.take_events()
	e.hp = e.maxhp * 0.45
	var evs := _gift_run(w, e, w.tune.gift_flight + 0.2)
	assert_eq(_gifts(evs, false).size(), 1, "only the standing wizard's")
	assert_eq(int(_gifts(evs, false)[0][3]), 0)
	assert_eq(w.players[0].hp, 1 + w.seal_potion_heal)


func test_the_page_gives_each_wizard_a_nova_charge() -> void:
	var made: Array = _gift_world(3, Bestiary.GHOSTWRITER)
	var w: World = made[0]
	var e: World.Enemy = made[1]
	e.hp = e.maxhp * 0.45
	var evs := _gift_run(w, e, DT)
	var out := _gifts(evs, false)
	assert_eq(out.size(), 3, "a charge leaves for each wizard")
	assert_eq(int(out[0][4]), Bosses.GIFT_NOVA + Bosses.GIFT_MOMENT * Bosses.AT_PAGE)
	assert_eq(w.players[0].bombs, 2, "not before it lands")
	evs = _gift_run(w, e, w.tune.gift_flight + 0.1)
	assert_eq(_gifts(evs, true).size(), 3)
	for p: World.Player in w.players.values():
		assert_eq(p.bombs, 3, "one more nova charge")
		assert_eq(p.hp, 1, "a charge, not a heal")
	assert_eq(w.record.used("gift_page"), 3)
	# The second half of the fight turns no page again.
	evs = _gift_run(w, e, 3.0)
	assert_eq(_gifts(evs, false).size(), 0, "one page, one gift")


func test_the_ninth_page_raises_the_fallen_and_gives_novas() -> void:
	var made: Array = _gift_world(2, World.LICH, true)
	var w: World = made[0]
	var e: World.Enemy = made[1]
	e.hp = e.maxhp * 0.7
	var evs := _gift_run(w, e, BossLich.ASCEND_TURN + 0.2)
	assert_eq(int(e.enter_dir.y), 1, "THE ASCENSION")
	assert_eq(_gifts(evs, false).size(), 0, "the ascension is as built: no gift")
	WorldPlayers._fall(w, w.players[1])
	w.take_events()
	e.hp = e.maxhp * 0.34
	evs = _gift_run(w, e, DT)
	assert_eq(int(e.enter_dir.y), 2, "THE NINTH PAGE")
	assert_true(w.players[1].alive and not w.players[1].down, "the fallen rise")
	var rose := false
	for ev: Array in evs:
		rose = rose or (int(ev[0]) == World.EV_REVIVE and int(ev[3]) == 1)
	assert_true(rose, "her rise is seen")
	var out := _gifts(evs, false)
	assert_eq(out.size(), 2, "a charge for each wizard, the risen too")
	assert_eq(int(out[0][4]), Bosses.GIFT_NOVA + Bosses.GIFT_MOMENT * Bosses.AT_NINTH)
	_gift_run(w, e, w.tune.gift_flight + 0.1)
	assert_eq(w.players[0].bombs, 3)
	assert_eq(w.players[1].bombs, 3)
	assert_eq(w.record.used("gift_ninth"), 2)


## A gift in flight is part of the run's state: two runs that differ only by one hash differently.
func test_a_gift_in_flight_is_hashed() -> void:
	var w := World.new([0], 5)
	var h := w.state_hash()
	w.gifts.append([0.5, 0, Bosses.GIFT_NOVA, Bosses.AT_PAGE])
	assert_true(w.state_hash() != h)


## An arena that draws nothing, `slots` standing round the middle (as test_card_looks builds one).
func _gift_arena(slots: Array) -> Arena:
	var a := Arena.new()
	a.fx = Fx.new()
	a.fx.calm = true
	for s: int in slots:
		a.vp[s] = {"slot": s, "pos": Vector2(100 + 100 * s, 150), "alive": true, "cls": 0, "ai": false}
	ArenaGifts.flights.clear()
	return a


func _free_gift_arena(a: Arena) -> void:
	ArenaGifts.flights.clear()
	a.fx.free()
	a.root.free()
	a.free()
	for pl: AudioStreamPlayer in Sfx._players: # a playback alive at exit is a leak warning
		pl.stop()
		pl.stream = null


## THE BONE CHANDELIER falls: the cap rises to the fourth spell slot and the fourth arcana slot (EV_SLOTS, as built),
## and the screen says so in those words.
func test_the_chandeliers_fall_says_the_fourth_slots_opened() -> void:
	var made: Array = _gift_world(2, Bestiary.CHANDELIER)
	var w: World = made[0]
	var e: World.Enemy = made[1]
	assert_eq(w.slot_cap(), Upgrades.SLOTS_EARLY)
	w._kill_enemy(e, 0)
	w.step(DT, {})
	var slots: Array = w.take_events().filter(func(ev: Array) -> bool: return int(ev[0]) == World.EV_SLOTS)
	assert_eq(slots.size(), 1, "the cap rises as it falls")
	assert_eq(Vector2i(int(slots[0][3]), int(slots[0][4])), Upgrades.SLOTS_LATE)
	var a := _gift_arena([0, 1])
	ArenaEvents._handle_events(a, slots)
	var shown: Array = [a.banner] + a._banner_queue
	var said: Array = shown.filter(func(b: Dictionary) -> bool: return str(b.text) == "THE FOURTH SLOTS OPEN")
	assert_eq(said.size(), 1, "the screen says so")
	assert_true(str(said[0].sub).contains("SPELL SLOT") and str(said[0].sub).contains("ARCANA SLOT"), str(said[0].sub))
	_free_gift_arena(a)


## The gift on screen (ArenaGifts): its moment's line names it, a gift flies from the boss to each wizard on an arc
## above the straight line, and each lands on her with its word; a nova charge lights her newest pip.
func test_the_arena_shows_each_gift_fly_and_land() -> void:
	var a := _gift_arena([0, 1])
	var b := Bosses.GIFT_NOVA + Bosses.GIFT_MOMENT * Bosses.AT_PAGE
	var boss := Vector2(240, 60)
	ArenaEvents._handle_events(a, [[World.EV_GIFT, boss.x, boss.y, 0, b], [World.EV_GIFT, boss.x, boss.y, 1, b]])
	assert_eq(ArenaGifts.flights.size(), 2, "a gift flies to each wizard")
	assert_eq(int(ArenaGifts._line.moment), Bosses.AT_PAGE, "its moment's line is up")
	assert_eq(str(ArenaGifts.BANNERS[Bosses.AT_PAGE][0]), "THE PAGE TURNS")
	a.time += Tuning.shared().gift_flight * 0.5
	var mid := ArenaGifts.flight_pos(a, ArenaGifts.flights[0])
	var her: Vector2 = a.vp[0].pos
	var straight := boss.lerp(her + Vector2(0, -ArenaGifts.LAND_UP), 0.5)
	assert_true(mid.y < straight.y - ArenaGifts.ARC * 0.9, "it arcs high on its way")
	ArenaEvents._handle_events(a, [[World.EV_GIFT, her.x, her.y, 0, b + Bosses.GIFT_LANDS]])
	assert_eq(ArenaGifts.flights.size(), 1, "hers has landed, the other flies on")
	assert_eq(int(ArenaGifts.flights[0].slot), 1)
	var words: Array = a.fx.texts.filter(func(t: Array) -> bool: return str(t[1]) == "+NOVA")
	assert_eq(words.size(), 1, "its word over her")
	assert_near(float(ArenaDrawArcana.tower_flash.get(0, -10.0)), a.time, 0.0001, "her newest nova pip lights")
	_free_gift_arena(a)
