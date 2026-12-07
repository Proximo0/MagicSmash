class_name ArchTurnView
extends RefCounted
## Arena: how the Archlich shows her turn (she cannot be hurt while it lasts), from the snapshot's turn flag alone.
## Her body fades toward its rim with a slow pale pulse, a ring of runes turns round her, her bar's fill goes pale
## bone and breathes, and a notch marks each line she turns at. Every beat is slower than 1.5 a second.

## The pulse, in beats a second (a full pulse takes 1 / PULSE_HZ s).
const PULSE_HZ := 0.4
## Her body's alpha while she turns: PULSE_BASE plus or minus PULSE_SWING.
const BODY_BASE := 0.4
const BODY_SWING := 0.12
## The pale wash on her body, 0 = her colours, 1 = bone.
const WASH := 0.6
## The pale silhouette over her faded body: its alpha at the pulse's peak.
const PALE_ALPHA := 0.55
const RING_RUNES := 10
const RING_RADIUS := 34.0
const RING_TURNS_PER_S := 0.15
## The runes' alpha: base plus or minus swing.
const RING_BASE := 0.8
const RING_SWING := 0.2


## True when some foe row in `foes` (the arena's by-id dictionaries) is the Archlich and carries the turn flag.
static func turning(foes: Array) -> bool:
	for e: Dictionary in foes:
		if bool(e.get("final", false)) and int(e.get("type", -1)) == World.LICH and int(e.get("status", 0)) & World.STATUS_TURN:
			return true
	return false


## 0..1, the slow pulse at time `t`.
static func pulse(t: float) -> float:
	return 0.5 + 0.5 * sin(t * TAU * PULSE_HZ)


static func body_alpha(t: float) -> float:
	return BODY_BASE + BODY_SWING * (pulse(t) * 2.0 - 1.0)


## Her body's colour while she turns: faded, washed toward bone.
static func body_tint(base: Color, t: float) -> Color:
	var c := base.lerp(Color(0.8, 0.86, 1.0), WASH)
	c.a = base.a * body_alpha(t)
	return c


## The bar's fill: pale bone that breathes while she turns, else `normal`.
static func fill(normal: Color, bone: Color, t: float, turn: bool) -> Color:
	if not turn:
		return normal
	return bone.lerp(Color.WHITE, 0.35 * pulse(t))


## The rune ring's centres round `c` at time `t`.
static func ring_points(c: Vector2, t: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for k in RING_RUNES:
		var ang := TAU * (float(k) / RING_RUNES + t * RING_TURNS_PER_S)
		out.append(c + Vector2(cos(ang), sin(ang) * 0.6) * RING_RADIUS)
	return out


## The bar's notch x positions for the Archlich: one at each of her lines (health left), across `bw` from `bx`.
static func notch_xs(bx: float, bw: float) -> Array[float]:
	return [bx + bw * Bosses.ARCH_ASCEND, bx + bw * Bosses.ARCH_PAGE]


## Draw the rune ring round `c` (her body's centre).
static func draw_ring(ci: CanvasItem, c: Vector2, t: float, col: Color) -> void:
	var pts := ring_points(c, t)
	for k in pts.size():
		var p: Vector2 = pts[k]
		var ink := Color(col, RING_BASE + RING_SWING * (pulse(t) * 2.0 - 1.0))
		Occult.rune(ci, p - Vector2(2, 3), k, ink)
		Occult.rune(ci, p - Vector2(1, 3), k, ink) # a second stroke a pixel over: bold enough to read from across the room
