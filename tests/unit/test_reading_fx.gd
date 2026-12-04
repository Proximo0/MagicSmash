extends TestCase
## The Readings' looks in the arena (game/arena/reading_fx.gd, job R2a) and the hooks they ride on: NINE OF CUPS's
## free redraw in the tray, the run's first shows waiting out R3's reveal, TEN OF WANDS's slots without the fourth
## slot's banner, EIGHT OF WANDS's pace mark and music, and FOUR OF WANDS's apprentice kept by the arena; and where
## they meet R3's card: its place on the HUD, off the second seat's panel, and the reveal's dim.


## A bare arena (as test_card_looks builds one) with a HUD node, the looks attached and seats `slots` standing, under
## the Reading `key` (the header's W_READING), R3's reveal of it over (ArenaHud.reveal_t's start, long ago).
func _arena(slots: Array, key: String = "") -> Arena:
	_hush()
	var a := Arena.new()
	a.fx = Fx.new()
	a.fx.calm = true
	a.hud = Node2D.new()
	a.time = 10.0
	a.set_meta("reading_t0", 0.0)
	for s: int in slots:
		a.vp[s] = {"slot": s, "pos": Vector2(100 + 100 * s, 150), "alive": true, "cls": 0, "ai": false, "choices": [],
			"choice_lv": [1, 1, 1], "redraws": 2, "banishes": 2, "offer": 5, "draws": 0, "moving": false, "ghosts": []}
	_header(a, key)
	ArenaReadingFx.attach_reading_fx(a)
	return a


## The snapshot header the arena holds, with the Reading `key` in it (-1 for none).
func _header(a: Arena, key: String) -> void:
	var w := PackedFloat32Array()
	w.resize(World.W_FLOATS)
	w[World.W_READING] = Readings.index_of(key) if key != "" else -1
	a.vw = w


## Frees the arena and every node it made but never put in a tree (test_arena_tray's way) and gives Sfx its sounds back.
func _free_arena(a: Arena) -> void:
	for prop: Dictionary in a.get_property_list():
		var v: Variant = a.get(prop["name"])
		if is_instance_valid(v) and v is Node and v != a and (v as Node).get_parent() == null:
			(v as Node).free()
	a.free()
	if not _sounds.is_empty():
		Sfx._streams = _sounds
		_sounds = {}


## The shows' sounds are kept off while a test arena lives (Sfx.play plays nothing it has no stream for): a playback
## the headless audio driver still holds at exit is a leak warning. _free_arena gives them back.
var _sounds := {}


func _hush() -> void:
	if _sounds.is_empty():
		_sounds = Sfx._streams
		Sfx._streams = {}


## Seat 0 holds a hand, its tray open and face up, and is the keyboard-and-mouse seat of this machine (the roster to
## put back is returned).
func _holding(a: Arena, redraws: int, draws: int) -> Array:
	var was: Array = Net.roster.duplicate(true)
	Net.roster = [{"slot": 0, "peer": Net.my_peer, "device": G.DEV_KBM, "ai": false}]
	a.vp[0].choices = [Upgrades.POWER, Upgrades.QUICK, Upgrades.SWIFT] as Array[int]
	a.vp[0].redraws = redraws
	a.vp[0].draws = draws
	a._tray_dealt[0] = [5, -10.0, 7, false]
	a._tray_open[0] = true
	return was


func _click(a: Arena, at: Vector2) -> bool:
	var m := InputEventMouseButton.new()
	m.pressed = true
	m.button_index = MOUSE_BUTTON_LEFT
	m.position = at
	return ArenaTray._tray_input(a, m)


func test_the_header_names_the_reading() -> void:
	var a := _arena([0], "r_cups_9")
	assert_eq(ArenaReadingFx.shown_reading(a), "r_cups_9")
	_header(a, "")
	assert_eq(ArenaReadingFx.shown_reading(a), "", "no Reading: no key")
	a.vw = PackedFloat32Array()
	assert_eq(ArenaReadingFx.shown_reading(a), "", "no header yet: no key")
	_free_arena(a)


## NINE OF CUPS: the first two hands say FREE in the tray's footer and a click redraws them with no redraws left; the
## third hand counts again and a spent count sends nothing.
func test_a_free_hand_says_free_and_redraws_with_none_left() -> void:
	var a := _arena([0], "r_cups_9")
	var was := _holding(a, 0, 1)
	a.party_level = 2 # her first hand
	assert_true(ArenaReadingFx.free_hand_redraw(a, 0))
	assert_eq(ArenaReadingFx.redraw_count_word(a, 0), ArenaReadingFx.FREE_WORD)
	assert_eq(ArenaReadingFx.footer_redraw_word(a, 0, &""), ArenaReadingFx.FREE_REDRAW, "today's footer spells out REDRAW FREE")
	assert_eq(ArenaReadingFx.footer_redraw_word(a, 0, Lessons.REDRAW), ArenaReadingFx.FREE_WORD, "the lesson's REDRAW is already written")
	var r := ArenaTray._redraw_rect(a, 0)
	var plain := ArenaTray.button_width(a, &"redraw", 0) + PixelFont.text_width(ArenaReadingFx.FREE_REDRAW)
	assert_true(r.size.x > float(plain) + 1.0, "the footer's redraw reaches over the words REDRAW FREE")
	assert_true(_click(a, r.get_center()))
	assert_eq(a._pick_sent.get(0, []), [Upgrades.REDRAW_INPUT, 5], "a click on FREE redraws with none left")
	a._pick_sent.clear()
	a.party_level = 4 # her third hand: paid for
	assert_false(ArenaReadingFx.free_hand_redraw(a, 0))
	assert_eq(ArenaReadingFx.redraw_count_word(a, 0), "0")
	assert_eq(ArenaReadingFx.footer_redraw_word(a, 0, &""), "0", "a paid hand: the count as ever")
	assert_true(_click(a, ArenaTray._redraw_rect(a, 0).get_center()))
	assert_false(a._pick_sent.has(0), "a spent count on a third hand sends nothing")
	Net.roster = was
	_free_arena(a)


