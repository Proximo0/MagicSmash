class_name UiArt
extends RefCounted
## The shell's pictures, loaded by file name from realm/client/art/ like the field's (field_art.gd): drop
## `ui_<name>.png` in and it replaces the flat stand-in drawn here. Names in use:
##   ui_card_<class>.png   a hero's card face (no caller asks for it now)
##   ui_town_board.png, ui_town_brazier.png   the street's board and a fire to sit at, in the flat places
##   ui_village_<id>.png   the first town's buildings and things (VillageView draws them where Village says)
##   ui_item_<slot>_<variant>.png  an item's icon by gear slot and kind (item_weapon_mace, item_head_helm ...), 32 px;
##                         ui_item_<slot>.png is the fallback. Rebuild: tools/char3d/icons.txt
##   ui_stack_<kind>.png   a stack's icon: coin, embers, potion[_0..5], gem[_<kind>_<quality 1..5>], material[_1..6], trophy, page, card, key
##   ui_slot_<slot>.png, ui_stat_<stat>.png, ui_life_<skill>.png  an empty slot, an attribute, a life skill (32 px);
##   ui_skill_<name>.png   a skill's action tile (32 px);
##   ui_glyph_<name>.png   a button's or a tab's mark (16 px). Rebuild both: tools/char3d/ui_glyphs.py
##   ui_ground.png         the town's ground tile
## Heroes in town use the field's hero pictures, composed in each one's look (FieldArt.hero_entry, HeroLooks).

const DIR: String = "res://art/"
const SIZE: int = 48

static var _cache: Dictionary = {}
static var misses: Dictionary = {}
static var _heroes: Dictionary = {}
static var _hero_span: float = 0.0


static func has_file(name: String) -> bool:
	return ResourceLoader.exists("%sui_%s.png" % [DIR, name])


## A picture by name: the file when it is there, else a flat stand-in of `size` px with a rune on it.
static func texture(name: String, size: int = SIZE, tint: Color = Color(0.5, 0.2, 0.2)) -> Texture2D:
	var key: String = "%s/%d" % [name, size]
	if _cache.has(key):
		return _cache[key]
	var t: Texture2D = null
	if has_file(name):
		t = load("%sui_%s.png" % [DIR, name]) as Texture2D
	if t == null:
		misses[name] = true
		t = _stand_in(name, size, tint)
	_cache[key] = t
	return t


static func _stand_in(name: String, size: int, tint: Color) -> Texture2D:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var h: int = name.hash()
	var base: Color = tint
	if tint == Color(0.5, 0.2, 0.2):
		base = Color.from_hsv(float(h & 0xFF) / 255.0, 0.35, 0.42)
	img.fill(base.darkened(0.45))
	var m: int = maxi(2, size / 12)
	for x in size:
		for y in size:
			if x < m or y < m or x >= size - m or y >= size - m:
				img.set_pixel(x, y, base.lightened(0.25))
	# A rune from the name, in strokes of whole pixels.
	var r: Array = UiKit.RUNES[absi(h) % UiKit.RUNES.size()]
	for seg in r:
		var s: Array = seg
		var a := Vector2(float(s[0]), float(s[1])) * (size - 4 * m) + Vector2(2 * m, 2 * m)
		var b := Vector2(float(s[2]), float(s[3])) * (size - 4 * m) + Vector2(2 * m, 2 * m)
		var n: int = int(a.distance_to(b)) + 1
		for i in n + 1:
			var p: Vector2 = a.lerp(b, float(i) / maxf(n, 1))
			for dx in 2:
				for dy in 2:
					var px: int = clampi(int(p.x) + dx, 0, size - 1)
					var py: int = clampi(int(p.y) + dy, 0, size - 1)
					img.set_pixel(px, py, base.lightened(0.6))
	return ImageTexture.create_from_image(img)


## An icon for an item: ui_item_<slot>_<variant>.png by its base (a mace, a cleaver), else ui_item_<slot>.png, else
## the flat stand-in. The rarity frame is drawn here behind the picture, not baked into the file.
static func item_icon(gear_slot: int, rarity: int, size: int = 32, base: int = -1) -> Texture2D:
	var sl: int = clampi(gear_slot, 0, 5)
	var slot_name: String = GameNames.SLOTS[sl].to_lower()
	var names: Array[String] = []
	if base >= 0 and base / 100 == sl:
		var variants: Array = GameNames.GEAR_VARIANTS[sl]
		if base % 10 < variants.size():
			names.append("item_%s_%s" % [slot_name, String(variants[base % 10]).to_lower().replace(" ", "_")])
	names.append("item_" + slot_name)
	var col: Color = GameNames.rarity_colour(rarity)
	for n in names:
		if has_file(n):
			return _icon(n, size, col)
	return texture(names[names.size() - 1], size, col.darkened(0.35))


