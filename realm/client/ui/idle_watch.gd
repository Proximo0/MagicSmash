class_name IdleWatch
extends CanvasLayer
## The idle timeout's client half (realm/gateway/src/life/idle.rs; Curtis, 15 Dec 2026: "a 30 minute timeout for
## idle players"). The server keeps the clock and logs a quiet connection out at 30 minutes; this node only tells
## it she is here and shows its warning.
## - A key, a mouse button, the mouse moving or a pad's input sends HERE (LifeWire.here), at most once every
##   HERE_EVERY_S, so a client left alone sends nothing and its clock runs out.
## - The warning (pushed at 25 minutes: LifeWire K_IDLE with the seconds left) is a box over everything, town or
##   field, counting down; any input clears it (the HERE goes at once).
## - The notice (seconds left 0): she has been logged out (in a field, sent home first with all she carried
##   banked); the shell says why on the title screen when the connection closes.

## Matches the gateway's `HERE_EVERY_MS`.
const HERE_EVERY_S: float = 15.0
const BOX_COL: Color = Color(0.06, 0.03, 0.03, 0.95)

var shell: Shell = null
## Seconds since the last HERE was sent (large: send at the first input).
var since_here: float = 1.0e9
## The warning's seconds left as the server said, and the time since it said so; < 0: no warning showing.
var warn_left: float = -1.0
var warn_full: float = 1.0
## The server logged her out for idling (the shell's lost-connection line says so).
var logged_out: bool = false
var _draw_node: Control = null


func _init(s: Shell = null) -> void:
	shell = s
	layer = 100


func _ready() -> void:
	_draw_node = Control.new()
	_draw_node.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_node.draw.connect(_paint)
	add_child(_draw_node)


func _process(delta: float) -> void:
	since_here += delta
	if warn_left >= 0.0:
		warn_left = maxf(0.0, warn_left - delta)
		_draw_node.queue_redraw()


func _input(event: InputEvent) -> void:
	var real: bool = event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton \
		or (event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 0.5) \
		or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.4)
	if real:
		seen()


## A sign of her: HERE goes to the gateway if it has not gone lately (at once while the warning shows).
func seen() -> void:
	if warn_left >= 0.0:
		warn_left = -1.0
		_draw_node.queue_redraw()
		since_here = 1.0e9
	if since_here < HERE_EVERY_S or shell == null or shell.account == 0 or logged_out:
		return
	since_here = 0.0
	shell.link.send_only(LifeWire.here())


## The gateway's K_IDLE push: the warning (seconds left), or 0: she has been logged out.
func on_push(m: Dictionary) -> void:
	if int(m.get("k", -1)) != LifeWire.K_IDLE:
		return
	var left: int = int(m["secs_left"])
	if left <= 0:
		logged_out = true
		warn_left = -1.0
	else:
		warn_left = float(left)
		warn_full = maxf(1.0, warn_left)
		Sfx.play("ui_error")
	_draw_node.queue_redraw()


## "4:59".
static func clock(secs: float) -> String:
	var s: int = int(ceilf(secs))
	return "%d:%02d" % [s / 60, s % 60]


func _paint() -> void:
	if warn_left < 0.0:
		return
	var vp: Vector2 = _draw_node.get_viewport_rect().size
	var k: float = vp.x / 960.0
	var r := Rect2(vp / 2.0 - Vector2(300, 70) * k, Vector2(600, 140) * k)
	_draw_node.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.35))
	UiKit.frame(_draw_node, r, UiKit.BAD, BOX_COL)
	var cx: float = r.get_center().x
	UiKit.text(_draw_node, Vector2(cx, r.position.y + 14.0 * k), "ARE YOU STILL THERE?", int(22 * k), UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.text(_draw_node, Vector2(cx, r.position.y + 52.0 * k), "NOTHING FROM YOU FOR 25 MINUTES. LOGGED OUT IN %s" % clock(warn_left), int(15 * k),
		UiKit.BONE, HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.text(_draw_node, Vector2(cx, r.position.y + 84.0 * k), "PRESS ANY KEY TO STAY. IN A FIELD YOU ARE SENT HOME WITH ALL YOU CARRY BANKED.", int(11 * k),
		UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	var part: float = clampf(warn_left / warn_full, 0.0, 1.0)
	UiKit.bar(_draw_node, Rect2(r.position.x + 30.0 * k, r.end.y - 22.0 * k, r.size.x - 60.0 * k, 6.0 * k), part, UiKit.BAD)
