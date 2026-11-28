extends TestCase
## Glyphs (game/ui/glyphs.gd): the family of a pad name and of a device, the 28 actions' pictures and words, the hint
## lines, and PlayerInput's binding table the pictures stand on (who pressed last, and that every entry of every row
## makes its reader answer while a near miss does not). The drawing itself is checked in pictures: a draw_* call
## outside a node's _draw is an engine error.

const PAD_A := 3 ## a pad's device id in these tests
const TITLE := "res://game/ui/title.gd"
const SANCTUM_VIEW := "res://game/sanctum/sanctum_view.gd"
const NO_DEV := PlayerInput.NO_DEVICE

## Real pad names with the family each must get.
const NAMES_XBOX: Array[String] = ["Xbox 360 Controller", "Xbox One S Controller", "Xbox Series X Controller",
	"Xbox Wireless Controller", "XInput Gamepad", "Microsoft Xbox One", "PDP Xbox One Controller", "8BitDo M30 Xbox",
	"8BitDo Pro 2 for Xbox", "8BitDo SN30 Pro", "8BitDo Pro 2", "Steam Deck", "Steam Controller",
	"Steam Virtual Gamepad", "Nintendo GameCube Controller", "Nintendo Wii Remote", "NSO N64 Controller",
	"Logitech F310", "Google Stadia Controller", "Wireless Controller", "Revolution Pro Controller",
	"Thrustmaster eSwap Pro Controller", ""]
const NAMES_PLAYSTATION: Array[String] = ["PS3 Controller", "PS4 Controller", "PS5 Controller",
	"DualSense Wireless Controller", "DualSense Edge Wireless Controller", "Sony DualShock 4",
	"Sony PlayStation Controller", "Horipad 4 PS4", "Razer Wolverine PS5 Controller", "PS2 Controller"]
const NAMES_SWITCH: Array[String] = ["Nintendo Switch Pro Controller", "Nintendo Switch 2 Pro Controller",
	"Joy-Con (L)", "Joy-Con (R)", "Nintendo Switch Joy-Con (L)", "Nintendo Switch Combined Joy-Cons",
	"Horipad Switch Pro Controller", "Hori Switch Split Pad Pro", "PowerA Nintendo Switch Controller",
	"Nintendo Wii U Pro Controller"]

var _was_last: int
var _was_touch: bool
var _was_local: Array[int]
var _was_roster: Array


func _save() -> void:
	_was_last = PlayerInput.last_device
	_was_touch = G.touch_active
	_was_local = G.local_devices.duplicate()
	_was_roster = Net.roster


func _restore() -> void:
	PlayerInput.last_device = _was_last
	G.touch_active = _was_touch
	G.local_devices.assign(_was_local)
	Net.roster = _was_roster
	Glyphs.test_names = {}


func _key(code: Key, pressed: bool = true, echo: bool = false, loc: KeyLocation = KEY_LOCATION_UNSPECIFIED) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	e.echo = echo
	e.location = loc
	return e


func _rctrl(pressed: bool = true) -> InputEventKey:
	return _key(KEY_CTRL, pressed, false, KEY_LOCATION_RIGHT)


func _pad_button(button: JoyButton, pressed: bool = true, device: int = PAD_A) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = pressed
	e.device = device
	return e


func _axis(axis: JoyAxis, value: float, device: int = PAD_A) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	e.device = device
	return e


func _mouse(button: MouseButton, pressed: bool = true) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	return e


# ============================================================ families ===
func test_pad_names_get_their_family() -> void:
	for n in NAMES_XBOX:
		assert_eq(Glyphs.family_of_name(n), Glyphs.XBOX, "'%s' is Xbox" % n)
	for n in NAMES_PLAYSTATION:
		assert_eq(Glyphs.family_of_name(n), Glyphs.PLAYSTATION, "'%s' is PlayStation" % n)
	for n in NAMES_SWITCH:
		assert_eq(Glyphs.family_of_name(n), Glyphs.SWITCH, "'%s' is Switch" % n)


func test_pad_names_ignore_letter_case() -> void:
	assert_eq(Glyphs.family_of_name("ps5 controller"), Glyphs.PLAYSTATION)
	assert_eq(Glyphs.family_of_name("DUALSENSE WIRELESS CONTROLLER"), Glyphs.PLAYSTATION)
	assert_eq(Glyphs.family_of_name("NINTENDO SWITCH PRO CONTROLLER"), Glyphs.SWITCH)
	assert_eq(Glyphs.family_of_name("joy-con (l)"), Glyphs.SWITCH)
	assert_eq(Glyphs.family_of_name("XBOX ONE"), Glyphs.XBOX)
	assert_eq(Glyphs.family_of_name("nintendo gamecube controller"), Glyphs.XBOX)


func test_family_of_a_device() -> void:
	_save()
	G.touch_active = false
	PlayerInput.last_device = NO_DEV
	assert_eq(Glyphs.family_of(G.DEV_KBM), Glyphs.KEYBOARD)
	G.touch_active = true
	assert_eq(Glyphs.family_of(G.DEV_KBM), Glyphs.TOUCH)
	G.touch_active = false
	assert_eq(Glyphs.family_of(G.DEV_KB2), Glyphs.KEYBOARD2)
	Glyphs.test_names = {PAD_A: "PS5 Controller", 4: "Nintendo Switch Pro Controller"}
	assert_eq(Glyphs.family_of(PAD_A), Glyphs.PLAYSTATION)
	assert_eq(Glyphs.family_of(4), Glyphs.SWITCH)
	assert_eq(Glyphs.family_of(5), Glyphs.XBOX, "a pad with no name is Xbox")
	assert_eq(Glyphs.family_of(NO_DEV), Glyphs.KEYBOARD, "no device takes the table's, the keyboard's before any press")
	assert_eq(Glyphs.family_of(G.DEV_AI), Glyphs.KEYBOARD)
	PlayerInput.last_device = PAD_A
	assert_eq(Glyphs.family_of(G.DEV_AI), Glyphs.PLAYSTATION, "an apprentice takes the table's")
	_restore()


func test_the_table_follows_who_pressed_last() -> void:
	_save()
	G.touch_active = false
	G.local_devices.assign([])
	PlayerInput.last_device = NO_DEV
	assert_eq(Glyphs.table_family(), Glyphs.KEYBOARD, "before any press")
	Glyphs.test_names = {PAD_A: "Nintendo Switch Pro Controller"}
	PlayerInput.note_key(_pad_button(JOY_BUTTON_A))
	assert_eq(Glyphs.table_family(), Glyphs.SWITCH)
	PlayerInput.note_key(_key(KEY_A))
	assert_eq(Glyphs.table_family(), Glyphs.KEYBOARD)
	PlayerInput.note_key(_rctrl())
	assert_eq(Glyphs.table_family(), Glyphs.KEYBOARD2)
	_restore()


func test_a_seat_takes_its_own_devices_family() -> void:
	_save()
	G.touch_active = false
	PlayerInput.last_device = PAD_A
	Glyphs.test_names = {PAD_A: "PS5 Controller", 1: "Nintendo Switch Pro Controller"}
	Net.roster = [
		{"slot": 0, "peer": Net.my_peer, "device": PAD_A},
		{"slot": 1, "peer": Net.my_peer, "device": G.DEV_KB2},
		{"slot": 2, "peer": Net.my_peer + 1000, "device": 1}, # another peer's seat, its own pad id
		{"slot": 3, "peer": Net.my_peer, "device": G.DEV_AI, "ai": true},
	]
	assert_eq(Glyphs.seat_family(0), Glyphs.PLAYSTATION, "this machine's seat on a named pad")
	assert_eq(Glyphs.seat_family(1), Glyphs.KEYBOARD2)
	PlayerInput.last_device = G.DEV_KB2
	assert_eq(Glyphs.seat_family(2), Glyphs.KEYBOARD2, "another peer's seat takes the table's")
	assert_eq(Glyphs.seat_family(3), Glyphs.KEYBOARD2, "an apprentice's seat takes the table's")
	PlayerInput.last_device = PAD_A
	assert_eq(Glyphs.seat_family(3), Glyphs.PLAYSTATION)
	assert_eq(Glyphs.seat_family(1 + 5), Glyphs.PLAYSTATION, "an empty seat takes the table's")
	_restore()


# ============================================================ who pressed last ===
func _last_after(event: InputEvent) -> int:
	PlayerInput.last_device = 42
	PlayerInput.note_key(event)
	return PlayerInput.last_device


