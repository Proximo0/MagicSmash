class_name FieldLantern
extends RefCounted
## THE BESET LANTERN (rules 6, public events; realm/core lantern.rs), drawn in the field from `RealmLink.world().lantern`
## (x, y px, state 1 set down 2 lit, seconds left, health, max health, waves come, Brother Moth's x, y px, health, max
## health): a pilgrim's lantern on an iron crook among their bundles, its flame as big as its health, moths round it,
## the ring the monsters must be kept out of, and over BROTHER MOTH his name, his health and a cloud of moths. And the
## words of the siege: what the banner says, Brother Moth's line in each field (one story told across all six), and
## the HUD's line. Pure statics: the field's world layer calls them while it draws.

## The LANTERN event (realm/core events.rs rank 32): `hero` the field, `a` the state, `b` health, `c` the waves so far.
const EV_LANTERN: int = 32
const POST_EV: int = 0
const BEGAN: int = 1
const WAVE: int = 2
const MOTH: int = 3
const HELD: int = 4
const LOST: int = 5
const DARK: int = 6
const MOTH_FLED: int = 7
## realm/core tables/fields.rs: the ring that lights it, the ring the monsters strike it from, who is paid, the waves.
const BEGIN_PX: float = 120.0
const STRIKE_PX: float = 48.0
const NEAR_PX: float = 460.0
const WAVES: int = 3
## A set-down lantern is pointed to on the HUD within this (px), and its banners are shown within it.
const POINT_PX: float = 2000.0
## How long the lantern stays on the ground after its siege (draw_after), in s.
const AFTER_S: float = 6.0

const FLAME := Color(1.0, 0.78, 0.36)
const FLAME_HOT := Color(1.0, 0.95, 0.7)
const IRON := Color(0.2, 0.19, 0.2)
const CLOTH := Color(0.55, 0.47, 0.36)
const MOTH_COL := Color(0.92, 0.9, 0.82)
const RING_COL := Color(1.0, 0.7, 0.3)
const DANGER := Color(0.95, 0.25, 0.2)
## Moths round the flame, more as it fails; a cloud round Brother Moth.
const MOTHS_MIN: int = 5
const MOTHS_MAX: int = 14
const MOTH_CLOUD: int = 12

## Brother Moth's words in each field (0 THE FOOL'S ROAD .. 5 THE WORLD'S EDGE): when he comes, when the lantern
## holds, when it goes out. Read in order, field after field, they tell who he was: the abbey's lamp keeper, hanged
## for the light he kept, who now puts out every lantern for THE ARCHLICH's dark.
const LINES: Array = [
	["A LITTLE LIGHT ON A LONG ROAD. I WILL HAVE IT.", "KEEP YOUR CANDLE, PILGRIM. THE ROAD IS LONG.", "ONE MORE FLAME FOR MY ABBEY."],
	["THE TREES REMEMBER WHEN I CARRIED LANTERNS TOO.", "THEY HANGED ME HERE FOR A LIGHT LIKE THAT ONE.", "DARK AGAIN. THE HANGED SLEEP BETTER SO."],
	["THE MARSH LIGHTS ARE MINE. THIS ONE WILL BE.", "THE WATER SHOWS ME MY OLD FACE. I HATE IT.", "DROWNED, LIKE THE ABBEY'S BELLS."],
	["UP HERE THE HERMITS PRAYED BY MY LAMPS.", "PRAY, THEN. NOBODY ANSWERED ME.", "COLD STARS ARE LIGHT ENOUGH FOR HERMITS."],
	["THE TOWER'S LAST WINDOW. I PUT OUT ALL THE REST.", "THE ARCHLICH PROMISED ME THE DARK. I WILL EARN IT.", "SHE WILL BE PLEASED. THE DARK GROWS."],
	["THE LAST LANTERN, AT THE EDGE OF THE WORLD.", "THEN I AM ONLY A MOTH. AND MOTHS COME BACK.", "AT LAST. LET THE EDGE GO DARK."],
]
const FLED_LINE: String = "THERE ARE OTHER LANTERNS."


