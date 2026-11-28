extends TestCase
## The level-up tray's card buttons (game/arena/tray.gd): what a press, a hold and a release send.


func _arena(choices: Array[int], banishes: int, offer: int) -> Arena:
	var a := Arena.new()
	a.time = 10.0
	a.vp[0] = {"choices": choices, "choice_lv": [1, 1, 1], "banishes": banishes, "redraws": 2, "offer": offer,
		"draws": 1, "alive": true}
	a._tray_dealt[0] = [offer, -10.0, 7, false] # face up long ago
	a._tray_open[0] = true
	return a


## Frees the arena and the nodes it made but never put in a tree (it never entered one here).
func _free(a: Arena) -> void:
	for prop: Dictionary in a.get_property_list():
		var v: Variant = a.get(prop["name"])
		if v is Node and is_instance_valid(v) and v != a and (v as Node).get_parent() == null:
			(v as Node).free()
	a.free()


## A Minor Arcana card cannot be banished, so its button takes it at once instead of starting a hold.
func test_a_minor_arcana_card_is_taken_at_once() -> void:
	var a := _arena([Upgrades.M_CUPS, Upgrades.POWER] as Array[int], 2, 5)
	ArenaTray._press_card(a, 0, 0)
	assert_eq(a._pick_sent.get(0, []), [0, 5], "a Minor Arcana press did not take the card")
	assert_eq(ArenaTray._hold_left(a, 0, 0), 0.0, "a Minor Arcana card started a banish hold")
	ArenaTray._press_card(a, 0, 1)
	_free(a)


## A hold started on one arena never banishes on the next one (holds survive in a static).
func test_a_hold_does_not_outlive_its_arena() -> void:
	var a := _arena([Upgrades.POWER, Upgrades.QUICK] as Array[int], 2, 5)
	ArenaTray._press_card(a, 0, 0)
	assert_true(ArenaTray._hold_left(a, 0, 0) >= 0.0)
	_free(a)
	var b := _arena([Upgrades.POWER, Upgrades.QUICK] as Array[int], 2, 5)
	b.time = 30.0
	ArenaTray._update_hold(b, 0)
	assert_false(b._pick_sent.has(0), "a hold from the last arena banished a card on this one")
	assert_eq(ArenaTray._hold_left(b, 0, 0), 0.0)
	_free(b)


## A card held for BANISH_HOLD seconds sends a banish for that card, once.
func test_a_held_card_sends_its_banish() -> void:
	var a := _arena([Upgrades.POWER, Upgrades.QUICK] as Array[int], 2, 5)
	ArenaTray._press_card(a, 0, 1)
	assert_false(a._pick_sent.has(0), "a press with banishes left took the card at once")
	a.time += ArenaTray.BANISH_HOLD + 0.01
	ArenaTray._update_hold(a, 0)
	assert_eq(a._pick_sent.get(0, []), [Upgrades.BANISH_INPUT + 1, 5])
	_free(a)


# The footer's redraw by click or tap (job U5): the mouse-only and touch player's way to redraw.

## A keyboard-and-mouse seat 0 on this machine with `redraws` left; returns the roster to put back.
func _mouse_seat(a: Arena, redraws: int) -> Array:
	var was: Array = Net.roster.duplicate(true)
	Net.roster = [{"slot": 0, "peer": Net.my_peer, "device": G.DEV_KBM, "ai": false}]
	a.vp[0].redraws = redraws
	a.vp[0].slot = 0
	a.vp[0].pos = Vector2(240, 200)
	return was


func _click(a: Arena, at: Vector2, touch: bool = false) -> bool:
	var ev: InputEvent
	if touch:
		var t := InputEventScreenTouch.new()
		t.pressed = true
		t.position = at
		ev = t
	else:
		var m := InputEventMouseButton.new()
		m.pressed = true
		m.button_index = MOUSE_BUTTON_LEFT
		m.position = at
		ev = m
	return ArenaTray._tray_input(a, ev)


func test_a_click_on_the_footers_redraw_redraws() -> void:
	for touch: bool in [false, true]:
		var a := _arena([Upgrades.POWER, Upgrades.QUICK, Upgrades.SWIFT] as Array[int], 0, 5)
		var was := _mouse_seat(a, 2)
		var r := ArenaTray._redraw_rect(a, 0)
		assert_true(r.size.x > 0.0, "the redraw tool has its rect")
		assert_true(_click(a, r.get_center(), touch))
		assert_eq(a._pick_sent.get(0, []), [Upgrades.REDRAW_INPUT, 5], "a %s on the redraw sends it" % ("tap" if touch else "click"))
		assert_true(ArenaTray._tray_shown(a, 0), "the tray stays open")
		Net.roster = was
		_free(a)


func test_a_click_on_a_spent_redraw_sends_nothing() -> void:
	for touch: bool in [false, true]:
		var a := _arena([Upgrades.POWER, Upgrades.QUICK, Upgrades.SWIFT] as Array[int], 0, 5)
		var was := _mouse_seat(a, 0)
		assert_true(_click(a, ArenaTray._redraw_rect(a, 0).get_center(), touch), "the click is used")
		assert_false(a._pick_sent.has(0), "no redraws left: nothing is sent")
		assert_true(ArenaTray._tray_shown(a, 0))
		Net.roster = was
		_free(a)