func test_last_device_follows_each_kind_of_press() -> void:
	_save()
	G.local_devices.assign([])
	assert_eq(_last_after(_key(KEY_Q)), G.DEV_KBM)
	assert_eq(_last_after(_key(KEY_LEFT)), G.DEV_KBM, "an arrow while seat 2 is not seated")
	assert_eq(_last_after(_rctrl()), G.DEV_KB2)
	G.local_devices.assign([G.DEV_KBM, G.DEV_KB2])
	assert_eq(_last_after(_key(KEY_LEFT)), G.DEV_KB2, "an arrow while seat 2 sits")
	assert_eq(_last_after(_key(KEY_A)), G.DEV_KBM)
	G.local_devices.assign([])
	assert_eq(_last_after(_mouse(MOUSE_BUTTON_LEFT)), G.DEV_KBM)
	assert_eq(_last_after(_mouse(MOUSE_BUTTON_WHEEL_DOWN)), G.DEV_KBM, "the wheel is the keyboard player's hand")
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	assert_eq(_last_after(touch), G.DEV_KBM)
	assert_eq(_last_after(_pad_button(JOY_BUTTON_START, true, 6)), 6)
	assert_eq(_last_after(_axis(JOY_AXIS_LEFT_X, PlayerInput.MOVE_DEAD + 0.01, 2)), 2)
	assert_eq(_last_after(_axis(JOY_AXIS_LEFT_Y, -(PlayerInput.MOVE_DEAD + 0.01), 2)), 2)
	assert_eq(_last_after(_axis(JOY_AXIS_RIGHT_X, PlayerInput.AIM_DEAD + 0.01, 1)), 1)
	assert_eq(_last_after(_axis(JOY_AXIS_RIGHT_Y, -(PlayerInput.AIM_DEAD + 0.01), 1)), 1)
	assert_eq(_last_after(_axis(JOY_AXIS_TRIGGER_RIGHT, PlayerInput.TRIGGER_DOWN + 0.01, 0)), 0)
	assert_eq(_last_after(_axis(JOY_AXIS_TRIGGER_LEFT, PlayerInput.TRIGGER_DOWN + 0.01, 0)), 0)
	_restore()


func test_last_device_ignores_what_is_no_press() -> void:
	_save()
	G.local_devices.assign([])
	var motion := InputEventMouseMotion.new()
	assert_eq(_last_after(motion), 42, "mouse motion")
	assert_eq(_last_after(_key(KEY_A, false)), 42, "a key release")
	assert_eq(_last_after(_key(KEY_A, true, true)), 42, "an echo")
	assert_eq(_last_after(_mouse(MOUSE_BUTTON_LEFT, false)), 42, "a mouse release")
	assert_eq(_last_after(_pad_button(JOY_BUTTON_A, false)), 42, "a pad release")
	var lift := InputEventScreenTouch.new()
	lift.pressed = false
	assert_eq(_last_after(lift), 42, "a touch release")
	assert_eq(_last_after(_axis(JOY_AXIS_LEFT_X, PlayerInput.MOVE_DEAD - 0.01)), 42, "a left stick in its dead zone")
	assert_eq(_last_after(_axis(JOY_AXIS_RIGHT_X, PlayerInput.AIM_DEAD - 0.01)), 42, "a right stick in its dead zone")
	assert_eq(_last_after(_axis(JOY_AXIS_TRIGGER_RIGHT, PlayerInput.TRIGGER_DOWN - 0.01)), 42, "a trigger half down")
	assert_eq(_last_after(_axis(JOY_AXIS_TRIGGER_LEFT, -1.0)), 42, "a trigger resting at -1")
	_restore()


func test_right_ctrl_is_still_recorded() -> void:
	_save()
	PlayerInput.note_key(_rctrl(true))
	assert_true(bool(PlayerInput._kb2_held.get(KEY_CTRL, false)))
	PlayerInput.note_key(_rctrl(false))
	assert_false(bool(PlayerInput._kb2_held.get(KEY_CTRL, false)))
	PlayerInput.note_key(_key(KEY_CTRL, true, false, KEY_LOCATION_LEFT))
	assert_false(bool(PlayerInput._kb2_held.get(KEY_CTRL, false)), "left Ctrl is not seat 2's fire")
	_restore()


# ============================================================ the pictures ===
func test_there_are_28_actions_and_the_twelve_u5_names() -> void:
	assert_eq(Glyphs.ACTIONS.size(), 28)
	for a: StringName in [&"nova", &"cards", &"card1", &"card2", &"card3", &"redraw", &"banish", &"confirm", &"back",
			&"move", &"aim", &"pause"]:
		assert_true(Glyphs.ACTIONS.has(a), a)
	for row: StringName in PlayerInput.BINDINGS:
		assert_true(Glyphs.ACTIONS.has(row), "the row %s has a picture" % row)
	assert_eq(PlayerInput.BINDINGS.size(), 20)


func test_every_action_has_a_9px_picture_words_and_entries_for_every_family() -> void:
	_save()
	G.local_devices.assign([])
	for seat2 in [false, true]:
		G.local_devices.assign([G.DEV_KBM, G.DEV_KB2] if seat2 else [])
		for a: StringName in Glyphs.ACTIONS:
			for f in 6:
				var tag := "%s/%s/seat2=%s" % [a, Glyphs.FAMILY_NAMES[f], seat2]
				var tex := Glyphs.texture(a, f)
				assert_true(tex != null, tag)
				assert_eq(tex.get_height(), 9, tag + " is 9 px tall")
				assert_eq(Glyphs.width(a, f), tex.get_width(), tag + " width")
				assert_true(tex.get_width() >= 7, tag + " is not empty")
				var img := tex.get_image()
				var lit := 0
				for y in 9:
					for x in img.get_width():
						if img.get_pixel(x, y).a > 0.0:
							lit += 1
				assert_true(lit > 20, tag + " has pixels")
				var w := Glyphs.words(a, f)
				assert_false(w.is_empty(), tag + " has words")
				for ch in w:
					assert_true(ch == " " or PixelFont.GLYPHS.has(ch), "%s: '%s' is in the font" % [tag, ch])
				var entries := Glyphs.shown(a, f)
				assert_false(entries.is_empty(), tag + " stands for something")
				for tri: Array in entries:
					var list: Array = (PlayerInput.BINDINGS[tri[0]] as Dictionary).get(tri[1], [])
					assert_true(list.has(tri[2]), "%s: %s is an entry of %s/%s" % [tag, tri[2], tri[0], tri[1]])
	_restore()


func test_a_picture_stands_for_what_the_game_reads() -> void:
	_save()
	G.local_devices.assign([])
	assert_eq(Glyphs.shown(&"confirm", Glyphs.KEYBOARD), [[&"confirm", "keys", KEY_ENTER]])
	assert_eq(Glyphs.shown(&"confirm", Glyphs.KEYBOARD2), [[&"confirm", "kb2", KEY_CTRL]])
	assert_eq(Glyphs.shown(&"confirm", Glyphs.XBOX), [[&"confirm", "pad", JOY_BUTTON_A]])
	assert_eq(Glyphs.shown(&"move", Glyphs.KEYBOARD).size(), 4, "a WASD keycap stands for four keys")
	assert_eq(Glyphs.shown(&"move", Glyphs.PLAYSTATION).size(), 2, "a stick for its two axes")
	assert_eq(Glyphs.shown(&"up_down", Glyphs.SWITCH).size(), 2)
	assert_eq(Glyphs.shown(&"banish", Glyphs.XBOX).size(), 3)
	assert_eq(Glyphs.shown(&"banish", Glyphs.KEYBOARD2), [[&"card1", "kb2", KEY_8], [&"card2", "kb2", KEY_9], [&"card3", "kb2", KEY_0]])
	assert_eq(Glyphs.shown(&"dpad", Glyphs.XBOX).size(), 4)
	_restore()


func _pixels(a: StringName, f: int) -> PackedByteArray:
	return Glyphs.texture(a, f).get_image().get_data()


func test_face_buttons_differ_between_xbox_playstation_and_switch() -> void:
	for a: StringName in [&"confirm", &"back", &"card1", &"card2", &"card3", &"add_apprentice", &"remove_apprentice", &"join",
			&"use", &"next", &"skip"]:
		var x := _pixels(a, Glyphs.XBOX)
		var p := _pixels(a, Glyphs.PLAYSTATION)
		var s := _pixels(a, Glyphs.SWITCH)
		assert_true(x != p, a + " Xbox vs PlayStation")
		assert_true(x != s, a + " Xbox vs Switch")
		assert_true(p != s, a + " PlayStation vs Switch")


func test_the_switchs_bottom_button_reads_b_and_the_playstations_is_a_cross() -> void:
	assert_eq(Glyphs.words(&"confirm", Glyphs.SWITCH), "B")
	assert_eq(Glyphs.words(&"confirm", Glyphs.PLAYSTATION), "CROSS")
	assert_eq(Glyphs.words(&"confirm", Glyphs.XBOX), "A")
	assert_eq(Glyphs.words(&"back", Glyphs.SWITCH), "A")
	assert_eq(Glyphs.words(&"invite", Glyphs.PLAYSTATION), "SELECT")
	assert_eq(Glyphs.words(&"invite", Glyphs.XBOX), "VIEW")
	assert_eq(Glyphs.words(&"pause", Glyphs.XBOX), "MENU")
	assert_eq(Glyphs.words(&"pause", Glyphs.PLAYSTATION), "OPTIONS")
	assert_eq(Glyphs.words(&"pause", Glyphs.SWITCH), "+")


