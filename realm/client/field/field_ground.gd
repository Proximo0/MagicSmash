class_name FieldGround
extends ColorRect
## The ground under everything in a field: its two tiles (res://ground/ground_<field>a.png and b, made by
## tools/ground/ground.py from seeded noise) repeated and mixed over the whole field by field/ground.gdshader.
## Until a field with a tile is set it draws nothing and the window's dark clear colour shows.

## Field px one tile covers: the tiles are 512 px, two texture px to a field px like the figures.
const TILE_PX: float = 256.0
const DIR: String = "res://ground"
## Screen px per field px at and above which the tile is drawn in full detail.
const FULL_DETAIL_SCALE: float = 1.0
const MIN_DETAIL: float = 0.3
## Field px the ground reaches past the field on every side (the shader draws it as the cliffs round the field, fading
## into the dark), so the camera at an edge never shows a void.
const BEYOND_PX: float = 1024.0

## The field whose tile is shown, -1 for none.
var field: int = -1
## The terrain drawn over the ground (`RealmLink.terrain_textures`): rock, deep water, mire, road and the dark, as two
## small textures (one texel a 32 px cell) the shader reads smoothed; `cells_hash` is the terrain's hash.
var cells_hash: int = 0
var _cells: ImageTexture = null
var _cells2: ImageTexture = null
## The terrain's side in cells.
const CELLS_W: int = 512
## The stains the dead leave (FieldSplats): its texture, or null for none, and the square of the field it holds.
var _splats: Texture2D = null
var _splat_centre: Vector2 = Vector2.ZERO
var _splat_span: float = 4096.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color(0, 0, 0, 0)


## Show `f`'s ground over a field `side` px square. A field with no tiles keeps what was shown.
func set_field(f: int, side: float) -> void:
	_set_tiles(str(f), f, side)


## The terrain for the shader (`RealmLink.terrain_textures`: `[rgba, rg]`, 4 and 2 bytes a cell); nothing is
## rebuilt while `hash` is the one shown. Empty: no terrain.
func set_cells(tex: Array, hash: int) -> void:
	if hash == cells_hash and (tex.is_empty() == (_cells == null)):
		return
	cells_hash = hash
	var n: int = CELLS_W * CELLS_W
	if tex.size() < 2 or (tex[0] as PackedByteArray).size() != n * 4 or (tex[1] as PackedByteArray).size() != n * 2:
		_cells = null
		_cells2 = null
	else:
		_cells = ImageTexture.create_from_image(Image.create_from_data(CELLS_W, CELLS_W, false, Image.FORMAT_RGBA8, tex[0]))
		_cells2 = ImageTexture.create_from_image(Image.create_from_data(CELLS_W, CELLS_W, false, Image.FORMAT_RG8, tex[1]))
	_apply_cells()


func _apply_cells() -> void:
	if material == null:
		return
	var m := material as ShaderMaterial
	m.set_shader_parameter("has_cells", _cells != null)
	m.set_shader_parameter("cells", _cells)
	m.set_shader_parameter("cells2", _cells2)


## The stains' texture (null: none drawn) and the square of the field it holds: `centre` its middle, `span` its side
## in field px. Called every frame; only what changed is sent to the shader.
func set_splats(tex: Texture2D, centre: Vector2, span: float) -> void:
	var changed: bool = tex != _splats or span != _splat_span
	if not changed and centre == _splat_centre:
		return
	_splats = tex
	_splat_centre = centre
	_splat_span = span
	if material == null:
		return
	if changed:
		_apply_splats()
	else:
		(material as ShaderMaterial).set_shader_parameter("splat_centre", centre)


func _apply_splats() -> void:
	if material == null:
		return
	var m := material as ShaderMaterial
	m.set_shader_parameter("has_splats", _splats != null)
	m.set_shader_parameter("splats", _splats)
	m.set_shader_parameter("splat_centre", _splat_centre)
	m.set_shader_parameter("splat_span", _splat_span)


func _set_tiles(tag: String, id: int, side: float) -> void:
	if id == field:
		return
	var paths: Dictionary = {
		"tile_a": "%s/ground_%sa.png" % [DIR, tag], "tile_b": "%s/ground_%sb.png" % [DIR, tag],
		"patch": "%s/ground_patch.png" % DIR, "blotch": "%s/ground_blotch.png" % DIR}
	for key in paths:
		if not ResourceLoader.exists(paths[key]):
			return
	var m := ShaderMaterial.new()
	m.shader = load("res://field/ground.gdshader") as Shader
	m.set_shader_parameter("tile_px", TILE_PX)
	for key in paths:
		var tex: Texture2D = load(paths[key]) as Texture2D
		m.set_shader_parameter(key, tex)
		if not String(key).begins_with("tile_"):
			continue
		# Headless (the tests) a texture may hand back no picture: the shader's default mean stands in.
		var small: Image = tex.get_image()
		if small != null and not small.is_empty():
			small.resize(1, 1, Image.INTERPOLATE_LANCZOS)
			var mean: Color = small.get_pixel(0, 0)
			m.set_shader_parameter(String(key).replace("tile_", "mean_"), Vector3(mean.r, mean.g, mean.b))
	var bk: Array = FieldBrook.FIELDS[clampi(id, 0, FieldBrook.FIELDS.size() - 1)]
	m.set_shader_parameter("brook_on", FieldBrook.on(id))
	m.set_shader_parameter("brook_seed", int(bk[1]))
	m.set_shader_parameter("brook_deep", bk[2])
	m.set_shader_parameter("brook_light", bk[3])
	m.set_shader_parameter("brook_foam", bk[4])
	m.set_shader_parameter("brook_ice", bk[5])
	material = m
	_apply_cells()
	_apply_splats()
	m.set_shader_parameter("origin", Vector2(-BEYOND_PX, -BEYOND_PX))
	color = Color.WHITE
	position = Vector2(-BEYOND_PX, -BEYOND_PX)
	size = Vector2(side + 2.0 * BEYOND_PX, side + 2.0 * BEYOND_PX)
	field = id


## `px_scale`: screen px per field px (the camera's zoom).
func set_scale_px(px_scale: float) -> void:
	if material != null:
		(material as ShaderMaterial).set_shader_parameter("detail", clampf(px_scale / FULL_DETAIL_SCALE, MIN_DETAIL, 1.0))


## The hour and the weather (FieldSky): night 0..1 (stars in the water), wind 0..1 (the meadow grass sways), rain
## 0..1 (the brooks' faces are pocked). Called every frame.
func set_sky(night: float, wind: float, rain: float) -> void:
	if material == null:
		return
	var m := material as ShaderMaterial
	m.set_shader_parameter("night", night)
	m.set_shader_parameter("wind", wind)
	m.set_shader_parameter("rain", rain)
