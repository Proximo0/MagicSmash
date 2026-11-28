extends TestCase
## The first-run lessons' pure rule (game/logic/lessons.gd): books, shows, triggers, pairs, signals, places, words.

const DT := 1.0 / 60.0


func _row(slot: int, pos: Vector2, alive: bool = true, extra: Dictionary = {}) -> Dictionary:
	var r := {"slot": slot, "pos": pos, "alive": alive, "down": not alive, "ai": false, "gold": 0, "bombs": 0,
		"revive": 0.0}
	r.merge(extra, true)
	return r


func _drawable(s: String) -> bool:
	for ch: String in s:
		if not PixelFont.GLYPHS.has(ch):
			return false
	return true


## Ticks a show of `id` from `t0` to `t1` with the trigger on, drawing it every frame when `drawn`. Returns the
## clock at the first frame the show ran (-1 if it never did).
func _run(l: Lessons, slot: int, id: StringName, subject: int, t0: float, t1: float, drawn: bool) -> float:
	var first := -1.0
	var t := t0
	while t <= t1 + 0.00001:
		if l.show_tick(slot, id, subject, t, true):
			if first < 0.0:
				first = t
			if drawn:
				l.show_drawn(slot, id, subject, t, DT)
		t += DT
	return first


# ================================================================ BOOKS ===

func test_the_keys_of_a_book() -> void:
	assert_eq(Lessons.learned_key(Lessons.REVIVE), "lesson/revive")
	assert_eq(Lessons.shown_key(Lessons.PAIR, 2), "lesson/pair@2")


func test_a_profile_book_reads_its_lesson_keys_and_leaves_other_keys_alone() -> void:
	var talked := {"lesson/redraw": true, "lesson/shrine@2": true, "lesson/shrine@1": true, "2/first": true,
		"lesson/zap": true, "lesson/zap@3": true, "lesson/banish@x": true}
	var b := Lessons.profile_book(talked, 0, 0, {})
	assert_eq((b.learned as Dictionary).keys(), [Lessons.REDRAW], "only the known lesson is learned")
	assert_eq(int(b.shown.get(Lessons.SHRINE, 0)), 2, "the highest run count is kept")
	assert_false((b.shown as Dictionary).has(&"zap"), "a lesson a newer build has is left alone")
	assert_false((b.shown as Dictionary).has(Lessons.BANISH), "a key with no count is left alone")
	assert_true(talked.has("2/first") and talked.size() == 7, "the profile's keys are not touched")


func test_a_profile_book_spares_what_the_profile_has_done() -> void:
	assert_eq((Lessons.profile_book({}, 0, 1, {}).learned as Dictionary).keys(), [Lessons.REVIVE])
	for deed: String in ["EVOLVE", "EVO_ARCANE"]:
		var b := Lessons.profile_book({}, 0, 0, {deed: true})
		assert_true(b.learned.has(Lessons.PAIR) and b.learned.has(Lessons.EVOLVE), deed + " spares the pair lessons")
		assert_eq((b.learned as Dictionary).size(), 2)
	assert_eq((Lessons.profile_book({}, 0, 0, {"JACKPOT": true}).learned as Dictionary).keys(), [Lessons.SHRINE])
	assert_eq((Lessons.profile_book({}, 0, 0, {"BLESSED": true}).learned as Dictionary).keys(), [Lessons.FATE])
	assert_eq((Lessons.profile_book({}, 0, 0, {"CURSED": true}).learned as Dictionary).keys(), [Lessons.FATE])
	assert_eq((Lessons.profile_book({}, 0, 0, {"LICH": true}).learned as Dictionary).size(), 0, "another deed spares nothing")
	var one := Lessons.profile_book({}, 1, 0, {})
	assert_eq((one.learned as Dictionary).size(), 2, "one run spares cards and move only")
	assert_true(one.learned.has(Lessons.CARDS) and one.learned.has(Lessons.MOVE))
	var veteran := Lessons.profile_book({}, Lessons.VETERAN_RUNS, 0, {})
	assert_eq((veteran.learned as Dictionary).size(), 15, "a veteran is spared every lesson")
	var almost := Lessons.profile_book({}, Lessons.VETERAN_RUNS - 1, 0, {})
	assert_eq((almost.learned as Dictionary).size(), 2)


func test_a_lesson_shown_in_three_runs_retires() -> void:
	var b := Lessons.profile_book({Lessons.shown_key(Lessons.CALL, 3): true, Lessons.shown_key(Lessons.MOVE, 2): true},
		0, 0, {})
	var l := Lessons.new({0: b})
	assert_false(l.wants(0, Lessons.CALL), "three runs shown and never done: retired")
	assert_true(l.wants(0, Lessons.MOVE), "two runs shown: still taught")
	assert_false(l.show_tick(0, Lessons.CALL, 0, 0.0, true))
	assert_false(l.show_tick(0, Lessons.CALL, 0, 100.0, true), "a retired lesson never starts")