func test_a_click_elsewhere_in_the_footer_still_hides_the_tray() -> void:
	for touch: bool in [false, true]:
		var a := _arena([Upgrades.POWER, Upgrades.QUICK, Upgrades.SWIFT] as Array[int], 0, 5)
		var was := _mouse_seat(a, 2)
		var fy := ArenaTray._tray_rect(a, 0).end.y - 8.0
		assert_true(_click(a, Vector2(ArenaTray.TRAY_X[0] + 100, fy + 3), touch))
		assert_false(ArenaTray._tray_shown(a, 0), "the footer with HIDE hides the tray")
		assert_false(a._pick_sent.has(0))
		Net.roster = was
		_free(a)


func test_a_click_on_the_last_rows_foot_presses_its_card() -> void:
	for touch: bool in [false, true]:
		var a := _arena([Upgrades.POWER, Upgrades.QUICK, Upgrades.SWIFT] as Array[int], 0, 5)
		var was := _mouse_seat(a, 2)
		var redraw := ArenaTray._redraw_rect(a, 0)
		var last := ArenaTray._tray_row_rect(a, 0, 2)
		var x := redraw.get_center().x
		assert_true(_click(a, Vector2(x, last.end.y - 1), touch))
		assert_eq(a._pick_sent.get(0, []), [2, 5], "the last row's bottom pixel takes its card, no redraw")
		Net.roster = was
		_free(a)
		var b := _arena([Upgrades.POWER, Upgrades.QUICK, Upgrades.SWIFT] as Array[int], 0, 5)
		was = _mouse_seat(b, 2)
		assert_true(_click(b, Vector2(x, last.end.y - 2), touch))
		assert_eq(b._pick_sent.get(0, []), [2, 5], "and the one above it")
		Net.roster = was
		_free(b)
		var c := _arena([Upgrades.POWER, Upgrades.QUICK, Upgrades.SWIFT] as Array[int], 0, 5)
		was = _mouse_seat(c, 2)
		assert_true(_click(c, Vector2(ArenaTray._tray_row_rect(c, 0, 0).get_center()), touch))
		assert_eq(c._pick_sent.get(0, []), [0, 5], "a click on a row still presses that card")
		Net.roster = was
		_free(c)


## A press she makes herself teaches the lesson (job U5, Contract 15): a click on the redraw, on a lesson state of
## the test's own (a headless run is scripted and teaches nothing).
func test_a_press_teaches_its_lesson() -> void:
	var a := _arena([Upgrades.POWER, Upgrades.QUICK, Upgrades.SWIFT] as Array[int], 0, 5)
	var was := _mouse_seat(a, 2)
	var st := ArenaLessonView.make_state(true, Profile.new(), false)
	ArenaLessonView.seat_in(st, 0, G.DEV_KBM, true)
	a.set_meta(ArenaLessonView.META, st)
	_click(a, ArenaTray._redraw_rect(a, 0).get_center())
	assert_true(st.profile.talked.has("lesson/redraw"), "the click's redraw is learned")
	ArenaTray._set_tray(a, 0, false)
	ArenaTray._set_tray(a, 0, true)
	assert_true(st.profile.talked.has("lesson/cards"), "opening her own tray is learned")
	Net.roster = was
	_free(a)


## A seat's button is its Glyphs picture, in the seat's own family (Glyphs.seat_family): its words and its width.
func test_a_seats_button_is_its_glyphs_picture() -> void:
	var a := _arena([Upgrades.POWER, Upgrades.QUICK] as Array[int], 2, 5)
	var was: Array = Net.roster.duplicate(true)
	var was_touch := G.touch_active
	var was_last := PlayerInput.last_device
	PlayerInput.last_device = PlayerInput.NO_DEVICE
	Net.roster = [{"slot": 0, "peer": Net.my_peer, "device": G.DEV_KBM, "ai": false},
		{"slot": 1, "peer": Net.my_peer, "device": G.DEV_KB2, "ai": false},
		{"slot": 2, "peer": Net.my_peer, "device": 0, "ai": false}]
	G.touch_active = false
	assert_eq(ArenaTray.button_words(a, &"nova", 0), "SPACE")
	assert_eq(ArenaTray.button_words(a, &"nova", 1), "ENTER")
	assert_eq(ArenaTray.button_words(a, &"nova", 2), "RB")
	assert_eq(ArenaTray.button_words(a, &"cards", 3), "E", "a remote seat: the table's family, the keyboard's until somebody presses")
	assert_eq(ArenaTray.button_width(a, &"nova", 0), 31, "the SPACE keycap")
	assert_eq(ArenaTray.button_width(a, &"nova", 2), 13, "the RB bumper")
	assert_eq(ArenaTray.button_width(a, &"cards", 1), 7, "the I keycap")
	assert_eq(ArenaTray.button_width(a, &"redraw", 2), 9, "the d-pad")
	G.touch_active = true
	assert_eq(ArenaTray.button_words(a, &"confirm", 0), "TAP", "a phone taps")
	assert_eq(ArenaTray.button_words(a, &"nova", 0), "SPACE", "and elsewhere has the keyboard's words and pictures")
	assert_eq(ArenaTray.button_width(a, &"nova", 0), Glyphs.width(&"nova", Glyphs.TOUCH))
	assert_eq(ArenaTray.button_words(a, &"nova", 2), "RB", "a pad on a phone is a pad")
	G.touch_active = was_touch
	PlayerInput.last_device = was_last
	Net.roster = was
	_free(a)
