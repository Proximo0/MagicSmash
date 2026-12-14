class_name SettingsPanel
extends PanelBase
## Settings, one panel everywhere (the title, the hero list, the town and the field): four tabs, GAME (the field's
## feel: damage numbers, weather, the stains the dead leave, screen shake, the hit pause, the field's zoom), SOUND (the four volumes), KEYS (click one, press
## the new key; the arrows always walk too) and DISPLAY (the window's size or fullscreen, v-sync). Kept in
## user://settings.cfg (ShellSettings). The same row of buttons stands under every tab: RESUME, LEAVE TOWN, LOG OUT,
## FLEE and QUIT GAME; the ones that mean nothing where she stands are grey (FLEE outside a field, LEAVE TOWN and LOG
## OUT inside one) and a line says why. In the field the field client hosts it (`field` is set, there may be no
## shell) on a layer at half size, so it is the town's panel pixel for pixel.
## FLEE is dying where she stands (rules 7): all she carries stays at her gravestone there, as at a fall (the gate and
## a waystone keep it all). So is QUIT GAME in a field: a lost connection is a flee. Each says what it costs in red
## over the buttons while the pointer or the keys are on it, and asks twice: the first press arms it (its button says
## PRESS AGAIN), the second does it; moving off it or pressing anything else takes the question back.

const COLS: int = 2
## Ten rows a column (19 keys and RESET KEYS).
const ROW_H: float = 26.0
## Screen shake's strengths and their buttons.
const SHAKES: Array[float] = [0.0, 0.5, 1.0]
const SHAKE_NAMES: Array[String] = ["NO SHAKE", "LOW", "FULL"]
## The GAME tab's rows stand this far apart (six rows above the leave buttons).
const ROW_GAME: float = 52.0
const TABS: Array[String] = ["GAME", "SOUND", "KEYS", "DISPLAY"]
## How wide FLEE's and QUIT GAME's buttons are: their longest words must fit (tests/field_test.gd).
const FLEE_W: float = 190.0
const QUIT_W: float = 130.0
enum { TAB_GAME, TAB_SOUND, TAB_KEYS, TAB_DISPLAY }
## The tab last looked at: the panel opens on it again, in town or in the field.
static var last_tab: int = TAB_GAME

var tab: int = TAB_GAME
var awaiting: String = ""
## The field client that opened it (RealmClient), or null in the shell's screens.
var field: Node = null
## Gravestones are raised where she is (a field; the field client keeps it: `RealmLink.world().graves_here`). A vault
## and the duel yard raise none: fleeing there loses what the run brought and her bag is not touched.
var stones: bool = true
## The button that asks twice and was pressed once ("flee", or "quit" in a field; "" none): its next press acts.
var armed: String = ""
## Where each volume bar was drawn this frame, for clicks.
var _level_bars: Dictionary = {}


func opened() -> void:
	title = "SETTINGS"
	frame_rect = Rect2(110, 8, 740, 524)
	tab = clampi(last_tab, 0, TABS.size() - 1)


## Where the panel stands: "field", "town", "heroes" (the hero list) or "title" (before the login).
func where() -> String:
	if field != null:
		return "field"
	if shell != null and shell.base is TownScreen:
		return "town"
	if shell != null and shell.base is HeroListScreen:
		return "heroes"
	return "title"


## Can this bottom button be used where she stands? The others are drawn grey.
func applies(id: String) -> bool:
	var at: String = where()
	match id:
		"heroes":
			return at == "town"
		"logout":
			return at == "town" or at == "heroes"
		"flee":
			return at == "field"
	return true


## Why the grey buttons are grey here, in a line.
func grey_line() -> String:
	match where():
		"field":
			return "THE FIELD DOES NOT WAIT FOR YOU.   LEAVE TOWN AND LOG OUT ARE FOR THE TOWN: WALK OUT BY THE GATE FIRST."
		"town":
			return "FLEE IS FOR THE FIELD: THERE IS NOTHING TO FLEE FROM IN TOWN."
		"heroes":
			return "LEAVE TOWN AND FLEE ARE FOR A HERO WHO IS OUT IN THE WORLD."
	return "LEAVE TOWN, LOG OUT AND FLEE ARE FOR A HERO WHO IS OUT IN THE WORLD."


## Does this bottom button ask twice where she stands? FLEE, and QUIT GAME in a field (quitting there is fleeing).
func asks_twice(id: String) -> bool:
	return applies(id) and (id == "flee" or (id == "quit" and where() == "field"))


## FLEE's button: what fleeing costs where she stands, in a few words.
func flee_label() -> String:
	return "FLEE: DIE HERE, DROP ALL" if stones else "FLEE: LOSE THIS RUN'S HAUL"


