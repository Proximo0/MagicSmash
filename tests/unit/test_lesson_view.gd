extends TestCase
## The first-run lessons on screen (game/arena/lesson_view.gd): the state and its hooks, the world marks' places,
## the HUD and tray rects, the footer forms, and what a seat's presses and rows teach. Headless runs are scripted, so
## every test sets a lesson state of its own (on, follow_net false, a Profile.new()) and drives _lesson_step.

const DT := 1.0 / 60.0

var _was_roster: Array = []
var _was_guests := {}
var _was_muted := false
var _was_touch := false
var _was_counts := {}


func _arena() -> Arena:
	_was_roster = Net.roster.duplicate(true)
	_was_guests = ArenaLessonView._guest_books.duplicate(true)
	_was_muted = PlayerInput.bomb_muted
	_was_touch = G.touch_active
	_was_counts = PlayerInput.bomb_counts.duplicate()
	ArenaLessonView._guest_books = {}
	PlayerInput.bomb_muted = false
	G.touch_active = false
	var a := Arena.new()
	a.time = 10.0
	a.cam = Vector2.ZERO
	a.slot_cap = Upgrades.SLOTS_EARLY
	return a


## Frees the arena and the nodes it made but never put in a tree, and puts back what the test changed.
func _free(a: Arena) -> void:
	Net.roster = _was_roster
	ArenaLessonView._guest_books = _was_guests
	PlayerInput.bomb_muted = _was_muted
	G.touch_active = _was_touch
	PlayerInput.bomb_counts = _was_counts
	ArenaTalk._line = {}
	for prop: Dictionary in a.get_property_list():
		var v: Variant = a.get(prop["name"])
		if v is Node and is_instance_valid(v) and v != a and (v as Node).get_parent() == null:
			(v as Node).free()
	a.free()


func _row(slot: int, pos: Vector2, alive: bool = true, extra: Dictionary = {}) -> Dictionary:
	var r := {"slot": slot, "pos": pos, "alive": alive, "down": not alive, "ai": false, "gold": 0, "bombs": 0,
		"revive": 0.0, "down_left": -1.0, "choices": [] as Array[int], "choice_lv": [] as Array[int], "draws": 0,
		"offer": 0, "redraws": 2, "banishes": 2, "spells": [], "passives": [], "cls": 0}
	r.merge(extra, true)
	return r


## Seats `devices` (slot -> device) on this machine and in a lesson state of the test's own.
func _seat(a: Arena, devices: Dictionary, saved: bool = true, pr: Profile = null) -> Dictionary:
	Net.roster = []
	for s: int in devices.keys():
		Net.roster.append({"slot": s, "peer": Net.my_peer, "device": devices[s], "ai": false})
	var st := ArenaLessonView.make_state(true, pr if pr != null else Profile.new(), false)
	for s: int in devices.keys():
		ArenaLessonView.seat_in(st, s, devices[s], saved)
	a.set_meta(ArenaLessonView.META, st)
	return st


func _step(a: Arena, secs: float) -> void:
	var n := roundi(secs / DT)
	for i in n:
		a.time += DT
		ArenaLessonView._lesson_step(a)


func _world_mark(st: Dictionary, id: StringName) -> Dictionary:
	for m: Dictionary in st.draw.world:
		if m.id == id:
			return m
	return {}


func _open_tray(a: Arena, slot: int, choices: Array[int], offer: int) -> void:
	var p: Dictionary = a.vp[slot]
	p.choices = choices
	p.choice_lv = [1, 1, 1]
	p.offer = offer
	p.draws = maxi(1, int(p.draws))
	a._tray_open[slot] = true
	a._tray_dealt[slot] = [offer, -10.0, 7, false]


# ============================================================= NO STATE ===

func test_with_no_state_set_nothing_is_marked_or_written() -> void:
	var a := _arena()
	Net.roster = [{"slot": 0, "peer": Net.my_peer, "device": G.DEV_KBM, "ai": false},
		{"slot": 1, "peer": Net.my_peer, "device": 0, "ai": false}]
	a.vp[0] = _row(0, Vector2(100, 150))
	a.vp[1] = _row(1, Vector2(240, 150), false)
	_open_tray(a, 0, [Upgrades.POWER, Upgrades.SWIFT, Upgrades.W_FIRE] as Array[int], 3)
	var before := Save.profile.talked.size()
	_step(a, 15.0)
	ArenaLessonView.on_pick(a, 0, Upgrades.REDRAW_INPUT)
	ArenaLessonView.on_tray_opened(a, 0)
	var st: Dictionary = a.get_meta(ArenaLessonView.META)
	assert_false(st.on, "a headless run is scripted: the lessons are off")
	assert_eq((st.draw.world as Array).size(), 0)
	assert_eq(ArenaLessonView.tray_form(a, 0), &"")
	assert_eq(Save.profile.talked.size(), before, "nothing is written into the real profile")
	for k: Variant in Save.profile.talked.keys():
		assert_false(str(k).begins_with(Lessons.KEY_PREFIX))
	_free(a)


# ========================================================== WORLD MARKS ===

func _four(a: Arena) -> Dictionary:
	var st := _seat(a, {0: G.DEV_KBM, 1: G.DEV_KB2, 2: 0, 3: 1})
	a.vp[0] = _row(0, Vector2(100, 150))
	a.vp[1] = _row(1, Vector2(380, 150))
	a.vp[2] = _row(2, Vector2(240, 150), false)
	a.vp[3] = _row(3, Vector2(240, 230))
	return st


