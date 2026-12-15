class_name Village
extends RefCounted
## The first town's village as tools/town/bake.py baked it (res://town/village.json): where every picture stands,
## the stations and their doors, the lights, the walk grid, the lanes the townsfolk keep to. The plan is
## tools/town/plan.py; this only reads what it made, once.
##
## The gateway's town room is a flat square with no walls, so the walls are the client's: `steer` turns a heading
## that would walk her into a house or the river into one that slides along it (or stops), and `route` finds the
## way round. A hero who is somehow inside a wall may always walk (she is never trapped).

const PATH: String = "res://town/village.json"
## The rooms baked the same way (tools/town/rooms.py): the tavern, the guild hall, the training yard, a house, and out
## of doors the market square and a street.
const ROOMS: Array[String] = ["tavern", "hall", "yard", "house", "market", "street"]
## A step is tried this far ahead of her (px): the gateway moves her 6 px between snapshots.
const AHEAD_PX: float = 9.0
## Unit steps of the gateway's direction codes (realm_core::DIRS): 1 east, then clockwise.
const DIRS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
## The code of a step, by (dy + 1) * 3 + dx + 1 (RealmClient._dir_code's table).
const CODE: Array[int] = [6, 7, 8, 5, 0, 1, 4, 3, 2]

static var _data: Dictionary = {}
static var _loaded: bool = false
static var _open: PackedByteArray = PackedByteArray()
static var _gw: int = 0
static var _gh: int = 0
static var _cell: float = 8.0
static var _origin: Vector2 = Vector2.ZERO
static var _astar: AStarGrid2D = null
## Which baked map the calls read: "village" (the plaza) or one of ROOMS. `use` switches.
static var _name: String = "village"
static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if not _loaded:
		_loaded = true
		_data = data_of(_name)
		if not _data.is_empty():
			_read_grid()
	return _data


## A baked map's data by name, read once ({} when the build has none).
static func data_of(name: String) -> Dictionary:
	if not _cache.has(name):
		var d: Dictionary = {}
		var f := FileAccess.open(PATH if name == "village" else "res://town/%s.json" % name, FileAccess.READ)
		if f != null:
			var v: Variant = JSON.parse_string(f.get_as_text())
			if v is Dictionary:
				d = v
		_cache[name] = d
	return _cache[name]


## Makes every call read the named map (the town screen calls it for the place she is in); its walls, lanes and
## townsfolk with it.
static func use(name: String) -> void:
	if name == _name and _loaded:
		return
	_name = name
	_loaded = false
	_data = {}
	_astar = null
	TownFolk.reset()
	data()


static func current() -> String:
	return _name


## The baked map of a place kind ("" for one drawn flat).
static func map_of(kind: int) -> String:
	match kind:
		HomeMap.PLAZA:
			return "village"
		HomeMap.TAVERN:
			return "tavern"
		HomeMap.GUILD_HALL:
			return "hall"
		HomeMap.YARD:
			return "yard"
		HomeMap.HOUSE:
			return "house"
		HomeMap.MARKET:
			return "market"
		HomeMap.STREET:
			return "street"
	return ""


## True when the baked village is there (a build without it draws the old flat floor).
static func built() -> bool:
	return not data().is_empty()


static func _read_grid() -> void:
	var w: Dictionary = _data["walk"]
	_gw = int(w["w"])
	_gh = int(w["h"])
	_cell = float(w["cell"])
	_origin = Vector2(float(_data["rect"][0]), float(_data["rect"][1]))
	_open.resize(_gw * _gh)
	for y in _gh:
		var row: String = String(w["rows"][y])
		for x in _gw:
			_open[y * _gw + x] = 1 if row.unicode_at(x) == 49 else 0


static func pt(v: Variant) -> Vector2:
	return Vector2(float(v[0]), float(v[1]))


## The baked ground's rectangle in world px: the camera stays inside it.
static func rect() -> Rect2:
	var r: Array = data().get("rect", [0, 0, 4096, 4096])
	return Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))


## The plaza's stations and doors as the plan places them: id -> {name, what, at, reach}.
static func station_rows() -> Array:
	return data().get("stations", [])


## Where a station or door stands to be used ((-1, -1): the plan has none of that id).
static func use_point(id: String) -> Vector2:
	for s in station_rows():
		if String(s["id"]) == id:
			return pt(s["at"])
	return Vector2(-1, -1)


static func reach_of(id: String, otherwise: float) -> float:
	for s in station_rows():
		if String(s["id"]) == id:
			return float(s["reach"])
	return otherwise


## Where arrivals stand (the green before the hall).
static func arrive() -> Vector2:
	return pt(data().get("arrive", [2048, 2048]))


static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor((p.x - _origin.x) / _cell)), int(floor((p.y - _origin.y) / _cell)))


## The middle of a cell, in world px.
static func cell_middle(c: Vector2i) -> Vector2:
	return _origin + (Vector2(c) + Vector2(0.5, 0.5)) * _cell


