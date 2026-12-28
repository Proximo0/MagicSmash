class_name HeroBuilderScreen
extends UiScreen
## The hero builder: a race on the left, a class on the right, the hero between them in her look, her name on the
## ouija board. Her look is what tells her from every other hero of her race and class (there are no marks): her
## hair and its colour, her skin, her face, her class's headgear worn or off, a cloak and its colour, and the two
## colours of her clothes (HeroLooks; the gateway keeps it only as the core packs it). RANDOM rolls one.
## The gateway makes classes 1 to the last (KNIGHT to HALBERDIER) at creation.

const NAME_MIN: int = 3
const NAME_MAX: int = 16
## The look's rows, top to bottom: [the choice (HeroLooks.HAIR ..), its label].
const ROWS: Array = [
	[HeroLooks.HAIR, "HAIR"], [HeroLooks.HAIR_COLOUR, "HAIR COLOUR"], [HeroLooks.SKIN, "SKIN"], [HeroLooks.FACE, "FACE"],
	[HeroLooks.BARE_HEAD, "HEADGEAR"], [HeroLooks.CLOAK, "CLOAK"], [HeroLooks.CLOAK_COLOUR, "CLOAK COLOUR"],
	[HeroLooks.FIRST, "CLOTH"], [HeroLooks.SECOND, "TRIM"]]
const ROW_X: float = 452.0
const ROW_W: float = 246.0
const ROW_Y: float = 62.0
const ROW_STEP: float = 21.0
## A colour's swatch in its row: right of the longest label.
const SWATCH_X: float = 128.0
## The race and class buttons: the first one's top, a button's height and the step to the next.
const PICK_Y: float = 62.0
const PICK_H: float = 30.0
const PICK_STEP: float = 35.0

var board: OuijaBoard = OuijaBoard.new()
var race: int = 0
var cls: int = 1
## Her look's nine choices (RealmLooks.fields order), and which of them she set herself: the others follow her race
## and class as she changes those.
var look: PackedInt32Array = PackedInt32Array()
var touched: Dictionary = {}
var busy: bool = false
## The name on the board is the generated one until she types: her first letter replaces it.
var _fresh: bool = false
var _rng := RandomNumberGenerator.new()


func opened() -> void:
	board.upper = true
	board.max_len = NAME_MAX
	# A themed name already spelled, a knight already chosen: BEGIN (or ENTER) makes a hero at once.
	_rng.randomize()
	board.text = GameNames.themed_name(_rng)
	_fresh = true
	look = RealmLooks.fields(race, cls, 0)
	board.entered.connect(func(_t: String) -> void: create())


## Her look as the gateway takes it.
func look_value() -> int:
	return RealmLooks.pack(look)


## How many values a choice has.
func choices(which: int) -> int:
	var n: PackedInt32Array = RealmLooks.counts()
	match which:
		HeroLooks.HAIR:
			return n[0]
		HeroLooks.HAIR_COLOUR:
			return n[1]
		HeroLooks.SKIN:
			return n[2]
		HeroLooks.FACE:
			return n[3]
		HeroLooks.BARE_HEAD:
			return 2
		HeroLooks.CLOAK:
			return n[4]
	return n[5]


## A choice means something for her now: headgear only when her class wears some, a cloak's colour only with a
## cloak, hair and its colour only when she shows it.
func applies(which: int) -> bool:
	var gear: bool = HeroLooks.has_gear(cls, race)
	var hides: int = int(RealmLooks.layout()[12 + cls]) if gear and look[HeroLooks.BARE_HEAD] == 0 else 0
	match which:
		HeroLooks.BARE_HEAD:
			return gear
		HeroLooks.CLOAK_COLOUR:
			return look[HeroLooks.CLOAK] > 0
		HeroLooks.HAIR:
			return hides & 1 == 0
		HeroLooks.HAIR_COLOUR:
			return (hides & 1 == 0 and look[HeroLooks.HAIR] > 0) or (hides & 2 == 0 and look[HeroLooks.FACE] in [1, 2, 3])
		HeroLooks.FACE:
			return hides & 2 == 0
	return true


## The choices she has not set herself take her race and class's own (after she changes either).
func _follow() -> void:
	var own: PackedInt32Array = RealmLooks.fields(race, cls, 0)
	for i in look.size():
		if not touched.has(i):
			look[i] = own[i]


## A look by the dice: every choice hers from then on.
func roll() -> void:
	look = RealmLooks.fields(race, cls, RealmLooks.varied(race, cls, _rng.randi()))
	for i in look.size():
		touched[i] = true


