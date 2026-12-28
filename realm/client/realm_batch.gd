class_name RealmBatch
extends RefCounted
## One MultiMesh for a whole family of figures (every monster, or every other player), drawn from an atlas
## of their pictures. RealmLink fills the buffer once per tick (16 floats a figure: transform, tint, custom
## data); the shader (figures.gdshader) glides each figure from its previous position and picks its atlas
## frame. A frame costs one uniform per batch and no GDScript per figure.
## Two MultiMeshes take turns: a tick's buffer goes into the one not on screen, so the renderer never waits
## for the frame still drawing the other (a software renderer stalled up to 70 ms on that).

const STRIDE: int = 16
## Clear texels around each picture, so smoothed sampling does not bleed in a neighbour.
const PAD: int = 1
## The shadows' and bars' entry tables (figures_shadow.gdshader, figures_bar.gdshader MAX_FRAMES): they read only the
## main entries, all under STATE_STEP. The figures' own table is a texture with no such limit.
const MAX_FRAMES: int = 320
## How many kinds may be seen through (figures.gdshader VEILS).
const VEILS: int = 4
## The instance floats' packing (draw.rs, figures.gdshader): entry + STATE_STEP x state, bob seed + BOB_STEP x age.
const STATE_STEP: int = 128
const BOB_STEP: int = 32
## No side of the atlas may pass this. Mesa's drivers (AMD and so the Steam Deck, Intel, the software one) take a
## texture of at most 16,384 px a side, and older or smaller graphics 8,192: past the driver's limit the upload fails
## (GL_INVALID_VALUE in glTexImage2D, printed only with --verbose) and every figure is drawn as a black box.
const ATLAS_SIDE_MAX: int = 8192
## The monsters' atlas is pages of at most this a side, layers of one texture array (`paged_layout`): 4,096 is a size
## every graphics chip this game runs on takes (the Celeron's UHD 600 too), and more art adds pages, not a longer side.
const PAGE_SIDE: int = 4096
## The item's culling rectangle is not computed from the buffer: cover the whole field and beyond.
const FIELD_RECT: Rect2 = Rect2(-512, -512, 17408, 17408)
const SHADER: Shader = preload("res://figures.gdshader")
const SHADOW_SHADER: Shader = preload("res://figures_shadow.gdshader")
const BAR_SHADER: Shader = preload("res://figures_bar.gdshader")

var material: ShaderMaterial = ShaderMaterial.new()
## The blob shadow's material when some entry hovers, else null (figures_shadow.gdshader); `_shadows` are its nodes.
var shadow_material: ShaderMaterial = null
var _shadows: Array[MultiMeshInstance2D] = []
## The health bars' material when the batch has bars (the monsters'), else null (figures_bar.gdshader); `_bars`
## are its nodes, drawn after the figures from their own two MultiMeshes (`fill_bars`: RealmLink.bar_buffer, the
## barred monsters near the hero only, so a full horde does not cost the bar pass every figure).
var bar_material: ShaderMaterial = null
var _bars: Array[MultiMeshInstance2D] = []
var _bar_caps: PackedInt32Array = PackedInt32Array([0, 0])
var _bar_front: int = 0
## Bars in the last bar buffer.
var bar_count: int = 0
## Figures in the last buffer.
var count: int = 0
## One page's size in texels (every page is this size; no side over PAGE_SIDE, or `_init` logged an error).
var atlas_size: Vector2i = Vector2i.ONE
## The atlas's pages (layers of its texture array).
var pages: int = 1
## The strips packed (the main entries, then three an entry with `strips`): rows of the shader's table.
var strip_count: int = 0
## The shader's table as floats (12 a strip: see `_init`), for `strip_rect`, `strip_info` and `strip_place`.
var _table := PackedFloat32Array()
var _nodes: Array[MultiMeshInstance2D] = []
var _caps: PackedInt32Array = PackedInt32Array([0, 0])
var _front: int = 0
var _bars_on: bool = true


