class_name HeroBatch
extends RefCounted
## One MultiMesh for every other hero of a field, each in her own look (figures_hero.gdshader). Like RealmBatch (two
## MultiMeshes take turns, RealmLink fills 16 floats a figure, a blob shadow one layer lower), but its atlas holds
## index pictures (HeroLooks): each hero's body strips, each race's head tiles and cloak tiles; the shader lays them
## over each other per pixel by the look in the figure's colour and reads the colours from the palette picture.
## The strips' places are in a float texture (`strips`, a row a strip), not in uniform arrays: 35 heroes of 13
## strips are more rows than a uniform block holds.

const STRIDE: int = 16
const SHADER: Shader = preload("res://figures_hero.gdshader")
const SHADOW_SHADER: Shader = preload("res://figures_shadow.gdshader")
## The texels of a strip's row before its frames (figures_hero.gdshader HEAD), and how many each frame takes.
const HEAD: int = 4
const A_FRAME: int = 2
## Ticks the atk, hit and die strips play over (figures.gdshader STRIP_TICKS).
const FIGHT_TICKS: Dictionary = {"atk": 6.0, "hit": 3.0, "die": 12.0}

var material: ShaderMaterial = ShaderMaterial.new()
var shadow_material: ShaderMaterial = ShaderMaterial.new()
## Figures in the last buffer.
var count: int = 0
## The atlas texture's size in texels (no side over RealmBatch.ATLAS_SIDE_MAX, or `_init` logged an error).
var atlas_size: Vector2i = Vector2i.ONE
## Strips a hero in the shader's table (HeroLooks.strip_names), and the heroes in it.
var strips_a_hero: int = 0
var heroes: int = 0
var _nodes: Array[MultiMeshInstance2D] = []
var _shadows: Array[MultiMeshInstance2D] = []
var _caps: PackedInt32Array = PackedInt32Array([0, 0])
var _front: int = 0


## What the batch packs, in atlas order: every hero's strips (class by class, race by race, HeroLooks.strip_names
## each; {} for one she has not got), then each race's head tiles and cloak tiles.
static func pictures() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var names: Array[String] = HeroLooks.strip_names()
	for c in FieldArt.CLASSES.size():
		for r in FieldArt.RACES.size():
			for s in names:
				out.append(HeroLooks.raw(c, r, s))
	for r in FieldArt.RACES.size():
		var p: Dictionary = HeroLooks.parts(r)
		out.append({} if p.is_empty() else {"image": p["heads_image"], "size": p["heads_size"]})
		out.append({} if p.is_empty() else {"image": p["cloaks_image"], "size": p["cloaks_size"]})
	# Then each hero's gear picture (HeroLooks.gear), class by class, race by race.
	for c in FieldArt.CLASSES.size():
		for r in FieldArt.RACES.size():
			var g: Dictionary = HeroLooks.gear(c, r)
			out.append({} if g.is_empty() else {"image": g["image"], "size": g["size"]})
	return out


## The clear rows under the feet of a strip's picture (texels): the pictures are cut with a margin, so the shader
## drops a hero on foot by this much to stand her feet on her place and her shadow (RealmLayer does the same for her
## own hero with HeroLooks' `foot_pad`). 0 for a strip without a picture.
static func foot_pad(e: Dictionary) -> float:
	var img: Image = e.get("image") as Image
	if img == null:
		return 0.0
	var used: Rect2i = img.get_used_rect()
	return float(img.get_height() - used.end.y) if used.has_area() else 0.0


## A strip's feet in one float for the shader (figures_hero.gdshader `feet`): its clear rows under the feet (`foot_pad`,
## under FEET_STEP) plus FEET_STEP times (HeroLooks.foot_dx in whole texels, how far right of the frame's middle her
## feet stand, plus FEET_MID): the shader draws her that far the other way, so her feet are on her place as in town.
const FEET_STEP: float = 64.0
const FEET_MID: float = 256.0