func test_the_revive_mark_goes_under_then_over_and_waits_under_a_tray() -> void:
	var a := _arena()
	var st := _four(a)
	var lessons: Lessons = st.lessons
	_step(a, Lessons.START_AFTER + 0.9)
	assert_true(_world_mark(st, Lessons.REVIVE).is_empty(), "not before its wait")
	_step(a, 0.2)
	var m := _world_mark(st, Lessons.REVIVE)
	assert_false(m.is_empty(), "the revive mark is up after its wait")
	assert_eq(int(m.place), 0, "UNDER her ring")
	var r_ring := Tuning.shared().ritual_radius
	assert_eq((m.tries as Array)[0], Rect2(191, 150 + r_ring + 2, 97, 9), "its text top 3 px under the ring")
	assert_true(lessons.showing(0, Lessons.REVIVE) and lessons.showing(1, Lessons.REVIVE) and lessons.showing(3, Lessons.REVIVE))
	assert_false(lessons.showing(2, Lessons.REVIVE), "the fallen wizard is not taught to raise herself")
	# Her call: over her ring, its arrow toward the nearest standing friend.
	_step(a, 1.0)
	var c := _world_mark(st, Lessons.CALL)
	assert_false(c.is_empty(), "her call is placed")
	assert_eq(int(c.place), 0, "OVER her ring")
	assert_eq(c.to, Vector2(240, 230), "the arrow points at the nearest standing row")
	assert_true((c.tries as Array)[0].end.y <= 150 - 31, "clear of her countdown")
	# A friend within the hold radius ends the call; her body on the UNDER place moves the revive mark OVER.
	a.vp[3].pos = Vector2(240, 200)
	_step(a, DT)
	assert_true(_world_mark(st, Lessons.CALL).is_empty(), "a friend within 60 px ends the call")
	assert_false(lessons.showing(2, Lessons.CALL))
	m = _world_mark(st, Lessons.REVIVE)
	assert_eq(int(m.place), 1, "a body on the UNDER place moves it OVER")
	# P2's tray and the room its hand takes cover the OVER place: unplaced, and its life does not run.
	a.vp[1].draws = 1
	_open_tray(a, 1, [Upgrades.POWER, Upgrades.SWIFT, Upgrades.QUICK] as Array[int], 4)
	_step(a, DT)
	var spent := lessons.shown_for(0, Lessons.REVIVE)
	_step(a, 0.5)
	assert_true(_world_mark(st, Lessons.REVIVE).is_empty(), "no free place: not drawn")
	assert_eq(lessons.shown_for(0, Lessons.REVIVE), spent, "and its life unspent")
	assert_true(lessons.showing(0, Lessons.REVIVE), "the show waits")
	_free(a)


func test_world_marks_never_meet_each_other_or_a_body() -> void:
	var a := _arena()
	var st := _four(a)
	_step(a, 3.5)
	var placed: Array[Rect2] = []
	for m: Dictionary in st.draw.world:
		placed.append((m.tries as Array)[int(m.place)])
	assert_true(placed.size() >= 2, "the revive and the call marks are up")
	assert_true(placed.size() <= Lessons.WORLD_MAX)
	for i in placed.size():
		assert_true(ArenaDrawWorld.PLAY_WINDOW.grow(-6).encloses(placed[i]), "mark %d inside its room" % i)
		for q: Dictionary in a.vp.values():
			assert_false(placed[i].intersects(ArenaTrayArt.wizard_body_at(a._on_screen(q.pos))), "mark %d over a wizard" % i)
		for j in range(i + 1, placed.size()):
			assert_false(placed[i].grow(1).intersects(placed[j]), "marks %d and %d touch" % [i, j])
	_free(a)


func test_the_move_mark_for_both_keyboard_seats_and_never_a_pad() -> void:
	var a := _arena()
	var st := _seat(a, {0: G.DEV_KBM, 1: G.DEV_KB2, 2: 0})
	a.vp[0] = _row(0, Vector2(120, 150))
	a.vp[1] = _row(1, Vector2(360, 150))
	a.vp[2] = _row(2, Vector2(240, 100))
	_step(a, Lessons.START_AFTER + 3.1)
	var lessons: Lessons = st.lessons
	assert_true(lessons.showing(0, Lessons.MOVE) and lessons.showing(1, Lessons.MOVE))
	assert_false(lessons.showing(2, Lessons.MOVE), "a pad is not taught to move")
	var moves := 0
	for m: Dictionary in st.draw.world:
		if m.id == Lessons.MOVE:
			moves += 1
			var r: Rect2 = (m.tries as Array)[int(m.place)]
			# The button's Glyphs picture, 3 px, then MOVE: the WASD keycap (25 px), keyboard seat 2's four arrow keys (31).
			var w := 51 if int(m.order) == 0 else 57
			assert_eq(r.size.x, w + 2.0, "[WASD] MOVE 51 px, [< ^ v >] MOVE 57 px, with the outline")
			assert_eq(r.position.y, 150.0 + 10.0, "under her feet")
	assert_eq(moves, 2)
	a.vp[0].pos = Vector2(129, 150)
	_step(a, DT)
	assert_false(lessons.showing(0, Lessons.MOVE), "walking 8 px learns it")
	assert_true(lessons.showing(1, Lessons.MOVE), "the other seat still has hers")
	assert_true(st.profile.talked.has(Lessons.learned_key(Lessons.MOVE)))
	_free(a)


# ============================================================ HUD RECTS ===

func test_the_pip_rect_follows_the_hud_build() -> void:
	var a := _arena()
	a.vp[1] = _row(1, Vector2.ZERO, true, {"spells": [[Upgrades.W_ARCANE, 2], [Upgrades.W_FROST, 1]],
		"passives": [[Upgrades.QUICK, 1]]})
	# Three slots: 9 px a step from x + 64 (ArenaHud.build), the frame 1 px around the 8 px icon.
	var x := ArenaHud.PANEL_X[1] + ArenaHud.PANEL_PAD + 64
	assert_eq(ArenaLessonView.pip_rect(a, 1, 1, false), Rect2(x + 9 - 1, 0, 10, 11))
	assert_eq(ArenaLessonView.pip_rect(a, 1, 0, true), Rect2(x - 1, 10, 10, 9))
	# Five spells squeeze the step to 7 px.
	a.vp[1].spells = [[8, 1], [9, 1], [10, 1], [11, 1], [12, 1]]
	assert_eq(ArenaLessonView.pip_rect(a, 1, 4, false), Rect2(x + 28 - 1, 0, 8, 11))
	assert_eq(ArenaLessonView.pip_rect(a, 1, 2, true), Rect2(x + 14 - 1, 10, 8, 9))
	_free(a)


