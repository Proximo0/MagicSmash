extends TestCase
## OptionsPanel's held RESET PROGRESS: letting go of any key or button of the confirm row (right Ctrl too) ends the
## hold, a press, an echo and left Ctrl's release do not. The panel never ticks to Settings.RESET_HOLD here, so
## Save.reset_progress never runs.


func _key(code: Key, pressed: bool, echo: bool = false, loc: KeyLocation = KEY_LOCATION_UNSPECIFIED) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	e.echo = echo
	e.location = loc
	return e


func _pad(button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = pressed
	return e


func test_the_release_of_every_confirm_input_is_a_release() -> void:
	var p := OptionsPanel.new()
	for code: Key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z]:
		assert_true(p._is_release(_key(code, false)), "release of key %d" % code)
	assert_true(p._is_release(_key(KEY_CTRL, false, false, KEY_LOCATION_RIGHT)), "release of right Ctrl")
	for b: JoyButton in [JOY_BUTTON_A, JOY_BUTTON_START]:
		assert_true(p._is_release(_pad(b, false)), "release of pad button %d" % b)
	var click := InputEventMouseButton.new()
	click.pressed = false
	assert_true(p._is_release(click), "a mouse release")
	var touch := InputEventScreenTouch.new()
	touch.pressed = false
	assert_true(p._is_release(touch), "a touch release")


func test_a_press_an_echo_and_left_ctrl_are_no_release() -> void:
	var p := OptionsPanel.new()
	assert_false(p._is_release(_key(KEY_CTRL, true, false, KEY_LOCATION_RIGHT)), "right Ctrl pressed")
	assert_false(p._is_release(_key(KEY_CTRL, true, true, KEY_LOCATION_RIGHT)), "right Ctrl echo")
	assert_false(p._is_release(_key(KEY_CTRL, false, false, KEY_LOCATION_LEFT)), "left Ctrl released")
	assert_false(p._is_release(_key(KEY_ENTER, true)), "Enter pressed")
	assert_false(p._is_release(_key(KEY_Q, false)), "Q released")
	assert_false(p._is_release(_pad(JOY_BUTTON_A, true)), "A pressed")
	assert_false(p._is_release(_pad(JOY_BUTTON_B, false)), "B released")


func test_letting_go_of_right_ctrl_ends_a_held_reset() -> void:
	var p := OptionsPanel.new()
	p._begin_hold()
	assert_true(p.holding)
	p.handle(_key(KEY_CTRL, false, false, KEY_LOCATION_RIGHT))
	assert_false(p.holding, "the release of right Ctrl ended the hold")
	assert_eq(p.hold, 0.0)