## Where each picture goes in the atlas: shelf packing, tallest first. The strips are taken from the tallest to the
## shortest (the wider first among equals, then entry order) and each goes on the first shelf (row) with room left
## for it, or on a new shelf under the last; a shelf is as tall as its first strip, so the order keeps shelves full
## (the bosses' strips, 5,504 px wide, and the monsters' share one texture). `sizes` are the strips' sizes in texels
## (without PAD); a strip of no size (a missing one) takes no room. Returns {at: the top left of each picture
## (inside its PAD), size: the atlas size, fits: no side of it passes `max_side`}. A strip wider than `max_side`
## gets a shelf of its own, and then the atlas does not fit.
static func layout(sizes: Array[Vector2i], max_side: int = ATLAS_SIDE_MAX) -> Dictionary:
	var order: Array[int] = []
	for i in sizes.size():
		if sizes[i].x > 0 and sizes[i].y > 0:
			order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		if sizes[a].y != sizes[b].y:
			return sizes[a].y > sizes[b].y
		if sizes[a].x != sizes[b].x:
			return sizes[a].x > sizes[b].x
		return a < b)
	var at: Array[Vector2i] = []
	at.resize(sizes.size())
	at.fill(Vector2i(PAD, PAD))
	# Per shelf: its top, and how much of its width is taken.
	var shelf_y := PackedInt32Array()
	var shelf_x := PackedInt32Array()
	var width: int = 0
	var height: int = 0
	for i in order:
		var w: int = sizes[i].x + 2 * PAD
		var k: int = 0
		while k < shelf_x.size() and shelf_x[k] + w > max_side:
			k += 1
		if k == shelf_x.size():
			shelf_y.append(height)
			shelf_x.append(0)
			height += sizes[i].y + 2 * PAD
		at[i] = Vector2i(shelf_x[k] + PAD, shelf_y[k] + PAD)
		shelf_x[k] += w
		width = maxi(width, shelf_x[k])
	var size := Vector2i(maxi(width, 1), maxi(height, 1))
	return {"at": at, "size": size, "fits": size.x <= max_side and size.y <= max_side}


