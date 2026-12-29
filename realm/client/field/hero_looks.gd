class_name HeroLooks
extends RefCounted
## Heroes in their looks (rules 2, looks): the hair, face, skin, colours and cloak a player chose at creation, drawn.
## Heroes of one race and class are told apart by these and by nothing else (no marks, rings or badges).
##
## The pictures are index pictures made by tools/char3d/looks_post.py (a pixel is a palette row and a tone, not a
## colour) and are never drawn as they are:
##   hero_<race>_<class>_<strip>.png  her body in her class's outfit, no head, no cloak (strips: walk atk hit die
##                                    and one per emote); hero_<race>_<class>.png the one frame she stands in
##   hero_<race>_<class>_walk.json    frames, fps, scale, and `look`: six ints a frame of each strip (where the head
##                                    tile and the cloak tile go, and which way each is turned)
##   hero_<race>_parts.png            the race's head tiles: a column a turn, a row the bare head, then each hair,
##                                    each face, each class's headgear
##   hero_<race>_cloaks.png           its cloak tiles: a column a turn, a row a cloak
##   hero_palette.png                 8 tones a row; hero_looks.json the tile sizes and the names of every choice
## `entry` gives a hero's strips in her look as textures (the town, the lists, the builder, the field's own hero),
## composed by RealmLooks.bake (realm/godot/src/looks.rs); the field's other heroes are composed per pixel by
## figures_hero.gdshader from the same pictures (HeroBatch), so a field of 300 looks costs one atlas.
## A look is the u32 the gateway keeps (realm/core/src/looks.rs); a value from before looks draws as the race and
## class's own.

const DIR: String = "res://art"
## The strips of a hero, in the hero shader's order (its states): the walk, the three of a fight, then the emotes
## (TownEmotes.NAMES), then the frame she stands in.
const FIGHT: Array[String] = ["walk", "atk", "hit", "die"]
const IDLE: String = "idle"
## A figure's feet are the opaque pixels in its lowest this many rows (`foot_dx`).
const FOOT_ROWS: int = 4
## A look's choices in RealmLooks.fields order.
const HAIR: int = 0
const HAIR_COLOUR: int = 1
const SKIN: int = 2
const FACE: int = 3
const BARE_HEAD: int = 4
const CLOAK: int = 5
const CLOAK_COLOUR: int = 6
const FIRST: int = 7
const SECOND: int = 8
## Composed heroes kept (a town's worth); past it, those not drawn for KEEP_S are dropped.
const KEEP: int = 160
const KEEP_S: float = 20.0

static var _info: Dictionary = {}
static var _palette: PackedByteArray = PackedByteArray()
static var _parts: Dictionary = {}
static var _raw: Dictionary = {}
static var _sides: Dictionary = {}
static var _entries: Dictionary = {}
static var _gear: Dictionary = {}
## Set layers and weapon layers a frame at most (gear_post.py: 5 sets; realm_core::tables::MAX_ARMS weapons).
const GEAR_LAYERS: int = 9


## hero_looks.json: `tile` and `cloak_tile` (px), `buckets`, `rows`, the names of the choices (`hairs`, `faces`,
## `cloaks`, `skins` by race, `hair_colours`, `dyes`), `gear` by race (1 where the class's headgear is drawn).
## Empty when the looks art is not there.
static func info() -> Dictionary:
	if _info.is_empty():
		var path: String = DIR + "/hero_looks.json"
		if FileAccess.file_exists(path):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary:
				_info = d
	return _info


## Every strip name, in the hero shader's order.
static func strip_names() -> Array[String]:
	var out: Array[String] = FIGHT.duplicate()
	out.append_array(TownEmotes.NAMES)
	out.append(IDLE)
	return out


static func _bytes(path: String) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var img: Image = (load(path) as Texture2D).get_image()
	if img == null:
		return {}
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return {"px": img.get_data(), "size": img.get_size(), "image": img}


## The palette picture's bytes (RGBA8, 8 x 544: the worn armour tiers past row 256).
static func palette() -> PackedByteArray:
	if _palette.is_empty():
		_palette = _bytes(DIR + "/hero_palette.png").get("px", PackedByteArray())
	return _palette


