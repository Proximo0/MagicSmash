class_name Glyphs
extends RefCounted
## Button pictures for every prompt: which family a device belongs to (keyboard, a second keyboard, Xbox,
## PlayStation, Switch, touch), a 9 px picture of each game action for each family (drawn here, in code, from letter
## maps and the font's own letters), the button's name in words for a sentence that cannot hold a picture, and
## hint lines that mix both. The keys, buttons and axes a picture stands for are entries of PlayerInput.BINDINGS (the
## same table the game's reads use): DATA says which entry of a row an action pictures, and the look tables
## below say how a key, a button or a stick looks in each family. Drawing and measuring only.

const KEYBOARD := 0
const KEYBOARD2 := 1
const XBOX := 2
const PLAYSTATION := 3
const SWITCH := 4
const TOUCH := 5
const FAMILY_NAMES: Array[String] = ["KEYBOARD", "KEYBOARD 2", "XBOX", "PLAYSTATION", "SWITCH", "TOUCH"]

## A picture is this tall: one px above and one below the font's 7 px letters, the height of the tray's keycap.
const PIC_H := 9
## Clear px between a picture and anything beside it in a hint line.
const PIC_GAP := 2
## Px between the keycaps of one picture (the arrow row, a key beside a key).
const KEY_GAP := 1
## A hint line's pictures are drawn this many px above its words' top.
const PIC_LIFT := 1

## Pad names (lower case) to the family of their letters: [words, family], the first entry whose every word is in
## the name wins, none is XBOX (the Steam Deck, Steam's virtual pad, 8BitDo, GameCube, Wii, N64 and every unknown
## or empty name). A Nintendo "Pro Controller" is Switch's only together with the word Nintendo.
const PAD_NAMES: Array = [
	[["xbox"], XBOX], [["xinput"], XBOX], [["steam"], XBOX],
	[["dualsense"], PLAYSTATION], [["dualshock"], PLAYSTATION], [["playstation"], PLAYSTATION],
	[["sony"], PLAYSTATION], [["ps2"], PLAYSTATION], [["ps3"], PLAYSTATION], [["ps4"], PLAYSTATION],
	[["ps5"], PLAYSTATION],
	[["switch"], SWITCH], [["joy-con"], SWITCH], [["nintendo", "pro controller"], SWITCH],
]

## Device id to a pad's name: tests and pictures name pads here, since the engine cannot be given a pretend pad.
## Empty in a real game.
static var test_names: Dictionary = {}

## The 28 actions a picture exists for: the 20 rows of PlayerInput.BINDINGS and eight that borrow rows.
const ACTIONS: Array[StringName] = [
	&"confirm", &"back", &"up", &"down", &"left", &"right", &"move", &"aim", &"nova", &"pause", &"cards",
	&"card1", &"card2", &"card3", &"redraw", &"begin", &"add_apprentice", &"remove_apprentice", &"heroes", &"invite",
	&"join", &"use", &"next", &"skip", &"banish", &"up_down", &"left_right", &"dpad",
]
## The borrowers: another action's picture and words.
const ALIASES := {&"join": &"confirm", &"use": &"confirm", &"next": &"confirm", &"skip": &"back"}
## What a touch screen shows as TAP.
const TAP_ACTIONS: Array[StringName] = [&"confirm", &"join", &"use", &"next", &"begin"]

