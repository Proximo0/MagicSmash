class_name ArenaReadingGlyphs
extends RefCounted
## Arena: the pixel pictures the Readings' looks draw (ArenaReadingFx, job R2a): the HUD's heart, a wand of the Wands,
## a cup of the Cups standing or spilled, the pop words, a slot box and a chevron; and the moments' (job R4): a card's
## suit mark, a plate and a band in the banners' style. Static; `ci` is where they draw.

## A cup of the Cups: 7 x 7 cells, [x, y, w, h] each, the bowl, its stem and its foot.
const CHALICE: Array[Rect2] = [Rect2(0, 0, 7, 1), Rect2(1, 1, 5, 2), Rect2(2, 3, 3, 1), Rect2(3, 4, 1, 2), Rect2(2, 6, 3, 1)]
## The heart of the HUD (ArenaHud._heart): 5 x 5 cells.
const HEART: Array[Rect2] = [Rect2(0, 1, 5, 2), Rect2(1, 0, 1, 1), Rect2(3, 0, 1, 1), Rect2(1, 3, 3, 1), Rect2(2, 4, 1, 1)]
## The words' dark outline (Fx._draw_words's).
const WORD_INK := Color(0.05, 0.02, 0.1)
## A popping word's halo, px out (Fx.TEXT_POP_HALO), and how strong it starts.
const POP_HALO := 2.0
const POP_HALO_ALPHA := 0.45
## The moments' plates and bands: the banners' dark (ArenaHud's band is 0.6; over a fight a little deeper), the cream
## of a banner's line under its title, and how long a moment's words flash to white and the plate flashes as it comes.
const PLATE_FILL := Color(0.04, 0.0, 0.1, 0.84)
const PLATE_CREAM := Color("fff6e0")
const MOMENT_POP := 0.35
const MOMENT_FLASH := 0.1
## A moment's text block, px from its top: the card's name (1x) and its words under it (2x), BAND_H in all.
const NAME_Y := 4
const WORDS_Y := 15
const SUB_Y := 34


## A heart at `at`, `s` px a cell, in colour `c` with its shine, in a one-pixel ink outline so it holds over a crowd;
## `rim` (when its alpha is above 0) draws the outline in that colour instead (a heart of hers, in her colour).
static func heart(ci: CanvasItem, at: Vector2, s: int, c: Color, rim := Color(0, 0, 0, 0)) -> void:
	var edge := Color(rim, c.a) if rim.a > 0.0 else Color(Occult.INK, c.a)
	for r: Rect2 in HEART:
		ci.draw_rect(Rect2(at + r.position * s, r.size * s).grow(1.0), edge)
	for r: Rect2 in HEART:
		ci.draw_rect(Rect2(at + r.position * s, r.size * s), c)
	ci.draw_rect(Rect2(at + Vector2(1, 1) * s, Vector2(s, s)), Color(ArenaReadingFx.HEART_SHINE, c.a))


## A wand from `base` along `dir`, `length` px: dark wood in an ink line, its bark lit on one side, a rose, a leaf and
## a gold tip (the Wands' painted card). `alpha` fades it all.
static func wand(ci: CanvasItem, base: Vector2, dir: Vector2, length: float, alpha: float) -> void:
	if length < 1.0:
		return
	var tip := base + dir * length
	ci.draw_line(base - dir, tip + dir, Color(Occult.INK, alpha * 0.9), 4.0)
	ci.draw_line(base, tip, Color(ArenaReadingFx.WANDS_WOOD, alpha), 2.0)
	var side := Vector2(-dir.y, dir.x)
	ci.draw_line(base - side * 0.5, tip - side * 0.5, Color(ArenaReadingFx.WANDS_BARK, alpha), 1.0)
	ci.draw_rect(Rect2((base + dir * length * 0.6 + side).floor(), Vector2(2, 2)), Color(ArenaReadingFx.WANDS_ROSE, alpha))
	ci.draw_rect(Rect2((base + dir * length * 0.4 - side * 2.0).floor(), Vector2(1, 2)), Color(ArenaReadingFx.WANDS_LEAF, alpha))
	ci.draw_rect(Rect2(tip.floor() - Vector2.ONE, Vector2(3, 3)), Color(ArenaReadingFx.WANDS_GOLD, alpha))
	ci.draw_rect(Rect2(tip.floor(), Vector2.ONE), Color(1, 0.97, 0.85, alpha))


