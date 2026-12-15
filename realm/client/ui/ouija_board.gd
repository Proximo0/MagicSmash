class_name OuijaBoard
extends RefCounted
## Text entry on screen keys (the name of an account or a hero): a name field over three rows of key caps (the
## letters in two, the digits and the two marks a name may hold, ' and -, in the third), ERASE and DONE. The
## keyboard types as well. A screen owns one, calls `paint(screen, rect)` from its paint(), and passes presses
## ("ouija:<char>", "ouija:no", "ouija:yes") to `press`. (Once a ouija board; 14 Dec 2026: Curtis wants nothing
## occult; the class name and the ids stay, so the tests and the screens are unchanged.)

signal entered(text: String)

const ROW1: String = "ABCDEFGHIJKLM"
const ROW2: String = "NOPQRSTUVWXYZ"
const ROW3: String = "0123456789'-"

var text: String = ""
var max_len: int = 16
## Letters are typed in capitals when true (a dev login is not case sensitive; a hero's name keeps its case).
var upper: bool = false
## A password: drawn as stars, never as its letters (the sign-in screen's password field).
var mask: bool = false
## Any printable character from the keyboard (a password or an invite code), not only the board's keys.
var any_char: bool = false
## The most stars a masked field draws (the count says no more than that).
const MASK_SHOWN: int = 16
var planchette: Vector2 = Vector2.ZERO
var _placed: bool = false
var _target: Vector2 = Vector2(480, 300)
var _pos: Dictionary = {}
## A key cap's size and the gap between two (canvas px).
const KEY_W: float = 34.0
const KEY_H: float = 32.0
const KEY_GAP: float = 6.0


func _cells(r: Rect2) -> Array:
	var out: Array = []
	var rows: Array[String] = [ROW1, ROW2, ROW3]
	var side: float = KEY_W
	for row in 3:
		var s: String = rows[row]
		var n: int = s.length()
		var x0: float = roundf(r.get_center().x - (n * (side + KEY_GAP) - KEY_GAP) / 2.0)
		var y0: float = r.position.y + 62.0 + row * (KEY_H + KEY_GAP)
		for i in n:
			out.append([s[i], Vector2(x0 + i * (side + KEY_GAP) + side / 2.0, y0 + KEY_H / 2.0)])
	return out


## Draws the keys and registers their hits. `screen` must be inside its `_draw`. A name field over three rows of
## key caps (the alphabet in two, the digits and marks in the third), ERASE and DONE under them.
func paint(screen: UiScreen, r: Rect2) -> void:
	_placed = true
	UiKit.frame(screen, r, UiKit.GOLD_DIM, Color(0.05, 0.042, 0.048, 0.97))
	# The name typed so far, in a field.
	var field := Rect2(roundf(r.get_center().x - 170.0), r.position.y + 12.0, 340.0, 38.0)
	screen.draw_rect(field, Color(0.025, 0.022, 0.028))
	screen.draw_rect(field, UiKit.GOLD, false, 1.0)
	var caret: String = "_" if int(screen.time * 2.0) % 2 == 0 and text.length() < max_len else " "
	UiKit.text(screen, Vector2(field.get_center().x, field.position.y + 4.0), shown() + caret, 26, UiKit.BONE, HORIZONTAL_ALIGNMENT_CENTER)
	if not mask:
		UiKit.text(screen, Vector2(field.end.x - 6.0, field.end.y - 15.0), "%d/%d" % [text.length(), max_len], 10, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	for c in _cells(r):
		var ch: String = c[0]
		var at: Vector2 = c[1]
		var cr := Rect2(at - Vector2(KEY_W, KEY_H) / 2.0, Vector2(KEY_W, KEY_H))
		var id: String = "ouija:" + ch
		var can: bool = text.length() < max_len
		screen.hit(id, cr, can)
		_pos[id] = at
		_key_cap(screen, cr, ch, screen.hover_id == id, can)
	var no := Rect2(r.position + Vector2(24, 14), Vector2(130, 34))
	var yes := Rect2(Vector2(r.end.x - 154, r.position.y + 14), Vector2(130, 34))
	screen.button("ouija:no", no, "ERASE", not text.is_empty(), false, 14)
	screen.button("ouija:yes", yes, "DONE", true, true, 14)
	UiKit.text(screen, Vector2(r.position.x + r.size.x / 2.0, r.end.y - 30.0), "Type on your keyboard, or click the keys.", 11, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	planchette = _target


## What the field shows: the text, or stars for a password.
func shown() -> String:
	return "*".repeat(mini(text.length(), MASK_SHOWN)) if mask else text


## One key cap: a dark stone face lit on its top edge, the letter on it; gold when the mouse is on it.
func _key_cap(ci: CanvasItem, cr: Rect2, ch: String, hot: bool, can: bool) -> void:
	ci.draw_rect(cr, Color(0.12, 0.09, 0.08) if hot else Color(0.075, 0.062, 0.068))
	ci.draw_rect(Rect2(cr.position + Vector2(1, cr.size.y - 3), Vector2(cr.size.x - 2, 2)), Color(0, 0, 0, 0.5))
	ci.draw_line(cr.position + Vector2(1, 1.5), Vector2(cr.end.x - 1, cr.position.y + 1.5), Color(1, 0.9, 0.7, 0.1), 1.0)
	ci.draw_rect(cr, UiKit.GOLD if hot else Color(UiKit.GOLD_DIM, 0.7), false, 1.0)
	var col: Color = UiKit.GOLD if hot else (UiKit.BONE if can else Color(0.4, 0.38, 0.34))
	UiKit.text(ci, Vector2(cr.get_center().x, cr.position.y + 4.0), ch, 20, col, HORIZONTAL_ALIGNMENT_CENTER)


func type_char(c: String) -> void:
	if c.length() != 1 or text.length() >= max_len:
		return
	text += c.to_upper() if upper else c


func erase() -> void:
	if not text.is_empty():
		text = text.left(text.length() - 1)


## A press id from the board ("ouija:A"); true when it was one of ours.
func press(id: String) -> bool:
	if not id.begins_with("ouija:"):
		return false
	var k: String = id.trim_prefix("ouija:")
	if k == "no":
		erase()
	elif k == "yes":
		entered.emit(text)
	else:
		type_char(k)
	return true


## A key: letters, digits, ' and - type; Backspace erases; Enter is done. True when used.
func key(e: InputEventKey) -> bool:
	if e.keycode == KEY_BACKSPACE:
		erase()
		return true
	if e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER:
		entered.emit(text)
		return true
	if e.unicode > 31 and e.unicode < 127:
		var c: String = char(e.unicode)
		if any_char:
			type_char(c)
			return true
		var up: String = c.to_upper()
		if ROW1.contains(up) or ROW2.contains(up) or ROW3.contains(c):
			type_char(c)
			return true
	return false