## Which entries a picture stands for: per group "k1" keyboard seat 1, "k2" seat 2 (missing: seat 1's), "pad", and
## "s2" seat 1's while seat 2 is seated (the arrows are seat 2's then). Each piece is [row, list, index into that
## list] of PlayerInput.BINDINGS. "cap": the groups drawn as one keycap of the pieces' labels; "hold": a hold mark
## first; "diamond": the pad group is the pick diamond.
const DATA := {
	&"confirm": {"k1": [[&"confirm", "keys", 0]], "k2": [[&"confirm", "kb2", 0]], "pad": [[&"confirm", "pad", 0]]},
	&"back": {"k1": [[&"back", "keys", 0]], "pad": [[&"back", "pad", 0]]},
	&"up": {"k1": [[&"up", "keys", 0]], "k2": [[&"up", "kb2", 0]], "pad": [[&"up", "pad", 0]]},
	&"down": {"k1": [[&"down", "keys", 0]], "k2": [[&"down", "kb2", 0]], "pad": [[&"down", "pad", 0]]},
	&"left": {"k1": [[&"left", "keys", 0]], "s2": [[&"left", "keys", 1]], "k2": [[&"left", "kb2", 0]],
		"pad": [[&"left", "pad", 0]]},
	&"right": {"k1": [[&"right", "keys", 0]], "s2": [[&"right", "keys", 1]], "k2": [[&"right", "kb2", 0]],
		"pad": [[&"right", "pad", 0]]},
	&"move": {"k1": [[&"move", "keys", 0], [&"move", "keys", 1], [&"move", "keys", 2], [&"move", "keys", 3]],
		"k2": [[&"move", "kb2", 0], [&"move", "kb2", 1], [&"move", "kb2", 2], [&"move", "kb2", 3]],
		"pad": [[&"move", "axes", 0], [&"move", "axes", 1]], "cap": ["k1"]},
	&"aim": {"k1": [[&"aim", "keys", 0], [&"aim", "keys", 1], [&"aim", "keys", 2], [&"aim", "keys", 3]],
		"s2": [[&"aim", "mouse", 0]], "k2": [[&"aim", "kb2", 0]],
		"pad": [[&"aim", "axes", 0], [&"aim", "axes", 1]]},
	&"nova": {"k1": [[&"nova", "keys", 0]], "k2": [[&"nova", "kb2", 0]], "pad": [[&"nova", "pad", 0]]},
	&"pause": {"k1": [[&"pause", "keys", 0]], "pad": [[&"pause", "pad", 0]]},
	&"cards": {"k1": [[&"cards", "keys", 0]], "k2": [[&"cards", "kb2", 0]], "pad": [[&"cards", "pad", 0]]},
	&"card1": {"k1": [[&"card1", "keys", 0]], "k2": [[&"card1", "kb2", 0]], "pad": [[&"card1", "pad", 0]]},
	&"card2": {"k1": [[&"card2", "keys", 0]], "k2": [[&"card2", "kb2", 0]], "pad": [[&"card2", "pad", 0]]},
	&"card3": {"k1": [[&"card3", "keys", 0]], "k2": [[&"card3", "kb2", 0]], "pad": [[&"card3", "pad", 0]]},
	&"redraw": {"k1": [[&"redraw", "keys", 0]], "k2": [[&"redraw", "kb2", 0]], "pad": [[&"redraw", "pad", 0]]},
	&"begin": {"k1": [[&"begin", "keys", 0]], "pad": [[&"begin", "pad", 0]]},
	&"add_apprentice": {"k1": [[&"add_apprentice", "keys", 0]], "pad": [[&"add_apprentice", "pad", 0]]},
	&"remove_apprentice": {"k1": [[&"remove_apprentice", "keys", 0]], "pad": [[&"remove_apprentice", "pad", 0]]},
	&"heroes": {"k1": [[&"heroes", "keys", 0]], "pad": [[&"heroes", "pad", 0]]},
	&"invite": {"k1": [[&"invite", "keys", 0]], "pad": [[&"invite", "pad", 0]]},
	&"banish": {"k1": [[&"card1", "keys", 0], [&"card2", "keys", 0], [&"card3", "keys", 0]],
		"k2": [[&"card1", "kb2", 0], [&"card2", "kb2", 0], [&"card3", "kb2", 0]],
		"pad": [[&"card1", "pad", 0], [&"card2", "pad", 0], [&"card3", "pad", 0]],
		"cap": ["k1", "k2"], "hold": true, "diamond": true},
	&"up_down": {"k1": [[&"up", "keys", 0], [&"down", "keys", 0]], "k2": [[&"up", "kb2", 0], [&"down", "kb2", 0]],
		"pad": [[&"up", "pad", 0], [&"down", "pad", 0]]},
	&"left_right": {"k1": [[&"left", "keys", 0], [&"right", "keys", 0]],
		"s2": [[&"left", "keys", 1], [&"right", "keys", 1]],
		"k2": [[&"left", "kb2", 0], [&"right", "kb2", 0]], "pad": [[&"left", "pad", 0], [&"right", "pad", 0]]},
	&"dpad": {"k1": [[&"up", "keys", 0], [&"left", "keys", 0], [&"down", "keys", 0], [&"right", "keys", 0]],
		"k2": [[&"up", "kb2", 0], [&"left", "kb2", 0], [&"down", "kb2", 0], [&"right", "kb2", 0]],
		"pad": [[&"up", "pad", 0], [&"left", "pad", 0], [&"down", "pad", 0], [&"right", "pad", 0]]},
}

