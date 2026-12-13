class_name FieldMenu
extends Control
## The field's own menu, opened with Esc, drawn over the 480 x 270 canvas. The field does not wait: the menu only
## stops her own keys from moving her. Rows: RESUME, the four sound bars (left and right change them by a tenth,
## saved when the menu shuts), and FLEE (rules 7: leave now and she dies where she stands; all she carries stays at
## her gravestone there, as at a fall. The gate and a waystone keep it all). FLEE asks twice: the first Enter or
## click arms it and says what it costs, the second leaves; choosing another row or shutting the menu disarms it.
## Up and down or a mouse pointer choose a row; Enter, Space or a click acts. The bars are the settings screen's
## own (`ShellSettings.LEVELS`).

enum { NONE, RESUME, FLEE }
const W: float = 480.0
const H: float = 270.0
const BOX_W: float = 236.0
const ROW_H: float = 16.0
const TOP: float = 34.0
const BAR_W: float = 60.0
## What a row's words and the line under the rows may take of the box (canvas px).
const ROW_TEXT_W: float = BOX_W - 34.0
const FOOT_W: float = BOX_W - 12.0
const STEP: float = 0.1
const FILL: Color = Color(0.05, 0.03, 0.07, 0.94)
const EDGE: Color = Color(0.72, 0.58, 0.34)
const SHADE: Color = Color(0, 0, 0, 0.6)
const TEXT: Color = Color(0.92, 0.92, 0.85)
const DIM: Color = Color(0.6, 0.6, 0.62)
const GOLD: Color = Color(0.95, 0.78, 0.38)
const BLOOD: Color = Color(0.9, 0.35, 0.3)

var open: bool = false
var row: int = 0
## Gravestones are raised where she is (a field; `RealmLink.world().graves_here`). In a vault or the duel yard there
## are none: fleeing loses what the run brought and her bag is not touched.
var stones: bool = true
## FLEE was chosen once: the next Enter or click on it leaves.
var armed: bool = false
## Where each row was drawn (canvas px), for the mouse.
var rects: Array[Rect2] = []
var _changed: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Row ids, top to bottom: "resume", each LEVELS id, "flee".
static func rows() -> Array[String]:
	var r: Array[String] = ["resume"]
	for l in ShellSettings.LEVELS:
		r.append(String(l[0]))
	r.append("flee")
	return r


func toggle() -> void:
	set_open(not open)


func set_open(v: bool) -> void:
	if open and not v and _changed:
		ShellSettings.save_file()
		_changed = false
	open = v
	visible = v
	armed = false
	if v:
		row = 0
		Sfx.play("ui_open")
	queue_redraw()


## What FLEE costs, for its row and the line under the rows (each within `ROW_TEXT_W` and `FOOT_W`).
func flee_words() -> PackedStringArray:
	if stones:
		return PackedStringArray(["FLEE: DIE HERE, DROP ALL", "YOUR GRAVE KEEPS IT 15 MINUTES"])
	return PackedStringArray(["FLEE: LOSE THIS RUN'S HAUL", "NOTHING IS BANKED WHEN YOU FLEE"])


## The width of `s` in the menu's text face (canvas px).
static func text_width(s: String) -> float:
	return UiKit.face("jersey10").get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.crisp("jersey10")).x


