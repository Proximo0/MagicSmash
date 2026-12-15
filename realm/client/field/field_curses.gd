class_name FieldCurses
extends RefCounted
## Curse shrines and the Blood Moon on screen (rules 6, omens; realm/core cursed.rs and moon.rs).
## `RealmLink.world()` gives `curses` (x, y px, state 0 resting 1 cursing 2 asleep, seconds left, hero or -1, five a
## shrine), `curse_left` (her own curse, seconds) and `moon` (the Blood Moon's seconds left, 0 none).
## A shrine is a black horned monolith on a cracked red disc: resting, its eye and runes burn and a red glow breathes
## round it with its name over it; while its curse runs, a pillar of red light stands on it; asleep, it is dark.

## Shrine states (realm/core CURSE_READY, CURSE_ON, CURSE_ASLEEP).
const READY: int = 0
const CURSING: int = 1
const ASLEEP: int = 2
const STRIDE: int = 5
## Within this (px) a press of interact takes the curse (realm/core CURSE_PX), and the curse's length (CURSE_TICKS).
const TOUCH_PX: float = 36.0
const CURSE_S: float = 120.0
## The moon's length on the realm's clock (realm/core MOON_TICKS), for its bar.
const MOON_S: float = 240.0
const STONE: Color = Color(0.09, 0.07, 0.1)
const STONE_LIT: Color = Color(0.22, 0.17, 0.22)
const GLOW: Color = Color(0.95, 0.16, 0.2)
const RUNE: Color = Color(1.0, 0.42, 0.3)
const MOON_RED: Color = Color(0.9, 0.1, 0.12)
const LABEL_MAX: float = 1.5
## The monolith is drawn this many times its pixel size, so it stands out of a crowd.
const SIZE: float = 1.6


## The shrines in view, drawn on `ci` (FieldWorld): `w` one screen pixel in world px, `wall` seconds of wall time.
static func draw_world(ci: CanvasItem, curses: PackedFloat32Array, view: Rect2, w: float, wall: float) -> void:
	for i in range(0, curses.size() - STRIDE + 1, STRIDE):
		var c := Vector2(curses[i], curses[i + 1])
		if not view.grow(220.0).has_point(c):
			continue
		var state: int = int(curses[i + 2])
		var beat: float = 0.5 + 0.5 * sin(wall * (5.0 if state == CURSING else 2.2) + float(i))
		var lit: float = 0.0 if state == ASLEEP else (0.55 + 0.45 * beat)
		# The cracked disc it stands on, and its glow.
		ci.draw_circle(c, 30.0, Color(0.16, 0.02, 0.03, 0.55))
		for k in 6:
			var a: float = TAU * float(k) / 6.0 + 0.4
			ci.draw_line(c + Vector2(cos(a), sin(a)) * 8.0, c + Vector2(cos(a + 0.3), sin(a + 0.3)) * 28.0, Color(GLOW.r, GLOW.g, GLOW.b, 0.25 + 0.5 * lit), 1.0 * w)
		if lit > 0.0:
			ci.draw_circle(c + Vector2(0, -22), 70.0, Color(GLOW.r, GLOW.g, GLOW.b, 0.06 + 0.07 * lit))
			ci.draw_circle(c + Vector2(0, -22), 40.0, Color(GLOW.r, GLOW.g, GLOW.b, 0.1 + 0.12 * lit))
			ci.draw_arc(c, 40.0, 0.0, TAU, 48, Color(GLOW.r, GLOW.g, GLOW.b, 0.3 + 0.4 * lit), 2.0 * w, true)
		if state == CURSING:
			# A pillar of red light while its curse runs.
			ci.draw_rect(Rect2(c + Vector2(-5, -150), Vector2(10, 150)), Color(GLOW.r, GLOW.g, GLOW.b, 0.18 + 0.12 * beat))
			ci.draw_rect(Rect2(c + Vector2(-2, -150), Vector2(4, 150)), Color(1.0, 0.6, 0.5, 0.25 + 0.2 * beat))
		ci.draw_set_transform(c, 0.0, Vector2(SIZE, SIZE))
		_monolith(ci, Vector2.ZERO, lit)
		ci.draw_set_transform(Vector2.ZERO)
		_label(ci, c, state, curses[i + 3], w)