## How a key looks: its keycap's label (a keycap is composed from the font's letters), or LOOK_ARROW for an arrow key
## (a keycap with a drawn arrowhead), by keycode; and the arrow keys' words and their order in a row.
const KEY_LABELS := {
	KEY_ENTER: "ENTER", KEY_KP_ENTER: "ENTER", KEY_SPACE: "SPACE", KEY_ESCAPE: "ESC", KEY_CTRL: "R CTRL",
	KEY_E: "E", KEY_I: "I", KEY_O: "O", KEY_R: "R", KEY_H: "H", KEY_P: "P", KEY_Z: "Z",
	KEY_W: "W", KEY_A: "A", KEY_S: "S", KEY_D: "D",
	KEY_1: "1", KEY_2: "2", KEY_3: "3", KEY_8: "8", KEY_9: "9", KEY_0: "0",
	KEY_EQUAL: "+", KEY_PLUS: "+", KEY_MINUS: "-",
}
const ARROW_KEYS := {KEY_UP: &"up", KEY_LEFT: &"left", KEY_DOWN: &"down", KEY_RIGHT: &"right"}
const DIRECTION_WORDS := {&"up": "UP", &"left": "LEFT", &"down": "DOWN", &"right": "RIGHT"}
## The keycaps of an arrow row go left, up, down, right, as on a keyboard.
const ARROW_ORDER: Array[StringName] = [&"left", &"up", &"down", &"right"]
const STICK_LOOKS := {JOY_AXIS_LEFT_X: "stick_l", JOY_AXIS_LEFT_Y: "stick_l", JOY_AXIS_RIGHT_X: "stick_r",
	JOY_AXIS_RIGHT_Y: "stick_r"}
const STICK_WORDS := {"stick_l": "LEFT STICK", "stick_r": "RIGHT STICK"}
## A d-pad button to the arm it lights.
const DPAD_ARMS := {JOY_BUTTON_DPAD_UP: &"up", JOY_BUTTON_DPAD_LEFT: &"left", JOY_BUTTON_DPAD_DOWN: &"down",
	JOY_BUTTON_DPAD_RIGHT: &"right"}
## A pad button (Godot's layout: A is the bottom face button) to its map and its word, by family.
const PAD_LOOKS := {
	XBOX: {JOY_BUTTON_A: "xbox_a", JOY_BUTTON_B: "xbox_b", JOY_BUTTON_X: "xbox_x", JOY_BUTTON_Y: "xbox_y",
		JOY_BUTTON_LEFT_SHOULDER: "xbox_lb", JOY_BUTTON_RIGHT_SHOULDER: "xbox_rb", JOY_BUTTON_START: "xbox_menu",
		JOY_BUTTON_BACK: "xbox_view"},
	PLAYSTATION: {JOY_BUTTON_A: "ps_cross", JOY_BUTTON_B: "ps_circle", JOY_BUTTON_X: "ps_square",
		JOY_BUTTON_Y: "ps_triangle", JOY_BUTTON_LEFT_SHOULDER: "ps_l1", JOY_BUTTON_RIGHT_SHOULDER: "ps_r1",
		JOY_BUTTON_START: "ps_options", JOY_BUTTON_BACK: "ps_share"},
	SWITCH: {JOY_BUTTON_A: "sw_b", JOY_BUTTON_B: "sw_a", JOY_BUTTON_X: "sw_y", JOY_BUTTON_Y: "sw_x",
		JOY_BUTTON_LEFT_SHOULDER: "sw_l", JOY_BUTTON_RIGHT_SHOULDER: "sw_r", JOY_BUTTON_START: "sw_plus",
		JOY_BUTTON_BACK: "sw_minus"},
}
const PAD_WORDS := {
	XBOX: {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_LEFT_SHOULDER: "LB",
		JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_START: "MENU", JOY_BUTTON_BACK: "VIEW"},
	PLAYSTATION: {JOY_BUTTON_A: "CROSS", JOY_BUTTON_B: "CIRCLE", JOY_BUTTON_X: "SQUARE", JOY_BUTTON_Y: "TRIANGLE",
		JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1", JOY_BUTTON_START: "OPTIONS",
		JOY_BUTTON_BACK: "SELECT"},
	SWITCH: {JOY_BUTTON_A: "B", JOY_BUTTON_B: "A", JOY_BUTTON_X: "Y", JOY_BUTTON_Y: "X", JOY_BUTTON_LEFT_SHOULDER: "L",
		JOY_BUTTON_RIGHT_SHOULDER: "R", JOY_BUTTON_START: "+", JOY_BUTTON_BACK: "-"},
}

