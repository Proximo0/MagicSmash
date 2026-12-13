class_name VillageLife
extends RefCounted
## The village's creatures: sheep in the fold, hens by the cottages, ducks and fish in the river, a cat by the
## hall's fire, small birds that hop where it is quiet and fly when a hero comes near. Each client keeps its own,
## like the townsfolk: nothing here is the gateway's, and nothing here touches play.

const SHEEP_PACE: float = 7.0
const HEN_PACE: float = 13.0
## A hen runs from a hero this near; small birds fly from one this near (px).
const HEN_FLEE_PX: float = 26.0
const BIRD_SCARE_PX: float = 40.0
const BIRD_AWAY_S: float = 16.0
const FISH: int = 10

## Sheep and hens: {kind, at, to, box, wait, moving, flip, graze, fast, phase}.
var walkers: Array[Dictionary] = []
## {at, box, v, phase}
var ducks: Array[Dictionary] = []
## Small birds by threes: {home, state (0 down, 1 rising, 2 away, 3 coming back), t, birds: [{off, hop, to, flip, dir}]}.
var flocks: Array[Dictionary] = []
## {s (px along the river), off (px across it), v, rise (s until it rises), ring (s since it rose, < 0 none)}.
var fish: Array[Dictionary] = []
var cat: Vector2 = Vector2(-1, -1)

var _rng := RandomNumberGenerator.new()
var _river: PackedVector2Array = PackedVector2Array()
var _river_at: PackedFloat32Array = PackedFloat32Array()
var _span: Vector2 = Vector2.ZERO
var _decks: Array[Rect2] = []


func setup(d: Dictionary) -> void:
	_rng.seed = 7411
	for row in d.get("sheep", []):
		_add_walkers("sheep", row)
	for row in d.get("hens", []):
		_add_walkers("hen", row)
	for row in d.get("ducks", []):
		var box := Rect2(float(row[0]), float(row[1]), float(row[2]) - float(row[0]), float(row[3]) - float(row[1]))
		for i in int(row[4]):
			ducks.append({"at": _in(box), "box": box, "v": _rng.randf_range(2.0, 4.0) * (1.0 if i % 2 == 0 else -1.0), "phase": _rng.randf() * TAU})
	for sp in d.get("birds", []):
		var birds: Array = []
		for i in 3:
			birds.append({"off": Vector2(_rng.randf_range(-12, 12), _rng.randf_range(-5, 5)), "hop": _rng.randf_range(0.5, 3.0), "to": Vector2.ZERO, "flip": i % 2 == 0, "dir": Vector2(_rng.randf_range(-1.0, 1.0), -1.0).normalized()})
		flocks.append({"home": Village.pt(sp), "state": 0, "t": 0.0, "birds": birds})
	if d.has("cat"):
		cat = Village.pt(d["cat"])
	for dk in d.get("decks", []):
		_decks.append(Rect2(float(dk[0]) - 3.0, float(dk[1]), float(dk[2]) - float(dk[0]) + 6.0, float(dk[3]) - float(dk[1])))
	# The river's middle line by distance along it, and the reach that runs across the screen (the fish keep to it).
	var total: float = 0.0
	var lo: float = 1e9
	var hi: float = -1.0
	var pts: Array = d.get("river", [])
	var r: Rect2 = Village.rect()
	for i in pts.size():
		var p: Vector2 = Village.pt(pts[i])
		if i > 0:
			var prev: Vector2 = _river[i - 1]
			total += prev.distance_to(p)
			if absf((p - prev).normalized().x) > 0.9 and p.x > r.position.x + 300.0 and prev.x < r.end.x - 60.0 and prev.x > r.position.x + 300.0:
				lo = minf(lo, _river_at[i - 1])
				hi = maxf(hi, total)
		_river.append(p)
		_river_at.append(total)
	_span = Vector2(lo, hi)
	if hi > lo:
		for i in FISH:
			fish.append({"s": _rng.randf_range(lo, hi), "off": _rng.randf_range(-24.0, 24.0), "v": _rng.randf_range(5.0, 13.0) * (1.0 if i % 3 != 0 else -1.0), "rise": _rng.randf_range(2.0, 16.0), "ring": -1.0, "phase": _rng.randf() * TAU})


func _add_walkers(kind: String, row: Array) -> void:
	var box := Rect2(float(row[0]), float(row[1]), float(row[2]) - float(row[0]), float(row[3]) - float(row[1]))
	for i in int(row[4]):
		var p: Vector2 = _in(box)
		walkers.append({"kind": kind, "at": p, "to": p, "box": box, "wait": _rng.randf_range(0.5, 5.0), "moving": false, "flip": _rng.randf() < 0.5, "graze": false, "fast": false, "phase": _rng.randf() * 10.0})


func _in(box: Rect2) -> Vector2:
	return box.position + Vector2(_rng.randf() * box.size.x, _rng.randf() * box.size.y)


## Where the river's middle is `s` px along it, and which way it runs there.
func river_point(s: float) -> Array:
	for i in range(1, _river.size()):
		if s <= _river_at[i] or i == _river.size() - 1:
			var a: Vector2 = _river[i - 1]
			var b: Vector2 = _river[i]
			var ln: float = maxf(_river_at[i] - _river_at[i - 1], 0.001)
			return [a.lerp(b, clampf((s - _river_at[i - 1]) / ln, 0.0, 1.0)), (b - a) / ln]
	return [Vector2.ZERO, Vector2.RIGHT]