func test_plates_tabs_and_trays_never_share_a_pixel() -> void:
	var a := _arena()
	for s in 4:
		a.vp[s] = _row(s, Vector2(240, 200))
	for s in 4:
		assert_eq(ArenaLessonView.plate_rect(a, s), Rect2(ArenaTray.TRAY_X[s], 28, 118, 11), "plate %d in its tab's place" % s)
	for s in 4:
		a.vp[s].draws = 1
		a.vp[s].choices = [Upgrades.POWER, Upgrades.SWIFT, Upgrades.QUICK] as Array[int]
	for s in 4:
		assert_eq(ArenaLessonView.plate_rect(a, s), Rect2(ArenaTray.TRAY_X[s], 42, 118, 11), "plate %d under her tab" % s)
		assert_false(ArenaLessonView.plate_rect(a, s).grow(1).intersects(ArenaTray._tab_rect(a, s).grow(1)))
	for i in 4:
		var pi := ArenaLessonView.plate_rect(a, i).grow(1)
		for j in 4:
			if i == j:
				continue
			assert_false(pi.intersects(ArenaLessonView.plate_rect(a, j).grow(1)), "plates %d and %d" % [i, j])
			assert_false(pi.intersects(ArenaTray._tab_rect(a, j).grow(1)), "plate %d and tab %d" % [i, j])
			assert_false(pi.intersects(ArenaTray._tray_rect(a, j).grow(1)), "plate %d and tray %d" % [i, j])
	_free(a)


## A PRIEST (SANCTUARY) on a pad with two charges and seven foes around her.
func _priest(a: Arena, slot: int) -> Dictionary:
	var st := _seat(a, {slot: 1})
	a.vp[slot] = _row(slot, Vector2(300, 180), true, {"bombs": 2, "cls": Classes.PRIEST})
	for i in 7:
		a.ve[i] = {"pos": Vector2(300, 180) + Vector2.RIGHT.rotated(i) * 60.0}
	return st


func test_the_skill_plate_and_when_it_is_not_drawn() -> void:
	var a := _arena()
	var st := _priest(a, 2)
	var lessons: Lessons = st.lessons
	_step(a, Lessons.SKILL_AFTER - 0.1)
	assert_false((st.draw.plates as Dictionary).has(2), "not before SKILL_AFTER")
	_step(a, 0.7)
	assert_true((st.draw.plates as Dictionary).has(2), "the plate is up")
	assert_eq(st.draw.plates[2].words, "SANCTUARY HEALS", "after RB the longer words fit")
	assert_eq(st.draw.glows[2], Rect2(ArenaHud.PANEL_X[2] + ArenaHud.PANEL_PAD + 72, 10, 13, 6), "two charges glow")
	var id := &"sanctuary"
	assert_true(lessons.showing(2, id))
	# Morvane's box over the plate: not drawn, its life unspent.
	ArenaTalk._line = {"text": "X", "portrait": "morvane"}
	var spent := lessons.shown_for(2, id)
	_step(a, 0.3)
	assert_false((st.draw.plates as Dictionary).has(2), "not under Morvane's box")
	assert_eq(lessons.shown_for(2, id), spent)
	ArenaTalk._line = {}
	# The card notice's box: it meets the plate while her tab is up (the plate drops under the tab).
	a.vp[2].draws = 1
	a.vp[2].choices = [Upgrades.POWER] as Array[int]
	a._cards = [{"idx": 0, "slot": 0, "t": 1.0, "first": true}]
	assert_true(ArenaLessonView.plate_rect(a, 2).intersects(ArenaFateView._card_note_rect(a)))
	_step(a, DT)
	assert_false((st.draw.plates as Dictionary).has(2), "not under the card notice")
	a._cards = []
	_step(a, DT)
	assert_true((st.draw.plates as Dictionary).has(2), "back once the notice is gone")
	# A team reel covers the trays.
	a._bets = [{"kind": Gamble.TEAM}]
	_step(a, DT)
	assert_false((st.draw.plates as Dictionary).has(2), "not while the trays are covered")
	a._bets = []
	_step(a, DT)
	assert_true((st.draw.plates as Dictionary).has(2))
	# Any local tray shown mutes every local nova: the trigger ends at once.
	PlayerInput.bomb_muted = true
	_step(a, DT)
	assert_false((st.draw.plates as Dictionary).has(2), "not while a local tray mutes the nova")
	assert_false(lessons.showing(2, id))
	_free(a)


func test_spending_a_charge_learns_the_skill() -> void:
	var a := _arena()
	var st := _priest(a, 3)
	_step(a, Lessons.SKILL_AFTER + 0.6)
	assert_true((st.lessons as Lessons).showing(3, &"sanctuary"))
	a.vp[3].bombs = 1
	_step(a, DT)
	assert_false((st.lessons as Lessons).showing(3, &"sanctuary"), "her charge fell: learned")
	assert_true(st.profile.talked.has("lesson/sanctuary"))
	assert_false(st.profile.talked.has("lesson/nova"), "each skill is learned on its own")
	_free(a)


# =========================================================== TRAY FORMS ===