static func feet_of(e: Dictionary) -> float:
	if e.get("image") == null:
		return FEET_STEP * FEET_MID
	var dx: float = HeroLooks.foot_dx(e["image"] as Image, int(e.get("frames", 1)))
	return minf(foot_pad(e), FEET_STEP - 1.0) + FEET_STEP * (clampf(roundf(dx), -FEET_MID, FEET_MID - 1.0) + FEET_MID)


## Where the shader draws a strip's frame from the feet's place, in texels before the mirror (x right, y down):
## `feet_of` decoded.
static func feet_shift(e: Dictionary) -> Vector2i:
	var f: float = feet_of(e)
	var q: float = floorf((f + 0.5) / FEET_STEP)
	return Vector2i(-int(q - FEET_MID), int(f - q * FEET_STEP))


static func sizes_of(all: Array[Dictionary]) -> Array[Vector2i]:
	var sizes: Array[Vector2i] = []
	for e in all:
		sizes.append(Vector2i.ZERO if e.is_empty() else (e["size"] as Vector2i))
	return sizes


## One hero's sixteen floats as RealmLink writes them (draw.rs `players`): standing at `at`, hero `cls * races + race`,
## her look in the colour. For a test card and the builder; the game's figures come from the link.
static func figure(at: Vector2, cls: int, race: int, look: int, faces_left: bool, bob: int, state: int = 0, age: int = 0, flags: int = 0) -> PackedFloat32Array:
	var sx: float = -1.0 if faces_left else 1.0
	var l: int = RealmLooks.shown(race, cls, look)
	return PackedFloat32Array([sx, 0.0, 0.0, at.x, 0.0, 1.0, 0.0, at.y,
		float(l & 1023) / 1024.0, float((l >> 10) & 1023) / 1024.0, float(((l >> 20) & 255) | (flags << 8)) / 1024.0, 1.0 - float(((l >> 28) & 7) | (_gear_bits(cls, l) << 3)) / 1024.0,
		0.0, 0.0, float(cls * FieldArt.RACES.size() + race + RealmBatch.STATE_STEP * state), float(bob + RealmBatch.BOB_STEP * age)])


## Her gear layers in a figure's alpha (draw.rs `gear_layers`): her set's in bits 0..2, her weapon's in bits 3..5.
static func _gear_bits(cls: int, look: int) -> int:
	var l: PackedInt32Array = RealmLooks.layers(cls, look)
	return (l[0] & 7) | ((l[1] & 7) << 3)