func test_an_empty_book_wants_every_lesson() -> void:
	var l := Lessons.new({1: Lessons.empty_book()})
	for id: StringName in Lessons.all_ids():
		assert_true(l.wants(1, id), "an empty book wants %s" % id)
	assert_false(l.wants(2, Lessons.REVIVE), "a slot with no book wants nothing")


func test_all_ids_are_the_ten_lessons_and_the_five_skills() -> void:
	var ids := Lessons.all_ids()
	assert_eq(ids.size(), 15)
	var seen := {}
	for id: StringName in ids:
		seen[id] = true
		assert_true(Lessons.DATA.has(id), "%s has its row in DATA" % id)
	assert_eq(seen.size(), 15, "the ids are distinct")
	assert_eq(Lessons.DATA.size(), 15)
	assert_eq(Lessons.SKILL_IDS.size(), Classes.skill_count())
	for s in Classes.skill_count():
		assert_eq(Lessons.SKILL_IDS[s], StringName(Classes.skill_key(s)))


# ================================================================ SHOWS ===

func test_a_show_waits_its_wait_and_not_a_frame_less() -> void:
	var l := Lessons.new({0: Lessons.empty_book()})
	var wait: float = Lessons.DATA[Lessons.REVIVE][0]
	var t := 0.0
	var n := roundi(wait / DT)
	for i in n:
		assert_false(l.show_tick(0, Lessons.REVIVE, 3, t, true), "a frame before its wait, at %.3f" % t)
		t = (i + 1) * DT
	assert_true(l.show_tick(0, Lessons.REVIVE, 3, n * DT, true), "it starts once its trigger has held for its wait")


func test_a_show_lasts_its_life_of_drawn_frames_only() -> void:
	var l := Lessons.new({0: Lessons.empty_book()})
	var life: float = Lessons.DATA[Lessons.CALL][1]
	assert_true(_run(l, 0, Lessons.CALL, 0, 0.0, 2.0, false) >= 0.0)
	# Ten seconds not drawn spend nothing.
	_run(l, 0, Lessons.CALL, 0, 2.0, 12.0, false)
	assert_true(l.showing(0, Lessons.CALL), "frames not drawn do not spend its life")
	var t := 12.0
	var drawn := 0.0
	while l.show_tick(0, Lessons.CALL, 0, t, true):
		l.show_drawn(0, Lessons.CALL, 0, t, DT)
		drawn += DT
		t += DT
		if drawn > life + 1.0:
			break
	assert_near(drawn, life, DT * 1.5, "it lasts its life of drawn frames")
	assert_false(l.showing(0, Lessons.CALL))


func test_a_show_rests_its_rest_after_it_ends() -> void:
	var l := Lessons.new({0: Lessons.empty_book()})
	var row: Array = Lessons.DATA[Lessons.SHRINE]
	var t := 0.0
	while not l.show_tick(0, Lessons.SHRINE, 7, t, true):
		t += DT
	# Its life is spent: it ends with the trigger still on.
	l.show_drawn(0, Lessons.SHRINE, 7, t, float(row[1]))
	assert_false(l.showing(0, Lessons.SHRINE))
	var ended := t
	t += DT
	while t < ended + float(row[2]) - DT / 2.0:
		assert_false(l.show_tick(0, Lessons.SHRINE, 7, t, true), "it rests at %.2f" % (t - ended))
		t += DT
	assert_true(l.show_tick(0, Lessons.SHRINE, 7, ended + float(row[2]), true), "it returns after its rest")


## The rest is the seat's (Contract 3: "since that seat's last show of that lesson ended"): a second fallen wizard
## who falls the frame after the first one's show ended waits it out too.
func test_the_rest_is_the_seats_not_the_subjects() -> void:
	var l := Lessons.new({0: Lessons.empty_book()})
	var row: Array = Lessons.DATA[Lessons.REVIVE] # wait 1, life 10, rest 8
	var t := 0.0
	while not l.show_tick(0, Lessons.REVIVE, 2, t, true):
		t += DT
	l.show_drawn(0, Lessons.REVIVE, 2, t, float(row[1])) # its life spent: it ends
	assert_false(l.showing(0, Lessons.REVIVE))
	var ended := t
	l.show_tick(0, Lessons.REVIVE, 2, t + DT, false) # she rose
	t = ended + DT
	var started := -1.0
	while t < ended + float(row[2]) + float(row[0]) + 1.0:
		if l.show_tick(0, Lessons.REVIVE, 3, t, true):
			started = t
			break
		t += DT
	assert_true(started >= 0.0, "it shows at last")
	assert_true(started >= ended + float(row[2]) - DT / 2.0,
		"the seat's rest of %.1f s since her last revive show ended: started %.2f s after it" % [row[2], started - ended])
	# Another seat's rest is her own: slot 1 has shown nothing, so her show of the same fall starts after its wait.
	l.add_seat(1, Lessons.empty_book())
	assert_true(_run(l, 1, Lessons.REVIVE, 3, ended + DT, ended + float(row[0]) + 0.1, false) >= 0.0)
	# A show still running never holds back another subject: two falls side by side.
	var m := Lessons.new({0: Lessons.empty_book()})
	assert_true(_run(m, 0, Lessons.REVIVE, 2, 0.0, 1.1, false) >= 0.0)
	assert_true(_run(m, 0, Lessons.REVIVE, 3, 1.2, 2.3, false) >= 0.0, "a second fall while the first still shows")