func test_without_the_reading_the_footer_counts() -> void:
	var a := _arena([0])
	var was := _holding(a, 2, 1)
	a.party_level = 2
	assert_false(ArenaReadingFx.free_hand_redraw(a, 0))
	assert_eq(ArenaReadingFx.redraw_count_word(a, 0), "2")
	Net.roster = was
	_free_arena(a)


## The run's first shows (ACE OF WANDS's spell here) wait out the act's card and R3's reveal after it (ArenaHud.reveal_t:
## from the card's going, its pop, hold and flight), the arena's clock and the looks' running together as in a run, and
## the reveal is over before START_LATEST could cut it short; a show of the fight (TWO OF CUPS's heart) plays at once
## and its flight ends.
func test_the_first_shows_wait_for_the_reveal() -> void:
	var a := _arena([0, 1], "r_wands_1")
	var n := ArenaReadingFx.reading_fx_of(a)
	assert_true(n != null, "the looks are attached")
	a.remove_meta("reading_t0") # the run starts: the act's card goes up, the reveal is to come
	ArenaFateView._act_card(a, 0)
	var ends := float(a.banner.t) + ArenaHud.REVEAL_POP + ArenaHud.REVEAL_HOLD + ArenaHud.REVEAL_FLY
	assert_true(ends < ArenaReadingFx.START_LATEST, "the reveal ends before the looks' latest start")
	ArenaReadingFx.reading_event(a, Vector2(100, 136), Readings.SHOW_SPELL, Vector2i(0, Upgrades.weapon_entry(World.SP_FIRE)))
	assert_eq(_tags_of(n, 0).size(), 0, "the spell waits for the reveal")
	_live(a, n, ArenaReadingFx.START_AT + 0.1)
	assert_eq(_tags_of(n, 0).size(), 0, "past START_AT the act's card is still up")
	_live(a, n, float(a.banner.t) + 0.1)
	assert_true(ArenaHud.reveal_t(a) >= 0.0, "the reveal has begun")
	assert_eq(_tags_of(n, 0).size(), 0, "the kept card and its words are up")
	_live(a, n, ends - n.clock - 0.05)
	assert_eq(_tags_of(n, 0).size(), 0, "the card is still flying to the strip")
	_live(a, n, 0.1)
	assert_eq(_tags_of(n, 0).size(), 1, "the second spell shows over her head as the reveal ends")
	assert_true(n.clock < ArenaReadingFx.START_LATEST)
	assert_true(n._waiting.is_empty())
	ArenaReadingFx.reading_event(a, Vector2(200, 144), Readings.SHOW_BOND, Vector4(100, 144, 1, 0))
	assert_eq(n._flights.size(), 1, "a heart flies at once")
	n.step_looks(ArenaReadingFx.FLIGHT_LIFE + 0.01)
	assert_eq(n._flights.size(), 0, "and lands")
	n.step_looks(ArenaReadingFx.TAG_LIFE * 2.0)
	assert_eq(_tags_of(n, 0).size(), 0, "the spell's picture is gone")
	_free_arena(a)


## The live tags (words, a picture, a rack) over seat `slot` (ArenaReadingFx.TABLE: over the table).
func _tags_of(n: ArenaReadingFx, slot: int) -> Array:
	var out: Array = []
	for t: ArenaReadingFx.RfTag in n._tags:
		if t.slot == slot and t.age >= t.delay:
			out.append(t)
	return out


## Steps the looks `secs` seconds in frames of 1/60 s.
func _run(n: ArenaReadingFx, secs: float) -> void:
	var left := secs
	while left > 0.0:
		n.step_looks(minf(left, 1.0 / 60.0))
		left -= 1.0 / 60.0


## Steps the arena and its looks `secs` seconds together in frames of 1/60 s, as a run does: the arena's clock and its
## banner first (Arena._process_view), then the looks, then the HUD asks the reveal's clock (ArenaHud.reading_card).
func _live(a: Arena, n: ArenaReadingFx, secs: float) -> void:
	var left := secs
	while left > 0.0:
		var dt := minf(left, 1.0 / 60.0)
		a.time += dt
		if a.banner.t > 0.0:
			a.banner.t -= dt
		elif not a._banner_queue.is_empty():
			a.banner = a._banner_queue.pop_front()
		n.step_looks(dt)
		ArenaHud.reveal_t(a)
		left -= dt


## A wizard's body as the looks keep words off it (ArenaReadingFx.body_rect), at her feet `at`.
func _body(at: Vector2) -> Rect2:
	return ArenaReadingFx.body_rect(at)