func fish_at(f: Dictionary) -> Vector2:
	var rp: Array = river_point(float(f["s"]))
	var t: Vector2 = rp[1]
	return (rp[0] as Vector2) + Vector2(-t.y, t.x) * float(f["off"])


func under_deck(p: Vector2) -> bool:
	for dk in _decks:
		if dk.has_point(p):
			return true
	return false


## One frame: `heroes` are the places of everyone who walks the village (heroes and townsfolk).
func step(delta: float, heroes: Array[Vector2]) -> void:
	for w in walkers:
		_step_walker(w, delta, heroes)
	for dk in ducks:
		var box: Rect2 = dk["box"]
		var at: Vector2 = dk["at"]
		at.x += float(dk["v"]) * delta
		if at.x < box.position.x or at.x > box.end.x:
			dk["v"] = -float(dk["v"])
			at.x = clampf(at.x, box.position.x, box.end.x)
		dk["at"] = at
	for fl in flocks:
		_step_flock(fl, delta, heroes)
	for f in fish:
		f["s"] = float(f["s"]) + float(f["v"]) * delta
		if float(f["s"]) < _span.x or float(f["s"]) > _span.y:
			f["v"] = -float(f["v"])
			f["s"] = clampf(float(f["s"]), _span.x, _span.y)
		if float(f["ring"]) >= 0.0:
			f["ring"] = float(f["ring"]) + delta
			if float(f["ring"]) > 1.6:
				f["ring"] = -1.0
		f["rise"] = float(f["rise"]) - delta
		if float(f["rise"]) <= 0.0:
			f["rise"] = _rng.randf_range(7.0, 22.0)
			if not under_deck(fish_at(f)):
				f["ring"] = 0.0


func _step_walker(w: Dictionary, delta: float, heroes: Array[Vector2]) -> void:
	var at: Vector2 = w["at"]
	var box: Rect2 = w["box"]
	if w["kind"] == "hen":
		for h in heroes:
			if h.distance_to(at) < HEN_FLEE_PX:
				var away: Vector2 = (at - h).normalized() if at != h else Vector2.RIGHT
				var to: Vector2 = at + away * 34.0
				w["to"] = Vector2(clampf(to.x, box.position.x, box.end.x), clampf(to.y, box.position.y, box.end.y))
				w["moving"] = true
				w["fast"] = true
				break
	if bool(w["moving"]):
		var to2: Vector2 = w["to"]
		var pace: float = (SHEEP_PACE if w["kind"] == "sheep" else HEN_PACE) * (3.0 if bool(w["fast"]) else 1.0)
		var step_px: float = pace * delta
		if at.distance_to(to2) <= step_px:
			w["at"] = to2
			w["moving"] = false
			w["fast"] = false
			w["wait"] = _rng.randf_range(1.5, 7.0)
			w["graze"] = _rng.randf() < 0.65
		else:
			w["flip"] = to2.x < at.x
			w["at"] = at.move_toward(to2, step_px)
		return
	w["wait"] = float(w["wait"]) - delta
	if float(w["wait"]) <= 0.0:
		var hop: Vector2 = at + Vector2(_rng.randf_range(-26.0, 26.0), _rng.randf_range(-9.0, 9.0))
		w["to"] = Vector2(clampf(hop.x, box.position.x, box.end.x), clampf(hop.y, box.position.y, box.end.y))
		w["moving"] = true
		w["graze"] = false


func _step_flock(fl: Dictionary, delta: float, heroes: Array[Vector2]) -> void:
	var home: Vector2 = fl["home"]
	fl["t"] = float(fl["t"]) + delta
	match int(fl["state"]):
		0:
			for h in heroes:
				if h.distance_to(home) < BIRD_SCARE_PX:
					fl["state"] = 1
					fl["t"] = 0.0
					return
			for b in fl["birds"]:
				b["hop"] = float(b["hop"]) - delta
				if float(b["hop"]) <= 0.0:
					b["hop"] = _rng.randf_range(0.4, 3.2)
					var o: Vector2 = (b["off"] as Vector2) + Vector2(_rng.randf_range(-6, 6), _rng.randf_range(-3, 3))
					b["flip"] = o.x < (b["off"] as Vector2).x
					b["off"] = Vector2(clampf(o.x, -16.0, 16.0), clampf(o.y, -7.0, 7.0))
		1:
			if float(fl["t"]) > 2.4:
				fl["state"] = 2
				fl["t"] = 0.0
		2:
			if float(fl["t"]) > BIRD_AWAY_S:
				var clear: bool = true
				for h in heroes:
					if h.distance_to(home) < BIRD_SCARE_PX * 1.6:
						clear = false
				if clear:
					fl["state"] = 3
					fl["t"] = 0.0
		3:
			if float(fl["t"]) > 1.6:
				fl["state"] = 0
				fl["t"] = 0.0


## Where a bird of a flock is now, and whether it is on the wing: [place, flying, facing west].
func bird_pose(fl: Dictionary, b: Dictionary) -> Array:
	var home: Vector2 = (fl["home"] as Vector2) + (b["off"] as Vector2)
	var dir: Vector2 = b["dir"]
	var t: float = float(fl["t"])
	match int(fl["state"]):
		1:
			return [home + Vector2(dir.x * 70.0 * t, -46.0 * t - 10.0 * t * t), true, dir.x < 0.0]
		3:
			var k: float = 1.0 - t / 1.6
			return [home + Vector2(-dir.x * 110.0 * k, -130.0 * k * k), true, dir.x > 0.0]
		2:
			return [home, false, false]
	return [home, false, bool(b["flip"])]
