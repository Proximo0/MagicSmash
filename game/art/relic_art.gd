class_name RelicArt
extends RefCounted
## The relics' pictures (docs/content_list.md § 55), drawn from ASCII maps the way SatchelArt's armour is: a 16 px icon
## for each relic row of Loot.ITEMS (the chest's reel, the results screen's KEEP box and keepsake line, the satchel's
## box over her, the pause screen's holdings and the first-act plate), and the room's own: HUGINN'S FEATHER's raven
## (wings up, wings down) and ANUBIS' SCALES' ankh. A relic is one thing in its own colours, not a tier's material:
## its tier shows in the frame drawn round it. Drawing only; every texture is built once, on first use.

const ICON := 16
## The colours by letter ("." clear; K is Sprites.OUTLINE).
const PALETTE := {
	"W": Color("fff6e0"), # a shine
	"S": Color("dfe6f5"), "s": Color("9aa4c0"), "d": Color("565c7e"), # MJOLNIR's steel
	"Y": Color("ffd94d"), "y": Color("d09a1c"), "o": Color("7a5208"), # gold, its shade, old wood
	"L": Color("fff36a"), # lightning
	"G": Color("9be07a"), "g": Color("4f9f42"), "j": Color("24542a"), # MEDUSA's snakes
	"P": Color("cfd9bf"), "p": Color("8f9c80"), # her stone-pale face
	"R": Color("ff4d4d"), "r": Color("a81d3d"), # her eyes; the hydra's gums
	"F": Color("ffe066"), "O": Color("ff9a3c"), "f": Color("ff4d1f"), "c": Color("2e2230"), "C": Color("5a4650"), # the coal
	"E": Color("f2ead2"), "n": Color("7f6e52"), # bone and its shade: the fang, the feather's quill
	"V": Color("8bff9e"), # venom
	"Z": Color("e3e6ee"), "z": Color("a3a8b8"), "x": Color("62667a"), # the obol's silver
	"T": Color("4dfff0"), # the Styx
	"N": Color("2a2a4e"), "M": Color("4a5090"), "u": Color("7f90e0"), "U": Color("c8d4ff"), # the raven: its feather, the bird
}