## Words over a wizard ride over her as she walks (they are not left where she stood when they came).
func test_words_over_a_wizard_follow_her() -> void:
	var a := _arena([0, 1], "r_cups_9")
	var n := ArenaReadingFx.reading_fx_of(a)
	n.step_looks(ArenaReadingFx.START_AT)
	n._told["r_cups_9:wish"] = true # the small words (the first time is a moment)
	ArenaReadingFx.reading_event(a, a.vp[0].pos, Readings.SHOW_WISH, 0)
	var t: ArenaReadingFx.RfTag = _tags_of(n, 0)[0]
	assert_eq(t.words, "ARCANA ONLY!")
	var x0 := n.tag_rect(t).get_center().x
	assert_near(x0, (a.vp[0].pos as Vector2).x, 1.0, "over her")
	a.vp[0].pos += Vector2(60, -20)
	_run(n, 0.3)
	assert_near(n.tag_rect(t).get_center().x, x0 + 60.0, 1.0, "and still over her as she walks")
	assert_true(n.tag_rect(t).end.y < (a.vp[0].pos as Vector2).y, "above her feet")
	_free_arena(a)


## ACE OF WANDS names each wizard's second spell over her own head, one wizard after the next, with its picture; two
## wizards standing close each keep their own words, off the other's body and off the other's words.
func test_ace_of_wands_names_each_spell_over_its_own_wizard_in_turn() -> void:
	var a := _arena([0, 1], "r_wands_1")
	a.vp[0].pos = Vector2(140, 150)
	a.vp[1].pos = Vector2(150, 172) # under her, a little right: the frame the judges saw
	var n := ArenaReadingFx.reading_fx_of(a)
	n._told["r_wands_1:spell0"] = true # the small words (the first time is a moment)
	n._told["r_wands_1:spell1"] = true
	ArenaReadingFx.reading_event(a, Vector2.ZERO, Readings.SHOW_SPELL, Vector2i(0, Upgrades.weapon_entry(World.SP_FROST)))
	ArenaReadingFx.reading_event(a, Vector2.ZERO, Readings.SHOW_SPELL, Vector2i(1, Upgrades.weapon_entry(World.SP_BONE)))
	_run(n, ArenaReadingFx.START_AT + 0.05)
	assert_eq(_tags_of(n, 0).size(), 1, "the first wizard's spell")
	assert_eq(_tags_of(n, 1).size(), 0, "the next waits its turn")
	_run(n, ArenaReadingFx.STAGGER)
	assert_eq(_tags_of(n, 1).size(), 1, "then the second's")
	var t0: ArenaReadingFx.RfTag = _tags_of(n, 0)[0]
	var t1: ArenaReadingFx.RfTag = _tags_of(n, 1)[0]
	assert_true(t0.icon != null and t1.icon != null, "each with her spell's picture")
	assert_true(t0.words.contains("FROST") and t1.words.contains("BONE"))
	var r0 := n.tag_rect(t0)
	var r1 := n.tag_rect(t1)
	assert_false(r0.intersects(r1), "the two never stack into one block")
	assert_false(r0.intersects(_body(a.vp[1].pos)), "P1's words keep off P2")
	assert_false(r1.intersects(_body(a.vp[0].pos)), "P2's words keep off P1")
	assert_true(absf(r0.get_center().x - (a.vp[0].pos as Vector2).x) <= ArenaReadingFx.TAG_SHIFT, "over her own feet")
	assert_true(absf(r1.get_center().x - (a.vp[1].pos as Vector2).x) <= ArenaReadingFx.TAG_SHIFT, "over her own feet")
	_free_arena(a)


## A tag lifted over a crowd settles back over her head once the crowd has gone, never down into another wizard or
## her words (ACE OF WANDS's two names as the two walk apart from where they started).
func test_a_lifted_tag_settles_back_when_the_crowd_parts() -> void:
	var a := _arena([0, 1], "r_cups_9")
	a.vp[0].pos = Vector2(140, 150)
	a.vp[1].pos = Vector2(300, 150)
	var n := ArenaReadingFx.reading_fx_of(a)
	n.step_looks(ArenaReadingFx.START_AT)
	n._told["r_cups_9:wish"] = true # the small words (the first time is a moment)
	ArenaReadingFx.reading_event(a, a.vp[0].pos, Readings.SHOW_WISH, 0)
	ArenaReadingFx.reading_event(a, a.vp[1].pos, Readings.SHOW_WISH, 1)
	_run(n, 0.05)
	var t0: ArenaReadingFx.RfTag = _tags_of(n, 0)[0]
	assert_eq(t0.lift, 0.0, "clear: over her head")
	t0.lift = 30.0 # as a crowd under it had left it
	a.vp[1].pos = Vector2(140, 140) # P2 stands where P1's words would come down, her own words over her
	_run(n, 0.4)
	assert_true(t0.lift > 0.0, "it does not come down onto P2 or her words")
	a.vp[1].pos = Vector2(300, 150)
	_run(n, 0.8)
	assert_eq(t0.lift, 0.0, "once she has gone it is back over P1's head")
	_free_arena(a)


## Words put under a wizard's feet (another stood over her head as they came) go back over her head once there is
## room, and never sink under the level-and-clock pill at the screen's foot.
func test_words_under_her_feet_go_back_over_her_head() -> void:
	var a := _arena([0, 1], "r_cups_9")
	a.vp[0].pos = Vector2(140, 150)
	a.vp[1].pos = Vector2(140, 138) # over her head
	var n := ArenaReadingFx.reading_fx_of(a)
	n.step_looks(ArenaReadingFx.START_AT)
	n._told["r_cups_9:wish"] = true # the small words (the first time is a moment)
	ArenaReadingFx.reading_event(a, a.vp[0].pos, Readings.SHOW_WISH, 0)
	_run(n, 0.05)
	var t0: ArenaReadingFx.RfTag = _tags_of(n, 0)[0]
	assert_true(t0.below, "under her feet while P2 stands over her")
	a.vp[0].pos = Vector2(140, 262) # she walks to the foot of the screen
	_run(n, 0.05)
	assert_true(n.tag_rect(t0).end.y <= G.SCREEN.y - ArenaReadingFx.BOTTOM_BAR, "kept over the pill")
	a.vp[0].pos = Vector2(140, 150)
	a.vp[1].pos = Vector2(300, 150)
	_run(n, 0.05)
	assert_false(t0.below, "back over her head once P2 has gone")
	assert_true(n.tag_rect(t0).end.y < 150.0 - ArenaReadingFx.BODY_UP, "over her head")
	_free_arena(a)


