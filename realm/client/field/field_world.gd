class_name FieldWorld
extends Node2D
## The field's fixed features over the ground grid: the gate, the heart and its rings, seven waystones (stand
## within 48 px and hold interact to bank) and six war altars (they glow during a tide). Positions come from
## `RealmLink.world().sites` (px pairs: gate, heart, waystones 0..6, altars 0..5). The QUIET zones (rules 6.1) come
## from `RealmLink.world().quiet` (x, y, radius px, shrine or -1 a zone): a pale ring where monsters cannot go and,
## at the centre of each but a waystone's ward, a SHRINE (touch it once an outing for a draw). The cursed chests
## (rules 6, things to find) come from `RealmLink.world().chests` (x, y, state 0 shut 1 waking 2 spent, seconds left).
## The field's RITE (rules 6, public events) from `RealmLink.world().rite` (x, y, state 1 posted 2 running, seconds
## left, kills, goal): a circle of candles round a sigil; while it runs, the kills fill its rim. The camps from
## `RealmLink.world().camps` (x, y, state 0 waiting 1 asleep 2 awake, the captain's x, y, health, max health, level):
## tents, a bonfire and a war banner while it stands, cold ashes while it waits; the captain's level and health.
## The gathering nodes from `RealmLink.world().nodes` (see FieldNodes). The gravestones (rules 7; see FieldGrave):
## her own with her name and its countdown, other heroes' plain.

const RING_HEART_PX: float = 2500.0
const RING_EDGE_PX: float = 6000.0
const BANK_PX: float = 48.0
const RING_COL: Color = Color(0.7, 0.55, 0.9, 0.14)
const STONE_COL: Color = Color(0.7, 0.72, 0.8)
const GLOW_COL: Color = Color(0.45, 0.8, 1.0)
const ALTAR_COL: Color = Color(0.8, 0.5, 0.25)
const QUIET_COL: Color = Color(0.75, 0.9, 0.8)
const SHRINE_COL: Color = Color(0.95, 0.85, 0.5)
## The neutral ring past every safe place's edge (realm/core NEUTRAL_RING, 3 cells of 32 px): nobody in it strikes or
## is struck, hero or monster. Drawn as a dashed ring at its outer edge.
const NEUTRAL_PX: float = 96.0
const NEUTRAL_DASHES: int = 48
const CHEST_WOOD: Color = Color(0.32, 0.2, 0.14)
const CHEST_IRON: Color = Color(0.45, 0.42, 0.48)
const CURSE_COL: Color = Color(0.75, 0.25, 0.95)
const RARE_COL: Color = Color(1.0, 0.78, 0.3)
const CURSE_WAKE: Color = Color(0.95, 0.2, 0.25)
## A waking chest's reach (realm/core CHEST_NEAR_PX): stay within it to open the chest.
const CHEST_NEAR_PX: float = 420.0
## The rite's circle and the reach that is paid (realm/core RITE_PX, RITE_NEAR_PX).
const RITE_PX: float = 300.0
const RITE_NEAR_PX: float = 460.0
const RITE_COL: Color = Color(0.9, 0.12, 0.16)
const RITE_GOLD: Color = Color(1.0, 0.72, 0.28)
const RITE_CANDLES: int = 13
const TENT_COL: Color = Color(0.36, 0.3, 0.24)
## A label over a captain or a named rare never grows past this scale zoomed out.
const CAP_LABEL_MAX: float = 1.5
const BANNER_COL: Color = Color(0.62, 0.08, 0.1)
const FIRE_COL: Color = Color(1.0, 0.55, 0.18)

