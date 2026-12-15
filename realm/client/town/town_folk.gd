class_name TownFolk
extends RefCounted
## The village's townsfolk: a few figures who walk its lanes from stop to stop and stand at each a while, so the
## town is never empty when few heroes are in. Drawn by the client only, from the clock (no server, no state):
## every client sees its own. They wear the heroes' pictures, dimmed, with a plain grey name and no level, so
## nobody takes one for a player.
##
## Who they are and the rounds they walk are the plan's (tools/town/plan.py FOLK, baked into village.json). A
## round is a list of the lanes' named points; between two stops a walker keeps to the lanes that join them
## (Village.lane), so nobody walks through a house or the river (shell_test checks every stretch).

## Px a second, for a walker whose row gives no pace of its own.
const PACE: float = 30.0
const TINT: Color = Color(0.62, 0.6, 0.66)
## Each walker starts her round this many seconds after the one before her.
const APART_S: float = 37.0

## One per walker: {spans, total}. A span is [starts (s), ends (s), from, to, walking, facing west]; total is the
## round's length in seconds.
static var _tracks: Array[Dictionary] = []
static var _made: bool = false


static func _rows() -> Array:
	return Village.data().get("folk", [])


## Forgets the rounds (Village.use switched to another map with its own folk).
static func reset() -> void:
	_tracks.clear()
	_made = false


static func count() -> int:
	return _rows().size()


static func name_of(i: int) -> String:
	return String(_rows()[i]["name"])


static func class_of(i: int) -> int:
	return int(_rows()[i]["class"])


static func race_of(i: int) -> int:
	return int(_rows()[i]["race"])


## Walker `i`'s look: her own, the same on every client (RealmLooks.varied by her place in the list), so the lanes
## are not walked by copies of one figure.
static func look_of(i: int) -> int:
	return RealmLooks.varied(race_of(i), class_of(i), 4000 + i)


## The lanes' points walker `i` stops at, in the order of her round.
static func round_of(i: int) -> Array:
	return _rows()[i]["round"]


## Seconds walker `i` stands at each stop.
static func stop_s(i: int) -> float:
	return float(_rows()[i]["stop"])


## Where the stop named `node` is.
static func stop_at(node: String) -> Vector2:
	return Village.node_at(node)


## Every stretch walker `i` walks in one round, lane point to lane point: [from, to] in world px.
static func legs(i: int) -> Array:
	var out: Array = []
	for sp in _track(i)["spans"]:
		if bool(sp[4]):
			out.append([sp[2], sp[3]])
	return out


static func _track(i: int) -> Dictionary:
	if not _made:
		_made = true
		for k in count():
			_tracks.append(_make(k))
	return _tracks[i]


static func _make(i: int) -> Dictionary:
	var row: Dictionary = _rows()[i]
	var stops: Array = row["round"]
	var pace: float = float(row.get("pace", PACE))
	var wait: float = float(row["stop"])
	var spans: Array = []
	var at: float = 0.0
	var west: bool = false
	for k in stops.size():
		var here: Vector2 = stop_at(String(stops[k]))
		spans.append([at, at + wait, here, here, false, west])
		at += wait
		var way: Array[String] = Village.lane(String(stops[k]), String(stops[(k + 1) % stops.size()]))
		for j in range(1, way.size()):
			var a: Vector2 = stop_at(way[j - 1])
			var b: Vector2 = stop_at(way[j])
			if absf(b.x - a.x) > 1.0:
				west = b.x < a.x
			var secs: float = a.distance_to(b) / pace
			spans.append([at, at + secs, a, b, true, west])
			at += secs
	if not spans.is_empty():
		spans[0][5] = west		# she stands at the first stop as the round's last stretch left her
	return {"spans": spans, "total": at}


## Walker `i` at `t` seconds: [where, facing west, walking].
static func pose(i: int, t: float) -> Array:
	var tr: Dictionary = _track(i)
	var spans: Array = tr["spans"]
	var total: float = float(tr["total"])
	if spans.is_empty() or total <= 0.0:
		return [Village.arrive(), false, false]
	var tt: float = fmod(t + float(i) * APART_S, total)
	var lo: int = 0
	var hi: int = spans.size() - 1
	while lo < hi:
		var mid: int = (lo + hi) / 2
		if tt < float(spans[mid][1]):
			hi = mid
		else:
			lo = mid + 1
	var sp: Array = spans[lo]
	var w: float = clampf((tt - float(sp[0])) / maxf(float(sp[1]) - float(sp[0]), 0.001), 0.0, 1.0)
	return [(sp[2] as Vector2).lerp(sp[3], w), bool(sp[5]), bool(sp[4])]
