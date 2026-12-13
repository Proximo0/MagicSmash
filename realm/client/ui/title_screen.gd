class_name TitleScreen
extends UiScreen
## The title: the first town at night, seen from across its river. The great hall's fire burns in the middle of the
## village, its sparks climb into the sky and its light lies on the water; the horde walks the far hills under the
## clouds. The scene is painted in layers (tools/town/title.py made them: res://ui/title/) that slide past each
## other as the view drifts, and lean a little after the mouse. ENTER (or the keys) goes to the login.
##
## Sheets, back to front: the sky (sky.gdshader), the scene (hills, horde, wood, village, flames, smoke), the river
## (the scene again, upside down, through water.gdshader), light that is added (halos, sparks, light on the water),
## then this screen's own drawing: the name and the buttons.

const DIR: String = "res://ui/title/"
## The view drifts DRIFT_PX either way over DRIFT_S seconds and leans LEAN_PX after the mouse.
const DRIFT_PX: float = 30.0
const DRIFT_S: float = 52.0
const LEAN_PX: float = 12.0
## How far each layer follows the view (1 = wholly; the sky hardly at all).
const FOLLOW: Dictionary = {"ridge": 0.14, "forest": 0.34, "back": 0.66, "front": 0.9}
## The river shows the far bank squeezed to this much of its height.
const MIRROR_K: float = 0.62
const FIRE_FPS: float = 13.0
## The horde on the far hills: how many walk them, and who.
const HORDE_N: int = 64
const HORDE: Array[String] = ["enemy_ash_legionary", "enemy_drowned", "enemy_bark_wight", "enemy_gravedigger", "enemy_hanged_man",
	"enemy_penitent", "enemy_scarecrow", "enemy_flagellant", "enemy_bloated_pilgrim", "enemy_goat_cultist", "enemy_pit_hound", "enemy_wood_wolf"]
const CROWS: int = 5
## Pairs of eyes in the wood behind the wall.
const EYES: int = 22
const MOON_AT: Vector2 = Vector2(776, 96)
const NAME_Y: float = 26.0

## The fires' flicker now (about 0.75 to 1), the view's place (canvas px off the middle).
var fire_k: float = 1.0
var view_x: float = 0.0

var _d: Dictionary = {}
var _tex: Dictionary = {}
var _sheets: Array[PaintLayer] = []
var _sky_mat: ShaderMaterial = null
var _water_mat: ShaderMaterial = null
var _puff_tex: Texture2D = null
var _glow_tex: Texture2D = null
var _lean: float = 0.0
var _horde: Array[Dictionary] = []
var _crow: Dictionary = {}


func opened() -> void:
	var f := FileAccess.open(DIR + "title.json", FileAccess.READ)
	if f != null:
		var v: Variant = JSON.parse_string(f.get_as_text())
		if v is Dictionary:
			_d = v
	if _d.is_empty():
		return
	for n: String in ["ridge", "forest", "back", "back_fire", "front", "front_fire", "fire"]:
		_tex[n] = load(DIR + n + ".png")
	_puff_tex = load("res://town/village_puff.png")
	_glow_tex = load("res://town/village_glow.png")
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load(DIR + "sky.gdshader")
	_sky_mat.set_shader_parameter("canvas", Vector2(UiKit.W, UiKit.H))
	_sky_mat.set_shader_parameter("moon_at", MOON_AT)
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load(DIR + "water.gdshader")
	_water_mat.set_shader_parameter("waterline", float(_d["waterline"]))
	_water_mat.set_shader_parameter("depth_px", UiKit.H - float(_d["waterline"]))
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_sheet(_paint_sky, _sky_mat)
	_sheet(_paint_scene, null)
	_sheet(_paint_water, _water_mat)
	_sheet(_paint_glow, add)
	_cast_horde()


## True when the painted scene is there (a build without it shows the plain dark backdrop).
func has_scene() -> bool:
	return _sheets.size() == 4


## How many of the horde walk the hills (the shell test asks).
func horde_count() -> int:
	return _horde.size()


func _sheet(painter: Callable, mat: Material) -> void:
	var l := PaintLayer.new()
	l.painter = painter
	l.material = mat
	l.show_behind_parent = true
	l.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(l)
	_sheets.append(l)