func test_each_footer_form_ends_before_the_tray_button() -> void:
	# The tray button, the family's "cards" picture, ends 2 px inside the tray: its left edge is x0 + 109 for E and I,
	# x0 + 103 for LB and L1, x0 + 105 for the Switch's L. Every form, beside the family's redraw picture (R, O, the
	# d-pad), ends 3 px before it.
	var key_x := {Glyphs.KEYBOARD: 109.0, Glyphs.KEYBOARD2: 109.0, Glyphs.XBOX: 103.0, Glyphs.PLAYSTATION: 103.0,
		Glyphs.SWITCH: 105.0, Glyphs.TOUCH: 109.0}
	for fam: int in key_x.keys():
		var fname: String = Glyphs.FAMILY_NAMES[fam]
		assert_eq(float(Arena.TRAY_W - ArenaLessonView.TRAY_KEY_X - Glyphs.width(&"cards", fam)), key_x[fam], fname)
		var kw := Glyphs.width(&"redraw", fam)
		for x0: float in [1.0, 121.0, 241.0, 361.0]:
			var limit: float = x0 + float(key_x[fam]) - 3.0
			for more in [0, 1]:
				for form: StringName in [Lessons.REDRAW, Lessons.BANISH, Lessons.PAIR, Lessons.EVOLVE]:
					var end := ArenaLessonView.form_end(form, x0, kw, more, 2, 2)
					assert_true(end <= limit, "%s on %s, +N %d ends at %d, past %d" % [form, fname, more, end - x0, limit - x0])
	assert_eq(Glyphs.width(&"redraw", Glyphs.KEYBOARD), 7, "the R keycap")
	assert_eq(Glyphs.width(&"redraw", Glyphs.XBOX), 9, "the d-pad, its down arm lit")
	assert_eq(ArenaLessonView.form_end(Lessons.REDRAW, 1.0, 7, 0, 2, 2), 73.0, "the keyboard's Form R ends at x0 + 72")
	assert_eq(ArenaLessonView.form_end(Lessons.REDRAW, 1.0, 7, 1, 2, 2), 95.0, "with +N at x0 + 94")
	assert_eq(ArenaLessonView.form_end(Lessons.REDRAW, 1.0, 9, 1, 2, 2), 97.0, "a pad's with +N at x0 + 96")
	assert_eq(ArenaLessonView.form_end(Lessons.BANISH, 1.0, 0, 0, 2, 2), 101.0, "Form B at x0 + 100, a bumper's limit")
	assert_eq(ArenaLessonView.form_end(Lessons.PAIR, 1.0, 0, 0, 2, 2), 98.0, "EVOLVES AT 5/5 ends at x0 + 97")
	assert_true(ArenaLessonView.form_end(Lessons.REDRAW, 1.0, 9, 1, 10, 2) > 1.0 + 100.0, "two digits on a pad with +N do not fit")


func test_the_tray_button_is_the_seats_cards_picture() -> void:
	var a := _arena()
	_seat(a, {0: G.DEV_KBM, 1: G.DEV_KB2, 2: 0})
	for s in 3:
		a.vp[s] = _row(s, Vector2(100 + 80 * s, 200))
		_open_tray(a, s, [Upgrades.POWER, Upgrades.SWIFT, Upgrades.QUICK] as Array[int], 5)
	assert_eq(ArenaLessonView._tray_key_x(a, 0), ArenaTray.TRAY_X[0] + 109.0, "the keyboard's E")
	assert_eq(ArenaLessonView._tray_key_x(a, 1), ArenaTray.TRAY_X[1] + 109.0, "keyboard seat 2's I")
	assert_eq(ArenaLessonView._tray_key_x(a, 2), ArenaTray.TRAY_X[2] + 103.0, "a pad's LB")
	G.touch_active = true
	assert_eq(ArenaLessonView._tray_key_x(a, 0), ArenaTray.TRAY_X[0] + 109.0, "a phone shows the keyboard's E, as today's footer")
	assert_eq(ArenaLessonView._tray_key_x(a, 2), ArenaTray.TRAY_X[2] + 103.0, "a pad is a pad on a phone too")
	_free(a)


## Seat 0 on `device` with a three-card hand dealt long ago, its tray open.
func _hand(a: Arena, device: int, choices: Array[int], extra: Dictionary = {}) -> Dictionary:
	var st := _seat(a, {0: device})
	a.vp[0] = _row(0, Vector2(240, 200), true, extra)
	_open_tray(a, 0, choices, 5)
	return st


func test_form_r_on_a_pad_that_does_not_fit_falls_back_to_todays_footer() -> void:
	var a := _arena()
	var st := _hand(a, 0, [Upgrades.POWER, Upgrades.SWIFT, Upgrades.W_FIRE] as Array[int], {"redraws": 10, "draws": 3})
	_step(a, Lessons.START_AFTER + 1.3)
	assert_true((st.lessons as Lessons).showing(0, Lessons.REDRAW), "Form R was picked for this hand")
	assert_eq(ArenaLessonView.tray_form(a, 0), &"", "but it does not fit: today's footer stays")
	assert_eq((st.lessons as Lessons).shown_for(0, Lessons.REDRAW), 0.0, "and its life does not run")
	_free(a)


func test_the_redraw_rect_follows_the_form() -> void:
	var a := _arena()
	var st := _hand(a, G.DEV_KBM, [Upgrades.POWER, Upgrades.SWIFT, Upgrades.W_FIRE] as Array[int])
	# Today's footer: the R keycap (x0 + 3, 7 px) and the count 2 px after it.
	var fy := ArenaTray._tray_rect(a, 0).end.y - 8.0
	assert_eq(ArenaTray._redraw_rect(a, 0), Rect2(3, fy - 2, 7 + 5 + 4, 11), "the cap and the count, 1 px around")
	_step(a, Lessons.START_AFTER + 1.3)
	assert_eq(ArenaLessonView.tray_form(a, 0), Lessons.REDRAW)
	assert_eq(ArenaTray._redraw_rect(a, 0), Rect2(3, fy - 2, 7 + 5 + 42, 11), "Form R: the word REDRAW too")
	assert_true(ArenaTray._redraw_rect(a, 0).has_point(Vector2(30, fy + 3)), "a click on REDRAW")
	_free(a)
	for form: StringName in [Lessons.BANISH, Lessons.PAIR, Lessons.EVOLVE]:
		var b := _arena()
		var hand: Array[int] = [Upgrades.POWER, Upgrades.SWIFT, Upgrades.W_FIRE]
		var extra := {"redraws": 0}
		if form == Lessons.PAIR:
			hand = [Upgrades.QUICK, Upgrades.SWIFT, Upgrades.W_FIRE]
			extra = {"spells": [[Upgrades.W_ARCANE, 2]]}
		elif form == Lessons.EVOLVE:
			hand = [Upgrades.E_ARCANE, Upgrades.SWIFT, Upgrades.W_FIRE]
			extra = {"spells": [[Upgrades.W_ARCANE, 5]], "passives": [[Upgrades.QUICK, 1]]}
		_hand(b, G.DEV_KBM, hand, extra)
		_step(b, Lessons.START_AFTER + 1.3)
		assert_eq(ArenaLessonView.tray_form(b, 0), form, "the hand's form is %s" % form)
		assert_eq(ArenaTray._redraw_rect(b, 0), Rect2(), "no redraw tool while Form %s shows" % form)
		_free(b)