## The letters of every map, each a colour the game already uses.
const PALETTE := {
	"i": Color("0b0716"), # Occult.INK: the keycap labels and the mouse's outline
	"o": Color("5a4f70"), # the tray's spent grey (its empty counters): the rim of a pad button, which INK loses on a dark screen
	"d": Color("2a1f45"), # a button's body: the title's chosen-row band
	"f": Color("e8dcc0"), # Occult.BONE: the keycap face and the bone letters (the tray's keycap)
	"l": Color("a89a80"), # the keycap's lip (the tray's keycaps before Glyphs)
	"g": Color("5dff7a"), # TarotArt.PALETTE g: Xbox A, the PlayStation triangle
	"r": Color("e8364f"), # TarotArt.PALETTE r: Xbox B, the PlayStation circle
	"b": Color("8bdcff"), # the title's crystal blue (4b6bff, TarotArt b, is too dark on the button body): Xbox X
	"y": Color("ffd94d"), # Occult.GOLD: Xbox Y, lit d-pad arms, the hold mark
	"c": Color("7fe8ff"), # TarotArt.PALETTE c: the PlayStation cross
	"p": Color("ff8a9a"), # the tray's banish pink: the PlayStation square
	"u": Color("8a7aa8"), # the tray's unlit dots: unlit d-pad arms and pick dots
	"x": Color.WHITE, # the lit pick dot's centre (the tray's pick diamond before Glyphs)
	"m": Color("b8a8d8"), # Occult.DIM: a stick's ring
}

