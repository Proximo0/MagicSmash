class_name ShopArt
extends RefCounted
## The shop's pictures (docs/content_list.md § 45), drawn from ASCII maps the way SatchelArt's are: one SIZE x SIZE
## picture for each META row but the decks, the SIBYLLINE BOOK and A CLEAN SLATE; the ELIXIR's and the NOVA FLASK's
## flasks are SatchelArt's own. A deck is a small tarot back drawn in code, in its own colour. Also the shelf's wood and
## the candle-lit back wall. Drawing only; every texture is built once, on first use.

const SIZE := 12
## The fixed colours besides SatchelArt.PALETTE's (K is Sprites.OUTLINE).
const PALETTE := {
	"R": Color("ff4d6d"), "r": Color("a82040"),
	"A": Color("4d9bff"), "a": Color("2a5fb0"),
	"P": Color("c04dff"), "p": Color("6a2a9a"),
	"F": Color("5dff7a"), "f": Color("1f6e3a"),
	"O": Color("b07a3c"), "o": Color("6e4420"),
	"S": Color("c9c9d6"), "s": Color("5d5d78"),
	"V": Color("6a58a8"), "v": Color("2e2250"),
}
## The pictures by key (a META key, or "prov_tome" for the book).
const MAPS := {
	"vigor": [ # WARDED ROBES: a heart
		"............",
		".KKKK..KKKK.",
		"KRRWRKKRRRRK",
		"KRWRRRRRRRRK",
		"KRRRRRRRRRrK",
		"KRRRRRRRRRrK",
		".KRRRRRRRrK.",
		"..KRRRRRrK..",
		"...KRRRrK...",
		"....KRrK....",
		".....KK.....",
		"............",
	],
	"might": [ # RUNED STAFF: a staff with a red orb and a gold rune band
		"....KKKK....",
		"...KRWRRK...",
		"...KRRRrK...",
		"...KRRrrK...",
		"....KKKK....",
		"....KOoK....",
		"....KOoK....",
		"....KYYK....",
		"....KOoK....",
		"....KOoK....",
		"....KOoK....",
		"....KKKK....",
	],
	"wisdom": [ # FORBIDDEN LORE: a purple book with a gold frame and a white eye
		"............",
		".KKKKKKKKKK.",
		".KPPPPPPPpK.",
		".KPYYYYYYpK.",
		".KPYppppYpK.",
		".KPYpWWpYpK.",
		".KPYpWWpYpK.",
		".KPYppppYpK.",
		".KPYYYYYYpK.",
		".KWWWWWWWWK.",
		".KKKKKKKKKK.",
		"............",
	],
	"fortune": [ # MIDAS' PURSE: a sack tied with gold, a coin on it
		"....KKKK....",
		"...KOOOoK...",
		"....KYYK....",
		"...KKYYKK...",
		"..KOOOOOoK..",
		".KOOOYYOOoK.",
		".KOOYYYYOoK.",
		".KOOYyYYyoK.",
		".KOOYYYYOoK.",
		".KOOOYYOOoK.",
		"..KooooooK..",
		"...KKKKKK...",
	],
	"novas": [ # BOTTLED STAR: a corked bottle with a gold star in it
		"....KKKK....",
		"....KbbK....",
		"....KccK....",
		"...KKccKK...",
		"..KcAAAAaK..",
		".KcAAAYAAaK.",
		".KAAAYYYAAaK",
		".KAAYYYYYAaK",
		".KAAAYYYAAaK",
		".KAAYAAAYAaK",
		"..KAAAAAaaK.",
		"...KKKKKKK..",
	],
	"luck": [ # FOUR-LEAF RUNE: a clover
		"..KKK..KKK..",
		".KFFFKKFFFK.",
		".KFWFFFFFfK.",
		".KFFFFFFFfK.",
		"..KFFFFFfK..",
		"...KFYYfK...",
		"..KFFYYFfK..",
		".KFFFFFFFfK.",
		".KFWFFFFFfK.",
		".KFFFKKFFfK.",
		"..KKK..KKK..",
		"............",
	],
	"redraw": [ # THE SECOND GLANCE: a card behind a card
		"...KKKKKKK..",
		"...KAAAAAAK.",
		"...KAAAAAAK.",
		".KKKKKKKKaK.",
		".KWWWWWWKaK.",
		".KWWYYWWKaK.",
		".KWYYYYWKaK.",
		".KWWYYWWKKK.",
		".KWWWWWWK...",
		".KWWWWWWK...",
		".KKKKKKKK...",
		"............",
	],
	"banish": [ # THE BLACK RIBBON: a dark bow
		"............",
		".KKKK..KKKK.",
		"KVVVVKKVVVVK",
		"KVWVVVVVVVvK",
		"KVVVVKKVVVvK",
		".KKKKKKKKKK.",
		"....KVVK....",
		"...KVVvvK...",
		"..KVVvKVvK..",
		"..KVvK.KVvK.",
		"..KKK...KKK.",
		"............",
	],
	"start_level": [ # THE HEAD START: an arrow up
		".....KK.....",
		"....KYYK....",
		"...KYWYYK...",
		"..KYWYYYYK..",
		".KYWYYYYYyK.",
		"KKKKYYyyKKKK",
		"...KYYyyK...",
		"...KYYyyK...",
		"...KYYyyK...",
		"...KYYyyK...",
		"...KKKKKK...",
		"............",
	],
	"satchel": [ # THE SATCHEL: a leather bag with a gold buckle
		"....KKKK....",
		"...KOOOOK...",
		"..KOOOOOoK..",
		".KOOOOOOOoK.",
		".KKKKYYKKKK.",
		".KOOOKYKOOoK",
		".KOOOOYOOOoK",
		".KOOOOOOOOoK",
		".KOOOOOOOOoK",
		".KOOOOOOOooK",
		".KKKKKKKKKK.",
		"............",
	],
	"favour": [ # THE READER'S FAVOUR: an eye
		"............",
		"....KKKK....",
		"..KKYYYYKK..",
		".KYYWWWWYYK.",
		"KYYWAAAAWYYK",
		"KYWAAKKAAWYK",
		"KYWAAKKAAWYK",
		"KYYWAAAAWYYK",
		".KYYWWWWYYK.",
		"..KKYYYYKK..",
		"....KKKK....",
		"............",
	],
	"respec": [ # A CLEAN SLATE: a wiped slate in a wooden frame
		"............",
		".KKKKKKKKKK.",
		".KOOOOOOOOK.",
		".KOSSSSSSOK.",
		".KOSsssssOK.",
		".KOSsWsssOK.",
		".KOSsssWsOK.",
		".KOSsssssOK.",
		".KOSSSSSSOK.",
		".KOOOOOOOOK.",
		".KKKKKKKKKK.",
		"............",
	],
	"prov_tome": [ # SIBYLLINE BOOK: an open book
		"............",
		".KKKKK.KKKKK",
		"KWWWWWKWWWWK",
		"KWyyyWKWyyWK",
		"KWWWWWKWWWWK",
		"KWyyyWKWyyWK",
		"KWWWWWKWWWWK",
		"KWyyWWKWyyWK",
		"KWWWWWKWWWWK",
		"KKKKKKKKKKKK",
		".KRRRKKRRRK.",
		"..KKKKKKKK..",
	],
}
## The decks' colours: [the card's back, its trim, its mark] and the mark's drawing (hex: an eye, blades: two crossed
## swords, priestess: a crescent).
const DECKS := {
	"deck_hex": [Color("5a1d8f"), Color("c04dff"), "eye"],
	"deck_blades": [Color("8f1d2c"), Color("ff7a6a"), "swords"],
	"deck_priestess": [Color("1d4f8f"), Color("8bdcff"), "moon"],
}
## The wood and the back wall.
const WOOD := Color("7a4e26")
const WOOD_LIGHT := Color("a8763c")
const WOOD_DARK := Color("3d2410")
const WALL := Color("1c1020")
const WALL_LINE := Color("120a16")
const CANDLE_LIGHT := Color(1.0, 0.72, 0.32)