## The stone: a shadow, a tapering black monolith with horns, a burning eye and three runes down its face.
static func _monolith(ci: CanvasItem, c: Vector2, lit: float) -> void:
	ci.draw_rect(Rect2(c + Vector2(-11, -3), Vector2(22, 5)), Color(0, 0, 0, 0.45))
	var body := PackedVector2Array([c + Vector2(-9, 0), c + Vector2(9, 0), c + Vector2(6, -30), c + Vector2(0, -36), c + Vector2(-6, -30)])
	ci.draw_colored_polygon(body, STONE)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-9, 0), c + Vector2(-3, 0), c + Vector2(-2, -34), c + Vector2(-6, -30)]), STONE_LIT)
	# Horns.
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -30), c + Vector2(-13, -38), c + Vector2(-11, -44), c + Vector2(-4, -33)]), STONE)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(6, -30), c + Vector2(13, -38), c + Vector2(11, -44), c + Vector2(4, -33)]), STONE)
	var eye: Color = Color(RUNE.r, RUNE.g, RUNE.b, 0.25 + 0.75 * lit) if lit > 0.0 else Color(0.3, 0.12, 0.12)
	ci.draw_rect(Rect2(c + Vector2(-3, -27), Vector2(6, 3)), eye)
	ci.draw_rect(Rect2(c + Vector2(-1, -28), Vector2(2, 5)), Color(1.0, 0.9, 0.7, 0.9 * lit))
	for k in 3:
		var y: float = -20.0 + 6.0 * k
		ci.draw_rect(Rect2(c + Vector2(-1 - (k % 2), y), Vector2(2 + 2 * (k % 2), 3)), eye)


## Its name over it (and, while its curse runs, the time left), at most `LABEL_MAX` screen pixels a world pixel.
static func _label(ci: CanvasItem, c: Vector2, state: int, left: float, w: float) -> void:
	var fs: int = UiKit.crisp("jersey10", clampi(roundi(ci.get_viewport().get_final_transform().x.x * w), 1, 8))
	var label: String = "CURSE SHRINE"
	var col: Color = Color(1.0, 0.45, 0.4)
	if state == CURSING:
		label = "CURSED  %d S" % int(left)
		col = Color(1.0, 0.3, 0.3)
	elif state == ASLEEP:
		label = "CURSE SHRINE  ASLEEP"
		col = Color(0.6, 0.5, 0.55)
	var s: float = minf(w, LABEL_MAX)
	var lw: float = UiKit.font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * s
	ci.draw_set_transform(c + Vector2(0, -50.0 * SIZE), 0.0, Vector2(s, s))
	ci.draw_string(UiKit.font(), Vector2(-lw / s / 2.0 + 1, 1).round(), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.85))
	ci.draw_string(UiKit.font(), Vector2(-lw / s / 2.0, 0).round(), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	ci.draw_set_transform(Vector2.ZERO)


## The resting shrine within reach of `at`, or -1.
static func ready_near(curses: PackedFloat32Array, at: Vector2) -> int:
	for i in range(0, curses.size() - STRIDE + 1, STRIDE):
		if int(curses[i + 2]) == READY and at.distance_to(Vector2(curses[i], curses[i + 1])) <= TOUCH_PX:
			return i / STRIDE
	return -1


## The HUD's lines of the omens, top left: the Blood Moon's banner and her curse's countdown, each `[text, sub,
## fraction left]`; empty when neither stands.
static func hud_rows(moon_s: float, curse_s: float) -> Array:
	var rows: Array = []
	if moon_s > 0.0:
		rows.append(["BLOOD MOON  %s" % FieldCurses.mm_ss(moon_s), "MORE FOES  BETTER LOOT", clampf(moon_s / MOON_S, 0.0, 1.0)])
	if curse_s > 0.0:
		rows.append(["CURSED  %s" % FieldCurses.mm_ss(curse_s), "HUNTED  BETTER LOOT", clampf(curse_s / CURSE_S, 0.0, 1.0)])
	return rows


static func mm_ss(s: float) -> String:
	var t: int = maxi(int(ceilf(s)), 0)
	return "%d:%02d" % [t / 60, t % 60]
