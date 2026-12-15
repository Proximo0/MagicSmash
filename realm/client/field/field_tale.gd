class_name FieldTale
extends Control
## Story encounters (rules 6, things to find; realm/core tale.rs, the words in tables/tales.rs): rare, short, written
## events that find one hero out in a field. A tale stands a short walk from her, marked on the corner map and the big
## map; walking to it she reads three lines in a card at the foot of the screen, then the interact key is the first
## choice and walking away the second. What came of it is told in the card for a while after. The tales come from
## `RealmLink.world().tales` (x, y px, row, state 1 waits 2 met 3 leads on 4 a trial, hero, seconds left: six a tale),
## the words from `RealmLink.tale_words(row)` (the core's own), the outcomes from the event rows (rank 28: hero, row,
## state, outcome). FieldWorld draws the tales on the ground, FieldMini and FieldMap their marks.

const STRIDE: int = 6
const EV_TALE: int = 28
## The core's states and event states (realm/core tables/tales.rs).
const WAITS: int = 1
const MET: int = 2
const LEADS: int = 3
const TRIAL: int = 4
const FOUND: int = 1
const SPOKE: int = 2
const TOOK: int = 3
const LEFT: int = 4
const REACHED: int = 5
const STOOD: int = 6
const FADED: int = 7
const OUT_CHEST: int = 1
const OUT_AMBUSH: int = 3
const OUT_CURSE: int = 5
const OUT_TRIAL: int = 7
## She has reached it within this (px); walking this far from it is the second choice; she reads this long first
## (realm/core TALE_MEET_PX, TALE_LEAVE_PX, TALE_READ).
const MEET_PX: float = 72.0
const LEAVE_PX: float = 300.0
const READ_S: float = 2.0
## While a tale is read (met) a story ward of this radius stands round it, with the neutral ring past it (realm/core
## TALE_WARD_PX, ward.rs): monsters are held outside and nobody in it strikes or is struck.
const WARD_PX: float = 128.0
const WARD_COL: Color = Color(1.0, 0.86, 0.6)
## How long the card tells what came of a choice (s).
const TOLD_S: float = 7.0
## The card's foot stands this far over the screen's (clear of the skill bar), and a line's height (canvas px).
const BOTTOM: float = 60.0
const LINE_H: float = 11.0
const INK: Color = Color(0.05, 0.04, 0.05, 0.9)
const EDGE: Color = Color(0.75, 0.6, 0.3)
const TEXT: Color = Color(0.92, 0.9, 0.82)
const DIM: Color = Color(0.68, 0.64, 0.56)
const TITLE: Color = Color(0.95, 0.78, 0.4)
## A tale's light on the ground and on the maps: a pale candle flame.
const FLAME: Color = Color(1.0, 0.84, 0.5)
const OTHERS: Color = Color(0.7, 0.66, 0.6)

var world: Dictionary = {}
var me: int = -1
var hero_at: Vector2 = Vector2.ZERO
var key_name: String = "F"
## The tale she is in (`mine`), the time she reached it (s), and what was last told: {lines, until}.
var _met_at: float = -1.0
var _told: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Screenshots (--fake=tale): she has read long enough to choose.
func fake_read() -> void:
	_met_at = Time.get_ticks_msec() / 1000.0 - READ_S - 1.0


## Tale `kind`'s words from the core (a small dictionary; a static cache would hold this script past exit).
static func words(kind: int) -> Dictionary:
	return RealmLink.tale_words(kind)


## Her own tale in `tales` (the world's floats): {} when none, else `at` (field px), `kind`, `state`, `secs` left.
static func mine(tales: PackedFloat32Array, hero: int) -> Dictionary:
	for i in range(0, tales.size() - STRIDE + 1, STRIDE):
		if int(tales[i + 4]) == hero:
			return {"at": Vector2(tales[i], tales[i + 1]), "kind": int(tales[i + 2]), "state": int(tales[i + 3]), "secs": tales[i + 5]}
	return {}


## The line told for an event of her tale, or "" (a lead's new place and a tale's meeting tell nothing here).
static func told_line(kind: int, state: int, outcome: int) -> String:
	var w: Dictionary = words(kind)
	if w.is_empty():
		return ""
	match state:
		TOOK, LEFT, REACHED:
			var key: String = "took" if state == TOOK else ("left" if state == LEFT else "found")
			var outs: PackedInt32Array = w[key + "_out"]
			var lines: PackedStringArray = w[key]
			# The plain end and the twist may share an outcome: the plain line then (it is the likelier).
			return lines[1] if outs[0] != outcome and outs[1] == outcome else lines[0]
		STOOD:
			return "They are done. The road is quiet, and you are paid." if outcome == OUT_CHEST else "You fell. The tale ends without you."
		FADED:
			return "Whatever waited there is gone."
	return ""