## A cup of the Cups, CHALICE's 7 x 7 cells of `s` px from `at`: gold with water at its brim, outlined in `rim` (ink
## for one standing in the room, the Cups' blue or gold for one lit). `tipped` lays it on its side, its mouth to the
## right, its water spilled out in a pool in front of it.
static func chalice(ci: CanvasItem, at: Vector2, s: int, alpha: float, rim: Color, tipped := false) -> void:
	var cells: Array[Rect2] = []
	for r: Rect2 in CHALICE:
		cells.append(_turned(r) if tipped else r)
	for r: Rect2 in cells:
		ci.draw_rect(Rect2(at + r.position * s, r.size * s).grow(1.0), Color(rim, alpha * rim.a))
	for r: Rect2 in cells:
		ci.draw_rect(Rect2(at + r.position * s, r.size * s), Color(ArenaReadingFx.CUPS_GOLD, alpha))
	if tipped:
		ci.draw_rect(Rect2(at + Vector2(5, 2) * s, Vector2(1, 3) * s), Color(ArenaReadingFx.CUPS_GREY, alpha)) # its bowl, empty
		ci.draw_rect(Rect2(at + Vector2(7, 5) * s, Vector2(3, 1) * s), Color(ArenaReadingFx.CUPS_BLUE, alpha * 0.8))
		ci.draw_rect(Rect2(at + Vector2(8, 6) * s, Vector2(4, 1) * s), Color(ArenaReadingFx.CUPS_BLUE, alpha * 0.55))
	else:
		ci.draw_rect(Rect2(at + Vector2(2, 1) * s, Vector2(3, 1) * s), Color(ArenaReadingFx.CUPS_BLUE, alpha))


## A CHALICE cell turned a quarter over (the cup on its side, its mouth to the right): (x, y) -> (6 - y, x).
static func _turned(r: Rect2) -> Rect2:
	return Rect2(7.0 - r.position.y - r.size.y, r.position.x, r.size.y, r.size.x)


## Words centred on `x` from `top` (the top of their outline) at `scale`, in the arena's pop: for their first `pop`
## seconds of `age` a halo in their colour and a flash to white (Fx._draw_words), then plain in a dark outline.
static func pop_words(ci: CanvasItem, words: String, x: float, top: float, scale: int, col: Color, age: float, pop: float) -> void:
	var c := col
	var y := top + scale
	if pop > age:
		var f := 1.0 - age / pop
		var halo := Color(c, POP_HALO_ALPHA * f * c.a)
		for d: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
			PixelFont.draw_centered(ci, words, x + d.x * POP_HALO * scale, y + d.y * POP_HALO * scale, scale, halo)
		c = c.lerp(Color(1, 1, 1, c.a), f)
	PixelFont.draw_centered(ci, words, x, y, scale, c, Color(WORD_INK, c.a))


## A slot box of `r`: a dark inside in a one-pixel rim of `rim`.
static func box(ci: CanvasItem, r: Rect2, rim: Color, fill: Color) -> void:
	ci.draw_rect(r, rim)
	ci.draw_rect(r.grow(-1.0), fill)


## A one-pixel frame just inside `r`.
static func frame(ci: CanvasItem, r: Rect2, c: Color) -> void:
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), c)
	ci.draw_rect(Rect2(r.position.x, r.end.y - 1, r.size.x, 1), c)
	ci.draw_rect(Rect2(r.position.x, r.position.y + 1, 1, r.size.y - 2), c)
	ci.draw_rect(Rect2(r.end.x - 1, r.position.y + 1, 1, r.size.y - 2), c)


## A chevron, 3 x 5 px from `at`, pointing right.
static func chevron(ci: CanvasItem, at: Vector2, c: Color) -> void:
	for d: Vector2 in [Vector2(0, 0), Vector2(1, 1), Vector2(2, 2), Vector2(1, 3), Vector2(0, 4)]:
		ci.draw_rect(Rect2(at + d, Vector2.ONE), c)


