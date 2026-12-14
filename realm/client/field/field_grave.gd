class_name FieldGrave
extends RefCounted
## The gravestone (rules 7). A hero who falls, or flees a field, leaves all she carries at a stone where she fell:
## the coin and class XP she had not banked, her belt's charges and her whole bag. It stands fifteen minutes; she
## takes it all back by holding interact beside it, and nobody else can. Its time up, what it held is gone.
## Her own stone comes from `RealmLink.hero_view()` (`grave_left` ticks, 0: none; `grave_field`; `grave_x`, `grave_y`
## px; `grave_coin`, `grave_xp`; `grave_hold` ticks of interact held at it) and is drawn with her name and its
## countdown. Other heroes' stones in this field come from `RealmLink.world().graves` (x, y px, seconds left; three
## floats a stone) and are plain. FieldWorld draws the stones, FieldHud the prompt, the pointer by the corner map
## and the fall's lines, FieldMini and FieldMap its mark.

const TICKS_PER_S: float = 20.0
## Stand this near her stone and hold interact this long to take it back (realm/core GRAVE_PX, GRAVE_HOLD).
const TAKE_PX: float = 40.0
const HOLD_TICKS: float = 20.0
## How long a new stone stands (realm/core GRAVE_TICKS), in seconds.
const STANDS_S: float = 900.0
## The countdown turns red under this many seconds.
const LATE_S: float = 120.0
## A stone is drawn this much over its pixel size, to read beside the figures.
const SCALE: float = 2.0
const STRIDE: int = 3
## The name's line over the clock's, as a part of the font's size.
const LINE: float = 0.75
const SLAB: Color = Color(0.6, 0.62, 0.68)
const EARTH: Color = Color(0.27, 0.2, 0.15)
const MOSS: Color = Color(0.3, 0.42, 0.26)
const PALE: Color = Color(0.82, 0.9, 1.0)
const GOLD: Color = Color(1.0, 0.82, 0.4)
const LATE: Color = Color(0.95, 0.3, 0.25)
## Her stone's mark on the corner map and the field map.
const MARK: Color = Color(0.9, 0.94, 1.0)
const COMPASS: Array[String] = ["EAST", "SOUTH-EAST", "SOUTH", "SOUTH-WEST", "WEST", "NORTH-WEST", "NORTH", "NORTH-EAST"]
const COMPASS_SHORT: Array[String] = ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]


## Her own stone from the hero's dictionary: {} when none stands, else `at` (field px), `secs` left, `field`,
## `here` (it stands in the field she is in, `field`), `coin`, `xp` and `hold` (ticks of interact held at it).
static func mine(hero: Dictionary, field: int) -> Dictionary:
	var left: int = int(hero.get("grave_left", 0))
	if left <= 0:
		return {}
	var f: int = int(hero.get("grave_field", -1))
	return {"at": Vector2(float(hero.get("grave_x", 0.0)), float(hero.get("grave_y", 0.0))), "secs": float(left) / TICKS_PER_S,
		"field": f, "here": f == field, "coin": int(hero.get("grave_coin", 0)), "xp": int(hero.get("grave_xp", 0)),
		"hold": int(hero.get("grave_hold", 0))}


## Minutes and seconds: "14:05".
static func clock(secs: float) -> String:
	var s: int = maxi(ceili(secs), 0)
	return "%d:%02d" % [s / 60, s % 60]


## The compass point (0 east, clockwise) from one field point to another.
static func point(from: Vector2, to: Vector2) -> int:
	return posmod(roundi((to - from).angle() / (PI / 4.0)), 8)


## How far and which way, in yards (GameNames.PX_PER_YARD): "39 YARDS NORTH-EAST" (620 px, to the nearest ten
## px first), or "39 NE" in short.
static func bearing(from: Vector2, to: Vector2, short: bool = false) -> String:
	var px: int = snappedi(roundi(from.distance_to(to)), 10)
	var yd: int = maxi(1, roundi(float(px) / float(GameNames.PX_PER_YARD)))
	if short:
		return "%d %s" % [yd, COMPASS_SHORT[point(from, to)]]
	return "%d %s %s" % [yd, "YARD" if yd == 1 else "YARDS", COMPASS[point(from, to)]]


## Is she within reach of her own stone (`g` from `mine`)?
static func near(g: Dictionary, hero_at: Vector2) -> bool:
	return not g.is_empty() and bool(g["here"]) and hero_at.distance_to(g["at"] as Vector2) <= TAKE_PX