func _cast_horde() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6066
	var kinds: Array[Dictionary] = []
	for key in HORDE:
		var e: Dictionary = FieldArt.entry_for(key)
		if not e.is_empty() and int(e["anim"]) > 1:
			kinds.append(e)
	if not kinds.is_empty():
		for i in HORDE_N:
			# They come in knots, not evenly: a knot's place, then each one's own step out of it.
			var knot: float = float(rng.randi() % 11) / 11.0
			_horde.append({"e": kinds[rng.randi() % kinds.size()], "u": fposmod(knot + rng.randf_range(-0.05, 0.05), 1.0),
				"pace": rng.randf_range(4.0, 7.5), "tall": rng.randf_range(14.0, 21.0), "sink": rng.randf_range(1.0, 4.0), "phase": rng.randf() * 8.0})
	_crow = FieldArt.entry_for("enemy_carrion_crow")


func _process(delta: float) -> void:
	super(delta)
	if not has_scene():
		return
	var m: float = clampf((get_local_mouse_position().x / UiKit.W - 0.5) * 2.0, -1.0, 1.0)
	_lean = lerpf(_lean, m * LEAN_PX, 1.0 - exp(-delta * 2.5))
	view_x = sin(time * TAU / DRIFT_S) * DRIFT_PX + _lean
	fire_k = 0.86 + 0.07 * sin(time * 9.7) + 0.05 * sin(time * 23.1 + 1.3) + 0.04 * sin(time * 4.3 + 0.6)
	_sky_mat.set_shader_parameter("t", time)
	_sky_mat.set_shader_parameter("pan", view_x)
	_sky_mat.set_shader_parameter("fire_k", fire_k)
	_water_mat.set_shader_parameter("t", time)


# ---- where things are

## Canvas x of a layer's left edge now (whole px: the pictures stay crisp).
func _left(layer: String) -> float:
	return roundf(-(float(_d["w"]) - UiKit.W) / 2.0 - view_x * float(FOLLOW[layer]))


## A point of a layer (layer px) on the canvas.
func _on(layer: String, p: Vector2) -> Vector2:
	return Vector2(_left(layer) + p.x, p.y)


## The same point as the river shows it.
func _mirror(p: Vector2) -> Vector2:
	var wl: float = float(_d["waterline"])
	return Vector2(p.x, wl + (wl - p.y) * MIRROR_K)


## Canvas y of the far hills' top at a layer x.
func _ridge_y(x: float) -> float:
	var line: Array = _d["ridge"]
	var k: float = clampf(x / 10.0, 0.0, float(line.size() - 1))
	var i: int = mini(int(k), line.size() - 2)
	return lerpf(float(line[i]), float(line[i + 1]), k - float(i))


func _hall_fire() -> Vector2:
	return Vector2(float(_d["fire"][0]), float(_d["fire"][1]))


## How bright the fires burn between their low and their high picture (0 to 1).
func _burn() -> float:
	return clampf((fire_k - 0.74) / 0.3, 0.0, 1.0)


# ---- the sheets

func _paint_sky(c: CanvasItem) -> void:
	c.draw_rect(Rect2(0, 0, UiKit.W, UiKit.H), Color.WHITE)


## A layer's picture where it stands, or as the river shows it: upside down below the waterline, squeezed.
func _layer(c: CanvasItem, pic: String, layer: String, in_river: bool, tint: Color = Color.WHITE) -> void:
	var tex: Texture2D = _tex[pic]
	var top: float = float(_d["y"][layer])
	var sz: Vector2 = tex.get_size()
	if not in_river:
		c.draw_texture_rect(tex, Rect2(_left(layer), top, sz.x, sz.y), false, tint)
		return
	# A negative height turns the picture over where it stands.
	c.draw_texture_rect(tex, Rect2(_left(layer), _mirror(Vector2(0, top + sz.y)).y, sz.x, -sz.y * MIRROR_K), false, tint)


func _paint_scene(c: CanvasItem) -> void:
	_crows(c)
	_layer(c, "ridge", "ridge", false)
	_walk_horde(c, false)
	_layer(c, "forest", "forest", false)
	_eyes(c)
	_layer(c, "back", "back", false)
	_layer(c, "back_fire", "back", false, Color(1, 1, 1, _burn()))
	_smoke(c, "back")
	_layer(c, "front", "front", false)
	_layer(c, "front_fire", "front", false, Color(1, 1, 1, _burn()))
	_flames(c, false)
	_smoke(c, "front")
	# The river's own dark under what it mirrors: the low sky's colour at the far bank, black at the near one.
	var wl: float = float(_d["waterline"])
	var far := Color(0.045, 0.058, 0.115)
	var near := Color(0.012, 0.016, 0.034)
	c.draw_polygon(PackedVector2Array([Vector2(0, wl), Vector2(UiKit.W, wl), Vector2(UiKit.W, UiKit.H), Vector2(0, UiKit.H)]), PackedColorArray([far, far, near, near]))