## Reading `key`'s suit mark (ReadingCard.pip: a wand, a cup, a sword or a coin, 8 x 8 cells of `unit` px) at `at` in
## the suit's light colour on a one-cell ink edge, so it holds over the room.
static func suit_mark(ci: CanvasItem, at: Vector2, key: String, unit: int, alpha: float) -> void:
	var suit := ReadingCard.suit_of(key)
	var light: Color = (ReadingCard.SUITS[suit] as Array)[1]
	for d: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		ReadingCard.pip(ci, at.floor() + d, suit, Color(Occult.INK, 0.9 * alpha), unit)
	ReadingCard.pip(ci, at.floor(), suit, Color(light, alpha), unit)


## A moment's plate in `r` (the screen): the banners' dark in an ink edge, a rim of the suit's light top and bottom and
## its deep colour at the sides, studs at its corners; at its left the act's picture (`icon` in a slot box rimmed in
## `icon_col`, tilted `tilt`) or the suit's mark at twice its size; then the card's name and `words` at 2x shading from
## white to `col`, white as they come (MOMENT_POP). Its point reaches from its foot (its top when `up`) toward
## `point_x` on the screen (NAN: none). `age` s old, all at `alpha`.
static func plate(ci: CanvasItem, r: Rect2, key: String, words: String, col: Color, icon: Texture2D, icon_col: Color,
		alpha: float, age: float, point_x: float, up: bool, tilt: float) -> void:
	if alpha <= 0.0:
		return
	var suit: Array = ReadingCard.SUITS[ReadingCard.suit_of(key)]
	var light: Color = suit[1]
	var side := (suit[2] as Color).lightened(0.35)
	var ink := Color(Occult.INK, 0.92 * alpha)
	if not is_nan(point_x):
		var px := clampf(floorf(point_x), r.position.x + 6.0, r.end.x - 7.0)
		for i: int in range(ArenaReadingFx.MOMENT_POINT + 1):
			var y := r.end.y + i if not up else r.position.y - 1.0 - i
			var half := float(ArenaReadingFx.MOMENT_POINT - i)
			ci.draw_rect(Rect2(px - half - 1.0, y, half * 2.0 + 3.0, 1), ink)
			ci.draw_rect(Rect2(px - half, y, half * 2.0 + 1.0, 1), Color(light, alpha))
	ci.draw_rect(r.grow(1.0), ink)
	ci.draw_rect(r, Color(PLATE_FILL, PLATE_FILL.a * alpha))
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), Color(light, alpha))
	ci.draw_rect(Rect2(r.position.x, r.end.y - 1, r.size.x, 1), Color(light, alpha))
	ci.draw_rect(Rect2(r.position.x, r.position.y + 1, 1, r.size.y - 2), Color(side, alpha))
	ci.draw_rect(Rect2(r.end.x - 1, r.position.y + 1, 1, r.size.y - 2), Color(side, alpha))
	for c: Vector2 in [r.position, Vector2(r.end.x - 2, r.position.y), Vector2(r.position.x, r.end.y - 2), r.end - Vector2(2, 2)]:
		ci.draw_rect(Rect2(c, Vector2(2, 2)), Color(light.lerp(Color.WHITE, 0.45), alpha))
	var x := r.position.x + ArenaReadingFx.MOMENT_PAD
	var pic := 8.0 * ArenaReadingFx.MOMENT_PIP
	if icon != null:
		var s := icon.get_size()
		var b := Rect2(Vector2(x, r.position.y + floorf((r.size.y - s.y - 4.0) / 2.0)), s + Vector2(4, 4))
		box(ci, b, Color(icon_col, alpha), Color(Occult.INK, 0.92 * alpha))
		if tilt != 0.0:
			ci.draw_set_transform(b.get_center(), tilt, Vector2.ONE)
			ci.draw_texture(icon, -s / 2.0, Color(1, 1, 1, alpha))
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			ci.draw_texture(icon, b.position + Vector2(2, 2), Color(1, 1, 1, alpha))
		pic = b.size.x
	else:
		suit_mark(ci, Vector2(x, r.position.y + floorf((r.size.y - pic) / 2.0)), key, ArenaReadingFx.MOMENT_PIP, alpha)
	var tx := x + pic + ArenaReadingFx.MOMENT_GAP
	var ty := r.position.y + floorf((r.size.y - ArenaReadingFx.BAND_H) / 2.0)
	PixelFont.draw(ci, ReadingCard.name_of(key), Vector2(tx + 1.0, ty + NAME_Y), 1, Color(light, alpha), ink)
	_big_words(ci, words, Vector2(tx + 2.0, ty + WORDS_Y), col, alpha, age)
	if age < MOMENT_FLASH:
		ci.draw_rect(r, Color(1, 1, 1, 0.55 * alpha * (1.0 - age / MOMENT_FLASH)))


