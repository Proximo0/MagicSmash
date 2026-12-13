class_name GladeLife
extends RefCounted
## What lives in one glade (rules 6, peaceful places; FieldGlade draws it): two hinds and a fawn that graze and bolt
## from a hero, rabbits, a flock of small birds on the grass that takes to a tree when she comes near and, as
## functions of the clock alone, the pond's fish, its ducks and its dragonflies. Each client keeps its own, like the
## village's creatures: nothing here is the field host's, and nothing here touches play.

## A beast bolts from a hero this near, the flock rises from one this near (px).
const DEER_SHY_PX: float = 104.0
const RABBIT_SHY_PX: float = 62.0
const BIRD_SHY_PX: float = 74.0
## Px a second: a hind's walk and her bolt, a rabbit's hops and its bolt.
const DEER_WALK: float = 17.0
const DEER_BOLT: float = 150.0
const RABBIT_HOP: float = 44.0
const RABBIT_BOLT: float = 132.0
## The flock: seconds to rise or come down, and to stay away at least.
const BIRD_RISE_S: float = 1.8
const BIRD_AWAY_S: float = 14.0
const BIRDS: int = 5
const FISH: int = 5
const DUCKS: int = 2
## Nothing stands this near the water's edge (px), nor this near the glade's rim.
const SHORE_PX: float = 12.0
const RIM_PX: float = 34.0
## A beast's kinds.
const HIND: int = 0
const FAWN: int = 1
const RABBIT: int = 2

var centre: Vector2 = Vector2.ZERO
var radius: float = 0.0
var pond: Vector2 = Vector2.ZERO
var pond_r: float = 0.0
var bay: Vector2 = Vector2.ZERO
var bay_r: float = 0.0
## {kind, at, to, mode (0 still, 1 walking, 2 bolting), t (s left still), flip (faces west), graze, ph}
var beasts: Array[Dictionary] = []
## The flock: where it feeds, the tree top it flies to, its state (0 down, 1 rising, 2 away, 3 coming back), the
## seconds in that state, each bird's {off, ph}, and how many times it has risen (the sound asks).
var flock_home: Vector2 = Vector2.ZERO
var flock_perch: Vector2 = Vector2.ZERO
var flock_state: int = 0
var flock_t: float = 0.0
var flock: Array[Dictionary] = []
var risen: int = 0

var _rng := RandomNumberGenerator.new()


## `g` holds the glade's nine floats at `at` (x, y, radius, the pond's x, y, radius, its bay's x, y, radius).
func setup(g: PackedFloat32Array, at: int, seed_of: int) -> void:
	centre = Vector2(g[at], g[at + 1])
	radius = g[at + 2]
	pond = Vector2(g[at + 3], g[at + 4])
	pond_r = g[at + 5]
	bay = Vector2(g[at + 6], g[at + 7])
	bay_r = g[at + 8]
	_rng.seed = seed_of
	beasts.clear()
	for kind in [HIND, HIND, FAWN, RABBIT, RABBIT, RABBIT]:
		var p: Vector2 = spot(0.3, 0.8)
		if kind == FAWN:
			p = _near(beasts[0]["at"], 36.0)
		beasts.append({"kind": kind, "at": p, "to": p, "mode": 0, "t": _rng.randf_range(1.0, 6.0), "flip": _rng.randf() < 0.5,
			"graze": kind != RABBIT and _rng.randf() < 0.6, "ph": _rng.randf() * 10.0})
	flock_home = spot(0.25, 0.6)
	flock_perch = centre + Vector2(0.0, -radius)
	flock_state = 0
	flock_t = 0.0
	flock.clear()
	for i in BIRDS:
		flock.append({"off": Vector2(_rng.randf_range(-18.0, 18.0), _rng.randf_range(-9.0, 9.0)), "ph": _rng.randf() * 10.0})


## True in the pond or its bay, or within `margin` px of their edge.
func wet(p: Vector2, margin: float = SHORE_PX) -> bool:
	return p.distance_to(pond) < pond_r + margin or p.distance_to(bay) < bay_r + margin


