class_name ReadingCard
extends RefCounted
## The Reading's cards as pictures (docs/systems.md, the Reading table): a full face for the table and the reveal,
## a small one for the HUD. The suit's painted card (assets/art/cards/tarot/suit_*.png) is the picture until the
## sixteen are painted, cropped in a window; the number and the name are drawn over it. Drawing only.

## The full face's size, px: the name (18 letters at most), a picture window, three lines of 18 letters, a vote row.
const W := 114
const H := 140
const PAD := 6
const WINDOW_H := 62
const WORDS_TOP := 92
const WORDS_STEP := 10
## The painted card is 124 x 252: the window is cut from it from this row down.
const ART_W := 124
const ART_TOP := 62
## The small card of the HUD, px.
const MINI_W := 13
const MINI_H := 21

const INK := Color("0b0716")
const PAPER := Color("1b1030")
const TEXT := Color("e8dcc0")
## Suit -> [painted file, light colour, deep colour, word on the HUD].
const SUITS := {
	"wands": ["suit_wands", Color("ffb347"), Color("5a2a0a"), "WANDS"],
	"cups": ["suit_cups", Color("8bdcff"), Color("0e2a4a"), "CUPS"],
	"swords": ["suit_swords", Color("d8e0f0"), Color("2a3048"), "SWORDS"],
	"pent": ["suit_pentacles", Color("ffd94d"), Color("3a2c08"), "PENTS"],
}
const NUMBER_WORDS := {1: "ACE", 2: "TWO", 3: "THREE", 4: "FOUR", 5: "FIVE", 6: "SIX", 7: "SEVEN", 8: "EIGHT", 9: "NINE",
	10: "TEN"}


## "r_wands_4" -> "wands".
static func suit_of(key: String) -> String:
	var p := key.split("_")
	return p[1] if p.size() == 3 and SUITS.has(p[1]) else "wands"


## "r_wands_4" -> 4 (an ace is 1).
static func number_of(key: String) -> int:
	var p := key.split("_")
	return int(p[2]) if p.size() == 3 else 1


## The corner mark: A for the ace, else the digits.
static func number_text(key: String) -> String:
	var n := number_of(key)
	return "A" if n == 1 else str(n)


## The HUD's two-line label: the number's word over the suit's.
static func label_of(key: String) -> Array[String]:
	return [str(NUMBER_WORDS.get(number_of(key), "")), str((SUITS[suit_of(key)] as Array)[3])]


static func _row(key: String) -> Array:
	var i := Readings.index_of(key)
	return Readings.ROWS[i] if i >= 0 else ["", "", "", false, {}]


static func name_of(key: String) -> String:
	return str(_row(key)[Readings.NAME])


static func words_of(key: String) -> Array[String]:
	var out: Array[String] = []
	for line: String in str(_row(key)[Readings.WORDS]).split("\n"):
		out.append(line)
	return out


## The painted suit cropped to a window of `size` (the picture of the card, never stretched).
static func _art(ci: CanvasItem, key: String, window: Rect2, top: int) -> void:
	# Each number takes its own band of the tall painting, so two cards of a suit never show the same picture.
	var span := maxi(252 - int(window.size.y) - top, 0)
	top += int(span * (number_of(key) - 1) / 9.0) if number_of(key) > 1 else 0
	var file: String = (SUITS[suit_of(key)] as Array)[0]
	var tex := Art.tex("cards/tarot", file, Vector2i(100000, 252))
	if tex == null:
		ci.draw_rect(window, (SUITS[suit_of(key)] as Array)[2])
		return
	var x := maxi(0, (ART_W - int(window.size.x)) / 2)
	ci.draw_texture_rect_region(tex, window, Rect2(x, top, window.size.x, window.size.y))