## Every fixed picture, one letter a pixel ("." clear), all 9 rows tall. Face buttons are round with the symbol of
## their family, bumpers wider and flat below, small buttons shaped by their family, a stick a ring with its cap
## (L or R on it), the d-pad a cross whose lit arms are drawn over the base, the pick diamond the tray's four dots.
const MAPS := {
	"xbox_a": ["..ooooo..", ".oodddoo.", "oodgggdoo", "odgdddgdo", "odgggggdo", "odgdddgdo", "oogdddgoo", ".oodddoo.", "..ooooo.."],
	"xbox_b": ["..ooooo..", ".oodddoo.", "oorrrrdoo", "odrdddrdo", "odrrrrddo", "odrdddrdo", "oorrrrdoo", ".oodddoo.", "..ooooo.."],
	"xbox_x": ["..ooooo..", ".oodddoo.", "oobbdbboo", "oddbbbddo", "odddbdddo", "oddbbbddo", "oobbdbboo", ".oodddoo.", "..ooooo.."],
	"xbox_y": ["..ooooo..", ".oodddoo.", "ooydddyoo", "oddydyddo", "odddydddo", "odddydddo", "ooddyddoo", ".oodddoo.", "..ooooo.."],
	"ps_cross": ["..ooooo..", ".oodddoo.", "oocdddcoo", "oddcdcddo", "odddcdddo", "oddcdcddo", "oocdddcoo", ".oodddoo.", "..ooooo.."],
	"ps_circle": ["..ooooo..", ".oodddoo.", "oodrrrdoo", "odrdddrdo", "odrdddrdo", "odrdddrdo", "oodrrrdoo", ".oodddoo.", "..ooooo.."],
	"ps_square": ["..ooooo..", ".oodddoo.", "oopppppoo", "odpdddpdo", "odpdddpdo", "odpdddpdo", "oopppppoo", ".oodddoo.", "..ooooo.."],
	"ps_triangle": ["..ooooo..", ".oodddoo.", "ooddgddoo", "oddgdgddo", "oddgdgddo", "odgdddgdo", "oogggggoo", ".oodddoo.", "..ooooo.."],
	"sw_a": ["..ooooo..", ".oodddoo.", "oodfffdoo", "odfdddfdo", "odfffffdo", "odfdddfdo", "oofdddfoo", ".oodddoo.", "..ooooo.."],
	"sw_b": ["..ooooo..", ".oodddoo.", "ooffffdoo", "odfdddfdo", "odffffddo", "odfdddfdo", "ooffffdoo", ".oodddoo.", "..ooooo.."],
	"sw_x": ["..ooooo..", ".oodddoo.", "oofdddfoo", "oddfdfddo", "odddfdddo", "oddfdfddo", "oofdddfoo", ".oodddoo.", "..ooooo.."],
	"sw_y": ["..ooooo..", ".oodddoo.", "oofdddfoo", "oddfdfddo", "odddfdddo", "odddfdddo", "ooddfddoo", ".oodddoo.", "..ooooo.."],
	"xbox_lb": ["..ooooooooo..", ".odddddddddo.", "oddfdddffdddo", "oddfdddfdfddo", "oddfdddffdddo", "oddfdddfdfddo", "oddfffdffdddo", "odddddddddddo", "ooooooooooooo"],
	"xbox_rb": ["..ooooooooo..", ".odddddddddo.", "oddffddffdddo", "oddfdfdfdfddo", "oddffddffdddo", "oddfdfdfdfddo", "oddfdfdffdddo", "odddddddddddo", "ooooooooooooo"],
	"ps_l1": ["..ooooooooo..", ".odddddddddo.", "oddfddddfdddo", "oddfdddffdddo", "oddfddddfdddo", "oddfddddfdddo", "oddfffdfffddo", "odddddddddddo", "ooooooooooooo"],
	"ps_r1": ["..ooooooooo..", ".odddddddddo.", "oddffdddfdddo", "oddfdfdffdddo", "oddffdddfdddo", "oddfdfddfdddo", "oddfdfdfffddo", "odddddddddddo", "ooooooooooooo"],
	"sw_l": ["..ooooooo..", ".odddddddo.", "odddfdddddo", "odddfdddddo", "odddfdddddo", "odddfdddddo", "odddfffdddo", "odddddddddo", "ooooooooooo"],
	"sw_r": ["..ooooooo..", ".odddddddo.", "odddffddddo", "odddfdfdddo", "odddffddddo", "odddfdfdddo", "odddfdfdddo", "odddddddddo", "ooooooooooo"],
	"xbox_view": ["...........", ".ooooooooo.", "ooddfffffoo", "odddfdddfdo", "odfffffffdo", "odfdddfdddo", "oofffffddoo", ".ooooooooo.", "..........."],
	"xbox_menu": ["...........", ".ooooooooo.", "oofffffffoo", "odddddddddo", "odfffffffdo", "odddddddddo", "oofffffffoo", ".ooooooooo.", "..........."],
	"ps_share": [".............", "..ooooooooo..", ".oodddddddoo.", "oodddddddddoo", "odddddddddddo", "oodddddddddoo", ".oodddddddoo.", "..ooooooooo..", "............."],
	"ps_options": [".............", "..ooooooooo..", ".oodfffffdoo.", "oodddddddddoo", "odddfffffdddo", "oodddddddddoo", ".oodfffffdoo.", "..ooooooooo..", "............."],
	"sw_minus": [".......", "..ooo..", ".oodoo.", "oodddoo", "offfffo", "oodddoo", ".oodoo.", "..ooo..", "......."],
	"sw_plus": [".......", "..ooo..", ".oofoo.", "oodfdoo", "offfffo", "oodfdoo", ".oofoo.", "..ooo..", "......."],
	"stick_l": ["..ooooo..", ".oommmoo.", "oomfddmoo", "omdfdddmo", "omdfdddmo", "omdfdddmo", "oomfffmoo", ".oommmoo.", "..ooooo.."],
	"stick_r": ["..ooooo..", ".oommmoo.", "oomffdmoo", "omdfdfdmo", "omdffddmo", "omdfdfdmo", "oomfdfmoo", ".oommmoo.", "..ooooo.."],
	"dpad": ["...uuu...", "...uuu...", "...uuu...", "uuuuuuuuu", "uuuuduuuu", "uuuuuuuuu", "...uuu...", "...uuu...", "...uuu..."],
	"dpad_up": ["...yyy...", "...yyy...", "...yyy...", ".........", ".........", ".........", ".........", ".........", "........."],
	"dpad_left": [".........", ".........", ".........", "yyy......", "yyy......", "yyy......", ".........", ".........", "........."],
	"dpad_down": [".........", ".........", ".........", ".........", ".........", ".........", "...yyy...", "...yyy...", "...yyy..."],
	"dpad_right": [".........", ".........", ".........", "......yyy", "......yyy", "......yyy", ".........", ".........", "........."],
	"pick_diamond": ["...yyy...", "...yxy...", "...yyy...", "yyy...yyy", "yxy...yxy", "yyy...yyy", "...uuu...", "...uuu...", "...uuu..."],
	"hold_mark": ["yyyyyyy", "yyyyyyy", ".yyyyy.", "..yyy..", "...y...", "..yyy..", ".yyyyy.", "yyyyyyy", "yyyyyyy"],
	"mouse": [".iiiii.", "iyyiffi", "iyyiffi", "iyyiffi", "iiiiiii", "ifffffi", "ifffffi", "ifffffi", ".iiiii."],
	"arrow_up": ["fffffff", "fffifff", "ffiiiff", "fiiiiif", "fffifff", "fffifff", "fffifff", "fffifff", "lllllll"],
	"arrow_left": ["fffffff", "fffffff", "fffifff", "ffiifff", "fiiiiif", "ffiifff", "fffifff", "fffffff", "lllllll"],
	"arrow_down": ["fffffff", "fffifff", "fffifff", "fffifff", "fffifff", "fiiiiif", "ffiiiff", "fffifff", "lllllll"],
	"arrow_right": ["fffffff", "fffffff", "fffifff", "fffiiff", "fiiiiif", "fffiiff", "fffifff", "fffffff", "lllllll"],
}