func _paint_water(c: CanvasItem) -> void:
	_layer(c, "ridge", "ridge", true)
	_walk_horde(c, true)
	_layer(c, "forest", "forest", true)
	_layer(c, "back", "back", true)
	_layer(c, "back_fire", "back", true, Color(1, 1, 1, _burn()))
	_layer(c, "front", "front", true)
	_layer(c, "front_fire", "front", true, Color(1, 1, 1, _burn()))
	_flames(c, true)


## The horde on the hills' top: dark shapes against the low sky, walking west, never fewer.
func _walk_horde(c: CanvasItem, in_river: bool) -> void:
	var w: float = float(_d["w"]) + 80.0
	var rc: Array = _d["ridge_col"]
	var dark := Color(float(rc[0]) / 255.0, float(rc[1]) / 255.0, float(rc[2]) / 255.0)
	for h in _horde:
		var e: Dictionary = h["e"]
		var tex: Texture2D = e["tex"]
		var n: int = int(e["anim"])
		var fw: float = float(tex.get_width()) / n
		var x: float = w - fposmod(float(h["u"]) * w + time * float(h["pace"]), w) - 40.0
		var tall: float = float(h["tall"])
		var sz := Vector2(fw * tall / tex.get_height(), tall)
		var foot: Vector2 = _on("ridge", Vector2(x, _ridge_y(x) + float(h["sink"])))
		if foot.x < -30.0 or foot.x > UiKit.W + 30.0:
			continue
		var frame: int = int((time + float(h["phase"])) * float(e["fps"]) * 0.45) % n
		var region := Rect2(frame * fw, 0, fw, tex.get_height())
		# Black against the sky: the picture's own colours are lost (its shape is all that is seen).
		var shade := Color(dark.r * 0.5, dark.g * 0.5, dark.b * 0.5)
		if in_river:
			var mf: Vector2 = _mirror(foot)
			c.draw_texture_rect_region(tex, Rect2(roundf(mf.x - sz.x / 2.0), mf.y, -sz.x, -sz.y * MIRROR_K), region, shade)
		else:
			c.draw_texture_rect_region(tex, Rect2(roundf(foot.x - sz.x / 2.0), roundf(foot.y - sz.y), -sz.x, sz.y), region, shade)


## Carrion crows over the hills, a few, crossing the sky (and now and then the moon).
func _crows(c: CanvasItem) -> void:
	if _crow.is_empty():
		return
	var tex: Texture2D = _crow["tex"]
	var n: int = int(_crow["anim"])
	var fw: float = float(tex.get_width()) / n
	for i in CROWS:
		var h: float = fmod(float(i) * 0.6180339 + 0.21, 1.0)
		var span: float = UiKit.W + 160.0
		var x: float = span - fposmod(h * span + time * (15.0 + 9.0 * h), span) - 80.0
		var y: float = 62.0 + 110.0 * fmod(h * 7.3, 1.0) + sin(time * 0.6 + float(i) * 2.1) * 7.0
		var tall: float = 11.0 + 5.0 * fmod(h * 3.7, 1.0)
		var sz := Vector2(fw * tall / tex.get_height(), tall)
		var frame: int = int((time + float(i) * 0.37) * float(_crow["fps"]) * 0.8) % n
		c.draw_texture_rect_region(tex, Rect2(roundf(x - view_x * 0.08), roundf(y), -sz.x, sz.y), Rect2(frame * fw, 0, fw, tex.get_height()), Color(0.02, 0.025, 0.05))