## The banner's words and Brother Moth's line for an event's state in a field (["", ""]: none).
static func banner(state: int, field: int) -> PackedStringArray:
	var f: Array = LINES[clampi(field, 0, LINES.size() - 1)]
	match state:
		POST_EV:
			return PackedStringArray(["A lantern is beset", ""])
		MOTH:
			return PackedStringArray(["Brother Moth comes", "BROTHER MOTH: \"%s\"" % f[0]])
		HELD:
			return PackedStringArray(["The lantern holds", "BROTHER MOTH: \"%s\"" % f[1]])
		LOST:
			return PackedStringArray(["The lantern goes out", "BROTHER MOTH: \"%s\"" % f[2]])
		MOTH_FLED:
			return PackedStringArray(["Brother Moth flees", "BROTHER MOTH: \"%s\"" % FLED_LINE])
	return PackedStringArray(["", ""])


## The sound for an event's state ("" none).
static func sound(state: int) -> String:
	match state:
		POST_EV:
			return "lantern_post"
		BEGAN, WAVE:
			return "camp_alarm"
		MOTH, MOTH_FLED:
			return "moth_laugh"
		HELD:
			return "lantern_won"
		LOST, DARK:
			return "lantern_lost"
	return ""


## The HUD's line for her at `at` ("" none): set down and near, which way and how far; lit and within reach, its
## health, the wave, the time left.
static func hud_line(l: PackedFloat32Array, at: Vector2, compass: PackedStringArray, yard_px: float) -> String:
	if l.size() < 11:
		return ""
	var to: Vector2 = Vector2(l[0], l[1]) - at
	if int(l[2]) == 2 and to.length() <= NEAR_PX:
		var pct: int = roundi(100.0 * l[4] / maxf(l[5], 1.0))
		var left: int = int(l[3])
		return "THE LANTERN %d%%  WAVE %d / %d  %d:%02d  KEEP THEM OFF THE FLAME" % [pct, int(l[6]), WAVES, left / 60, left % 60]
	if int(l[2]) == 1 and to.length() <= POINT_PX:
		var dir: String = compass[posmod(roundi(to.angle() / (PI / 4.0)), 8)]
		return "A PILGRIM'S LANTERN IS BESET %d YARDS %s: GO TO IT" % [maxi(1, roundi(to.length() / yard_px)), dir]
	return ""


## The lantern and Brother Moth, in field px (`w` one screen pixel, `wall` seconds), and their light (`glow`, may be
## null) added over the ground.
static func draw_world(ci: CanvasItem, l: PackedFloat32Array, view: Rect2, w: float, wall: float, glow: FieldGlow) -> void:
	if l.size() < 11:
		return
	var c := Vector2(l[0], l[1])
	if view.grow(NEAR_PX).has_point(c):
		_draw_lantern(ci, l, c, w, wall, glow)
	if l[9] > 0.0:
		var m := Vector2(l[7], l[8])
		if view.grow(80).has_point(m):
			_draw_moth(ci, m, l[9] / maxf(l[10], 1.0), w, wall)