## What a button that asks twice costs where she stands (rules 7), in full: the lines drawn in red over the buttons
## while it is picked or armed.
func cost_of(id: String) -> PackedStringArray:
	if not asks_twice(id):
		return PackedStringArray()
	var quitting: bool = id == "quit"
	if not stones:
		return PackedStringArray(["QUITTING HERE IS FLEEING: NOTHING IS BANKED, WHAT THIS RUN BROUGHT IS LOST.   YOUR BAG IS NOT TOUCHED." if quitting
			else "NOTHING IS BANKED WHEN YOU FLEE: WHAT THIS RUN BROUGHT IS LOST.   YOUR BAG IS NOT TOUCHED."])
	return PackedStringArray(["QUITTING HERE IS FLEEING: YOU DIE WHERE YOU STAND, AND ALL YOU CARRY STAYS AT YOUR GRAVESTONE." if quitting
		else "FLEEING IS DYING WHERE YOU STAND: ALL YOU CARRY STAYS AT YOUR GRAVESTONE HERE.",
		"TAKE IT BACK WITHIN %d MINUTES, OR IT IS GONE.   THE GATE AND A WAYSTONE KEEP IT ALL." % roundi(FieldGrave.STANDS_S / 60.0)])


## The lines over the buttons now: what the armed button costs, else the one the pointer or the keys are on; none
## when that one costs nothing (the grey line stands there then).
func cost_lines() -> PackedStringArray:
	return cost_of(armed if not armed.is_empty() else hover_id)


## Picks a button as the keys would (the field client's --fake=menu: a screenshot of what FLEE costs).
func pick(id: String) -> void:
	hover_id = id
	nav_focus = true


func paint_body(inner: Rect2) -> void:
	var x: float = inner.position.x
	var y: float = inner.position.y - 8
	var marks: Array[Texture2D] = [UiArt.glyph("game"), UiArt.glyph("sound"), UiArt.glyph("keys"), UiArt.glyph("display")]
	tabs(TABS, tab, Vector2(x, y), 120.0, marks)
	draw_line(Vector2(x, y + 34), Vector2(inner.end.x, y + 34), Color(UiKit.GOLD_DIM, 0.5), 1.0)
	var body := Rect2(x, y + 48, inner.size.x, inner.size.y - 48 - 62)
	match tab:
		TAB_GAME:
			_paint_game(body)
		TAB_SOUND:
			_paint_sound(body)
		TAB_KEYS:
			_paint_keys(body)
		TAB_DISPLAY:
			_paint_display(body)
	# Leaving: the same five buttons everywhere, grey where they mean nothing. Over them a line says why, or, in
	# red, what the picked button costs (its last line where the grey line stands, the others above it).
	var by: float = inner.end.y - 40
	var cost: PackedStringArray = cost_lines()
	if cost.is_empty():
		UiKit.text(self, Vector2(x, by - 20), grey_line(), 11, UiKit.BONE_DIM)
	for i in cost.size():
		UiKit.text(self, Vector2(x, by - 20 - (cost.size() - 1 - i) * UiKit.line_height(11)), cost[i], 11, UiKit.BAD)
	button("resume", Rect2(x, by, 120, 34), "RESUME", true, false, 14)
	button("heroes", Rect2(x + 128, by, 130, 34), "LEAVE TOWN", applies("heroes"), false, 14)
	button("logout", Rect2(x + 266, by, 110, 34), "LOG OUT", applies("logout"), false, 14)
	button("flee", Rect2(x + 384, by, FLEE_W, 34), "PRESS AGAIN TO FLEE" if armed == "flee" else flee_label(), applies("flee"), armed == "flee", 12)
	button("quit", Rect2(inner.end.x - QUIT_W, by, QUIT_W, 34), "PRESS AGAIN: QUIT" if armed == "quit" else "QUIT GAME", true, armed == "quit", 14)


func _head(at: Vector2, s: String, note: String = "") -> void:
	UiKit.text(self, at, s, 14, UiKit.GOLD)
	if not note.is_empty():
		# Under the row's control, so a long note never runs beneath it.
		UiKit.text(self, at + Vector2(0, 30), note, 11, UiKit.BONE_DIM)