## Eyes in the wood behind the wall: pairs that open, hold and shut, each on its own beat. The houses hide the low ones.
func _eyes(c: CanvasItem) -> void:
	var w: float = float(_d["w"])
	for i in EYES:
		var h: float = fmod(float(i) * 0.6180339 + 0.37, 1.0)
		var h2: float = fmod(float(i) * 0.3819660 + 0.11, 1.0)
		var beat: float = fmod(time * (0.09 + 0.05 * h2) + h, 1.0)
		if beat > 0.34:
			continue
		var open: float = minf(minf(beat / 0.04, (0.34 - beat) / 0.04), 1.0)
		var x: float = h * w
		var p: Vector2 = _on("forest", Vector2(x, _ridge_y(x) + 34.0 + 62.0 * h2)).round()
		var col := Color(0.9, 0.24, 0.12, open) if i % 3 != 0 else Color(0.72, 0.86, 0.5, open)
		c.draw_rect(Rect2(p, Vector2(2, 2 if open > 0.6 else 1)), col)
		c.draw_rect(Rect2(p + Vector2(5, 0), Vector2(2, 2 if open > 0.6 else 1)), col)


## The flames' frames over their fires: the hall's hearth, its torches, the forge.
func _flames(c: CanvasItem, in_river: bool) -> void:
	_flame(c, "big", _hall_fire(), in_river)
	for l in _d["front"]:
		if String(l[3]) == "torch":
			_flame(c, "small", Vector2(float(l[0]), float(l[1])), in_river)
		elif String(l[3]) == "forge":
			_flame(c, "forge", Vector2(float(l[0]), float(l[1]) + 4.0), in_river)


func _flame(c: CanvasItem, size: String, at: Vector2, in_river: bool) -> void:
	var lay: Array = _d["flames"][size]
	var fw: float = float(lay[1])
	var fh: float = float(lay[2])
	var frame: int = int(time * FIRE_FPS + at.x * 0.37) % int(lay[3])
	var region := Rect2(frame * fw, float(lay[0]), fw, fh)
	var p: Vector2 = _on("front", at)
	if in_river:
		c.draw_texture_rect_region(_tex["fire"], Rect2(roundf(p.x - fw / 2.0), _mirror(p + Vector2(0, 2)).y, fw, -fh * MIRROR_K), region)
	else:
		c.draw_texture_rect_region(_tex["fire"], Rect2(roundf(p.x - fw / 2.0), roundf(p.y + 2.0 - fh), fw, fh), region)


## Smoke from the hall's louvre and the houses' stacks: puffs that climb, widen and thin; the wind takes them east.
func _smoke(c: CanvasItem, layer: String) -> void:
	const LIFE: float = 8.0
	var k: int = 0
	for l in _d[layer]:
		if String(l[3]) != "smoke":
			continue
		k += 1
		var big: bool = String(l[4]) == "hearth"
		var n: int = 8 if big else 4
		for i in n:
			var age: float = fmod(time + float(i) * LIFE / float(n) + float(k) * 1.7, LIFE)
			var a: float = age / LIFE
			var p: Vector2 = _on(layer, Vector2(float(l[0]) + a * a * 34.0 + sin(age * 1.1 + float(i)) * 2.5, float(l[1]) - age * (10.0 if big else 7.0)))
			var sz: Vector2 = Vector2(24, 24) * (0.6 + a * 1.5) * (1.25 if big else 0.75)
			c.draw_texture_rect_region(_puff_tex, Rect2((p - sz / 2.0).round(), sz), Rect2(((i + k) % 4) * 24, 0, 24, 24), Color(0.8, 0.84, 1.0, (1.0 - a) * (0.42 if big else 0.3) * minf(age * 2.0, 1.0)))


func _spot(c: CanvasItem, at: Vector2, r: Vector2, col: Color) -> void:
	c.draw_texture_rect(_glow_tex, Rect2(at - r, r * 2.0), false, col)


## Sparks: `n` of them leave `from` (canvas px) and climb `rise` px over `life_s` seconds, leaning with the wind.
## No state: each is where the clock says it is.
func _sparks(c: CanvasItem, from: Vector2, n: int, life_s: float, rise: float, spread: float, wind: float, seed: float) -> void:
	for k in n:
		var h: float = fmod(float(k) * 0.6180339 + seed, 1.0)
		var h2: float = fmod(float(k) * 0.3819660 + seed * 1.7, 1.0)
		var age: float = fmod(time * (0.8 + 0.4 * h2) + h * life_s, life_s)
		var a: float = age / life_s
		var x: float = (h - 0.5) * spread + sin(age * (2.0 + h2 * 2.0) + h * 20.0) * (3.0 + 7.0 * a) + wind * a * a
		var p: Vector2 = (from + Vector2(x, -rise * a * (0.7 + 0.6 * h2))).round()
		var col: Color = Color(1.0, 0.9, 0.55).lerp(Color(1.0, 0.35, 0.1), a)
		col.a = (1.0 - a) * (1.0 - a) * (0.5 + 0.5 * sin(age * 9.0 + h * 30.0)) * 0.95
		c.draw_rect(Rect2(p, Vector2(2, 2) if (h2 > 0.6 and a < 0.55) else Vector2(1, 1)), col)


