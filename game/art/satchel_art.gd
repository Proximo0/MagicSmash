class_name SatchelArt
extends RefCounted
## The satchel's own pictures (docs/content_list.md § 46), drawn from ASCII maps the way Sprites' are: an icon for each
## armour row of Loot.ITEMS, the ELIXIR's green flask and the NOVA FLASK's gold one, the small shield a kept piece
## shows on the HUD and the keepsake's gem. A piece, the shield and the gem have two layers: their material (H light,
## M mid, D dark) drawn in a colour given when drawn (the piece's tier, a keepsake's turning prism), and their fixed
## outline and trim. Drawing only; every texture is built once, on first use.

## The fixed colours (the outline is Sprites.OUTLINE); the material's three shades are these parts of the colour given.
const PALETTE := {
	"W": Color("fff6e0"), # a shine, a wing
	"w": Color("b8a8d8"), # a wing's shade
	"G": Color("4dfff0"), # a gem
	"g": Color("158f86"),
	"Y": Color("ffd94d"), # gold trim
	"y": Color("c48a10"),
	"b": Color("b7a98e"), # a cork
	"E": Color("8bff9e"), # the ELIXIR
	"e": Color("2f9e52"),
	"N": Color("ffd94d"), # the NOVA FLASK
	"n": Color("c48a10"),
	"c": Color("d8fff6"), # a flask's glass
}
const SHADES := {"H": 1.0, "M": 0.74, "D": 0.48}

## One map per armour row, by the row's key (Loot.ITEMS' first column): every map is ICON px square.
const ICON := 11
const PIECES := {
	"might": [ # GAUNTLETS OF TYR: a raised fist in plate, the thumb at its side, a gold band at the wrist
		"...KKKKK...",
		"..KHMHMHK..",
		"..KHMHMHDK.",
		".KKMMMMMDK.",
		"KHKMMMMMDK.",
		"KHHMMMMMDK.",
		".KMMMMMMDK.",
		"..KMMMMDK..",
		".KYYYYYYYK.",
		".KHMMMMMDK.",
		".KKKKKKKKK.",
	],
	"focus": [ # CIRCLET OF THOTH: a diadem, its gem raised in the middle
		"...........",
		".....K.....",
		"....KWK....",
		"...KGGgK...",
		"K..KGGgK..K",
		"KHK.KgK.KDK",
		"KHHKKKKKMDK",
		"KHMMHMHMMDK",
		".KDMMMMMDK.",
		"..KKKKKKK..",
		"...........",
	],
	"swift": [ # HERMES' SANDALS: a boot with a gold cuff and a white wing fanned back from the heel
		"...........",
		"W.W..KKKKK.",
		"WwWw.KYYYK.",
		".WwWwKMMDK.",
		"..WwwKHMDK.",
		"...WwKHMDK.",
		"....wKHMDKK",
		"....KHMMMDK",
		"...KHMMMMDK",
		"...KDDDDDDK",
		"...KKKKKKKK",
	],
	"vigor": [ # TROLL HIDE: a thick jerkin of hide, belted in gold
		"...........",
		".KKK...KKK.",
		"KHMMKKKMMDK",
		"KHMMMMMMMDK",
		".KHMMMMMDK.",
		".KHMHMMMDK.",
		".KHMMMMMDK.",
		".KYYYYYYYK.",
		".KHMMMMMDK.",
		".KDDDDDDDK.",
		".KKKKKKKKK.",
	],
	"ward": [ # AEGIS CLOAK: a cloak falling from a gold clasp, open down the middle
		"...........",
		"....KKK....",
		"...KYWYK...",
		"..KHKYKDK..",
		"..KHMKMDK..",
		".KHMMKMMDK.",
		".KHMMKMMDK.",
		"KHMMMKMMMDK",
		"KHMMMKMMMDK",
		"KDDMMKMMDDK",
		".KKKKKKKKK.",
	],
	"greed": [ # MISER'S RING: a band holding a gold stone
		"...........",
		"....KKK....",
		"...KYWYK...",
		"...KYYyK...",
		"..KKKyKKK..",
		".KHMK.KMDK.",
		"KHK.....KDK",
		"KHK.....KDK",
		"KMK.....KDK",
		".KMDK.KDDK.",
		"..KKKKKKK..",
	],
}
## The provisions' flasks (fixed colours), 7 x 9 as the potion's: the ELIXIR's green, the NOVA FLASK's gold.
const FLASKS := {
	"elixir": ["..KKK..", "..KbK..", "..KcK..", ".KKEKK.", "KEWEEeK", "KEEEEeK", "KEEEeeK", ".KEeeK.", "..KKK.."],
	"novas": ["..KKK..", "..KbK..", "..KcK..", ".KKNKK.", "KNWNNnK", "KNNWNnK", "KNNNnnK", ".KNnnK.", "..KKK.."],
}
## The HUD's marks, 7 px wide: the shield a kept piece shows (in her piece's tier colour) and the keepsake's gem (in
## the prism's).
const SHIELD := ["KKKKKKK", "KHWMMDK", "KHMMMDK", "KHMMMDK", ".KMMDK.", ".KHMDK.", "..KDK..", "...K..."]
const GEM := ["..KKK..", ".KWHMK.", "KWHHMDK", "KHHMMDK", "KHMMMDK", ".KHMDK.", "..KDK..", "...K..."]