func test_a_show_with_no_rest_never_returns_for_its_subject() -> void:
	var l := Lessons.new({0: Lessons.empty_book()})
	var t := _run(l, 0, Lessons.REDRAW, 41, 0.0, 2.0, true)
	assert_true(t >= 0.0)
	assert_false(l.show_tick(0, Lessons.REDRAW, 41, 2.1, false), "the hand changed")
	assert_false(_run(l, 0, Lessons.REDRAW, 41, 2.2, 60.0, false) >= 0.0, "never again for the same hand")
	assert_true(_run(l, 0, Lessons.REDRAW, 42, 60.0, 62.0, false) >= 0.0, "a new hand gets it")


func test_a_show_ends_the_frame_its_trigger_turns_false() -> void:
	var l := Lessons.new({0: Lessons.empty_book()})
	_run(l, 0, Lessons.REVIVE, 2, 0.0, 1.5, true)
	assert_true(l.showing(0, Lessons.REVIVE))
	assert_false(l.show_tick(0, Lessons.REVIVE, 2, 1.6, false))
	assert_false(l.showing(0, Lessons.REVIVE))
	assert_eq(l.shown_for(0, Lessons.REVIVE), 0.0)


func test_a_show_is_counted_once_at_its_counted_time() -> void:
	var l := Lessons.new({0: Lessons.empty_book()})
	var t := 0.0
	while not l.show_tick(0, Lessons.REVIVE, 1, t, true):
		t += DT
	var drawn := 0.0
	while drawn < Lessons.COUNTED_AFTER - DT * 1.5:
		l.show_drawn(0, Lessons.REVIVE, 1, t, DT)
		drawn += DT
		assert_eq(l.shows(0, Lessons.REVIVE), 0, "not counted at %.3f s drawn" % drawn)
	assert_eq(l.take_fresh(), [])
	l.show_drawn(0, Lessons.REVIVE, 1, t, DT)
	l.show_drawn(0, Lessons.REVIVE, 1, t, DT)
	assert_eq(l.shows(0, Lessons.REVIVE), 1)
	assert_eq(l.take_fresh(), [["shown", 0, Lessons.REVIVE]], "the first count queues one shown")
	for i in 30:
		l.show_drawn(0, Lessons.REVIVE, 1, t, DT)
	assert_eq(l.shows(0, Lessons.REVIVE), 1, "counted once")
	assert_eq(l.take_fresh(), [])
	assert_true(l.shown_for(0, Lessons.REVIVE) > Lessons.COUNTED_AFTER)


func test_the_runs_cap_stops_a_new_show_and_never_a_running_one() -> void:
	var l := Lessons.new({0: Lessons.empty_book()})
	var cap: int = Lessons.DATA[Lessons.MOVE][3]
	assert_eq(cap, 1)
	assert_true(_run(l, 0, Lessons.MOVE, 0, 0.0, 4.0, true) >= 0.0)
	assert_eq(l.shows(0, Lessons.MOVE), 1)
	assert_true(l.show_tick(0, Lessons.MOVE, 0, 4.1, true), "the running show goes on past the cap")
	assert_true(l.wants(0, Lessons.MOVE), "it is still wanted while it runs")
	l.show_tick(0, Lessons.MOVE, 0, 4.2, false)
	assert_false(l.wants(0, Lessons.MOVE), "the cap is reached")
	assert_false(_run(l, 0, Lessons.MOVE, 1, 5.0, 20.0, false) >= 0.0, "a new subject does not start past the cap")


func test_two_subjects_run_side_by_side_and_share_the_cap() -> void:
	var l := Lessons.new({0: Lessons.empty_book()})
	var t := 0.0
	var a_on := false
	var b_on := false
	while t < 2.0:
		a_on = l.show_tick(0, Lessons.REVIVE, 1, t, true)
		b_on = l.show_tick(0, Lessons.REVIVE, 2, t, true)
		if a_on:
			l.show_drawn(0, Lessons.REVIVE, 1, t, DT)
		if b_on:
			l.show_drawn(0, Lessons.REVIVE, 2, t, DT)
		t += DT
	assert_true(a_on and b_on, "two fallen wizards: two shows at once")
	assert_eq(l.shows(0, Lessons.REVIVE), 2, "each counts toward the cap")
	assert_eq(l.take_fresh(), [["shown", 0, Lessons.REVIVE]], "one shown for the run")
	l.show_tick(0, Lessons.REVIVE, 1, t, false)
	l.show_tick(0, Lessons.REVIVE, 2, t, false)
	# One count left (cap 3): two new subjects at once, after the seat's rest, only one starts.
	var started := 0
	var c_on := false
	var d_on := false
	t += float(Lessons.DATA[Lessons.REVIVE][2]) + 0.1
	var t_end := t + 2.0
	while t < t_end:
		c_on = l.show_tick(0, Lessons.REVIVE, 3, t, true)
		d_on = l.show_tick(0, Lessons.REVIVE, 4, t, true)
		t += DT
	started = int(c_on) + int(d_on)
	assert_eq(started, 1, "with one count left only one of them starts")