var sites: PackedFloat32Array = PackedFloat32Array()
var quiet: PackedFloat32Array = PackedFloat32Array()
var chests: PackedFloat32Array = PackedFloat32Array()
## The curse shrines (FieldCurses: x, y, state, seconds left, hero, five a shrine).
var curses: PackedFloat32Array = PackedFloat32Array()
## The named rares up now (`world().rares`: x, y, ring, health, max health, kind, level a rare) and their names.
var rares: PackedFloat32Array = PackedFloat32Array()
var rare_names: PackedStringArray = PackedStringArray()
var rite: PackedFloat32Array = PackedFloat32Array()
var camps: PackedFloat32Array = PackedFloat32Array()
## The gathering nodes (`world().nodes`, drawn by FieldNodes) and the field, for its seams' look.
var nodes: PackedFloat32Array = PackedFloat32Array()
var field: int = 0
var tide: bool = false
var view: Rect2 = Rect2()
var px_scale: float = 1.0
## The waystone the hero banked at is marked brighter (-1 none).
var banked_at: int = -1
## Her own gravestone (`FieldGrave.mine`, {} when none stands), the other heroes' stones here (`world().graves`) and
## the name cut over hers.
var grave: Dictionary = {}
var graves: PackedFloat32Array = PackedFloat32Array()
var hero_name: String = ""
## The story encounters (FieldTale: six floats a tale) and her hero id.
var tales: PackedFloat32Array = PackedFloat32Array()
## THE BESET LANTERN (`RealmLink.world().lantern`, FieldLantern).
var lantern: PackedFloat32Array = PackedFloat32Array()
## The lantern a moment after its siege ends (x, y, how it ended, when on the wall clock in s): FieldLantern.draw_after.
var lantern_after: PackedFloat32Array = PackedFloat32Array()
## THE DESCENT (`RealmLink.world().descent`, FieldDescent): a field's crypt stair, or the vault's blessing stones and
## the way up while a floor rests.
var descent: PackedFloat32Array = PackedFloat32Array()
## When THE LAST CANDLE flared (s, the clock's; -1 never): a ring of warm light sweeps out from her.
var candle_t: float = -1.0
var hero_id: int = -1
## The field map's picture (`FieldMap.cells`), where crows find open ground; and when each flock she scattered
## flew (FieldLife.draw_crows).
var ground_rgb: PackedByteArray = PackedByteArray()
var _crows_gone: Dictionary = {}
## Pictures from art/field_<name>.png (tools/char3d field_models.py), bottom centre on the site; "" until looked up,
## null when the file is missing (the stand-in drawing is used then).
var _tex: Dictionary = {}


## The fires' light added over the ground (FieldFlourish.light): its own glow layer, drawn after this one.
var _light: FieldGlow = null


func _ready() -> void:
	_light = FieldGlow.new()
	add_child(_light)


func _process(_delta: float) -> void:
	if _light != null:
		_light.queue_redraw()


func _pic(key: String) -> Texture2D:
	if not _tex.has(key):
		var path: String = "res://art/field_%s.png" % key
		_tex[key] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _tex[key]


## Draws the picture standing on `at`; false when there is none.
func _stand(key: String, at: Vector2, tint: Color = Color.WHITE) -> bool:
	var t: Texture2D = _pic(key)
	if t == null:
		return false
	var sz: Vector2 = t.get_size()
	draw_texture_rect(t, Rect2(at - Vector2(sz.x * 0.5, sz.y - 2.0), sz), false, tint)
	return true


func _site(i: int) -> Vector2:
	return Vector2(sites[i * 2], sites[i * 2 + 1])