## One map per relic row, by the row's key (Loot.ITEMS' first column): every map is ICON px square.
const ICONS := {
	"mjolnir": [ # MJOLNIR SHARD: the hammer's head, its wrapped haft, lightning crackling off its side
		"................",
		"..KKKKKKKKKKKK..",
		".KWSSSSSSSSSSsK.",
		".KSSSSSSSSSSssK.",
		".KSsssssssssssK.",
		".KsddddddddddsK.",
		"..KKKKKoKKKKKK..",
		"......KyoK....L.",
		"......KyoK...LL.",
		"......KoyK..LL..",
		"......KyoK.LLLL.",
		"......KoyK...LL.",
		"......KyoK..LL..",
		"......KYYK..L...",
		"......KyyK......",
		".......KK.......",
	],
	"medusa": [ # MEDUSA'S GAZE: the gorgon's head, snakes for hair, her eyes lit red
		"..KK..K..K..KK..",
		".KGgKKGKKGKKgGK.",
		"KGjKgKgKKgKgKjGK",
		"KgK.KgKggKgK.KgK",
		".KKKgjgggggjKKK.",
		"..KgggPPPPgggK..",
		".KgjPPPPPPPPjgK.",
		".KgPKPPPPPPKPgK.",
		".KjPPKPPPPKPPjK.",
		"..KPRWPPPPRWPK..",
		"..KPRRPKPPRRPK..",
		"..KPPPPKPPPPpK..",
		"...KPPPPPPPpK...",
		"...KPKKKKKKpK...",
		"....KppppppK....",
		".....KKKKKK.....",
	],
	"coal": [ # PROMETHEUS' COAL: a live coal in the fennel stalk he stole it in, flames licking up
		".......K........",
		"......KFK.......",
		".....KFFK....K..",
		"....KFFOK...KOK.",
		"...KOFFOfK...K..",
		"...KOFWFOK......",
		"..KfOFFFOfK.....",
		"..KfOOFOOfK.....",
		"..KCcfOOfcCK....",
		".KCccOffOccCK...",
		".KcCccfcccCcK...",
		".KccCcccccCcK...",
		"..KcccCcccccK...",
		"...KKcccccKK....",
		".....KKKKK......",
		"................",
	],
	"raven": [ # HUGINN'S FEATHER: a raven's flight feather, blue-black with a blue sheen, its shaft pale, its vane notched
		"...........KKK..",
		"..........KuMNK.",
		".........KuMUNNK",
		"........KuMUNMNK",
		".......KuMUNMNNK",
		"......KuMUNMNNK.",
		".....KuMUNMNKK..",
		"....KuMUNMNNK...",
		"....KuUNMNNK....",
		"...KuUNMNKK.....",
		"...KuUNMNK......",
		"..KuUNNK........",
		"..KUNKK.........",
		".KEK............",
		"KEK.............",
		".K..............",
	],
	"anubis": [ # ANUBIS' SCALES: the gold balance, an ankh atop its post, a pan at each end of the beam
		".......KK.......",
		"......KYYK......",
		"......KYoK......",
		".....KKYyKK.....",
		"..KKKYYYyyyKKK..",
		".KYYYYYYyyyyyoK.",
		".KoK...KyK...KoK",
		"KoK...KYyK....Ko",
		"K.K...KYyK...K.K",
		"KYYK..KYyK..KYYK",
		"KyyoK.KYyK.KyyoK",
		".KKK..KYyK..KKK.",
		"......KYyK......",
		"....KKYYyyKK....",
		"...KYYYYyyyoK...",
		"....KKKKKKKK....",
	],
	"obol": [ # CHARON'S OBOL: an old silver coin, the ferryman's skull on it, a glint of the Styx at its rim
		"................",
		".....KKKKKK.....",
		"...KKzzzzzzKK...",
		"..KzzZZZZZZxxK..",
		"..KzZWWWWWWZxK..",
		".KzZWWWWWWWWZxK.",
		".KzZWKKWWKKWZxK.",
		".KzZWKKWWKKWZxK.",
		".KzZWWWKKWWWZxK.",
		".KzZZWWWWWWZZxK.",
		"..KzZWKWKWKZxK..",
		"..KTzZZZZZZxTK..",
		"...KKTzzzzTKK...",
		".....KKKKKK.....",
		"................",
		"................",
	],
	"hydra": [ # HYDRA'S TOOTH: a long curved fang, bone white from its red gum, venom dripping from its tip
		"..........KKKKK.",
		".........KrRRRrK",
		"........KEWEEEnK",
		".......KEWEEEnK.",
		"......KEEEEEnK..",
		".....KEEEEEnK...",
		"....KEEEEEnK....",
		"....KEEEEnK.....",
		"...KEEEEnK......",
		"...KEEEnK.......",
		"...KEEnK........",
		"...KEnK.........",
		"...KEK..........",
		"...KVK..........",
		"....K...........",
		"...KVK..........",
	],
	"fleece": [ # THE GOLDEN FLEECE: the ram's golden head, its horns curled, its wool in curls
		"................",
		"..KKK......KKK..",
		".KyYyK....KyYyK.",
		"KyKKYyKKKKyYKKyK",
		"KoK.KYWYyYYK.KoK",
		"KyK.KyYYYYyK.KyK",
		".KoKKYKYYKYKKoK.",
		"..KKoYYYYYYoKK..",
		"....KYYYYYYK....",
		"....KYYyYYyK....",
		".....KYYYyK.....",
		".....KYyyyK.....",
		".....KyKKyK.....",
		"......KyyK......",
		".......KK.......",
		"................",
	],
}