static var _tex := {}


## The picture of armour row `idx` (a Loot index) with its top-left at `at`, its material in `col`; a relic row's own
## 16 px icon (RelicArt, CL § 55: its tier shows in the frame round it, not in `col`); false for a row with no map.
static func draw_piece(ci: CanvasItem, idx: int, at: Vector2, col: Color, alpha: float = 1.0) -> bool:
	var key := Loot.item_key(idx)
	if not PIECES.has(key):
		return RelicArt.draw_relic(ci, idx, at, alpha)
	_draw_layers(ci, "piece_" + key, PIECES[key], at, col, alpha)
	return true


## The same with its middle on `mid` (a relic's bigger icon too).
static func draw_piece_mid(ci: CanvasItem, idx: int, mid: Vector2, col: Color, alpha: float = 1.0) -> bool:
	return draw_piece(ci, idx, (mid - Vector2.ONE * RelicArt.icon_px(idx) / 2.0).floor(), col, alpha)


## A provision's flask ("elixir", "novas") with its middle on `mid`; false for any other key.
static func draw_flask(ci: CanvasItem, key: String, mid: Vector2, alpha: float = 1.0) -> bool:
	if not FLASKS.has(key):
		return false
	var rows: Array = FLASKS[key]
	var tex := _layer("flask_" + key, rows, false)
	ci.draw_texture(tex, (mid - tex.get_size() / 2.0).floor(), Color(1, 1, 1, alpha))
	return true


## The HUD's shield of a kept piece (top-left `at`), its material in `col`.
static func draw_shield(ci: CanvasItem, at: Vector2, col: Color, alpha: float = 1.0) -> void:
	_draw_layers(ci, "shield", SHIELD, at, col, alpha)


## The keepsake's gem (top-left `at`), its material in `col`.
static func draw_gem(ci: CanvasItem, at: Vector2, col: Color, alpha: float = 1.0) -> void:
	_draw_layers(ci, "gem", GEM, at, col, alpha)


## How big a map is, px.
static func size_of(rows: Array) -> Vector2i:
	return Vector2i((rows[0] as String).length(), rows.size())


static func _draw_layers(ci: CanvasItem, key: String, rows: Array, at: Vector2, col: Color, alpha: float) -> void:
	var p := at.floor()
	ci.draw_texture(_layer(key + "/mat", rows, true), p, Color(col, col.a * alpha))
	ci.draw_texture(_layer(key + "/fix", rows, false), p, Color(1, 1, 1, alpha))


## One layer of a map as a texture (cached): with `material` its H, M and D letters in white's three shades (drawn
## tinted), else every other letter in its own colour.
static func _layer(key: String, rows: Array, material: bool) -> Texture2D:
	if _tex.has(key):
		return _tex[key]
	var sz := size_of(rows)
	var img := Image.create(sz.x, sz.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in sz.y:
		var row: String = rows[y]
		for x in row.length():
			var ch := row[x]
			if SHADES.has(ch):
				if material:
					var v: float = SHADES[ch]
					img.set_pixel(x, y, Color(v, v, v))
			elif not material and ch == "K":
				img.set_pixel(x, y, Sprites.OUTLINE)
			elif not material and PALETTE.has(ch):
				img.set_pixel(x, y, PALETTE[ch])
	var tex := ImageTexture.create_from_image(img)
	_tex[key] = tex
	return tex