func _draw() -> void:
	if sites.size() < 2 * 15:
		return
	var w: float = 1.0 / px_scale
	var wall: float = float(Time.get_ticks_msec()) / 1000.0
	var heart: Vector2 = _site(1)
	for r in [RING_HEART_PX, RING_EDGE_PX]:
		# Only the part of the ring near the view: a ring is a long way round.
		if absf(view.get_center().distance_to(heart) - r) < view.size.length() * 0.6:
			var a0: float = (view.get_center() - heart).angle()
			var span: float = clampf(view.size.length() / r, 0.05, PI)
			draw_arc(heart, r, a0 - span, a0 + span, 64, RING_COL, 3.0 * w, true)
	_draw_quiet(w, wall)
	_draw_rite(w, wall)
	FieldLantern.draw_world(self, lantern, view, w, wall, _light)
	FieldDescent.draw_world(self, descent, view, w, wall, _light, hero_id, view.get_center())
	FieldDescent.draw_candle(self, candle_t, view.get_center(), w, _light)
	if lantern.is_empty():
		FieldLantern.draw_after(self, lantern_after, view, w, wall, _light)
	FieldTale.draw_world(self, tales, hero_id, view, w, wall)
	_draw_camps(w, wall)
	FieldNodes.draw(self, nodes, field, view, w, wall)
	_draw_chests(w, wall)
	FieldCurses.draw_world(self, curses, view, w, wall)
	_draw_rares(w)
	if view.grow(300).has_point(heart):
		_stand("heart", heart)
	var gate: Vector2 = _site(0)
	if view.grow(40).has_point(gate) and _stand("gate", gate):
		pass
	elif view.grow(40).has_point(gate):
		draw_rect(Rect2(gate + Vector2(-26, -26), Vector2(8, 26)), STONE_COL)
		draw_rect(Rect2(gate + Vector2(18, -26), Vector2(8, 26)), STONE_COL)
		draw_rect(Rect2(gate + Vector2(-26, -30), Vector2(52, 5)), STONE_COL.darkened(0.2))
		var fs: int = UiKit.crisp("jersey10", clampi(roundi(get_viewport().get_final_transform().x.x / px_scale), 1, 8))
		var gw: float = UiKit.font().get_string_size("GATE", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(UiKit.font(), (gate + Vector2(-gw / 2.0, 12.0 + fs * 0.6)).round(), "GATE", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.85, 0.85, 0.9))
	for k in 7:
		var p: Vector2 = _site(2 + k)
		if not view.grow(60).has_point(p):
			continue
		var mine: bool = k == banked_at
		var glow := Color(GLOW_COL.r, GLOW_COL.g, GLOW_COL.b, 0.6 if mine else 0.25)
		draw_arc(p, BANK_PX, 0.0, TAU, 32, glow, 1.5 * w, true)
		draw_circle(p, BANK_PX, Color(glow.r, glow.g, glow.b, 0.05))
		var flick: float = 0.6 + 0.4 * sin(wall * 4.0 + k)
		FieldFlourish.light(_light, p + Vector2(0, -20), FieldFlourish.LIGHT_STONE, GLOW_COL, flick if not mine else 1.0)
		if _pic("waystone") != null:
			# The lit picture while the hero banks here; otherwise a dormant stone that breathes a little.
			var key: String = "waystone_lit" if mine and _pic("waystone_lit") != null else "waystone"
			_stand(key, p, Color.WHITE if mine else Color(1, 1, 1, 0.9 + 0.1 * flick))
			FieldLife.draw_pennant(self, p, wall, k, w)
			continue
		draw_rect(Rect2(p + Vector2(-4, -22), Vector2(8, 22)), STONE_COL)
		draw_rect(Rect2(p + Vector2(-6, -4), Vector2(12, 4)), STONE_COL.darkened(0.25))
		draw_circle(p + Vector2(0, -25), 3.0, Color(GLOW_COL.r, GLOW_COL.g, GLOW_COL.b, flick))
	for k in 6:
		var p2: Vector2 = _site(9 + k)
		if not view.grow(160).has_point(p2):
			continue
		var lit: float = (0.7 + 0.3 * sin(wall * 5.0 + k)) if tide else 0.15
		var pictured: bool = false
		if _pic("altar") != null:
			pictured = _stand("altar", p2)
			if tide and _pic("altar_lit") != null:
				_stand("altar_lit", p2, Color(1, 1, 1, lit))
		if not pictured:
			draw_rect(Rect2(p2 + Vector2(-9, -10), Vector2(18, 10)), STONE_COL.darkened(0.45))
			draw_rect(Rect2(p2 + Vector2(-7, -14), Vector2(14, 5)), STONE_COL.darkened(0.3))
			draw_circle(p2 + Vector2(0, -16), 4.0, Color(ALTAR_COL.r, ALTAR_COL.g, ALTAR_COL.b, lit))
		if tide:
			draw_arc(p2, 150.0, 0.0, TAU, 40, Color(1.0, 0.5, 0.2, 0.25), 2.0 * w, true)
			FieldFlourish.light(_light, p2 + Vector2(0, -16), FieldFlourish.LIGHT_ALTAR, ALTAR_COL, lit)
	# The gravestones last, over the heart and the stones (she may have fallen on one of them): a stone she cannot
	# see is a stone she cannot find. Her own's name and clock are read at a glance: two screen px a pixel at least
	# (one in a window too small for two).
	var stretch: float = get_viewport().get_final_transform().x.x
	FieldGrave.draw(self, grave, graves, hero_name, view, w, wall,
		UiKit.crisp("jersey10", clampi(roundi(stretch / px_scale), mini(2, maxi(roundi(stretch), 1)), 8)), minf(w, CAP_LABEL_MAX))
	# Echoes of the fallen over the stones; the crows on open ground, scattering from her.
	var glow_to: Callable = _light.add if _light != null else func(_p: Vector2, _r: float, _c: Color) -> void: pass
	for i in range(0, graves.size() - FieldGrave.STRIDE + 1, FieldGrave.STRIDE):
		var gp := Vector2(graves[i], graves[i + 1])
		if view.grow(40).has_point(gp):
			FieldLife.draw_echo(self, gp, wall, float(i), glow_to)
	if not grave.is_empty() and bool(grave["here"]) and view.grow(40).has_point(grave["at"] as Vector2):
		FieldLife.draw_echo(self, (grave["at"] as Vector2).round(), wall, 0.5, glow_to)
	FieldLife.draw_crows(self, field, view, ground_rgb, view.get_center(), _crows_gone, wall, w)