static func cell_open(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < _gw and c.y < _gh and _open[c.y * _gw + c.x] == 1


## True where a hero may stand.
static func open_at(p: Vector2) -> bool:
	data()
	return cell_open(cell_of(p))


## The heading to send for a wanted one (direction codes): the same when the way is clear, a slide along the wall
## when only one of its two axes is, 0 when neither. A hero standing inside a wall walks as she likes.
static func steer(p: Vector2, dir: int) -> int:
	if dir <= 0 or dir >= DIRS.size() or not built() or not open_at(p):
		return dir
	var d: Vector2i = DIRS[dir]
	if open_at(p + Vector2(d) * AHEAD_PX):
		return dir
	if d.x != 0 and open_at(p + Vector2(d.x, 0) * AHEAD_PX):
		return CODE[4 + d.x]
	if d.y != 0 and open_at(p + Vector2(0, d.y) * AHEAD_PX):
		return CODE[(d.y + 1) * 3 + 1]
	return 0


static func _grid() -> AStarGrid2D:
	if _astar == null:
		data()
		_astar = AStarGrid2D.new()
		_astar.region = Rect2i(0, 0, maxi(_gw, 1), maxi(_gh, 1))
		_astar.cell_size = Vector2(_cell, _cell)
		_astar.offset = _origin + Vector2(_cell, _cell) / 2.0
		_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_astar.update()
		for y in _gh:
			for x in _gw:
				if _open[y * _gw + x] == 0:
					_astar.set_point_solid(Vector2i(x, y), true)
	return _astar


## The open cell nearest a point (itself when open), searched in growing rings.
static func nearest_open(p: Vector2) -> Vector2i:
	data()
	var c: Vector2i = cell_of(p)
	if cell_open(c):
		return c
	for r in range(1, 24):
		var best := Vector2i(-1, -1)
		var bd: float = 1e9
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var k := c + Vector2i(dx, dy)
				if cell_open(k) and Vector2(dx, dy).length() < bd:
					bd = Vector2(dx, dy).length()
					best = k
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


## The way from one place to another along open ground: world px points, the first her own cell's middle. Empty
## when there is none.
static func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	if not built():
		return PackedVector2Array()
	var a: Vector2i = nearest_open(from)
	var b: Vector2i = nearest_open(to)
	if a.x < 0 or b.x < 0:
		return PackedVector2Array()
	return _grid().get_point_path(a, b)


## The heading (direction code) that follows a route from where she stands: toward the furthest point of it she
## can walk straight to. `route` is trimmed as she passes its points. 0 at its end.
static func follow(p: Vector2, way: PackedVector2Array, reach: float) -> int:
	if way.is_empty() or p.distance_to(way[way.size() - 1]) <= reach:
		return 0
	# The nearest point of the way, then the next few ahead of it: steer for the furthest she can see.
	var near_i: int = 0
	var nd: float = 1e9
	for i in way.size():
		var d: float = p.distance_squared_to(way[i])
		if d < nd:
			nd = d
			near_i = i
	var aim: Vector2 = way[mini(near_i + 1, way.size() - 1)]
	for i in range(mini(near_i + 5, way.size() - 1), near_i, -1):
		if sees(p, way[i]):
			aim = way[i]
			break
	var d2: Vector2 = aim - p
	const DEAD: float = 3.0
	return CODE[(int(signf(d2.y)) if absf(d2.y) > DEAD else 0) * 3 + 3 + (int(signf(d2.x)) if absf(d2.x) > DEAD else 0) + 1]


## True when the straight line between two points crosses open ground only.
static func sees(a: Vector2, b: Vector2) -> bool:
	var n: int = int(ceil(a.distance_to(b) / (_cell * 0.5)))
	for i in range(1, n + 1):
		if not open_at(a.lerp(b, float(i) / float(n))):
			return false
	return true


## A lane's named point (the townsfolk's stops).
static func node_at(name: String) -> Vector2:
	var n: Dictionary = data().get("nodes", {})
	return pt(n[name]) if n.has(name) else arrive()


## The lanes between two named points: the names of the points passed, both ends included (breadth first over the
## plan's links; [from] alone when there is no way).
static func lane(from: String, to: String) -> Array[String]:
	var links: Array = data().get("links", [])
	var came: Dictionary = {from: ""}
	var todo: Array[String] = [from]
	while not todo.is_empty():
		var cur: String = todo.pop_front()
		if cur == to:
			break
		for l in links:
			var other: String = ""
			if String(l[0]) == cur:
				other = String(l[1])
			elif String(l[1]) == cur:
				other = String(l[0])
			if not other.is_empty() and not came.has(other):
				came[other] = cur
				todo.append(other)
	var out: Array[String] = []
	if not came.has(to):
		out.append(from)
		return out
	var at: String = to
	while not at.is_empty():
		out.push_front(at)
		at = String(came[at])
	return out