## The lantern after its siege, for AFTER_S: held, its flame blazes up and its light swells, then it fades as the
## pilgrims take it on down the road; out, a cold cage and a thread of smoke, moths settling.
static func draw_after(ci: CanvasItem, a: PackedFloat32Array, view: Rect2, w: float, wall: float, glow: FieldGlow) -> void:
	if a.size() < 4 or not view.grow(NEAR_PX).has_point(Vector2(a[0], a[1])):
		return
	var age: float = wall - a[3]
	if age < 0.0 or age > AFTER_S:
		return
	var c := Vector2(a[0], a[1])
	var fade: float = 1.0 - age / AFTER_S
	var held: bool = int(a[2]) == HELD
	var hang := c + Vector2(10, -42)
	ci.draw_line(c + Vector2(0, 2), c + Vector2(0, -46), Color(IRON, fade), 2.0)
	ci.draw_arc(c + Vector2(5, -46), 5.0, PI, TAU, 8, Color(IRON, fade), 2.0)
	ci.draw_line(c + Vector2(10, -46), hang, Color(IRON.lightened(0.2), fade), 1.0)
	var cage := Rect2(hang + Vector2(-6, 0), Vector2(12, 16))
	if held:
		# A blaze: a ring of light going out over the ground, the flame tall and white at its heart.
		var swell: float = clampf(age / 1.2, 0.0, 1.0)
		ci.draw_arc(c, lerpf(STRIKE_PX, NEAR_PX * 0.5, swell), 0.0, TAU, 64, Color(FLAME_HOT, 0.6 * (1.0 - swell)), 2.0 * w, true)
		ci.draw_circle(hang + Vector2(0, 8), 16.0 + 6.0 * sin(wall * 9.0), Color(FLAME, 0.3 * fade))
		ci.draw_rect(cage, Color(0.3, 0.16, 0.08, fade))
		ci.draw_rect(cage.grow(-1.0), Color(1.0, 0.85, 0.5, 0.9 * fade))
		var fb := hang + Vector2(0, 14)
		ci.draw_colored_polygon(PackedVector2Array([fb + Vector2(-3.5, 0), fb + Vector2(0, -13), fb + Vector2(3.5, 0)]), Color(FLAME_HOT, fade))
		if glow != null:
			glow.add(hang + Vector2(0, 8), 140.0 * fade + 40.0, Color(1.0, 0.75, 0.4, 0.7 * fade))
	else:
		# Out: the cage dark, smoke curling up from the roof.
		ci.draw_rect(cage, Color(0.12, 0.1, 0.1, fade))
		ci.draw_rect(cage, Color(IRON, fade), false, 1.0)
		for k in 6:
			var t: float = fmod(wall * 0.5 + k / 6.0, 1.0)
			var sp := hang + Vector2(sin(wall * 1.5 + k) * 4.0 * t, -6.0 - 30.0 * t)
			ci.draw_circle(sp, 1.5 + 3.0 * t, Color(0.5, 0.5, 0.52, 0.35 * (1.0 - t) * fade))
	ci.draw_rect(Rect2(hang + Vector2(-7, 15), Vector2(14, 3)), Color(IRON, fade))
	ci.draw_colored_polygon(PackedVector2Array([hang + Vector2(-8, 0), hang + Vector2(0, -5), hang + Vector2(8, 0)]), Color(IRON, fade))