func paint() -> void:
	UiKit.backdrop(self, time)
	UiKit.title(self, Vector2(UiKit.W / 2.0, 14), "A NEW HERO", 26)
	var races: int = FieldArt.RACES.size()
	for r in races:
		var rr := Rect2(30, PICK_Y + r * PICK_STEP, 220, PICK_H)
		button("race:%d" % r, rr, GameNames.RACES[r], true, race == r, 16)
	UiKit.paragraph(self, Vector2(30, PICK_Y + races * PICK_STEP + 4), GameNames.RACE_NOTES[race], 220.0, 12, UiKit.BONE_DIM)
	# Every class but the novice's (class 0: what a hero is before her first skill).
	for c in range(1, FieldArt.CLASSES.size()):
		var cr := Rect2(710, PICK_Y + (c - 1) * PICK_STEP, 220, PICK_H)
		button("class:%d" % c, cr, GameNames.CLASSES[c], true, cls == c, 16, UiArt.glyph("class_" + GameNames.CLASSES[c].to_lower()))

	# The hero, on a plinth of rings.
	var c0 := Vector2(352, 128)
	draw_arc(c0 + Vector2(0, 50), 70.0, 0.0, TAU, 48, Color(UiKit.GOLD_DIM, 0.7), 1.0)
	draw_arc(c0 + Vector2(0, 50), 54.0, 0.0, TAU, 48, Color(UiKit.GOLD_DIM, 0.4), 1.0)
	# Her feet on the plinth's middle line, whatever her class and race.
	UiArt.draw_hero(self, cls, race, c0 + Vector2(0, -18), 136.0, look_value())
	UiKit.text(self, Vector2(c0.x, 204), "%s %s" % [GameNames.RACES[race], GameNames.CLASSES[cls]], 16, UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	button("roll", Rect2(c0.x - 52, 228, 104, 24), "RANDOM", true, false, 13)
	# Her look, a row a choice.
	for k in ROWS.size():
		var which: int = int(ROWS[k][0])
		var y: float = ROW_Y + k * ROW_STEP
		var on: bool = applies(which)
		button("look:%d:-1" % which, Rect2(ROW_X, y, 22, 19), "<", on, false, 13)
		button("look:%d:1" % which, Rect2(ROW_X + ROW_W - 22, y, 22, 19), ">", on, false, 13)
		var names: Array[String] = HeroLooks.names(which, race)
		var v: int = look[which]
		var value: String = names[v] if v < names.size() else str(v)
		if not on:
			value = "NONE" if which == HeroLooks.BARE_HEAD or which == HeroLooks.CLOAK_COLOUR else "HIDDEN"
		UiKit.text(self, Vector2(ROW_X + 30, y + 3), String(ROWS[k][1]), 12, UiKit.BONE_DIM if on else Color(UiKit.BONE_DIM, 0.5))
		UiKit.text(self, Vector2(ROW_X + ROW_W - 30, y + 3), value, 12, UiKit.BONE if on else Color(UiKit.BONE_DIM, 0.5), HORIZONTAL_ALIGNMENT_RIGHT)
		if on and which in [HeroLooks.HAIR_COLOUR, HeroLooks.SKIN, HeroLooks.CLOAK_COLOUR, HeroLooks.FIRST, HeroLooks.SECOND]:
			# The colour itself, between the label and its name.
			var sw := Rect2(ROW_X + SWATCH_X, y + 4, 12, 12)
			draw_rect(sw, HeroLooks.swatch(which, race, v))
			draw_rect(sw, Color(0, 0, 0, 0.7), false, 1.0)
	# Its skills open at level 10, a NOVICE's before (28 Dec: she chose a knight and fought with a dirk, unwarned).
	UiKit.text(self, Vector2(UiKit.W / 2.0, 272), "%s  ·  %s  ·  %s.  Its skills open at level %d." % [GameNames.CLASS_WEAPONS[cls], GameNames.CLASS_ROLES[cls].to_upper(), GameNames.CLASS_NOTES[cls], GameNames.SKILL1_LEVEL], 12, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	board.paint(self, Rect2(130, 296, 700, 215))
	button("back", Rect2(20, UiKit.H - 52, 100, 34), "BACK")
	var ok: bool = _name_ok() and not busy
	button("create", Rect2(UiKit.W - 120, UiKit.H - 52, 110, 34), "BEGIN" if not busy else "...", ok, false, 16)
	if ok:
		UiKit.glow(self, Rect2(UiKit.W - 120, UiKit.H - 52, 110, 34), time)


func _name_ok() -> bool:
	var s: String = board.text
	if s.length() < NAME_MIN or s.length() > NAME_MAX:
		return false
	var first: String = s[0]
	return first.to_upper() != first.to_lower()


func on_press(id: String) -> void:
	if _fresh and id.begins_with("ouija:") and id != "ouija:yes" and id != "ouija:no":
		board.text = ""
	if id.begins_with("ouija:") and id != "ouija:yes":
		_fresh = false
	if board.press(id):
		return
	if id.begins_with("race:"):
		race = int(id.trim_prefix("race:"))
		_follow()
	elif id.begins_with("class:"):
		cls = int(id.trim_prefix("class:"))
		_follow()
	elif id.begins_with("look:"):
		var bits: PackedStringArray = id.split(":")
		var which: int = int(bits[1])
		look[which] = posmod(look[which] + int(bits[2]), choices(which))
		touched[which] = true
	elif id == "roll":
		roll()
	elif id == "back":
		shell.show_base(HeroListScreen.new(), "hero_list")
	elif id == "create":
		create()


func on_key(e: InputEventKey) -> bool:
	if e.keycode == KEY_ESCAPE:
		shell.show_base(HeroListScreen.new(), "hero_list")
		return true
	var enter: bool = e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER
	if _fresh and not enter and e.unicode > 31 and e.unicode < 127:
		var up: String = char(e.unicode).to_upper()
		if OuijaBoard.ROW1.contains(up) or OuijaBoard.ROW2.contains(up) or OuijaBoard.ROW3.contains(up):
			board.text = ""
	if not enter:
		_fresh = false
	return board.key(e)


func create() -> void:
	if busy:
		return
	if not _name_ok():
		say("A NAME IS 3 TO 16 LETTERS, DIGITS, ' AND -, FIRST A LETTER", true)
		return
	busy = true
	var err: String = await shell.create_hero(board.text, race, cls, look_value())
	if not err.is_empty():
		busy = false
		say(err, true)
		return
	# Her first hero goes straight into the town: the hero list has nothing to choose between yet (ESC from the
	# town's menu, or HEROES, brings it up).
	if shell.heroes.size() == 1:
		var town_err: String = await shell.enter_town()
		if town_err.is_empty():
			return
		shell.show_base(HeroListScreen.new(), "hero_list")
		shell.base.say(town_err, true)
		return
	shell.show_base(HeroListScreen.new(), "hero_list")