func test_form_b_alternates_with_form_r_by_their_shows() -> void:
	var a := _arena()
	var st := _hand(a, G.DEV_KBM, [Upgrades.POWER, Upgrades.SWIFT, Upgrades.W_FIRE] as Array[int])
	_step(a, Lessons.START_AFTER + 1.3)
	assert_eq(ArenaLessonView.tray_form(a, 0), Lessons.REDRAW, "a first run goes redraw first")
	_step(a, 1.0)
	a.vp[0].offer = 6
	a._tray_dealt[0] = [6, -10.0, 7, false]
	_step(a, 1.3)
	assert_eq(ArenaLessonView.tray_form(a, 0), Lessons.BANISH, "then banish")
	assert_eq((st.lessons as Lessons).shows(0, Lessons.REDRAW), 1)
	_free(a)


func test_form_p_frames_the_held_half() -> void:
	var a := _arena()
	var st := _hand(a, G.DEV_KBM, [Upgrades.SWIFT, Upgrades.QUICK, Upgrades.W_FIRE] as Array[int],
		{"spells": [[Upgrades.W_FROST, 1], [Upgrades.W_ARCANE, 3]]})
	_step(a, Lessons.START_AFTER + 1.3)
	assert_eq(ArenaLessonView.tray_form(a, 0), Lessons.PAIR)
	assert_eq(st.draw.pips[0], [[1, false]], "ARCANE BOLT, her second spell, is the held half")
	_free(a)


# ========================================================== WHAT IS LEARNED ===

func test_a_pick_teaches_its_lesson_and_writes_the_right_book() -> void:
	var a := _arena()
	var st := _seat(a, {0: G.DEV_KBM, 1: 0}, true)
	a.vp[0] = _row(0, Vector2(100, 100), true, {"choices": [Upgrades.QUICK, Upgrades.E_FROST, Upgrades.SWIFT] as Array[int],
		"spells": [[Upgrades.W_ARCANE, 2], [Upgrades.W_FROST, 5]], "passives": [[Upgrades.REGEN, 1]]})
	a.vp[1] = _row(1, Vector2(200, 100))
	ArenaLessonView.on_pick(a, 0, Upgrades.REDRAW_INPUT)
	assert_true(st.profile.talked.has("lesson/redraw"), "a saved hero writes into the profile's talked")
	ArenaLessonView.on_pick(a, 0, Upgrades.BANISH_INPUT + 2)
	assert_true(st.profile.talked.has("lesson/banish"))
	ArenaLessonView.on_pick(a, 0, 0)
	assert_true(st.profile.talked.has("lesson/pair"), "THE MAGICIAN completes ARCANE BOLT's pair")
	ArenaLessonView.on_pick(a, 0, 1)
	assert_true(st.profile.talked.has("lesson/evolve"), "BLIZZARD is an evolution")
	assert_false((st.lessons as Lessons).wants(0, Lessons.REDRAW))
	assert_true((st.lessons as Lessons).wants(1, Lessons.REDRAW), "the other seat of the book still wants it this run")
	_free(a)


func test_a_guest_writes_only_its_guest_book() -> void:
	var a := _arena()
	var st := _seat(a, {2: 1}, false)
	a.vp[2] = _row(2, Vector2(100, 100))
	ArenaLessonView.on_pick(a, 2, Upgrades.REDRAW_INPUT)
	assert_true(ArenaLessonView._guest_books[1].learned.has(Lessons.REDRAW), "the guest book of her device learns it")
	assert_eq(st.profile.talked.size(), 0, "nothing goes into the profile")
	_free(a)
	assert_false(ArenaLessonView._guest_books.has(1), "the test put the launch's guest books back")


func test_a_shown_key_is_written_once_per_run_and_book() -> void:
	var a := _arena()
	var pr := Profile.new()
	pr.talked[Lessons.shown_key(Lessons.REVIVE, 1)] = true # shown in one run before this one
	var st := _seat(a, {0: G.DEV_KBM, 1: G.DEV_KB2, 3: 1}, true, pr)
	a.vp[0] = _row(0, Vector2(100, 150))
	a.vp[1] = _row(1, Vector2(380, 150))
	a.vp[2] = _row(2, Vector2(240, 150), false)
	a.vp[3] = _row(3, Vector2(240, 230))
	_step(a, 3.0)
	assert_true((st.lessons as Lessons).shows(0, Lessons.REVIVE) >= 1 and (st.lessons as Lessons).shows(1, Lessons.REVIVE) >= 1)
	assert_true(st.profile.talked.has(Lessons.shown_key(Lessons.REVIVE, 2)), "shown in a second run")
	assert_false(st.profile.talked.has(Lessons.shown_key(Lessons.REVIVE, 3)), "once per run for the shared book")
	_free(a)