func test_keyboard_seat_two_shows_seat_ones_where_it_has_no_key() -> void:
	_save()
	G.local_devices.assign([])
	for a: StringName in [&"back", &"skip", &"pause", &"begin", &"heroes", &"invite", &"add_apprentice", &"remove_apprentice"]:
		assert_eq(_pixels(a, Glyphs.KEYBOARD2), _pixels(a, Glyphs.KEYBOARD), a + " is seat 1's picture")
		assert_eq(Glyphs.words(a, Glyphs.KEYBOARD2), Glyphs.words(a, Glyphs.KEYBOARD), a + " words")
	assert_true(_pixels(&"confirm", Glyphs.KEYBOARD2) != _pixels(&"confirm", Glyphs.KEYBOARD))
	assert_eq(Glyphs.words(&"confirm", Glyphs.KEYBOARD2), "R CTRL")
	assert_eq(Glyphs.words(&"nova", Glyphs.KEYBOARD2), "ENTER")
	assert_eq(Glyphs.words(&"move", Glyphs.KEYBOARD2), "ARROWS")
	assert_eq(Glyphs.words(&"aim", Glyphs.KEYBOARD2), "R CTRL")
	assert_eq(Glyphs.words(&"banish", Glyphs.KEYBOARD2), "HOLD 8/9/0")
	assert_eq(Glyphs.words(&"banish", Glyphs.KEYBOARD), "HOLD 1/2/3")
	assert_eq(Glyphs.words(&"banish", Glyphs.XBOX), "HOLD X/Y/B")
	_restore()


func test_while_seat_two_sits_seat_one_walks_and_turns_on_wasd_and_the_mouse() -> void:
	_save()
	G.local_devices.assign([])
	assert_eq(Glyphs.words(&"left_right", Glyphs.KEYBOARD), "LEFT/RIGHT")
	assert_eq(Glyphs.words(&"aim", Glyphs.KEYBOARD), "ARROWS")
	var plain_lr := _pixels(&"left_right", Glyphs.KEYBOARD)
	var plain_aim := _pixels(&"aim", Glyphs.KEYBOARD)
	G.local_devices.assign([G.DEV_KBM, G.DEV_KB2])
	assert_eq(Glyphs.words(&"left_right", Glyphs.KEYBOARD), "A/D")
	assert_eq(Glyphs.words(&"left", Glyphs.KEYBOARD), "A")
	assert_eq(Glyphs.words(&"right", Glyphs.KEYBOARD), "D")
	assert_eq(Glyphs.words(&"aim", Glyphs.KEYBOARD), "MOUSE")
	assert_eq(Glyphs.shown(&"left_right", Glyphs.KEYBOARD), [[&"left", "keys", KEY_A], [&"right", "keys", KEY_D]])
	assert_eq(Glyphs.shown(&"aim", Glyphs.KEYBOARD), [[&"aim", "mouse", MOUSE_BUTTON_LEFT]])
	assert_true(_pixels(&"left_right", Glyphs.KEYBOARD) != plain_lr, "the picture changed with the seat")
	assert_true(_pixels(&"aim", Glyphs.KEYBOARD) != plain_aim, "the picture changed with the seat")
	assert_eq(Glyphs.words(&"left_right", Glyphs.KEYBOARD2), "LEFT/RIGHT", "seat 2's own arrows")
	assert_eq(Glyphs.words(&"up_down", Glyphs.KEYBOARD), "UP/DOWN", "up and down are not device-bound")
	G.local_devices.assign([])
	assert_eq(Glyphs.words(&"left_right", Glyphs.KEYBOARD), "LEFT/RIGHT")
	_restore()


func test_words_name_the_pads_buttons() -> void:
	assert_eq(Glyphs.words(&"nova", Glyphs.XBOX), "RB")
	assert_eq(Glyphs.words(&"nova", Glyphs.PLAYSTATION), "R1")
	assert_eq(Glyphs.words(&"nova", Glyphs.SWITCH), "R")
	assert_eq(Glyphs.words(&"cards", Glyphs.XBOX), "LB")
	assert_eq(Glyphs.words(&"cards", Glyphs.PLAYSTATION), "L1")
	assert_eq(Glyphs.words(&"card1", Glyphs.PLAYSTATION), "SQUARE")
	assert_eq(Glyphs.words(&"card2", Glyphs.PLAYSTATION), "TRIANGLE")
	assert_eq(Glyphs.words(&"card3", Glyphs.SWITCH), "A")
	assert_eq(Glyphs.words(&"move", Glyphs.XBOX), "LEFT STICK")
	assert_eq(Glyphs.words(&"aim", Glyphs.SWITCH), "RIGHT STICK")
	assert_eq(Glyphs.words(&"dpad", Glyphs.XBOX), "D-PAD")
	assert_eq(Glyphs.words(&"up_down", Glyphs.PLAYSTATION), "UP/DOWN")
	assert_eq(Glyphs.words(&"left_right", Glyphs.SWITCH), "LEFT/RIGHT")
	assert_eq(Glyphs.words(&"up", Glyphs.XBOX), "UP")
	assert_eq(Glyphs.words(&"redraw", Glyphs.XBOX), "DOWN")
	assert_eq(Glyphs.words(&"redraw", Glyphs.KEYBOARD), "R")
	assert_eq(Glyphs.words(&"redraw", Glyphs.KEYBOARD2), "O")
	assert_eq(Glyphs.words(&"dpad", Glyphs.KEYBOARD), "ARROWS")
	assert_eq(Glyphs.words(&"move", Glyphs.KEYBOARD), "WASD")
	assert_eq(Glyphs.words(&"add_apprentice", Glyphs.KEYBOARD), "+")
	assert_eq(Glyphs.words(&"remove_apprentice", Glyphs.KEYBOARD), "-")
	assert_eq(Glyphs.words(&"banish", Glyphs.PLAYSTATION), "HOLD SQUARE/TRIANGLE/CIRCLE")


func test_touch_says_tap_where_it_taps_and_shows_the_keyboard_elsewhere() -> void:
	_save()
	G.local_devices.assign([])
	for a: StringName in [&"confirm", &"join", &"use", &"next", &"begin"]:
		assert_eq(Glyphs.words(a, Glyphs.TOUCH), "TAP", a)
	for a: StringName in [&"back", &"skip", &"nova", &"move", &"heroes", &"up_down"]:
		assert_eq(Glyphs.words(a, Glyphs.TOUCH), Glyphs.words(a, Glyphs.KEYBOARD), a)
		assert_eq(_pixels(a, Glyphs.TOUCH), _pixels(a, Glyphs.KEYBOARD), a + " draws the keyboard's")
	_restore()


func test_borrowed_actions_take_their_rows_picture() -> void:
	for f in [Glyphs.KEYBOARD, Glyphs.KEYBOARD2, Glyphs.XBOX, Glyphs.PLAYSTATION, Glyphs.SWITCH]:
		for b: StringName in [&"join", &"use", &"next"]:
			assert_eq(_pixels(b, f), _pixels(&"confirm", f), b)
		assert_eq(_pixels(&"skip", f), _pixels(&"back", f))


# ============================================================ the maps ===
func test_every_map_is_nine_equal_rows_of_palette_letters() -> void:
	for key: String in Glyphs.MAPS:
		var rows: Array = Glyphs.MAPS[key]
		assert_eq(rows.size(), Glyphs.PIC_H, key + " rows")
		for row: String in rows:
			assert_eq(row.length(), (rows[0] as String).length(), key + " row width")
			for ch in row:
				assert_true(ch == "." or Glyphs.PALETTE.has(ch), "%s has the letter %s" % [key, ch])


func test_no_two_maps_are_equal() -> void:
	var seen := {}
	for key: String in Glyphs.MAPS:
		var flat := "".join(Glyphs.MAPS[key])
		assert_false(seen.has(flat), "%s repeats %s" % [key, seen.get(flat, "")])
		seen[flat] = key


func test_every_look_names_a_map() -> void:
	for fam: int in Glyphs.PAD_LOOKS:
		for button: int in Glyphs.PAD_LOOKS[fam]:
			assert_true(Glyphs.MAPS.has(Glyphs.PAD_LOOKS[fam][button]), Glyphs.PAD_LOOKS[fam][button])
			assert_true(Glyphs.PAD_WORDS[fam].has(button), "a word for button %d" % button)
	for look: String in Glyphs.STICK_LOOKS.values():
		assert_true(Glyphs.MAPS.has(look), look)
	for dir: StringName in Glyphs.ARROW_ORDER:
		assert_true(Glyphs.MAPS.has("arrow_" + dir), dir)
		assert_true(Glyphs.MAPS.has("dpad_" + dir), dir)