## The HUD's line beside her own stone: {} away from it, else `line` and `work` (0..1 of the hold done, -1 before
## she holds).
static func prompt(g: Dictionary, hero_at: Vector2, key: String) -> Dictionary:
	if not near(g, hero_at):
		return {}
	var hold: int = int(g["hold"])
	if hold > 0:
		return {"line": "TAKING BACK WHAT YOU LEFT HERE", "work": clampf(float(hold) / HOLD_TICKS, 0.0, 1.0)}
	return {"line": "HOLD %s  TAKE BACK ALL YOU LEFT HERE" % key, "work": -1.0}


## What a stone holds, in words: "312 COIN, 1,240 XP AND YOUR BAG".
static func holds(coin: int, xp: int) -> String:
	var parts := PackedStringArray()
	if coin > 0:
		parts.append("%s COIN" % GameNames.commas(coin))
	if xp > 0:
		parts.append("%s XP" % GameNames.commas(xp))
	if parts.is_empty():
		return "YOUR BAG"
	return ", ".join(parts) + " AND YOUR BAG"


## The fall's lines about her stone (`g` from `mine`; {}: none was raised): where it stands from where she woke,
## and how long she has.
static func fall_lines(g: Dictionary, hero_at: Vector2, key: String) -> PackedStringArray:
	if g.is_empty():
		return PackedStringArray()
	var where: String = "IT LIES AT YOUR GRAVESTONE, %s OF HERE" % bearing(hero_at, g["at"] as Vector2)
	if not bool(g["here"]):
		var f: int = int(g["field"])
		where = "IT LIES AT YOUR GRAVESTONE IN %s" % (GameNames.FIELDS[f] if f >= 0 and f < GameNames.FIELDS.size() else "ANOTHER FIELD")
	return PackedStringArray([where, "HOLD %s THERE WITHIN %s, OR IT IS GONE" % [key, clock(float(g["secs"]))]])


## One stone standing on `p` (the middle of its foot), in its own pixels: a shadow, a mound of turned earth, a
## round-topped slab lit from the left with a cross cut in it, a crack and moss at its foot. Another hero's is
## darker and bare; her own has a candle burning beside it.
static func stone(ci: CanvasItem, p: Vector2, own: bool, wall: float) -> void:
	var slab: Color = SLAB if own else SLAB.darkened(0.35)
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-8, 0), p + Vector2(8, 0), p + Vector2(12, 3), p + Vector2(-5, 3)]), Color(0, 0, 0, 0.35))
	ci.draw_rect(Rect2(p + Vector2(-9, -2), Vector2(18, 3)), EARTH)
	ci.draw_rect(Rect2(p + Vector2(-7, -3), Vector2(14, 1)), EARTH.lightened(0.12))
	ci.draw_rect(Rect2(p + Vector2(-6, -17), Vector2(12, 15)), slab)
	ci.draw_rect(Rect2(p + Vector2(-5, -19), Vector2(10, 2)), slab)
	ci.draw_rect(Rect2(p + Vector2(-3, -20), Vector2(6, 1)), slab)
	ci.draw_rect(Rect2(p + Vector2(-6, -17), Vector2(2, 15)), slab.lightened(0.28))
	ci.draw_rect(Rect2(p + Vector2(-5, -19), Vector2(2, 2)), slab.lightened(0.28))
	ci.draw_rect(Rect2(p + Vector2(-3, -20), Vector2(3, 1)), slab.lightened(0.28))
	ci.draw_rect(Rect2(p + Vector2(4, -17), Vector2(2, 15)), slab.darkened(0.3))
	ci.draw_rect(Rect2(p + Vector2(3, -19), Vector2(2, 2)), slab.darkened(0.3))
	ci.draw_rect(Rect2(p + Vector2(-1, -16), Vector2(2, 9)), slab.darkened(0.6))
	ci.draw_rect(Rect2(p + Vector2(-3, -13), Vector2(6, 2)), slab.darkened(0.6))
	ci.draw_rect(Rect2(p + Vector2(2, -6), Vector2(1, 3)), slab.darkened(0.5))
	ci.draw_rect(Rect2(p + Vector2(1, -4), Vector2(1, 2)), slab.darkened(0.5))
	ci.draw_rect(Rect2(p + Vector2(-6, -4), Vector2(3, 2)), MOSS)
	ci.draw_rect(Rect2(p + Vector2(-5, -6), Vector2(1, 2)), MOSS.lightened(0.15))
	if own:
		var flick: float = 0.7 + 0.3 * sin(wall * 9.0) * sin(wall * 5.3)
		ci.draw_rect(Rect2(p + Vector2(8, -5), Vector2(2, 4)), Color(0.9, 0.86, 0.74))
		ci.draw_rect(Rect2(p + Vector2(8, -7), Vector2(2, 2)), Color(1.0, 0.7, 0.25, flick))
		ci.draw_circle(p + Vector2(9, -6), 4.0, Color(1.0, 0.6, 0.2, 0.14 * flick))