static func _draw_lantern(ci: CanvasItem, l: PackedFloat32Array, c: Vector2, w: float, wall: float, glow: FieldGlow) -> void:
	var lit: bool = int(l[2]) == 2
	var life: float = clampf(l[4] / maxf(l[5], 1.0), 0.0, 1.0) if lit else 1.0
	# The rings: set down, the pale ring she steps into to light it; lit, the ring the horde must be kept out of
	# (red and beating as the flame fails) and, faint, the reach of those who will be paid.
	if not lit:
		var beat: float = 0.5 + 0.5 * sin(wall * 2.2)
		ci.draw_arc(c, BEGIN_PX, 0.0, TAU, 64, Color(RING_COL, 0.25 + 0.35 * beat), 1.5 * w, true)
		ci.draw_circle(c, BEGIN_PX, Color(RING_COL, 0.04))
	else:
		var danger: float = 1.0 - life
		var beat2: float = 0.5 + 0.5 * sin(wall * (3.0 + 6.0 * danger))
		var rc: Color = RING_COL.lerp(DANGER, danger)
		ci.draw_circle(c, STRIKE_PX, Color(rc, 0.06 + 0.08 * danger * beat2))
		ci.draw_arc(c, STRIKE_PX, 0.0, TAU, 40, Color(rc, 0.4 + 0.4 * beat2 * danger), 1.5 * w, true)
		ci.draw_arc(c, NEAR_PX, 0.0, TAU, 128, Color(RING_COL, 0.12), 1.5 * w, true)
		# Its health, round the strike ring, from the top.
		ci.draw_arc(c, STRIKE_PX + 5.0, -PI / 2.0, -PI / 2.0 + TAU * life, 48, Color(FLAME.lerp(DANGER, danger), 0.9), 3.0 * w, true)
	# The pilgrims' bundles and a bedroll round the foot, a shadow under it all.
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-22, 2), c + Vector2(22, 2), c + Vector2(16, 8), c + Vector2(-16, 8)]), Color(0, 0, 0, 0.35))
	ci.draw_rect(Rect2(c + Vector2(-19, -6), Vector2(10, 7)), CLOTH.darkened(0.15))
	ci.draw_line(c + Vector2(-19, -3), c + Vector2(-9, -3), CLOTH.darkened(0.45), 1.0)
	ci.draw_rect(Rect2(c + Vector2(9, -5), Vector2(11, 6)), CLOTH.lightened(0.05))
	ci.draw_circle(c + Vector2(14, -6), 3.0, Color(0.42, 0.3, 0.2))
	# The iron crook: a pole, a hook, the lantern hanging from it on a short chain.
	var top := c + Vector2(0, -46)
	ci.draw_line(c + Vector2(0, 2), top, IRON, 2.0)
	ci.draw_arc(top + Vector2(5, 0), 5.0, PI, TAU, 8, IRON, 2.0)
	var sway: float = sin(wall * 1.6) * 1.5
	var hang := top + Vector2(10 + sway, 4)
	ci.draw_line(top + Vector2(10, 0), hang, IRON.lightened(0.2), 1.0)
	# Prayer rags tied to the pole, stirring.
	for k in 3:
		var y: float = -38.0 + k * 8.0
		var flap: float = sin(wall * 4.0 + k * 1.7) * 2.0
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-1, y), c + Vector2(-9, y + 1 + flap), c + Vector2(-8, y + 4 + flap), c + Vector2(-1, y + 3)]),
			[Color(0.62, 0.18, 0.16), Color(0.85, 0.8, 0.66), Color(0.3, 0.34, 0.5)][k])
	# The lantern: an iron cage with horn panes, the flame inside as big as its health, guttering as it fails.
	var flick: float = 0.8 + 0.2 * sin(wall * 13.0) * sin(wall * 7.3 + 1.0)
	if life < 0.35:
		flick *= 0.55 + 0.45 * absf(sin(wall * 23.0))
	# A soft halo first, so the cage stands dark against its own light.
	ci.draw_circle(hang + Vector2(0, 8), 13.0 + 4.0 * life * flick, Color(FLAME, 0.1 + 0.16 * life * flick))
	var cage := Rect2(hang + Vector2(-6, 0), Vector2(12, 16))
	ci.draw_rect(cage, Color(0.3, 0.16, 0.08))
	ci.draw_rect(cage.grow(-1.0), Color(0.95, 0.66, 0.3, 0.3 + 0.6 * life * flick))
	# The roof, a ring to hang it by, the bars and the base.
	ci.draw_colored_polygon(PackedVector2Array([hang + Vector2(-8, 0), hang + Vector2(0, -5), hang + Vector2(8, 0)]), IRON)
	ci.draw_arc(hang + Vector2(0, -6), 2.0, 0.0, TAU, 8, IRON.lightened(0.2), 1.0)
	for bx in [-6.0, -2.0, 2.0, 5.0]:
		ci.draw_line(hang + Vector2(bx, 0), hang + Vector2(bx, 16), IRON, 1.0)
	ci.draw_rect(Rect2(hang + Vector2(-7, 15), Vector2(14, 3)), IRON)
	var fh: float = (4.0 + 7.0 * life) * flick
	var fb := hang + Vector2(0, 14)
	var lean: float = sin(wall * 5.1) * 1.2
	# Plain triangles (a fan for the outer flame): a thin flame can fail draw_colored_polygon's triangulation.
	var outer := Color(0.95, 0.45, 0.15)
	var tip := fb + Vector2(lean, -fh)
	_tri(ci, fb + Vector2(-3.5, 0), fb + Vector2(-2.5, -fh * 0.45), tip, outer)
	_tri(ci, fb + Vector2(-3.5, 0), tip, fb + Vector2(3.5, 0), outer)
	_tri(ci, fb + Vector2(3.5, 0), tip, fb + Vector2(2.5, -fh * 0.45), outer)
	_tri(ci, fb + Vector2(-2, 0), fb + Vector2(lean * 0.6, -fh * 0.7), fb + Vector2(2, 0), FLAME)
	_tri(ci, fb + Vector2(-1, 0), fb + Vector2(lean * 0.3, -fh * 0.4), fb + Vector2(1, 0), FLAME_HOT)
	# Sparks out of the roof, fewer and redder as it fails.
	if lit or life > 0.0:
		for k in 3:
			var t: float = fmod(wall * 0.8 + k * 0.33, 1.0)
			var sp := hang + Vector2(sin(wall * 2.0 + k * 2.1) * 3.0 * t, -6.0 - 18.0 * t)
			ci.draw_rect(Rect2(sp.round(), Vector2(1, 1)), Color(FLAME.lerp(DANGER, 1.0 - life), (1.0 - t) * (0.4 + 0.6 * life)))
	# Its light on the ground round it, breathing with the flame.
	if glow != null:
		glow.add(hang + Vector2(0, 8), (50.0 + 80.0 * life) * (0.9 + 0.1 * flick), Color(1.0, 0.7, 0.35, 0.35 + 0.35 * life))
	# Moths circling the flame; more come as it fails.
	var n: int = roundi(lerpf(MOTHS_MIN, MOTHS_MAX, 1.0 - life)) if lit else MOTHS_MIN
	for k in n:
		var a: float = wall * (1.4 + 0.15 * (k % 4)) + k * 2.399
		var r: float = 13.0 + 7.0 * sin(wall * 0.9 + k)
		_moth(ci, hang + Vector2(0, 8) + Vector2(cos(a) * r, sin(a) * r * 0.7), wall, k)