static func palette_image() -> Image:
	return _bytes(DIR + "/hero_palette.png").get("image", null)


## A race's head and cloak tiles: {heads, heads_size, heads_image, cloaks, cloaks_size, cloaks_image}; {} when missing.
static func parts(race: int) -> Dictionary:
	if not _parts.has(race):
		var name: String = FieldArt.RACES[clampi(race, 0, FieldArt.RACES.size() - 1)]
		var h: Dictionary = _bytes("%s/hero_%s_parts.png" % [DIR, name])
		var c: Dictionary = _bytes("%s/hero_%s_cloaks.png" % [DIR, name])
		_parts[race] = {} if h.is_empty() or c.is_empty() else {
			"heads": h["px"], "heads_size": h["size"], "heads_image": h["image"],
			"cloaks": c["px"], "cloaks_size": c["size"], "cloaks_image": c["image"]}
	return _parts[race]


static func _key(cls: int, race: int) -> String:
	return "hero_%s_%s" % [FieldArt.RACES[clampi(race, 0, FieldArt.RACES.size() - 1)], FieldArt.CLASSES[clampi(cls, 0, FieldArt.CLASSES.size() - 1)]]


## A hero's sidecar (hero_<race>_<class>_walk.json), {} when missing.
static func side(cls: int, race: int) -> Dictionary:
	var key: String = _key(cls, race)
	if not _sides.has(key):
		var d: Variant = null
		var path: String = "%s/%s_walk.json" % [DIR, key]
		if FileAccess.file_exists(path):
			d = JSON.parse_string(FileAccess.get_file_as_string(path))
		_sides[key] = d if d is Dictionary else {}
	return _sides[key]


## One index strip of a hero as it is on disk: {px, size, image, frames, marks (six ints a frame)}; {} when she has
## no such strip.
static func raw(cls: int, race: int, strip: String) -> Dictionary:
	var key: String = _key(cls, race)
	var k: String = key + ":" + strip
	if not _raw.has(k):
		var s: Dictionary = side(cls, race)
		var marks: Array = (s.get("look", {}) as Dictionary).get(strip, [])
		var d: Dictionary = {}
		if marks.size() >= 6:
			d = _bytes("%s/%s.png" % [DIR, key if strip == IDLE else key + "_" + strip])
		if not d.is_empty():
			d["frames"] = marks.size() / 6
			d["marks"] = PackedInt32Array(marks)
			if (d["size"] as Vector2i).x % int(d["frames"]) != 0:
				d = {}
		_raw[k] = d
	return _raw[k]


## What a hero can wear laid on her body (tools/char3d/gear_post.py): {image, size, px, sets, arms, strips: {strip:
## [[[x, y, w, h, dx, dy] a layer] a frame]}}; {} for a hero whose strips still carry her class's own outfit and weapon.
static func gear(cls: int, race: int) -> Dictionary:
	var key: String = _key(cls, race)
	if not _gear.has(key):
		var d: Dictionary = {}
		var path: String = "%s/%s_gear.json" % [DIR, key]
		if FileAccess.file_exists(path):
			var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			var img: Dictionary = _bytes("%s/%s_gear.png" % [DIR, key])
			if j is Dictionary and not img.is_empty():
				var lay: Array = (j as Dictionary).get("layers", [0, 0])
				d = img
				d["sets"] = int(lay[0])
				d["arms"] = int(lay[1])
				d["strips"] = (j as Dictionary).get("strips", {})
		_gear[key] = d
	return _gear[key]


## A strip's gear rects as RealmLooks.bake_geared takes them (six ints a layer a frame); empty without.
static func gear_rects(cls: int, race: int, strip: String) -> PackedInt32Array:
	var g: Dictionary = gear(cls, race)
	var out := PackedInt32Array()
	if g.is_empty() or not (g["strips"] as Dictionary).has(strip):
		return out
	for frame: Array in g["strips"][strip]:
		for r: Array in frame:
			for v in r:
				out.append(int(v))
	return out