func test_learning_ends_a_show_and_leaves_another_slot_wanting() -> void:
	var book := Lessons.empty_book()
	var l := Lessons.new({0: book, 1: book})
	_run(l, 0, Lessons.CALL, 0, 0.0, 3.0, false)
	assert_true(l.showing(0, Lessons.CALL))
	l.learn(0, Lessons.CALL)
	assert_false(l.showing(0, Lessons.CALL), "learning ends the show")
	assert_false(l.wants(0, Lessons.CALL))
	assert_true(l.wants(1, Lessons.CALL), "the other seat of the same book still wants it this run")
	l.learn(0, Lessons.CALL)
	assert_eq(l.take_fresh(), [["learned", 0, Lessons.CALL]], "one learned, queued once")
	assert_eq(l.take_fresh(), [], "take_fresh empties the queue")
	assert_false(l.show_tick(0, Lessons.CALL, 0, 30.0, true), "a learned lesson never starts again")


# ============================================================= TRIGGERS ===

func test_the_revive_trigger() -> void:
	var f := _row(2, Vector2(100, 100), false)
	var far := _row(0, Vector2(200, 100))
	assert_true(Lessons.revive_on([f, far], f, 30.0), "nobody inside her ring")
	assert_true(Lessons.revive_on([f, _row(0, Vector2(140, 100))], f, 30.0), "a friend outside the ring does not stop it")
	assert_false(Lessons.revive_on([f, _row(0, Vector2(120, 100))], f, 30.0), "someone inside")
	assert_false(Lessons.revive_on([f, _row(1, Vector2(100, 129), true, {"ai": true})], f, 30.0), "an apprentice inside")
	assert_false(Lessons.revive_on([far], far, 30.0), "a standing row is not fallen")


func test_the_call_trigger() -> void:
	var me := _row(2, Vector2(100, 100), false)
	assert_true(Lessons.call_on([me, _row(0, Vector2(200, 100))], me, 30.0, 60.0, false))
	assert_false(Lessons.call_on([me, _row(0, Vector2(150, 100))], me, 30.0, 60.0, false), "a friend within the hold radius")
	assert_false(Lessons.call_on([me, _row(0, Vector2(200, 100))], me, 30.0, 60.0, true), "her nova is muted")
	assert_false(Lessons.call_on([me, _row(0, Vector2(200, 100), false)], me, 30.0, 60.0, false), "nobody stands anywhere")
	assert_false(Lessons.call_on([_row(0, Vector2(200, 100))], _row(1, Vector2(0, 0)), 30.0, 60.0, false), "she stands")
	assert_eq(Lessons.nearest_standing([me, _row(0, Vector2(300, 100)), _row(1, Vector2(100, 160))], me.pos, 2),
		Vector2(100, 160))
	assert_eq(Lessons.nearest_standing([me], me.pos, 2), Vector2.INF)


func _altar(kind: int, at: Vector2, life: float, charge: float, cost: int, need: int) -> Array:
	return [kind, at.x, at.y, life, charge, cost, need]


func test_the_solo_altar_trigger() -> void:
	var r := _altar(Gamble.SOLO, Vector2(300, 200), 20.0, 0.0, 60, 0)
	var me := _row(0, Vector2(300, 260), true, {"gold": 60})
	assert_true(Lessons.shrine_on(me, r, Lessons.SHRINE_NEAR, 14.0))
	assert_false(Lessons.shrine_on(_row(0, Vector2(300, 260), true, {"gold": 59}), r, Lessons.SHRINE_NEAR, 14.0), "gold one short")
	assert_false(Lessons.shrine_on(me, _altar(Gamble.SOLO, Vector2(300, 200), 20.0, 0.2, 60, 0), Lessons.SHRINE_NEAR, 14.0), "charging")
	assert_false(Lessons.shrine_on(me, _altar(Gamble.SOLO, Vector2(300, 200), 3.9, 0.0, 60, 0), Lessons.SHRINE_NEAR, 14.0), "its last 4 s")
	assert_false(Lessons.shrine_on(_row(0, Vector2(305, 205), true, {"gold": 60}), r, Lessons.SHRINE_NEAR, 14.0), "standing on it")
	assert_false(Lessons.shrine_on(_row(0, Vector2(300, 321), true, {"gold": 60}), r, Lessons.SHRINE_NEAR, 14.0), "beyond 120 px")
	assert_false(Lessons.shrine_on(_row(0, Vector2(300, 260), false, {"gold": 60}), r, Lessons.SHRINE_NEAR, 14.0), "fallen")
	assert_false(Lessons.shrine_on(me, _altar(Gamble.TEAM, Vector2(300, 200), 20.0, 0.0, 60, 2), Lessons.SHRINE_NEAR, 14.0), "a team altar")