## A label centred over `top` in the field: crisp at the size `fs`, a pixel of shadow, scaled by `k` in the world.
static func _label(ci: CanvasItem, top: Vector2, s: String, col: Color, fs: int, k: float) -> void:
	var f: Font = UiKit.font()
	var half: float = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / 2.0
	ci.draw_set_transform(top, 0.0, Vector2(k, k))
	ci.draw_string(f, Vector2(-half + 1, 1).round(), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.85))
	ci.draw_string(f, Vector2(-half, 0).round(), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	ci.draw_set_transform(Vector2.ZERO)


## Draws the stones in `view` on `ci` (inside its `_draw`): the other heroes' first, then her own (`g` from `mine`)
## with the ring of its reach, her `name` and the time it has left over it. `w` is a screen pixel in field px, `fs`
## the label's crisp font size and `k` its scale in the world.
static func draw(ci: CanvasItem, g: Dictionary, others: PackedFloat32Array, name: String, view: Rect2, w: float, wall: float, fs: int, k: float) -> void:
	for i in range(0, others.size() - STRIDE + 1, STRIDE):
		var c := Vector2(others[i], others[i + 1]).round()
		if not view.grow(60).has_point(c):
			continue
		ci.draw_set_transform(c * (1.0 - SCALE), 0.0, Vector2(SCALE, SCALE))
		stone(ci, c, false, wall)
		ci.draw_set_transform(Vector2.ZERO)
	if g.is_empty() or not bool(g["here"]):
		return
	var p: Vector2 = (g["at"] as Vector2).round()
	if not view.grow(80).has_point(p):
		return
	var beat: float = 0.5 + 0.5 * sin(wall * 2.2)
	ci.draw_circle(p, TAKE_PX, Color(PALE.r, PALE.g, PALE.b, 0.04 + 0.03 * beat))
	ci.draw_arc(p, TAKE_PX, 0.0, TAU, 40, Color(PALE.r, PALE.g, PALE.b, 0.3 + 0.25 * beat), 1.5 * w, true)
	ci.draw_set_transform(p * (1.0 - SCALE), 0.0, Vector2(SCALE, SCALE))
	stone(ci, p, true, wall)
	ci.draw_set_transform(Vector2.ZERO)
	var hold: int = int(g["hold"])
	if hold > 0:
		ci.draw_arc(p + Vector2(0, -20), 30.0, 0.0, TAU, 40, Color(0, 0, 0, 0.45), 4.0 * w, true)
		ci.draw_arc(p + Vector2(0, -20), 30.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(float(hold) / HOLD_TICKS, 0.0, 1.0), 40, GOLD, 2.5 * w, true)
	var secs: float = float(g["secs"])
	var line: float = float(fs) * k * LINE
	_label(ci, p + Vector2(0, -48.0 - line), name if not name.is_empty() else "YOUR GRAVE", PALE, fs, k)
	_label(ci, p + Vector2(0, -48.0), clock(secs), LATE if secs < LATE_S else GOLD, fs, k)


## Her stone's mark on a map at `q` (canvas px): a small pale headstone with a dark rim, red when its time is short.
static func mark(ci: CanvasItem, q: Vector2, secs: float) -> void:
	var col: Color = LATE if secs < LATE_S and int(Time.get_ticks_msec() / 400) % 2 == 0 else MARK
	var o: Vector2 = q.round()
	ci.draw_rect(Rect2(o + Vector2(-3, -4), Vector2(7, 8)), Color(0, 0, 0, 0.85))
	ci.draw_rect(Rect2(o + Vector2(-2, -2), Vector2(5, 5)), col)
	ci.draw_rect(Rect2(o + Vector2(-1, -3), Vector2(3, 1)), col)
	ci.draw_rect(Rect2(o + Vector2(0, -1), Vector2(1, 3)), Color(0, 0, 0, 0.7))
	ci.draw_rect(Rect2(o + Vector2(-1, 0), Vector2(3, 1)), Color(0, 0, 0, 0.7))