func test_a_call_a_paid_altar_and_a_risen_ring_are_learned() -> void:
	var a := _arena()
	var st := _seat(a, {0: G.DEV_KBM, 1: 0}, true)
	a.vp[0] = _row(0, Vector2(100, 150), true, {"gold": 80})
	a.vp[1] = _row(1, Vector2(300, 150), false)
	PlayerInput.bomb_counts[0] = 3
	_step(a, 0.2)
	PlayerInput.bomb_counts[0] = 4
	_step(a, DT)
	assert_true(st.profile.talked.has("lesson/call"), "her nova pressed while down is a call")
	# Gold falling beside a solo altar (the altar leaves the snapshot the moment it is paid).
	a.vsh = [[Gamble.SOLO, 105.0, 150.0, 20.0, 0.9, 60, 0]]
	_step(a, DT)
	a.vsh = []
	a.vp[0].gold = 20
	_step(a, DT)
	assert_true(st.profile.talked.has("lesson/shrine"), "her gold fell on the altar")
	# Standing in her ring while it rises.
	a.vp[0].pos = Vector2(290, 150)
	_step(a, DT)
	for i in 40:
		a.vp[1].revive = float(a.vp[1].revive) + 0.01
		_step(a, DT)
	assert_true(st.profile.talked.has("lesson/revive"), "half a second inside a rising ring")
	_free(a)


# ================================================== THE CLOCK AND THE STEP ===

func test_a_pause_or_the_end_stands_the_clock_and_draws_nothing() -> void:
	for flag: String in ["paused", "game_over", "victory"]:
		var a := _arena()
		var st := _four(a)
		var lessons: Lessons = st.lessons
		_step(a, Lessons.START_AFTER + 1.5)
		assert_false(_world_mark(st, Lessons.REVIVE).is_empty(), "the revive mark is up")
		var clock := float(st.clock)
		var spent := lessons.shown_for(0, Lessons.REVIVE)
		a.set(flag, true)
		_step(a, 1.0)
		assert_eq(float(st.clock), clock, "%s: the lesson clock stands" % flag)
		assert_eq((st.draw.world as Array).size(), 0, "%s: no world mark is drawn" % flag)
		assert_eq(lessons.shown_for(0, Lessons.REVIVE), spent, "%s: the show's life does not run" % flag)
		a.set(flag, false)
		_step(a, DT)
		assert_near(float(st.clock), clock + DT, 0.0001, "%s: the clock goes on from where it stood" % flag)
		assert_false(_world_mark(st, Lessons.REVIVE).is_empty(), "%s over: the mark is back" % flag)
		_free(a)


func test_the_step_runs_once_for_each_new_time() -> void:
	var a := _arena()
	var st := _four(a)
	_step(a, Lessons.START_AFTER + 1.5)
	assert_false(_world_mark(st, Lessons.REVIVE).is_empty())
	var clock := float(st.clock)
	# A friend steps into P3's ring; another hook at the same a.time keeps what this frame's step kept.
	a.vp[3].pos = Vector2(240, 160)
	ArenaLessonView._lesson_step(a)
	assert_false(_world_mark(st, Lessons.REVIVE).is_empty(), "a second hook in the same frame does not step again")
	assert_eq(float(st.clock), clock)
	_step(a, DT)
	assert_true(_world_mark(st, Lessons.REVIVE).is_empty(), "the next frame sees her inside the ring")
	_free(a)


# =================================================== PLACES AND BANDS ===

## The revive mark's place for a fallen P3 at `fallen` with P1 standing at `friend`, after its wait.
func _revive_place(a: Arena, fallen: Vector2, friend: Vector2) -> Dictionary:
	var st := _seat(a, {0: G.DEV_KBM, 2: 0})
	a.vp[0] = _row(0, friend)
	a.vp[2] = _row(2, fallen, false)
	_step(a, Lessons.START_AFTER + 1.1)
	return _world_mark(st, Lessons.REVIVE)


func test_a_banner_keeps_world_marks_off_its_band() -> void:
	var a := _arena()
	var m := _revive_place(a, Vector2(240, 90), Vector2(100, 220))
	assert_eq(int(m.place), 0, "no banner: UNDER her ring")
	assert_true(((m.tries as Array)[0] as Rect2).intersects(ArenaLessonView.BANNER_BAND), "UNDER lies in the banner's band")
	_free(a)
	var b := _arena()
	b.banner.t = 2.0
	m = _revive_place(b, Vector2(240, 90), Vector2(100, 220))
	assert_eq(int(m.place), 1, "a banner up: OVER her ring")
	_free(b)


func test_a_boss_keeps_world_marks_off_the_foot() -> void:
	var a := _arena()
	var m := _revive_place(a, Vector2(100, 215), Vector2(300, 120))
	assert_eq(int(m.place), 0, "no boss: UNDER her ring, clear of the pill")
	var under: Rect2 = (m.tries as Array)[0]
	assert_true(under.end.y > ArenaLessonView.FOOT_Y_BOSS, "UNDER reaches the boss bar's rows")
	_free(a)
	var b := _arena()
	b.boss_f = 1.0
	m = _revive_place(b, Vector2(100, 215), Vector2(300, 120))
	assert_eq(int(m.place), 1, "a boss up: the foot's whole width is kept clear, OVER her ring")
	_free(b)


func test_on_a_phone_world_marks_keep_off_the_sticks() -> void:
	var a := _arena()
	var m := _revive_place(a, Vector2(60, 170), Vector2(300, 120))
	assert_eq(int(m.place), 0, "keys: UNDER her ring")
	_free(a)
	var b := _arena()
	G.touch_active = true
	m = _revive_place(b, Vector2(60, 170), Vector2(300, 120))
	assert_true(((m.tries as Array)[0] as Rect2).intersects(ArenaLessonView.STICK_CORNERS[0]))
	assert_eq(int(m.place), 1, "touch: the left stick's corner is kept clear, OVER her ring")
	_free(b)


