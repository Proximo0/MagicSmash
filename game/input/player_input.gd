class_name PlayerInput
## Reads one device into a compact input packet:
## [move_x, move_y, aim_x, aim_y, fire(0/1), bomb_count]
## Keyboard: WASD move, arrow keys fire in 8 directions (Smash TV style),
## or mouse to aim + left click to fire. Space / right click = Nova (Shift is left alone: Steam's overlay key).
## Gamepad: left stick move, right stick aim + fire, RB, RT or A = Nova. LB and LT are not read here: they open
## the level-up card tray (Arena).
## Keyboard seat 2 (G.DEV_KB2, the right hand on the same keyboard): arrows move, right Ctrl fires the way it
## faces (and confirms in menus), Enter = Nova. While it is seated the arrows are its own, so seat 1 moves
## with WASD and aims with the mouse. Its level-up tray: I opens it (P pauses), 8, 9 and 0 take a card, O redraws (ArenaTray).
## The arena appends fields 6 and 7, [card, offer id] (ArenaSeats._with_pick): card 0..2 takes that card,
## Upgrades.REDRAW_INPUT (-2; R or the d-pad's down with the tray open) redraws the hand, Upgrades.BANISH_INPUT + c
## (10 + c; the card's button held ArenaTray.BANISH_HOLD s) banishes card c, -1 does nothing.
##
## Every key, button and axis the reads below use is a row of BINDINGS; Glyphs draws its button pictures from the
## same rows, so what a picture says and what the game reads cannot drift apart.

## What the functions return for no device.
const NO_DEVICE := -99
## A stick pushed less than this counts as resting (the move stick, the aim stick), a trigger pulled more than
## TRIGGER_DOWN as pressed, and a menu stick edge fires at MENU_EDGE.
const MOVE_DEAD := 0.25
const AIM_DEAD := 0.35
const TRIGGER_DOWN := 0.5
const MENU_EDGE := 0.6

## Each action's inputs: "keys" keyboard seat 1's (physical keycodes), "kb2" keyboard seat 2's own (missing: it has
## none and its prompt shows seat 1's), "mouse" mouse buttons, "pad" pad buttons, "axes" pad axes. The four-entry
## lists run up, left, down, right. A click or a tap on a place on the screen is no binding and stays out.
const BINDINGS: Dictionary = {
	&"confirm": {"keys": [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z], "kb2": [KEY_CTRL],
		"pad": [JOY_BUTTON_A, JOY_BUTTON_START]},
	&"back": {"keys": [KEY_ESCAPE, KEY_BACKSPACE], "pad": [JOY_BUTTON_B]},
	&"up": {"keys": [KEY_UP, KEY_W], "kb2": [KEY_UP], "pad": [JOY_BUTTON_DPAD_UP], "axes": [JOY_AXIS_LEFT_Y]},
	&"down": {"keys": [KEY_DOWN, KEY_S], "kb2": [KEY_DOWN], "pad": [JOY_BUTTON_DPAD_DOWN], "axes": [JOY_AXIS_LEFT_Y]},
	&"left": {"keys": [KEY_LEFT, KEY_A], "kb2": [KEY_LEFT], "pad": [JOY_BUTTON_DPAD_LEFT], "axes": [JOY_AXIS_LEFT_X]},
	&"right": {"keys": [KEY_RIGHT, KEY_D], "kb2": [KEY_RIGHT], "pad": [JOY_BUTTON_DPAD_RIGHT], "axes": [JOY_AXIS_LEFT_X]},
	&"move": {"keys": [KEY_W, KEY_A, KEY_S, KEY_D], "kb2": [KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT],
		"pad": [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT],
		"axes": [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]},
	&"aim": {"keys": [KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT], "kb2": [KEY_CTRL], "mouse": [MOUSE_BUTTON_LEFT],
		"pad": [JOY_BUTTON_X], "axes": [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]},
	&"nova": {"keys": [KEY_SPACE], "kb2": [KEY_ENTER], "mouse": [MOUSE_BUTTON_RIGHT],
		"pad": [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_A], "axes": [JOY_AXIS_TRIGGER_RIGHT]},
	&"pause": {"keys": [KEY_ESCAPE, KEY_P], "pad": [JOY_BUTTON_START]},
	&"cards": {"keys": [KEY_E], "kb2": [KEY_I], "pad": [JOY_BUTTON_LEFT_SHOULDER], "axes": [JOY_AXIS_TRIGGER_LEFT]},
	&"card1": {"keys": [KEY_1, KEY_KP_1], "kb2": [KEY_8, KEY_KP_8], "pad": [JOY_BUTTON_X]},
	&"card2": {"keys": [KEY_2, KEY_KP_2], "kb2": [KEY_9, KEY_KP_9], "pad": [JOY_BUTTON_Y]},
	&"card3": {"keys": [KEY_3, KEY_KP_3], "kb2": [KEY_0, KEY_KP_0], "pad": [JOY_BUTTON_B]},
	&"redraw": {"keys": [KEY_R], "kb2": [KEY_O], "pad": [JOY_BUTTON_DPAD_DOWN]},
	&"begin": {"keys": [KEY_ENTER, KEY_KP_ENTER], "pad": [JOY_BUTTON_START]},
	&"add_apprentice": {"keys": [KEY_EQUAL, KEY_KP_ADD, KEY_PLUS], "pad": [JOY_BUTTON_Y]},
	&"remove_apprentice": {"keys": [KEY_MINUS, KEY_KP_SUBTRACT], "pad": [JOY_BUTTON_X]},
	&"heroes": {"keys": [KEY_H], "pad": [JOY_BUTTON_RIGHT_SHOULDER]},
	&"invite": {"keys": [KEY_I], "pad": [JOY_BUTTON_BACK]},
}