## True on the glade's dry ground, clear of its rim.
func dry(p: Vector2) -> bool:
	return p.distance_to(centre) < radius - RIM_PX and not wet(p)


## A dry spot between `lo` and `hi` of the glade's radius from its middle. South of the middle is always dry.
func spot(lo: float, hi: float) -> Vector2:
	for i in 24:
		var p: Vector2 = centre + Vector2.from_angle(_rng.randf() * TAU) * radius * _rng.randf_range(lo, hi)
		if dry(p):
			return p
	return centre + Vector2(0.0, radius * lo)


func _near(p: Vector2, reach: float) -> Vector2:
	for i in 12:
		var q: Vector2 = p + Vector2.from_angle(_rng.randf() * TAU) * reach * _rng.randf_range(0.4, 1.0)
		if dry(q):
			return q
	return p


## The dry spot farthest from `hero` of a few tried.
func _far_from(hero: Vector2) -> Vector2:
	var best: Vector2 = spot(0.4, 0.85)
	for i in 7:
		var p: Vector2 = spot(0.4, 0.85)
		if p.distance_to(hero) > best.distance_to(hero):
			best = p
	return best


## One step of `dist` px from `p` along `dir` that stays out of the water: round the pond when the way is wet,
## nowhere (p) when that is wet too.
func dry_step(p: Vector2, dir: Vector2, dist: float) -> Vector2:
	var np: Vector2 = p + dir * dist
	if not wet(np):
		return np
	var c: Vector2 = pond if np.distance_to(pond) - pond_r < np.distance_to(bay) - bay_r else bay
	var side: Vector2 = (p - c).orthogonal().normalized()
	if side.dot(dir) < 0.0:
		side = -side
	np = p + side * dist
	return p if wet(np) else np


func step(delta: float, hero: Vector2) -> void:
	for b in beasts:
		_beast(b, delta, hero)
	flock_t += delta
	match flock_state:
		0:
			if flock_home.distance_to(hero) < BIRD_SHY_PX:
				flock_state = 1
				flock_t = 0.0
				risen += 1
		1:
			if flock_t >= BIRD_RISE_S:
				flock_state = 2
				flock_t = 0.0
		2:
			if flock_t >= BIRD_AWAY_S and flock_home.distance_to(hero) > BIRD_SHY_PX * 2.0:
				flock_state = 3
				flock_t = 0.0
		_:
			if flock_t >= BIRD_RISE_S:
				flock_state = 0
				flock_t = 0.0


static func pace(kind: int, bolting: bool) -> float:
	if kind == RABBIT:
		return RABBIT_BOLT if bolting else RABBIT_HOP
	return DEER_BOLT if bolting else DEER_WALK


func _beast(b: Dictionary, delta: float, hero: Vector2) -> void:
	var kind: int = b["kind"]
	var at: Vector2 = b["at"]
	if int(b["mode"]) != 2 and at.distance_to(hero) < (RABBIT_SHY_PX if kind == RABBIT else DEER_SHY_PX):
		b["mode"] = 2
		b["graze"] = false
		b["to"] = _far_from(hero)
	if int(b["mode"]) == 0:
		b["t"] = float(b["t"]) - delta
		if float(b["t"]) > 0.0:
			return
		if _rng.randf() < 0.55:
			b["mode"] = 1
			b["graze"] = false
			# The fawn keeps by the first hind.
			b["to"] = _near(beasts[0]["at"], 40.0) if kind == FAWN else _near(at, 110.0)
		else:
			b["t"] = _rng.randf_range(2.5, 8.0)
			b["graze"] = kind != RABBIT and _rng.randf() < 0.7
		return
	var bolting: bool = int(b["mode"]) == 2
	var to: Vector2 = b["to"]
	var stride: float = pace(kind, bolting) * delta
	var np: Vector2 = to
	if at.distance_to(to) > stride:
		np = dry_step(at, (to - at).normalized(), stride)
	if np == to or np == at:
		# There, or the water is in the way: stand a while, head up after a fright.
		b["mode"] = 0
		b["t"] = _rng.randf_range(1.5, 3.0) if bolting else _rng.randf_range(2.0, 7.0)
		b["graze"] = kind != RABBIT and not bolting and _rng.randf() < 0.6
	if np != at:
		b["flip"] = np.x < at.x
	b["at"] = np