## Two wizards' words meeting at the top of the screen, where neither can climb over the other, never print on each
## other: one goes under her feet.
func test_words_meeting_at_the_top_never_overprint() -> void:
	var a := _arena([0, 1], "r_cups_9")
	a.vp[0].pos = Vector2(140, 80)
	a.vp[1].pos = Vector2(300, 80)
	var n := ArenaReadingFx.reading_fx_of(a)
	n.step_looks(ArenaReadingFx.START_AT)
	n._told["r_cups_9:wish"] = true # the small words (the first time is a moment)
	ArenaReadingFx.reading_event(a, a.vp[0].pos, Readings.SHOW_WISH, 0)
	ArenaReadingFx.reading_event(a, a.vp[1].pos, Readings.SHOW_WISH, 1)
	_run(n, 0.05)
	var t0: ArenaReadingFx.RfTag = _tags_of(n, 0)[0]
	var t1: ArenaReadingFx.RfTag = _tags_of(n, 1)[0]
	assert_false(t0.below or t1.below, "both over their heads")
	a.vp[1].pos = Vector2(150, 76) # she walks up beside P1
	_run(n, 0.1)
	assert_false(n.tag_rect(t0).intersects(n.tag_rect(t1)), "the two never print on each other")
	assert_true(t0.below or t1.below, "one under her feet")
	_free_arena(a)


## FOUR OF WANDS: the four wands spring up round the apprentice wherever she stands, its words over it, and its HUD
## panel blooms long enough to see.
func test_four_of_wands_bloom_stands_round_the_apprentice() -> void:
	var a := _arena([0, 1, 2], "r_wands_4")
	var n := ArenaReadingFx.reading_fx_of(a)
	n.step_looks(ArenaReadingFx.START_AT)
	n._told["r_wands_4:join"] = true # the small words (the first time is a moment)
	ArenaReadingFx.reading_event(a, a.vp[2].pos, Readings.SHOW_JOIN, 2)
	assert_eq(n._blooms.size(), 1)
	assert_eq(n.bloom_feet(n._blooms[0]), (a.vp[2].pos as Vector2).floor(), "round her feet")
	a.vp[2].pos += Vector2(-30, 4)
	assert_eq(n.bloom_feet(n._blooms[0]), (a.vp[2].pos as Vector2).floor(), "and round her still if she steps")
	var words := _tags_of(n, 2)
	assert_eq(words.size(), 1)
	assert_eq((words[0] as ArenaReadingFx.RfTag).words, "AN APPRENTICE JOINS!", "over her")
	assert_true(n._panels.has(2), "her HUD panel blooms")
	_run(n, 1.5)
	assert_true(n._panels.has(2), "for long enough to be seen")
	_run(n, ArenaReadingFx.PANEL_LIFE)
	assert_false(n._panels.has(2), "and stops")
	_free_arena(a)


## FOUR OF WANDS at a full table: one +1 HEART EACH! over the table (not four words fighting for room), a heart over
## each wizard, a wand planted by each of the four with the garland strung round them, and each HUD's new heart lit.
func test_four_of_wands_full_table_one_word_and_a_wand_each() -> void:
	var a := _arena([0, 1, 2, 3], "r_wands_4")
	var n := ArenaReadingFx.reading_fx_of(a)
	for s: int in range(4):
		a.vp[s].max_hp = 6
		a.vp[s].hp = 6
		ArenaReadingFx.reading_event(a, a.vp[s].pos, Readings.SHOW_HEART, s)
	_run(n, ArenaReadingFx.START_AT + ArenaReadingFx.STAGGER * 3.0 + 0.05)
	var table := _tags_of(n, ArenaReadingFx.TABLE)
	assert_eq(table.size(), 1, "one word for the table")
	assert_eq((table[0] as ArenaReadingFx.RfTag).words, "+1 HEART EACH") # the first time: a band (the small words are the moments' after)
	for s: int in range(4):
		assert_eq(_tags_of(n, s).size(), 0, "no word of her own over seat %d" % s)
	assert_eq(n._hearts.size(), 4, "a heart over each")
	assert_eq(n._wands.size(), 4, "a wand by each")
	a.vp[1].pos += Vector2(0, 40)
	for w: Array in n._wands:
		var feet: Vector2 = a.vp[int(w[1])].pos
		assert_near(n.wand_base(w).distance_to(feet), ArenaReadingFx.WAND_OUT, 1.5, "beside her as she walks: seat %d" % int(w[1]))
	var lit := 0
	for pip: Array in n._pips:
		lit += 1 if bool(pip[3]) and int(pip[1]) == 5 else 0
	assert_eq(lit, 4, "each HUD's sixth heart lit")
	_free_arena(a)