static var _imgs: Dictionary = {}
static var _tex: Dictionary = {}


# ================================================================ families ===
## The family a pad name belongs to (PAD_NAMES), XBOX when no entry matches.
static func family_of_name(pad_name: String) -> int:
	var low := pad_name.to_lower()
	for entry: Array in PAD_NAMES:
		var all := true
		for word: String in entry[0]:
			if not low.contains(word):
				all = false
				break
		if all:
			return int(entry[1])
	return XBOX


## The family of a device: the keyboard (touch while the screen is touched), the second keyboard, a pad by its
## name; anything else (no device, an apprentice) is the table's.
static func family_of(device: int) -> int:
	if device == G.DEV_KBM:
		return TOUCH if G.touch_active else KEYBOARD
	if device == G.DEV_KB2:
		return KEYBOARD2
	if device >= 0:
		return family_of_name(String(test_names.get(device, Input.get_joy_name(device))))
	return table_family()


## The family of whoever pressed last (the keyboard's until somebody has).
static func table_family() -> int:
	var last := PlayerInput.last_device
	if last == G.DEV_KBM or last == G.DEV_KB2 or last >= 0:
		return family_of(last)
	return family_of(G.DEV_KBM) # nobody has pressed, or a device no family claims (an apprentice's id)


## The family of this machine's seat `slot` (its own device), or the table's when the seat is not this machine's
## or not seated.
static func seat_family(slot: int) -> int:
	for r: Dictionary in Net.my_slots():
		if int(r.slot) == slot:
			return family_of(int(r.device))
	return table_family()


# ================================================================ data ===
static func _seat2() -> bool:
	return G.local_devices.has(G.DEV_KB2)


static func _known(action: StringName) -> bool:
	if ACTIONS.has(action):
		return true
	push_error("Glyphs: unknown action %s" % action)
	return false


## The data group a picture of `action` takes for `family` ("k1", "s2", "k2" or "pad").
static func _group(action: StringName, family: int) -> String:
	var d: Dictionary = DATA[ALIASES.get(action, action)]
	if family == XBOX or family == PLAYSTATION or family == SWITCH:
		return "pad"
	if family == KEYBOARD2:
		return "k2" if d.has("k2") else "k1"
	return "s2" if d.has("s2") and _seat2() else "k1"


static func _pieces(action: StringName, family: int) -> Array:
	var d: Dictionary = DATA[ALIASES.get(action, action)]
	return d[_group(action, family)]


static func _input_of(piece: Array) -> int:
	return int(PlayerInput.binding_list(piece[0], String(piece[1]))[int(piece[2])])


## What the picture stands for: [row, list, input] triples, each an entry of PlayerInput.BINDINGS.
static func shown(action: StringName, family: int) -> Array:
	if not _known(action):
		return []
	var out: Array = []
	for piece: Array in _pieces(action, family):
		out.append([piece[0], piece[1], _input_of(piece)])
	return out


# ================================================================ words ===
## The button's name for a sentence that cannot hold a picture.
static func words(action: StringName, family: int) -> String:
	if not _known(action):
		return ""
	if family == TOUCH and TAP_ACTIONS.has(action):
		return "TAP"
	var base: StringName = ALIASES.get(action, action)
	var d: Dictionary = DATA[base]
	var group := _group(base, family)
	var items: Array = [] # [kind, word]
	for piece: Array in d[group]:
		items.append(_look_word(String(piece[1]), _input_of(piece), family))
	var text := ""
	if (d.get("cap", []) as Array).has(group):
		text = ("/" if d.has("hold") else "").join(items.map(func(it: Array) -> String: return it[1]))
	else:
		text = _join_words(items)
	return "HOLD " + text if d.has("hold") else text