## A picture file as an icon on the shell's pixel grid, over a rarity-tinted tile with a 1 px border when `frame.a` is
## not 0. Never resampled between grids (14 Dec 2026, Curtis asked for crisp icons; a 32 px picture Lanczos-shrunk
## to 22 or 30 px smears its pixels): a box of 28 px or more gets the 32 px picture as drawn, a smaller box a 16 px
## half (each 2 x 2 block its opaque pixels' mean). Draw it with `draw_icon`, which keeps whole pixels.
static func _icon(name: String, size: int, frame: Color) -> Texture2D:
	var n: int = 32 if size >= 28 else 16
	var key: String = "ico/%s/%d/%s" % [name, n, frame.to_html()]
	if _cache.has(key):
		return _cache[key]
	var img: Image = (load("%sui_%s.png" % [DIR, name]) as Texture2D).get_image()
	img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	# A picture drawn at 16 already (ui_skill16_*) is used as it is; any other is a 32 px picture.
	if img.get_width() != 32 and img.get_width() != n:
		img.resize(32, 32, Image.INTERPOLATE_NEAREST)
	if n == 16 and img.get_width() == 32:
		img = half(img)
	if frame.a > 0.0:
		var bg := Image.create(n, n, false, Image.FORMAT_RGBA8)
		bg.fill(frame.darkened(0.72))
		# A soft light from the top left on the tile, as the pictures are lit.
		for i in n:
			bg.set_pixel(i, 1, frame.darkened(0.55))
			bg.set_pixel(1, i, frame.darkened(0.55))
		for i in n:
			for e in [0, n - 1]:
				bg.set_pixel(i, e, frame)
				bg.set_pixel(e, i, frame)
		bg.blend_rect(img, Rect2i(0, 0, n, n), Vector2i.ZERO)
		img = bg
	var t: Texture2D = ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


## A picture at half its size on whole pixels: a 2 x 2 block is drawn when two or more of its pixels are, in the
## mean colour of those.
static func half(img: Image) -> Image:
	var w: int = img.get_width() / 2
	var h: int = img.get_height() / 2
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var sum := Color(0, 0, 0, 0)
			var n: int = 0
			for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var c: Color = img.get_pixel(x * 2 + d.x, y * 2 + d.y)
				if c.a > 0.5:
					sum += c
					n += 1
			if n >= 2:
				out.set_pixel(x, y, Color(sum.r / n, sum.g / n, sum.b / n, 1.0))
	return out


## Draws an icon in `r` on whole pixels: at the largest whole multiple of its own size that fits (at least 1),
## centred. Every icon goes through here, so none is ever stretched between pixel grids.
static func draw_icon(ci: CanvasItem, tex: Texture2D, r: Rect2, modulate: Color = Color.WHITE) -> void:
	if tex == null:
		return
	var side: float = tex.get_size().x
	var k: int = maxi(1, int(floorf(minf(r.size.x, r.size.y) / side)))
	var sz: Vector2 = tex.get_size() * k
	ci.draw_texture_rect(tex, Rect2((r.position + (r.size - sz) / 2.0).round(), sz), false, modulate)


## A skill's action tile (ui_skill_<name>.png: "HOLY BURST" is skill_holy_burst), at 32 or the 16 px half.
static func skill_icon(name: String, size: int = 32) -> Texture2D:
	var n: String = name.to_lower().replace(" ", "_")
	# Under 28 px: the tile drawn again at 16 (tools/char3d/ui_glyphs.py), crisper than a halved one.
	if size < 28 and has_file("skill16_" + n):
		return named_icon("skill16_" + n, size)
	return named_icon("skill_" + n, size)


## A small mark of the shell's own (ui_glyph_<name>.png, 16 px, tools/char3d/ui_glyphs.py): buttons and tabs.
static func glyph(name: String) -> Texture2D:
	return texture("glyph_" + name, 16) if has_file("glyph_" + name) else null


## An empty slot's shape (ui_slot_<weapon|head|body|hands|feet|charm|belt>.png), a stat's or a life skill's icon
## (ui_stat_<stat>.png, ui_life_<skill>.png), at 32 or as the 16 px half for a box under 28 px.
static func named_icon(name: String, size: int = 32) -> Texture2D:
	return _icon(name, size, Color(0, 0, 0, 0)) if has_file(name) else null