## The input device of the latest press anywhere (note_key sets it for every event): what the pictures of the
## menus show. NO_DEVICE until somebody presses.
static var last_device: int = NO_DEVICE

static var bomb_counts := {}
static var _bomb_held := {}
static var touch: TouchControls = null
## When true, gameplay input comes from Arena's demo bot (autotest).
static var bot := false
static var bot_passive := false

## One list of a row of BINDINGS ([] when the row has none of that list).
static func binding_list(row: StringName, list: String) -> Array:
	return (BINDINGS[row] as Dictionary).get(list, [])


static func read(device: int, player_screen_pos: Vector2, viewport: Viewport) -> PackedFloat32Array:
	var move := Vector2.ZERO
	var aim := Vector2.ZERO
	var fire := false
	var bomb := false
	if device == G.DEV_KB2:
		return _read_kb2()
	var arrows := not G.local_devices.has(G.DEV_KB2)
	var mv_keys := binding_list(&"move", "keys") # up, left, down, right
	var aim_keys := binding_list(&"aim", "keys")
	if device == G.DEV_KBM:
		if Input.is_physical_key_pressed(mv_keys[1]): move.x -= 1
		if Input.is_physical_key_pressed(mv_keys[3]): move.x += 1
		if Input.is_physical_key_pressed(mv_keys[0]): move.y -= 1
		if Input.is_physical_key_pressed(mv_keys[2]): move.y += 1
		if arrows:
			if Input.is_physical_key_pressed(aim_keys[1]): aim.x -= 1
			if Input.is_physical_key_pressed(aim_keys[3]): aim.x += 1
			if Input.is_physical_key_pressed(aim_keys[0]): aim.y -= 1
			if Input.is_physical_key_pressed(aim_keys[2]): aim.y += 1
		if aim != Vector2.ZERO:
			fire = true
		elif Input.is_mouse_button_pressed(binding_list(&"aim", "mouse")[0]) and not G.touch_active:
			aim = viewport.get_mouse_position() - player_screen_pos
			fire = true
		bomb = Input.is_physical_key_pressed(binding_list(&"nova", "keys")[0]) \
			or (Input.is_mouse_button_pressed(binding_list(&"nova", "mouse")[0]) and not G.touch_active)
		if touch and G.touch_active:
			if touch.move_vec.length() > 0.15:
				move = touch.move_vec
			if touch.aim_vec.length() > 0.2:
				aim = touch.aim_vec
				fire = true
			bomb = bomb or touch.bomb_down
	else:
		var mv_axes := binding_list(&"move", "axes")
		var mv_pad := binding_list(&"move", "pad")
		var aim_axes := binding_list(&"aim", "axes")
		var nova_pad := binding_list(&"nova", "pad")
		move = Vector2(Input.get_joy_axis(device, mv_axes[0]), Input.get_joy_axis(device, mv_axes[1]))
		if move.length() < MOVE_DEAD:
			move = Vector2.ZERO
		if Input.is_joy_button_pressed(device, mv_pad[1]): move.x = -1
		if Input.is_joy_button_pressed(device, mv_pad[3]): move.x = 1
		if Input.is_joy_button_pressed(device, mv_pad[0]): move.y = -1
		if Input.is_joy_button_pressed(device, mv_pad[2]): move.y = 1
		aim = Vector2(Input.get_joy_axis(device, aim_axes[0]), Input.get_joy_axis(device, aim_axes[1]))
		if aim.length() > AIM_DEAD:
			fire = true
		else:
			aim = Vector2.ZERO
			# Face-button fire for pads without a comfortable right stick.
			if Input.is_joy_button_pressed(device, binding_list(&"aim", "pad")[0]):
				fire = true
		bomb = Input.is_joy_button_pressed(device, nova_pad[0]) \
			or Input.is_joy_button_pressed(device, nova_pad[1]) \
			or Input.get_joy_axis(device, binding_list(&"nova", "axes")[0]) > TRIGGER_DOWN
	if move.length() > 1.0:
		move = move.normalized()
	# Bombs are sent as a press counter so a dropped packet never loses one.
	_count_bomb(device, bomb)
	return PackedFloat32Array([move.x, move.y, aim.x, aim.y, 1.0 if fire else 0.0, float(bomb_counts.get(device, 0))])