## A light's path on the river: short bars under it that widen, wander and fade toward the near bank.
func _path_on_water(c: CanvasItem, x: float, col: Color, half: float, bars: int, seed: float) -> void:
	var wl: float = float(_d["waterline"])
	for k in bars:
		var y: float = wl + 3.0 + float(k) * (UiKit.H - wl - 8.0) / float(bars)
		var wide: float = half * (0.45 + 0.75 * float(k) / float(bars)) * (0.55 + 0.45 * sin(time * 2.1 + float(k) * 1.7 + seed))
		var cx: float = x + sin(time * 1.3 + float(k) * 0.9 + seed) * (1.5 + float(k) * 0.5)
		c.draw_rect(Rect2(roundf(cx - wide), roundf(y), roundf(wide * 2.0), 2.0), Color(col, col.a * (1.0 - 0.75 * float(k) / float(bars))))


## Light that is added: halos round every flame, lamp and lit window, the hall's sparks under its roof and in the
## sky, the fires' and the moon's paths on the river, mist lying on the water.
func _paint_glow(c: CanvasItem) -> void:
	var fire: Vector2 = _on("front", _hall_fire())
	_spot(c, fire + Vector2(0, -14), Vector2(120, 84) * (0.95 + 0.07 * fire_k), Color(1.0, 0.5, 0.16, 0.3 * fire_k))
	for layer: String in ["back", "front"]:
		for l in _d[layer]:
			var at: Vector2 = _on(layer, Vector2(float(l[0]), float(l[1])))
			match String(l[3]):
				"torch":
					_spot(c, at + Vector2(0, -6), Vector2(24, 24), Color(1.0, 0.5, 0.16, 0.34 * fire_k))
					_path_on_water(c, at.x, Color(1.0, 0.55, 0.2, 0.16 * fire_k), 5.0, 9, at.x)
				"forge":
					_spot(c, at, Vector2(40, 30), Color(1.0, 0.46, 0.14, 0.3 * fire_k))
					_path_on_water(c, at.x, Color(1.0, 0.5, 0.18, 0.14 * fire_k), 9.0, 9, at.x)
				"lantern":
					_spot(c, at, Vector2(15, 15), Color(1.0, 0.72, 0.36, 0.3))
				"window":
					_spot(c, at, Vector2(11, 11), Color(1.0, 0.68, 0.32, 0.15))
				"smoke":
					if String(l[4]) == "hearth":
						# the louvre: the fire's glow in the smoke, and its sparks on the wind
						_spot(c, at, Vector2(22, 18), Color(1.0, 0.42, 0.12, 0.2 * fire_k))
						_sparks(c, at + Vector2(0, -2), 30, 6.5, 190.0, 12.0, 90.0, 0.57)
	_sparks(c, fire + Vector2(0, -10), 22, 2.4, 52.0, 30.0, 3.0, 0.13)
	_path_on_water(c, fire.x, Color(1.0, 0.58, 0.2, 0.5 * fire_k), 34.0, 15, 0.0)
	_path_on_water(c, MOON_AT.x - view_x * 0.04, Color(0.62, 0.72, 0.95, 0.26), 15.0, 13, 4.0)
	# mist on the water, lying low and drifting
	var wl: float = float(_d["waterline"])
	for i in 4:
		var x: float = fposmod(float(i) * 310.0 + time * (5.0 + float(i)) - view_x, UiKit.W + 500.0) - 250.0
		_spot(c, Vector2(x, wl + 8.0 + float(i) * 6.0), Vector2(260, 14), Color(0.55, 0.65, 0.9, 0.13))


# ---- this screen's own drawing: the name, the buttons

## The name's three parts, where each starts (canvas px) and how wide the whole is: ["Horde", x], [" & ", x], ...
func _name_parts() -> Array:
	var f: Font = UiKit.display_font()
	var parts: Array = [["Horde", 0.0], [" & ", 0.0], ["Hearth", 0.0]]
	var total: float = 0.0
	for p in parts:
		total += UiKit.text_width(String(p[0]), 60, f)
	var x: float = roundf((UiKit.W - total) / 2.0)
	for p in parts:
		p[1] = x
		x += UiKit.text_width(String(p[0]), 60, f)
	return parts


