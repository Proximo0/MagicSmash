class_name TownFolk
extends RefCounted
## The plaza's townsfolk: a few figures who walk from station to station and stop at each a while, so the town is
## never empty when few heroes are in. Drawn by the client only, from the clock (no server, no state): every
## client sees its own. They wear the heroes' pictures, dimmed, with a plain grey name and no level, so nobody
## takes one for a player. Each route goes round the ring from a station to its neighbour, so no path crosses the
## hearth (shell_test checks every leg stays clear of it).

## name, class, race, the stations in the order walked (ids of TownMap.STATIONS), pace (px a second).
const FOLK: Array = [
	["A PILGRIM", 4, 0, ["trainer", "post", "board", "trade", "bank"], 34.0],
	["THE LAMPLIGHTER", 1, 2, ["smith", "jeweller", "gate", "merchants", "market"], 40.0],
	["A MOURNER", 3, 1, ["jeweller", "board", "trial", "post"], 28.0],
	["A SELLSWORD", 5, 3, ["merchants", "bank", "market", "trainer", "post", "smith", "jeweller", "board", "trade"], 46.0],
	["AN OLD SCRIBE", 2, 0, ["post", "market", "bank", "merchants", "trade", "board", "jeweller", "smith"], 26.0],
]
## Seconds each stops at a station, and how far in front of it (px) the stop is.
const STOP_S: float = 6.0
const STOP_PX: float = 70.0
const TINT: Color = Color(0.62, 0.6, 0.66)


## Where the stop at station `id` is: in front of it, toward the hearth.
static func stop_at(id: String) -> Vector2:
	var at: Vector2 = TownMap.station(id).get("at", TownMap.CENTRE)
	return at + (TownMap.CENTRE - at).normalized() * STOP_PX


## Folk `i` at `t` seconds: [where, facing west, walking].
static func pose(i: int, t: float) -> Array:
	var f: Array = FOLK[i]
	var route: Array = f[3]
	var pace: float = float(f[4])
	var legs: Array[float] = []
	var total: float = 0.0
	for k in route.size():
		var a: Vector2 = stop_at(String(route[k]))
		var b: Vector2 = stop_at(String(route[(k + 1) % route.size()]))
		var leg: float = STOP_S + a.distance_to(b) / pace
		legs.append(leg)
		total += leg
	var tt: float = fmod(t + float(i) * 37.0, total)
	for k in route.size():
		if tt < legs[k]:
			var a2: Vector2 = stop_at(String(route[k]))
			if tt < STOP_S:
				return [a2, (TownMap.CENTRE - a2).x < 0.0, false]
			var b2: Vector2 = stop_at(String(route[(k + 1) % route.size()]))
			var w: float = (tt - STOP_S) / (legs[k] - STOP_S)
			return [a2.lerp(b2, w), (b2 - a2).x < 0.0, true]
		tt -= legs[k]
	return [stop_at(String(route[0])), false, false]