## Where each strip goes in a paged atlas: pages `page_side` wide and at most `page_tall` (0: `page_side`) tall, each
## packed by its skyline (every block, widest first, at the lowest spot it fits, so short strips fill in beside tall
## ones; shelves left most of a page in gaps beside the bosses' tall strips). A strip
## wider than a page is laid out in rows of its frames (`cols` frames a row: a boss's eight-frame strip of 5,504 px
## becomes two rows of four: the most frames a row that leave the fewest empty slots), so no picture is ever cut. `sizes` are the strips' sizes in texels,
## `frames` their frame counts. A block goes on the first page with a spot for it, else on a new page.
## Returns {at: each strip's first frame top left (inside its PAD), page: its page, cols: its frames a row, size: the
## page size (all pages alike: the widest and tallest used), pages: how many, fits: every frame fits on a page,
## used: texels the pictures take}.
static func paged_layout(sizes: Array[Vector2i], frames: Array[int], page_side: int = PAGE_SIDE, page_tall: int = 0) -> Dictionary:
	var tall: int = page_side if page_tall <= 0 else mini(page_tall, page_side)
	var n: int = sizes.size()
	var cols := PackedInt32Array()
	cols.resize(n)
	var blocks: Array[Vector2i] = []
	blocks.resize(n)
	var fits: bool = true
	var used: int = 0
	for i in n:
		var f: int = maxi(frames[i], 1)
		var fw: int = sizes[i].x / f
		var fh: int = sizes[i].y
		cols[i] = f
		blocks[i] = Vector2i.ZERO
		if fw <= 0 or fh <= 0:
			continue
		used += sizes[i].x * sizes[i].y
		if fw + 2 * PAD > page_side or fh + 2 * PAD > tall:
			fits = false
		# Frames a row: all of them when the strip fits a page's width, else the most that leave the fewest empty
		# frame slots in the last row (8 frames too wide for one row go 4 and 4, not 5 and 3).
		var c: int = clampi((page_side - 2 * PAD) / fw, 1, f)
		if c < f:
			var best: int = c
			for cc in range(c, 0, -1):
				if cc * ((f + cc - 1) / cc) - f < best * ((f + best - 1) / best) - f:
					best = cc
			c = best
		cols[i] = c
		blocks[i] = Vector2i(c * fw, ((f + c - 1) / c) * fh)
	var order: Array[int] = []
	for i in n:
		if blocks[i].x > 0:
			order.append(i)
	# Widest first (then tallest, then list order): the wide strips lay the skyline, the narrow ones fill its steps.
	order.sort_custom(func(a: int, b: int) -> bool:
		if blocks[a].x != blocks[b].x:
			return blocks[a].x > blocks[b].x
		if blocks[a].y != blocks[b].y:
			return blocks[a].y > blocks[b].y
		return a < b)
	var at: Array[Vector2i] = []
	at.resize(n)
	at.fill(Vector2i(PAD, PAD))
	var page := PackedInt32Array()
	page.resize(n)
	# Per page, its skyline: segments (x, top, width) left to right, the height already taken under each.
	var lines: Array[PackedInt32Array] = []
	var page_h := PackedInt32Array()
	var width: int = 0
	for i in order:
		var w: int = blocks[i].x + 2 * PAD
		var h: int = blocks[i].y + 2 * PAD
		var placed: Vector2i = Vector2i(-1, -1)
		var p: int = 0
		while p < lines.size():
			placed = _skyline_spot(lines[p], w, h, page_side, tall)
			if placed.x >= 0:
				break
			p += 1
		if placed.x < 0:
			lines.append(PackedInt32Array([0, 0, page_side]))
			page_h.append(0)
			p = lines.size() - 1
			placed = _skyline_spot(lines[p], w, h, page_side, tall)
		lines[p] = _skyline_raise(lines[p], placed.x, w, placed.y + h)
		at[i] = placed + Vector2i(PAD, PAD)
		page[i] = p
		page_h[p] = maxi(page_h[p], placed.y + h)
		width = maxi(width, placed.x + w)
	var height: int = 1
	for h in page_h:
		height = maxi(height, h)
	var size := Vector2i(maxi(width, 1), height)
	fits = fits and size.x <= page_side and size.y <= tall
	return {"at": at, "page": page, "cols": cols, "size": size, "pages": maxi(page_h.size(), 1), "fits": fits, "used": used}


## The lowest spot (then the leftmost) on a page's skyline where a `w` x `h` block fits under `side`, as its top
## left; (-1, -1) when none does. `line` is (x, top, width) a segment.
static func _skyline_spot(line: PackedInt32Array, w: int, h: int, side: int, tall: int) -> Vector2i:
	var best := Vector2i(-1, -1)
	var segs: int = line.size() / 3
	for k in segs:
		var x: int = line[k * 3]
		if x + w > side:
			break
		# The block's top is the highest segment top under its span.
		var y: int = 0
		var j: int = k
		while j < segs and line[j * 3] < x + w:
			y = maxi(y, line[j * 3 + 1])
			j += 1
		if y + h <= tall and (best.x < 0 or y < best.y):
			best = Vector2i(x, y)
	return best