## A moment's band across the screen in `r` (a banner's, sliding as they do): the banners' dark, rims of the suit's
## light top and bottom, the card's name over `words` at 2x shading from white to `col` (white as they come), `sub`
## under them in a banner's cream, and the suit's mark at twice its size either side, its glints running in turn.
static func band(ci: CanvasItem, r: Rect2, key: String, words: String, sub: String, col: Color, alpha: float, t: float,
		age: float) -> void:
	if alpha <= 0.0:
		return
	var light: Color = (ReadingCard.SUITS[ReadingCard.suit_of(key)] as Array)[1]
	var ink := Color(Occult.INK, 0.92 * alpha)
	ci.draw_rect(r, Color(PLATE_FILL, PLATE_FILL.a * alpha))
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), Color(light, alpha))
	ci.draw_rect(Rect2(r.position.x, r.end.y - 1, r.size.x, 1), Color(light, alpha))
	var run := fposmod(t * 160.0, r.size.x + 40.0) - 20.0 # a glint running along the rims
	for y: float in [r.position.y, r.end.y - 1.0]:
		ci.draw_rect(Rect2(r.position.x + run, y, 12, 1), Color(Color.WHITE, 0.7 * alpha))
	var mid := floorf(r.get_center().x)
	var name := ReadingCard.name_of(key)
	var ww := PixelFont.text_width(words, 2)
	PixelFont.draw_centered(ci, name, mid, r.position.y + NAME_Y, 1, Color(light, alpha), ink)
	_big_words(ci, words, Vector2(floorf(mid - ww / 2.0), r.position.y + WORDS_Y), col, alpha, age)
	if sub != "":
		PixelFont.draw_centered(ci, sub, mid, r.position.y + SUB_Y, 1, Color(PLATE_CREAM, alpha), ink)
	var half := maxf(ww, maxf(PixelFont.text_width(name), PixelFont.text_width(sub))) / 2.0 + 12.0
	var pip := 8.0 * ArenaReadingFx.MOMENT_PIP
	var py := r.position.y + floorf((r.size.y - pip) / 2.0)
	suit_mark(ci, Vector2(mid - half - pip, py), key, ArenaReadingFx.MOMENT_PIP, alpha)
	suit_mark(ci, Vector2(mid + half, py), key, ArenaReadingFx.MOMENT_PIP, alpha)
	if age < MOMENT_FLASH:
		ci.draw_rect(r, Color(1, 1, 1, 0.4 * alpha * (1.0 - age / MOMENT_FLASH)))


## A moment's words at 2x from `at` (their outline's top-left two px up and left of it): an ink edge, then the letters
## shading from white at their top to `col` at their foot, all white as they come and settling over MOMENT_POP s.
static func _big_words(ci: CanvasItem, words: String, at: Vector2, col: Color, alpha: float, age: float) -> void:
	var f := clampf(1.0 - age / MOMENT_POP, 0.0, 1.0)
	var ink := Color(Occult.INK, 0.92 * alpha)
	PixelFont.draw(ci, words, at, 2, ink, ink)
	PixelFont.draw_gradient(ci, words, at, 2, Color(1, 1, 1, alpha), Color(col.lerp(Color.WHITE, f), alpha))