## The quiet zones: a faint disc and ring at the border monsters cannot cross, and the dashed edge of the neutral
## ring past it; a shrine is a small pale stone with a flame on it.
func _draw_quiet(w: float, wall: float) -> void:
	for i in range(0, quiet.size() - 3, 4):
		var c := Vector2(quiet[i], quiet[i + 1])
		var r: float = quiet[i + 2]
		if not view.grow(r + NEUTRAL_PX + 20.0).has_point(c):
			continue
		draw_circle(c, r, Color(QUIET_COL.r, QUIET_COL.g, QUIET_COL.b, 0.05))
		draw_arc(c, r, 0.0, TAU, 64, Color(QUIET_COL.r, QUIET_COL.g, QUIET_COL.b, 0.35), 2.0 * w, true)
		draw_neutral(self, c, r, QUIET_COL, w, wall)
		if quiet[i + 3] < 0.0:
			continue
		var flick: float = 0.7 + 0.3 * sin(wall * 3.0 + quiet[i + 3])
		FieldFlourish.light(_light, c + Vector2(0, -20), FieldFlourish.LIGHT_SHRINE, SHRINE_COL, flick)
		draw_rect(Rect2(c + Vector2(-7, -16), Vector2(14, 16)), QUIET_COL.darkened(0.35))
		draw_rect(Rect2(c + Vector2(-9, -3), Vector2(18, 3)), QUIET_COL.darkened(0.55))
		draw_circle(c + Vector2(0, -20), 4.0, Color(SHRINE_COL.r, SHRINE_COL.g, SHRINE_COL.b, flick))


## The neutral ring round a safe place of radius `r` at `c`: a faint band and a slowly turning dashed outer edge.
static func draw_neutral(ci: CanvasItem, c: Vector2, r: float, col: Color, w: float, wall: float) -> void:
	var outer: float = r + NEUTRAL_PX
	ci.draw_arc(c, r + NEUTRAL_PX * 0.5, 0.0, TAU, 64, Color(col.r, col.g, col.b, 0.03), NEUTRAL_PX, false)
	var step: float = TAU / NEUTRAL_DASHES
	var turn: float = fmod(wall * 0.05, step)
	for k in NEUTRAL_DASHES:
		var a: float = turn + k * step
		ci.draw_arc(c, outer, a, a + step * 0.5, 4, Color(col.r, col.g, col.b, 0.3), 1.5 * w, true)