func _outlined(at: Vector2, s: String, size: int, col: Color, f: Font, edge: float) -> void:
	for d: Vector2 in [Vector2(-edge, 0), Vector2(edge, 0), Vector2(0, -edge), Vector2(0, edge), Vector2(-edge, -edge), Vector2(edge, -edge), Vector2(-edge, edge), Vector2(edge, edge)]:
		UiKit.text(self, at + d, s, size, Color(0.02, 0.016, 0.03, 0.9), HORIZONTAL_ALIGNMENT_LEFT, false, f)
	UiKit.text(self, at, s, size, col, HORIZONTAL_ALIGNMENT_LEFT, true, f)


func paint() -> void:
	if not has_scene():
		UiKit.backdrop(self, time)
	else:
		# The dark gathers at the screen's edges and under the buttons.
		var clear := Color(0, 0, 0, 0)
		var dark := Color(0.0, 0.0, 0.02, 0.62)
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(110, 0), Vector2(110, UiKit.H), Vector2(0, UiKit.H)]), PackedColorArray([dark, clear, clear, dark]))
		draw_polygon(PackedVector2Array([Vector2(UiKit.W - 110, 0), Vector2(UiKit.W, 0), Vector2(UiKit.W, UiKit.H), Vector2(UiKit.W - 110, UiKit.H)]), PackedColorArray([clear, dark, dark, clear]))
		draw_polygon(PackedVector2Array([Vector2(0, UiKit.H - 70), Vector2(UiKit.W, UiKit.H - 70), Vector2(UiKit.W, UiKit.H), Vector2(0, UiKit.H)]), PackedColorArray([clear, clear, dark, dark]))
	# The name: HORDE cold as the moon on bone, HEARTH warm as the fire below it, breathing with the flames.
	var f: Font = UiKit.display_font()
	var parts: Array = _name_parts()
	var warm: Color = Color(1.0, 0.8, 0.5).lerp(Color(1.0, 0.9, 0.66), _burn())
	var cols: Array[Color] = [Color(0.76, 0.81, 0.92), UiKit.GOLD, warm]
	for i in parts.size():
		_outlined(Vector2(float(parts[i][1]), NAME_Y), String(parts[i][0]), 60, cols[i], f, 2.0)
	# A rule with a small lozenge under it, then the line.
	var mid := Vector2(UiKit.W / 2.0, NAME_Y + 86.0)
	draw_line(mid + Vector2(-150, 0), mid + Vector2(-9, 0), Color(UiKit.GOLD_DIM, 0.9), 1.0)
	draw_line(mid + Vector2(9, 0), mid + Vector2(150, 0), Color(UiKit.GOLD_DIM, 0.9), 1.0)
	draw_colored_polygon(PackedVector2Array([mid + Vector2(-5, 0), mid + Vector2(0, -4), mid + Vector2(5, 0), mid + Vector2(0, 4)]), UiKit.GOLD)
	var line: String = "Keep the fire lit, and the dead outside"
	_outlined(Vector2(roundf((UiKit.W - UiKit.text_width(line, 18, f)) / 2.0), NAME_Y + 94.0), line, 18, UiKit.BLOOD_BRIGHT, f, 1.0)
	button("enter", Rect2(384, 462, 192, 34), "ENTER", true, false, 18)
	UiKit.glow(self, Rect2(384, 462, 192, 34), time)
	button("settings", Rect2(384, 504, 92, 28), "SETTINGS", true, false, 13)
	button("quit", Rect2(484, 504, 92, 28), "QUIT", true, false, 13)
	button("credits", Rect2(UiKit.W - 196, UiKit.H - 36, 186, 26), "CREDITS AND LICENCES", true, false, 11)


func on_press(id: String) -> void:
	match id:
		"enter":
			shell.show_base(LoginScreen.new(), "login")
		"settings":
			shell.open_panel(SettingsPanel.new())
		"credits":
			shell.open_panel(CreditsPanel.new())
		"quit":
			get_tree().quit()


func on_key(e: InputEventKey) -> bool:
	if e.keycode == KEY_ESCAPE:
		return false
	if e.keycode == KEY_ENTER or e.keycode == KEY_SPACE or e.keycode == KEY_KP_ENTER:
		on_press("enter")
		return true
	return false