func test_a_keycap_is_the_trays_without_its_outline() -> void:
	var tex := Glyphs.texture(&"confirm", Glyphs.KEYBOARD)
	var img := tex.get_image()
	var w := PixelFont.text_width("ENTER") + 2
	assert_eq(tex.get_width(), w)
	assert_true(img.get_pixel(0, 0).is_equal_approx(Color("e8dcc0")), "the face")
	assert_true(img.get_pixel(w - 1, 7).is_equal_approx(Color("e8dcc0")), "the face's last row")
	assert_true(img.get_pixel(0, 8).is_equal_approx(Color("a89a80")), "the lip")
	assert_true(img.get_pixel(w - 1, 8).is_equal_approx(Color("a89a80")), "the lip's end")
	for c: Vector2 in PixelFont.cells("E"):
		assert_true(img.get_pixel(1 + int(c.x), 1 + int(c.y)).is_equal_approx(Occult.INK), "the label one px in")
	assert_eq(Glyphs.width(&"cards", Glyphs.KEYBOARD), PixelFont.text_width("E") + 2)
	assert_eq(Glyphs.width(&"confirm", Glyphs.KEYBOARD2), PixelFont.text_width("R CTRL") + 2)
	assert_eq(Glyphs.width(&"banish", Glyphs.KEYBOARD), 7 + Glyphs.PIC_GAP + PixelFont.text_width("123") + 2)
	assert_eq(Glyphs.width(&"banish", Glyphs.XBOX), 7 + Glyphs.PIC_GAP + 9, "the hold mark and the pick diamond")


func test_the_pad_pictures_use_the_colours_of_their_family() -> void:
	assert_true(_has_colour(&"confirm", Glyphs.XBOX, Color("5dff7a")), "Xbox A is green")
	assert_true(_has_colour(&"back", Glyphs.XBOX, Color("e8364f")), "Xbox B is red")
	assert_true(_has_colour(&"card1", Glyphs.XBOX, Color("8bdcff")), "Xbox X is blue")
	assert_true(_has_colour(&"card2", Glyphs.XBOX, Color("ffd94d")), "Xbox Y is gold")
	assert_true(_has_colour(&"confirm", Glyphs.PLAYSTATION, Color("7fe8ff")), "the cross is cyan")
	assert_true(_has_colour(&"card1", Glyphs.PLAYSTATION, Color("ff8a9a")), "the square is pink")
	assert_false(_has_colour(&"confirm", Glyphs.SWITCH, Color("5dff7a")), "the Switch has bone letters only")
	assert_true(_has_colour(&"dpad", Glyphs.XBOX, Color("ffd94d")), "lit arms")
	assert_true(_has_colour(&"dpad", Glyphs.XBOX, Color("8a7aa8")), "unlit centre")
	assert_false(_has_colour(&"up_down", Glyphs.XBOX, Color("00ff00")))


func _has_colour(a: StringName, f: int, c: Color) -> bool:
	var img := Glyphs.texture(a, f).get_image()
	for y in 9:
		for x in img.get_width():
			if img.get_pixel(x, y).is_equal_approx(c):
				return true
	return false


func test_the_d_pad_lights_only_the_asked_arms() -> void:
	var up_down := Glyphs.texture(&"up_down", Glyphs.XBOX).get_image()
	var lit := Color("ffd94d")
	assert_true(up_down.get_pixel(4, 1).is_equal_approx(lit), "up")
	assert_true(up_down.get_pixel(4, 7).is_equal_approx(lit), "down")
	assert_false(up_down.get_pixel(1, 4).is_equal_approx(lit), "left stays unlit")
	assert_false(up_down.get_pixel(7, 4).is_equal_approx(lit), "right stays unlit")
	var redraw := Glyphs.texture(&"redraw", Glyphs.XBOX).get_image()
	assert_true(redraw.get_pixel(4, 7).is_equal_approx(lit))
	assert_false(redraw.get_pixel(4, 1).is_equal_approx(lit))


# ============================================================ hint lines ===
func test_a_hint_measures_its_words_and_pictures() -> void:
	_save()
	G.local_devices.assign([])
	G.touch_active = false
	var parts := [&"confirm", "BUY    ", &"back", "BACK"]
	# Words advance by their length * (W + 1), the font's spacing after the last letter included: a picture after
	# words adds PIC_GAP - 1, so the clear px on both sides of a picture are PIC_GAP.
	var want := Glyphs.width(&"confirm", Glyphs.KEYBOARD) + Glyphs.PIC_GAP + 7 * 6 + (Glyphs.PIC_GAP - 1) \
		+ Glyphs.width(&"back", Glyphs.KEYBOARD) + Glyphs.PIC_GAP + PixelFont.text_width("BACK")
	assert_eq(Glyphs.hint_width(parts, Glyphs.KEYBOARD), want)
	assert_eq(Glyphs.hint_width(["ABC"], Glyphs.XBOX), PixelFont.text_width("ABC"), "words alone measure as the font does")
	assert_eq(Glyphs.hint_width([&"confirm"], Glyphs.XBOX), 9)
	assert_eq(Glyphs.hint_width([], Glyphs.XBOX), 0)
	_restore()


## Contract 7: PIC_GAP clear px between a picture and anything beside it, on both sides (words, then a picture, is
## the case the font's trailing spacing used to widen by one).
func test_a_picture_has_pic_gap_clear_px_on_both_sides() -> void:
	var pic := Glyphs.width(&"confirm", Glyphs.XBOX)
	var hold := PixelFont.text_width("HOLD")
	assert_eq(Glyphs.hint_width([&"confirm", "HOLD"], Glyphs.XBOX), pic + Glyphs.PIC_GAP + hold, "a picture, then words")
	assert_eq(Glyphs.hint_width(["HOLD", &"confirm"], Glyphs.XBOX), hold + Glyphs.PIC_GAP + pic, "words, then a picture")
	assert_eq(Glyphs.hint_width(["HOLD", &"confirm", "TO DELETE"], Glyphs.XBOX),
		hold + Glyphs.PIC_GAP + pic + Glyphs.PIC_GAP + PixelFont.text_width("TO DELETE"), "words around a picture")
	assert_eq(Glyphs.hint_width([&"dpad", "+", &"confirm"], Glyphs.XBOX),
		Glyphs.width(&"dpad", Glyphs.XBOX) + 2 * Glyphs.PIC_GAP + PixelFont.text_width("+") + pic, "a + between pictures")
	assert_eq(Glyphs.hint_width(["", &"confirm"], Glyphs.XBOX), pic, "an empty word leaves no gap")
	assert_eq(Glyphs.hint_width([&"confirm", &"back"], Glyphs.XBOX), pic + Glyphs.PIC_GAP + Glyphs.width(&"back", Glyphs.XBOX))


func _seat_hints() -> Array[Array]:
	var out: Array[Array] = []
	out.append(LobbyRules.add_hint())
	out.append(LobbyRules.remove_hint())
	return out


func test_the_lobbys_seat_hints_fit_a_seat_at_every_family() -> void:
	for f in 6:
		for hint: Array in _seat_hints():
			assert_true(Glyphs.hint_width(hint, f) <= 92, "%s at %s is wider than a seat" % [hint, Glyphs.FAMILY_NAMES[f]])


# ============================================================ the binding table ===
func test_the_binding_table_has_the_twenty_rows_main_reads() -> void:
	var b := PlayerInput.BINDINGS
	assert_eq(b[&"confirm"]["keys"], [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z])
	assert_eq(b[&"confirm"]["kb2"], [KEY_CTRL])
	assert_eq(b[&"confirm"]["pad"], [JOY_BUTTON_A, JOY_BUTTON_START])
	assert_eq(b[&"back"]["keys"], [KEY_ESCAPE, KEY_BACKSPACE])
	assert_eq(b[&"move"]["keys"], [KEY_W, KEY_A, KEY_S, KEY_D])
	assert_eq(b[&"move"]["kb2"], [KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT])
	assert_eq(b[&"aim"]["keys"], [KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT])
	assert_eq(b[&"aim"]["mouse"], [MOUSE_BUTTON_LEFT])
	assert_eq(b[&"nova"]["kb2"], [KEY_ENTER])
	assert_eq(b[&"nova"]["pad"], [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_A])
	assert_eq(b[&"pause"]["keys"], [KEY_ESCAPE, KEY_P])
	assert_eq(b[&"cards"]["axes"], [JOY_AXIS_TRIGGER_LEFT])
	assert_eq(b[&"card3"]["kb2"], [KEY_0, KEY_KP_0])
	assert_eq(b[&"redraw"]["pad"], [JOY_BUTTON_DPAD_DOWN])
	assert_eq(b[&"invite"]["pad"], [JOY_BUTTON_BACK])
	assert_eq(PlayerInput.NO_DEVICE, -99)
	assert_near(PlayerInput.MOVE_DEAD, 0.25)
	assert_near(PlayerInput.AIM_DEAD, 0.35)
	assert_near(PlayerInput.TRIGGER_DOWN, 0.5)
	assert_near(PlayerInput.MENU_EDGE, 0.6)