## A key while open: what the field must do (NONE, RESUME, FLEE). Every key is the menu's while it is open.
func key(code: int) -> int:
	var ids: Array[String] = rows()
	match code:
		KEY_UP, KEY_W:
			row = posmod(row - 1, ids.size())
			armed = false
			Sfx.play("ui_click")
		KEY_DOWN, KEY_S:
			row = posmod(row + 1, ids.size())
			armed = false
			Sfx.play("ui_click")
		KEY_LEFT, KEY_A:
			_nudge(ids[row], -1)
		KEY_RIGHT, KEY_D:
			_nudge(ids[row], 1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_F:
			return _act(ids[row])
	queue_redraw()
	return NONE


## A click at a canvas point: the row under it acts (a bar's left half lowers it, the right half raises it).
func click(p: Vector2) -> int:
	var ids: Array[String] = rows()
	for i in rects.size():
		if rects[i].has_point(p):
			row = i
			if ids[i] != "flee":
				armed = false
			if ids[i] == "resume" or ids[i] == "flee":
				return _act(ids[i])
			_nudge(ids[i], -1 if p.x < rects[i].get_center().x else 1)
			queue_redraw()
	return NONE


func hover(p: Vector2) -> void:
	for i in rects.size():
		if rects[i].has_point(p) and row != i:
			row = i
			armed = false
			queue_redraw()


func _act(id: String) -> int:
	match id:
		"resume":
			set_open(false)
			return RESUME
		"flee":
			if not armed:
				armed = true
				Sfx.play("ui_click")
				queue_redraw()
				return NONE
			set_open(false)
			return FLEE
	return NONE


func _nudge(id: String, dir: int) -> void:
	if id == "resume" or id == "flee":
		return
	ShellSettings.set_level(id, snappedf(ShellSettings.level(id) + STEP * dir, 0.05))
	ShellSettings.apply(null)
	_changed = true
	Sfx.play("ui_click")


func _draw() -> void:
	rects.clear()
	if not open:
		return
	draw_rect(Rect2(0, 0, W, H), SHADE)
	var ids: Array[String] = rows()
	var rows_y: float = TOP + 50.0
	var box := Rect2(roundf((W - BOX_W) / 2.0), TOP, BOX_W, 50.0 + ids.size() * ROW_H + 22.0)
	draw_rect(box, FILL)
	draw_rect(box, EDGE, false, 1.0)
	draw_rect(box.grow(-3.0), Color(EDGE, 0.35), false, 1.0)
	_ctxt(W / 2.0, box.position.y + 7.0, "The Field", GOLD, "jacquard24")
	_ctxt(W / 2.0, box.position.y + 36.0, "THE FIELD DOES NOT WAIT FOR YOU", DIM)
	for i in ids.size():
		var y: float = rows_y + 3.0 + i * ROW_H
		var r := Rect2(box.position.x + 8.0, y - 3.0, BOX_W - 16.0, ROW_H)
		rects.append(r)
		var on: bool = i == row
		if on:
			draw_rect(r, Color(EDGE, 0.18))
			_txt(Vector2(r.position.x + 3.0, y), ">", GOLD)
		var id: String = ids[i]
		var x: float = r.position.x + 14.0
		match id:
			"resume":
				_txt(Vector2(x, y), "RESUME", GOLD if on else TEXT)
			"flee":
				_txt(Vector2(x, y), "PRESS AGAIN TO FLEE" if armed else flee_words()[0], BLOOD if on else Color(BLOOD, 0.75))
			_:
				_txt(Vector2(x, y), _level_name(id), GOLD if on else TEXT)
				var v: float = ShellSettings.level(id)
				var bar := Rect2(r.end.x - BAR_W - 40.0, y + 1.0, BAR_W, 6.0)
				draw_rect(bar, Color(0, 0, 0, 0.7))
				draw_rect(Rect2(bar.position, Vector2(roundf(BAR_W * v), bar.size.y)), GOLD if on else Color(GOLD, 0.6))
				draw_rect(bar, Color(EDGE, 0.6), false, 1.0)
				_txt(Vector2(bar.end.x + 5.0, y), "%d%%" % roundi(v * 100.0), TEXT if on else DIM)
	# Under the rows: the keys, or what FLEE costs while it is the chosen row.
	if ids[row] == "flee":
		_ctxt(W / 2.0, box.end.y - 15.0, flee_words()[1], BLOOD)
	else:
		_ctxt(W / 2.0, box.end.y - 15.0, "ESC RESUMES   ARROWS CHOOSE", DIM)


static func _level_name(id: String) -> String:
	for l in ShellSettings.LEVELS:
		if String(l[0]) == id:
			return String(l[1])
	return id.to_upper()


func _txt(p: Vector2, s: String, col: Color, face: String = "jersey10") -> void:
	var f: Font = UiKit.face(face)
	var fs: int = UiKit.crisp(face)
	if face.begins_with("jacquard"):
		s = UiKit.title_case(s)
	var base: Vector2 = (p + Vector2(0, UiKit.cap(face))).round()
	f.draw_string(get_canvas_item(), base + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.85))
	f.draw_string(get_canvas_item(), base, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _ctxt(cx: float, y: float, s: String, col: Color, face: String = "jersey10") -> void:
	var t: String = UiKit.title_case(s) if face.begins_with("jacquard") else s
	var w: float = UiKit.face(face).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.crisp(face)).x
	_txt(Vector2(roundf(cx - w / 2.0), y), s, col, face)