## 1 when her race has her class's headgear drawn (a class with a bare head has none).
static func has_gear(cls: int, race: int) -> bool:
	var g: Array = (info().get("gear", {}) as Dictionary).get(FieldArt.RACES[clampi(race, 0, FieldArt.RACES.size() - 1)], [])
	return cls >= 0 and cls < g.size() and int(g[cls]) != 0


## One strip of a hero composed in her look; null when she has no such strip.
static func bake(cls: int, race: int, strip: String, look: int) -> ImageTexture:
	var r: Dictionary = raw(cls, race, strip)
	var p: Dictionary = parts(race)
	var i: Dictionary = info()
	if r.is_empty() or p.is_empty() or i.is_empty():
		return null
	var size: Vector2i = r["size"]
	var tile: Array = i["tile"]
	var ctile: Array = i["cloak_tile"]
	var spec := PackedInt32Array([size.x, size.y, int(r["frames"]), (p["heads_size"] as Vector2i).x, int(tile[0]), int(tile[1]),
		(p["cloaks_size"] as Vector2i).x, int(ctile[0]), int(ctile[1]), race, cls, 1 if has_gear(cls, race) else 0])
	var px: PackedByteArray
	var rects: PackedInt32Array = gear_rects(cls, race, strip)
	if rects.is_empty():
		px = RealmLooks.bake(r["px"], r["marks"], p["heads"], p["cloaks"], palette(), spec, look)
	else:
		var g: Dictionary = gear(cls, race)
		px = RealmLooks.bake_geared(r["px"], r["marks"], p["heads"], p["cloaks"], palette(), spec, look, g["px"], rects,
			PackedInt32Array([(g["size"] as Vector2i).x, int(g["sets"]), int(g["arms"])]))
	if px.size() != size.x * size.y * 4:
		return null
	return ImageTexture.create_from_image(Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, px))


## A hero's pictures in her look, in FieldArt's entry shape: {tex (her walk), anim, fps, scale, art, hover, veil,
## atk, atk_n, hit, hit_n, die, die_n, still (the frame she stands in), tall (field px she stands over her feet),
## look, cls, race}; her emote strips come from `emote`. {} when the looks art is missing. Kept, so it costs
## nothing to ask every frame.
static func entry(cls: int, race: int, look: int = 0) -> Dictionary:
	var shown: int = RealmLooks.shown(race, cls, look)
	var k: String = "%d:%d:%d" % [cls, race, shown]
	var now: float = Time.get_ticks_msec() / 1000.0
	if _entries.has(k):
		_entries[k]["used"] = now
		return _entries[k]
	var walk: ImageTexture = bake(cls, race, "walk", shown)
	if walk == null:
		return {}
	var s: Dictionary = side(cls, race)
	var e: Dictionary = {"tex": walk, "anim": int(raw(cls, race, "walk")["frames"]), "fps": float(s.get("fps", FieldArt.WALK_FPS)),
		"scale": float(s.get("scale", FieldArt.WALK_SCALE)), "art": "walk", "hover": 0.0, "veil": 1.0,
		"look": shown, "cls": cls, "race": race, "emotes": {}, "used": now}
	for strip in ["atk", "hit", "die"]:
		var t: ImageTexture = bake(cls, race, strip, shown)
		if t != null:
			e[strip] = t
			e[strip + "_n"] = int(raw(cls, race, strip)["frames"])
	var still: ImageTexture = bake(cls, race, IDLE, shown)
	e["still"] = still if still != null else walk
	# How tall she stands over her feet (field px), for what is drawn over her head: the frame's bottom edge is her feet.
	var img: Image = (e["still"] as ImageTexture).get_image()
	var used: Rect2i = img.get_used_rect()
	e["tall"] = float(img.get_height() - used.position.y) * float(e["scale"])
	# Where her feet stand across a frame (texture px from its middle; a staff or a cloak to one side moves them off
	# it): a figure is drawn that much the other way, so her feet are on her place and her shadow under them.
	e["still_dx"] = foot_dx(img, 1)
	# The clear rows under her feet in the walk strip (texture px): the pictures are cut with a margin, so the field
	# drops her figure by this much to stand her feet on her place and her shadow (15 Dec playtest: she floated).
	var walk_used: Rect2i = walk.get_image().get_used_rect()
	e["foot_pad"] = float(walk.get_height() - walk_used.end.y) if walk_used.has_area() else 0.0
	# The still's own clear rows (its frame is cut apart from the walk's): standing, she is drawn from it.
	e["still_pad"] = float(img.get_height() - used.end.y) if used.has_area() else e["foot_pad"]
	e["walk_dx"] = foot_dx(walk.get_image(), int(e["anim"]))
	if _entries.size() >= KEEP:
		for old: String in _entries.keys():
			if now - float(_entries[old]["used"]) > KEEP_S:
				_entries.erase(old)
	_entries[k] = e
	return e