## [kind, word] of one input: "arrow" and "arm" are directions (a picture of several joins them), the rest "plain".
static func _look_word(list: String, input: int, family: int) -> Array:
	if list == "keys" or list == "kb2":
		if ARROW_KEYS.has(input):
			return ["arrow", DIRECTION_WORDS[ARROW_KEYS[input]]]
		return ["plain", KEY_LABELS.get(input, OS.get_keycode_string(input as Key).to_upper())]
	if list == "mouse":
		return ["plain", "MOUSE"]
	if list == "axes":
		return ["plain", STICK_WORDS[STICK_LOOKS[input]]]
	if DPAD_ARMS.has(input):
		return ["arm", DIRECTION_WORDS[DPAD_ARMS[input]]]
	return ["plain", PAD_WORDS[_pad_family(family)][input]]


## Several arrow keys or d-pad arms read as ARROWS or D-PAD (all four) or as their direction words joined; anything
## else as its words joined, a repeated word (a stick's two axes) once.
static func _join_words(items: Array) -> String:
	var kinds := {}
	for it: Array in items:
		kinds[it[0]] = true
	if items.size() == 4 and kinds.size() == 1 and kinds.has("arrow"):
		return "ARROWS"
	if items.size() == 4 and kinds.size() == 1 and kinds.has("arm"):
		return "D-PAD"
	var out: Array[String] = []
	for it: Array in items:
		if out.is_empty() or out[out.size() - 1] != it[1]:
			out.append(it[1])
	return "/".join(out)


static func _pad_family(family: int) -> int:
	return family if family == XBOX or family == PLAYSTATION or family == SWITCH else XBOX


# ================================================================ pictures ===
## The picture of an action for a family (null for an unknown action). TOUCH draws the keyboard's.
static func texture(action: StringName, family: int) -> Texture2D:
	if not _known(action):
		return null
	var base: StringName = ALIASES.get(action, action)
	var group := _group(base, family)
	var fam := family if group == "pad" else (KEYBOARD2 if group == "k2" else KEYBOARD)
	var key := "%s|%d|%s" % [base, fam, group]
	if _tex.has(key):
		return _tex[key]
	var tex := ImageTexture.create_from_image(_build_picture(base, family, group))
	_tex[key] = tex
	return tex


static func width(action: StringName, family: int) -> int:
	var tex := texture(action, family)
	return tex.get_width() if tex != null else 0


## Draws the picture with its top-left at `at`; returns its width.
static func draw(ci: CanvasItem, at: Vector2, action: StringName, family: int, alpha: float = 1.0) -> int:
	var tex := texture(action, family)
	if tex == null:
		return 0
	ci.draw_texture(tex, at.floor(), Color(1, 1, 1, alpha))
	return tex.get_width()