## Every key, button and axis of a row drives the reader it is for, and a near miss does not.
func test_confirm_back_and_the_menu_reads_answer_every_entry() -> void:
	_save()
	G.local_devices.assign([])
	for k: int in PlayerInput.BINDINGS[&"confirm"]["keys"]:
		assert_eq(PlayerInput.confirm_device(_key(k as Key)), G.DEV_KBM, "confirm key %d" % k)
		assert_eq(PlayerInput.confirm_device(_key(k as Key, true, true)), NO_DEV, "an echo of %d" % k)
		assert_true(PlayerInput.results_dismiss(_key(k as Key)))
	assert_eq(PlayerInput.confirm_device(_rctrl()), G.DEV_KB2)
	assert_eq(PlayerInput.confirm_device(_key(KEY_CTRL)), NO_DEV, "left Ctrl is no confirm")
	assert_eq(PlayerInput.confirm_device(_key(KEY_CTRL, true, false, KEY_LOCATION_LEFT)), NO_DEV)
	assert_eq(PlayerInput.confirm_device(_rctrl(false)), NO_DEV)
	assert_eq(PlayerInput.confirm_device(_key(KEY_Q)), NO_DEV, "Q is no confirm")
	for b: int in PlayerInput.BINDINGS[&"confirm"]["pad"]:
		assert_eq(PlayerInput.confirm_device(_pad_button(b as JoyButton, true, 5)), 5)
	assert_eq(PlayerInput.confirm_device(_pad_button(JOY_BUTTON_B)), NO_DEV)
	for k: int in PlayerInput.BINDINGS[&"back"]["keys"]:
		assert_true(PlayerInput.back_pressed(_key(k as Key)), "back key %d" % k)
		assert_false(PlayerInput.back_pressed(_key(k as Key, true, true)))
	assert_true(PlayerInput.back_pressed(_pad_button(JOY_BUTTON_B)))
	assert_false(PlayerInput.back_pressed(_pad_button(JOY_BUTTON_A)))
	assert_false(PlayerInput.back_pressed(_key(KEY_Q)))
	_restore()


func test_menu_dir_and_menu_side_answer_every_entry() -> void:
	_save()
	G.local_devices.assign([])
	for k: int in PlayerInput.BINDINGS[&"up"]["keys"]:
		assert_eq(PlayerInput.menu_dir(_key(k as Key)), -1, "up key %d" % k)
	for k: int in PlayerInput.BINDINGS[&"down"]["keys"]:
		assert_eq(PlayerInput.menu_dir(_key(k as Key)), 1, "down key %d" % k)
	assert_eq(PlayerInput.menu_dir(_pad_button(JOY_BUTTON_DPAD_UP)), -1)
	assert_eq(PlayerInput.menu_dir(_pad_button(JOY_BUTTON_DPAD_DOWN)), 1)
	assert_eq(PlayerInput.menu_dir(_key(KEY_Q)), 0)
	assert_eq(PlayerInput.menu_dir(_pad_button(JOY_BUTTON_A)), 0)
	PlayerInput._bomb_held.erase("stick%d" % PAD_A)
	assert_eq(PlayerInput.menu_dir(_axis(JOY_AXIS_LEFT_Y, -(PlayerInput.MENU_EDGE + 0.01))), -1, "stick up")
	assert_eq(PlayerInput.menu_dir(_axis(JOY_AXIS_LEFT_Y, -1.0)), 0, "a held stick is no new press")
	assert_eq(PlayerInput.menu_dir(_axis(JOY_AXIS_LEFT_Y, 0.0)), 0)
	assert_eq(PlayerInput.menu_dir(_axis(JOY_AXIS_LEFT_Y, PlayerInput.MENU_EDGE + 0.01)), 1, "stick down")
	assert_eq(PlayerInput.menu_dir(_axis(JOY_AXIS_RIGHT_Y, 1.0)), 0, "the right stick is no menu")
	PlayerInput._bomb_held.erase("stick%d" % PAD_A)
	for k: int in PlayerInput.BINDINGS[&"left"]["keys"]:
		assert_eq(PlayerInput.menu_side(_key(k as Key)), [G.DEV_KBM, -1], "left key %d" % k)
	for k: int in PlayerInput.BINDINGS[&"right"]["keys"]:
		assert_eq(PlayerInput.menu_side(_key(k as Key)), [G.DEV_KBM, 1], "right key %d" % k)
	assert_eq(PlayerInput.menu_side(_key(KEY_Q)), [NO_DEV, 0])
	assert_eq(PlayerInput.menu_side(_key(KEY_A, true, true)), [NO_DEV, 0], "an echo")
	assert_eq(PlayerInput.menu_side(_pad_button(JOY_BUTTON_DPAD_LEFT)), [PAD_A, -1])
	assert_eq(PlayerInput.menu_side(_pad_button(JOY_BUTTON_DPAD_RIGHT)), [PAD_A, 1])
	PlayerInput._bomb_held.erase("stickx%d" % PAD_A)
	assert_eq(PlayerInput.menu_side(_axis(JOY_AXIS_LEFT_X, -(PlayerInput.MENU_EDGE + 0.01))), [PAD_A, -1])
	assert_eq(PlayerInput.menu_side(_axis(JOY_AXIS_LEFT_X, 0.0)), [NO_DEV, 0])
	assert_eq(PlayerInput.menu_side(_axis(JOY_AXIS_LEFT_X, PlayerInput.MENU_EDGE + 0.01)), [PAD_A, 1])
	PlayerInput._bomb_held.erase("stickx%d" % PAD_A)
	# While seat 2 sits, its arrows are its own and A and D stay seat 1's.
	G.local_devices.assign([G.DEV_KBM, G.DEV_KB2])
	assert_eq(PlayerInput.menu_side(_key(KEY_LEFT)), [G.DEV_KB2, -1])
	assert_eq(PlayerInput.menu_side(_key(KEY_A)), [G.DEV_KBM, -1])
	_restore()


func test_key_device_and_results_dismiss_read_the_arrows_of_the_move_row() -> void:
	_save()
	G.local_devices.assign([G.DEV_KBM, G.DEV_KB2])
	for k: int in PlayerInput.BINDINGS[&"move"]["kb2"]:
		assert_eq(PlayerInput.key_device(_key(k as Key)), G.DEV_KB2, "arrow %d while seat 2 sits" % k)
		assert_true(PlayerInput.results_dismiss(_key(k as Key)), "arrow %d leaves the results" % k)
		assert_false(PlayerInput.results_dismiss(_key(k as Key, true, true)), "its echo does not")
	for k: int in PlayerInput.BINDINGS[&"move"]["keys"]:
		if not PlayerInput.BINDINGS[&"move"]["kb2"].has(k):
			assert_eq(PlayerInput.key_device(_key(k as Key)), G.DEV_KBM, "key %d" % k)
	assert_eq(PlayerInput.key_device(_rctrl()), G.DEV_KB2)
	assert_eq(PlayerInput.key_device(_key(KEY_CTRL)), G.DEV_KBM)
	assert_eq(PlayerInput.key_device(_pad_button(JOY_BUTTON_A)), PAD_A)
	assert_eq(PlayerInput.key_device(_mouse(MOUSE_BUTTON_LEFT)), NO_DEV)
	G.local_devices.assign([])
	assert_eq(PlayerInput.key_device(_key(KEY_LEFT)), G.DEV_KBM, "no seat 2: the arrows are seat 1's")
	assert_true(PlayerInput.results_dismiss(_mouse(MOUSE_BUTTON_LEFT)), "a click leaves")
	assert_false(PlayerInput.results_dismiss(_mouse(MOUSE_BUTTON_LEFT, false)))
	assert_false(PlayerInput.results_dismiss(_key(KEY_Q)))
	_restore()


func test_the_lobbys_buttons_answer_every_entry() -> void:
	var title: Script = load(TITLE)
	var rows := {&"add_apprentice": 1, &"remove_apprentice": -1, &"begin": 2, &"invite": 3, &"heroes": 4}
	for row: StringName in rows:
		for k: int in PlayerInput.BINDINGS[row]["keys"]:
			assert_eq(title.lobby_button(_key(k as Key)), rows[row], "%s key %d" % [row, k])
			assert_eq(title.lobby_button(_key(k as Key, true, true)), 0, "an echo of %d" % k)
		for b: int in PlayerInput.BINDINGS[row]["pad"]:
			assert_eq(title.lobby_button(_pad_button(b as JoyButton)), rows[row], "%s button %d" % [row, b])
	assert_eq(title.lobby_button(_key(KEY_Q)), 0)
	assert_eq(title.lobby_button(_pad_button(JOY_BUTTON_A)), 0)
	assert_eq(title.lobby_button(_key(KEY_CTRL)), 0)


func _tidy_bombs() -> void:
	for d in [G.DEV_KBM, G.DEV_KB2, PAD_A]:
		PlayerInput.bomb_counts.erase(d)
		PlayerInput._bomb_held.erase(d)