static var _tex := {}


## True when `key` of `kind` ("meta" or "prov") has a picture.
static func has_picture(kind: String, key: String) -> bool:
	if kind == "prov":
		return key == "tome" or SatchelArt.FLASKS.has(key)
	return MAPS.has(key) or DECKS.has(key)


## The picture of a thing with its middle on `mid`, `scale` times its size (a deck: a card 2/3 as wide as tall).
static func draw_thing(ci: CanvasItem, kind: String, key: String, mid: Vector2, scale: int, t: float = 0.0,
		alpha: float = 1.0) -> void:
	var tint := Color(1, 1, 1, alpha)
	if kind == "meta" and DECKS.has(key):
		_draw_deck(ci, key, mid, scale, t, alpha)
		return
	var mkey := key
	if kind == "prov":
		if SatchelArt.FLASKS.has(key):
			var rows: Array = SatchelArt.FLASKS[key]
			var ftex := _layer("flask_" + key, rows)
			var fsz := ftex.get_size() * float(scale)
			ci.draw_texture_rect(ftex, Rect2((mid - fsz / 2.0).floor(), fsz), false, tint)
			return
		mkey = "prov_" + key
	if not MAPS.has(mkey):
		return
	var tex := _layer(mkey, MAPS[mkey])
	var sz := tex.get_size() * float(scale)
	ci.draw_texture_rect(tex, Rect2((mid - sz / 2.0).floor(), sz), false, tint)