## The map of one name as an image (cached).
static func _glyph_map_image(name: String) -> Image:
	if _imgs.has(name):
		return _imgs[name]
	var rows: Array = MAPS[name]
	var img := Image.create((rows[0] as String).length(), PIC_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if PALETTE.has(row[x]):
				img.set_pixel(x, y, PALETTE[row[x]])
	_imgs[name] = img
	return img


## A keycap as the tray drew it before Glyphs, without its outline: the face, the lip on the bottom row and the
## label in the font's letters one px in, the width the label's plus 2.
static func _keycap_image(label: String) -> Image:
	var key := "cap:" + label
	if _imgs.has(key):
		return _imgs[key]
	var w := PixelFont.text_width(label) + 2
	var img := Image.create(w, PIC_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(0, 0, w, PIC_H - 1), PALETTE["f"])
	img.fill_rect(Rect2i(0, PIC_H - 1, w, 1), PALETTE["l"])
	for i in label.length():
		for c: Vector2 in PixelFont.cells(label[i]):
			img.set_pixel(1 + i * (PixelFont.W + 1) + int(c.x), 1 + int(c.y), PALETTE["i"])
	_imgs[key] = img
	return img


## The d-pad with the given arms lit.
static func _dpad_image(arms: Array) -> Image:
	var img := _glyph_map_image("dpad").duplicate() as Image
	for arm: StringName in arms:
		var lit := _glyph_map_image("dpad_" + String(arm))
		img.blend_rect(lit, Rect2i(0, 0, lit.get_width(), PIC_H), Vector2i.ZERO)
	return img


## Lays the images in a row, KEY_GAP apart between keycaps and PIC_GAP otherwise.
static func _picture_row(parts: Array) -> Image:
	var w := 0
	for i in parts.size():
		w += (parts[i][0] as Image).get_width()
		if i > 0:
			w += KEY_GAP if parts[i][1] and parts[i - 1][1] else PIC_GAP
	var img := Image.create(w, PIC_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var x := 0
	for i in parts.size():
		if i > 0:
			x += KEY_GAP if parts[i][1] and parts[i - 1][1] else PIC_GAP
		var src: Image = parts[i][0]
		img.blend_rect(src, Rect2i(0, 0, src.get_width(), PIC_H), Vector2i(x, 0))
		x += src.get_width()
	return img


static func _build_picture(action: StringName, family: int, group: String) -> Image:
	var d: Dictionary = DATA[action]
	var parts: Array = [] # [image, is a keycap]
	if d.has("hold"):
		parts.append([_glyph_map_image("hold_mark"), false])
	var pieces: Array = d[group]
	if (d.get("cap", []) as Array).has(group):
		var label := ""
		for piece: Array in pieces:
			label += String(KEY_LABELS[_input_of(piece)])
		parts.append([_keycap_image(label), true])
	elif group == "pad" and d.has("diamond"):
		parts.append([_glyph_map_image("pick_diamond"), false])
	else:
		var arms: Array = []
		var arm_at := -1
		var arrows: Array = []
		var last := ""
		for piece: Array in pieces:
			var list := String(piece[1])
			var input := _input_of(piece)
			if list == "keys" or list == "kb2":
				if ARROW_KEYS.has(input):
					arrows.append(ARROW_KEYS[input])
				else:
					parts.append([_keycap_image(String(KEY_LABELS[input])), true])
			elif list == "mouse":
				parts.append([_glyph_map_image("mouse"), false])
			elif list == "axes":
				var look: String = STICK_LOOKS[input]
				if look != last:
					parts.append([_glyph_map_image(look), false])
				last = look
			elif DPAD_ARMS.has(input):
				if arm_at < 0:
					arm_at = parts.size()
					parts.append([null, false])
				arms.append(DPAD_ARMS[input])
			else:
				parts.append([_glyph_map_image(String((PAD_LOOKS[_pad_family(family)] as Dictionary)[input])), false])
		if arm_at >= 0:
			parts[arm_at] = [_dpad_image(arms), false]
		for dir: StringName in ARROW_ORDER:
			if arrows.has(dir):
				parts.append([_glyph_map_image("arrow_" + String(dir)), true])
	return _picture_row(parts)


# ================================================================ hint lines ===
## A hint is an Array of parts: a StringName is an action's picture, a String is words drawn as given. A picture has
## PIC_GAP clear px to anything beside it: a word advances its length * (W + 1), the 1 px spacing after its last
## letter included, so a picture after words adds one px less.
static func _gap_before_picture(after_words: bool, after_picture: bool) -> int:
	if after_picture:
		return PIC_GAP
	return PIC_GAP - 1 if after_words else 0


## The width of the line.
static func hint_width(parts: Array, family: int) -> int:
	var x := 0
	var after_pic := false
	var after_words := false
	for part: Variant in parts:
		if typeof(part) == TYPE_STRING_NAME:
			x += _gap_before_picture(after_words, after_pic) + width(part, family)
			after_pic = true
			after_words = false
		else:
			var s := String(part)
			if s.is_empty():
				continue
			if after_pic:
				x += PIC_GAP
			x += s.length() * (PixelFont.W + 1)
			after_pic = false
			after_words = true
	if after_words:
		x -= 1 # the font's spacing after the last letter, as PixelFont.text_width leaves it out
	return x


## Draws a hint with its words' top-left at `at` (pictures one px higher, taking the colour's alpha and never its
## hue). Returns the width.
static func draw_hint(ci: CanvasItem, at: Vector2, parts: Array, family: int, color: Color,
		outline: Color = Color(0, 0, 0, 0)) -> int:
	var x := floorf(at.x)
	var y := floorf(at.y)
	var after_pic := false
	var after_words := false
	for part: Variant in parts:
		if typeof(part) == TYPE_STRING_NAME:
			x += _gap_before_picture(after_words, after_pic)
			x += draw(ci, Vector2(x, y - PIC_LIFT), part, family, color.a)
			after_pic = true
			after_words = false
		else:
			var s := String(part)
			if s.is_empty():
				continue
			if after_pic:
				x += PIC_GAP
			PixelFont.draw(ci, s, Vector2(x, y), 1, color, outline)
			x += s.length() * (PixelFont.W + 1)
			after_pic = false
			after_words = true
	return hint_width(parts, family)


static func draw_hint_centered(ci: CanvasItem, center_x: float, y: float, parts: Array, family: int, color: Color,
		outline: Color = Color(0, 0, 0, 0)) -> int:
	var w := hint_width(parts, family)
	return draw_hint(ci, Vector2(center_x - w / 2.0, y), parts, family, color, outline)