## The skyline after a block of width `w` at `x` raises it to `top`: the segments under the block become one.
static func _skyline_raise(line: PackedInt32Array, x: int, w: int, top: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var segs: int = line.size() / 3
	var put: bool = false
	for k in segs:
		var sx: int = line[k * 3]
		var sw: int = line[k * 3 + 2]
		var sy: int = line[k * 3 + 1]
		var ex: int = sx + sw
		if ex <= x or sx >= x + w:
			if sx >= x + w and not put:
				out.append_array([x, top, w])
				put = true
			out.append_array([sx, sy, sw])
			continue
		# A segment the block covers part or all of: keep what sticks out on either side.
		if sx < x:
			out.append_array([sx, sy, x - sx])
		if not put:
			out.append_array([x, top, w])
			put = true
		if ex > x + w:
			out.append_array([x + w, sy, ex - x - w])
	if not put:
		out.append_array([x, top, w])
	# Neighbours of one height merge, so the next block sees one wide segment.
	var merged := PackedInt32Array()
	for k in out.size() / 3:
		var m: int = merged.size()
		if m > 0 and merged[m - 2] == out[k * 3 + 1]:
			merged[m - 1] += out[k * 3 + 2]
		else:
			merged.append_array([out[k * 3], out[k * 3 + 1], out[k * 3 + 2]])
	return merged


## `paged_layout` at the page height (2,048 to PAGE_SIDE, in steps of 128) that takes the fewest texels in all: every
## page of a texture array is the same size, so a last page barely used costs a whole page. About 50 ms for the
## monsters' 260 strips; measured on the Dec 2026 art, 84% of the texels hold pictures (4 pages of 4,096 would be 66%).
static func best_paged_layout(sizes: Array[Vector2i], frames: Array[int]) -> Dictionary:
	var best: Dictionary = {}
	var best_texels: int = 0
	for tall in range(PAGE_SIDE / 2, PAGE_SIDE + 1, 128):
		var lay: Dictionary = paged_layout(sizes, frames, PAGE_SIDE, tall)
		var size: Vector2i = lay["size"]
		var texels: int = int(lay["pages"]) * size.x * size.y
		if best.is_empty() or (bool(lay["fits"]) and (not bool(best["fits"]) or texels < best_texels)):
			best = lay
			best_texels = texels
	return best


## The frame counts of `atlas_strips`' list, for `paged_layout`: 1 for a missing strip.
static func atlas_frames(all: Array[Dictionary]) -> Array[int]:
	var out: Array[int] = []
	for e in all:
		out.append(1 if e.is_empty() else maxi(int(e["anim"]), 1))
	return out


## The strips a batch packs, in atlas order: the main entries, then (with `strips`) three an entry, its atk, hit and
## die strips, {} for one it has not got.
static func atlas_strips(entries: Array[Dictionary], strips: bool) -> Array[Dictionary]:
	var all: Array[Dictionary] = entries.duplicate()
	if strips:
		for e in entries:
			for suffix in ["atk", "hit", "die"]:
				if e.has(suffix):
					all.append({"tex": e[suffix], "anim": int(e[suffix + "_n"]), "scale": e["scale"], "fps": e["fps"]})
				else:
					all.append({})
	return all


## The sizes `layout` packs for `atlas_strips`' list: each strip's in texels, none for a missing one.
static func atlas_sizes(all: Array[Dictionary]) -> Array[Vector2i]:
	var sizes: Array[Vector2i] = []
	for e in all:
		if e.is_empty():
			sizes.append(Vector2i.ZERO)
		else:
			var t: Texture2D = e["tex"]
			sizes.append(Vector2i(t.get_width(), t.get_height()))
	return sizes


## One figure's sixteen floats as RealmLink writes them (draw.rs `put_state`): standing at `at`, atlas entry
## `entry`, walking in place when `bob` is over 0 (its phase). For a test card; the game's figures come from the link.
static func figure(at: Vector2, entry: int, faces_left: bool, bob: int, state: int = 0, age: int = 0) -> PackedFloat32Array:
	var sx: float = -1.0 if faces_left else 1.0
	return PackedFloat32Array([sx, 0.0, 0.0, at.x, 0.0, 1.0, 0.0, at.y, 1.0, 1.0, 1.0, 1.0,
		0.0, 0.0, float(entry + STATE_STEP * state), float(bob + BOB_STEP * age)])


## The entries that are seen through (`veil` under 1: a ghost), for figures.gdshader `veils`: (entry, how solid) each,
## at most VEILS of them (more is an error said aloud: the rest are drawn solid).
static func veils_of(entries: Array[Dictionary]) -> PackedVector4Array:
	var out := PackedVector4Array()
	out.resize(VEILS)
	var n: int = 0
	for i in entries.size():
		var v: float = float(entries[i].get("veil", 1.0))
		if entries[i].is_empty() or v >= 1.0:
			continue
		if n >= VEILS:
			push_error("RealmBatch: more than %d kinds are seen through; entry %d is drawn solid" % [VEILS, i])
			continue
		out[n] = Vector4(float(i), v, 0.0, 0.0)
		n += 1
	return out


## `entries` are the pictures in atlas order (the numbers RealmLink writes), each a Dictionary: `tex` (a
## picture, or a strip of `anim` frames side by side), `anim` (frames in the strip, 1 for a still picture) and
## `scale` (the size it is drawn at: 0.5 for a strip with 2 texture px per world px), `fps` (frames a second, 8), `hover` (px a floating kind is drawn above its spot, 0), `veil` (how solid, 1). `z` is the draw layer.
## The atlas is pages of shelves (see `paged_layout`), layers of one texture array, no side over PAGE_SIDE: more
## kinds add pages (tests/field_test.gd packs the real list and prints the pages and the room left). The strips' places
## are in a float texture (`table`, a row a strip), so their number is not held to a uniform array's MAX_FRAMES. `bob_stills`: a
## moving figure with a still picture bobs (the players' batch); the monsters' does not.
## `strips`: also pack each entry's `atk`, `hit` and `die` strips (`atk_n` etc. frames) as extra entries after the
## main ones, entry `entries.size() + 3 * kind + (0 atk, 1 hit, 2 die)`, where the shader finds them by the
## instance's state; a missing strip is an entry of anims 0 (the shader falls back to the walk strip).
## `bars`: draw health bars over the hurt and the ranked (draw.rs `with_bar`), from the same buffers.
func _init(parent: Node, entries: Array[Dictionary], z: int, bob_stills: bool = true, strips: bool = false, bars: bool = false) -> void:
	var cell := Vector2i.ZERO
	var all: Array[Dictionary] = atlas_strips(entries, strips)
	var sizes: Array[Vector2i] = atlas_sizes(all)
	for i in all.size():
		if not all[i].is_empty():
			cell = cell.max(Vector2i(sizes[i].x / int(all[i]["anim"]), sizes[i].y))
	var lay: Dictionary = best_paged_layout(sizes, atlas_frames(all))
	atlas_size = lay["size"]
	pages = int(lay["pages"])
	strip_count = all.size()
	if not bool(lay["fits"]):
		# Said aloud here, because the failure itself is silent: the driver refuses the texture and draws black boxes.
		push_error("RealmBatch: a frame of the %d strips does not fit a %d px page (pages %d x %d px)" % [sizes.size(), PAGE_SIDE, atlas_size.x, atlas_size.y])
	if all.size() > ATLAS_SIDE_MAX:
		push_error("RealmBatch: %d strips are more rows than the table texture takes (%d)" % [all.size(), ATLAS_SIDE_MAX])
	var places: Array[Vector2i] = []
	places.assign(lay["at"])
	var page_of: PackedInt32Array = lay["page"]
	var cols: PackedInt32Array = lay["cols"]
	var imgs: Array[Image] = []
	for p in pages:
		imgs.append(Image.create_empty(atlas_size.x, atlas_size.y, false, Image.FORMAT_RGBA8))
	# Per strip, for the bars (main entries only: they read the first STATE_STEP rows).
	var rects := PackedVector4Array()
	rects.resize(MAX_FRAMES)
	var anims := PackedFloat32Array()
	anims.resize(all.size())
	var scales := PackedFloat32Array()
	scales.resize(all.size())
	var rates := PackedFloat32Array()
	rates.resize(all.size())
	scales.fill(1.0)
	rates.fill(FieldArt.WALK_FPS)
	anims.fill(0.0 if strips else 1.0)
	for i in mini(entries.size(), all.size()):
		anims[i] = 1.0
	# The shader's table (figures.gdshader `table`): a row a strip; texel 0 its first frame's top left on its page and
	# a frame's size, texel 1 (frames, scale, fps, hover), texel 2 (page, frames a row, 0, 0). A strip with no
	# picture keeps a frame size of 0 (the shader falls back to the walk strip).
	var table := PackedFloat32Array()
	table.resize(maxi(all.size(), 1) * 3 * 4)
	for i in all.size():
		var o: int = i * 12
		if all[i].is_empty():
			table[o + 4] = anims[i]
			table[o + 5] = 1.0
			table[o + 6] = FieldArt.WALK_FPS
			continue
		var src: Image = (all[i]["tex"] as Texture2D).get_image()
		src.convert(Image.FORMAT_RGBA8)
		var n: int = int(all[i]["anim"])
		var fw: int = src.get_width() / n
		var fh: int = src.get_height()
		var at: Vector2i = places[i]
		var c: int = cols[i]
		# Frame by frame, in rows of `c` (a strip wider than a page wraps; a narrower one is one row, as before).
		for f in n:
			imgs[page_of[i]].blit_rect(src, Rect2i(f * fw, 0, fw, fh), at + Vector2i((f % c) * fw, (f / c) * fh))
		anims[i] = float(n)
		scales[i] = float(all[i]["scale"])
		rates[i] = float(all[i].get("fps", FieldArt.WALK_FPS))
		if i < MAX_FRAMES:
			rects[i] = Vector4(at.x, at.y, fw, fh)
		table[o] = at.x
		table[o + 1] = at.y
		table[o + 2] = fw
		table[o + 3] = fh
		table[o + 4] = anims[i]
		table[o + 5] = scales[i]
		table[o + 6] = rates[i]
		table[o + 7] = float(all[i].get("hover", 0.0))
		table[o + 8] = page_of[i]
		table[o + 9] = c
	for img in imgs:
		img.generate_mipmaps()
	var quad := QuadMesh.new()
	quad.size = Vector2(cell)
	# The figure's feet at the instance's position: the quad sits above it (the shader shrinks it to each picture).
	quad.center_offset = Vector3(0.0, -cell.y / 2.0, 0.0)
	material.shader = SHADER
	material.set_shader_parameter("bob_stills", 1.0 if bob_stills else 0.0)
	material.set_shader_parameter("cell", Vector2(cell))
	material.set_shader_parameter("atlas", Vector2(atlas_size))
	material.set_shader_parameter("extra_base", entries.size() if strips else 0)
	material.set_shader_parameter("strip_count", maxi(all.size(), 1))
	_table = table
	var table_img := Image.create_from_data(3, maxi(all.size(), 1), false, Image.FORMAT_RGBAF, table.to_byte_array())
	material.set_shader_parameter("table", ImageTexture.create_from_image(table_img))
	var paged := Texture2DArray.new()
	paged.create_from_images(imgs)
	material.set_shader_parameter("pages", paged)
	# One vec4 an entry (frames, scale, fps, hover px) for the shadows and bars, which read only the main entries.
	var info := PackedVector4Array()
	info.resize(MAX_FRAMES)
	for i in mini(all.size(), MAX_FRAMES):
		info[i] = Vector4(anims[i], scales[i], rates[i], float(all[i].get("hover", 0.0)))
	material.set_shader_parameter("veils", veils_of(entries))
	# Every batch has the blob layer now: contact shadows under grounded figures, full ones under the floating.
	var floats: bool = true
	if floats:
		# The same MultiMesh buffers drawn again one layer lower by a shader that squashes the quad to a blob at the feet.
		shadow_material = ShaderMaterial.new()
		shadow_material.shader = SHADOW_SHADER
		shadow_material.set_shader_parameter("info", info)
	material.set_shader_parameter("bars", 1.0 if bars else 0.0)
	if bars:
		bar_material = ShaderMaterial.new()
		bar_material.shader = BAR_SHADER
		bar_material.set_shader_parameter("cell", Vector2(cell))
		bar_material.set_shader_parameter("rects", rects)
		bar_material.set_shader_parameter("info", info)
	for k in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_2D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = quad
		var node := MultiMeshInstance2D.new()
		node.multimesh = mm
		node.material = material
		node.z_index = z
		node.visible = k == _front
		parent.add_child(node)
		RenderingServer.canvas_item_set_custom_rect(node.get_canvas_item(), true, FIELD_RECT)
		_nodes.append(node)
		if floats:
			var sh := MultiMeshInstance2D.new()
			sh.multimesh = mm
			sh.material = shadow_material
			sh.z_index = z - 1
			sh.visible = k == _front
			parent.add_child(sh)
			RenderingServer.canvas_item_set_custom_rect(sh.get_canvas_item(), true, FIELD_RECT)
			_shadows.append(sh)
	# The bars after both figure nodes, so every bar is drawn over every figure of the batch.
	for k in (2 if bars else 0):
		var bm := MultiMesh.new()
		bm.transform_format = MultiMesh.TRANSFORM_2D
		bm.use_colors = true
		bm.use_custom_data = true
		bm.mesh = quad
		var bn := MultiMeshInstance2D.new()
		bn.multimesh = bm
		bn.material = bar_material
		bn.z_index = z
		bn.visible = false
		parent.add_child(bn)
		RenderingServer.canvas_item_set_custom_rect(bn.get_canvas_item(), true, FIELD_RECT)
		_bars.append(bn)


## Strip `i`'s row of the shader's table: its first frame's top left on its page and a frame's size, in texels.
func strip_rect(i: int) -> Vector4:
	return _table_texel(i, 0)


## Strip `i`'s (frames, scale, fps, hover).
func strip_info(i: int) -> Vector4:
	return _table_texel(i, 1)


## Strip `i`'s (page, frames a row, 0, 0).
func strip_place(i: int) -> Vector4:
	return _table_texel(i, 2)


func _table_texel(i: int, k: int) -> Vector4:
	var o: int = (i * 3 + k) * 4
	if i < 0 or o + 3 >= _table.size():
		return Vector4.ZERO
	return Vector4(_table[o], _table[o + 1], _table[o + 2], _table[o + 3])


## Takes a buffer from RealmLink (`monster_buffer` or `player_buffer`).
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
	if not _shadows.is_empty():
		_shadows[back].visible = true
		_shadows[_front].visible = false
	_front = back


## Takes the bars' buffer (RealmLink.bar_buffer: the same 16 floats a figure as `fill`'s, only the barred ones).
func fill_bars(buf: PackedFloat32Array) -> void:
	if _bars.is_empty():
		return
	var back: int = 1 - _bar_front
	var mm: MultiMesh = _bars[back].multimesh
	bar_count = buf.size() / STRIDE
	if bar_count > _bar_caps[back]:
		_bar_caps[back] = maxi(bar_count + bar_count / 2, 64)
		mm.instance_count = _bar_caps[back]
	if bar_count > 0:
		buf.resize(_bar_caps[back] * STRIDE)
		mm.buffer = buf
	mm.visible_instance_count = bar_count
	_bars[back].visible = _bars_on
	_bars[_bar_front].visible = false
	_bar_front = back


## 0 at a tick's arrival to 1 a tick later: how far each figure has glided from its previous position.
func set_blend(a: float) -> void:
	material.set_shader_parameter("blend", a)
	if shadow_material != null:
		shadow_material.set_shader_parameter("blend", a)
	if bar_material != null:
		bar_material.set_shader_parameter("blend", a)


## Health bars on or off (a hidden node costs nothing); `every` draws one on every figure of the bar buffer, even
## a whole one (the bench feeds it the whole monster buffer for the worst case).
func set_bars(on: bool, every: bool = false) -> void:
	_bars_on = on
	if bar_material == null:
		return
	bar_material.set_shader_parameter("all_bars", 1.0 if every else 0.0)
	for k in _bars.size():
		_bars[k].visible = on and k == _bar_front


## Nearest texels when a picture's texel covers at least a screen pixel, smoothed (mipmaps) when smaller.
## The figures' edge (figures.gdshader `outline`): on by default; off for the bench's worst case.
func set_outline(on: bool) -> void:
	if material != null:
		material.set_shader_parameter("outline", 1.0 if on else 0.0)


func set_smooth(smooth: bool) -> void:
	# The pages are a texture array the shader reads itself (figures.gdshader `pages`), so the filter is a uniform.
	material.set_shader_parameter("smoothed", 1.0 if smooth else 0.0)
	for node in _nodes:
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if smooth else CanvasItem.TEXTURE_FILTER_NEAREST