## A tarot back, `scale` pixels per map pixel (a card is 8 x 11 of them): its border, trim and mark.
static func _draw_deck(ci: CanvasItem, key: String, mid: Vector2, scale: int, t: float, alpha: float) -> void:
	var d: Array = DECKS[key]
	var back: Color = d[0]
	var trim: Color = d[1]
	var u := float(scale)
	var r := Rect2((mid - Vector2(4.0, 5.5) * u).floor(), Vector2(8.0, 11.0) * u)
	ci.draw_rect(r, Color(Sprites.OUTLINE, alpha))
	ci.draw_rect(r.grow(-u), Color(back, alpha))
	ci.draw_rect(r.grow(-2.0 * u), Color(trim, alpha), false, maxf(1.0, u * 0.5))
	ci.draw_rect(Rect2(r.position + Vector2(u, u), Vector2(r.size.x - 2.0 * u, u * 0.5)), Color(1, 1, 1, 0.18 * alpha))
	var c := r.get_center().floor()
	var glint := 0.75 + 0.25 * sin(t * 3.0)
	var ink := Color(trim.lightened(0.45), alpha * glint)
	match String(d[2]):
		"eye":
			ci.draw_rect(Rect2(c + Vector2(-2.0, -0.5) * u, Vector2(4.0, 1.0) * u), ink)
			ci.draw_rect(Rect2(c + Vector2(-1.0, -1.0) * u, Vector2(2.0, 2.0) * u), ink)
			ci.draw_rect(Rect2(c + Vector2(-0.5, -0.5) * u, Vector2(1.0, 1.0) * u), Color(back.darkened(0.6), alpha))
		"swords":
			for k: int in range(-2, 3):
				ci.draw_rect(Rect2(c + Vector2(k, k) * u, Vector2(u, u)), ink)
				ci.draw_rect(Rect2(c + Vector2(k, -k) * u, Vector2(u, u)), ink)
		"moon":
			ci.draw_rect(Rect2(c + Vector2(-1.0, -2.0) * u, Vector2(2.0, 4.0) * u), ink)
			ci.draw_rect(Rect2(c + Vector2(0.0, -1.5) * u, Vector2(1.5, 3.0) * u), Color(back, alpha))
			ci.draw_rect(Rect2(c + Vector2(-2.0, -1.0) * u, Vector2(1.0, 2.0) * u), ink)


## A shelf plank from `x` to `x + w` with its top at `y`: lit edge, grain and a shadow under it.
static func draw_plank(ci: CanvasItem, x: float, y: float, w: float) -> void:
	ci.draw_rect(Rect2(x, y + 4, w, 3), Color(0, 0, 0, 0.35))
	ci.draw_rect(Rect2(x, y, w, 4), WOOD)
	ci.draw_rect(Rect2(x, y, w, 1), WOOD_LIGHT)
	ci.draw_rect(Rect2(x, y + 3, w, 1), WOOD_DARK)
	var gx := x + 5.0
	while gx < x + w - 6.0:
		ci.draw_rect(Rect2(gx, y + 1.0 + float(int(gx) % 2), 6, 1), Color(WOOD_DARK, 0.5))
		gx += 17.0
	ci.draw_rect(Rect2(x - 1, y - 1, 1, 6), WOOD_DARK)
	ci.draw_rect(Rect2(x + w, y - 1, 1, 6), WOOD_DARK)


## The back wall inside `r`: dark boards with a seam every 16 px; `alpha` lets the dimmed room show through.
static func draw_wall(ci: CanvasItem, r: Rect2, alpha: float) -> void:
	ci.draw_rect(r, Color(WALL, alpha))
	var x := r.position.x + 15.0
	while x < r.end.x:
		ci.draw_rect(Rect2(x, r.position.y, 1, r.size.y), Color(WALL_LINE, alpha))
		x += 16.0


## The candle light on the wall: soft rings around `at`, flickering with `t`.
static func draw_glow(ci: CanvasItem, at: Vector2, t: float, seed_v: float, strength: float = 1.0) -> void:
	var flick := 0.5 + 0.5 * sin(t * 9.0 + seed_v * 5.0) * 0.6 + 0.2 * sin(t * 15.0 + seed_v)
	for k: int in range(5):
		var rad := 70.0 - 11.0 * k + flick * 4.0
		ci.draw_circle(at, rad, Color(CANDLE_LIGHT, 0.028 * strength))


static func _layer(key: String, rows: Array) -> Texture2D:
	if _tex.has(key):
		return _tex[key]
	var w: int = (rows[0] as String).length()
	var img := Image.create(w, rows.size(), false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y: int in range(rows.size()):
		var row: String = rows[y]
		for x: int in range(row.length()):
			var ch := row[x]
			if ch == "K":
				img.set_pixel(x, y, Sprites.OUTLINE)
			elif PALETTE.has(ch):
				img.set_pixel(x, y, PALETTE[ch])
			elif SatchelArt.PALETTE.has(ch):
				img.set_pixel(x, y, SatchelArt.PALETTE[ch])
	var tex := ImageTexture.create_from_image(img)
	_tex[key] = tex
	return tex