## An event row of her tale (`ev` from `i`): what the card should tell, and a sound name ("" for none).
func on_event(ev: PackedInt32Array, i: int) -> String:
	var kind: int = ev[i + 2]
	var state: int = ev[i + 3]
	var outcome: int = ev[i + 4]
	if state == SPOKE:
		_met_at = Time.get_ticks_msec() / 1000.0
		_told = {}
		return "tale_met"
	if state == FOUND:
		return "tale_found" if outcome == 0 else ""
	var line: String = told_line(kind, state, outcome)
	if not line.is_empty():
		_told = {"name": String(words(kind).get("name", "")), "line": line, "until": Time.get_ticks_msec() / 1000.0 + TOLD_S}
	match outcome:
		OUT_CHEST:
			return "chest_open"
		OUT_AMBUSH, OUT_TRIAL, OUT_CURSE:
			return "bad"
	return "tale_end"


func _txt(p: Vector2, s: String, col: Color, style: String = "jersey10") -> void:
	var f: Font = UiKit.face(style)
	var fs: int = UiKit.crisp(style)
	var base: Vector2 = (p + Vector2(0, UiKit.cap(style))).round()
	f.draw_string(get_canvas_item(), base + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.85))
	f.draw_string(get_canvas_item(), base, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _width(s: String, style: String = "jersey10") -> float:
	return UiKit.face(style).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.crisp(style)).x


func _draw() -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	var t: Dictionary = mine(world.get("tales", PackedFloat32Array()), me)
	var size: Vector2 = get_viewport_rect().size
	var bottom: float = size.y - BOTTOM
	if not t.is_empty() and int(t["state"]) == MET:
		var w: Dictionary = words(int(t["kind"]))
		if w.is_empty():
			return
		var lines: PackedStringArray = w["lines"]
		var take: String = "[%s] %s" % [key_name, String(w["take"])]
		var away: String = "WALK AWAY: %s" % String(w["leave"])
		var cw: float = _card_w(lines, [take, away])
		var h: float = 8.0 + (lines.size() + 3) * LINE_H + 6.0
		var x: float = roundf((size.x - cw) / 2.0)
		var y: float = roundf(bottom - h)
		_card(Rect2(x, y, cw, h))
		_txt(Vector2(x + 8, y + 5), String(w["name"]), TITLE)
		for k in lines.size():
			_txt(Vector2(x + 8, y + 5 + (k + 1) * LINE_H), lines[k], TEXT)
		var ready: bool = _met_at >= 0.0 and now - _met_at >= READ_S
		var cy: float = y + 9 + (lines.size() + 1) * LINE_H
		_txt(Vector2(x + 8, cy), take, TITLE if ready else DIM)
		_txt(Vector2(x + 8, cy + LINE_H), away, DIM)
		# How far she has walked from it: the second choice comes nearer as she goes.
		var gone: float = clampf(hero_at.distance_to(t["at"] as Vector2) / LEAVE_PX, 0.0, 1.0)
		draw_rect(Rect2(x + 1, y + h - 3, (cw - 2) * gone, 2), Color(DIM, 0.6))
		return
	if not t.is_empty() and int(t["state"]) == TRIAL:
		var s: String = "STAND: %d" % ceili(float(t["secs"]))
		var sw: float = _width(s) + 16.0
		_card(Rect2(roundf((size.x - sw) / 2.0), bottom - LINE_H - 8, sw, LINE_H + 8))
		_txt(Vector2(roundf((size.x - sw) / 2.0) + 8, bottom - LINE_H - 4), s, TITLE)
	if not _told.is_empty() and now < float(_told["until"]):
		var line: String = String(_told["line"])
		var cw2: float = _card_w(PackedStringArray([line, String(_told["name"])]), [])
		var h2: float = 8.0 + 2.0 * LINE_H + 4.0
		var x2: float = roundf((size.x - cw2) / 2.0)
		var y2: float = roundf(bottom - h2)
		_card(Rect2(x2, y2, cw2, h2))
		_txt(Vector2(x2 + 8, y2 + 5), String(_told["name"]), TITLE)
		_txt(Vector2(x2 + 8, y2 + 5 + LINE_H), _fit(line, cw2 - 16), TEXT)


