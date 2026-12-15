class_name LoginScreen
extends UiScreen
## Sign in: the account's name, its password and, for a new account on a friends server, the invite code it was
## given (docs/realm/ops.md "Friends server login"). The three are typed on one board; a field is picked with a
## click or TAB. With no password it is the dev login of local play (a --dev-login gateway on this PC). The name is
## remembered for next time; the password never is.

const NAME_MIN: int = 3
const NAME_MAX: int = 16
const PASS_MAX: int = 128
const CODE_MAX: int = 64
const FIELDS: Array[String] = ["name", "pass", "invite"]
const LABELS: Dictionary = {"name": "NAME", "pass": "PASSWORD", "invite": "INVITE CODE"}

var board: OuijaBoard = OuijaBoard.new()
var busy: bool = false
## The field the board types into, and what the others hold while it does not.
var focus: String = "name"
var held: Dictionary = {"name": "", "pass": "", "invite": ""}


func opened() -> void:
	board.upper = true
	board.max_len = NAME_MAX
	board.entered.connect(_on_enter)
	# A themed name to start with, so ENTER at once will do.
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	board.text = GameNames.themed_account(rng)
	# The last name used, so a returning player only types the password.
	var cf := ConfigFile.new()
	if cf.load("user://login.cfg") == OK and ShellSettings.persist:
		board.text = String(cf.get_value("login", "name", "")).to_upper()


## What a field holds now (the focused one is on the board).
func value(f: String) -> String:
	return board.text if f == focus else String(held[f])


## Moves the board to another field: the name in capitals from the board's keys; the password and the code take
## any key, and the password is drawn as stars.
func focus_field(f: String) -> void:
	if f == focus or not FIELDS.has(f):
		return
	held[focus] = board.text
	focus = f
	board.text = String(held[f])
	board.upper = f == "name"
	board.mask = f == "pass"
	board.any_char = f != "name"
	board.max_len = NAME_MAX if f == "name" else (PASS_MAX if f == "pass" else CODE_MAX)


func paint() -> void:
	UiKit.backdrop(self, time)
	UiKit.title(self, Vector2(UiKit.W / 2.0, 36), "SIGN IN", 30)
	UiKit.text(self, Vector2(UiKit.W / 2.0, 80), "Your name and password. New here? Add the invite code you were given.", 14, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	for i in FIELDS.size():
		_field_box(FIELDS[i], Rect2(130 + i * 240, 104, 220, 44))
	board.paint(self, Rect2(130, 160, 700, 215))
	button("back", Rect2(20, UiKit.H - 56, 110, 36), "BACK")
	var ready: bool = value("name").length() >= NAME_MIN and not busy
	button("go", Rect2(UiKit.W - 150, UiKit.H - 56, 130, 36), "SIGN IN" if not busy else "...", ready, false, 16)
	if ready:
		UiKit.glow(self, Rect2(UiKit.W - 150, UiKit.H - 56, 130, 36), time)
	UiKit.text(self, Vector2(UiKit.W / 2.0, 388), "Name: %d to %d letters or digits. TAB or a click picks a field." % [NAME_MIN, NAME_MAX], 12, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.text(self, Vector2(UiKit.W / 2.0, 406), "Playing alone on this PC? Leave the password empty.", 12, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_CENTER)


## One field's box: its label, what it holds (stars for the password), gold when the board types into it.
func _field_box(f: String, r: Rect2) -> void:
	var on: bool = f == focus
	var hot: bool = hover_id == "field:" + f
	hit("field:" + f, r)
	draw_rect(r, Color(0.04, 0.034, 0.04, 0.96))
	draw_rect(r, UiKit.GOLD if on or hot else Color(UiKit.GOLD_DIM, 0.8), false, 2.0 if on else 1.0)
	UiKit.text(self, r.position + Vector2(8, 3), String(LABELS[f]), 10, UiKit.GOLD if on else UiKit.BONE_DIM)
	var v: String = value(f)
	if f == "pass" and not v.is_empty():
		# The password as small gold squares, one a character (at most MASK_SHOWN): never its letters.
		for i in mini(v.length(), OuijaBoard.MASK_SHOWN):
			draw_rect(Rect2(r.position + Vector2(10 + i * 12, 24), Vector2(7, 7)), UiKit.BONE)
		return
	var s: String = v
	if s.is_empty():
		s = "(only for a new account)" if f == "invite" else ("(empty: play alone)" if f == "pass" else "")
		UiKit.text(self, r.position + Vector2(8, 18), s, 12, Color(UiKit.BONE_DIM, 0.6))
	else:
		while s.length() > 1 and UiKit.text_width(s, 16) > r.size.x - 16.0:
			s = s.right(s.length() - 1)
		UiKit.text(self, r.position + Vector2(8, 16), s, 16, UiKit.BONE)


func on_press(id: String) -> void:
	if id.begins_with("field:"):
		focus_field(id.trim_prefix("field:"))
		return
	if board.press(id):
		return
	match id:
		"back":
			shell.show_base(TitleScreen.new(), "title")
		"go":
			_submit()


func on_key(e: InputEventKey) -> bool:
	if e.keycode == KEY_ESCAPE:
		shell.show_base(TitleScreen.new(), "title")
		return true
	if e.keycode == KEY_TAB:
		var i: int = FIELDS.find(focus)
		focus_field(FIELDS[(i + (FIELDS.size() - 1 if e.shift_pressed else 1)) % FIELDS.size()])
		return true
	return board.key(e)


func _on_enter(_text: String) -> void:
	_submit()


func _submit() -> void:
	if busy:
		return
	var name: String = value("name").strip_edges()
	if name.length() < NAME_MIN:
		say("A NAME IS AT LEAST %d LETTERS" % NAME_MIN, true)
		return
	busy = true
	var err: String = await shell.login(name, value("pass"), value("invite").strip_edges())
	if err.is_empty():
		if ShellSettings.persist:
			# The name only: a password is never written anywhere.
			var cf := ConfigFile.new()
			cf.set_value("login", "name", name)
			cf.save("user://login.cfg")
		return
	busy = false
	say(err, true)
