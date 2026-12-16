class_name HomeMap
extends RefCounted
## The shared places and the houses as the client knows them (mirrors realm/gateway/src/homes/place.rs and
## catalogue.rs: change both together). A place is a kind and an argument; a house is 24 plots to a street, two
## 10 x 10 rooms of 48 px cells (cell = room * 100 + y * 10 + x). The tavern, the guild hall, the yard, a house, the
## market square and a street are baked rooms (tools/town/rooms.py, read by Village): their stations stand where the
## room's plan put them (a street's 24 doors too: its plan's `doors`).
## Furniture and plaques are rendered pictures (`ui_home_<name>.png`, `_side` turned a quarter): `art_names()`.

const PLAZA := 0
const TAVERN := 1
const MARKET := 2
const GUILD_HALL := 3
const YARD := 4
const STREET := 5
const HOUSE := 6

const PLACE_NAMES: Array[String] = ["THE VILLAGE", "THE TAVERN", "THE MARKET SQUARE", "THE GUILD HALL", "THE TRAINING YARD", "THE STREET", "A HOUSE"]
const RULE_NAMES: Array[String] = ["OPEN", "FRIENDS", "GUILD", "LOCKED"]
const STATUS_NAMES: Array[String] = ["FREE", "OWNED", "RENTED", "LAPSED"]

const PLOTS_PER_STREET := 24
const GRID := 10
const ROOMS := 2
const CELLS := 200
const CELL_PX := 48.0
const GRID_ORIGIN := 1808.0
## A hero this near a fire may sit.
const FIRE_REACH := 160.0

const FURNITURE_BASE := 9000
const TROPHY_BASE := 9100
const FURNITURE: Array[String] = [
	"CHAIR", "STRAW BED", "LINEN RUG", "PLAGUE CURTAIN",
	"TABLE", "BOOKSHELF", "CHEST", "GALLOWS CLOCK",
	"HEARTH", "CANDELABRA", "BRAZIER", "IRON BED",
	"SIGIL RUG", "ALTAR", "SCRYING BOWL", "RUNE LAMP",
	"WINDOW", "MIRROR", "LANTERN", "SAINT'S SCREEN",
	"URN", "SKULL SHELF", "BLACK MIRROR", "ASH THRONE",
	"WORKBENCH", "TROPHY WALL"]
## The working pieces (the gateway's catalogue::WORKBENCH, TROPHY_WALL, CHEST).
const WORKBENCH := 24
const TROPHY_WALL := 25
const CHEST := 6
## The strongbox's pages: the box and one a placed chest (the store's CHEST_TABS).
const CHEST_TABS := 5
## The tavern's dishes, by the gateway's dish number (tavern::DISHES).
const DISHES: Array[String] = ["BREAD AND DRIPPING", "MUTTON STEW", "THE HEARTH ROAST"]
const TROPHY_CRAFT := 100
const HEARTH := 8
## The beds (STRAW BED, IRON BED): lying down within BED_REACH of one in a house is a sleep (the gateway's
## catalogue::BEDS and place::BED_REACH_PX).
const BEDS: Array[int] = [1, 11]
const BED_REACH := 72.0
## She works at a WORKBENCH standing this near it (the gateway's furnish::BENCH_REACH_PX).
const BENCH_REACH := 72.0
## Her house's strongbox holds this many things (the store's CHEST_SLOTS).
const CHEST_SLOTS := 48

## The plaza's doors (the village's pictures of the same ids; tools/town/plan.py places them): where each leads.
const PLAZA_DOORS: Dictionary = {"to_tavern": [TAVERN, 0], "to_market": [MARKET, 0], "to_yard": [YARD, 0], "to_hall": [GUILD_HALL, 0], "to_street": [STREET, 1]}

## The fires a hero may sit at. The plaza's are the great hall's hearth and the fire by the water (the gateway's
## PLAZA_FIRES and the plan's SIT_FIRES: change all three together); the rooms' are their plans' (rooms.py).
const FIRES: Dictionary = {
	PLAZA: [Vector2(2048, 2000), Vector2(1978, 2408)],
	TAVERN: [Vector2(2048, 1900)],
	YARD: [Vector2(2300, 2176)],
	GUILD_HALL: [Vector2(1902, 1900)]}
## What a baked room's stations do: a panel to open (and its first page) or a door ("go" is filled in by place).
const ROOM_USE: Dictionary = {
	"bar": ["TavernPanel", 0], "storyteller": ["TavernPanel", 2], "guild": ["GuildPanel", 0], "trainer": ["TrainerPanel", 0],
	"dummy": ["YardPanel", 0], "duel": ["DuelPanel", 0], "stalls": ["StallsPanel", 0], "board": ["StreetPanel", 0]}