func test_no_more_than_world_max_marks_with_words() -> void:
	var a := _arena()
	var st := _seat(a, {0: G.DEV_KBM, 1: G.DEV_KB2, 2: 0, 3: 1})
	a.vp[0] = _row(0, Vector2(80, 120))
	a.vp[1] = _row(1, Vector2(400, 120))
	a.vp[2] = _row(2, Vector2(160, 200), false)
	a.vp[3] = _row(3, Vector2(320, 200), false)
	_step(a, Lessons.START_AFTER + 3.2)
	var lessons: Lessons = st.lessons
	# Two revives, two calls and two moves are running; three are drawn, in Lessons.ORDER then by slot.
	assert_true(lessons.showing(3, Lessons.CALL) and lessons.showing(0, Lessons.MOVE) and lessons.showing(1, Lessons.MOVE))
	assert_eq((st.draw.world as Array).size(), Lessons.WORLD_MAX, "at most WORLD_MAX marks at once")
	var drawn: Array = []
	for m: Dictionary in st.draw.world:
		drawn.append("%s/%d" % [m.id, int(m.order)])
	assert_eq(drawn, ["revive/2", "revive/3", "call/2"])
	assert_eq(lessons.shown_for(3, Lessons.CALL), 0.0, "a mark left out spends no life")
	assert_eq(lessons.shown_for(0, Lessons.MOVE), 0.0)
	_free(a)


# ======================================================== SEAT LESSONS ===

func test_the_skill_plate_outlasts_a_thinning_crowd_by_skill_gone() -> void:
	var a := _arena()
	var st := _priest(a, 2)
	_step(a, Lessons.SKILL_AFTER + 0.6)
	assert_true((st.draw.plates as Dictionary).has(2))
	a.ve = {}
	_step(a, Lessons.SKILL_GONE - 0.2)
	assert_true((st.draw.plates as Dictionary).has(2), "the crowd thinned for less than SKILL_GONE: still up")
	_step(a, 0.3)
	assert_false((st.draw.plates as Dictionary).has(2), "gone for SKILL_GONE: it ends")
	assert_false((st.lessons as Lessons).showing(2, &"sanctuary"))
	_free(a)


func test_a_seal_ends_the_skill_plate_at_once() -> void:
	var a := _arena()
	var st := _priest(a, 2)
	_step(a, Lessons.SKILL_AFTER + 0.6)
	assert_true((st.draw.plates as Dictionary).has(2))
	a.fates = PackedFloat32Array([5.0, 0.0])
	_step(a, DT)
	assert_false((st.draw.plates as Dictionary).has(2), "her skill is sealed: no plate")
	assert_false((st.lessons as Lessons).showing(2, &"sanctuary"), "and no grace")
	_free(a)


func test_the_plate_draws_under_what_the_hud_paints_after_it() -> void:
	var a := _arena()
	a.hud = Node2D.new()
	var st := _priest(a, 1)
	_step(a, Lessons.SKILL_AFTER + 0.6)
	assert_true((st.draw.plates as Dictionary).has(1))
	ArenaLessonView._plate_layers(a, st)
	var n: Node2D = st.layers[1]
	assert_eq(n.get_parent(), a.hud, "a layer of its own under the HUD")
	assert_true(n.show_behind_parent, "drawn behind the HUD's own drawing: under the bets, banners, tabs and flash")
	assert_true(n.visible)
	assert_near(n.modulate.a, float(st.draw.plates[1].alpha), 0.0001)
	_free(a)


## Seat 0 on the keyboard at (240, 148) with a draw waiting and her tray shut, her tab up.
func _cards(a: Arena) -> Dictionary:
	var st := _seat(a, {0: G.DEV_KBM})
	a.vp[0] = _row(0, Vector2(240, 148), true, {"draws": 1, "choices": [Upgrades.POWER, Upgrades.SWIFT, Upgrades.QUICK] as Array[int]})
	return st


func test_the_cards_button_is_never_drawn_over_another_wizard() -> void:
	var a := _arena()
	var st := _cards(a)
	a.vp[1] = _row(1, Vector2(262, 140))
	_step(a, Lessons.START_AFTER + 4.1)
	var lessons: Lessons = st.lessons
	assert_true(ArenaLessonView._cards_key_rect(a, 0).intersects(ArenaTrayArt.wizard_body_at(a._on_screen(a.vp[1].pos))))
	assert_true(lessons.showing(0, Lessons.CARDS), "the show runs")
	assert_false((st.draw.cards as Dictionary).has(0), "but its button is not drawn over P2")
	assert_eq(lessons.shown_for(0, Lessons.CARDS), 0.0, "and its life does not run")
	a.vp[1].pos = Vector2(400, 220)
	_step(a, DT)
	assert_true((st.draw.cards as Dictionary).has(0), "P2 walked off: the button is drawn")
	_free(a)


func test_the_cards_lesson_waits_out_a_respite() -> void:
	var a := _arena()
	var st := _cards(a)
	a.lull_left = 5.0
	_step(a, Lessons.START_AFTER + 4.5)
	var lessons: Lessons = st.lessons
	assert_false(lessons.showing(0, Lessons.CARDS), "a respite opens the tray by itself: no cards lesson")
	assert_false((st.draw.cards as Dictionary).has(0))
	a.lull_left = 0.0
	_step(a, 4.1)
	assert_true(lessons.showing(0, Lessons.CARDS), "after the respite it is taught")
	_free(a)