## FOUR OF WANDS at a full table huddled together (as a run starts): the four wands stand in a ring round the huddle,
## each apart, and +1 HEART EACH! keeps over the hearts as each one comes.
func test_four_of_wands_full_table_huddled_stands_in_a_ring() -> void:
	var a := _arena([0, 1, 2, 3], "r_wands_4")
	var spots: Array[Vector2] = [Vector2(240, 150), Vector2(246, 152), Vector2(234, 153), Vector2(241, 146)]
	var n := ArenaReadingFx.reading_fx_of(a)
	for s: int in range(4):
		a.vp[s].pos = spots[s]
		a.vp[s].max_hp = 6
		a.vp[s].hp = 6
		ArenaReadingFx.reading_event(a, a.vp[s].pos, Readings.SHOW_HEART, s)
	_run(n, ArenaReadingFx.START_AT + ArenaReadingFx.STAGGER * 3.0 + 0.1)
	var centre := Vector2.ZERO
	for p: Vector2 in spots:
		centre += p / 4.0
	var bases: Array[Vector2] = []
	for w: Array in n._wands:
		var b := n.wand_base(w)
		assert_true(b.distance_to(centre) >= ArenaReadingFx.WAND_RING - 1.5, "round the huddle, not in it: seat %d" % int(w[1]))
		for o: Vector2 in bases:
			assert_true(b.distance_to(o) > 6.0, "each wand apart")
		bases.append(b)
	var word := n.tag_rect(_tags_of(n, ArenaReadingFx.TABLE)[0])
	for box: Rect2 in n._table_boxes():
		assert_false(word.intersects(box), "the table's word over every heart")
	_free_arena(a)


## EIGHT OF WANDS says what changed, and its eight wands fly through the room in frame, clear of every wizard.
func test_eight_of_wands_flight_keeps_in_frame_and_off_the_wizards() -> void:
	for spots: Array in [[Vector2(220, 150), Vector2(260, 150)], [Vector2(200, 70), Vector2(300, 230)],
			[Vector2(240, 100), Vector2(240, 200)]]:
		var a := _arena([0, 1], "r_wands_8")
		a.vp[0].pos = spots[0]
		a.vp[1].pos = spots[1]
		var n := ArenaReadingFx.reading_fx_of(a)
		_run(n, ArenaReadingFx.START_AT + 0.02)
		assert_true(n._fly >= 0.0, "the wands fly as the run starts")
		var said := false
		for t: ArenaReadingFx.RfTag in _tags_of(n, ArenaReadingFx.TABLE):
			said = said or t.words == "ALL A FIFTH FASTER!"
		assert_true(said, "and say what changed")
		var view := ArenaDrawWorld.PLAY_WINDOW
		var mid := n.fly_tips(ArenaReadingFx.FLY_LIFE * 0.5)
		assert_eq(mid.size(), 8)
		for tip: Vector2 in mid:
			assert_true(view.has_point(tip), "all eight in frame mid-flight %s" % [spots])
		var k := 0.0
		while k <= 1.0:
			for tip: Vector2 in n.fly_tips(ArenaReadingFx.FLY_LIFE * k):
				for s: int in [0, 1]:
					var body := _body((a.vp[s].pos as Vector2) - a.cam).grow(2.0)
					assert_false(body.has_point(tip), "a wand crosses wizard %d %s at %.2f" % [s, spots, k])
			k += 0.05
		_free_arena(a)


## TWO OF CUPS marks the wizard who gave the heart: words over her, a burst, her lost heart flashing on the HUD, and
## the heart's thread drawn in her colour from her to the one hit.
func test_two_of_cups_marks_the_giver() -> void:
	var a := _arena([0, 1], "r_cups_2")
	a.vp[1].hp = 4
	var n := ArenaReadingFx.reading_fx_of(a)
	n.step_looks(ArenaReadingFx.START_AT)
	n._flights.clear()
	n._tags.clear()
	n._told["r_cups_2:bond"] = true # the small words (the first time is a moment)
	ArenaReadingFx.reading_event(a, a.vp[1].pos, Readings.SHOW_BOND, Vector4(a.vp[0].pos.x, a.vp[0].pos.y - 6.0, 1, 0))
	var giver := _tags_of(n, 1)
	assert_eq(giver.size(), 1, "words over the one who gave")
	assert_eq((giver[0] as ArenaReadingFx.RfTag).words, "SHARED!")
	var lost := false
	for pip: Array in n._pips:
		lost = lost or (int(pip[0]) == 1 and int(pip[1]) == 4 and not bool(pip[3]))
	assert_true(lost, "her lost heart (the fifth: four are left) flashes on her HUD")
	assert_eq(n._flights.size(), 1)
	assert_eq(n.flight_color(n._flights[0]), G.player_fx(1), "the thread in her colour")
	assert_near(n.flight_from(n._flights[0]).distance_to(a.vp[1].pos), 9.0, 0.5, "from her")
	_free_arena(a)


## TWO OF CUPS with the giver off the screen: the heart comes in from the screen's edge toward her, and the words go there.
func test_two_of_cups_giver_off_the_screen_gives_from_the_edge() -> void:
	var a := _arena([0, 1], "r_cups_2")
	a.vp[0].pos = Vector2(200, 150)
	a.vp[1].pos = Vector2(900, 120)
	var n := ArenaReadingFx.reading_fx_of(a)
	n.step_looks(ArenaReadingFx.START_AT)
	n._flights.clear()
	n._tags.clear()
	n._told["r_cups_2:bond"] = true # the small words (the first time is a moment)
	ArenaReadingFx.reading_event(a, a.vp[1].pos, Readings.SHOW_BOND, Vector4(200, 144, 1, 0))
	var from := n.flight_from(n._flights[0]) - a.cam
	assert_true(ArenaHud.arrow_view().grow(1.0).has_point(from), "the heart starts on the screen: %s" % [from])
	assert_true(from.x > 400.0, "on the edge toward her")
	var words := _tags_of(n, ArenaReadingFx.SPOT)
	assert_eq(words.size(), 1, "the words at the edge")
	_free_arena(a)