## GAME: how the field feels and how far the camera stands.
func _paint_game(b: Rect2) -> void:
	var x: float = b.position.x
	var y: float = b.position.y
	_head(Vector2(x, y), "DAMAGE NUMBERS", "The number over a monster you strike.")
	button("numbers", Rect2(x + 300, y, 110, 28), "ON" if ShellSettings.numbers else "OFF", true, ShellSettings.numbers, 12)
	y += ROW_GAME
	_head(Vector2(x, y), "WEATHER", "Mist, motes and the dark at the screen's edge. Off for a weak graphics chip.")
	button("weather", Rect2(x + 300, y, 110, 28), "ON" if ShellSettings.weather else "OFF", true, ShellSettings.weather, 12)
	y += ROW_GAME
	_head(Vector2(x, y), "STAINS", "What the dead leave on the field's floor: blood, ichor, ash. They dry and fade.")
	button("stains", Rect2(x + 300, y, 110, 28), "ON" if ShellSettings.stains else "OFF", true, ShellSettings.stains, 12)
	y += ROW_GAME
	_head(Vector2(x, y), "SCREEN SHAKE", "How hard a heavy blow shakes the screen.")
	for i in SHAKES.size():
		button("shake:%d" % i, Rect2(x + 300 + i * 116.0, y, 110, 28), SHAKE_NAMES[i], true, is_equal_approx(ShellSettings.shake, SHAKES[i]), 12)
	y += ROW_GAME
	_head(Vector2(x, y), "HIT PAUSE", "The field holds still for a blink on a big blow or kill.")
	button("hit_stop", Rect2(x + 300, y, 110, 28), "ON" if ShellSettings.hit_stop else "OFF", true, ShellSettings.hit_stop, 12)
	y += ROW_GAME
	_head(Vector2(x, y), "FIELD ZOOM", "How far the camera stands. In the field: the mouse wheel, + and -, or 1 2 3.")
	for i in ShellSettings.ZOOMS.size():
		button("zoom:%d" % i, Rect2(x + 300 + i * 68.0, y, 62, 28), ShellSettings.ZOOM_NAMES[i], true, ShellSettings.zoom == ShellSettings.ZOOMS[i], 12)


## SOUND: the master volume, then the music, the effects and the ambience under it (each at 0 is silent).
func _paint_sound(b: Rect2) -> void:
	var x: float = b.position.x
	_level_bars.clear()
	for i in ShellSettings.LEVELS.size():
		var lid: String = ShellSettings.LEVELS[i][0]
		var ly: float = b.position.y + i * 62.0
		_head(Vector2(x, ly), String(ShellSettings.LEVELS[i][1]), String(ShellSettings.LEVELS[i][2]))
		var bar := Rect2(x + 300, ly + 2, 220, 20)
		_level_bars[lid] = bar
		hit("lvl:" + lid, bar)
		UiKit.bar(self, bar, ShellSettings.level(lid), UiKit.GOLD_DIM)
		UiKit.text(self, Vector2(bar.end.x + 10, ly + 2), "%d%%" % roundi(ShellSettings.level(lid) * 100.0), 13, UiKit.BONE)
		button("step:%s:-1" % lid, Rect2(bar.end.x + 56, ly - 1, 28, 26), "-", true, false, 13)
		button("step:%s:1" % lid, Rect2(bar.end.x + 90, ly - 1, 28, 26), "+", true, false, 13)


