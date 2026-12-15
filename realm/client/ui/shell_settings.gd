class_name ShellSettings
extends RefCounted
## What the settings screen keeps (user://settings.cfg): the keys, the volume, the music's volume, the window. The field client and
## the town read keys through `key(action)`; `apply()` sets the volume and the window. A scripted run
## (`persist = false`) never writes the file.

const PATH: String = "user://settings.cfg"
## Action -> [label, default physical key]. The order is the settings screen's.
const ACTIONS: Array = [
	["up", "MOVE UP", KEY_W], ["down", "MOVE DOWN", KEY_S], ["left", "MOVE LEFT", KEY_A], ["right", "MOVE RIGHT", KEY_D],
	["skill1", "SKILL 1", KEY_SPACE], ["skill2", "SKILL 2", KEY_E], ["ult", "ULTIMATE", KEY_R], ["interact", "INTERACT", KEY_F],
	["mark", "BLOOD MARK RITE", KEY_G], ["ride", "MOUNT / DISMOUNT", KEY_X],
	["potion1", "POTION 1", KEY_4], ["potion2", "POTION 2", KEY_5], ["potion3", "POTION 3", KEY_6],
	["sheet", "HERO SHEET", KEY_H], ["bag", "BAG", KEY_I], ["map", "FIELD MAP", KEY_M]]
## The arrow keys always move as well, so a rebinding never leaves a player with no way to walk.
const ARROWS: Dictionary = {"up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT}
const WINDOW_SIZES: Array[Vector2i] = [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1440, 810), Vector2i(1920, 1080)]

static var keys: Dictionary = {}
static var volume: float = 0.8
## The soundtrack's own volume, under the master volume (audio/music.gd reads it every frame; 0 stops it).
static var music: float = 0.6
## The sound effects' own volume, and the ambience beds' (wind, water, the town's hearth), under the master volume.
static var effects: float = 1.0
static var ambience: float = 0.7
## The four sliders of the settings screen: id, label, what it is.
const LEVELS: Array = [["volume", "VOLUME", "Everything you hear."], ["music", "MUSIC", "The soundtrack, under the volume."],
	["effects", "EFFECTS", "Blows, skills, coin and the screens' clicks."], ["ambience", "AMBIENCE", "Wind, water and the town's hearth."]]
## The field's zooms (field px a canvas px: 1 is closest) and their names on the settings screen. The mouse wheel
## and + - step through them; 6 and 8 stand further out than the 1 2 3 keys ever went (4).
const ZOOMS: Array[int] = [1, 2, 3, 4, 6, 8]
const ZOOM_NAMES: Array[String] = ["1x", "2x", "3x", "4x", "6x", "8x"]
static var fullscreen: bool = false
static var window_index: int = 2
static var persist: bool = true
## Field feel: damage numbers over struck monsters, and screen shake's strength (0 off, 0.5 low, 1 full).
static var numbers: bool = true
static var shake: float = 1.0
## The hit-stop: the field holds still for a few frames on a big blow or kill (FieldFeel rations it in a horde).
static var hit_stop: bool = true
## The picture waits for the screen's refresh (no tearing, less heat on laptops). Off lets the frame rate run free.
static var vsync: bool = true
## The fields' mist, motes and vignette (FieldAir); off for weak graphics chips.
static var weather: bool = true
## The stains the dead leave on the field's floor (FieldSplats).
static var stains: bool = true
## The field's zoom, kept from one outing to the next (one of ZOOMS).
static var zoom: int = 1
static var loaded: bool = false


static func _defaults() -> void:
	keys = {}
	for a in ACTIONS:
		keys[String(a[0])] = int(a[2])


