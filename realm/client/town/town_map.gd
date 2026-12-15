class_name TownMap
extends RefCounted
## The plaza's stations, in world px of the gateway's 4096 px square (the server has no collision and no stations:
## a room is a flat square, so where things stand is the client's). The plaza is the first town's village: its
## plan is tools/town/plan.py, baked into res://town/village.json (Village reads it), and the rows here are that
## plan's stations and doors. A row's "at" is where a hero stands to use it (before its door), "reach" how near
## she must be.

## The middle of a room: where a flat place's heroes stand until the first snapshot.
const CENTRE: Vector2 = Vector2(2048, 2048)
## A hero this close to a station can use it (F, or a click on it), where the row has no reach of its own.
const USE_PX: float = 130.0
## Where a flat place's station can be clicked from.
const CLICK_PX: float = 240.0
## The stand-in a flat place draws for a station with no picture: its size (px) and colour.
const STAND_IN: Vector2 = Vector2(150, 96)
const STAND_IN_COL: Color = Color(0.2, 0.2, 0.26)

static var _rows: Array[Dictionary] = []
static var _read: bool = false


## The plaza's stations and doors (HomeMap says where each door leads): id, name, what, at, reach, size, col.
static func stations() -> Array[Dictionary]:
	if not _read:
		_read = true
		for s in Village.data_of("village").get("stations", []):
			_rows.append({"id": String(s["id"]), "name": String(s["name"]), "what": String(s["what"]), "at": Village.pt(s["at"]),
				"reach": float(s["reach"]), "size": STAND_IN, "col": STAND_IN_COL})
	return _rows


static func station(id: String, list: Array = stations()) -> Dictionary:
	for s in list:
		if s["id"] == id:
			return s
	return {}


## The station a hero at `p` can use: the nearest one she is within reach of (its own "reach", or `px`), or {}.
static func near(p: Vector2, px: float, list: Array = stations()) -> Dictionary:
	var best: Dictionary = {}
	var bd: float = INF
	for s in list:
		var d: float = p.distance_to(s["at"])
		if d <= float(s.get("reach", px)) and d < bd:
			bd = d
			best = s
	return best