## The cursed chests: an iron-bound box breathing a violet curse while shut; while one wakes, its lid shakes and a
## red ring shows the reach to stay in; a spent one stands open and dark.
func _draw_chests(w: float, wall: float) -> void:
	for i in range(0, chests.size() - 3, 4):
		var c := Vector2(chests[i], chests[i + 1])
		var state: int = int(chests[i + 2])
		if state == 1 and view.grow(CHEST_NEAR_PX).has_point(c):
			var beat: float = 0.5 + 0.5 * sin(wall * 6.0)
			draw_arc(c, CHEST_NEAR_PX, 0.0, TAU, 96, Color(CURSE_WAKE.r, CURSE_WAKE.g, CURSE_WAKE.b, 0.35 + 0.25 * beat), 2.5 * w, true)
			draw_circle(c, CHEST_NEAR_PX, Color(CURSE_WAKE.r, CURSE_WAKE.g, CURSE_WAKE.b, 0.03))
		if not view.grow(40).has_point(c):
			continue
		var shake: float = sin(wall * 40.0) * 1.5 if state == 1 else 0.0
		var glow: float = 0.0 if state == 2 else (0.35 + 0.25 * sin(wall * 2.5 + i))
		if glow > 0.0:
			draw_circle(c + Vector2(0, -6), 18.0, Color(CURSE_COL.r, CURSE_COL.g, CURSE_COL.b, glow * 0.25))
		var wood: Color = CHEST_WOOD.darkened(0.45) if state == 2 else CHEST_WOOD
		draw_rect(Rect2(c + Vector2(-11, -12), Vector2(22, 12)), wood)
		draw_rect(Rect2(c + Vector2(-11, -12), Vector2(22, 2)), CHEST_IRON)
		draw_rect(Rect2(c + Vector2(-2, -9), Vector2(4, 4)), CHEST_IRON.lightened(0.2))
		if state == 2:
			# The lid thrown back.
			draw_rect(Rect2(c + Vector2(-11, -20), Vector2(22, 6)), wood.darkened(0.2))
		else:
			draw_rect(Rect2(c + Vector2(-12 + shake, -18), Vector2(24, 6)), wood.lightened(0.1))
			draw_rect(Rect2(c + Vector2(-12 + shake, -18), Vector2(24, 1.5)), CHEST_IRON)
			draw_circle(c + Vector2(shake, -22), 2.0, Color(CURSE_COL.r, CURSE_COL.g, CURSE_COL.b, glow + 0.3))


## A named rare's name and level over it, gold, and its health under the name.
func _draw_rares(w: float) -> void:
	var fs: int = UiKit.crisp("jersey10", clampi(roundi(get_viewport().get_final_transform().x.x / px_scale), 1, 8))
	for k in range(0, rares.size() - 6, 7):
		var p := Vector2(rares[k], rares[k + 1])
		if not view.grow(80).has_point(p) or k / 7 >= rare_names.size():
			continue
		var label: String = "%s  LV %d" % [rare_names[k / 7], int(rares[k + 6])]
		var lws: float = minf(w, CAP_LABEL_MAX)
		var lw: float = UiKit.font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * lws
		var top: Vector2 = p + Vector2(0, -52)
		draw_set_transform(top, 0.0, Vector2(lws, lws))
		draw_string(UiKit.font(), Vector2(-lw / lws / 2.0 + 1, 1).round(), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.85))
		draw_string(UiKit.font(), Vector2(-lw / lws / 2.0, 0).round(), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, RARE_COL)
		draw_set_transform(Vector2.ZERO)
		var frac: float = clampf(rares[k + 3] / maxf(rares[k + 4], 1.0), 0.0, 1.0)
		var bar := Rect2(top + Vector2(-24, 4), Vector2(48, 4))
		draw_rect(bar, Color(0, 0, 0, 0.75))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), RARE_COL.darkened(0.15))