## The card's width: its widest line and 16 px, within the screen.
func _card_w(lines: PackedStringArray, more: Array) -> float:
	var m: float = 0.0
	for l in lines:
		m = maxf(m, _width(l))
	for l in more:
		m = maxf(m, _width(String(l)))
	return minf(m + 16.0, get_viewport_rect().size.x - 16.0)


func _fit(s: String, w: float) -> String:
	var t: String = s
	while t.length() > 4 and _width(t) > w:
		t = t.left(t.length() - 1)
	return t


func _card(r: Rect2) -> void:
	draw_rect(r, INK)
	draw_rect(r, EDGE, false, 1.0)
	draw_rect(r.grow(-2.0), Color(EDGE, 0.3), false, 1.0)


## The tales on the ground (FieldWorld): a candle on a stone for each in view, hers bright with a ring to step into,
## the others dim; where hers leads on, a lantern's trail of sparks.
static func draw_world(ci: CanvasItem, tales: PackedFloat32Array, hero: int, view: Rect2, w: float, wall: float) -> void:
	for i in range(0, tales.size() - STRIDE + 1, STRIDE):
		var p := Vector2(tales[i], tales[i + 1]).round()
		if not view.grow(WARD_PX + FieldWorld.NEUTRAL_PX).has_point(p):
			continue
		var own: bool = int(tales[i + 4]) == hero
		var state: int = int(tales[i + 3])
		var beat: float = 0.5 + 0.5 * sin(wall * 2.6 + p.x * 0.01)
		var col: Color = FLAME if own else OTHERS
		if state == MET:
			var rise: float = 0.85 + 0.15 * beat
			ci.draw_circle(p, WARD_PX, Color(WARD_COL.r, WARD_COL.g, WARD_COL.b, 0.06 * rise))
			ci.draw_arc(p, WARD_PX, 0.0, TAU, 64, Color(WARD_COL.r, WARD_COL.g, WARD_COL.b, 0.5 * rise), 2.0 * w, true)
			FieldWorld.draw_neutral(ci, p, WARD_PX, WARD_COL, w, wall)
		if own and state != TRIAL:
			ci.draw_circle(p, MEET_PX, Color(col.r, col.g, col.b, 0.03 + 0.03 * beat))
			ci.draw_arc(p, MEET_PX, 0.0, TAU, 40, Color(col.r, col.g, col.b, 0.25 + 0.25 * beat), 1.5 * w, true)
		# the stone
		ci.draw_rect(Rect2(p + Vector2(-7, -4), Vector2(14, 8)), Color(0.22, 0.2, 0.2))
		ci.draw_rect(Rect2(p + Vector2(-7, -4), Vector2(14, 2)), Color(0.32, 0.3, 0.3))
		# the candle and its flame
		ci.draw_rect(Rect2(p + Vector2(-1, -12), Vector2(3, 8)), Color(0.85, 0.82, 0.72))
		var fl: float = 0.8 + 0.2 * sin(wall * 9.0 + p.y)
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-2, -12), p + Vector2(0.5, -12 - 7 * fl), p + Vector2(3, -12)]), Color(col.r, col.g * 0.85, col.b * 0.5, 0.95))
		ci.draw_circle(p + Vector2(0.5, -15), 10.0 + 3.0 * beat, Color(col.r, col.g, col.b, 0.07 if own else 0.03))
		if own and state == LEADS:
			for k in 5:
				var a: float = fmod(wall * 0.7 + k * 0.2, 1.0)
				ci.draw_rect(Rect2((p + Vector2(sin(wall * 3.0 + k) * 6.0, -20.0 - a * 30.0)).round(), Vector2(1, 1)), Color(FLAME, 1.0 - a))


## Her tale's mark on a map at `q` (canvas px): a small flame on a dark square, blinking while it waits for her.
static func mark(ci: CanvasItem, q: Vector2) -> void:
	var o: Vector2 = q.round()
	var on: bool = int(Time.get_ticks_msec() / 350) % 2 == 0
	ci.draw_rect(Rect2(o + Vector2(-3, -3), Vector2(7, 7)), Color(0, 0, 0, 0.85))
	ci.draw_rect(Rect2(o + Vector2(-1, -2), Vector2(3, 5)), FLAME if on else FLAME.darkened(0.35))
	ci.draw_rect(Rect2(o + Vector2(0, -3), Vector2(1, 1)), Color(1, 1, 0.9))