func _press(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _unpress(e: InputEvent) -> void:
	var up := e.duplicate()
	up.set("pressed", false)
	Input.parse_input_event(up)
	Input.flush_buffered_events()


func _viewport() -> Viewport:
	return (Engine.get_main_loop() as SceneTree).root


## The polled reads: pressed through the engine, read, released.
func test_read_answers_the_keyboard_entries_of_move_aim_and_nova() -> void:
	_save()
	G.local_devices.assign([])
	G.touch_active = false
	var mv: Array = PlayerInput.BINDINGS[&"move"]["keys"] # up, left, down, right
	var want := [Vector2(0, -1), Vector2(-1, 0), Vector2(0, 1), Vector2(1, 0)]
	for i in 4:
		var e := _key(mv[i] as Key)
		_press(e)
		var r := PlayerInput.read(G.DEV_KBM, Vector2.ZERO, _viewport())
		assert_eq(Vector2(r[0], r[1]), want[i], "move key %d" % i)
		_unpress(e)
	var am: Array = PlayerInput.BINDINGS[&"aim"]["keys"]
	for i in 4:
		var e := _key(am[i] as Key)
		_press(e)
		var r := PlayerInput.read(G.DEV_KBM, Vector2.ZERO, _viewport())
		assert_eq(Vector2(r[2], r[3]), want[i], "aim key %d" % i)
		assert_eq(r[4], 1.0, "aiming fires")
		_unpress(e)
	var q := _key(KEY_Q)
	_press(q)
	var rq := PlayerInput.read(G.DEV_KBM, Vector2.ZERO, _viewport())
	assert_eq(rq[0] + rq[1] + rq[2] + rq[3] + rq[4] + rq[5], 0.0, "Q does nothing")
	_unpress(q)
	var sp := _key(PlayerInput.BINDINGS[&"nova"]["keys"][0] as Key)
	_press(sp)
	assert_eq(PlayerInput.read(G.DEV_KBM, Vector2.ZERO, _viewport())[5], 1.0, "Space is a Nova")
	_unpress(sp)
	var sh := _key(KEY_SHIFT)
	_press(sh)
	PlayerInput.read(G.DEV_KBM, Vector2.ZERO, _viewport()) # let go of Space first
	assert_eq(PlayerInput.read(G.DEV_KBM, Vector2.ZERO, _viewport())[5], 1.0, "Shift is no Nova: the count stays at one")
	_unpress(sh)
	var rm := _mouse(PlayerInput.BINDINGS[&"nova"]["mouse"][0] as MouseButton)
	_press(rm)
	assert_eq(PlayerInput.read(G.DEV_KBM, Vector2.ZERO, _viewport())[5], 2.0, "right click is a Nova")
	_unpress(rm)
	var lm := _mouse(PlayerInput.BINDINGS[&"aim"]["mouse"][0] as MouseButton)
	_press(lm)
	assert_eq(PlayerInput.read(G.DEV_KBM, Vector2.ZERO, _viewport())[4], 1.0, "left click fires")
	_unpress(lm)
	_tidy_bombs()
	_restore()


func test_read_answers_seat_twos_entries() -> void:
	_save()
	G.local_devices.assign([G.DEV_KBM, G.DEV_KB2])
	var mv: Array = PlayerInput.BINDINGS[&"move"]["kb2"]
	var want := [Vector2(0, -1), Vector2(-1, 0), Vector2(0, 1), Vector2(1, 0)]
	for i in 4:
		var e := _key(mv[i] as Key)
		_press(e)
		var r := PlayerInput.read(G.DEV_KB2, Vector2.ZERO, _viewport())
		assert_eq(Vector2(r[0], r[1]), want[i], "seat 2 move key %d" % i)
		_unpress(e)
	var d := _key(KEY_D)
	_press(d)
	assert_eq(PlayerInput.read(G.DEV_KB2, Vector2.ZERO, _viewport())[0], 0.0, "D is seat 1's")
	_unpress(d)
	var fire := _rctrl()
	PlayerInput.note_key(fire)
	assert_eq(PlayerInput.read(G.DEV_KB2, Vector2.ZERO, _viewport())[4], 1.0, "right Ctrl fires")
	PlayerInput.note_key(_rctrl(false))
	assert_eq(PlayerInput.read(G.DEV_KB2, Vector2.ZERO, _viewport())[4], 0.0)
	PlayerInput.note_key(_key(KEY_CTRL, true, false, KEY_LOCATION_LEFT))
	assert_eq(PlayerInput.read(G.DEV_KB2, Vector2.ZERO, _viewport())[4], 0.0, "left Ctrl does not")
	PlayerInput.note_key(_key(KEY_CTRL, false, false, KEY_LOCATION_LEFT))
	var en := _key(PlayerInput.BINDINGS[&"nova"]["kb2"][0] as Key)
	_press(en)
	assert_eq(PlayerInput.read(G.DEV_KB2, Vector2.ZERO, _viewport())[5], 1.0, "Enter is seat 2's Nova")
	_unpress(en)
	# While seat 2 sits the arrows do not aim seat 1.
	var up := _key(KEY_UP)
	_press(up)
	assert_eq(PlayerInput.read(G.DEV_KBM, Vector2.ZERO, _viewport())[4], 0.0, "seat 1 does not aim with the arrows")
	_unpress(up)
	_tidy_bombs()
	_restore()


func test_read_answers_the_pads_entries() -> void:
	_save()
	G.local_devices.assign([])
	var mv: Array = PlayerInput.BINDINGS[&"move"]["pad"]
	var want := [Vector2(0, -1), Vector2(-1, 0), Vector2(0, 1), Vector2(1, 0)]
	for i in 4:
		var e := _pad_button(mv[i] as JoyButton)
		_press(e)
		var r := PlayerInput.read(PAD_A, Vector2.ZERO, _viewport())
		assert_eq(Vector2(r[0], r[1]), want[i], "pad move button %d" % i)
		_unpress(e)
	var lx := _axis(JOY_AXIS_LEFT_X, 0.8)
	_press(lx)
	assert_near(PlayerInput.read(PAD_A, Vector2.ZERO, _viewport())[0], 0.8, 0.001, "the left stick moves")
	_press(_axis(JOY_AXIS_LEFT_X, PlayerInput.MOVE_DEAD - 0.05))
	assert_eq(PlayerInput.read(PAD_A, Vector2.ZERO, _viewport())[0], 0.0, "inside its dead zone it does not")
	_press(_axis(JOY_AXIS_LEFT_X, 0.0))
	_press(_axis(JOY_AXIS_RIGHT_X, 1.0))
	var ra := PlayerInput.read(PAD_A, Vector2.ZERO, _viewport())
	assert_eq(ra[2], 1.0, "the right stick aims")
	assert_eq(ra[4], 1.0)
	_press(_axis(JOY_AXIS_RIGHT_X, PlayerInput.AIM_DEAD - 0.05))
	assert_eq(PlayerInput.read(PAD_A, Vector2.ZERO, _viewport())[4], 0.0, "inside its dead zone it does not")
	_press(_axis(JOY_AXIS_RIGHT_X, 0.0))
	var fx := _pad_button(PlayerInput.BINDINGS[&"aim"]["pad"][0] as JoyButton)
	_press(fx)
	assert_eq(PlayerInput.read(PAD_A, Vector2.ZERO, _viewport())[4], 1.0, "the X button fires")
	_unpress(fx)
	var count := 0.0
	for b: int in PlayerInput.BINDINGS[&"nova"]["pad"]:
		var e := _pad_button(b as JoyButton)
		_press(e)
		count += 1.0
		assert_eq(PlayerInput.read(PAD_A, Vector2.ZERO, _viewport())[5], count, "nova button %d" % b)
		_unpress(e)
		PlayerInput.read(PAD_A, Vector2.ZERO, _viewport())
	_press(_axis(PlayerInput.BINDINGS[&"nova"]["axes"][0] as JoyAxis, 1.0))
	count += 1.0
	assert_eq(PlayerInput.read(PAD_A, Vector2.ZERO, _viewport())[5], count, "the right trigger is a Nova")
	_press(_axis(JOY_AXIS_TRIGGER_RIGHT, -1.0))
	PlayerInput.read(PAD_A, Vector2.ZERO, _viewport())
	_press(_axis(JOY_AXIS_TRIGGER_RIGHT, PlayerInput.TRIGGER_DOWN - 0.01))
	assert_eq(PlayerInput.read(PAD_A, Vector2.ZERO, _viewport())[5], count, "a half-pulled trigger is not")
	_press(_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0))
	var lb := _pad_button(JOY_BUTTON_LEFT_SHOULDER)
	_press(lb)
	assert_eq(PlayerInput.read(PAD_A, Vector2.ZERO, _viewport())[5], count, "LB is no Nova")
	_unpress(lb)
	_tidy_bombs()
	_restore()


# ============================================================ the converted screens ===
## [hint, room] of each converted line: the most it may measure at its widest family.
func _const(path: String, name: String) -> Variant:
	return (load(path) as GDScript).get_script_constant_map()[name]


func _title_hint(name: String) -> Array:
	return _const(TITLE, name)


