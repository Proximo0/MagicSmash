class_name FieldBrook
extends RefCounted
## Brooks (28 Dec 2026, round 5): shallow streams that wind across every field but THE WORLD'S EDGE, drawn by the
## ground shader (ground.gdshader, `brook_*`) and only there: they are no part of the terrain, so heroes and the horde
## wade through them and the simulation never hears of them. A brook runs along the middle line of a slow two-scale
## value noise (where it crosses 0.5); its water reaches `width` px either side of that line, and it flows along the
## line. The noise is built from a whole-number hash that GDScript and the shader compute the same way, so the frogs,
## reeds and lily pads (FieldWild) sit on the very banks the shader draws.

## Each field (0 THE FOOL'S ROAD .. 5 THE WORLD'S EDGE): brooks on, the noise's seed, deep water, light water (the
## ripples), foam, and ice on the banks (THE HERMIT'S PEAKS).
const FIELDS: Array = [
	[true, 11, Color(0.09, 0.15, 0.22), Color(0.34, 0.48, 0.58), Color(0.78, 0.86, 0.9), 0.0],
	[true, 23, Color(0.04, 0.1, 0.13), Color(0.2, 0.36, 0.38), Color(0.62, 0.74, 0.74), 0.0],
	[true, 37, Color(0.06, 0.12, 0.09), Color(0.24, 0.38, 0.27), Color(0.6, 0.7, 0.55), 0.0],
	[true, 41, Color(0.12, 0.24, 0.36), Color(0.48, 0.66, 0.8), Color(0.93, 0.97, 1.0), 1.0],
	[true, 53, Color(0.08, 0.07, 0.17), Color(0.32, 0.28, 0.52), Color(0.74, 0.68, 0.9), 0.0],
	[false, 67, Color(0.1, 0.1, 0.1), Color(0.3, 0.3, 0.3), Color(0.7, 0.7, 0.7), 0.0],
]
## The noise's two scales (field px a lattice cell), the share of the big one, the fine one's offset.
const BIG_PX: float = 1700.0
const FINE_PX: float = 560.0
const BIG_SHARE: float = 0.68
const FINE_OFF := Vector2(37.3, 11.9)
## A brook is this many px wide either side of its middle at its narrowest and widest (a third noise, this scale).
const WIDTH_MIN: float = 7.0
const WIDTH_MAX: float = 15.0
const WIDTH_PX: float = 900.0
## The slope is read this many px apart.
const SLOPE_PX: float = 6.0
## Water flows this many field px a second (the shader's ripples ride at this pace).
const FLOW_PX_S: float = 16.0
## Past this distance from 0.5 no brook is near: the shader stops there (the noise never climbs faster than this
## allows within WIDTH_MAX plus the bank).
const NEAR: float = 0.045
const M32: int = 0xFFFFFFFF


## Whether `field` has brooks.
static func on(field: int) -> bool:
	return field >= 0 and field < FIELDS.size() and bool(FIELDS[field][0])


static func seed_of(field: int) -> int:
	return int(FIELDS[clampi(field, 0, FIELDS.size() - 1)][1])


## a * b, the low 32 bits (split so no product passes 48 bits).
static func _mul32(a: int, b: int) -> int:
	return (a * (b & 0xFFFF) + (((a * (b >> 16)) & 0xFFFF) << 16)) & M32


## The shader's brook_hash: a lattice point's value, 0..1.
static func hash01(cx: int, cy: int, seed: int) -> float:
	var h: int = _mul32(cx & M32, 0x8da6b343)
	h ^= _mul32(cy & M32, 0xd8163841)
	h ^= _mul32(seed & M32, 0xcb1ab31f)
	h ^= h >> 16
	h = _mul32(h, 0x7feb352d)
	h ^= h >> 15
	h = _mul32(h, 0x846ca68b)
	h ^= h >> 16
	return float(h & 65535) / 65535.0


## Smooth value noise at `p` (lattice units), 0..1.
static func value(p: Vector2, seed: int) -> float:
	var i := Vector2(floorf(p.x), floorf(p.y))
	var f: Vector2 = p - i
	var u := Vector2(f.x * f.x * f.x * (f.x * (f.x * 6.0 - 15.0) + 10.0), f.y * f.y * f.y * (f.y * (f.y * 6.0 - 15.0) + 10.0))
	var cx: int = int(i.x)
	var cy: int = int(i.y)
	var a: float = hash01(cx, cy, seed)
	var b: float = hash01(cx + 1, cy, seed)
	var c: float = hash01(cx, cy + 1, seed)
	var d: float = hash01(cx + 1, cy + 1, seed)
	return lerpf(lerpf(a, b, u.x), lerpf(c, d, u.x), u.y)


## The brook noise at a field px point.
static func noise(p: Vector2, seed: int) -> float:
	return BIG_SHARE * value(p / BIG_PX, seed) + (1.0 - BIG_SHARE) * value(p / FINE_PX + FINE_OFF, seed + 1)


## The brook at `p` in `field`: x how far from its middle line (px; INF far from any), y its half width there (px),
## z which side (+1 or -1). A point is in the water when x < y.
static func probe(field: int, p: Vector2) -> Vector3:
	if not on(field):
		return Vector3(INF, 0.0, 1.0)
	var s: int = seed_of(field)
	var n: float = noise(p, s) - 0.5
	if absf(n) > NEAR:
		return Vector3(INF, 0.0, signf(n))
	var g := Vector2(noise(p + Vector2(SLOPE_PX, 0.0), s) - 0.5 - n, noise(p + Vector2(0.0, SLOPE_PX), s) - 0.5 - n) / SLOPE_PX
	var w: float = lerpf(WIDTH_MIN, WIDTH_MAX, value(p / WIDTH_PX, s + 2))
	return Vector3(absf(n) / maxf(g.length(), 0.00001), w, 1.0 if n >= 0.0 else -1.0)


## The way the water runs at `p` (a unit vector along the brook's line; zero far from a brook).
static func flow(field: int, p: Vector2) -> Vector2:
	if not on(field):
		return Vector2.ZERO
	var s: int = seed_of(field)
	var n: float = noise(p, s)
	var g := Vector2(noise(p + Vector2(SLOPE_PX, 0.0), s) - n, noise(p + Vector2(0.0, SLOPE_PX), s) - n)
	if g.length() < 0.0000001:
		return Vector2.ZERO
	return Vector2(-g.y, g.x).normalized()