## FIVE OF CUPS's heal waits for the boss's banner to clear, then plays: its wave, THE CUPS HEAL ALL! large over the
## table, and each healed wizard's hearts filling one by one over her (and in her HUD).
func test_five_of_cups_heal_waits_for_the_banner_then_fills_hearts() -> void:
	var a := _arena([0, 1], "r_cups_5")
	a.vp[0].max_hp = 5
	a.vp[0].hp = 5
	a.vp[1].max_hp = 5
	a.vp[1].hp = 5
	var n := ArenaReadingFx.reading_fx_of(a)
	_run(n, ArenaReadingFx.START_AT + ArenaReadingFx.CUPS_LIFE)
	n._tags.clear()
	a.banner = {"text": "THE BONE CHANDELIER FALLS!", "sub": "", "t": 3.0, "max": 3.0, "color": Color.WHITE, "act": ""}
	ArenaReadingFx.reading_event(a, a.vp[0].pos, Readings.SHOW_HEALED, Vector2i(0, 3))
	ArenaReadingFx.reading_event(a, Vector2(160, 120), Readings.SHOW_HEAL, 3)
	_run(n, 0.5)
	assert_eq(n._waves.size(), 0, "nothing under the boss's banner")
	assert_eq(n._heal_waiting.size(), 1)
	a.banner.t = 0.0
	a._banner_queue.append({"text": "A FOURTH SLOT OPENS", "sub": "", "t": 2.4, "max": 2.4, "color": Color.WHITE, "act": ""})
	a._banner_queue.append({"text": "RESPITE", "sub": "", "t": 3.0, "max": 3.0, "color": Color.WHITE, "act": ""})
	_run(n, 7.0)
	assert_eq(n._waves.size(), 0, "nor under the banners queued behind it (the slot's, the respite's)")
	a._banner_queue.clear()
	_run(n, 0.05)
	assert_eq(n._waves.size(), 1, "the wave once the banner is gone")
	var said: Array = _tags_of(n, ArenaReadingFx.TABLE)
	assert_eq(said.size(), 1)
	assert_eq((said[0] as ArenaReadingFx.RfTag).words, "THE CUPS HEAL ALL")
	assert_eq((said[0] as ArenaReadingFx.RfTag).scale, 2, "large")
	var fills := {}
	for f: Array in n._fills:
		fills[int(f[0])] = [int(f[1]), int(f[2])]
	assert_eq(fills.get(0), [2, 5], "her hearts fill from 2 to 5 over her")
	assert_eq(fills.get(1), [5, 5], "a full wizard's shine once")
	_free_arena(a)


## FIVE OF CUPS shows as the run starts: five cups over the table, three spilled (no potions), two left (the bosses heal).
func test_five_of_cups_start_shows_its_cups() -> void:
	var a := _arena([0, 1], "r_cups_5")
	var n := ArenaReadingFx.reading_fx_of(a)
	_run(n, ArenaReadingFx.START_AT + 0.05)
	assert_true(n._cups >= 0.0, "the five cups")
	_run(n, ArenaReadingFx.CUPS_SPILL + ArenaReadingFx.CUPS_LIFE * 0.1)
	var words: Array[String] = []
	for t: ArenaReadingFx.RfTag in n._tags:
		words.append(t.words)
	assert_true(words.has("NO POTIONS"), "%s" % [words])
	for t: ArenaReadingFx.RfTag in n._tags:
		if t.words == "NO POTIONS":
			assert_true(t.moment and t.sub.contains("HEAL ALL"), "a band, the bosses' healing under it")
	_free_arena(a)


## TEN OF WANDS shows its slots over each wizard as the run starts: a rack of five spell boxes and two arcana boxes, one
## wizard after the next, and the words over the table once.
func test_ten_of_wands_racks_over_each_wizard() -> void:
	var a := _arena([0, 1], "r_wands_10")
	a.slot_cap = Vector2i(5, 2)
	var n := ArenaReadingFx.reading_fx_of(a)
	for s: int in [0, 1]:
		ArenaReadingFx.reading_event(a, a.vp[s].pos, Readings.SHOW_SLOTS, Vector2i(s, 0))
	_run(n, ArenaReadingFx.START_AT + ArenaReadingFx.STAGGER + 0.05)
	for s: int in [0, 1]:
		var rack := _tags_of(n, s)
		assert_eq(rack.size(), 1, "a rack over seat %d" % s)
		assert_true((rack[0] as ArenaReadingFx.RfTag).rack, "of slots")
	var table := _tags_of(n, ArenaReadingFx.TABLE)
	assert_eq(table.size(), 1)
	assert_eq((table[0] as ArenaReadingFx.RfTag).words, "5 SPELLS, 2 ARCANA")
	_free_arena(a)