## HUGINN'S FEATHER's raven in the room, seen from below as it circles her: its two flaps (wings up, wings down), dark
## in a rim of pale blue so it reads on the dark floor.
const RAVEN_UP := [
	"Uu...........uU",
	"uMu.........uMu",
	".uNu.......uNu.",
	".uNMu.uMu.uMNu.",
	"..uNMMNNNMMNu..",
	"...uuNNNNNuu...",
	".....uNyNu.....",
	"......uNu......",
	".......u.......",
]
const RAVEN_DOWN := [
	".......u.......",
	"......uMu......",
	"....uuNMNuu....",
	"..uuuMNNNMuuu..",
	".uuMNNNyNNNMuu.",
	"uuMNuuNNNuuNMuu",
	"uuNu..uNu..uNuu",
	"uU.u...u...u.Uu",
	".u...........u.",
]
## ANUBIS' SCALES' ankh, rising over her as she heals.
const ANKH := [
	"..KKK..",
	".KYYYK.",
	"KYK.KYK",
	"KYK.KYK",
	".KYWYK.",
	"KKKYKKK",
	"KYYWYYK",
	"KKKYKKK",
	"..KYK..",
	"..KYK..",
	"..KyK..",
	"..KKK..",
]
## The room's pictures by name (sprite).
const SPRITES := {"raven_up": RAVEN_UP, "raven_down": RAVEN_DOWN, "ankh": ANKH}

static var _tex := {}


## The 16 px icon of row `idx` (a Loot index); null for a row that is no relic.
static func tex(idx: int) -> Texture2D:
	if Loot.relic_of(idx) < 0:
		return null
	var key := Loot.item_key(idx)
	return _built("icon_" + key, ICONS[key]) if ICONS.has(key) else null


## How wide a row's picture is: ICON for a relic, SatchelArt.ICON for anything else (an armour piece).
static func icon_px(idx: int) -> int:
	return ICON if Loot.relic_of(idx) >= 0 else SatchelArt.ICON


## Where in the results screen's KEEP box a row's picture sits: an armour piece at `at` (its KEEP_ICON_AT), a relic's
## taller picture as far up as the box's legend lets it, so it clears the name under it.
static func keep_at(idx: int, at: Vector2) -> Vector2:
	return at + Vector2(0, -2) if Loot.relic_of(idx) >= 0 else at


## The chest reel's picture of row `idx` at `size` px: a relic's own icon, else the row's painted icon (Still).
static func reel_icon(idx: int, size: int) -> Texture2D:
	var t := tex(idx)
	return t if t != null else Still.icon(Still.loot_icon(idx), size)


## Draws relic row `idx`'s icon with its top-left at `at`; false for a row that is no relic.
static func draw_relic(ci: CanvasItem, idx: int, at: Vector2, alpha: float = 1.0) -> bool:
	var t := tex(idx)
	if t == null:
		return false
	ci.draw_texture(t, at.floor(), Color(1, 1, 1, alpha))
	return true


## A room picture of SPRITES (`name`) with its middle on `mid`; `tint` multiplies it.
static func draw_sprite(ci: CanvasItem, name: String, mid: Vector2, tint: Color = Color.WHITE) -> void:
	var t := sprite(name)
	if t != null:
		ci.draw_texture(t, (mid - t.get_size() / 2.0).floor(), tint)


## A room picture of SPRITES by name, null for none.
static func sprite(name: String) -> Texture2D:
	return _built("sprite_" + name, SPRITES[name]) if SPRITES.has(name) else null


## A map as a texture (cached): K in Sprites.OUTLINE, each other letter in its PALETTE colour.
static func _built(key: String, rows: Array) -> Texture2D:
	if _tex.has(key):
		return _tex[key]
	var sz := SatchelArt.size_of(rows)
	var img := Image.create(sz.x, sz.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in sz.y:
		var row: String = rows[y]
		for x in row.length():
			var ch := row[x]
			if ch == "K":
				img.set_pixel(x, y, Sprites.OUTLINE)
			elif PALETTE.has(ch):
				img.set_pixel(x, y, PALETTE[ch])
	var t := ImageTexture.create_from_image(img)
	_tex[key] = t
	return t