## Right Ctrl held (seat 2's fire). Polling cannot tell a right-hand key from the left one, so G feeds every key
## event through note_key.
static var _kb2_held := {}
static var _kb2_face := Vector2.DOWN

## Records right Ctrl's state and the device of the latest press (last_device).
static func note_key(event: InputEvent) -> void:
	if event is InputEventKey and event.location == KEY_LOCATION_RIGHT and event.keycode == _kb2_fire_key():
		_kb2_held[event.keycode] = event.pressed
	_note_last_device(event)


## Seat 2's fire key (right Ctrl, read by its keycode and KEY_LOCATION_RIGHT).
static func _kb2_fire_key() -> int:
	return binding_list(&"aim", "kb2")[0]


## True for a key event of seat 2's own confirm key, right Ctrl, in either direction (location right).
static func is_kb2_confirm_key(event: InputEvent) -> bool:
	return event is InputEventKey and event.keycode in binding_list(&"confirm", "kb2") \
		and event.location == KEY_LOCATION_RIGHT


## Sets last_device from one event: a pressed, non-echo key (key_device), a pressed mouse button or a touch (the
## keyboard player's hand), a pressed pad button, or a pad axis past its dead zone. Everything else changes nothing.
static func _note_last_device(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.pressed and not event.echo:
			last_device = key_device(event)
	elif event is InputEventMouseButton or event is InputEventScreenTouch:
		if event.pressed:
			last_device = G.DEV_KBM
	elif event is InputEventJoypadButton:
		if event.pressed:
			last_device = event.device
	elif event is InputEventJoypadMotion:
		if _axis_past_dead(event.axis, event.axis_value):
			last_device = event.device


## Whether a pad axis at `value` is a deliberate push: a left stick axis past MOVE_DEAD, a right stick axis past
## AIM_DEAD, a trigger past TRIGGER_DOWN (a trigger resting at -1 is no press).
static func _axis_past_dead(axis: int, value: float) -> bool:
	if axis in binding_list(&"move", "axes"):
		return absf(value) > MOVE_DEAD
	if axis in binding_list(&"aim", "axes"):
		return absf(value) > AIM_DEAD
	if axis in binding_list(&"nova", "axes") or axis in binding_list(&"cards", "axes"):
		return value > TRIGGER_DOWN
	return false


## True for a right Ctrl press (seat 2's fire and confirm).
static func is_kb2_confirm(event: InputEvent) -> bool:
	return is_kb2_confirm_key(event) and event.pressed and not event.echo

static func _read_kb2() -> PackedFloat32Array:
	var move := Vector2.ZERO
	var mv_keys := binding_list(&"move", "kb2") # up, left, down, right
	if Input.is_physical_key_pressed(mv_keys[1]): move.x -= 1
	if Input.is_physical_key_pressed(mv_keys[3]): move.x += 1
	if Input.is_physical_key_pressed(mv_keys[0]): move.y -= 1
	if Input.is_physical_key_pressed(mv_keys[2]): move.y += 1
	move = move.normalized()
	if move != Vector2.ZERO:
		_kb2_face = move
	var fire := bool(_kb2_held.get(_kb2_fire_key(), false))
	var aim := _kb2_face if fire else Vector2.ZERO
	_count_bomb(G.DEV_KB2, Input.is_physical_key_pressed(binding_list(&"nova", "kb2")[0]))
	return PackedFloat32Array([move.x, move.y, aim.x, aim.y, 1.0 if fire else 0.0, float(bomb_counts.get(G.DEV_KB2, 0))])

## The device a key or pad event belongs to: seat 2 (G.DEV_KB2) for the arrows and right Ctrl while it is seated,
## G.DEV_KBM for other keys, the pad for pad events, else NO_DEVICE.
static func key_device(event: InputEvent) -> int:
	if event is InputEventKey:
		if is_kb2_confirm(event):
			return G.DEV_KB2
		if G.local_devices.has(G.DEV_KB2) and event.physical_keycode in binding_list(&"move", "kb2"):
			return G.DEV_KB2
		return G.DEV_KBM
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return event.device
	return NO_DEVICE

## While true no press counts: the arena sets it while a menu is up, so the button that confirms in a menu is no
## Nova. A button still held when it ends stays held until released.
static var bomb_muted := false

static func _count_bomb(device: int, bomb: bool) -> void:
	var held: bool = _bomb_held.get(device, false)
	if bomb and not held and not bomb_muted:
		bomb_counts[device] = int(bomb_counts.get(device, 0)) + 1
	_bomb_held[device] = bomb or bomb_muted

## Treats `device`'s button as already held (the pause menu closed on it), so it casts nothing until released.
static func swallow_bomb(device: int) -> void:
	_bomb_held[device] = true

## True for the press that leaves the results screen: confirm, a tap or click, or a fresh arrow key (a held one
## repeats as an echo and must not).
static func results_dismiss(event: InputEvent) -> bool:
	if confirm_device(event) != NO_DEVICE:
		return true
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		return event.pressed
	return event is InputEventKey and event.pressed and not event.echo \
		and event.physical_keycode in binding_list(&"move", "kb2")

## Menu helpers ------------------------------------------------------------
## Returns a device id that just pressed "confirm", or NO_DEVICE.
static func confirm_device(event: InputEvent) -> int:
	if is_kb2_confirm(event):
		return G.DEV_KB2
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in binding_list(&"confirm", "keys"):
			return G.DEV_KBM
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index in binding_list(&"confirm", "pad"):
			return event.device
	return NO_DEVICE

static func back_pressed(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		return event.physical_keycode in binding_list(&"back", "keys")
	if event is InputEventJoypadButton and event.pressed:
		return event.button_index in binding_list(&"back", "pad")
	return false

## [device, -1 left or +1 right] for a sideways menu press, or [NO_DEVICE, 0]. The lobby uses it so each player
## steps through the wizards with their own keyboard or pad.
static func menu_side(event: InputEvent) -> Array:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in binding_list(&"left", "keys"): return [key_device(event), -1]
		if event.physical_keycode in binding_list(&"right", "keys"): return [key_device(event), 1]
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index in binding_list(&"left", "pad"): return [event.device, -1]
		if event.button_index in binding_list(&"right", "pad"): return [event.device, 1]
	if event is InputEventJoypadMotion and event.axis in binding_list(&"left", "axes"):
		var key := "stickx%d" % event.device
		var was: float = _bomb_held.get(key, 0.0)
		_bomb_held[key] = event.axis_value
		if event.axis_value < -MENU_EDGE and was >= -MENU_EDGE: return [event.device, -1]
		if event.axis_value > MENU_EDGE and was <= MENU_EDGE: return [event.device, 1]
	return [NO_DEVICE, 0]

## -1 up, +1 down, 0 none.
static func menu_dir(event: InputEvent) -> int:
	if event is InputEventKey and event.pressed:
		if event.physical_keycode in binding_list(&"up", "keys"): return -1
		if event.physical_keycode in binding_list(&"down", "keys"): return 1
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index in binding_list(&"up", "pad"): return -1
		if event.button_index in binding_list(&"down", "pad"): return 1
	if event is InputEventJoypadMotion and event.axis in binding_list(&"up", "axes"):
		# Edge-triggered stick navigation.
		var key := "stick%d" % event.device
		var was: float = _bomb_held.get(key, 0.0)
		_bomb_held[key] = event.axis_value
		if event.axis_value < -MENU_EDGE and was >= -MENU_EDGE: return -1
		if event.axis_value > MENU_EDGE and was <= MENU_EDGE: return 1
	return 0