## A street door is offered within this many px of it (the doors stand 86 px apart).
const DOOR_REACH := 38.0


static func is_thing(base: int) -> bool:
	return (base >= FURNITURE_BASE and base < FURNITURE_BASE + FURNITURE.size()) or (base >= TROPHY_BASE and base < TROPHY_BASE + 8)


static func thing_name(base: int) -> String:
	if base >= TROPHY_BASE:
		return "PLAQUE OF " + GameNames.BOSSES[clampi(base - TROPHY_BASE, 0, 7)]
	return FURNITURE[clampi(base - FURNITURE_BASE, 0, FURNITURE.size() - 1)]


## The name a thing's picture is filed under (`ui_<name>.png`, built by tools/char3d/build_town.py): furniture by its name
## (home_chair), a plaque by its boss (home_plaque_0 .. 7). Without that file the thing is drawn as the flat stand-in
## "home_plaque" / the furniture's own name (see `HomeDraw.draw_thing`).
static func thing_art(base: int) -> String:
	if base >= TROPHY_BASE:
		var pn: String = "home_plaque_%d" % clampi(base - TROPHY_BASE, 0, 7)
		return pn if UiArt.has_file(pn) else "home_plaque"
	return "home_" + FURNITURE[clampi(base - FURNITURE_BASE, 0, FURNITURE.size() - 1)].to_lower().replace(" ", "_").replace("'", "")


## A piece's picture at a turn (0..3 quarter turns) and whether it is drawn mirrored: 0 as made, 1 the quarter-turned
## picture (`_side`), 2 the first mirrored, 3 the second mirrored. A rug or a piece with no side picture mirrors only.
static func turned_art(base: int, turn: int) -> Array:
	var art: String = thing_art(base)
	var side: bool = turn % 2 == 1 and UiArt.has_file(art + "_side")
	return [art + "_side" if side else art, turn >= 2 or (turn % 2 == 1 and not side)]


## A rug lies on the floor: drawn under everything, not in the depth order.
static func is_flat(base: int) -> bool:
	return base == FURNITURE_BASE + 2 or base == FURNITURE_BASE + 12


static func cell_of(room: int, x: int, y: int) -> int:
	return room * GRID * GRID + y * GRID + x


## The centre of a cell in room px.
static func cell_px(cell: int) -> Vector2:
	var c: int = cell % (GRID * GRID)
	return Vector2(GRID_ORIGIN + (c % GRID) * CELL_PX + CELL_PX / 2.0, GRID_ORIGIN + (c / GRID) * CELL_PX + CELL_PX / 2.0)


static func fires_of(kind: int) -> Array:
	return FIRES.get(kind, [])


static func plot_id(street: int, index: int) -> int:
	return (street - 1) * PLOTS_PER_STREET + index


static func street_of(plot: int) -> int:
	return plot / PLOTS_PER_STREET + 1


## Where house `index`'s door is on its street: the baked street's own (two terraces of twelve, each facing south onto
## its lane), else the old flat street's two rows of twelve facing the middle lane.
static func door_at(index: int) -> Vector2:
	var doors: Array = Village.data_of("street").get("doors", [])
	if index >= 0 and index < doors.size():
		return Village.pt(doors[index])
	var col: int = index % 12
	var north: bool = index < 12
	return Vector2(560.0 + col * 250.0, 1560.0 if north else 2540.0)


static func place_name(kind: int, arg: int) -> String:
	if kind == STREET:
		return "STREET %d" % arg
	if kind == HOUSE:
		# As the street's board numbers it (1 to 24 on each street; the plot id counts from 0 over every street).
		return "STREET %d, HOUSE %d" % [street_of(arg), arg % PLOTS_PER_STREET + 1]
	return PLACE_NAMES[clampi(kind, 0, PLACE_NAMES.size() - 1)]


