class_name FieldAir
extends ColorRect
## The field's air over the world and under the HUD (field_air.gdshader): each field's own mist and motes, the
## tide's red, the Blood Moon's crimson sky and blood-red motes, rain and lightning where the field has them, a
## soft vignette. One full-screen quad: no cost per monster. Off with the WEATHER setting.

## Each field's air (0 THE FOOL'S ROAD .. 5 THE WORLD'S EDGE): mist colour, mist amount, mist size (world px), mote
## colour, motes (share of 24 px cells holding one), drift (world px a second; +y falls), twinkle (0..1).
const FIELDS: Array = [
	[Color(0.72, 0.64, 0.52, 0.5), 0.35, 180.0, Color(0.85, 0.78, 0.62, 0.55), 0.05, Vector2(14, 2), 0.0],
	[Color(0.5, 0.58, 0.68, 0.6), 0.45, 150.0, Color(0.92, 1.0, 0.4, 1.0), 0.1, Vector2(3, -2), 1.0],
	[Color(0.5, 0.62, 0.5, 0.7), 0.8, 130.0, Color(0.72, 0.9, 0.62, 0.7), 0.06, Vector2(2, -7), 0.5],
	[Color(0.86, 0.9, 0.96, 0.55), 0.45, 200.0, Color(0.95, 0.97, 1.0, 0.9), 0.28, Vector2(9, 24), 0.0],
	[Color(0.5, 0.36, 0.66, 0.55), 0.5, 140.0, Color(0.8, 0.55, 1.0, 0.9), 0.05, Vector2(1, -10), 0.8],
	[Color(0.2, 0.15, 0.14, 0.75), 0.7, 170.0, Color(0.86, 0.82, 0.78, 0.85), 0.26, Vector2(16, 11), 0.0],
]

## Each field's weather (28 Dec 2026): rain (share of the screen's columns streaked), then lightning: the shortest and
## longest wait between flashes (s, 0 none) and the flash's colour (THE WORLD'S EDGE's is a dry red).
const WEATHER: Array = [
	[0.0, 0.0, 0.0, Color(0.82, 0.88, 1.0)],
	[0.28, 22.0, 55.0, Color(0.82, 0.88, 1.0)],
	[0.42, 35.0, 80.0, Color(0.8, 0.92, 0.86)],
	[0.0, 0.0, 0.0, Color(0.82, 0.88, 1.0)],
	[0.0, 0.0, 0.0, Color(0.82, 0.88, 1.0)],
	[0.0, 26.0, 60.0, Color(1.0, 0.62, 0.5)],
]
## A flash: two quick strokes (s after it begins, strength), each fading over FLASH_FADE_S; its thunder comes this
## many s later (light is faster than sound), between the two.
const FLASH_STROKES: Array = [[0.0, 1.0], [0.16, 0.65]]
const FLASH_FADE_S: float = 0.14
const THUNDER_AFTER_S: Vector2 = Vector2(0.5, 2.0)

var field: int = -1
## Seconds until the next flash, since the last began (-1: none yet), when its thunder is due (-1 none).
var _flash_in: float = -1.0
var _flash_age: float = -1.0
var _thunder_in: float = -1.0
var _thunder_due: bool = false
var _rng := RandomNumberGenerator.new()
var _t: float = 0.0
var _tide: float = 0.0
var _moon: float = 0.0
var _mat := ShaderMaterial.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_mat.shader = load("res://field/field_air.gdshader")
	material = _mat
	set_field(0)


## A field's air, by its index (anything unknown is the road's).
func set_field(f: int) -> void:
	if f == field:
		return
	field = f
	var p: Array = FIELDS[f] if f >= 0 and f < FIELDS.size() else FIELDS[0]
	_mat.set_shader_parameter("mist_col", p[0])
	_mat.set_shader_parameter("mist", p[1])
	_mat.set_shader_parameter("mist_scale", p[2])
	_mat.set_shader_parameter("mote_col", p[3])
	_mat.set_shader_parameter("motes", p[4])
	_mat.set_shader_parameter("drift", p[5])
	_mat.set_shader_parameter("twinkle", p[6])
	var wx: Array = WEATHER[f] if f >= 0 and f < WEATHER.size() else WEATHER[0]
	_mat.set_shader_parameter("rain", wx[0])
	_mat.set_shader_parameter("flash_col", wx[3])
	_flash_in = _rng.randf_range(wx[1], wx[2]) * 0.5 if float(wx[2]) > 0.0 else -1.0
	_flash_age = -1.0


## Each frame: the world rectangle on screen, the time, whether the tide is up and whether the Blood Moon stands.
func step(delta: float, view: Rect2, tide: bool, moon: bool = false) -> void:
	_t = fmod(_t + delta, 3600.0)
	_mat.set_shader_parameter("view_pos", view.position)
	_mat.set_shader_parameter("view_size", view.size)
	_mat.set_shader_parameter("t", _t)
	_tide = move_toward(_tide, 1.0 if tide else 0.0, delta * 0.5)
	_mat.set_shader_parameter("tide", _tide)
	_moon = move_toward(_moon, 1.0 if moon else 0.0, delta * 0.4)
	_mat.set_shader_parameter("moon", _moon)
	_mat.set_shader_parameter("flash", _flash_step(delta))


## The lightning's strength this frame (0 most of the time), and the wait for the next.
func _flash_step(delta: float) -> float:
	if _thunder_in >= 0.0:
		_thunder_in -= delta
		if _thunder_in < 0.0:
			_thunder_due = true
	if _flash_in >= 0.0:
		_flash_in -= delta
		if _flash_in < 0.0:
			var wx: Array = WEATHER[clampi(field, 0, WEATHER.size() - 1)]
			_flash_in = _rng.randf_range(wx[1], wx[2])
			_flash_age = 0.0
			_thunder_in = _rng.randf_range(THUNDER_AFTER_S.x, THUNDER_AFTER_S.y)
	if _flash_age < 0.0:
		return 0.0
	_flash_age += delta
	var f: float = 0.0
	for s in FLASH_STROKES:
		var age: float = _flash_age - float(s[0])
		if age >= 0.0:
			f = maxf(f, float(s[1]) * exp(-age / FLASH_FADE_S))
	if _flash_age > 1.0:
		_flash_age = -1.0
	return f


## True once when a flash's thunder is due (the caller plays it).
func take_thunder() -> bool:
	var due: bool = _thunder_due
	_thunder_due = false
	return due


## Tests and screenshots: a flash now (its thunder after the usual wait).
func flash_now() -> void:
	_flash_age = 0.0
	_thunder_in = THUNDER_AFTER_S.x