static func load_file() -> void:
	_defaults()
	loaded = true
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	for a in ACTIONS:
		var k: String = String(a[0])
		keys[k] = int(cf.get_value("keys", k, int(a[2])))
	volume = clampf(float(cf.get_value("audio", "volume", volume)), 0.0, 1.0)
	music = clampf(float(cf.get_value("audio", "music", music)), 0.0, 1.0)
	effects = clampf(float(cf.get_value("audio", "effects", effects)), 0.0, 1.0)
	ambience = clampf(float(cf.get_value("audio", "ambience", ambience)), 0.0, 1.0)
	fullscreen = bool(cf.get_value("window", "fullscreen", false))
	window_index = clampi(int(cf.get_value("window", "size", window_index)), 0, WINDOW_SIZES.size() - 1)
	numbers = bool(cf.get_value("feel", "numbers", true))
	shake = clampf(float(cf.get_value("feel", "shake", 1.0)), 0.0, 1.0)
	hit_stop = bool(cf.get_value("feel", "hit_stop", true))
	vsync = bool(cf.get_value("window", "vsync", true))
	weather = bool(cf.get_value("feel", "weather", true))
	stains = bool(cf.get_value("feel", "stains", true))
	zoom = nearest_zoom(int(cf.get_value("feel", "zoom", 1)))


static func save_file() -> void:
	if not persist:
		return
	var cf := ConfigFile.new()
	for k in keys:
		cf.set_value("keys", k, keys[k])
	cf.set_value("audio", "volume", volume)
	cf.set_value("audio", "music", music)
	cf.set_value("audio", "effects", effects)
	cf.set_value("audio", "ambience", ambience)
	cf.set_value("window", "fullscreen", fullscreen)
	cf.set_value("window", "size", window_index)
	cf.set_value("feel", "numbers", numbers)
	cf.set_value("feel", "shake", shake)
	cf.set_value("feel", "hit_stop", hit_stop)
	cf.set_value("window", "vsync", vsync)
	cf.set_value("feel", "weather", weather)
	cf.set_value("feel", "stains", stains)
	cf.set_value("feel", "zoom", zoom)
	cf.save(PATH)


## The zoom of ZOOMS nearest to `z` (a saved or asked value).
static func nearest_zoom(z: int) -> int:
	var best: int = ZOOMS[0]
	for v in ZOOMS:
		if absi(v - z) < absi(best - z):
			best = v
	return best


## The next zoom out (`dir` 1) or in (-1) from `z`, staying inside ZOOMS.
static func zoom_step(z: int, dir: int) -> int:
	var i: int = ZOOMS.find(nearest_zoom(z))
	return ZOOMS[clampi(i + dir, 0, ZOOMS.size() - 1)]


## The physical key of an action.
static func key(action: String) -> int:
	if not loaded:
		load_file()
	return int(keys.get(action, KEY_NONE))


## Is the action held now (the action's key, or the arrow for a move)?
static func held(action: String) -> bool:
	if Input.is_physical_key_pressed(key(action) as Key):
		return true
	return ARROWS.has(action) and Input.is_physical_key_pressed(int(ARROWS[action]) as Key)


static func matches(action: String, e: InputEventKey) -> bool:
	return e.physical_keycode == key(action) or (ARROWS.has(action) and e.physical_keycode == int(ARROWS[action]))


## Gives `action` a new key; a key another action had is swapped to this one's old key, so two never share.
static func rebind(action: String, code: int) -> void:
	if not loaded:
		load_file()
	var old: int = int(keys.get(action, KEY_NONE))
	for k in keys:
		if k != action and int(keys[k]) == code:
			keys[k] = old
	keys[action] = code


static func reset_keys() -> void:
	_defaults()


static func key_label(code: int) -> String:
	return OS.get_keycode_string(code as Key).to_upper()


static func apply(window: Window) -> void:
	var db: float = linear_to_db(maxf(volume, 0.0001))
	AudioServer.set_bus_volume_db(0, db)
	AudioServer.set_bus_mute(0, volume <= 0.001)
	if window == null:
		return
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	if fullscreen:
		window.mode = Window.MODE_FULLSCREEN
	else:
		window.mode = Window.MODE_WINDOWED
		var sz: Vector2i = WINDOW_SIZES[clampi(window_index, 0, WINDOW_SIZES.size() - 1)]
		if window.size != sz and DisplayServer.get_name() != "headless":
			window.size = sz


## A slider's value by its id (LEVELS).
static func level(id: String) -> float:
	match id:
		"music":
			return music
		"effects":
			return effects
		"ambience":
			return ambience
	return volume


static func set_level(id: String, v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	match id:
		"music":
			music = v
		"effects":
			effects = v
		"ambience":
			ambience = v
		_:
			volume = v
