class_name FieldMini
extends Control
## The corner map: a small window of the terrain round her under the coin box, with what the big map (FieldMap, M)
## marks near her: the gate, the waystones (the one she banked at bright), the altars, the shrines, the rite, camps,
## named rares and cursed chests, her story encounter (FieldTale), and her own gravestone (FieldGrave; held at the window's edge while it is farther
## off, so the map always points to it). North is up; she is the blinking dot in the middle. Hidden while the big map
## is open.

const W: float = 480.0
## The window on screen (canvas px, the 480 x 270 canvas) and how much of the field it shows (field px a side).
const RECT: Rect2 = Rect2(W - 70.0, 38.0, 67.0, 67.0)
const SPAN: float = 4800.0
const TEX_SIDE: float = 512.0

var map: FieldMap = null
var world: Dictionary = {}
var hero_at: Vector2 = Vector2.ZERO
var banked_at: int = -1
## Her own gravestone (`FieldGrave.mine`; {} when none stands).
var grave: Dictionary = {}
## Her hero id: her story encounter (FieldTale) is marked, held at the window's edge like her stone.
var hero_id: int = -1
## Deer grazing near her (FieldWild.deer_near, round 6): small fawn dots, the wild life the field holds.
var deer: PackedVector2Array = PackedVector2Array()
## How far round her deer are shown (field px), and their dot's colour.
const DEER_PX: float = 1500.0
const DEER_DOT := Color(0.86, 0.66, 0.42, 0.85)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## A field point in the window (it may fall outside; `inside` says).
func at(p: Vector2) -> Vector2:
	return RECT.get_center() + (p - hero_at) / SPAN * RECT.size.x


func inside(q: Vector2) -> bool:
	return RECT.grow(-2.0).has_point(q)


## A window point pulled in to the window's edge along the line from her dot (a mark that must always show).
static func held(q: Vector2) -> Vector2:
	var r: Rect2 = RECT.grow(-5.0)
	if r.has_point(q):
		return q
	var c: Vector2 = RECT.get_center()
	var d: Vector2 = q - c
	var k: float = minf(r.size.x / 2.0 / maxf(absf(d.x), 0.001), r.size.y / 2.0 / maxf(absf(d.y), 0.001))
	return c + d * k


func _mark(p: Vector2, col: Color, r: float) -> void:
	var q: Vector2 = at(p).round()
	if inside(q):
		draw_rect(Rect2(q - Vector2(r, r), Vector2(r * 2.0 + 1.0, r * 2.0 + 1.0)), col)


func _draw() -> void:
	draw_rect(RECT.grow(2.0), FieldMap.PANEL)
	var tex: Texture2D = map.texture() if map != null else null
	if tex != null:
		# The terrain picture's texels under the window, clamped to the field.
		var k: float = TEX_SIDE / FieldMap.FIELD_PX
		var src := Rect2((hero_at - Vector2(SPAN, SPAN) / 2.0) * k, Vector2(SPAN, SPAN) * k)
		var clip := src.intersection(Rect2(0, 0, TEX_SIDE, TEX_SIDE))
		if clip.has_area():
			var dst := Rect2(RECT.position + (clip.position - src.position) / src.size.x * RECT.size.x, clip.size / src.size.x * RECT.size.x)
			draw_texture_rect_region(tex, dst, clip, Color(1, 1, 1, 0.9))
	for d in deer:
		var dq: Vector2 = at(d).round()
		if inside(dq):
			draw_rect(Rect2(dq, Vector2(1, 1)), DEER_DOT)
	var sites: PackedFloat32Array = world.get("sites", PackedFloat32Array())
	if sites.size() >= 30:
		_mark(Vector2(sites[0], sites[1]), FieldMap.TEXT, 1.5)
		for k in 7:
			_mark(Vector2(sites[4 + k * 2], sites[5 + k * 2]), FieldMap.WAY_COL if k == banked_at else FieldMap.WAY_COL.darkened(0.25), 1.5 if k == banked_at else 1.0)
		for k in 6:
			_mark(Vector2(sites[18 + k * 2], sites[19 + k * 2]), FieldMap.ALTAR_COL, 1.0)
	var quiet: PackedFloat32Array = world.get("quiet", PackedFloat32Array())
	for i in range(0, quiet.size() - 3, 4):
		if quiet[i + 3] >= 0.0:
			_mark(Vector2(quiet[i], quiet[i + 1]), FieldMap.SHRINE_COL, 1.0)
	var chests: PackedFloat32Array = world.get("chests", PackedFloat32Array())
	for i in range(0, chests.size() - 3, 4):
		_mark(Vector2(chests[i], chests[i + 1]), FieldMap.CHEST_COLS[clampi(int(chests[i + 2]), 0, 2)], 1.0)
	var camps: PackedFloat32Array = world.get("camps", PackedFloat32Array())
	for k in range(0, camps.size() - 7, 8):
		if int(camps[k + 2]) != 0:
			_mark(Vector2(camps[k], camps[k + 1]), FieldMap.CAMP_COL, 1.5)
	var rares: PackedFloat32Array = world.get("rares", PackedFloat32Array())
	for k in range(0, rares.size() - 6, 7):
		_mark(Vector2(rares[k], rares[k + 1]), FieldMap.RARE_COL, 1.5)
	var lan: PackedFloat32Array = world.get("lantern", PackedFloat32Array())
	if lan.size() >= 11:
		var lp: Vector2 = at(Vector2(lan[0], lan[1]))
		if inside(lp):
			var lb: float = 0.6 + 0.4 * sin(float(Time.get_ticks_msec()) / 150.0)
			draw_arc(lp, 4.0, 0.0, TAU, 16, Color(FieldLantern.FLAME, lb), 1.0)
	# THE DESCENT's crypt stair: a small cold arrow pointing down.
	var dsc: PackedFloat32Array = world.get("descent", PackedFloat32Array())
	if dsc.size() >= 3 and int(dsc[0]) == 0:
		var dp: Vector2 = at(Vector2(dsc[1], dsc[2])).round()
		if inside(dp):
			draw_colored_polygon(PackedVector2Array([dp + Vector2(-2, -1), dp + Vector2(2, -1), dp + Vector2(0, 2)]), FieldDescent.COLD)
	var rite: PackedFloat32Array = world.get("rite", PackedFloat32Array())
	if rite.size() >= 6:
		var tp: Vector2 = at(Vector2(rite[0], rite[1]))
		if inside(tp):
			var pulse: float = 0.6 + 0.4 * sin(float(Time.get_ticks_msec()) / 180.0)
			draw_arc(tp, 4.0, 0.0, TAU, 16, Color(FieldMap.RITE_COL, pulse), 1.0)
	var tale: Dictionary = FieldTale.mine(world.get("tales", PackedFloat32Array()), hero_id)
	if not tale.is_empty():
		FieldTale.mark(self, held(at(tale["at"] as Vector2)))
	if not grave.is_empty() and bool(grave["here"]):
		FieldGrave.mark(self, held(at(grave["at"] as Vector2)), float(grave["secs"]))
	var on: bool = int(Time.get_ticks_msec() / 300) % 2 == 0
	var c: Vector2 = RECT.get_center().round()
	draw_rect(Rect2(c - Vector2(1, 1), Vector2(3, 3)), FieldMap.HERO_COL if on else FieldMap.HERO_COL.darkened(0.4))
	draw_rect(RECT.grow(2.0), FieldMap.EDGE, false, 1.0)