## An icon for a stack kind: by kind where there is a picture (potion, field material, trophy, a gem by its kind and
## quality: each cut has its own shape and each quality its size), else the group's, else the flat stand-in.
static func stack_icon(kind: int, size: int = 32) -> Texture2D:
	# What the life skills make wears its own picture (LifeNames says which).
	var life: String = LifeNames.icon_name(kind)
	if not life.is_empty() and has_file("stack_" + life):
		return _icon("stack_" + life, size, Color(0, 0, 0, 0))
	var n: String = "coin"
	var specific: String = ""
	var col: Color = UiKit.GOLD_DIM
	if kind >= 100 and kind < 200:
		n = "potion"
		specific = "potion_%d" % (kind - 100)
		col = Color(0.5, 0.15, 0.2)
	elif kind >= 1000 and kind < 2000:
		n = "embers" if kind == 1000 else "material"
		if kind >= 1001 and kind <= 1006:
			specific = "material_%d" % (kind - 1000)
		elif kind >= 1010 and kind < 1018:
			n = "trophy"
		col = Color(0.7, 0.3, 0.1)
	elif kind >= 2000 and kind < 3000:
		n = "gem"
		var gem: int = (kind - 2000) / 10
		if gem < GameNames.GEMS.size():
			specific = "gem_%s_%d" % [GameNames.GEMS[gem].to_lower(), clampi((kind - 2000) % 10, 1, GameNames.GEM_QUALITIES.size())]
		col = GameNames.socket_colour(kind).darkened(0.3)
	elif kind >= 3000 and kind < 4000:
		n = "key"
	elif kind >= 4000 and kind < 5000:
		n = "page"
		col = Color(0.55, 0.5, 0.35)
	elif kind >= 5000:
		n = "card"
		col = Color(0.45, 0.25, 0.5)
	for name in [specific, n]:
		if not name.is_empty() and has_file("stack_" + name):
			return _icon("stack_" + name, size, Color(0, 0, 0, 0))
	return texture("stack_" + n, size, col)


## A hero's portrait: [the frame she stands in, composed in `look` (HeroLooks); the painted part of that frame in her
## race and class's own look]. The part is the same for every look of a hero, so her feet and her middle stay where
## they are whatever hair or cloak she wears (those may reach past it).
## The frames carry wide empty margins (room for a swing), so a portrait fitted to the whole frame came out a third
## of its box; the crop is the frame's painted pixels, found once.
static func hero_picture(cls: int, race: int, look: int = 0) -> Array:
	var c: int = clampi(cls, 0, FieldArt.CLASSES.size() - 1)
	var r: int = clampi(race, 0, FieldArt.RACES.size() - 1)
	var key: int = c * 16 + r
	if not _heroes.has(key):
		var own: Dictionary = FieldArt.hero_entry(c, r)
		var t: Texture2D = own.get("still", null)
		_heroes[key] = figure_rect(t, Rect2(Vector2.ZERO, t.get_size())) if t != null else Rect2(0, 0, 1, 1)
	var e: Dictionary = FieldArt.hero_entry(c, r, look)
	return [e.get("still", null), _heroes[key]]


## The longest side of any hero's figure (texture px), found once: every portrait is drawn at `box` over this, so
## the heroes keep one scale beside each other (a dwarf is shorter than an orc, a mage's staff is not what sets her
## size) and the tallest still fits her box.
static func hero_span() -> float:
	if _hero_span <= 0.0:
		for cls in range(1, FieldArt.CLASSES.size()):
			for race in FieldArt.RACES.size():
				var used: Rect2 = hero_picture(cls, race)[1]
				_hero_span = maxf(_hero_span, maxf(used.size.x, used.size.y))
		_hero_span = maxf(_hero_span, 1.0)
	return _hero_span


## Where a portrait's figure is drawn for a box `box` px a side centred at `at`: at the heroes' one scale
## (`hero_span`), centred across the box, her feet on the box's bottom edge. Every portrait in the same slots
## stands on the same line (12 Dec 2026: each was fitted and centred by its own painted pixels, so a wide archer
## came out huge and floating, a mage small under her staff).
static func hero_rect(used: Rect2, at: Vector2, box: float) -> Rect2:
	var k: float = box / hero_span()
	var sz: Vector2 = used.size * k
	return Rect2(Vector2(at.x - sz.x / 2.0, at.y + box / 2.0 - sz.y).round(), sz.round())


## The painted part of `region` in `tex` (the whole region when the picture cannot be read or is empty).
static func figure_rect(tex: Texture2D, region: Rect2) -> Rect2:
	var img: Image = tex.get_image() if tex != null else null
	if img == null or img.is_empty():
		return region
	if img.is_compressed() and img.decompress() != OK:
		return region
	var used: Rect2i = img.get_region(Rect2i(region)).get_used_rect()
	if used.size.x < 2 or used.size.y < 2:
		return region
	return Rect2(region.position + Vector2(used.position), Vector2(used.size))


## Draws a hero's portrait in a box `box` px a side centred at `at` (`hero_rect`: one scale for every hero, centred,
## feet on the box's bottom edge), in her look: her hair, face, skin, colours and cloak, and nothing else on her.
static func draw_hero(ci: CanvasItem, cls: int, race: int, at: Vector2, box: float, look: int = 0, flip: bool = false) -> void:
	var p: Array = hero_picture(cls, race, look)
	var tex: Texture2D = p[0]
	if tex == null:
		return
	var used: Rect2 = p[1]
	var dst: Rect2 = hero_rect(used, at, box)
	var k: float = box / hero_span()
	# The whole frame, placed so that the figure's own part lands on `dst`.
	var full := Rect2((dst.position - used.position * k).round(), (Vector2(tex.get_size()) * k).round())
	if flip:
		ci.draw_set_transform(Vector2(at.x * 2.0, 0), 0.0, Vector2(-1, 1))
		ci.draw_texture_rect(tex, full, false)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		ci.draw_texture_rect(tex, full, false)
