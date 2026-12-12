class_name SettingsPanel
extends PanelBase
## Settings: the keys (click one, press the new key; the arrows always walk too), the volume, the music, the window
## (size or fullscreen, v-sync), the field's feel (damage numbers, weather, screen shake). Kept in user://settings.cfg (ShellSettings).
## In town it also holds LEAVE TOWN and QUIT.

const COLS: int = 2
## Ten rows a column (19 keys and RESET KEYS) in 260 px.
const ROW_H: float = 26.0
## Screen shake's strengths and their buttons.
const SHAKES: Array[float] = [0.0, 0.5, 1.0]
const SHAKE_NAMES: Array[String] = ["NO SHAKE", "LOW", "FULL"]

var awaiting: String = ""
## Where each volume bar was drawn this frame, for clicks.
var _level_bars: Dictionary = {}


func opened() -> void:
	title = "SETTINGS"
	frame_rect = Rect2(110, 8, 740, 524)


func paint_body(inner: Rect2) -> void:
	var x: float = inner.position.x
	var y: float = inner.position.y - 8
	UiKit.text(self, Vector2(x, y), "KEYS", 14, UiKit.GOLD)
	var per_col: int = int(ceil(float(ShellSettings.ACTIONS.size()) / COLS))
	for i in ShellSettings.ACTIONS.size():
		var a: Array = ShellSettings.ACTIONS[i]
		var col: int = i / per_col
		var row: int = i % per_col
		var r := Rect2(x + col * 350.0, y + 24 + row * ROW_H, 330, ROW_H - 4)
		var id: String = "key:" + String(a[0])
		hit(id, r)
		draw_rect(r, Color(0.1, 0.06, 0.06) if awaiting == a[0] else (Color(0.09, 0.08, 0.09) if hover_id == id else Color(0.06, 0.05, 0.06)))
		draw_rect(r, UiKit.GOLD if awaiting == a[0] else Color(UiKit.GOLD_DIM, 0.35), false, 1.0)
		UiKit.text(self, r.position + Vector2(8, 4), String(a[1]), 12, UiKit.BONE)
		var lab: String = "PRESS A KEY" if awaiting == a[0] else ShellSettings.key_label(ShellSettings.key(String(a[0])))
		UiKit.text(self, Vector2(r.end.x - 8, r.position.y + 4), lab, 12, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	# RESET KEYS in the right column's empty last row, so the volumes, window and feel rows fit above the buttons.
	button("keys_reset", Rect2(x + 350.0, y + 24 + (per_col - 1) * ROW_H, 330, ROW_H - 4), "RESET KEYS", true, false, 11)
	var ky: float = y + 24 + per_col * ROW_H - 26
	# The four volumes: the master one, then the music, the effects and the ambience under it (each at 0 is silent).
	var vy: float = ky + 34
	for i in ShellSettings.LEVELS.size():
		# Two to a row: the master volume and the music, then the effects and the ambience.
		var lid: String = ShellSettings.LEVELS[i][0]
		var lx: float = x + (i % 2) * 350.0
		var ly: float = vy + floorf(i / 2.0) * 26.0
		UiKit.text(self, Vector2(lx, ly), String(ShellSettings.LEVELS[i][1]), 14, UiKit.GOLD)
		var bar := Rect2(lx + 92, ly + 2, 136, 18)
		_level_bars[lid] = bar
		hit("lvl:" + lid, bar)
		UiKit.bar(self, bar, ShellSettings.level(lid), UiKit.GOLD_DIM)
		UiKit.text(self, Vector2(bar.end.x + 8, ly), "%d%%" % roundi(ShellSettings.level(lid) * 100.0), 13, UiKit.BONE)
		button("step:%s:-1" % lid, Rect2(bar.end.x + 50, ly - 2, 26, 24), "-", true, false, 13)
		button("step:%s:1" % lid, Rect2(bar.end.x + 80, ly - 2, 26, 24), "+", true, false, 13)
	var my: float = vy + 26.0
	# Window.
	var wy: float = my + 32
	UiKit.text(self, Vector2(x, wy), "WINDOW", 14, UiKit.GOLD)
	for i in ShellSettings.WINDOW_SIZES.size():
		var sz: Vector2i = ShellSettings.WINDOW_SIZES[i]
		button("win:%d" % i, Rect2(x + 110 + i * 116.0, wy - 4, 108, 28), "%dx%d" % [sz.x, sz.y], not ShellSettings.fullscreen, ShellSettings.window_index == i and not ShellSettings.fullscreen, 12)
	button("full", Rect2(x + 110 + 4 * 116.0, wy - 4, 130, 28), "FULLSCREEN", true, ShellSettings.fullscreen, 12)
	# Feel: damage numbers and screen shake.
	var fy: float = wy + 32
	UiKit.text(self, Vector2(x, fy), "FEEL", 14, UiKit.GOLD)
	button("numbers", Rect2(x + 110, fy - 4, 100, 28), "NUMBERS", true, ShellSettings.numbers, 12)
	button("weather", Rect2(x + 216, fy - 4, 100, 28), "WEATHER", true, ShellSettings.weather, 12)
	for i in SHAKES.size():
		button("shake:%d" % i, Rect2(x + 322 + i * 84.0, fy - 4, 80, 28), SHAKE_NAMES[i], true, is_equal_approx(ShellSettings.shake, SHAKES[i]), 12)
	# V-sync sits under FULLSCREEN.
	button("vsync", Rect2(x + 110 + 4 * 116.0, fy - 4, 130, 28), "V-SYNC", true, ShellSettings.vsync, 12)
	# Leaving.
	var by: float = inner.end.y - 40
	button("resume", Rect2(x, by, 150, 34), "RESUME", true, false, 14)
	if shell.base is TownScreen:
		button("heroes", Rect2(x + 170, by, 170, 34), "LEAVE TOWN", true, false, 14)
	if shell.base is TownScreen or shell.base is HeroListScreen:
		button("logout", Rect2(x + 360, by, 150, 34), "LOG OUT", true, false, 14)
	button("quit", Rect2(inner.end.x - 150, by, 150, 34), "QUIT GAME", true, false, 14)


func press_body(id: String) -> void:
	if id.begins_with("key:"):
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
	elif id.begins_with("shake:"):
		ShellSettings.shake = SHAKES[clampi(int(id.trim_prefix("shake:")), 0, SHAKES.size() - 1)]
		ShellSettings.save_file()
	elif id == "weather":
		ShellSettings.weather = not ShellSettings.weather
		ShellSettings.save_file()
	elif id == "vsync":
		ShellSettings.vsync = not ShellSettings.vsync
		_apply()
	elif id == "full":
		ShellSettings.fullscreen = not ShellSettings.fullscreen
		_apply()
	elif id == "resume":
		close()
	elif id == "heroes":
		close()
		shell.leave_town()
	elif id == "logout":
		close()
		shell.logout()
	elif id == "quit":
		get_tree().quit()


func _apply() -> void:
	ShellSettings.apply(get_window())
	ShellSettings.save_file()


func on_key(e: InputEventKey) -> bool:
	if not awaiting.is_empty():
		if e.keycode != KEY_ESCAPE:
			ShellSettings.rebind(awaiting, e.physical_keycode)
			ShellSettings.save_file()
		awaiting = ""
		return true
	return super(e)