## Where bird `i` of the flock is at wall clock `wall`, and how: [place, on the wing, faces west].
func bird_at(i: int, wall: float) -> Array:
	var b: Dictionary = flock[i]
	var off: Vector2 = b["off"]
	var ph: float = b["ph"]
	var down: Vector2 = flock_home + off
	var up: Vector2 = flock_perch + Vector2(off.x * 0.9, off.y * 0.7)
	var west: bool = fmod(wall * 0.31 + ph, 2.0) < 1.0
	match flock_state:
		0:
			var hop: float = -2.0 if fmod(wall * 1.7 + ph, 2.3) < 0.15 else 0.0
			return [down + Vector2(0.0, hop), false, west]
		2:
			return [up, false, west]
	# Each leaves a moment after the one before it, and climbs over the straight way there.
	var late: float = fmod(ph, 1.0) * 0.4
	var k: float = clampf((flock_t - late) / (BIRD_RISE_S - 0.4), 0.0, 1.0)
	var from: Vector2 = down if flock_state == 1 else up
	var to: Vector2 = up if flock_state == 1 else down
	if k <= 0.0:
		return [from, false, west]
	return [from.lerp(to, k) + Vector2(sin(ph + k * 7.0) * 6.0, -46.0 * sin(PI * k)), k < 1.0, to.x < from.x]


## Fish `i` of the pond at clock `t`: a slow closed curve of its own, well inside the water.
func fish_at(i: int, t: float) -> Vector2:
	var turn: float = t * (0.17 + 0.045 * float(i)) * (1.0 if i % 2 == 0 else -1.0) + float(i) * 2.1
	var reach: float = (pond_r - 26.0) * (0.55 + 0.35 * sin(t * 0.07 + float(i) * 1.3))
	return pond + Vector2(cos(turn) * reach, sin(turn) * reach * 0.8)


## The ring fish `i` left when it last rose: [place, seconds since]. It rises every few seconds, each fish at its
## own pace; FieldGlade draws the ring while it is young.
func fish_ring(i: int, t: float) -> Array:
	var every: float = 7.0 + 3.0 * float(i)
	var shift: float = float(i) * 1.9
	var t0: float = floorf((t + shift) / every) * every - shift
	return [fish_at(i, t0), t - t0]


## Duck `i` at clock `t`: [place, faces west]. They drift about the middle of the pond.
func duck_at(i: int, t: float) -> Array:
	var ph: float = float(i) * 2.7
	var p: Vector2 = pond + Vector2(cos(t * 0.06 + ph) * pond_r * 0.5, sin(t * 0.085 + ph * 1.3) * pond_r * 0.32 - 6.0)
	return [p, sin(t * 0.06 + ph) > 0.0]


## Dragonfly `i` at clock `t`: it hangs over the water, then darts to another spot.
func dragonfly_at(i: int, t: float) -> Vector2:
	const HOLD: float = 1.4
	var n: int = floori(t / HOLD + float(i) * 0.37)
	var k: float = clampf(fposmod(t / HOLD + float(i) * 0.37, 1.0) / 0.22, 0.0, 1.0)
	return _over_water(i, n - 1).lerp(_over_water(i, n), k) + Vector2(sin(t * 31.0 + float(i)), cos(t * 27.0)) * 0.7


func _over_water(i: int, n: int) -> Vector2:
	var h: int = FieldProps.hash3(i + 11, n, 5, 9)
	return pond + Vector2.from_angle(float(h % 628) / 100.0) * (pond_r - 12.0) * (0.25 + 0.75 * float((h >> 10) % 100) / 100.0) + Vector2(0.0, -8.0)