func test_the_team_altar_trigger() -> void:
	var r := _altar(Gamble.TEAM, Vector2(300, 200), 30.0, 0.3, 165, 1)
	assert_true(Lessons.fate_on(_row(0, Vector2(300, 260)), r, Lessons.SHRINE_NEAR, 14.0), "no gold still counts")
	assert_false(Lessons.fate_on(_row(0, Vector2(300, 260)), _altar(Gamble.TEAM, Vector2(300, 200), 30.0, 1.0, 165, 0),
		Lessons.SHRINE_NEAR, 14.0), "a full pot")
	assert_false(Lessons.fate_on(_row(0, Vector2(300, 210)), r, Lessons.SHRINE_NEAR, 14.0), "standing in it")
	assert_false(Lessons.fate_on(_row(0, Vector2(300, 260)), _altar(Gamble.TEAM, Vector2(300, 200), 3.0, 0.0, 165, 2),
		Lessons.SHRINE_NEAR, 14.0), "its last 4 s")
	assert_false(Lessons.fate_on(_row(0, Vector2(300, 260)), _altar(Gamble.SOLO, Vector2(300, 200), 30.0, 0.0, 60, 0),
		Lessons.SHRINE_NEAR, 14.0), "a solo altar")


func test_the_altar_lines() -> void:
	var solo := _altar(Gamble.SOLO, Vector2(0, 0), 20.0, 0.0, 60, 0)
	assert_eq(Lessons.altar_lines(solo, 3), ["BET 60G", "STAND HERE"] as Array[String])
	var team := _altar(Gamble.TEAM, Vector2(0, 0), 20.0, 0.0, 165, 2)
	assert_eq(Lessons.altar_lines(team, 2), ["SHARE 165G", "2 WIZARDS", "STAND HERE"] as Array[String])
	team[6] = 1
	assert_eq(Lessons.altar_lines(team, 4), ["SHARE 165G", "1 MORE", "STAND HERE"] as Array[String])
	team[6] = 0
	assert_eq(Lessons.altar_lines(team, 2), ["SHARE 165G", "STAND HERE"] as Array[String])
	team[6] = 1
	assert_eq(Lessons.altar_lines(team, 1), ["BET 165G", "STAND HERE"] as Array[String], "one human: no 1 MORE")
	assert_eq(PixelFont.text_width("BET 60G"), 41)
	assert_eq(PixelFont.text_width("STAND HERE"), 59)
	assert_eq(PixelFont.text_width("SHARE 165G"), 59)