## Every show of the seven plays without an error, with the HUD's part drawn for each Reading.
func test_every_show_plays() -> void:
	var a := _arena([0, 1, 2, 3], "r_cups_5")
	var n := ArenaReadingFx.reading_fx_of(a)
	n.step_looks(ArenaReadingFx.START_AT)
	var shows: Array = [[Readings.SHOW_SPELL, Vector2i(0, Upgrades.weapon_entry(World.SP_FROST))], [Readings.SHOW_JOIN, 1],
		[Readings.SHOW_HEART, 2], [Readings.SHOW_SLOTS, Vector2i(3, 0)], [Readings.SHOW_SLOTS, Vector2i(3, 5)],
		[Readings.SHOW_BOND, Vector4(100, 136, 1, 0)], [Readings.SHOW_HEALED, Vector2i(0, 3)], [Readings.SHOW_HEAL, 3],
		[Readings.SHOW_DRY, 0], [Readings.SHOW_WISH, 2], [Readings.SHOW_FREE, 2]]
	for s: Array in shows:
		ArenaReadingFx.reading_event(a, Vector2(160, 140), int(s[0]), s[1])
	n.step_looks(0.02)
	assert_eq(n._blooms.size(), 1, "FOUR OF WANDS's wands spring up")
	assert_eq(n._hearts.size(), 1, "a heart over the full table's wizard")
	assert_eq(n._waves.size(), 1, "FIVE OF CUPS's wave")
	assert_true(n._healed.is_empty(), "the wave took the healed wizard's motes")
	assert_eq(n._drys.size(), 1, "the potion kept off the floor")
	assert_true((n._glows.get(3, {}) as Dictionary).has(4), "TEN OF WANDS's fifth pip glows")
	for i: int in range(3):
		n.step_looks(0.5)
	n.step_looks(ArenaReadingFx.GLOW_LIFE)
	assert_true((n._glows.get(3, {}) as Dictionary).is_empty(), "and stops")
	_free_arena(a)


## TEN OF WANDS sets 5 and 2 on the first step: no "THE FOURTH SLOTS OPEN" banner; the first boss's 4 and 4 still has it.
func test_ten_of_wands_slots_bring_no_fourth_slot_banner() -> void:
	var a := _arena([0], "r_wands_10")
	ArenaEvents._handle_events(a, [[World.EV_SLOTS, 0, 0, 5, 2]])
	assert_eq(a.banner.t, 0.0, "no banner for TEN OF WANDS's slots")
	assert_true(a._banner_queue.is_empty())
	ArenaEvents._handle_events(a, [[World.EV_SLOTS, 0, 0, Upgrades.SLOTS_LATE.x, Upgrades.SLOTS_LATE.y]])
	assert_eq(a.banner.text, "THE FOURTH SLOTS OPEN", "the first boss's slots still say so")
	_free_arena(a)


## An EV_READING reaches an arena with no looks attached (a bare test arena) without an error.
func test_a_reading_event_without_the_looks_is_quiet() -> void:
	_hush()
	var a := Arena.new()
	ArenaEvents._handle_events(a, [[World.EV_READING, 10.0, 10.0, Readings.SHOW_DRY, 0]])
	assert_true(ArenaReadingFx.reading_fx_of(a) == null)
	_free_arena(a)


## One event id carries both jobs' shows (World.EV_READING): a Wands or Cups kind (under Readings.SHOW_ROW) reaches
## these looks and not ArenaReadingMarks, and a Swords or Pentacles one (SHOW_ROW + its row's index, b a Vector3i) the
## other way round. NINE OF CUPS's SHOW_WISH is 8, ACE OF SWORDS's row index too.
func test_one_reading_event_carries_both_jobs_shows() -> void:
	var a := _arena([0, 1], "r_swords_1")
	var n := ArenaReadingFx.reading_fx_of(a)
	n.step_looks(ArenaReadingFx.START_AT)
	assert_true(Readings.SHOW_ROW > Readings.SHOW_FREE, "the Swords' and Pentacles' kinds start past the Cups'")
	var full := [World.EV_READING, 100.0, 150.0, Readings.SHOW_ROW + Readings.index_of("r_swords_1"), Vector3i(0, 0, World.READ_IDLE)]
	ArenaEvents._handle_events(a, [full])
	n.step_looks(0.02)
	assert_eq(float((ArenaReadingMarks._state(a).charges as Dictionary).get(0, -1.0)), a.time, "ACE OF SWORDS: her full charges flash")
	assert_eq(_tags_of(n, 0).size(), 0, "no Wands or Cups show")
	ArenaEvents._handle_events(a, [[World.EV_READING, 200.0, 150.0, Readings.SHOW_WISH, 1]])
	n.step_looks(0.02)
	assert_eq(_tags_of(n, 1).size(), 1, "NINE OF CUPS: ARCANA ONLY! over her")
	assert_false((ArenaReadingMarks._state(a).charges as Dictionary).has(1), "and nothing of the Swords")
	_free_arena(a)


## R3's card on the HUD keeps off the second seat's panel (its charges, gold and spells, and the Readings' marks on
## them: FOUR OF WANDS's bloom, TEN OF WANDS's glows, ACE OF SWORDS's flash, the SEAL VIII rim): with that panel shown
## every card stands alone inside the middle column (ArenaHud.CENTRE) just where the reveal flies it; with it empty
## the card keeps its words beside it, the block ending before the third seat's panel.
func test_the_hud_card_keeps_off_the_second_seat_s_panel() -> void:
	var a := _arena([0])
	var home := Vector2(ArenaHud.READING_MID, ArenaHud.READING_AT_Y) + Vector2(ReadingCard.MINI_W, ReadingCard.MINI_H) / 2.0
	for row: Array in Readings.ROWS:
		var key: String = row[Readings.KEY]
		a.vp.erase(1)
		assert_true(ArenaHud.reading_card_labelled(a), key + ": with no second seat the card has its words")
		var lines := ReadingCard.label_of(key)
		var lw := maxi(PixelFont.text_width(lines[0]), PixelFont.text_width(lines[1]))
		var x := ArenaHud.reading_card_x(a, key)
		assert_true(x + ReadingCard.MINI_W + ArenaHud.READING_GAP + lw + 1 <= ArenaHud.PANEL_X[2], key + ": its words end before the third panel")
		a.vp[1] = {"ai": true}
		assert_false(ArenaHud.reading_card_labelled(a), key + ": beside the second seat's panel it stands alone")
		var ink := Rect2(ArenaHud.reading_card_x(a, key) - 1.0, ArenaHud.READING_AT_Y - 1.0, ReadingCard.MINI_W + 2, ReadingCard.MINI_H + 2)
		assert_true(ink.position.x > ArenaHud.PANEL_X[1] + ArenaHud.PANEL_W, key + ": clear of the second panel's rim")
		assert_true(ArenaHud.CENTRE.encloses(ink), key + ": inside the middle column")
		assert_eq(ink.get_center(), home, key + ": where the reveal lands it")
	_free_arena(a)


