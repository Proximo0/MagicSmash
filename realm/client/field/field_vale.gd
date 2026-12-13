class_name FieldVale
extends Node2D
## The vale (docs/realm/rules.md, the vale): the first field's sheltered ground round its gate, where a new hero
## learns the game. Draws its four teaching stones (standing stones with a carved sign, a soft light when she is
## near) from `world().vale` (gate x, y, radius px, then x, y, lesson a stone), and says which lesson she stands by
## and what each one teaches; the HUD shows the lesson (FieldHud.vale_lesson).

## A stone's lesson is read within this many px of it.
const READ_PX: float = 70.0
const STONE: Color = Color(0.56, 0.55, 0.5)
const STONE_DARK: Color = Color(0.36, 0.35, 0.33)
const MOSS: Color = Color(0.34, 0.5, 0.27)
const CARVE: Color = Color(0.95, 0.84, 0.5)
## The lessons, in the order she meets them: a title and what it teaches. Each `%s` in a line is a key, filled by
## `lines` from LINE_KEYS (the ShellSettings actions of each line, in order).
const TITLES: Array[String] = ["MOVING", "FIGHTING", "THE GRAVESTONE", "GATHERING"]
const TEXTS: Array[Array] = [
	["Walk with %s %s %s %s (or the arrow keys).", "The shrine here keeps you safe: nothing hunts on it.", "The beasts of the vale are slow. Walk north."],
	["Your attacks strike the nearest foe on their own.", "Keep moving and let them come to you.", "%s casts your skill; more skills come as you rise."],
	["If you fall, a GRAVESTONE stands where you fell.", "It keeps your coin and the XP you had not banked.", "Come back within 15 minutes, hold %s at it: yours again."],
	["Hold %s at a vein, a seam or nightshade to gather.", "At the pond, hold %s to fish; at a cairn, draw essence.", "THE JETTY, THE HEARTH and THE FORGE wait in town."],
]
const LINE_KEYS: Array[Array] = [
	[["up", "left", "down", "right"], [], []],
	[[], [], ["skill1"]],
	[[], [], ["interact"]],
	[["interact"], ["interact"], []],
]

var vale: PackedFloat32Array = PackedFloat32Array()
var view: Rect2 = Rect2()
var hero_at: Vector2 = Vector2.ZERO


static func stone_count(v: PackedFloat32Array) -> int:
	return maxi(0, (v.size() - 3) / 3)


## Is `at` in the vale?
static func inside(v: PackedFloat32Array, at: Vector2) -> bool:
	return v.size() >= 3 and at.distance_to(Vector2(v[0], v[1])) <= v[2]


## The lesson of the stone she stands by, or -1.
static func lesson_near(v: PackedFloat32Array, at: Vector2) -> int:
	for k in stone_count(v):
		var i: int = 3 + k * 3
		if at.distance_to(Vector2(v[i], v[i + 1])) <= READ_PX:
			return int(v[i + 2])
	return -1


## A lesson's lines with her keys in them (`key` turns an action into its label).
static func lines(lesson: int, key: Callable) -> PackedStringArray:
	var out: PackedStringArray = []
	if lesson < 0 or lesson >= TEXTS.size():
		return out
	var per_line: Array = LINE_KEYS[lesson]
	for n in TEXTS[lesson].size():
		var s: String = TEXTS[lesson][n]
		var acts: Array = per_line[n]
		if not acts.is_empty():
			var labels: Array = []
			for a in acts:
				labels.append(String(key.call(a)))
			s = s % labels
		out.append(s)
	return out


func _draw() -> void:
	var t: float = Time.get_ticks_msec() / 1000.0
	for k in stone_count(vale):
		var i: int = 3 + k * 3
		var c := Vector2(vale[i], vale[i + 1])
		if not view.grow(40.0).has_point(c):
			continue
		_stone(c, int(vale[i + 2]), hero_at.distance_to(c) <= READ_PX, t)


## A standing stone with moss at its foot and its lesson's sign carved in it; it glows while she reads it.
func _stone(c: Vector2, lesson: int, near: bool, t: float) -> void:
	draw_set_transform(c + Vector2(0, 2), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 11.0, Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if near:
		var a: float = 0.18 + 0.08 * sin(t * 3.0)
		draw_circle(c + Vector2(0, -12), 22.0, Color(CARVE, a * 0.5))
	var body := PackedVector2Array([c + Vector2(-7, 1), c + Vector2(-8, -18), c + Vector2(-4, -26), c + Vector2(4, -27), c + Vector2(8, -19), c + Vector2(7, 1)])
	draw_colored_polygon(body, STONE)
	draw_colored_polygon(PackedVector2Array([c + Vector2(3, 1), c + Vector2(4, -26), c + Vector2(8, -19), c + Vector2(7, 1)]), STONE_DARK)
	draw_polyline(body + PackedVector2Array([body[0]]), Color(0.18, 0.17, 0.16), 1.0)
	for m in [Vector2(-7, 0), Vector2(-3, 1), Vector2(5, 1), Vector2(8, 0)]:
		draw_rect(Rect2(c + m + Vector2(-1, -2), Vector2(3, 2)), MOSS)
	var col: Color = CARVE if near else Color(CARVE, 0.55)
	var o: Vector2 = c + Vector2(0, -14)
	match lesson:
		0:  # A foot's path: an arrow pointing on.
			draw_line(o + Vector2(0, 6), o + Vector2(0, -6), col, 1.5)
			draw_line(o + Vector2(-3, -3), o + Vector2(0, -6), col, 1.5)
			draw_line(o + Vector2(3, -3), o + Vector2(0, -6), col, 1.5)
		1:  # Two crossed blades.
			draw_line(o + Vector2(-4, 5), o + Vector2(4, -5), col, 1.5)
			draw_line(o + Vector2(4, 5), o + Vector2(-4, -5), col, 1.5)
		2:  # A small gravestone.
			draw_rect(Rect2(o + Vector2(-3, -3), Vector2(6, 8)), col, false, 1.0)
			draw_line(o + Vector2(0, -2), o + Vector2(0, 3), col, 1.0)
			draw_line(o + Vector2(-2, 0), o + Vector2(2, 0), col, 1.0)
		_:  # A fish.
			draw_arc(o, 3.5, 0.0, TAU, 10, col, 1.2)
			draw_line(o + Vector2(3, 0), o + Vector2(6, -3), col, 1.2)
			draw_line(o + Vector2(3, 0), o + Vector2(6, 3), col, 1.2)