func _foes(n: int, at: Vector2, d: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in n:
		out.append(at + Vector2.RIGHT.rotated(i * 0.7) * d)
	return out


func test_the_skill_trigger() -> void:
	var me := _row(3, Vector2(200, 200), true, {"bombs": 2})
	assert_true(Lessons.skill_on(me, _foes(6, me.pos, 99.9), false, false), "six foes within 100 px")
	assert_false(Lessons.skill_on(me, _foes(5, me.pos, 50.0), false, false), "five")
	assert_false(Lessons.skill_on(me, _foes(6, me.pos, 101.0), false, false), "six at 101 px")
	assert_false(Lessons.skill_on(me, _foes(8, me.pos, 50.0), false, true), "muted")
	assert_false(Lessons.skill_on(me, _foes(8, me.pos, 50.0), true, false), "sealed")
	assert_false(Lessons.skill_on(_row(3, me.pos, true, {"bombs": 0}), _foes(8, me.pos, 50.0), false, false), "no charge")
	assert_false(Lessons.skill_on(_row(3, me.pos, false, {"bombs": 2}), _foes(8, me.pos, 50.0), false, false), "fallen")


func test_the_hand_form() -> void:
	var all := {Lessons.EVOLVE: true, Lessons.PAIR: true, Lessons.REDRAW: true, Lessons.BANISH: true}
	var none := {}
	var three: Array[int] = [Upgrades.POWER, Upgrades.SWIFT, Upgrades.W_FIRE]
	var plain: Array[int] = [Lessons.NONE, Lessons.NONE, Lessons.NONE]
	var paired: Array[int] = [Lessons.NONE, Lessons.PAIRS, Lessons.NONE]
	var evo: Array[int] = [Lessons.EVOLVES, Lessons.PAIRS, Lessons.NONE]
	assert_eq(Lessons.hand_form(evo, three, 2, 2, all, none), Lessons.EVOLVE, "evolve first")
	assert_eq(Lessons.hand_form(paired, three, 2, 2, all, none), Lessons.PAIR, "pair before redraw and banish")
	assert_eq(Lessons.hand_form(paired, three, 2, 2, {Lessons.REDRAW: true}, none), &"", "a marked hand never gets redraw")
	assert_eq(Lessons.hand_form(paired, three, 2, 2, {Lessons.REDRAW: true, Lessons.BANISH: true}, none), Lessons.BANISH,
		"banish of an unmarked row")
	assert_eq(Lessons.hand_form(plain, three, 2, 2, all, none), Lessons.REDRAW, "a tie goes to redraw")
	assert_eq(Lessons.hand_form(plain, three, 2, 2, all, {Lessons.REDRAW: 1}), Lessons.BANISH, "then banish")
	assert_eq(Lessons.hand_form(plain, three, 2, 2, all, {Lessons.REDRAW: 1, Lessons.BANISH: 1}), Lessons.REDRAW)
	assert_eq(Lessons.hand_form(plain, three, 0, 2, all, none), Lessons.BANISH, "no redraws left")
	assert_eq(Lessons.hand_form(plain, three, 2, 0, all, {Lessons.REDRAW: 2}), Lessons.REDRAW, "no banishes left")
	var minors: Array[int] = [Upgrades.M_CUPS, Upgrades.M_SWORDS]
	var two: Array[int] = [Lessons.NONE, Lessons.NONE]
	assert_eq(Lessons.hand_form(two, minors, 0, 2, all, none), &"", "Minor Arcana only never get banish")
	assert_eq(Lessons.hand_form(two, minors, 2, 2, all, {Lessons.REDRAW: 3}), Lessons.REDRAW)
	assert_eq(Lessons.hand_form(plain, three, 2, 2, none, none), &"", "nothing wanted")
	var only_one: Array[int] = [Lessons.PAIRS, Lessons.NONE, Lessons.NONE]
	assert_eq(Lessons.hand_form(only_one, [Upgrades.QUICK, Upgrades.M_CUPS, Upgrades.M_WANDS] as Array[int], 2, 2,
		{Lessons.BANISH: true, Lessons.REDRAW: true}, none), &"", "the only bannable row is marked")


# ================================================================ PAIRS ===

func test_levels_of_an_evolved_spell() -> void:
	var lv := Lessons.levels_of([[Upgrades.W_ARCANE, Spells.MAX_LEVEL + 1], [Upgrades.W_FROST, 3]],
		[[Upgrades.QUICK, 2]])
	assert_eq(int(lv[Upgrades.W_ARCANE]), Spells.MAX_LEVEL)
	assert_eq(int(lv[Upgrades.E_ARCANE]), 1, "evolution id 1")
	assert_eq(int(lv[Upgrades.W_FROST]), 3)
	assert_eq(int(lv[Upgrades.QUICK]), 2)
	var lv2 := Lessons.levels_of([[Upgrades.W_ARCANE, Spells.MAX_LEVEL + 2]], [])
	assert_eq(int(lv2[Upgrades.W_ARCANE]), Spells.MAX_LEVEL)
	assert_eq(int(lv2.get(Upgrades.E_LODESTAR, 0)), 1, "evolution id 2")
	assert_false(lv2.has(Upgrades.E_ARCANE))


func test_the_row_mark_follows_pairs_with_for_a_new_profiles_pairs() -> void:
	var pairs := [[Upgrades.W_ARCANE, Upgrades.QUICK], [Upgrades.W_FROST, Upgrades.REGEN],
		[Upgrades.W_STORM, Upgrades.SWIFT], [Upgrades.W_STAR, Upgrades.WISDOM], [Upgrades.W_RUNE, Upgrades.MAGNET]]
	for pr: Array in pairs:
		var spell: int = pr[0]
		var arcana: int = pr[1]
		var holds_spell := Lessons.levels_of([[spell, 2]], [])
		assert_eq(Lessons.row_mark(holds_spell, arcana), Lessons.PAIRS, "%s dealt to the spell's holder" % Upgrades.key(arcana))
		assert_eq(Lessons.row_mark(holds_spell, arcana) == Lessons.PAIRS, Upgrades.pairs_with(holds_spell, arcana))
		var holds_arcana := Lessons.levels_of([], [[arcana, 1]])
		assert_eq(Lessons.row_mark(holds_arcana, spell), Lessons.PAIRS, "%s dealt to the arcana's holder" % Upgrades.key(spell))
		assert_eq(Lessons.row_mark(holds_arcana, spell) == Lessons.PAIRS, Upgrades.pairs_with(holds_arcana, spell))
		assert_eq(Lessons.row_mark({}, arcana), Lessons.NONE, "nothing held: no pair")
	assert_eq(Lessons.row_mark(Lessons.levels_of([[Upgrades.W_ARCANE, 5]], [[Upgrades.QUICK, 1]]), Upgrades.E_ARCANE),
		Lessons.EVOLVES)


## Every spell and arcana a new profile opens (Profile.OPENS "start"), but `but`.
func _new_profile_levels(but: int) -> Dictionary:
	var lv := {}
	for row: Array in Profile.OPENS:
		if row[0] != "start":
			continue
		for key: String in row[2]:
			for i in Upgrades.count():
				if Upgrades.key(i) == key and i != but:
					lv[i] = 1
	return lv


func test_rows_with_no_road_are_not_marked() -> void:
	# FIREBALL's roads: with THE TOWER (no start row) and GREEK FIRE with STRENGTH (a start row).
	var lv := _new_profile_levels(Upgrades.W_FIRE)
	assert_true(lv.size() >= 11, "the start rows were found")
	assert_eq(Lessons.row_mark(lv, Upgrades.W_FIRE), Lessons.PAIRS, "GREEK FIRE: FIREBALL to STRENGTH on a new profile")
	lv.erase(Upgrades.POWER)
	assert_eq(Lessons.row_mark(lv, Upgrades.W_FIRE), Lessons.NONE, "without STRENGTH, FIREBALL has no road on a new profile")
	var lv2 := _new_profile_levels(Upgrades.POWER)
	lv2.erase(Upgrades.W_FIRE)
	assert_eq(Lessons.row_mark(lv2, Upgrades.POWER), Lessons.NONE, "without FIREBALL, STRENGTH has no partner on a new profile")
	assert_eq(Lessons.row_mark({Upgrades.W_CLEAVE: 1}, Upgrades.POWER), Lessons.PAIRS, "STRENGTH to a knight with CLEAVE")
	# A road on the shelf (Upgrades.UNBUILT) is no road; none is left on it: LODESTAR (ARCANE BOLT with THE STAR) and
	# DIES IRAE (CHAIN LIGHTNING with JUDGEMENT) are built, so both are roads.
	assert_eq(Lessons.row_mark({Upgrades.STAR: 1}, Upgrades.W_ARCANE), Lessons.PAIRS, "THE STAR gives ARCANE BOLT LODESTAR")
	assert_eq(Lessons.row_mark({Upgrades.W_ARCANE: 1}, Upgrades.STAR), Lessons.PAIRS, "and ARCANE BOLT THE STAR")
	assert_eq(Lessons.row_mark({Upgrades.LIFE: 1}, Upgrades.W_STORM), Lessons.PAIRS, "JUDGEMENT gives CHAIN LIGHTNING DIES IRAE")
	assert_eq(Lessons.row_mark({Upgrades.W_ARCANE: 2, Upgrades.QUICK: 1}, Upgrades.QUICK), Lessons.NONE, "a row she holds")


func test_the_pair_partners() -> void:
	var lv := {Upgrades.W_ARCANE: 3, Upgrades.W_FROST: 1, Upgrades.REGEN: 1}
	assert_eq(Lessons.pair_partners(lv, Upgrades.QUICK), [Upgrades.W_ARCANE] as Array[int], "an arcana: its spell")
	assert_eq(Lessons.pair_partners(lv, Upgrades.W_STAR), [] as Array[int], "a spell whose arcana she lacks")
	var lv2 := {Upgrades.QUICK: 1, Upgrades.REGEN: 2}
	assert_eq(Lessons.pair_partners(lv2, Upgrades.W_FROST), [Upgrades.REGEN] as Array[int], "a spell: its arcana")
	var lv3 := {Upgrades.W_STORM: 5, Upgrades.SWIFT: 1}
	assert_eq(Lessons.pair_partners(lv3, Upgrades.E_STORM), [Upgrades.W_STORM, Upgrades.SWIFT] as Array[int],
		"an evolution: its spell and its arcana")


# ============================================================== SIGNALS ===

func test_revive_learning_needs_the_ring_to_rise() -> void:
	var f := _row(2, Vector2(100, 100), false, {"revive": 0.3})
	var me := _row(0, Vector2(110, 100))
	assert_true(Lessons.revive_learning(me, [f, me], {2: 0.1}, 30.0))
	assert_false(Lessons.revive_learning(me, [f, me], {2: 0.3}, 30.0), "not risen since her stay began")
	assert_false(Lessons.revive_learning(me, [f, me], {}, 30.0), "no stay")
	assert_false(Lessons.revive_learning(_row(0, Vector2(140, 100)), [f], {2: 0.1}, 30.0), "outside the ring")


func test_paying_a_solo_altar_and_a_rising_pot() -> void:
	var solo := _altar(Gamble.SOLO, Vector2(300, 200), 10.0, 0.9, 60, 0)
	var before := _row(0, Vector2(305, 200), true, {"gold": 80})
	var now := _row(0, Vector2(306, 200), true, {"gold": 20})
	assert_true(Lessons.paid_solo(before, now, [solo], 14.0))
	assert_false(Lessons.paid_solo(before, _row(0, Vector2(306, 200), true, {"gold": 80}), [solo], 14.0), "no gold fell")
	var far_b := _row(0, Vector2(100, 100), true, {"gold": 80})
	var far_n := _row(0, Vector2(100, 100), true, {"gold": 20})
	assert_false(Lessons.paid_solo(far_b, far_n, [solo], 14.0), "gold that fell far from any altar")
	var team_b := _altar(Gamble.TEAM, Vector2(300, 200), 20.0, 0.2, 165, 0)
	var team_n := _altar(Gamble.TEAM, Vector2(300, 200), 19.9, 0.25, 165, 0)
	var inside := _row(1, Vector2(305, 202))
	assert_true(Lessons.stood_in_rising_pot(inside, [team_b], [team_n], 14.0))
	assert_false(Lessons.stood_in_rising_pot(inside, [team_b], [team_b.duplicate()], 14.0), "a pot that waits")
	assert_false(Lessons.stood_in_rising_pot(_row(1, Vector2(330, 200)), [team_b], [team_n], 14.0), "standing outside")


func test_the_skill_used() -> void:
	assert_true(Lessons.skill_used({"bombs": 2}, {"bombs": 1}))
	assert_false(Lessons.skill_used({"bombs": 1}, {"bombs": 1}))
	assert_false(Lessons.skill_used({"bombs": 1}, {"bombs": 2}))


# ============================================================== PLACING ===

func test_place_mark() -> void:
	var room := Rect2(6, 33, 468, 231)
	var tries: Array[Rect2] = [Rect2(100, 100, 50, 9), Rect2(100, 60, 50, 9)]
	var none: Array[Rect2] = []
	assert_eq(Lessons.place_mark(tries, none, room, -1), 0, "the first try")
	var on_first: Array[Rect2] = [Rect2(140, 108, 20, 20)]
	assert_eq(Lessons.place_mark(tries, on_first, room, -1), 1, "the second when the first is blocked")
	var touching: Array[Rect2] = [Rect2(150, 100, 5, 5)]
	assert_eq(Lessons.place_mark(tries, touching, room, -1), 1, "a rect 0 px away blocks it")
	var clear: Array[Rect2] = [Rect2(151, 100, 5, 5)]
	assert_eq(Lessons.place_mark(tries, clear, room, -1), 0, "a rect 1 px away does not")
	assert_eq(Lessons.place_mark(tries, none, room, 1), 1, "last kept while free")
	var both: Array[Rect2] = [Rect2(90, 50, 80, 70)]
	assert_eq(Lessons.place_mark(tries, both, room, 0), -1, "none free")
	var outside: Array[Rect2] = [Rect2(2, 100, 50, 9), Rect2(100, 100, 50, 9)]
	assert_eq(Lessons.place_mark(outside, none, room, 0), 1, "a try outside the room is never chosen")


# ================================================================ WORDS ===

func test_every_word_is_drawable() -> void:
	var words: Array[String] = []
	for w: String in Lessons.WORDS.values():
		words.append(w % 165 if w.contains("%") else w)
	for pr: Array in Lessons.BEATS.values():
		for w: String in pr:
			words.append(w % [Spells.MAX_LEVEL, Spells.MAX_LEVEL] if w.contains("%") else w)
	for pr: Array in Lessons.SKILL_WORDS.values():
		for w: String in pr:
			words.append(w)
	# Every form altar_lines makes, with prices of one to four digits.
	for price: int in [5, 60, 410, 1650]:
		for kind: int in [Gamble.SOLO, Gamble.TEAM]:
			for need in 3:
				for humans in 4:
					var lines := Lessons.altar_lines([kind, 0.0, 0.0, 30.0, 0.0, price, need], humans)
					assert_true(lines.size() >= 2, "an altar says at least its price and where to stand")
					assert_true(lines[0].ends_with("%dG" % price), "'%s' is the price %d" % [lines[0], price])
					words.append_array(lines)
	for w: String in words:
		assert_true(_drawable(w), "'%s' has a character the pixel font cannot draw" % w)
	assert_eq(String(Lessons.BEATS[&"pair"][1]) % [Spells.MAX_LEVEL, Spells.MAX_LEVEL], "EVOLVES AT 5/5")


func test_each_skills_words_begin_with_its_name_and_the_last_fits() -> void:
	assert_eq(Lessons.SKILL_WORDS.size(), Classes.skill_count())
	for s in Classes.skill_count():
		var list: Array = Lessons.SKILL_WORDS[Lessons.SKILL_IDS[s]]
		for w: String in list:
			assert_true(w.begins_with(Classes.skill_name(s)), "%s begins with %s" % [w, Classes.skill_name(s)])
		assert_true(PixelFont.text_width(list[list.size() - 1]) <= 78, "%s fits after SPACE" % list[list.size() - 1])