func _rooms() -> Dictionary:
	return {
		"title MENU_HINT": [_title_hint("MENU_HINT"), 131],
		"title UNLOCKS_HINT": [_title_hint("UNLOCKS_HINT"), 161],
		"title LOBBY_LEAVE_HINT": [_title_hint("LOBBY_LEAVE_HINT"), 424],
		"title LOBBY_FOOT_HINT": [_title_hint("LOBBY_FOOT_HINT"), 424],
		"title SEATS_INVITE_HINT": [_title_hint("SEATS_INVITE_HINT"), 95],
		"title SEATS_JOIN_HINT": [_title_hint("SEATS_JOIN_HINT"), 92],
		"title JOIN_BACK_HINT": [_title_hint("JOIN_BACK_HINT"), 312],
		"title TALE_HINT": [_title_hint("TALE_HINT"), 400],
		"title OUIJA_HINT": [_title_hint("OUIJA_HINT"), 458],
		"results RESULTS_DAMAGE_HINT": [ArenaResultsView.RESULTS_DAMAGE_HINT, 458],
		"results RESULTS_CONTINUE_HINT": [ArenaResultsView.RESULTS_CONTINUE_HINT, 458],
		"results PAUSE_HINT": [ArenaResultsView.PAUSE_HINT, 458],
		"results PAUSE_ASK_HINT": [ArenaResultsView.PAUSE_ASK_HINT, 458],
		"DialogueBox NEXT_HINT": [DialogueBox.NEXT_HINT, 120],
		"HeroRoster ROSTER_HINT": [HeroRoster.ROSTER_HINT, 458],
		"HeroRoster DELETE_HINT": [HeroRoster.DELETE_HINT, 130],
		"HeroBuilder LOOK_HINT": [HeroBuilder.LOOK_HINT, 368],
		"HeroBuilder SPELL_HINT": [HeroBuilder.SPELL_HINT, 368],
		"HeroBuilder CREATE_HINT": [HeroBuilder.CREATE_HINT, 368],
		"HeroSheet SHEET_HINT": [HeroSheet.SHEET_HINT, 458],
		"OptionsPanel RESET_HINT": [OptionsPanel.RESET_HINT, 224],
		"OptionsPanel CHANGE_HINT": [OptionsPanel.CHANGE_HINT, 224],
		"CardAlbum TAKE_OUT_HINT": [CardAlbum.TAKE_OUT_HINT, 326],
		"CardAlbum SOCKET_HINT": [CardAlbum.SOCKET_HINT, 326],
		"CardAlbum BACK_ONLY_HINT": [CardAlbum.BACK_ONLY_HINT, 326],
		"CreditsView BACK_HINT": [CreditsView.BACK_HINT, 458],
		"DeedsBook DEEDS_HINT": [DeedsBook.DEEDS_HINT, 440],
		"SanctumView KEYS_HINT": [_const(SANCTUM_VIEW, "KEYS_HINT"), 207],
	}


## Every converted hint fits its room at every family, with keyboard seat 2 seated or not.
func test_every_converted_hint_fits_its_room_at_every_family() -> void:
	_save()
	for seat2 in [false, true]:
		G.local_devices.assign([G.DEV_KBM, G.DEV_KB2] if seat2 else [])
		var rooms := _rooms()
		for name: String in rooms:
			var hint: Array = rooms[name][0]
			for f in 6:
				var w := Glyphs.hint_width(hint, f)
				assert_true(w <= int(rooms[name][1]), "%s is %d wide at %s, room %d" % [name, w, Glyphs.FAMILY_NAMES[f], rooms[name][1]])
	_restore()


func test_every_prompt_of_the_sanctum_fits_the_screen_at_every_family() -> void:
	for i in Sanctum.THINGS.size():
		var prompt: String = String(Sanctum.THINGS[i][2])
		if i == Sanctum.RELIQUARY:
			prompt = prompt % Sanctum.DECK_COST
		for f in 6:
			var w := Glyphs.hint_width([_const(SANCTUM_VIEW, "USE_ACTION"), prompt], f)
			assert_true(w <= 464, "%s is %d wide at %s" % [prompt, w, Glyphs.FAMILY_NAMES[f]])


func test_the_hint_words_are_all_in_the_font() -> void:
	var rooms := _rooms()
	for name: String in rooms:
		for part in (rooms[name][0] as Array):
			if typeof(part) != TYPE_STRING_NAME:
				for ch in String(part):
					assert_true(PixelFont.GLYPHS.has(ch), "%s: '%s' is in the font" % [name, ch])
			else:
				assert_true(Glyphs.ACTIONS.has(part), "%s: %s is an action" % [name, part])


# ============================================================ the tray's and the pause's reads ===
func _free_arena(a: Arena) -> void:
	for prop: Dictionary in a.get_property_list():
		var v: Variant = a.get(prop["name"])
		if v is Node and is_instance_valid(v) and v != a and (v as Node).get_parent() == null:
			(v as Node).free()
	a.free()


## An Arena built as test_arena_tray.gd builds one: three seats each holding an offer of three cards.
func _reach_arena(open: bool) -> Arena:
	var a := Arena.new()
	a.time = 10.0
	for slot in [0, 1, 2]:
		a.vp[slot] = {"choices": [Upgrades.POWER, Upgrades.QUICK, Upgrades.POWER], "choice_lv": [1, 1, 1],
			"banishes": 0, "redraws": 2, "offer": 5, "draws": 1, "alive": true}
		a._tray_dealt[slot] = [5, -10.0, 7, false]
		a._tray_open[slot] = open
	return a


## [seat, event, label] for every entry of a row: keys on seat 0 (keyboard), kb2 on seat 1, pad and axes on seat 2.
func _entries_of(row: StringName) -> Array:
	var out: Array = []
	var r: Dictionary = PlayerInput.BINDINGS[row]
	for k: int in r.get("keys", []):
		out.append([0, _key(k as Key), "keys %d" % k])
	for k: int in r.get("kb2", []):
		out.append([1, _key(k as Key), "kb2 %d" % k])
	for b: int in r.get("pad", []):
		out.append([2, _pad_button(b as JoyButton, true, PAD_A), "pad %d" % b])
	for ax: int in r.get("axes", []):
		out.append([2, _axis(ax as JoyAxis, 1.0, PAD_A), "axis %d" % ax])
	return out


## Every key, button and axis of the rows cards, card1..card3 and redraw makes the tray answer and act for its own
## seat; a near miss does not.
func test_the_tray_reads_every_entry_of_its_rows() -> void:
	_save()
	Net.roster = [{"slot": 0, "peer": Net.my_peer, "device": G.DEV_KBM},
		{"slot": 1, "peer": Net.my_peer, "device": G.DEV_KB2}, {"slot": 2, "peer": Net.my_peer, "device": PAD_A}]
	var seen := 0
	for e: Array in _entries_of(&"cards"):
		var a := _reach_arena(false)
		assert_true(ArenaTray._tray_input(a, e[1]), "cards " + e[2] + " answers")
		assert_true(bool(a._tray_open.get(e[0], false)), "cards " + e[2] + " opened its seat's tray")
		seen += 1
		_free_arena(a)
	for c in 3:
		var row: StringName = [&"card1", &"card2", &"card3"][c]
		for e: Array in _entries_of(row):
			var a := _reach_arena(true)
			assert_true(ArenaTray._tray_input(a, e[1]), "%s %s answers" % [row, e[2]])
			assert_eq(a._pick_sent.get(e[0], []), [c, 5], "%s %s took card %d" % [row, e[2], c])
			seen += 1
			_free_arena(a)
	for e: Array in _entries_of(&"redraw"):
		var a := _reach_arena(true)
		assert_true(ArenaTray._tray_input(a, e[1]), "redraw " + e[2] + " answers")
		assert_eq(a._pick_sent.get(e[0], []), [Upgrades.REDRAW_INPUT, 5], "redraw " + e[2])
		seen += 1
		_free_arena(a)
	assert_eq(seen, 22, "every entry of the five rows was tried")
	var q := _reach_arena(true)
	assert_false(ArenaTray._tray_input(q, _key(KEY_Q)), "Q is no tray key")
	assert_false(ArenaTray._tray_input(q, _pad_button(JOY_BUTTON_A, true, PAD_A)), "A is no tray button")
	assert_false(ArenaTray._tray_input(q, _axis(JOY_AXIS_TRIGGER_LEFT, 0.0, PAD_A)), "a resting trigger is no tab")
	assert_true(q._pick_sent.is_empty())
	_free_arena(q)
	_restore()


## Every key and button of the row pause pauses; Q and A do not.
func test_the_pause_reads_every_entry_of_its_row() -> void:
	_save()
	var was_mode: Net.Mode = Net.mode
	Net.mode = Net.Mode.OFFLINE
	Net.roster = [{"slot": 0, "peer": Net.my_peer, "device": PAD_A}]
	var seen := 0
	for e: Array in _entries_of(&"pause"):
		var a := Arena.new()
		a._unhandled_input(e[1])
		assert_true(a.paused, "pause " + e[2] + " pauses")
		seen += 1
		a.free()
	assert_eq(seen, 3, "Esc, P and START")
	var b := Arena.new()
	b._unhandled_input(_key(KEY_Q))
	assert_false(b.paused, "Q does not pause")
	b._unhandled_input(_pad_button(JOY_BUTTON_A, true, PAD_A))
	assert_false(b.paused, "A does not pause")
	b.free()
	Net.mode = was_mode
	_restore()


