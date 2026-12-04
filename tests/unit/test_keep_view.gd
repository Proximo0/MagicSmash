extends TestCase
## KEEP on the results screen (game/arena/results_view.gd, the keep_* functions; docs/content_list.md § 46): a box
## under the column of each of this machine's seats that booked a kept piece (Profile.last_keep), stepped by that
## seat's own sideways press (its keys, its pad, a tap on the box for the mouse seat), never holding up the others;
## the keepsake on the HUD's row (ArenaViewSync reads World.P_KEEP).

var _roster_was: Array = []
var _peer_was := 1
var _devices_was: Array[int] = []
var _profile_was: Profile = null


func _setup(slots: Array, keep: Dictionary) -> Arena:
	_roster_was = Net.roster.duplicate(true)
	_peer_was = Net.my_peer
	_devices_was = G.local_devices.duplicate()
	_profile_was = Save.profile
	var p := Profile.new()
	p.heroes = [Hero.new(), Hero.new(), Hero.new(), Hero.new()]
	p.unlocks["satchel"] = 2
	p.last_keep = keep
	for slot: int in keep:
		var e: Dictionary = keep[slot]
		var first: Array = (e["list"] as Array)[0]
		p.heroes[int(e["hero"])].pockets = [{"kind": Hero.POCKET_ARMOR, "key": Loot.item_key(int(first[0])), "tier": int(first[1])}]
	Save.profile = p
	Net.my_peer = 1
	Net.roster = []
	var devices := [G.DEV_KBM, 0, 1, 2]
	G.local_devices = []
	for s: int in slots:
		Net.roster.append({"slot": s, "peer": 1, "device": devices[s], "ai": false, "away": false})
		G.local_devices.append(devices[s])
	var a := Arena.new()
	a.time = 10.0
	a.game_over = true
	a.game_over_t = 3.0
	a.results = Results.new(slots)
	for s: int in slots:
		a.vp[s] = {"slot": s, "score": 100, "alive": true}
	return a


func _done(a: Arena) -> void:
	Net.roster = _roster_was
	Net.my_peer = _peer_was
	G.local_devices = _devices_was
	Save.profile = _profile_was
	for i: int in range(Sfx._fades.size()): # the steps' sounds: none left playing at exit
		if Sfx._fades[i] != null:
			(Sfx._fades[i] as Tween).kill()
			Sfx._fades[i] = null
	for pl: AudioStreamPlayer in Sfx._players:
		pl.stop()
	for prop: Dictionary in a.get_property_list():
		var v: Variant = a.get(prop["name"])
		if v is Node and is_instance_valid(v) and v != a and (v as Node).get_parent() == null:
			(v as Node).free()
	a.free()


func _entry(hero: int, list: Array) -> Dictionary:
	var l: Array = []
	for f: Array in list:
		l.append([Loot.index_of(f[0]), int(f[1])])
	return {"hero": hero, "list": l, "pick": 0}


func _key(code: Key, pressed: bool = true) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = pressed
	return e