static func _draw_moth(ci: CanvasItem, m: Vector2, life: float, w: float, wall: float) -> void:
	# A cloud of moths round him, and his name and health over him.
	for k in MOTH_CLOUD:
		var a: float = wall * (0.9 + 0.1 * (k % 3)) + k * 2.399
		var r: float = 14.0 + 6.0 * sin(wall * 1.3 + k * 0.7)
		_moth(ci, m + Vector2(0, -12) + Vector2(cos(a) * r, sin(a) * r * 0.6), wall, k)
	var lw: float = 34.0
	var top := m + Vector2(-lw / 2.0, -42)
	ci.draw_rect(Rect2(top, Vector2(lw, 3)), Color(0, 0, 0, 0.7))
	ci.draw_rect(Rect2(top, Vector2(lw * clampf(life, 0.0, 1.0), 3)), Color(0.85, 0.75, 1.0))
	var font: Font = UiKit.font()
	var fs: int = 16
	var label: String = "BROTHER MOTH"
	var tw: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var s: float = minf(w, 0.5)
	ci.draw_set_transform(m + Vector2(0, -46), 0.0, Vector2(s, s))
	ci.draw_rect(Rect2(-tw / 2.0 - 3.0, -fs + 2.0, tw + 6.0, fs + 2.0), Color(0.04, 0.02, 0.05, 0.75))
	ci.draw_string(font, Vector2(-tw / 2.0, 0).round(), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, MOTH_COL)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## One moth: two pale wings that beat.
static func _moth(ci: CanvasItem, p: Vector2, wall: float, k: int) -> void:
	var beat: float = absf(sin(wall * 18.0 + k * 1.3))
	var span: float = 1.0 + 1.5 * beat
	ci.draw_rect(Rect2(p.round() + Vector2(-span, 0), Vector2(span, 1)), Color(MOTH_COL, 0.85))
	ci.draw_rect(Rect2(p.round() + Vector2(1, 0), Vector2(span, 1)), Color(MOTH_COL, 0.85))
	ci.draw_rect(Rect2(p.round(), Vector2(1, 1)), Color(0.4, 0.36, 0.3))


## One filled triangle, drawn as it is (no triangulation, so no shape too thin to draw).
static func _tri(ci: CanvasItem, a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	ci.draw_primitive(PackedVector2Array([a, b, c]), PackedColorArray([col, col, col]), PackedVector2Array())
