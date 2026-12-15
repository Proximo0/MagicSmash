class_name FieldAir
extends ColorRect
## The field's air over the world and under the HUD (field_air.gdshader): each field's own mist and motes, the
## tide's red, the Blood Moon's crimson sky and blood-red motes, a soft vignette. One full-screen quad: no cost per monster. Off with the WEATHER setting.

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

var field: int = -1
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