func test_a_taught_altar_moves_its_label_and_with_no_place_keeps_todays() -> void:
	var a := _arena()
	var st := _seat(a, {0: G.DEV_KBM})
	a.vp[0] = _row(0, Vector2(200, 180), true, {"gold": 100})
	var r: Array = [Gamble.SOLO, 260.0, 180.0, 20.0, 0.0, 60, 0]
	a.vsh = [r]
	_step(a, Lessons.START_AFTER + 1.1)
	var lessons: Lessons = st.lessons
	assert_true(lessons.showing(0, Lessons.SHRINE))
	assert_true(ArenaLessonView.shrine_taught(a, r), "taught: the lessons draw its label")
	assert_eq(st.draw.altars[Lessons.altar_key(r)], ["BET 60G", "STAND HERE"] as Array[String])
	# She walks under its label: no free place, today's label is drawn and the show waits.
	a.vp[0].pos = Vector2(262, 160)
	_step(a, DT)
	var spent := lessons.shown_for(0, Lessons.SHRINE)
	_step(a, 0.2)
	assert_true(lessons.showing(0, Lessons.SHRINE), "she is still near and off it")
	assert_false(ArenaLessonView.shrine_taught(a, r), "no free place: today's label")
	assert_eq(lessons.shown_for(0, Lessons.SHRINE), spent, "and its life does not run")
	_free(a)


func test_a_hand_that_just_turned_over_picks_no_form_until_it_can_be_read() -> void:
	var a := _arena()
	var st := _seat(a, {0: G.DEV_KBM})
	a.vp[0] = _row(0, Vector2(240, 200))
	_step(a, Lessons.START_AFTER + 0.1)
	_open_tray(a, 0, [Upgrades.POWER, Upgrades.SWIFT, Upgrades.W_FIRE] as Array[int], 5)
	a._tray_dealt[0] = [5, a.time, 7, true] # dealt while her tray was shown: its rows turn over now
	_step(a, a.TRAY_FLIP + a.TRAY_READ - 3.0 * DT)
	assert_false((st.forms as Dictionary).has(0), "the rows are still turning: no form")
	_step(a, 4.0 * DT)
	assert_eq(st.forms.get(0, []), [5, Lessons.REDRAW], "readable: Form R is picked for this hand")
	_free(a)


func test_the_pip_frame_blinks() -> void:
	var a := _arena()
	var st := _hand(a, G.DEV_KBM, [Upgrades.SWIFT, Upgrades.QUICK, Upgrades.W_FIRE] as Array[int],
		{"spells": [[Upgrades.W_FROST, 1], [Upgrades.W_ARCANE, 3]]})
	_step(a, Lessons.START_AFTER + 1.2)
	var lessons: Lessons = st.lessons
	var lit := {}
	for i in 60:
		_step(a, DT)
		var t := lessons.shown_for(0, Lessons.PAIR)
		var on := not ArenaLessonView._lit_pips(a, 0).is_empty()
		var half := int(t / ArenaLessonView.PIP_BLINK) % 2 == 0
		assert_eq(on, half, "at %.3f s drawn the frame is %s" % [t, "on" if half else "off"])
		lit[on] = true
	assert_eq(lit.size(), 2, "it was seen both on and off")
	_free(a)


# ======================================================= WHAT IS LEARNED ===

func test_a_nova_pressed_while_standing_is_no_call() -> void:
	var a := _arena()
	var st := _seat(a, {0: G.DEV_KBM})
	a.vp[0] = _row(0, Vector2(100, 150))
	a.vp[1] = _row(1, Vector2(300, 150), false)
	PlayerInput.bomb_counts[G.DEV_KBM] = 3
	_step(a, 0.2)
	PlayerInput.bomb_counts[G.DEV_KBM] = 4
	_step(a, DT)
	assert_false(st.profile.talked.has("lesson/call"), "a nova while she stands calls nobody")
	assert_true((st.lessons as Lessons).wants(0, Lessons.CALL))
	_free(a)


# ================================================= THE BUTTON'S WIDTH ===

func test_every_layout_measures_the_width_the_button_draws() -> void:
	var a := _arena()
	var was_last := PlayerInput.last_device
	PlayerInput.last_device = PlayerInput.NO_DEVICE # nobody has pressed: the table's family is the keyboard's
	_seat(a, {0: G.DEV_KBM, 1: G.DEV_KB2, 2: 0})
	for s in 4:
		a.vp[s] = _row(s, Vector2(100 + 80 * s, 150)) # slot 3 is remote: the table's family
	for touch: bool in [false, true]:
		G.touch_active = touch
		# The keyboard and mouse, and a remote seat, read as touch on a phone; keyboard seat 2 and a pad never do.
		var keys := Glyphs.TOUCH if touch else Glyphs.KEYBOARD
		var fams: Array[int] = [keys, Glyphs.KEYBOARD2, Glyphs.XBOX, keys]
		for s in 4:
			assert_eq(Glyphs.seat_family(s), fams[s], "slot %d's family, touch %s" % [s, touch])
			for action: StringName in Glyphs.ACTIONS:
				assert_eq(ArenaLessonView._button_w(a, action, s), Glyphs.width(action, fams[s]),
					"%s for slot %d is measured on the Glyphs picture draw_button draws" % [action, s])
	G.touch_active = false
	PlayerInput.last_device = was_last
	assert_eq(ArenaLessonView._button_w(a, &"card1", 2), Glyphs.width(&"card1", Glyphs.XBOX), "a pad's X, as the tray row shows")
	# The plate's words follow the button: RB leaves room for the long words, SPACE does not.
	assert_eq(ArenaLessonView._plate_words(a, &"sanctuary", ArenaLessonView._button_w(a, &"nova", 2)), "SANCTUARY HEALS")
	assert_eq(ArenaLessonView._plate_words(a, &"sanctuary", ArenaLessonView._button_w(a, &"nova", 0)), "SANCTUARY")
	# A wider picture moves the words or drops the layout, never covers.
	assert_eq(ArenaLessonView._plate_words(a, &"sanctuary", 40), "SANCTUARY")
	assert_eq(ArenaLessonView._plate_words(a, &"sanctuary", 60), "", "no words fit: the plate is not drawn")
	assert_true(ArenaLessonView.form_end(Lessons.REDRAW, 1.0, 40, 0, 2, 2) > 1.0 + 103.0 - 3.0, "Form R beside a 40 px button does not fit")
	_free(a)
