class_name ArenaReadingGlyphs
extends RefCounted
## Arena: the pixel pictures the Readings' looks draw (ArenaReadingFx, job R2a): the HUD's heart, a wand of the Wands,
## a cup of the Cups standing or spilled, the pop words, a slot box and a chevron. Static; `ci` is where they draw.

## A cup of the Cups: 7 x 7 cells, [x, y, w, h] each, the bowl, its stem and its foot.
const CHALICE: Array[Rect2] = [Rect2(0, 0, 7, 1), Rect2(1, 1, 5, 2), Rect2(2, 3, 3, 1), Rect2(3, 4, 1, 2), Rect2(2, 6, 3, 1)]
## The heart of the HUD (ArenaHud._heart): 5 x 5 cells.
const HEART: Array[Rect2] = [Rect2(0, 1, 5, 2), Rect2(1, 0, 1, 1), Rect2(3, 0, 1, 1), Rect2(1, 3, 3, 1), Rect2(2, 4, 1, 1)]
## The words' dark outline (Fx._draw_words's).
const WORD_INK := Color(0.05, 0.02, 0.1)
## A popping word's halo, px out (Fx.TEXT_POP_HALO), and how strong it starts.
const POP_HALO := 2.0
const POP_HALO_ALPHA := 0.45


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