## The rite: thirteen candles on a blood ring round a seven-pointed sigil. Posted, it breathes, waiting for someone
## to step in; running, the sigil turns and burns, the kills fill the rim in gold, and a faint ring shows the reach
## that is paid when it is won.
func _draw_rite(w: float, wall: float) -> void:
	if rite.size() < 6:
		return
	var c := Vector2(rite[0], rite[1])
	if not view.grow(RITE_NEAR_PX + 40).has_point(c):
		return
	var running: bool = int(rite[2]) == 2
	var beat: float = 0.5 + 0.5 * sin(wall * (5.0 if running else 2.0))
	var col: Color = RITE_COL
	draw_circle(c, RITE_PX, Color(col.r * 0.4, 0.0, 0.02, 0.10 + (0.08 * beat if running else 0.0)))
	draw_arc(c, RITE_PX, 0.0, TAU, 128, Color(col.r, col.g, col.b, 0.45 + 0.3 * beat), 3.0 * w, true)
	draw_arc(c, RITE_PX - 10.0, 0.0, TAU, 128, Color(col.r, col.g, col.b, 0.25), 1.5 * w, true)
	# The sigil: a seven-pointed star, every third point joined, turning while it runs.
	var spin: float = wall * 0.35 if running else 0.0
	var sr: float = RITE_PX * 0.62
	var pts: PackedVector2Array = PackedVector2Array()
	for k in 8:
		var a: float = -PI / 2.0 + spin + TAU * float((k * 3) % 7) / 7.0
		pts.append(c + Vector2(cos(a), sin(a)) * sr)
	var sig: Color = RITE_GOLD if running else col
	draw_polyline(pts, Color(sig.r, sig.g, sig.b, 0.35 + 0.35 * beat), 2.0 * w, true)
	draw_arc(c, sr, 0.0, TAU, 96, Color(sig.r, sig.g, sig.b, 0.3), 1.5 * w, true)
	draw_circle(c, 10.0 + 4.0 * beat, Color(sig.r, sig.g, sig.b, 0.5 if running else 0.25))
	for k in RITE_CANDLES:
		var a: float = TAU * float(k) / float(RITE_CANDLES)
		var p: Vector2 = (c + Vector2(cos(a), sin(a)) * RITE_PX).round()
		draw_rect(Rect2(p + Vector2(-2, -7), Vector2(4, 7)), Color(0.85, 0.8, 0.7))
		var flick: float = 0.6 + 0.4 * sin(wall * 11.0 + float(k) * 1.7)
		draw_circle(p + Vector2(0, -9), 2.0 + flick, Color(1.0, 0.65, 0.25, 0.85 * flick))
		draw_circle(p + Vector2(0, -9), 6.0, Color(1.0, 0.5, 0.2, 0.12 * flick))
		if k % 2 == 0:
			FieldFlourish.light(_light, p + Vector2(0, -9), FieldFlourish.LIGHT_CANDLE, Color(1.0, 0.6, 0.25), flick)
	if running:
		var frac: float = clampf(rite[4] / maxf(rite[5], 1.0), 0.0, 1.0)
		draw_arc(c, RITE_PX + 6.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 128, RITE_GOLD, 5.0 * w, true)
		draw_arc(c, RITE_NEAR_PX, 0.0, TAU, 128, Color(RITE_GOLD.r, RITE_GOLD.g, RITE_GOLD.b, 0.18), 1.5 * w, true)


## A hide tent standing on `b` (its foot's middle): a shadow, stitched hides lit on the left and shaded on the right,
## an open flap, guy ropes to pegs and crossed poles at the top. `side` < 0 leans its open flap the other way.
func _camp_tent(b: Vector2, side: float) -> void:
	draw_colored_polygon(PackedVector2Array([b + Vector2(-44, 2), b + Vector2(44, 2), b + Vector2(30, 10), b + Vector2(-30, 10)]), Color(0, 0, 0, 0.35))
	draw_colored_polygon(PackedVector2Array([b + Vector2(-38, 0), b + Vector2(0, -50), b + Vector2(0, 0)]), TENT_COL.lightened(0.08))
	draw_colored_polygon(PackedVector2Array([b + Vector2(0, -50), b + Vector2(38, 0), b + Vector2(0, 0)]), TENT_COL.darkened(0.3))
	# Hide patches along the slopes, each with a row of stitches at its top.
	for h in [[-1.0, 6.0, 20.0, 0.12], [1.0, 10.0, 26.0, -0.12]]:
		var sd: float = h[0]
		var y0: float = -float(h[1])
		var y1: float = -float(h[2])
		var e0: float = 38.0 - 0.76 * -y0
		var e1: float = 38.0 - 0.76 * -y1
		var quad := PackedVector2Array([b + Vector2(sd * (e0 - 3.0), y0), b + Vector2(sd * (e0 - 15.0), y0), b + Vector2(sd * (e1 - 12.0), y1), b + Vector2(sd * (e1 - 3.0), y1)])
		draw_colored_polygon(quad, (TENT_COL.lightened(0.08) if sd < 0.0 else TENT_COL.darkened(0.3)).lightened(float(h[3])))
		for st in 4:
			var t: float = (float(st) + 0.5) / 4.0
			var sp: Vector2 = quad[3].lerp(quad[2], t)
			draw_rect(Rect2(sp.round(), Vector2(1, 1)), Color(0.12, 0.09, 0.06, 0.8))
	draw_line(b + Vector2(0, -50), b + Vector2(0, 0), Color(0.12, 0.09, 0.06, 0.7), 1.0)
	# The flap, open on the side away from the fire.
	var f: float = 1.0 if side >= 0.0 else -1.0
	draw_colored_polygon(PackedVector2Array([b + Vector2(-9 * f, 0), b + Vector2(0, -26), b + Vector2(9 * f, 0)]), Color(0.07, 0.05, 0.04))
	draw_colored_polygon(PackedVector2Array([b + Vector2(0, -26), b + Vector2(9 * f, 0), b + Vector2(17 * f, -2)]), TENT_COL.darkened(0.45))
	# Guy ropes and pegs.
	for g in [Vector2(-54, 6), Vector2(54, 6)]:
		draw_line(b + Vector2(signf(g.x) * 26, -16), b + g, Color(0.55, 0.47, 0.35, 0.7), 1.0)
		draw_line(b + g, b + g + Vector2(0, -5), Color(0.35, 0.27, 0.18), 2.0)
	draw_line(b + Vector2(0, -50), b + Vector2(-4, -60), Color(0.25, 0.2, 0.15), 2.5)
	draw_line(b + Vector2(0, -50), b + Vector2(5, -59), Color(0.25, 0.2, 0.15), 2.5)