## The stations (doors, boards, fires) of a place, in the shape of TownMap.stations(): "go" [kind, arg] walks
## through a door, "open" names a panel.
static func stations_for(place: Array, street_plots: Array = []) -> Array[Dictionary]:
	var kind: int = int(place[0])
	var arg: int = int(place[1])
	var out: Array[Dictionary] = []
	match kind:
		PLAZA:
			for s in TownMap.stations():
				if PLAZA_DOORS.has(s["id"]):
					var door: Dictionary = s.duplicate()
					door["go"] = PLAZA_DOORS[s["id"]]
					out.append(door)
				else:
					out.append(s)
		TAVERN, GUILD_HALL, YARD:
			out.append_array(_room_stations(kind, Vector2(2048, 3000)))
		MARKET:
			if Village.data_of("market").is_empty():
				out.append(_door("to_plaza", "OUT TO THE VILLAGE", Vector2(2048, 3000), [PLAZA, 0], "", Color(0.2, 0.2, 0.26)))
				out.append(_panel("stalls", "THE STALLS", Vector2(2048, 1700), "StallsPanel", "who sells what", Color(0.2, 0.36, 0.3)))
			else:
				out.append_array(_room_stations(kind, Vector2(2048, 3000)))
		STREET:
			if Village.data_of("street").is_empty():
				out.append(_door("to_plaza", "BACK TO THE VILLAGE", Vector2(200, 2048), [PLAZA, 0], "", Color(0.2, 0.2, 0.26)))
				out.append(_panel("board", "THE STREET BOARD", Vector2(2048, 2048), "StreetPanel", "who lives where, rent or buy a plot", Color(0.26, 0.26, 0.2)))
			else:
				out.append_array(_room_stations(kind, Vector2(200, 2048)))
			for i in PLOTS_PER_STREET:
				var info: Dictionary = {}
				if i < street_plots.size():
					info = street_plots[i]
				var taken: bool = not info.is_empty() and int(info["status"]) != 0
				var nm: String = String(info.get("name", "")) if taken else "FOR SALE"
				if taken and nm.is_empty():
					nm = String(info.get("owner", ""))
				var s := _door("door:%d" % i, nm, door_at(i), [HOUSE, plot_id(arg, i)] if taken else [], "a door: F to knock" if taken else "F to see the price", Color(0.3, 0.2, 0.16) if taken else Color(0.16, 0.16, 0.16))
				s["size"] = Vector2(130, 90)
				s["plot"] = i
				if not Village.data_of("street").is_empty():
					s["reach"] = DOOR_REACH
				if not taken:
					s["open"] = "StreetPanel"
				out.append(s)
		HOUSE:
			var rows: Array[Dictionary] = _room_stations(HOUSE, Vector2(2048, 3000))
			for r in rows:
				if r["id"] == "to_street":
					r["go"] = [STREET, street_of(arg)]
			out.append_array(rows)
	return out


## A baked room's stations (its plan's rows) with what each does; its door goes back to the plaza. Without the baked
## room (a build that lacks it) only the door, at `door`.
static func _room_stations(kind: int, door: Vector2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rows: Array = Village.data_of(Village.map_of(kind)).get("stations", [])
	if rows.is_empty():
		out.append(_door("to_plaza", "OUT TO THE VILLAGE", door, [PLAZA, 0], "", Color(0.2, 0.2, 0.26)))
		return out
	for row in rows:
		var id: String = String(row["id"])
		var s: Dictionary = {"id": id, "name": String(row["name"]), "what": String(row["what"]), "at": Village.pt(row["at"]),
			"reach": float(row["reach"]), "size": Vector2(150, 96), "col": Color(0.2, 0.2, 0.26)}
		if id.begins_with("to_"):
			s["go"] = [PLAZA, 0]
		elif ROOM_USE.has(id):
			s["open"] = String(ROOM_USE[id][0])
			s["page"] = int(ROOM_USE[id][1])
		out.append(s)
	return out


static func _door(id: String, nm: String, at: Vector2, go: Array, what: String, col: Color) -> Dictionary:
	return {"id": id, "name": nm, "at": at, "size": Vector2(150, 96), "col": col, "what": what, "go": go}


static func _panel(id: String, nm: String, at: Vector2, panel: String, what: String, col: Color) -> Dictionary:
	return {"id": id, "name": nm, "at": at, "size": Vector2(150, 96), "col": col, "what": what, "open": panel}


## The fires of the place the hero is in: the fixed ones, and a house's hearths.
static func fires_here(place: Array, house_items: Array = []) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for f in fires_of(int(place[0])):
		out.append(f)
	if int(place[0]) == HOUSE:
		for it in house_items:
			if int(it["base"]) == FURNITURE_BASE + HEARTH:
				out.append(cell_px(int(it["slot"])))
	return out


## The beds of the house she stands in (cells' points).
static func beds_here(place: Array, house_items: Array = []) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if int(place[0]) != HOUSE:
		return out
	for it in house_items:
		if int(it["base"]) - FURNITURE_BASE in BEDS:
			out.append(cell_px(int(it["slot"])))
	return out


## Every picture name the homes ask of `UiArt` (the art list): doors, boards, furniture and plaques.
static func art_names() -> Array[String]:
	var out: Array[String] = ["home_door", "home_door_free", "home_board", "home_plaque", "home_fire", "home_dummy"]
	for b in 8:
		out.append("home_plaque_%d" % b)
	for n in FURNITURE:
		out.append("home_" + n.to_lower().replace(" ", "_").replace("'", ""))
	for n in FURNITURE:
		if not is_flat(FURNITURE_BASE + FURNITURE.find(n)):
			out.append("home_" + n.to_lower().replace(" ", "_").replace("'", "") + "_side")
	return out