## R3's reveal dims the room under the strip (ArenaHud.reveal_dim, which EIGHT OF WANDS's plate on the layer over the
## HUD takes too): none while the act's card is up, rising as the card pops, REVEAL_DIM while it is held, falling as it
## flies, none once it is in the strip.
func test_the_reveal_dims_the_room_as_it_plays() -> void:
	var a := _arena([0], "r_wands_8")
	a.remove_meta("reading_t0")
	ArenaFateView._act_card(a, 0)
	assert_eq(ArenaHud.reveal_dim(a), 0.0, "none under the act's card")
	a.banner.t = 0.0
	assert_eq(ArenaHud.reveal_dim(a), 0.0, "none as the reveal begins")
	a.time += ArenaHud.REVEAL_POP / 2.0
	assert_near(ArenaHud.reveal_dim(a), ArenaHud.REVEAL_DIM / 2.0, 0.001, "half as the card pops")
	a.time += ArenaHud.REVEAL_POP
	assert_eq(ArenaHud.reveal_dim(a), ArenaHud.REVEAL_DIM, "all while it is held")
	a.time += ArenaHud.REVEAL_HOLD - ArenaHud.REVEAL_POP / 2.0 + ArenaHud.REVEAL_FLY / 2.0
	assert_near(ArenaHud.reveal_dim(a), ArenaHud.REVEAL_DIM / 2.0, 0.001, "half way through its flight")
	a.time += ArenaHud.REVEAL_FLY
	assert_eq(ArenaHud.reveal_dim(a), 0.0, "none once it is in the strip")
	_free_arena(a)


## EIGHT OF WANDS's mark sits beside the level-and-clock pill and the Seal's plate, on the screen, overlapping neither,
## at the pill's height (over the boss bar while a boss is up).
func test_the_pace_mark_keeps_off_the_clock_and_the_seal() -> void:
	var a := _arena([0], "r_wands_8")
	for case: Array in [[1, 0.0, 0, -1.0], [12, 754.0, 3, -1.0], [9, 3599.0, -1, 0.6], [30, 5400.0, 9, 0.2]]:
		a.party_level = int(case[0])
		a.run_t = float(case[1])
		a.seal = int(case[2])
		a.boss_f = float(case[3])
		var pw := PixelFont.text_width("LV %d" % a.party_level) + 6 + PixelFont.text_width(ArenaFateView._clock(a.run_t)) + 8
		var py := 234.0 if a.boss_f > 0.0 else G.SCREEN.y - 13.0
		var pill := Rect2(floorf(240.0 - pw / 2.0), py, pw, 12)
		var r := ArenaReadingFx.pace_rect(a, "x1.2")
		assert_false(r.intersects(pill), "the mark is off the pill %s" % [case])
		if a.seal != 0:
			var sw := PixelFont.text_width(Seals.title(a.seal)) + 8
			var plate := Rect2(pill.position.x - 3.0 - sw, py, sw, 12)
			assert_false(r.intersects(plate), "and off the Seal's plate %s" % [case])
		assert_true(r.position.x >= 0.0 and r.end.y <= G.SCREEN.y, "on the screen %s" % [case])
		assert_eq(r.position.y, py, "at the pill's height")
	_free_arena(a)


## EIGHT OF WANDS plays the music at its pace while the arena lives, and puts it back as the arena goes.
func test_the_music_runs_at_the_pace() -> void:
	var a := _arena([0], "r_wands_8")
	var n := ArenaReadingFx.reading_fx_of(a)
	n.step_looks(0.1)
	var pace := float(Readings.values("r_wands_8").pace)
	assert_near(Sfx._music.pitch_scale, pace, 0.001, "the music is quicker")
	n._exit_tree()
	assert_near(Sfx._music.pitch_scale, 1.0, 0.001, "and plain again after")
	_free_arena(a)


## FOUR OF WANDS's apprentice has no roster row: a roster change on the host keeps her in the World.
func test_the_reading_apprentice_outlives_a_roster_change() -> void:
	var a := _arena([])
	a.world = World.new([0], 7, Tuning.new())
	a.world.apply_meta({})
	a.world.apply_seal(0)
	a.world.apply_reading("r_wands_4")
	a.world.step(1.0 / 60.0, {})
	assert_eq(a.world.reading_seat, 1, "the apprentice sat in seat 2")
	var was: Array = Net.roster.duplicate(true)
	Net.roster = [{"slot": 0, "peer": Net.my_peer, "device": G.DEV_KBM, "ai": false}]
	a._on_roster_changed()
	assert_true(a.world.players.has(1), "the Reading's apprentice stays")
	assert_true(a.world.players.has(0))
	Net.roster = []
	a._on_roster_changed()
	assert_false(a.world.players.has(0), "a seat that left still leaves")
	assert_true(a.world.players.has(1))
	Net.roster = was
	_free_arena(a)