func _init(parent: Node, z: int) -> void:
	var names: Array[String] = HeroLooks.strip_names()
	var info: Dictionary = HeroLooks.info()
	strips_a_hero = names.size()
	heroes = FieldArt.CLASSES.size() * FieldArt.RACES.size()
	var all: Array[Dictionary] = pictures()
	var sizes: Array[Vector2i] = sizes_of(all)
	var lay: Dictionary = RealmBatch.layout(sizes)
	atlas_size = lay["size"]
	if not bool(lay["fits"]):
		push_error("HeroBatch: the atlas of %d pictures is %d x %d px, over the %d px a side every driver takes" % [sizes.size(), atlas_size.x, atlas_size.y, RealmBatch.ATLAS_SIDE_MAX])
	var places: Array[Vector2i] = []
	places.assign(lay["at"])
	var img := Image.create(atlas_size.x, atlas_size.y, false, Image.FORMAT_RGBA8)
	var most: int = 1
	for i in heroes * strips_a_hero:
		if not all[i].is_empty():
			img.blit_rect(all[i]["image"], Rect2i(Vector2i.ZERO, sizes[i]), places[i])
			most = maxi(most, int(all[i]["frames"]))
	var sheets: int = heroes * strips_a_hero
	for i in range(sheets, all.size()):
		if not all[i].is_empty():
			img.blit_rect(all[i]["image"], Rect2i(Vector2i.ZERO, sizes[i]), places[i])
	# The strips' table: a row a strip (see the shader).
	var tw: int = HEAD + A_FRAME * most
	var table := PackedFloat32Array()
	table.resize(tw * sheets * 4)
	var cell := Vector2i.ONE
	var shadow_info := PackedVector4Array()
	shadow_info.resize(RealmBatch.MAX_FRAMES)
	var gear_row: int = int(RealmLooks.layout()[11])
	var hides: PackedInt32Array = RealmLooks.layout().slice(12)
	for h in heroes:
		var cls: int = h / FieldArt.RACES.size()
		var race: int = h % FieldArt.RACES.size()
		var side: Dictionary = HeroLooks.side(cls, race)
		var scale: float = float(side.get("scale", FieldArt.WALK_SCALE))
		shadow_info[h] = Vector4(1.0, scale, 0.0, 0.0)
		for s in strips_a_hero:
			var i: int = h * strips_a_hero + s
			var e: Dictionary = all[i]
			if e.is_empty():
				continue
			var n: int = int(e["frames"])
			var fw: int = sizes[i].x / n
			cell = cell.max(Vector2i(fw, sizes[i].y))
			var at: int = i * tw * 4
			var row: Array[float] = [
				float(places[i].x), float(places[i].y), float(fw), float(sizes[i].y),
				float(n), scale, float(side.get("fps", FieldArt.WALK_FPS)), float(FIGHT_TICKS.get(names[s], 1.0)),
				float(places[sheets + race * 2].x), float(places[sheets + race * 2].y), float(places[sheets + race * 2 + 1].x), float(places[sheets + race * 2 + 1].y),
				float(race), float(gear_row + cls) if HeroLooks.has_gear(cls, race) else -1.0, float(hides[cls]) if cls < hides.size() else 0.0, feet_of(e)]
			for k in row.size():
				table[at + k] = row[k]
			var marks: PackedInt32Array = e["marks"]
			for f in n:
				for k in 6:
					table[at + (HEAD + A_FRAME * f) * 4 + k] = float(marks[f * 6 + k])
	var table_img := Image.create_from_data(tw, sheets, false, Image.FORMAT_RGBAF, table.to_byte_array())
	# The gear table (figures_hero.gdshader `gears`): a row a strip; texel 0 her set layers and weapon layers, then two
	# texels a layer a frame (the cut in the atlas, its top left in the frame).
	var gw: int = 1 + most * HeroLooks.GEAR_LAYERS * 2
	var gtab := PackedFloat32Array()
	gtab.resize(gw * sheets * 4)
	var first_gear: int = sheets + FieldArt.RACES.size() * 2
	for h in heroes:
		var cls: int = h / FieldArt.RACES.size()
		var race: int = h % FieldArt.RACES.size()
		var g: Dictionary = HeroLooks.gear(cls, race)
		if g.is_empty() or first_gear + h >= places.size():
			continue
		var at: Vector2i = places[first_gear + h]
		var gstrips: Dictionary = g["strips"]
		for s in strips_a_hero:
			if not gstrips.has(names[s]):
				continue
			var base: int = (h * strips_a_hero + s) * gw * 4
			var layers: int = mini(int(g["sets"]) + int(g["arms"]), HeroLooks.GEAR_LAYERS)
			gtab[base] = float(g["sets"])
			gtab[base + 1] = float(g["arms"])
			var frames: Array = gstrips[names[s]]
			for f in mini(frames.size(), most):
				for l in mini((frames[f] as Array).size(), layers):
					var r: Array = frames[f][l]
					var t: int = base + (1 + (f * HeroLooks.GEAR_LAYERS + l) * 2) * 4
					if int(r[2]) > 0:
						gtab[t] = float(at.x + int(r[0]))
						gtab[t + 1] = float(at.y + int(r[1]))
						gtab[t + 2] = float(r[2])
						gtab[t + 3] = float(r[3])
						gtab[t + 4] = float(r[4])
						gtab[t + 5] = float(r[5])
	var gear_img := Image.create_from_data(gw, sheets, false, Image.FORMAT_RGBAF, gtab.to_byte_array())
	var lay_ints: PackedInt32Array = RealmLooks.layout()
	var tile: Array = info.get("tile", [1, 1])
	var ctile: Array = info.get("cloak_tile", [1, 1])
	material.shader = SHADER
	material.set_shader_parameter("cell", Vector2(cell))
	material.set_shader_parameter("head_tile", Vector2(float(tile[0]), float(tile[1])))
	material.set_shader_parameter("cloak_tile", Vector2(float(ctile[0]), float(ctile[1])))
	material.set_shader_parameter("strips_a_hero", strips_a_hero)
	material.set_shader_parameter("strips", ImageTexture.create_from_image(table_img))
	material.set_shader_parameter("gears", ImageTexture.create_from_image(gear_img))
	material.set_shader_parameter("gear_layers", HeroLooks.GEAR_LAYERS)
	var helms: PackedInt32Array = RealmLooks.set_helms()
	var helm_rows := Vector4(-1.0, -1.0, -1.0, -1.0)
	var helm_hides := Vector4.ZERO
	for k in mini(helms.size(), 4):
		helm_rows[k] = float(gear_row + helms[k])
		helm_hides[k] = float(hides[helms[k]]) if helms[k] < hides.size() else 0.0
	material.set_shader_parameter("set_helm_row", helm_rows)
	material.set_shader_parameter("set_helm_hides", helm_hides)
	var pal: Image = HeroLooks.palette_image()
	if pal != null:
		material.set_shader_parameter("palette", ImageTexture.create_from_image(pal))
	material.set_shader_parameter("row_skin", float(lay_ints[0]))
	material.set_shader_parameter("row_hair", float(lay_ints[1]))
	material.set_shader_parameter("row_dye", float(lay_ints[2]))
	material.set_shader_parameter("mark_skin", float(lay_ints[4]))
	material.set_shader_parameter("seam", float(lay_ints[8]) / 100.0)
	material.set_shader_parameter("tile_hair", float(lay_ints[9]))
	material.set_shader_parameter("tile_face", float(lay_ints[10]))
	var worn: PackedInt32Array = RealmLooks.worn_layout()
	material.set_shader_parameter("row_fixed", float(worn[0]))
	material.set_shader_parameter("fixed_rows", float(worn[1]))
	material.set_shader_parameter("row_worn", float(worn[2]))
	shadow_material.shader = SHADOW_SHADER
	shadow_material.set_shader_parameter("info", shadow_info)
	shadow_material.set_shader_parameter("ghosts", 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(cell)
	# Her feet at the instance's position: the quad sits above it (the shader shrinks it to each frame).
	quad.center_offset = Vector3(0.0, -cell.y / 2.0, 0.0)
	var tex := ImageTexture.create_from_image(img)
	for k in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_2D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = quad
		var node := MultiMeshInstance2D.new()
		node.multimesh = mm
		node.texture = tex
		node.material = material
		node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		node.z_index = z
		node.visible = k == _front
		parent.add_child(node)
		RenderingServer.canvas_item_set_custom_rect(node.get_canvas_item(), true, RealmBatch.FIELD_RECT)
		_nodes.append(node)
		var sh := MultiMeshInstance2D.new()
		sh.multimesh = mm
		sh.material = shadow_material
		sh.z_index = z - 1
		sh.visible = k == _front
		parent.add_child(sh)
		RenderingServer.canvas_item_set_custom_rect(sh.get_canvas_item(), true, RealmBatch.FIELD_RECT)
		_shadows.append(sh)


## Takes RealmLink.player_buffer.
func fill(buf: PackedFloat32Array) -> void:
	var back: int = 1 - _front
	var mm: MultiMesh = _nodes[back].multimesh
	count = buf.size() / STRIDE
	if count > _caps[back]:
		_caps[back] = maxi(count + count / 2, 256)
		mm.instance_count = _caps[back]
	if count > 0:
		buf.resize(_caps[back] * STRIDE)
		mm.buffer = buf
	mm.visible_instance_count = count
	_nodes[back].visible = true
	_nodes[_front].visible = false
	_shadows[back].visible = true
	_shadows[_front].visible = false
	_front = back


## 0 at a tick's arrival to 1 a tick later: how far each figure has glided from its previous position.
func set_blend(a: float) -> void:
	material.set_shader_parameter("blend", a)
	shadow_material.set_shader_parameter("blend", a)
