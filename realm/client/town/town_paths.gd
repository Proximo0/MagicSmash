class_name TownPaths
extends RefCounted
## The plaza's worn ways and its rune ring, drawn on the cobbles under everything: a trodden path from the hearth's
## ring out to each station (a darker band with kerb stones along both sides) and, round the hearth, a ring of
## sixteen inlaid runes between two thin gold lines that glow a little with the fire. Only drawn on the plaza's
## cobbles (`TownScreen._cobbled`).

## The rune ring's radius (world px) and its width.
const RING_R: float = 124.0
const RING_W: float = 26.0
const RUNES: int = 16
## A path starts this far out from the hearth (on the ring) and stops this short of a station.
const PATH_FROM: float = RING_R + RING_W
const PATH_SHORT: float = 70.0
const PATH_W: float = 64.0
## Kerb stones every this many px along a path's sides.
const KERB_EVERY: float = 44.0
const TROD: Color = Color(0.16, 0.12, 0.09, 0.34)
const TROD_MID: Color = Color(0.24, 0.19, 0.14, 0.3)
const KERB: Color = Color(0.42, 0.39, 0.4, 0.5)
const KERB_DARK: Color = Color(0, 0, 0, 0.32)
const INLAY: Color = Color(0.72, 0.58, 0.34)
## Each rune is up to three strokes in a unit box (-1..1), Elder-Futhark-like shapes.
const GLYPHS: Array = [
	[[Vector2(0, -1), Vector2(0, 1)], [Vector2(0, -0.4), Vector2(0.6, -1)], [Vector2(0, 0.1), Vector2(0.6, -0.5)]],
	[[Vector2(-0.4, 1), Vector2(-0.4, -1)], [Vector2(-0.4, -1), Vector2(0.5, -0.2)], [Vector2(0.5, -0.2), Vector2(0.5, 1)]],
	[[Vector2(0, -1), Vector2(0, 1)], [Vector2(0, -0.6), Vector2(0.6, 0)], [Vector2(0.6, 0), Vector2(0, 0.6)]],
	[[Vector2(-0.6, -1), Vector2(0.6, 1)], [Vector2(0.6, -1), Vector2(-0.6, 1)]],
	[[Vector2(-0.5, 1), Vector2(0, -1)], [Vector2(0, -1), Vector2(0.5, 1)], [Vector2(-0.3, 0.2), Vector2(0.3, 0.2)]],
	[[Vector2(0, -1), Vector2(0, 1)], [Vector2(-0.6, -0.3), Vector2(0.6, 0.3)]],
	[[Vector2(-0.6, 0), Vector2(0, -1)], [Vector2(0, -1), Vector2(0.6, 0)], [Vector2(0.6, 0), Vector2(0, 1)], [Vector2(0, 1), Vector2(-0.6, 0)]],
	[[Vector2(0, -1), Vector2(0, 1)], [Vector2(0, -1), Vector2(-0.6, -0.4)], [Vector2(0, -1), Vector2(0.6, -0.4)]],
]


## Paths, then the ring, on the cobbles (world px through `t.w2s`).
static func draw(t: TownScreen, glow: float) -> void:
	var c: Vector2 = TownMap.CENTRE
	for s in TownMap.STATIONS:
		_path(t, c, s["at"])
	_ring(t, c, glow)


static func _path(t: TownScreen, c: Vector2, to: Vector2) -> void:
	var d: Vector2 = to - c
	var n: float = d.length()
	if n <= PATH_FROM + PATH_SHORT:
		return
	var u: Vector2 = d / n
	var a: Vector2 = c + u * PATH_FROM
	var b: Vector2 = to - u * PATH_SHORT
	var z: float = TownScreen.ZOOM
	t.draw_line(t.w2s(a), t.w2s(b), TROD, PATH_W * z)
	t.draw_line(t.w2s(a), t.w2s(b), TROD_MID, PATH_W * 0.45 * z)
	# Kerbs: a dark line and a lit edge along each side, broken into stones.
	var side: Vector2 = Vector2(-u.y, u.x) * (PATH_W / 2.0)
	var steps: int = int((b - a).length() / KERB_EVERY)
	for i in steps:
		var p0: Vector2 = a + u * (i * KERB_EVERY + 3.0)
		var p1: Vector2 = a + u * ((i + 1) * KERB_EVERY - 3.0)
		for sgn in [-1.0, 1.0]:
			var k0: Vector2 = t.w2s(p0 + side * sgn)
			var k1: Vector2 = t.w2s(p1 + side * sgn)
			t.draw_line(k0 + Vector2(0, z), k1 + Vector2(0, z), KERB_DARK, 3.0 * z)
			t.draw_line(k0, k1, KERB, 2.0 * z)


static func _ring(t: TownScreen, c: Vector2, glow: float) -> void:
	var z: float = TownScreen.ZOOM
	var sc: Vector2 = t.w2s(c)
	var col := Color(INLAY, 0.4 + 0.15 * glow)
	t.draw_arc(sc, (RING_R - RING_W / 2.0) * z, 0.0, TAU, 96, Color(0, 0, 0, 0.35), 3.0 * z)
	t.draw_arc(sc, (RING_R + RING_W / 2.0) * z, 0.0, TAU, 96, Color(0, 0, 0, 0.35), 3.0 * z)
	t.draw_arc(sc, (RING_R - RING_W / 2.0) * z, 0.0, TAU, 96, col, 1.5 * z)
	t.draw_arc(sc, (RING_R + RING_W / 2.0) * z, 0.0, TAU, 96, col, 1.5 * z)
	t.draw_arc(sc, RING_R * z, 0.0, TAU, 96, Color(0.05, 0.03, 0.04, 0.35), (RING_W - 6.0) * z)
	var size: float = RING_W * 0.36
	for i in RUNES:
		var ang: float = TAU * (i + 0.5) / RUNES - PI / 2.0
		var at: Vector2 = c + Vector2(cos(ang), sin(ang)) * RING_R
		var strokes: Array = GLYPHS[(i * 5 + 3) % GLYPHS.size()]
		for st in strokes:
			var p0: Vector2 = t.w2s(at + (st[0] as Vector2) * size)
			var p1: Vector2 = t.w2s(at + (st[1] as Vector2) * size)
			t.draw_line(p0 + Vector2(0, z), p1 + Vector2(0, z), Color(0, 0, 0, 0.6), 2.0 * z)
			t.draw_line(p0, p1, col.lightened(0.2), 1.5 * z)


## How many runes the ring holds and how many paths leave it (one a station), for a check.
static func counts() -> Vector2i:
	return Vector2i(RUNES, TownMap.STATIONS.size())