# ============================================================ order, echoes, the first match ===
## Two opposite d-pad buttons held give what main gives: the checks run left, right, up, down and the last one set
## wins, so right over left and down over up.
func test_opposite_dpad_buttons_give_mains_answer() -> void:
	var held: Array = [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]
	for b: int in held:
		_press(_pad_button(b as JoyButton, true))
	var r := PlayerInput.read(PAD_A, Vector2.ZERO, _viewport())
	assert_eq(Vector2(r[0], r[1]), Vector2(1, 1).normalized(), "right over left, down over up")
	for b: int in held:
		_press(_pad_button(b as JoyButton, false))
	_tidy_bombs()


## A menu's up and down keys repeat while held: an echo of one still answers, as on main.
func test_menu_dir_answers_the_echo_of_a_held_key() -> void:
	for k: int in PlayerInput.BINDINGS[&"up"]["keys"]:
		assert_eq(PlayerInput.menu_dir(_key(k as Key, true, true)), -1, "echo of up key %d" % k)
	for k: int in PlayerInput.BINDINGS[&"down"]["keys"]:
		assert_eq(PlayerInput.menu_dir(_key(k as Key, true, true)), 1, "echo of down key %d" % k)
	assert_eq(PlayerInput.menu_dir(_key(KEY_UP, false)), 0, "a release")


## The first entry whose every word is in the name wins: the table's order is Xbox's words, PlayStation's, Switch's.
func test_a_name_with_the_words_of_two_families_takes_the_first_entry() -> void:
	assert_eq(Glyphs.family_of_name("Steam Switch"), Glyphs.XBOX, "steam comes first")
	assert_eq(Glyphs.family_of_name("Switch Sony"), Glyphs.PLAYSTATION, "sony comes before switch")
	assert_eq(Glyphs.family_of_name("Xbox PS5 Controller"), Glyphs.XBOX)
	assert_eq(Glyphs.family_of_name("Nintendo PS4 Pro Controller"), Glyphs.PLAYSTATION, "ps4 comes before nintendo")


## Contract 4: no action pictures a trigger, the X button's fire, a keypad key or Backspace.
func test_no_picture_stands_for_a_trigger_the_fire_button_a_keypad_key_or_backspace() -> void:
	_save()
	var keypad: Array[int] = [KEY_KP_0, KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6, KEY_KP_7, KEY_KP_8,
		KEY_KP_9, KEY_KP_ENTER, KEY_KP_ADD, KEY_KP_SUBTRACT, KEY_KP_MULTIPLY, KEY_KP_DIVIDE, KEY_KP_PERIOD]
	for seat2 in [false, true]:
		G.local_devices.assign([G.DEV_KBM, G.DEV_KB2] if seat2 else [])
		for a: StringName in Glyphs.ACTIONS:
			for f in 6:
				for tri: Array in Glyphs.shown(a, f):
					var tag := "%s/%s/%s" % [a, Glyphs.FAMILY_NAMES[f], tri]
					var input: int = tri[2]
					if tri[1] == "keys" or tri[1] == "kb2":
						assert_false(keypad.has(input), tag + " is a keypad key")
						assert_true(input != KEY_BACKSPACE, tag + " is Backspace")
					if tri[1] == "axes":
						assert_false(input == JOY_AXIS_TRIGGER_LEFT or input == JOY_AXIS_TRIGGER_RIGHT, tag + " is a trigger")
					assert_false(tri[0] == &"aim" and tri[1] == "pad", tag + " is the X button's fire")
	_restore()


## The shown entry of a one-key picture is the key main's own read lists first (ENTER, not the keypad's).
func test_the_begin_and_confirm_pictures_show_enter() -> void:
	_save()
	G.local_devices.assign([])
	assert_eq(Glyphs.shown(&"begin", Glyphs.KEYBOARD), [[&"begin", "keys", KEY_ENTER]])
	assert_eq(Glyphs.shown(&"confirm", Glyphs.KEYBOARD), [[&"confirm", "keys", KEY_ENTER]])
	assert_eq(Glyphs.shown(&"add_apprentice", Glyphs.KEYBOARD), [[&"add_apprentice", "keys", KEY_EQUAL]])
	_restore()


## A device id no family claims (an apprentice's, or any negative other than the keyboards') gives the keyboard's
## table, and never loops.
func test_the_table_of_a_device_no_family_claims_is_the_keyboards() -> void:
	_save()
	G.touch_active = false
	for dev: int in [G.DEV_AI, -5, -2]:
		PlayerInput.last_device = dev
		assert_eq(Glyphs.table_family(), Glyphs.KEYBOARD, "last device %d" % dev)
		assert_eq(Glyphs.family_of(dev), Glyphs.KEYBOARD)
	PlayerInput.last_device = G.DEV_KB2
	assert_eq(Glyphs.table_family(), Glyphs.KEYBOARD2)
	_restore()


# ============================================================ the pictures' look ===
func _luminance(c: Color) -> float:
	var out := 0.0
	var weights := [0.2126, 0.7152, 0.0722]
	for i in 3:
		var v: float = c[i]
		out += float(weights[i]) * (v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4))
	return out


func _contrast(a: Color, b: Color) -> float:
	var la := _luminance(a)
	var lb := _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


## The pad buttons' rim is a colour that shows on the game's near-black screens (INK, 1.0 against them, lost the
## button's shape), and their body is still the title's dark band.
func test_a_pad_buttons_rim_shows_on_a_near_black_screen() -> void:
	var backdrops: Array[Color] = [Color("0a0215"), Color("090215"), Color("110620"), Color("0b0716"), Color("06060e")]
	for bd: Color in backdrops:
		assert_true(_contrast(Glyphs.PALETTE["o"], bd) >= 2.5, "the rim against %s" % bd.to_html(false))
	for map_name: String in ["xbox_a", "xbox_b", "xbox_x", "xbox_y", "ps_cross", "ps_circle", "ps_square", "ps_triangle",
			"sw_a", "sw_b", "sw_x", "sw_y", "xbox_lb", "xbox_rb", "ps_l1", "ps_r1", "sw_l", "sw_r", "xbox_view", "xbox_menu",
			"ps_share", "ps_options", "sw_minus", "sw_plus", "stick_l", "stick_r"]:
		var all := "".join(Glyphs.MAPS[map_name])
		assert_false(all.contains("i"), "%s has no INK rim" % map_name)
		assert_true(all.contains("o"), "%s has the grey rim" % map_name)
	# The PlayStation SELECT pill is as dark as the other buttons, shown by its rim.
	assert_false("".join(Glyphs.MAPS["ps_share"]).contains("u"))


## The PlayStation cross is a thin diagonal; Xbox's X a heavier letter, so a lobby showing P1's Xbox pad beside a table
## on a PlayStation pad never shows one picture for two buttons (Switch's X is a bone letter drawn like its other
## letters, and a Switch's face buttons never share a screen with a cross).
func test_the_playstation_cross_has_a_shape_of_its_own() -> void:
	var shapes := {}
	for map_name: String in ["xbox_x", "ps_cross", "xbox_y"]:
		var mask: Array[String] = []
		for row: String in Glyphs.MAPS[map_name]:
			mask.append(row.replace("d", ".").replace("o", ".").replace("g", "#").replace("r", "#").replace("b", "#") \
				.replace("y", "#").replace("c", "#").replace("p", "#").replace("f", "#"))
		shapes[map_name] = "".join(mask)
	for other: String in ["xbox_x", "xbox_y"]:
		assert_true(shapes["ps_cross"] != shapes[other], "the cross is not %s's shape" % other)


# ============================================================ the lobby's and the credits' layout ===
func test_the_join_line_leaves_a_clear_row_above_the_add_hint() -> void:
	var up: float = _title_const_f("SEATS_HINT_UP")
	var over: float = _title_const_f("SEATS_JOIN_UP_OVER_ADD")
	var join_bottom := -over - Glyphs.PIC_LIFT + Glyphs.PIC_H - 1.0 # relative to the seat's end, row of its last px
	var add_top := -up - Glyphs.PIC_LIFT
	assert_true(add_top - join_bottom - 1.0 >= 1.0, "a clear row between the join picture and the add picture")
	assert_true(_title_const_f("SEATS_JOIN_UP") < over)


func _title_const_f(name: String) -> float:
	return float(_const(TITLE, name))


func test_the_credits_hint_stays_clear_of_the_frames_inner_line() -> void:
	var picture_bottom: float = CreditsView.BACK_HINT_Y - Glyphs.PIC_LIFT + Glyphs.PIC_H - 1
	var inner_line: float = CreditsView.FRAME.grow(-2).end.y - 1
	assert_true(inner_line - picture_bottom - 1 >= 1, "one clear row above the inner line")