## How far (texture px) the middle of a figure's feet stands right of its frame's middle, the mean over a strip of
## `frames` frames: the span of the opaque pixels in the lowest `FOOT_ROWS` rows that have any.
static func foot_dx(img: Image, frames: int) -> float:
	if img == null or frames < 1:
		return 0.0
	var fw: int = img.get_width() / frames
	var h: int = img.get_height()
	var sum: float = 0.0
	var n: int = 0
	for f in frames:
		var lo: int = fw
		var hi: int = -1
		var rows: int = 0
		var y: int = h - 1
		while y >= 0 and rows < FOOT_ROWS:
			var any: bool = false
			for x in fw:
				if img.get_pixel(f * fw + x, y).a > 0.0:
					any = true
					lo = mini(lo, x)
					hi = maxi(hi, x)
			if any or rows > 0:
				rows += 1
			y -= 1
		if hi >= lo:
			sum += (lo + hi + 1) / 2.0 - fw / 2.0
			n += 1
	return sum / n if n > 0 else 0.0


## An emote's strip of an entry (`entry`'s): [texture, frames], or [] when she has no such strip (the caller
## falls back to a pose). Composed the first time it is asked for.
static func emote(e: Dictionary, name: String) -> Array:
	if e.is_empty() or not e.has("emotes"):
		return []
	var have: Dictionary = e["emotes"]
	if not have.has(name):
		var t: ImageTexture = bake(int(e["cls"]), int(e["race"]), name, int(e["look"]))
		have[name] = [t, int(raw(int(e["cls"]), int(e["race"]), name)["frames"])] if t != null else []
	return have[name]


## The names of a choice's values, for the builder: `which` is a choice (HAIR ..), `race` for the skins.
static func names(which: int, race: int) -> Array[String]:
	var i: Dictionary = info()
	var out: Array[String] = []
	match which:
		HAIR:
			out.append("SHAVEN")
			for n: String in i.get("hairs", []):
				out.append(n.to_upper())
		FACE:
			out.append("BARE")
			for n: String in i.get("faces", []):
				out.append(n.to_upper())
		CLOAK:
			out.append("NONE")
			for n: String in i.get("cloaks", []):
				out.append(n.to_upper())
		SKIN:
			out.assign((i.get("skins", {}) as Dictionary).get(FieldArt.RACES[clampi(race, 0, FieldArt.RACES.size() - 1)], []))
		HAIR_COLOUR:
			out.assign(i.get("hair_colours", []))
		BARE_HEAD:
			out.assign(["WORN", "OFF"])
		_:
			out.assign(i.get("dyes", []))
	return out


## A palette colour for a swatch: `which` is HAIR_COLOUR, SKIN or a dye choice; the middle tone of its row.
static func swatch(which: int, race: int, value: int) -> Color:
	var lay: PackedInt32Array = RealmLooks.layout()
	var row: int = lay[2] + value
	if which == SKIN:
		row = lay[0] + race * 8 + value
	elif which == HAIR_COLOUR:
		row = lay[1] + value
	var pal: PackedByteArray = palette()
	var at: int = (row * lay[3] + 1) * 4
	if at + 3 >= pal.size():
		return Color.WHITE
	return Color8(pal[at], pal[at + 1], pal[at + 2])