## The full face with its top-left at `at`.
static func face(ci: CanvasItem, at: Vector2, key: String, glow: float = 0.0, words: bool = true) -> void:
	var r := Rect2(at.floor(), Vector2(W, H))
	var suit: Array = SUITS[suit_of(key)]
	var light: Color = suit[1]
	if glow > 0.0:
		ci.draw_rect(r.grow(3), Color(light, 0.35 * glow))
	ci.draw_rect(r.grow(1), INK)
	ci.draw_rect(r, light)
	ci.draw_rect(r.grow(-1), PAPER)
	PixelFont.draw_centered(ci, name_of(key), r.get_center().x, r.position.y + 5, 1, light)
	var win := Rect2(r.position + Vector2(PAD, 16), Vector2(W - PAD * 2, WINDOW_H))
	_art(ci, key, win, ART_TOP)
	ci.draw_rect(win.grow(1), light, false, 1.0)
	# The number on a plaque in the window's corner, the suit's word in the other.
	var num := number_text(key)
	var nw := PixelFont.text_width(num, 2)
	var plaque := Rect2(win.position.x + 3, win.end.y - 17, nw + 6, 14)
	ci.draw_rect(plaque, Color(INK, 0.85))
	PixelFont.draw(ci, num, plaque.position + Vector2(3, 0), 2, light)
	var plaque2 := Rect2(win.end.x - 22, win.end.y - 20, 19, 17)
	ci.draw_rect(plaque2, Color(INK, 0.85))
	pip(ci, plaque2.position + Vector2(1.5, 0.5), suit_of(key), light, 2)
	var lines: Array[String] = words_of(key) if words else ([] as Array[String])
	if not words:
		pip(ci, Vector2(r.get_center().x - 16.0, r.position.y + WORDS_TOP + 6.0), suit_of(key), Color(light, 0.8), 4)
	var y := r.position.y + WORDS_TOP + (3 - lines.size()) * WORDS_STEP / 2.0
	for line: String in lines:
		PixelFont.draw_centered(ci, line, r.get_center().x, y, 1, TEXT, INK)
		y += WORDS_STEP


## The back of a card, as the table deals them.
static func back(ci: CanvasItem, at: Vector2) -> void:
	TarotArt.draw_back(ci, Rect2(at.floor(), Vector2(W, H)))


## The HUD card with its top-left at `at`: the suit's picture, the number on it.
static func mini(ci: CanvasItem, at: Vector2, key: String) -> void:
	var r := Rect2(at.floor(), Vector2(MINI_W, MINI_H))
	var light: Color = (SUITS[suit_of(key)] as Array)[1]
	ci.draw_rect(r.grow(1), INK)
	ci.draw_rect(r, light)
	var inner := r.grow(-1)
	ci.draw_rect(inner, PAPER)
	pip(ci, r.position + Vector2(2, 2), suit_of(key), light, 1)
	var num := number_text(key)
	var nw := PixelFont.text_width(num, 1)
	PixelFont.draw(ci, num, Vector2(r.position.x + floorf((MINI_W - nw) / 2.0), r.end.y - 9), 1, light)


## A hand-pixelled suit mark in an 8 x 8 box (`unit` px a pixel): a wand, a cup, a sword or a coin.
static func pip(ci: CanvasItem, at: Vector2, suit: String, c: Color, unit: int) -> void:
	var u := float(unit)
	var rects: Array = []
	match suit:
		"cups":
			rects = [[0, 0, 8, 1], [0, 1, 8, 1], [1, 2, 6, 2], [2, 4, 4, 1], [3, 5, 2, 2], [1, 7, 6, 1]]
		"swords":
			rects = [[3, 0, 2, 1], [3, 1, 2, 4], [1, 5, 6, 1], [3, 6, 2, 1], [2, 7, 4, 1]]
		"pent":
			rects = [[2, 0, 4, 8], [0, 2, 8, 4], [1, 1, 6, 6]]
		_:
			rects = [[5, 0, 3, 2], [4, 2, 2, 1], [3, 3, 2, 1], [2, 4, 2, 1], [1, 5, 2, 1], [0, 6, 2, 2], [3, 1, 1, 1], [6, 3, 1, 1]]
	for q: Array in rects:
		ci.draw_rect(Rect2(at + Vector2(q[0], q[1]) * u, Vector2(q[2], q[3]) * u), c)
	if suit == "pent":
		ci.draw_rect(Rect2(at + Vector2(3, 3) * u, Vector2(2, 2) * u), INK)