## A camp: three hide tents round a bonfire, a torn war banner on a pole and a ring of stakes while it stands (the
## fire leaps when it wakes); cold ashes and a fallen pole while it waits. Over a standing camp's captain: CAPTAIN,
## his level and his health.
func _draw_camps(w: float, wall: float) -> void:
	var fs: int = UiKit.crisp("jersey10", clampi(roundi(get_viewport().get_final_transform().x.x / px_scale), 1, 8))
	for k in range(0, camps.size() - 7, 8):
		var c := Vector2(camps[k], camps[k + 1])
		var state: int = int(camps[k + 2])
		if not view.grow(320).has_point(c):
			continue
		if state == 0:
			draw_circle(c, 14.0, Color(0.12, 0.1, 0.09, 0.8))
			for j in 5:
				var a: float = TAU * float(j) / 5.0 + 0.4
				draw_line(c + Vector2(cos(a), sin(a)) * 4.0, c + Vector2(cos(a), sin(a)) * 13.0, Color(0.2, 0.17, 0.15), 2.0)
			draw_line(c + Vector2(30, 10), c + Vector2(62, 2), Color(0.3, 0.24, 0.18), 2.0)
			continue
		for j in 14:
			var a: float = TAU * float(j) / 14.0
			var p: Vector2 = (c + Vector2(cos(a), sin(a) * 0.8) * 160.0).round()
			draw_line(p, p + Vector2(1, -18), Color(0.42, 0.32, 0.22), 3.0)
			draw_circle(p + Vector2(1, -18), 2.0, Color(0.55, 0.45, 0.35))
		for t in [Vector2(-84, -44), Vector2(80, -30), Vector2(-14, 66)]:
			_camp_tent(c + t, t.x)
		# Bedrolls and a rack of spears by the fire.
		for r in [[Vector2(-50, 22), 0.25], [Vector2(36, 40), -0.4]]:
			var rp: Vector2 = c + (r[0] as Vector2)
			draw_set_transform(rp, float(r[1]), Vector2.ONE)
			draw_rect(Rect2(-14, -4, 28, 8), Color(0.3, 0.2, 0.14))
			draw_rect(Rect2(-14, -4, 8, 8), Color(0.42, 0.3, 0.2))
			draw_rect(Rect2(-14, -4, 28, 8), Color(0, 0, 0, 0.5), false, 1.0)
			draw_set_transform(Vector2.ZERO)
		var rack: Vector2 = c + Vector2(-70, 40)
		draw_line(rack + Vector2(-12, 0), rack + Vector2(12, 0), Color(0.3, 0.22, 0.15), 2.0)
		for j in 4:
			var sx: float = -9.0 + j * 6.0
			draw_line(rack + Vector2(sx, 4), rack + Vector2(sx + 2, -30), Color(0.36, 0.27, 0.18), 1.5)
			draw_colored_polygon(PackedVector2Array([rack + Vector2(sx + 2, -30), rack + Vector2(sx, -36), rack + Vector2(sx + 4, -36)]), Color(0.6, 0.6, 0.62))
		var awake: bool = state == 2
		var flick: float = 0.75 + 0.25 * sin(wall * 13.0 + float(k)) * sin(wall * 7.0)
		var big: float = 1.5 if awake else 1.0
		draw_circle(c, 90.0 * big, Color(FIRE_COL.r, FIRE_COL.g, FIRE_COL.b, 0.08 * flick))
		FieldFlourish.light(_light, c + Vector2(0, -10), FieldFlourish.LIGHT_FIRE * Vector2(big, 1.0), FIRE_COL, flick)
		draw_circle(c + Vector2(0, 3), 17.0, Color(0.06, 0.04, 0.03, 0.7))
		for j in 7:
			var a: float = TAU * float(j) / 7.0
			var st: Vector2 = c + Vector2(cos(a) * 15.0, sin(a) * 10.0 + 2.0)
			draw_circle(st + Vector2(0, 1), 4.5, Color(0.12, 0.11, 0.11))
			draw_circle(st, 4.0, Color(0.38, 0.36, 0.35))
			draw_circle(st + Vector2(-1, -1), 1.5, Color(0.5, 0.48, 0.46))
		# Logs crossed under the flames, glowing at their ends.
		draw_line(c + Vector2(-11, 3), c + Vector2(10, -3), Color(0.24, 0.15, 0.09), 4.0)
		draw_line(c + Vector2(-10, -3), c + Vector2(11, 3), Color(0.3, 0.19, 0.11), 4.0)
		draw_circle(c + Vector2(10, -3), 1.8, Color(1.0, 0.55, 0.2, flick))
		draw_circle(c + Vector2(-10, -3), 1.8, Color(1.0, 0.55, 0.2, flick))
		draw_colored_polygon(PackedVector2Array([c + Vector2(-13, 0), c + Vector2(-4, -26 * big * flick), c + Vector2(0, -12), c + Vector2(5, -32 * big * flick), c + Vector2(13, 0)]), FIRE_COL)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-9, 0), c + Vector2(-2, -20 * big * flick), c + Vector2(2, -9), c + Vector2(6, -22 * big * flick), c + Vector2(9, 0)]), FIRE_COL.lightened(0.3))
		draw_colored_polygon(PackedVector2Array([c + Vector2(-6, 0), c + Vector2(0, -15 * big * flick), c + Vector2(6, 0)]), Color(1.0, 0.9, 0.5))
		# Sparks rising and going out.
		for j in 5:
			var life: float = fposmod(wall * 0.9 + float(j) * 0.21 + float(k) * 0.07, 1.0)
			var sp: Vector2 = c + Vector2(sin(float(j) * 2.3 + wall * 2.0) * 9.0, -20.0 - life * 46.0 * big)
			draw_rect(Rect2(sp.round(), Vector2(2, 2)), Color(1.0, 0.75, 0.3, 1.0 - life))
		var pole: Vector2 = c + Vector2(48, 20)
		draw_line(pole + Vector2(2, 1), pole + Vector2(14, 5), Color(0, 0, 0, 0.35), 4.0)
		draw_line(pole, pole + Vector2(0, -96), Color(0.3, 0.24, 0.18), 3.0)
		var wave: float = sin(wall * 3.0 + float(k)) * 3.0
		draw_colored_polygon(PackedVector2Array([pole + Vector2(1, -94), pole + Vector2(40, -88 + wave), pole + Vector2(31, -76 + wave),
			pole + Vector2(40, -62 + wave), pole + Vector2(1, -60)]), BANNER_COL)
		draw_circle(pole + Vector2(14, -77 + wave * 0.5), 5.0, Color(0.1, 0.05, 0.05))
		if camps[k + 6] <= 0.0:
			continue
		var cap := Vector2(camps[k + 3], camps[k + 4])
		var label: String = "CAPTAIN  LV %d" % int(camps[k + 7])
		# Zoomed far out the words stop growing in the world (they would cover the camp): at most CAP_LABEL_MAX.
		var lws: float = minf(w, CAP_LABEL_MAX)
		var lw: float = UiKit.font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * lws
		var top: Vector2 = cap + Vector2(0, -46)
		draw_set_transform(top, 0.0, Vector2(lws, lws))
		draw_string(UiKit.font(), Vector2(-lw / lws / 2.0 + 1, 1).round(), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.85))
		draw_string(UiKit.font(), Vector2(-lw / lws / 2.0, 0).round(), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, BANNER_COL.lightened(0.45))
		draw_set_transform(Vector2.ZERO)
		var frac: float = clampf(camps[k + 5] / maxf(camps[k + 6], 1.0), 0.0, 1.0)
		var bar := Rect2(top + Vector2(-20, 4), Vector2(40, 3))
		draw_rect(bar, Color(0, 0, 0, 0.75))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), BANNER_COL.lightened(0.2))