func _pad(device: int, button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = button
	e.pressed = true
	return e


func _click(at: Vector2) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = at
	return e


## A box sits under its seat's column card, inside the column and the screen, for one, two and four seats; none on
## the damage page, none for a seat that booked nothing.
func test_boxes_sit_under_their_columns() -> void:
	for slots: Array in [[0], [0, 1], [0, 1, 2, 3]]:
		var keep := {}
		for s: int in slots:
			keep[s] = _entry(s, [["focus", Loot.LEGENDARY], ["might", Loot.RARE]])
		var a := _setup(slots, keep)
		assert_true(ArenaResultsView.keep_shown(a))
		for s: int in slots:
			var r := ArenaResultsView.keep_rect(a, s)
			var cx := ArenaResultsView.column_center(a, s)
			assert_true(r.has_area(), "%d seats: seat %d has a box" % [slots.size(), s])
			assert_near(r.get_center().x, cx, 0.6, "under its column")
			assert_true(r.position.y >= ArenaResultsView.KEEP_Y and r.position.y + r.size.y <= ArenaResultsView.KEEP_Y + ArenaResultsView.KEEP_H)
			assert_true(Rect2(Vector2.ZERO, G.SCREEN).encloses(r), "on the screen")
			assert_true(r.size.x <= ArenaResultsView.KEEP_W)
		a.results_page = ArenaResultsView.DMG_PAGE
		assert_false(ArenaResultsView.keep_shown(a), "the damage page ends the choice")
		assert_false(ArenaResultsView.keep_rect(a, slots[0]).has_area())
		_done(a)
	var b := _setup([0, 1], {1: _entry(1, [["ward", Loot.EPIC]])})
	assert_false(ArenaResultsView.keep_rect(b, 0).has_area(), "seat 0 booked nothing")
	assert_true(ArenaResultsView.keep_rect(b, 1).has_area())
	_done(b)


## Every line a box can write fits inside it: each armour name between the arrows, each tier word and stat at every
## tier right of the picture, NOTHING's words, the WORN NEXT RUN legend, and both press lines in every family's
## pictures (a KEPT line's tick included).
func test_box_words_fit() -> void:
	var a := _setup([0], {0: _entry(0, [["focus", Loot.LEGENDARY]])})
	var r := ArenaResultsView.keep_rect(a, 0)
	var beside := r.size.x - ArenaResultsView.KEEP_ICON_AT.x - SatchelArt.ICON - 4
	for i: int in range(Loot.count()):
		if Loot.kind(i) != Loot.KIND_ARMOR:
			continue
		assert_true(PixelFont.text_width(Loot.item_name(i), 1) <= r.size.x - 4, Loot.item_name(i) + " fits")
		for tier: int in range(Loot.COMMON, Loot.LEGENDARY + 1):
			assert_true(PixelFont.text_width(Loot.armor_words(i, tier), 1) <= beside, Loot.armor_words(i, tier) + " fits")
			assert_true(PixelFont.text_width(String(Loot.RARITY_NAMES[tier]), 1) <= beside)
	for words: String in [ArenaResultsView.KEEP_FREE, ArenaResultsView.KEEP_FREE_WHY]:
		assert_true(PixelFont.text_width(words, 1) <= beside, words + " fits")
	assert_true(PixelFont.text_width(ArenaResultsView.KEEP_NOTHING, 1) <= r.size.x - 4)
	assert_true(PixelFont.text_width(ArenaResultsView.KEEP_LEGEND, 1) <= r.size.x - 8, "the legend on the top edge")
	for f: int in [Glyphs.KEYBOARD, Glyphs.KEYBOARD2, Glyphs.XBOX, Glyphs.PLAYSTATION, Glyphs.SWITCH, Glyphs.TOUCH]:
		for kept: bool in [false, true]:
			assert_true(ArenaResultsView.keep_press_width(kept, f) <= r.size.x - 4, "the press line fits, family %d" % f)
	assert_true(ArenaResultsView.keep_press(false, Glyphs.XBOX).has(&"confirm"), "her confirm keeps it")
	assert_true(ArenaResultsView.keep_press(true, Glyphs.XBOX).has(&"back"), "her back takes the mark off")
	_done(a)


## A seat's own sideways press steps her pick (right: 0, 1, ..., NOTHING, 0; left the other way) and is consumed; a
## press of a seat without a box, an up or down press and a key let go are not.
func test_each_seat_steps_her_own_pick() -> void:
	var a := _setup([0, 1, 2], {0: _entry(0, [["focus", Loot.LEGENDARY], ["swift", Loot.RARE]]),
		1: _entry(1, [["ward", Loot.EPIC]])})
	var p := Save.profile
	assert_true(ArenaResultsView.keep_input(a, _key(KEY_RIGHT)), "the keyboard seat's right")
	assert_eq(int(p.last_keep[0]["pick"]), 1)
	assert_eq(p.heroes[0].pockets, [{"kind": "armor", "key": "swift", "tier": Loot.RARE}])
	assert_true(ArenaResultsView.keep_input(a, _key(KEY_D)))
	assert_eq(int(p.last_keep[0]["pick"]), -1, "then NOTHING")
	assert_eq(p.heroes[0].pockets, [])
	assert_true(ArenaResultsView.keep_input(a, _key(KEY_D)))
	assert_eq(int(p.last_keep[0]["pick"]), 0, "and round")
	assert_true(ArenaResultsView.keep_input(a, _key(KEY_A)))
	assert_eq(int(p.last_keep[0]["pick"]), -1, "left goes back")
	assert_true(ArenaResultsView.keep_input(a, _pad(0, JOY_BUTTON_DPAD_RIGHT)), "seat 1's pad")
	assert_eq(int(p.last_keep[1]["pick"]), -1)
	assert_eq(int(p.last_keep[0]["pick"]), -1, "seat 0 untouched")
	assert_false(ArenaResultsView.keep_input(a, _pad(1, JOY_BUTTON_DPAD_RIGHT)), "seat 2 has no box")
	assert_false(ArenaResultsView.keep_input(a, _pad(5, JOY_BUTTON_DPAD_LEFT)), "no seat")
	assert_false(ArenaResultsView.keep_input(a, _key(KEY_UP)), "up still turns the page")
	assert_false(ArenaResultsView.keep_input(a, _key(KEY_RIGHT, false)), "a key let go")
	var stick := InputEventJoypadMotion.new()
	stick.device = 0
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = 0.0
	assert_false(ArenaResultsView.keep_input(a, stick), "a stick at rest")
	stick.axis_value = 0.9
	assert_true(ArenaResultsView.keep_input(a, stick), "a stick pushed past its edge")
	assert_eq(int(p.last_keep[1]["pick"]), 0)
	a.results_page = ArenaResultsView.DMG_PAGE
	assert_false(ArenaResultsView.keep_input(a, _key(KEY_RIGHT)), "not on the damage page")
	_done(a)


## Her confirm marks her own box KEPT (consumed); once KEPT her confirm is the page's again. Her back takes the mark
## off, a step does too; a seat without a box, or with no mark, leaves back and confirm to the page. Her pick is in
## her pocket all along.
func test_kept_marks_and_undo() -> void:
	var a := _setup([0, 1, 2], {0: _entry(0, [["focus", Loot.LEGENDARY], ["swift", Loot.RARE]]),
		1: _entry(1, [["ward", Loot.EPIC]])})
	var p := Save.profile
	assert_false(ArenaResultsView.keep_kept(a, 0))
	assert_false(ArenaResultsView.keep_input(a, _key(KEY_ESCAPE)), "no mark to take off")
	assert_true(ArenaResultsView.keep_input(a, _key(KEY_ENTER)), "the keyboard seat's confirm marks hers")
	assert_true(ArenaResultsView.keep_kept(a, 0))
	assert_false(ArenaResultsView.keep_kept(a, 1), "seat 1's is her own")
	assert_eq(p.heroes[0].pockets, [{"kind": "armor", "key": "focus", "tier": Loot.LEGENDARY}], "in her pocket")
	assert_false(ArenaResultsView.keep_input(a, _key(KEY_ENTER)), "then her confirm turns the page")
	assert_true(ArenaResultsView.keep_input(a, _pad(0, JOY_BUTTON_A)), "seat 1's pad marks hers")
	assert_true(ArenaResultsView.keep_kept(a, 1))
	assert_false(ArenaResultsView.keep_input(a, _pad(1, JOY_BUTTON_A)), "seat 2 has no box: the page's")
	assert_true(ArenaResultsView.keep_input(a, _key(KEY_ESCAPE)), "her back takes the mark off")
	assert_false(ArenaResultsView.keep_kept(a, 0))
	assert_true(ArenaResultsView.keep_kept(a, 1), "not seat 1's")
	assert_eq(p.heroes[0].pockets, [{"kind": "armor", "key": "focus", "tier": Loot.LEGENDARY}], "still in her pocket")
	assert_true(ArenaResultsView.keep_input(a, _pad(0, JOY_BUTTON_DPAD_RIGHT)), "a step")
	assert_false(ArenaResultsView.keep_kept(a, 1), "takes the mark off: she is choosing again")
	assert_eq(int(p.last_keep[1]["pick"]), -1)
	assert_true(ArenaResultsView.keep_mark(a, 1, true))
	assert_false(ArenaResultsView.keep_mark(a, 2, true), "no box, no mark")
	a.game_over_t = ArenaResultsView.KEEP_FROM - 0.1
	assert_false(ArenaResultsView.keep_input(a, _key(KEY_ENTER)), "before the boxes take presses")
	_done(a)


## The mouse seat's box takes a tap or a click: its left third steps left, its right third right, its middle marks it
## KEPT and takes the mark off; one elsewhere, or on another seat's box, is the screen's as before.
func test_a_click_on_the_box() -> void:
	var a := _setup([0, 1], {0: _entry(0, [["focus", Loot.LEGENDARY], ["swift", Loot.RARE]]),
		1: _entry(1, [["ward", Loot.EPIC]])})
	var r0 := ArenaResultsView.keep_rect(a, 0)
	var r1 := ArenaResultsView.keep_rect(a, 1)
	var right := Vector2(r0.end.x - 4, r0.get_center().y)
	var left := Vector2(r0.position.x + 4, r0.get_center().y)
	assert_true(ArenaResultsView.keep_input(a, _click(right)))
	assert_eq(int(Save.profile.last_keep[0]["pick"]), 1)
	assert_true(ArenaResultsView.keep_input(a, _click(left)))
	assert_eq(int(Save.profile.last_keep[0]["pick"]), 0)
	assert_true(ArenaResultsView.keep_input(a, _click(r0.get_center())), "the middle marks it")
	assert_true(ArenaResultsView.keep_kept(a, 0))
	assert_true(ArenaResultsView.keep_input(a, _click(r0.get_center())), "and takes the mark off")
	assert_false(ArenaResultsView.keep_kept(a, 0))
	assert_false(ArenaResultsView.keep_input(a, _click(Vector2(240, 250))), "a click elsewhere")
	assert_false(ArenaResultsView.keep_input(a, _click(r1.get_center())), "another seat's box is her pad's")
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	tap.position = right
	assert_true(ArenaResultsView.keep_input(a, tap))
	assert_eq(int(Save.profile.last_keep[0]["pick"]), 1)
	_done(a)


## The moments give way to the boxes: one line between a box's foot and the page's foot, a blank row from each; with
## no box the page is as before, a keepsake the run won leading its moments.
func test_the_moments_give_way() -> void:
	var a := _setup([0, 1], {0: _entry(0, [["focus", Loot.LEGENDARY]])})
	assert_eq(ArenaResultsView.moments_y(a), ArenaResultsView.KEEP_LINE_Y)
	assert_eq(ArenaResultsView.moment_rows(a), 1)
	var box := ArenaResultsView.keep_rect(a, 0)
	assert_true(ArenaResultsView.KEEP_LINE_Y >= box.end.y + 6, "a gap under the boxes")
	assert_true(ArenaResultsView.KEEP_LINE_Y + PixelFont.H + 6 <= ArenaResultsView.DEED_FOOT_Y, "and above the foot")
	assert_true(box.position.y - 3 >= 54 + 88, "the legend under the column card")
	_done(a)
	var b := _setup([0, 1], {})
	assert_false(ArenaResultsView.keep_shown(b))
	assert_eq(ArenaResultsView.moments_y(b), 150)
	assert_eq(ArenaResultsView.moment_rows(b), Results.SHOWN_MOMENTS)
	_done(b)


## The KEEP boxes and the class level-up rows (class level 5's plates, docs/content_list.md § 47) share the room under
## the columns (ArenaResultsView.first_page): with no box the rows keep their place, under the boxes they take the one
## line's, after a keepsake's band, the foot lines moving down as far as FOOT_LOW; one seat, two or four (the rows are
## centred, the boxes under their columns: only the rows' heights matter), deeds or none, nothing overlaps, and rows the
## first page cannot hold go under the damage page's cards.
func test_class_rows_share_the_room_with_the_boxes() -> void:
	var lv: Array = ["P1 GRAKK REACHES CLASS LEVEL 5", Color.WHITE, 0, -1]
	var second: Array = ["PROVOKE II: PROVOKED FOES TAKE +25% DAMAGE", Color.WHITE, 0, Classes.SK_PROVOKE]
	var band_foot := ArenaResultsView.KEEP_LINE_Y - ArenaResultsView.KEEPSAKE_BAND_UP + int(ArenaResultsView.KEEPSAKE_BAND_H) - 1
	for rows: Array in [[lv], [lv, second], [lv, second, lv], [lv, second, lv, second], [lv, lv, lv, lv]]:
		var size := ArenaResultsView.class_lines_size(rows)
		var plate_first: bool = rows.size() > 1 and int((rows[1] as Array)[3]) >= 0
		for boxes: bool in [false, true]:
			for won: int in [0, 1]:
				for deeds: int in [0, 1, 3]:
					var lay := ArenaResultsView.first_page(rows, won, boxes, deeds)
					var tag := "%d rows, boxes %s, keepsakes %d, deeds %d" % [rows.size(), boxes, won, deeds]
					var drop := int(lay.drop)
					var foot := (ArenaResultsView.DEED_FOOT_Y if deeds > 0 else ArenaResultsView.FOOT_Y) + drop
					var prompt := int(lay.prompt_y)
					assert_true(prompt <= ArenaResultsView.FOOT_LOW, tag + ": the prompt stays on the screen")
					var last := (ArenaResultsView.DEED_FIRST_Y + ArenaResultsView.DEED_STEP * (deeds - 1) if deeds > 0
						else ArenaResultsView.FOOT_Y + ArenaResultsView.FOOT_STEP) + drop
					assert_true(last + PixelFont.H < prompt, tag + ": the foot lines end over the prompt")
					var y := int(lay.class_y)
					if y < 0:
						var under := ArenaResultsView.DMG_Y - 4 + ArenaResultsView.DMG_ROW_Y + 12 \
							+ ArenaResultsView.DMG_ROW_STEP * Results.DAMAGE_ROWS + ArenaResultsView.DMG_CLASS_GAP - ArenaResultsView.PLATE_TOP
						assert_true(under + size.y + 2 <= ArenaResultsView.DEED_PROMPT_Y, tag + ": the damage page holds them")
						assert_eq(drop, 0, tag + ": the first page as it is without them")
						assert_eq(prompt, ArenaResultsView.DEED_PROMPT_Y if deeds > 0 else ArenaResultsView.PROMPT_Y)
						continue
					assert_true(y + size.y + 2 <= foot, tag + ": they end over the foot lines")
					if bool(lay.ending):
						assert_true(y + size.y + 2 <= ArenaResultsView.ENDING_Y, tag + ": and over the ending")
					var top := y + (ArenaResultsView.PLATE_TOP if plate_first else 0)
					if boxes:
						assert_true(top > ArenaResultsView.KEEP_Y + ArenaResultsView.KEEP_H, tag + ": under the boxes")
						if won > 0:
							assert_true(top > band_foot + 1, tag + ": under the keepsake's band")
						assert_eq(int(lay.moments), 0, tag + ": the best moment gives way to them")
					else:
						assert_eq(y, ArenaResultsView.CLASS_Y, tag + ": their place under the columns")
						assert_true(top >= 54 + 88, tag + ": under the column cards")
	assert_true(int(ArenaResultsView.first_page([lv, second], 0, true, 1).class_y) >= 0,
		"a level 5 plate fits under the boxes beside the climb hint")
	assert_true(int(ArenaResultsView.first_page([lv, second, lv], 0, true, 2).class_y) >= 0,
		"and the other hero's level row with it, over two deed lines")
	assert_eq(int(ArenaResultsView.first_page([lv, second, lv, second], 0, true, 1).class_y), -1,
		"two plates, two boxes and a deed line are more than the page: the damage page shows the plates")
	assert_true(int(ArenaResultsView.first_page([lv, second, lv, second], 0, true, 0).class_y) >= 0, "two plates after a win")
	assert_true(int(ArenaResultsView.first_page([lv, second, lv, second], 0, false, 3).class_y) >= 0, "with no box as before")
	var a := _setup([0, 1], {0: _entry(0, [["focus", Loot.LEGENDARY]]), 1: _entry(1, [["might", Loot.RARE]])})
	var p := Save.profile
	p.heroes[0] = Hero.make(Races.ORC, Classes.KNIGHT, 0, "GRAKK")
	p.heroes[1] = Hero.make(Races.DWARF, Classes.PRIEST, 0, "BRUNA")
	for h: Hero in [p.heroes[0], p.heroes[1]]:
		h.level = Classes.SECOND_LEVEL
	p.last_hero_levels = {0: 1, 1: 1}
	assert_true(ArenaResultsView.class_rows_later(a), "two plates and two boxes on a lost run before a win: page two")
	assert_true(ArenaResultsView.has_damage_page(a), "so the first page leads to it, with no damage dealt")
	a.victory = true
	assert_false(ArenaResultsView.class_rows_later(a), "after a win the foot makes room for both")
	assert_false(ArenaResultsView.has_damage_page(a))
	_done(a)


## The keepsakes the run won reach the results line with the seat that found each.
func test_the_keepsake_line_names_its_finder() -> void:
	var a := _setup([0, 1], {})
	var p := Save.profile
	p.heroes[1].keepsake = ""
	var rec := Results.new([0, 1])
	rec.add_find(1, Loot.index_of("ward"), Loot.ULTRA)
	rec.add_find(1, Loot.index_of("might"), Loot.RARE)
	p.finish_run({"seconds": 60.0, "results": rec, "seats": {0: 0, 1: 1}})
	assert_eq(ArenaResultsView.keepsakes_won(), [[Loot.index_of("ward"), 1]])
	assert_eq(p.heroes[1].keepsake, "ward", "worn by her who found it")
	assert_true(ArenaResultsView.keep_shown(a), "her other find has a box")
	assert_true(PixelFont.text_width(ArenaResultsView.KEEPSAKE_HEAD + "  GAUNTLETS OF TYR  " + ArenaResultsView.KEEPSAKE_TAIL)
		+ SatchelArt.ICON + 4 <= 470, "the longest line fits the screen")
	_done(a)


## The wizard row's P_KEEP reaches the view as `keep` (a LAN guest's HUD and glint read it).
func test_the_view_reads_p_keep() -> void:
	var w := World.new([0, 1], 7, Tuning.new())
	var h := Hero.new().to_dict()
	h["keepsake"] = "ward"
	w.apply_hero(w.players[1], h)
	var a := Arena.new()
	ArenaViewSync._apply_snapshot(a, w.snapshot(), true)
	assert_eq(int(a.vp[0].keep), -1)
	assert_eq(int(a.vp[1].keep), Loot.index_of("ward"))
	for prop: Dictionary in a.get_property_list():
		var v: Variant = a.get(prop["name"])
		if v is Node and is_instance_valid(v) and v != a and (v as Node).get_parent() == null:
			(v as Node).free()
	a.free()
