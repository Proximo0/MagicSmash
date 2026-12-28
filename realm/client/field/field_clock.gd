class_name FieldClock
extends Control
## The hour and the weather in the field's top left corner (28 Dec 2026, round 5): a small arc of sky with the sun
## (by day) or the moon (by night) riding over it, and the part of the day and the weather in words ("DUSK · RAIN").
## FieldSky says both; this only draws them, a few rects and one line of text, on the HUD's 480 x 270 canvas.

const AT := Vector2(4, 4)
const BOX := Vector2(84, 15)
const BACK := Color(0.05, 0.04, 0.06, 0.78)
const EDGE := Color(0.62, 0.5, 0.3, 0.9)
const TEXT := Color(0.92, 0.86, 0.7)
const SUN := Color(1.0, 0.86, 0.35)
const MOON := Color(0.82, 0.88, 1.0)
## The arc's sky by part of the day (NIGHT, DAWN, DAY, DUSK).
const SKIES: Array = [Color(0.06, 0.08, 0.2), Color(0.62, 0.4, 0.42), Color(0.36, 0.56, 0.78), Color(0.7, 0.32, 0.16)]
const FONT: String = "jersey10"

var field: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = AT
	size = BOX


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var t: float = FieldSky.now_s()
	var u: float = FieldSky.day_at(t)
	var part: int = FieldSky.part(u)
	var words: String = "%s · %s" % [FieldSky.PART_NAMES[part], FieldSky.weather_name(field, t)]
	var f: Font = UiKit.face(FONT)
	var fs: int = UiKit.crisp(FONT)
	# The box fits its words.
	var box := Vector2(ceilf(f.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x) + 27.0, BOX.y)
	draw_rect(Rect2(Vector2.ZERO, box), BACK)
	draw_rect(Rect2(Vector2(0.5, 0.5), box - Vector2.ONE), EDGE, false, 1.0)
	# The sky window: 18 x 11, its colour the part of the day, the ground a dark strip along its foot.
	var win := Rect2(2, 2, 18, 11)
	draw_rect(win, SKIES[part])
	# The sun rides the arc from sunrise to sunset, the moon the rest; each rises at the left and sets at the right.
	var up: float = FieldSky.sun_up()
	var down: float = FieldSky.sun_down()
	var day_u: float = (u - up) / (down - up)
	var k: float = day_u if day_u >= 0.0 and day_u <= 1.0 else fposmod(u - down, 1.0) / (1.0 - (down - up))
	var body: Color = SUN if day_u >= 0.0 and day_u <= 1.0 else MOON
	var c := Vector2(win.position.x + 1.5 + k * (win.size.x - 3.0), win.end.y - 2.0 - sin(k * PI) * (win.size.y - 4.0)).round()
	draw_rect(Rect2(c - Vector2(1.5, 1.5), Vector2(3, 3)), body)
	if body == MOON:
		draw_rect(Rect2(c + Vector2(0.5, -1.5), Vector2(1, 2)), SKIES[part])
		# A few stars round it.
		for i in 4:
			var sp := Vector2(win.position.x + 2.0 + float((i * 7 + 3) % 16), win.position.y + 1.0 + float((i * 5) % 6))
			if fmod(t * 0.7 + i * 1.3, 2.0) < 1.6:
				draw_rect(Rect2(sp, Vector2(1, 1)), Color(1, 1, 1, 0.8))
	draw_rect(Rect2(win.position.x, win.end.y - 2.0, win.size.x, 2.0), Color(0.08, 0.07, 0.06))
	var base := Vector2(23, 2 + UiKit.cap(FONT))
	f.draw_string(get_canvas_item(), base + Vector2(1, 1), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.85))
	f.draw_string(get_canvas_item(), base, words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TEXT)