func _paint_keys(b: Rect2) -> void:
	var x: float = b.position.x
	var y: float = b.position.y - 4
	var per_col: int = int(ceil(float(ShellSettings.ACTIONS.size()) / COLS))
	for i in ShellSettings.ACTIONS.size():
		var a: Array = ShellSettings.ACTIONS[i]
		var col: int = i / per_col
		var row: int = i % per_col
		var r := Rect2(x + col * 360.0, y + row * ROW_H, 350, ROW_H - 4)
		var id: String = "key:" + String(a[0])
		hit(id, r)
		draw_rect(r, Color(0.1, 0.06, 0.06) if awaiting == a[0] else (Color(0.09, 0.08, 0.09) if hover_id == id else Color(0.06, 0.05, 0.06)))
		draw_rect(r, UiKit.GOLD if awaiting == a[0] else Color(UiKit.GOLD_DIM, 0.35), false, 1.0)
		UiKit.text(self, r.position + Vector2(8, 4), String(a[1]), 12, UiKit.BONE)
		var lab: String = "PRESS A KEY" if awaiting == a[0] else ShellSettings.key_label(ShellSettings.key(String(a[0])))
		UiKit.text(self, Vector2(r.end.x - 8, r.position.y + 4), lab, 12, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	# RESET KEYS in the right column's empty last row.
	button("keys_reset", Rect2(x + 360.0, y + (per_col - 1) * ROW_H, 350, ROW_H - 4), "RESET KEYS", true, false, 11)
	UiKit.text(self, Vector2(x, y + per_col * ROW_H + 4), "CLICK A ROW, THEN PRESS ITS NEW KEY (ESC KEEPS THE OLD ONE). THE ARROW KEYS ALWAYS WALK TOO.", 11, UiKit.BONE_DIM)


func _paint_display(b: Rect2) -> void:
	var x: float = b.position.x
	var y: float = b.position.y
	_head(Vector2(x, y), "WINDOW", "")
	UiKit.text(self, Vector2(x, y + 64), "The window's size (grey while the game fills the screen). F11 changes to the whole screen and back.", 11, UiKit.BONE_DIM)
	for i in ShellSettings.WINDOW_SIZES.size():
		var sz: Vector2i = ShellSettings.WINDOW_SIZES[i]
		# A size means nothing while the game fills the screen: grey until FULLSCREEN is off.
		button("win:%d" % i, Rect2(x + i * 116.0, y + 28, 108, 28), "%dx%d" % [sz.x, sz.y], not ShellSettings.fullscreen, ShellSettings.window_index == i and not ShellSettings.fullscreen, 12)
	y += 96
	_head(Vector2(x, y), "FULLSCREEN", "The whole screen, no window.")
	button("full", Rect2(x + 300, y, 110, 28), "ON" if ShellSettings.fullscreen else "OFF", true, ShellSettings.fullscreen, 12)
	y += 62
	_head(Vector2(x, y), "V-SYNC", "The picture waits for the screen: no tearing, less heat. Off lets the frame rate run free.")
	button("vsync", Rect2(x + 300, y, 110, 28), "ON" if ShellSettings.vsync else "OFF", true, ShellSettings.vsync, 12)


func press_body(id: String) -> void:
	# A button that asks twice is armed by its first press; a press on anything else takes the question back.
	var again: bool = armed == id
	armed = ""
	if asks_twice(id) and not again:
		armed = id
		return
	if id.begins_with("tab:"):
		tab = clampi(int(id.trim_prefix("tab:")), 0, TABS.size() - 1)
		last_tab = tab
		awaiting = ""
	elif id.begins_with("key:"):
		awaiting = id.trim_prefix("key:")
	elif id == "keys_reset":
		ShellSettings.reset_keys()
		ShellSettings.save_file()
	elif id.begins_with("lvl:"):
		var bar: Rect2 = _level_bars.get(id.trim_prefix("lvl:"), Rect2(0, 0, 1, 1))
		ShellSettings.set_level(id.trim_prefix("lvl:"), snappedf(clampf((mouse_pos.x - bar.position.x) / bar.size.x, 0.0, 1.0), 0.05))
		_apply()
	elif id.begins_with("step:"):
		var parts: PackedStringArray = id.split(":")
		ShellSettings.set_level(parts[1], snappedf(ShellSettings.level(parts[1]) + 0.1 * int(parts[2]), 0.05))
		_apply()
	elif id.begins_with("win:"):
		ShellSettings.window_index = int(id.trim_prefix("win:"))
		_apply()
	elif id == "numbers":
		ShellSettings.numbers = not ShellSettings.numbers
		ShellSettings.save_file()
	elif id == "hit_stop":
		ShellSettings.hit_stop = not ShellSettings.hit_stop
		ShellSettings.save_file()
	elif id.begins_with("shake:"):
		ShellSettings.shake = SHAKES[clampi(int(id.trim_prefix("shake:")), 0, SHAKES.size() - 1)]
		ShellSettings.save_file()
	elif id == "weather":
		ShellSettings.weather = not ShellSettings.weather
		ShellSettings.save_file()
	elif id == "stains":
		ShellSettings.stains = not ShellSettings.stains
		ShellSettings.save_file()
	elif id == "vsync":
		ShellSettings.vsync = not ShellSettings.vsync
		_apply()
	elif id == "full":
		ShellSettings.fullscreen = not ShellSettings.fullscreen
		_apply()
	elif id.begins_with("zoom:"):
		ShellSettings.zoom = ShellSettings.ZOOMS[clampi(int(id.trim_prefix("zoom:")), 0, ShellSettings.ZOOMS.size() - 1)]
		ShellSettings.save_file()
		if field != null:
			field.call("set_zoom", ShellSettings.zoom)
	elif id == "resume":
		close()
	elif not applies(id):
		# A grey button (a test or a key reached it): nothing.
		return
	elif id == "heroes":
		close()
		shell.leave_town()
	elif id == "logout":
		close()
		shell.logout()
	elif id == "flee":
		var f: Node = field
		close()
		f.call("flee")
	elif id == "quit":
		get_tree().quit()


func _apply() -> void:
	ShellSettings.apply(get_window())
	ShellSettings.save_file()


## The pointer or the keys moved: off the armed button, its question is taken back.
func on_hover(id: String, pos: Vector2) -> void:
	super(id, pos)
	if id != armed:
		armed = ""


func on_key(e: InputEventKey) -> bool:
	if not awaiting.is_empty():
		if e.keycode != KEY_ESCAPE:
			ShellSettings.rebind(awaiting, e.physical_keycode)
			ShellSettings.save_file()
		awaiting = ""
		return true
	return super(e)
