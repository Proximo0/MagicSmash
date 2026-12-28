class_name TownScreen
extends UiScreen
## The town: the gateway's room of up to 100 heroes, 10 snapshots a second (id, x, y, direction), drawn from above
## with the camera on your hero. Walk with the move keys (the direction goes to the gateway when it changes),
## talk with Enter, use a station with F or a click when you stand at it. The server knows only where heroes are.
##
## The plaza is the first town's village (Village, VillageView): a baked ground, buildings she walks between and
## behind, night and firelight. Its walls are the client's (Village.steer): a click on a far station walks her
## there round the houses (Village.route). The other places (tavern, yard, houses) are flat floors drawn here.

## Screen px per world px: 2 on the shell's 960 x 540 canvas is the field's zoom 1 on its 480 x 270 one, so the
## town is seen from the same height as the fields (Curtis, 25 Nov: "more similar to the fields in the perspective").
const ZOOM: float = 2.0
const SNAP_S: float = 0.1
## A hero's height for names and speech above her (world px): the field's walk strips at their own scale.
const HERO_BOX: float = 40.0
## A name's top edge this far over the top of its walker's head (screen px).
const NAME_UP: float = 22.0
## A walker's picture stands with its bottom edge (her feet) this far under her spot, in world px: her spot is where
## her body meets the ground, not her toes. One number for every hero and strip, so she does not hop between them.
const FOOT_DROP: float = 7.5
## World px per px of a station's picture: the heroes' walk-strip scale in the field, so every pixel in the town is
## the same size and a building stands as tall against a hero as the art was made to.
const PIC_K: float = 0.4667
## A picture's bottom edge lies this far south of the station's point (world px): the flat places' doors and boards.
const PIC_BASE: float = 24.0
## In the village the camera looks this far north of her (world px): its buildings rise north of whoever stands
## before them. A station's name shows when she is within NAME_PX of it, or the mouse is on it.
const VILLAGE_LOOK: float = 34.0
const NAME_PX: float = 110.0
## A walk to a clicked place ends this near it (px: she moves 6 between snapshots), and its mark shows this long.
const WALK_END_PX: float = 8.0
const WALK_MARK_S: float = 0.7
## A name's plate where a fire's light is strong behind it: how dark, and the light (VillageView.light_at) from
## which it starts to darken and at which it is fully so.
const PLATE_LIT: float = 0.86
const PLATE_LIT_FROM: float = 0.6
const PLATE_LIT_FULL: float = 0.95
## A station name that would sit above this y (under the place title) is drawn here instead.
const TITLE_BAR_Y: float = 38.0
## The hero's card at the top left.
const HUD_CARD: Rect2 = Rect2(10, 10, 250, 70)
const CHAT_LINES: int = 7
const CHAT_SHOW_S: float = 25.0
const SAY_S: float = 6.0
const CHAT_MAX: int = 200
const STATION_PANELS: Dictionary = {
	"bank": "BankPanel", "smith": "SmithPanel", "merchants": "MerchantPanel", "jeweller": "JewellerPanel",
	"trainer": "TrainerPanel", "gate": "GatePanel", "market": "MarketPanel", "post": "PostPanel",
	"trade": "TradePanel", "board": "BoardPanel",
	"jetty": "FishPanel", "hearth": "CookPanel", "forge": "ForgePanel", "altar": "BindPanel", "stable": "StablePanel"}

var members: Dictionary = {}
var me: int = -1
var size_px: float = 4096.0
var chat_log: Array[Dictionary] = []
var typing: bool = false
var chat_text: String = ""
var snapshots: int = 0
var last_dir: int = -1
var cam: Vector2 = TownMap.CENTRE
## Screenshots: look at a place instead of following the hero (x < 0: off).
var look_at: Vector2 = Vector2(-1, -1)
var _clock: float = 0.0
var _prompt: Dictionary = {}
## The station prompt's plate as last drawn in the village (screen px; empty when none), for the shell test.
var hint_plate: Rect2 = Rect2()
## The stations of the place she is in (TownMap's in the plaza; doors and boards elsewhere: HomeMap.stations_for).
var stations: Array[Dictionary] = []
## Which floor of her house is drawn (0 or 1).
var floor_no: int = 0
var _rest_poll: float = 0.0
## The station she was sent walking to by a click (the walk ends at its door, which opens).
var _walk_to: String = ""
## In the village: the open ground a click sent her to (x < 0: none) and when, for the mark it leaves.
var _walk_pt: Vector2 = Vector2(-1, -1)
var _walk_pt_at: float = -10.0
## The village, when this place is the plaza: children drawn behind this screen's own drawing (names, the HUD).
var _village: VillageView = null
## The camera before it is held to the baked ground and set on the pixel grid.
var _cam_soft: Vector2 = TownMap.CENTRE
## BUILD in her own house (HomeBuild): on, the piece in hand (an item id, 0 none), whether it is on the floor (else
## in her bag), how it is turned, and the last word on what happened.
var build: bool = false
var build_pick: int = 0
var build_house: bool = false
var build_turn: int = 0
var build_note: String = ""
## The way to the station she was sent to (Village.route), which station that was and when it was found.
var _way: PackedVector2Array = PackedVector2Array()
var _way_for: String = ""
var _way_at: float = -10.0
## In the village: the boxes no name is drawn over this frame (the HUD's: it is drawn after the names, and half a
## name would show round or through it).
var _clear: Array[Rect2] = []


func opened() -> void:
	modal = false
	nav_enabled = false
	# Crisp pixels, as the field's integer-scaled canvas draws them.
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	Sfx.play("bell")
	var t: Dictionary = shell.town
	stations = HomeMap.stations_for(shell.place, shell.street_plots)
	size_px = float(t.get("size", 4096))
	# The plaza is the village; the tavern, the guild hall, the yard and a house are rooms baked the same way.
	var map: String = Village.map_of(int(shell.place[0]))
	if not map.is_empty() and not Village.data_of(map).is_empty():
		Village.use(map)
		_village = VillageView.new()
		add_child(_village)
		_village.setup(self)
	me = int(t.get("me", -1))
	for m in t.get("members", []):
		_add_member(m)
	# Everyone starts where arrivals stand until the first snapshot (the gateway scatters them round it).
	if members.has(me):
		_cam_soft = _aim()
		cam = _cam_soft


func _add_member(m: Dictionary) -> void:
	var id: int = int(m["id"])
	var p: Vector2 = Village.arrive() if _village != null else TownMap.CENTRE
	members[id] = {"name": m["name"], "class": int(m["class"]), "race": int(m["race"]), "level": int(m["level"]), "look": int(m["look"]),
		"from": p, "to": p, "t0": _clock, "dir": 0, "say": "", "say_until": 0.0, "emote": "", "emote_at": 0.0,
		"beasts": 0, "pet_at": Vector2.INF, "pet_left": false, "pet_moving": false, "pet_t": _clock}


func shown(id: int) -> Vector2:
	var m: Dictionary = members.get(id, {})
	if m.is_empty():
		return TownMap.CENTRE
	return (m["from"] as Vector2).lerp(m["to"], clampf((_clock - float(m["t0"])) / SNAP_S, 0.0, 1.0))


## The gateway's pushes: snapshots, chat lines, arrivals and departures.
func on_push(msg: Dictionary) -> void:
	match int(msg["t"]):
		GwWire.P_TOWN_SNAPSHOT:
			snapshots += 1
			for row in msg["at"]:
				var id: int = int(row[0])
				if not members.has(id):
					continue
				var m: Dictionary = members[id]
				m["from"] = shown(id)
				m["to"] = Vector2(float(row[1]), float(row[2]))
				m["t0"] = _clock
				m["dir"] = int(row[3])
				m["beasts"] = int(row[4]) if row.size() > 4 else 0
		GwWire.P_TOWN_CHAT:
			var from: int = int(msg["from"])
			var emote: String = TownEmotes.parse(String(msg["text"]))
			if not emote.is_empty():
				chat_log.append({"name": "", "text": TownEmotes.line(String(msg["name"]), emote), "at": _clock, "mine": from == me, "emote": true})
				if members.has(from):
					members[from]["emote"] = emote
					members[from]["emote_at"] = _clock
			else:
				chat_log.append({"name": String(msg["name"]), "text": String(msg["text"]), "at": _clock, "mine": from == me})
			if chat_log.size() > 60:
				chat_log.pop_front()
			if emote.is_empty() and members.has(from):
				members[from]["say"] = String(msg["text"])
				members[from]["say_until"] = _clock + SAY_S
		GwWire.P_TOWN_ARRIVE:
			_add_member(msg["member"])
		GwWire.P_TOWN_DEPART:
			members.erase(int(msg["id"]))


func _process(delta: float) -> void:
	super(delta)
	_clock += delta
	if look_at.x >= 0.0:
		_cam_soft = look_at
	elif members.has(me):
		_cam_soft = _cam_soft.lerp(_aim(), 1.0 - exp(-delta * 12.0))
	cam = _cam_soft
	if _village != null:
		# Never past the baked ground, and on the pictures' pixel grid (a canvas px is 1 / ZOOM of a world px).
		var r: Rect2 = Village.rect()
		var half := Vector2(UiKit.W, UiKit.H) / (2.0 * ZOOM)
		cam = Vector2(clampf(cam.x, r.position.x + half.x, r.end.x - half.x), clampf(cam.y, r.position.y + half.y, r.end.y - half.y))
		cam = (cam * ZOOM).round() / ZOOM
	_send_direction()
	# No prompt while a panel is open over the town (the jetty's panel leaves the town in sight).
	_prompt = TownMap.near(shown(me), TownMap.USE_PX, stations) if (members.has(me) and shell.top() == self) else {}
	_poll_rest(delta)


## Where the camera wants to be: on her, in the village a little north of her.
func _aim() -> Vector2:
	return shown(me) + (Vector2(0, -VILLAGE_LOOK) if _village != null else Vector2.ZERO)


## True for a station or door of this place (the village asks, to light the one the mouse is on).
func is_station(id: String) -> bool:
	return not TownMap.station(id, stations).is_empty()


## True while the way out of town is lit: a hero who has not yet been out on a field and is still level 1, on the
## plaza. The gate pulses and an arrow at the screen's edge points to it; a click on either walks her there.
func gate_lit() -> bool:
	return int(shell.place[0]) == HomeMap.PLAZA and shell.last_outing.is_empty() and int(shell.hero.get("level", 1)) <= 1 and not TownMap.station("gate", stations).is_empty()


## True while a click is walking her somewhere.
func walking_by_click() -> bool:
	return not _walk_to.is_empty() or _walk_pt.x >= 0.0


func _stop_walk() -> void:
	_walk_to = ""
	_walk_pt = Vector2(-1, -1)


## The walk a click starts, to a far station or (in the village) a place on open ground: a heading each frame
## toward it, until a key is held (hers wins) or she is there; a station's door then opens.
func _walk_dir() -> int:
	var s: Dictionary = TownMap.station(_walk_to, stations)
	if not members.has(me) or (s.is_empty() and _walk_pt.x < 0.0):
		_stop_walk()
		return 0
	var goal: Vector2 = _walk_pt if s.is_empty() else (s["at"] as Vector2)
	var d: Vector2 = goal - shown(me)
	if d.length() <= (WALK_END_PX if s.is_empty() else float(s.get("reach", TownMap.USE_PX)) * 0.6):
		var sid: String = _walk_to
		_stop_walk()
		if not sid.is_empty():
			open_station(sid)
		return 0
	if _village != null:
		# Round the houses: the way over open ground, found again now and then as she goes.
		var key: String = _walk_to if not s.is_empty() else str(_walk_pt)
		if _way_for != key or _clock - _way_at > 1.0:
			_way = Village.route(shown(me), goal)
			_way_for = key
			_way_at = _clock
		return Village.follow(shown(me), _way, 4.0)
	const DEAD: float = 24.0
	return RealmClient._dir_code(0 if absf(d.x) < DEAD else int(signf(d.x)), 0 if absf(d.y) < DEAD else int(signf(d.y)))


func _send_direction() -> void:
	var d: int = 0
	if not typing and shell.top() == self:
		var dx: int = int(ShellSettings.held("right")) - int(ShellSettings.held("left"))
		var dy: int = int(ShellSettings.held("down")) - int(ShellSettings.held("up"))
		d = RealmClient._dir_code(dx, dy)
		if d != 0:
			_stop_walk()
		elif walking_by_click():
			d = _walk_dir()
	elif walking_by_click():
		_stop_walk()
	if _village != null and d != 0 and members.has(me):
		d = Village.steer(shown(me), d)
	if d != last_dir:
		last_dir = d
		shell.link.send_only(GwWire.town_input(d))


# ---- drawing

func w2s(p: Vector2) -> Vector2:
	return (p - cam) * ZOOM + Vector2(UiKit.W, UiKit.H) / 2.0


## The world point under a canvas point (w2s turned round).
func s2w(p: Vector2) -> Vector2:
	return cam + (p - Vector2(UiKit.W, UiKit.H) / 2.0) / ZOOM


func paint() -> void:
	if _village != null:
		_village_hits()
		_clear = _hud_boxes()
	else:
		_ground()
		HomeDraw.props(self)
		_world()
	if build:
		HomeBuild.draw(self)
	_walk_mark()
	_station_labels()
	_folk_labels()
	_hero_labels()
	_hud()
	_chat()
	_minimap()


func _hash(x: int, y: int) -> int:
	var h: int = (x * 73856093) ^ (y * 19349663)
	return absi(h) & 0xFFFF


## The flat places' floor: tiles tinted by place (HomeDraw.floor_tint), the room's rim.
func _ground() -> void:
	draw_rect(Rect2(0, 0, UiKit.W, UiKit.H), Color(0.04, 0.035, 0.045))
	var half := Vector2(UiKit.W, UiKit.H) / (2.0 * ZOOM)
	var tile: int = 64
	var x0: int = int(floor((cam.x - half.x) / tile))
	var x1: int = int(ceil((cam.x + half.x) / tile))
	var y0: int = int(floor((cam.y - half.y) / tile))
	var y1: int = int(ceil((cam.y + half.y) / tile))
	var ts: float = tile * ZOOM
	for ty in range(y0, y1 + 1):
		for tx in range(x0, x1 + 1):
			var wp := Vector2(tx * tile + tile / 2.0, ty * tile + tile / 2.0)
			if wp.x < 0 or wp.y < 0 or wp.x > size_px or wp.y > size_px:
				continue
			var h: int = _hash(tx, ty)
			var tint: Variant = HomeDraw.floor_tint(shell.place, wp)
			var v: float = float(h % 100) / 100.0 * 0.03
			var col: Color = Color(0.08 + v, 0.075 + v, 0.07 + v)
			if tint != null:
				var tc: Color = tint
				col = Color(tc.r + v, tc.g + v, tc.b + v)
			var r := Rect2(w2s(Vector2(tx * tile, ty * tile)), Vector2(ts, ts))
			draw_rect(r, col)
			if tint == null and h % 11 == 0:
				# Dead bracken here and there on bare ground.
				var c: Vector2 = r.position + Vector2(h % 37, (h / 7) % 37) * ZOOM
				draw_line(c, c + Vector2(3, -12) * ZOOM, Color(0.16, 0.13, 0.1), 1.0)
				draw_line(c, c + Vector2(-4, -9) * ZOOM, Color(0.16, 0.13, 0.1), 1.0)
	# The rim of the square.
	var rim := Rect2(w2s(Vector2.ZERO), Vector2(size_px, size_px) * ZOOM)
	draw_rect(rim, UiKit.BLOOD, false, 3.0)


## The village's stations take the mouse where their pictures stand (the pictures are VillageView's, which also
## makes the gate pulse while it is the lit way out); the nearer one wins where two overlap.
func _village_hits() -> void:
	var order: Array = stations.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["at"] as Vector2).y < (b["at"] as Vector2).y)
	for s in order:
		var r: Rect2 = _station_rect(s)
		if r.position.x > UiKit.W or r.end.x < 0.0 or r.position.y > UiKit.H or r.end.y < 0.0:
			continue
		hit("st:" + String(s["id"]), r)


## A flat place's stations, the fires to sit at and the heroes in one list by ground y: whoever stands further
## north is drawn first, so a hero behind a door is hidden by it and one in front is drawn over it.
func _world() -> void:
	var items: Array = []
	for s in stations:
		var picture: bool = UiArt.has_file("town_" + String(s["id"]))
		items.append([(s["at"] as Vector2).y + (PIC_BASE if picture else 0.0), 0, s])
	var fires: Array[Vector2] = HomeMap.fires_here(shell.place, shell.house.get("items", []))
	for f in fires:
		items.append([f.y + 8.0, 2, f])
	for th in HomeDraw.depth_things(self):
		items.append([float(th[0]), 4, th[1]])
	for id in members.keys():
		items.append([shown(id).y, 3, id])
	items.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for it in items:
		match int(it[1]):
			0:
				_station(it[2])
			2:
				HomeDraw.fire_picture(self, it[2])
			3:
				_hero(int(it[2]))
			4:
				HomeDraw.thing_picture(self, it[2])


func _station_rect(s: Dictionary) -> Rect2:
	if _village != null:
		var vr: Rect2 = _village.station_screen_rect(String(s["id"]))
		if vr.size.x > 0.0:
			return vr
	var c: Vector2 = w2s(s["at"])
	if UiArt.has_file("town_" + String(s["id"])):
		var ps: Vector2 = UiArt.texture("town_" + String(s["id"]), 96).get_size() * PIC_K * ZOOM
		return Rect2(Vector2(c.x - ps.x / 2.0, c.y + PIC_BASE * ZOOM - ps.y), ps)
	var sz: Vector2 = (s["size"] as Vector2) * ZOOM
	return Rect2(c - sz / 2.0, sz)


func _station(s: Dictionary) -> void:
	var c: Vector2 = w2s(s["at"])
	if c.x < -400 or c.x > UiKit.W + 400 or c.y < -400 or c.y > UiKit.H + 400:
		return
	var r: Rect2 = _station_rect(s)
	var id: String = "st:" + String(s["id"])
	if s["id"] == "gate" and gate_lit():
		UiKit.glow(self, r, _clock)
	var near_it: bool = not _prompt.is_empty() and _prompt["id"] == s["id"]
	hit(id, r)
	if UiArt.has_file("town_" + String(s["id"])):
		# The picture at its own size (a pixel as big as a hero's), standing on the station's point.
		draw_texture_rect(UiArt.texture("town_" + String(s["id"]), 96), r, false, Color(1.3, 1.25, 1.15) if (near_it or hover_id == id) else Color.WHITE)
		return
	var col: Color = s["col"]
	draw_rect(r, col.darkened(0.55))
	draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.34)), col)
	draw_rect(r, UiKit.GOLD if (near_it or hover_id == id) else UiKit.GOLD_DIM, false, 2.0)
	UiKit.rune(self, c - Vector2(12, 14), stations.find(s) + 2, 24.0, Color(UiKit.GOLD, 0.7), 1.5)
	if s["id"] == "gate":
		for k in 6:
			var gx: float = r.position.x + (k + 0.5) * r.size.x / 6.0
			draw_rect(Rect2(gx - 9, r.end.y - 30, 18, 30), Color(0.02, 0.02, 0.03))
			draw_arc(Vector2(gx, r.end.y - 30), 9.0, PI, TAU, 10, UiKit.GOLD_DIM, 1.0)


## Where a click sent her: a small gold ring on the ground that closes and fades.
func _walk_mark() -> void:
	var age: float = _clock - _walk_pt_at
	if _walk_pt.x < 0.0 or age > WALK_MARK_S:
		return
	var k: float = age / WALK_MARK_S
	draw_set_transform(w2s(_walk_pt), 0.0, Vector2(1.0, 0.45))
	draw_arc(Vector2.ZERO, 16.0 - 9.0 * k, 0.0, TAU, 20, Color(UiKit.GOLD, 0.9 * (1.0 - k)), 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Names and the use prompt, over everything. A name that would fall under the title bar at the top goes below it.
## In the village the houses stand close, so a name shows only for the station she is near or the mouse is on
## (and the gate while it is the lit way out); it sits on a dark plate so a roof behind never drowns it.
func _station_labels() -> void:
	var here: Vector2 = shown(me)
	hint_plate = Rect2()
	for s in stations:
		var c: Vector2 = w2s(s["at"])
		if c.x < -400 or c.x > UiKit.W + 400 or c.y < -400 or c.y > UiKit.H + 400:
			continue
		var r: Rect2 = _station_rect(s)
		var near_it: bool = not _prompt.is_empty() and _prompt["id"] == s["id"]
		var ly: float = r.position.y - 20.0
		var lifted: bool = false
		if _village != null:
			var lit_gate: bool = s["id"] == "gate" and gate_lit()
			if not (near_it or lit_gate or hover_id == "st:" + String(s["id"]) or here.distance_to(s["at"]) <= NAME_PX):
				continue
			if r.end.y < TITLE_BAR_Y + 24.0 or r.position.y > UiKit.H or r.end.x < 0.0 or r.position.x > UiKit.W:
				continue		# its picture is off the screen (the gate's arrow names it then)
			c.x = r.get_center().x
			var ly0: float = ly
			ly = maxf(_label_clear_of_me(String(s["name"]), c.x, ly), TITLE_BAR_Y + 6.0)
			lifted = _label_clear_of_me(String(s["name"]), c.x, ly0) != ly0
			var w: float = UiKit.text_width(String(s["name"]), 14) + 16.0
			var plate := Rect2(c.x - w / 2.0, ly - 2.0, w, 20.0)
			if _on_hud(plate) and not near_it:
				continue
			draw_rect(plate, Color(0.04, 0.035, 0.045, 0.72))
		else:
			if absf(c.x - UiKit.W / 2.0) < 150.0 and ly < TITLE_BAR_Y:
				ly = TITLE_BAR_Y
			var ly1: float = _label_clear_of_me(String(s["name"]), c.x, ly)
			lifted = ly1 != ly
			ly = ly1
		UiKit.text(self, Vector2(c.x, ly), String(s["name"]), 14, UiKit.GOLD if near_it else UiKit.BONE, HORIZONTAL_ALIGNMENT_CENTER)
		# A door has no words of its own: the HUD's prompt already says "[F] OUT TO THE VILLAGE", so no lone "[F]".
		if near_it and not String(s["what"]).is_empty():
			var hint: String = "[%s]  %s" % [ShellSettings.key_label(ShellSettings.key("interact")), String(s["what"])]
			var hy: float = minf(r.end.y + 6.0, UiKit.H - 150.0)
			if _village != null:
				var hw: float = UiKit.text_width(hint, 12) + 14.0
				hy = _hint_clear_of_me(Rect2(c.x - hw / 2.0, hy - 2.0, hw, 18.0))
				if lifted:
					hy = ly - 22.0		# her name, this station's name over it, the prompt over both
				hint_plate = Rect2(c.x - hw / 2.0, hy - 2.0, hw, 18.0)
				draw_rect(hint_plate, Color(0.04, 0.035, 0.045, 0.72))
			UiKit.text(self, Vector2(c.x, hy), hint, 12, UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER)


## A hero, on the sheet `c` (this screen in the flat places, the village's scene in the plaza).
func _hero(id: int, c: CanvasItem = self) -> void:
	var m: Dictionary = members[id]
	var p: Vector2 = w2s(shown(id))
	if p.x < -60 or p.x > UiKit.W + 60 or p.y < -60 or p.y > UiKit.H + 100:
		return
	var d: int = int(m["dir"])
	var moving: bool = (m["from"] as Vector2).distance_to(m["to"]) > 0.5
	# Her beasts (the snapshot's word): the pet at her heel, drawn first; the mount over her legs, drawn last.
	var bw: int = int(m.get("beasts", 0))
	var mount: int = bw & 0x7F
	var coming: bool = (bw & 0x80) != 0
	var riding: bool = mount > 0 and not coming
	_town_pet(c, id, m, bw >> 8, d in [4, 5, 6])
	# Her pictures in her own look (HeroLooks keeps them): what tells her from another of her race and class.
	var e: Dictionary = FieldArt.hero_entry(int(m["class"]), int(m["race"]), int(m["look"]))
	if e.is_empty():
		_foot_shadow(c, p, 0.4)
		return
	# Her shadow under her feet as they are drawn (on the mount's when she rides).
	_foot_shadow(c, Vector2(p.x, p.y + FOOT_DROP * ZOOM) if riding else _feet_at(p, e, moving), 0.4)
	# As in the field: the walk strip's frames while she moves, the frame she stands in when still, mirrored facing west.
	var tex: Texture2D = e["tex"] if moving and not riding else e["still"]
	var n: int = int(e["anim"]) if moving and not riding else 1
	var fw: float = float(tex.get_width()) / n
	var f: int = (int((_clock + float(id) * 0.37) * float(e["fps"])) % n) if moving and not riding else 0
	var region := Rect2(f * fw, 0, fw, tex.get_height())
	var sz: Vector2 = region.size * float(e["scale"]) * ZOOM
	var dst := Rect2(p.x - sz.x / 2.0 - _feet_dx(e, moving), p.y + FOOT_DROP * ZOOM - sz.y, sz.x, sz.y)
	var col: Color = Color.WHITE
	var flip: bool = d in [4, 5, 6]
	var feet := Vector2(p.x, p.y + FOOT_DROP * ZOOM)
	if riding:
		var l: Vector2 = BeastArt.lift(mount, int(m["race"])) * ZOOM
		dst.position += Vector2(-l.x if flip else l.x, -l.y)
	var emote: String = emote_of(id)
	var em: Array = HeroLooks.emote(e, emote) if not emote.is_empty() and not moving else []
	if not em.is_empty():
		# Her emote's own strip, at the frame the field would show.
		tex = em[0]
		n = int(em[1])
		fw = float(tex.get_width()) / n
		f = TownEmotes.frame(emote, _clock - float(m["emote_at"]), n)
		region = Rect2(f * fw, 0, fw, tex.get_height())
		sz = region.size * float(e["scale"]) * ZOOM
		dst = Rect2(p.x - sz.x / 2.0, p.y + FOOT_DROP * ZOOM - sz.y, sz.x, sz.y)
	elif not emote.is_empty() and not moving:
		# No strip: the emote's pose: lifted, squashed from the feet, or turned (a dance turns her back and forth).
		var pose: Array = TownEmotes.pose(emote, _clock - float(m["emote_at"]))
		var h: float = sz.y * float(pose[1])
		dst = Rect2(dst.position.x, p.y + FOOT_DROP * ZOOM - h - float(pose[0]) * ZOOM, sz.x, h)
		flip = flip != bool(pose[2])
	if flip:
		c.draw_set_transform(Vector2(p.x * 2.0, 0), 0.0, Vector2(-1, 1))
		c.draw_texture_rect_region(tex, dst, region, col)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		c.draw_texture_rect_region(tex, dst, region, col)
	if mount > 0:
		var a: float = 1.0 if riding else 0.45 + 0.3 * sin(_clock * 8.0)
		BeastArt.draw(c, BeastArt.mount_entry(mount), feet, ZOOM, flip, moving and riding, _clock, id, Color(1, 1, 1, a))


## A walker's pet (`pet` 1.., 0 none) following her on the sheet `c`, in world px kept in her member row.
func _town_pet(c: CanvasItem, id: int, m: Dictionary, pet: int, left: bool) -> void:
	if pet <= 0:
		m["pet_at"] = Vector2.INF
		return
	var dt: float = clampf(_clock - float(m.get("pet_t", _clock)), 0.0, 0.25)
	m["pet_t"] = _clock
	var got: Array = BeastArt.pet_follow(m.get("pet_at", Vector2.INF), BeastArt.pet_spot(shown(id), left), dt, bool(m.get("pet_left", left)))
	m["pet_at"] = got[0]
	m["pet_moving"] = got[1]
	m["pet_left"] = got[2]
	var pp: Vector2 = w2s(got[0])
	var pe: Dictionary = BeastArt.pet_entry(pet)
	c.draw_set_transform(pp + Vector2(0, FOOT_DROP * ZOOM + 1.0), 0.0, Vector2(1.0, 0.4))
	c.draw_circle(Vector2.ZERO, 6.0 * ZOOM, Color(0, 0, 0, 0.25))
	c.draw_set_transform(Vector2.ZERO)
	BeastArt.draw(c, pe, pp + Vector2(0, FOOT_DROP * ZOOM), ZOOM, bool(got[2]), bool(got[1]), _clock, id)


## How far (screen px) a walker's figure is drawn left so her feet, not her frame's middle, stand on her place
## (HeroLooks.foot_dx; mirrored with her when she faces west).
func _feet_dx(e: Dictionary, moving: bool) -> float:
	return float(e.get("walk_dx" if moving else "still_dx", 0.0)) * float(e["scale"]) * ZOOM


## Where a walker's feet are drawn on the screen, standing at screen point `p` (her frame's bottom edge sits
## FOOT_DROP under her place, and her pictures are cut with clear rows under the feet: HeroLooks `foot_pad` while
## she walks, `still_pad` standing). Her shadow goes here, not on her place (28 Dec: it floated beside her feet).
func _feet_at(p: Vector2, e: Dictionary, moving: bool) -> Vector2:
	var pad: float = float(e.get("foot_pad" if moving else "still_pad", 0.0)) * float(e.get("scale", 1.0))
	return Vector2(p.x, p.y + (FOOT_DROP - pad) * ZOOM)


## The shadow under a walker's feet: a disc on the flat floors, an oval on the village's slanted ground. Your own
## hero has the same one as everybody (no ring): her name over her head is gold.
func _foot_shadow(c: CanvasItem, p: Vector2, dark: float) -> void:
	if _village == null:
		c.draw_circle(p + Vector2(0, 2), 12.0 * ZOOM * 0.8, Color(0, 0, 0, dark))
		return
	c.draw_set_transform(p + Vector2(0, 1), 0.0, Vector2(1.0, 0.4))
	c.draw_circle(Vector2.ZERO, 9.0 * ZOOM * 0.8, Color(0, 0, 0, dark + 0.1))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The emote a hero is doing now ("" when none, or once it has run its time).
func emote_of(id: int) -> String:
	if not members.has(id):
		return ""
	var m: Dictionary = members[id]
	var e: String = String(m.get("emote", ""))
	return e if not e.is_empty() and _clock - float(m["emote_at"]) < TownEmotes.seconds(e) else ""


## One of the townsfolk (TownFolk) on the village's scene: a hero's picture, a little greyed, walking or standing.
func _folk(i: int, fp: Array, c: CanvasItem = self) -> void:
	var p: Vector2 = w2s(fp[0])
	if p.x < -60 or p.x > UiKit.W + 60 or p.y < -60 or p.y > UiKit.H + 100:
		return
	var e: Dictionary = FieldArt.hero_entry(TownFolk.class_of(i), TownFolk.race_of(i), TownFolk.look_of(i))
	var walking: bool = bool(fp[2])
	if e.is_empty():
		_foot_shadow(c, p, 0.3)
		return
	_foot_shadow(c, _feet_at(p, e, walking), 0.3)
	var tex: Texture2D = e["tex"] if walking else e["still"]
	var n: int = int(e["anim"]) if walking else 1
	var fw: float = float(tex.get_width()) / n
	var fr: int = (int((_clock + float(i) * 0.53) * float(e["fps"]) * 0.8) % n) if walking else 0
	var region := Rect2(fr * fw, 0, fw, tex.get_height())
	var sz: Vector2 = region.size * float(e["scale"]) * ZOOM
	var dst := Rect2(p.x - sz.x / 2.0 - _feet_dx(e, walking), p.y + FOOT_DROP * ZOOM - sz.y, sz.x, sz.y)
	if bool(fp[1]):
		c.draw_set_transform(Vector2(p.x * 2.0, 0), 0.0, Vector2(-1, 1))
		c.draw_texture_rect_region(tex, dst, region, TownFolk.TINT)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		c.draw_texture_rect_region(tex, dst, region, TownFolk.TINT)


## The townsfolk's plain grey names, over the night (a hero's name is gold or bone and has her level).
func _folk_labels() -> void:
	if _village == null:
		return
	for i in TownFolk.count():
		var p: Vector2 = w2s(TownFolk.pose(i, _clock)[0])
		if p.x < -60 or p.x > UiKit.W + 60 or p.y < -60 or p.y > UiKit.H + 100:
			continue
		_name(Vector2(p.x, _head_y(p, FieldArt.hero_entry(TownFolk.class_of(i), TownFolk.race_of(i), TownFolk.look_of(i))) - NAME_UP), TownFolk.name_of(i), 11, UiKit.BONE_DIM, 0.4)


## The screen y of the top of a walker's head, standing at screen point `p`, from her pictures (`e`, HeroLooks.entry).
func _head_y(p: Vector2, e: Dictionary) -> float:
	return p.y + (FOOT_DROP - float(e.get("tall", HERO_BOX))) * ZOOM


## A name over a walker's head. In the village it stands on a dark plate, and the plate is darker where a fire's
## light is strong behind it, so the hall's fire never drowns it.
func _name(at: Vector2, s: String, size: int, col: Color, dark: float) -> void:
	if _village != null:
		var w: float = UiKit.text_width(s, size) + 10.0
		var plate := Rect2(at.x - w / 2.0, at.y - 1.0, w, UiKit.line_height(size) + 2.0)
		if _on_hud(plate):
			return
		var lit: float = _village.light_at(s2w(plate.get_center()))
		draw_rect(plate, Color(0.04, 0.035, 0.045, lerpf(dark, maxf(dark, PLATE_LIT), smoothstep(PLATE_LIT_FROM, PLATE_LIT_FULL, lit))))
	UiKit.text(self, at, s, size, col, HORIZONTAL_ALIGNMENT_CENTER)


## Her own name plate and what stands over it (an emote or speech), as `_hero_labels` draws them (screen px).
func my_label_rect() -> Rect2:
	if not members.has(me):
		return Rect2()
	var m: Dictionary = members[me]
	var p: Vector2 = w2s(shown(me))
	var top: float = _head_y(p, FieldArt.hero_entry(int(m["class"]), int(m["race"]), int(m["look"]))) - NAME_UP
	var label: String = "%s  %d" % [String(m["name"]), int(m["level"])]
	var w: float = UiKit.text_width(label, 12) + 10.0
	var over: float = 26.0 if not emote_of(me).is_empty() or float(m["say_until"]) > _clock else 0.0
	return Rect2(p.x - w / 2.0, top - 1.0 - over, w, UiKit.line_height(12) + 2.0 + over)


## A station's name at text y `ly` never lies across her: a door she stands at (she arrives just inside it) is
## named just over her own name instead (15 Dec playtest). Returns the name's text y.
func _label_clear_of_me(name: String, cx: float, ly: float) -> float:
	var w: float = UiKit.text_width(name, 14) + 16.0
	if not Rect2(cx - w / 2.0, ly - 2.0, w, 20.0).intersects(_my_body_rect()):
		return ly
	return my_label_rect().position.y - 24.0


## Her figure and her name plate over it, on the screen.
func _my_body_rect() -> Rect2:
	var mine: Rect2 = my_label_rect()
	if mine.size == Vector2.ZERO:
		return Rect2()
	var feet: float = w2s(shown(me)).y + 6.0
	return Rect2(minf(mine.position.x, mine.get_center().x - 24.0), mine.position.y, maxf(mine.size.x, 48.0), feet - mine.position.y)


## A station's use prompt (its plate `plate`) never lies over her own name: when they would meet, the prompt
## stands just over her name (and over what she says), stacked. Returns the prompt's text y.
func _hint_clear_of_me(plate: Rect2) -> float:
	var mine: Rect2 = my_label_rect()
	if mine.size == Vector2.ZERO or not plate.grow(2.0).intersects(mine):
		return plate.position.y + 2.0
	return maxf(mine.position.y - plate.size.y - 4.0, TITLE_BAR_Y + 6.0) + 2.0


## Every hero's name and speech, over everything.
func _hero_labels() -> void:
	for id in members.keys():
		var m: Dictionary = members[id]
		var p: Vector2 = w2s(shown(id))
		if p.x < -60 or p.x > UiKit.W + 60 or p.y < -60 or p.y > UiKit.H + 100:
			continue
		var mine: bool = id == me
		var label: String = "%s  %d" % [String(m["name"]), int(m["level"])]
		# Her name sits just over her own head (a dwarf's lower than an orc's), what she says or does over that.
		var top: float = _head_y(p, FieldArt.hero_entry(int(m["class"]), int(m["race"]), int(m["look"]))) - NAME_UP
		_name(Vector2(p.x, top), label, 12, UiKit.GOLD if mine else UiKit.BONE, 0.55)
		var emote: String = emote_of(id)
		if not emote.is_empty():
			var es: String = "* %s *" % String(TownEmotes.EMOTES[emote][0])
			var ew: float = UiKit.text_width(es, 12) + 14.0
			_name(Vector2(p.x, top - 22.0), es, 12, UiKit.GOLD, 0.55)
			draw_line(Vector2(p.x - ew / 2.0, top - 4.0), Vector2(p.x + ew / 2.0, top - 4.0), Color(UiKit.GOLD_DIM, 0.5), 1.0)
		elif float(m["say_until"]) > _clock:
			var s: String = String(m["say"])
			var w: float = minf(UiKit.text_width(s, 12), 260.0) + 14.0
			var br := Rect2(p.x - w / 2.0, top - 26.0, w, 20)
			UiKit.frame(self, br, UiKit.GOLD_DIM, Color(0.05, 0.04, 0.05, 0.92))
			UiKit.text(self, br.position + Vector2(7, 3), s.left(40), 12, UiKit.BONE)


func _hud() -> void:
	var h: Dictionary = shell.hero
	var r: Rect2 = HUD_CARD
	UiKit.frame(self, r)
	UiKit.text(self, r.position + Vector2(10, 6), String(h.get("name", "?")), 17, UiKit.BONE)
	UiKit.text(self, r.position + Vector2(10, 27), "LEVEL %d %s" % [int(h.get("level", 1)), GameNames.class_name_of(int(h.get("class", 0)))], 13, UiKit.GOLD)
	# Coin and embers, each after its picture.
	var coin_s: String = "%s COIN" % GameNames.commas(shell.coin())
	draw_texture_rect(UiArt.stack_icon(GameNames.KIND_COIN, 16), Rect2(r.position + Vector2(10, 50), Vector2(16, 16)), false)
	UiKit.text(self, r.position + Vector2(30, 48), coin_s, 12, UiKit.BONE_DIM)
	var ex: float = r.position.x + 30.0 + UiKit.text_width(coin_s, 12) + 14.0
	draw_texture_rect(UiArt.stack_icon(GameNames.KIND_EMBERS, 16), Rect2(Vector2(ex, r.position.y + 50), Vector2(16, 16)), false)
	UiKit.text(self, Vector2(ex + 20.0, r.position.y + 48), "%s EMBERS" % GameNames.commas(shell.stack_count(GameNames.PLACE_BAG, GameNames.KIND_EMBERS)), 12, UiKit.BONE_DIM)
	# Her unspent points: a gentle plate beside her card; a click opens the sheet, where she spends them.
	if int(h.get("unspent", 0)) > 0:
		var words: String = ("%d POINT TO SPEND" if int(h["unspent"]) == 1 else "%d POINTS TO SPEND") % int(h["unspent"])
		var pr := Rect2(r.end.x + 6, r.position.y + 22, UiKit.text_width(words, 12) + 16.0, 22)
		var glow: float = 0.5 + 0.5 * sin(time * 2.4)
		draw_rect(pr, Color(0.06, 0.08, 0.05, 0.85))
		draw_rect(pr, Color(UiKit.GOOD, 0.3 + 0.4 * glow), false, 1.0)
		UiKit.text(self, pr.position + Vector2(8, 4), words, 12, UiKit.GOOD if hover_id != "points" else UiKit.BONE)
		hit("points", pr)
	button("bestiary", Rect2(UiKit.W - 330, 44, 76, 26), "BESTIARY", true, false, 11, UiArt.glyph("beasts"))
	button("sheet", Rect2(UiKit.W - 330, 10, 76, 30), "SHEET", true, false, 13, UiArt.glyph("sheet"))
	button("bag", Rect2(UiKit.W - 250, 10, 76, 30), "BAG", true, false, 13, UiArt.glyph("bag"))
	button("settings", Rect2(UiKit.W - 170, 10, 76, 30), "MENU", true, false, 13, UiArt.glyph("menu"))
	button("leave", Rect2(UiKit.W - 90, 10, 80, 30), "HEROES", true, false, 13, UiArt.glyph("heroes"))
	# Living together (job T1): the party, the guild and the channels past say.
	button("party", Rect2(UiKit.W - 250, 44, 76, 26), "PARTY" + (" %d" % shell.party["members"].size() if not shell.party.is_empty() else ""), true, false, 12, UiArt.glyph("party"))
	button("guild", Rect2(UiKit.W - 170, 44, 76, 26), "GUILD", true, false, 12, UiArt.glyph("guild"))
	button("social", Rect2(UiKit.W - 90, 44, 80, 26), "CHAT" + (" *" if not shell.invites.is_empty() else ""), true, false, 12, UiArt.glyph("chat"))
	_place_hud()
	_duel_hud()
	_gate_arrow()
	if not _prompt.is_empty():
		var s: String = "[%s]  %s" % [ShellSettings.key_label(ShellSettings.key("interact")), String(_prompt["name"])]
		var w: float = UiKit.text_width(s, 18) + 30.0
		var pr := Rect2((UiKit.W - w) / 2.0, UiKit.H - 128, w, 32)
		hit("prompt", pr)
		UiKit.frame(self, pr, UiKit.GOLD, Color(0.1, 0.04, 0.04, 0.95))
		UiKit.text(self, pr.position + Vector2(w / 2.0, 6), s, 18, UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER)


## Where the gate's arrow is now and whether it points up ([at, up]); [] while it is not shown (the way out is not
## lit, the gates are in view, or she is already walking to them).
func _gate_arrow_at() -> Array:
	if not gate_lit() or _walk_to == "gate":
		return []
	var c: Vector2 = w2s(TownMap.station("gate", stations)["at"])
	if c.y < UiKit.H - 30.0 and c.y > 40.0 and c.x > 0.0 and c.x < UiKit.W:
		return []
	var up: bool = c.y <= 40.0
	var bob: float = 5.0 * sin(_clock * 4.0)
	# Clear of the minimap (bottom right) and, over the chat's column (bottom left), lifted above its lines.
	var at := Vector2(clampf(c.x, 110.0, UiKit.W - 240.0), UiKit.H - 70.0 + bob)
	if at.x - 100.0 < 540.0:
		at.y -= 110.0
	if up:
		# Between the hero's card and the buttons of the top right.
		at = Vector2(clampf(c.x, 372.0, UiKit.W - 442.0), 66.0 + bob * 0.6)
	return [at, up]


func _gate_arrow_box(at: Vector2) -> Rect2:
	return Rect2(at - Vector2(96, 22), Vector2(192, 50))


## What the HUD covers now: the hero's card and the buttons under it, the buttons of the top right, the place's
## name, the gate's arrow, the chat's box and its lines, the map.
func _hud_boxes() -> Array[Rect2]:
	var pw: float = UiKit.text_width(HomeMap.place_name(int(shell.place[0]), int(shell.place[1])), 16) + 28.0
	var lines: float = float(_chat_shown().size()) * 15.0
	var out: Array[Rect2] = [Rect2(10, 10, 250, 100), Rect2(UiKit.W - 330, 10, 320, 60), Rect2(UiKit.W / 2.0 - pw / 2.0, 6, pw, 26),
		Rect2(10, UiKit.H - 36.0 - lines, 520, 36.0 + lines), _map_rect()]
	var where: Array = _gate_arrow_at()
	if not where.is_empty():
		out.append(_gate_arrow_box(where[0]).grow(6.0))
	return out


## True when a name's plate would lie on the HUD.
func _on_hud(plate: Rect2) -> bool:
	for box in _clear:
		if box.intersects(plate):
			return true
	return false


## The lit way out: a bobbing gold arrow on the screen's edge toward the field gates (hidden once they are in view).
## The village's gatehouse is north of everything, so there the arrow sits under the place's name and points up.
func _gate_arrow() -> void:
	var where: Array = _gate_arrow_at()
	if where.is_empty():
		return
	var at: Vector2 = where[0]
	var up: bool = where[1]
	var pr: Rect2 = _gate_arrow_box(at)
	hit("gate_arrow", pr)
	UiKit.frame(self, pr, UiKit.GOLD, Color(0.1, 0.04, 0.04, 0.9))
	UiKit.text(self, at + Vector2(0, 2 if up else -16), "THE FIELD GATES", 14, UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	if up:
		draw_colored_polygon(PackedVector2Array([at + Vector2(-11, -4), at + Vector2(11, -4), at + Vector2(0, -18)]), UiKit.GOLD)
	else:
		draw_colored_polygon(PackedVector2Array([at + Vector2(-12, 6), at + Vector2(12, 6), at + Vector2(0, 22)]), UiKit.GOLD)


## A duel running or a challenge waiting shows under the hero's card; a challenge is answered on THE DUEL RING's
## screen (it opens by itself; the banner is a way back to it).
func _duel_hud() -> void:
	var s: String = ""
	if not shell.duel.is_empty():
		s = "DUEL WITH %s: WALK TO FIGHT" % String(shell.duel["name"]).to_upper()
	elif not shell.duel_offer.is_empty():
		s = "%s CHALLENGES YOU: ANSWER" % String(shell.duel_offer["name"]).to_upper()
	if s.is_empty():
		return
	var w: float = UiKit.text_width(s, 14) + 24.0
	var r := Rect2(10, 86, w, 26)
	hit("duel_banner", r)
	UiKit.frame(self, r, UiKit.BAD, Color(0.14, 0.03, 0.03, 0.95))
	UiKit.text(self, r.position + Vector2(12, 4), s, 14, UiKit.BONE)


func _chat() -> void:
	var y: float = UiKit.H - 28.0
	var box := Rect2(10, y, 520, 22)
	hit("chatbox", box)
	UiKit.frame(self, box, UiKit.GOLD if typing else UiKit.GOLD_DIM, Color(0.04, 0.035, 0.045, 0.9))
	var cur: String = "_" if typing and int(time * 2.0) % 2 == 0 else ""
	UiKit.text(self, box.position + Vector2(8, 3), (chat_text + cur) if typing else "Press ENTER to speak.  " + TownEmotes.HINT, 12, UiKit.BONE if typing else UiKit.BONE_DIM)
	var shown_lines: Array[Dictionary] = _chat_shown()
	for i in shown_lines.size():
		var c: Dictionary = shown_lines[i]
		var line: String = String(c["text"]) if bool(c.get("emote", false)) else "%s: %s" % [c["name"], c["text"]]
		var yy: float = y - 8 - (shown_lines.size() - i) * 15.0
		draw_rect(Rect2(10, yy - 1, minf(UiKit.text_width(line, 12) + 10, 520), 15), Color(0, 0, 0, 0.45))
		UiKit.text(self, Vector2(14, yy), line, 12, UiKit.GOLD_DIM if bool(c.get("emote", false)) else (UiKit.GOLD if bool(c["mine"]) else UiKit.BONE))


## The chat's lines that show now: the last CHAT_LINES said in the last CHAT_SHOW_S seconds (all of the last ones
## while she types).
func _chat_shown() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in chat_log:
		if _clock - float(c["at"]) < CHAT_SHOW_S or typing:
			out.append(c)
	return out.slice(maxi(0, out.size() - CHAT_LINES))


func _map_rect() -> Rect2:
	return Rect2(UiKit.W - 124, UiKit.H - 124, 114, 114)


func _minimap() -> void:
	var r: Rect2 = _map_rect()
	UiKit.frame(self, r, UiKit.GOLD_DIM, Color(0.03, 0.03, 0.04, 0.85))
	var k: float = (r.size.x - 8.0) / size_px
	var o: Vector2 = r.position + Vector2(4, 4)
	if _village != null:
		# The village alone, not the empty room round it: its river, then stations and heroes as everywhere.
		# A room (tavern, hall, yard, house) is small: all of it, its floor a shade lighter than the frame.
		var room: bool = Village.current() != "village"
		var vr: Rect2 = Village.rect() if room else Village.rect().grow_individual(-232.0, -120.0, -232.0, -112.0)
		k = (r.size.x - 8.0) / maxf(vr.size.x, vr.size.y)
		o = r.position + Vector2(4 + (r.size.x - 8.0 - vr.size.x * k) / 2.0, 4 + (r.size.y - 8.0 - vr.size.y * k) / 2.0) - vr.position * k
		if room:
			draw_rect(Rect2(o + vr.position * k, vr.size * k), Color(0.12, 0.1, 0.08, 0.9))
		var inner: Rect2 = r.grow(-4.0)
		var river := PackedVector2Array()
		for rp in Village.data().get("river", []):
			var q: Vector2 = o + Village.pt(rp) * k
			river.append(Vector2(clampf(q.x, inner.position.x, inner.end.x), clampf(q.y, inner.position.y, inner.end.y)))
		if river.size() >= 2:
			draw_polyline(river, Color(0.16, 0.28, 0.42), 5.0)
		for f in HomeMap.fires_here(shell.place):
			draw_rect(Rect2(o + f * k - Vector2(2, 2), Vector2(5, 5)), Color(0.95, 0.5, 0.15))
	# Markers, each on a dark rim so it reads over the river and the fires: a station a gold lozenge, the way out
	# to the fields a red one, the other heroes bone dots, her own a larger green one with a light ring.
	for s in stations:
		var c: Vector2 = (o + (s["at"] as Vector2) * k).round()
		var gate: bool = String(s["id"]) == "gate"
		_map_mark(c, 4.0 if gate else 3.0, UiKit.BLOOD_BRIGHT if gate else UiKit.GOLD)
	for id in members:
		if id == me:
			continue
		var p: Vector2 = (o + shown(id) * k).round()
		draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), UiKit.BONE)
	if members.has(me):
		var mp: Vector2 = (o + shown(me) * k).round()
		draw_rect(Rect2(mp - Vector2(4, 4), Vector2(8, 8)), Color(0, 0, 0, 0.85))
		draw_rect(Rect2(mp - Vector2(3, 3), Vector2(6, 6)), Color(0.9, 1.0, 0.85))
		draw_rect(Rect2(mp - Vector2(2, 2), Vector2(4, 4)), UiKit.GOOD)


## A map marker: a lozenge of `r` px in `col` on a dark rim.
func _map_mark(c: Vector2, r: float, col: Color) -> void:
	var rim := PackedVector2Array([c + Vector2(0, -r - 1.5), c + Vector2(r + 1.5, 0), c + Vector2(0, r + 1.5), c + Vector2(-r - 1.5, 0)])
	draw_colored_polygon(rim, Color(0, 0, 0, 0.85))
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), col)


# ---- input

func on_press(id: String) -> void:
	if id.begins_with("b:"):
		HomeBuild.press(self, id)
		return
	if id.begins_with("st:"):
		var sid: String = id.trim_prefix("st:")
		var s: Dictionary = TownMap.station(sid, stations)
		# In the village a click opens the station she stands at and walks her to any other.
		var click_px: float = float(s.get("reach", TownMap.USE_PX)) if _village != null else TownMap.CLICK_PX
		_stop_walk()
		if shown(me).distance_to(s["at"]) <= click_px:
			open_station(sid)
		else:
			_walk_to = sid
		return
	match id:
		"gate_arrow":
			_stop_walk()
			_walk_to = "gate"
		"prompt":
			if not _prompt.is_empty():
				open_station(String(_prompt["id"]))
		"sheet", "points":
			open_sheet()
		"bestiary":
			open_bestiary()
		"bag":
			open_bag()
		"party":
			_open_social("PartyPanel", PartyPanel)
		"guild":
			_open_social("GuildPanel", GuildPanel)
		"social":
			_open_social("ChatPanel", ChatPanel)
		"settings":
			shell.open_panel(SettingsPanel.new())
		"leave":
			shell.leave_town()
		"places":
			_open_home("PlacesPanel", PlacesPanel)
		"duel_banner":
			if shell.duel.is_empty():
				_open_home("DuelPanel", DuelPanel)
		"house":
			_open_home("HousePanel", HousePanel)
		"street":
			_open_home("StreetPanel", StreetPanel)
		"sit":
			sit_or_stand()
		"life":
			_open_home("SkillsPanel", SkillsPanel)
		"stairs":
			floor_no = 1 - floor_no
		"build":
			if build:
				HomeBuild.leave(self)
			else:
				HomeBuild.enter(self)
		"chatbox":
			typing = true


## A click on the village's open ground walks her there, round the houses (a click on a roof or the river walks her
## to the nearest ground she can stand on). Not through the hero's card or the map.
func on_click_empty(pos: Vector2) -> void:
	if build:
		HomeBuild.click(self, pos)
		return
	if _village == null or typing or not members.has(me) or HUD_CARD.has_point(pos) or _map_rect().has_point(pos):
		return
	var cell: Vector2i = Village.nearest_open(s2w(pos))
	if cell.x < 0:
		return
	_stop_walk()
	_walk_pt = Village.cell_middle(cell)
	_walk_pt_at = _clock


func _open_social(cls_name: String, cls: GDScript) -> void:
	if shell.panel_of(cls_name) == null:
		shell.open_panel(cls.new())


func open_sheet() -> void:
	if shell.panel_of("SheetPanel") == null:
		shell.open_panel(SheetPanel.new())


## The bestiary (B, or BESTIARY under SHEET).
func open_bestiary() -> void:
	if shell.panel_of("BestiaryPanel") == null:
		shell.open_panel(BestiaryPanel.new())


func open_bag() -> void:
	if shell.panel_of("BagPanel") == null:
		shell.open_panel(BagPanel.new())


## Opens a station's panel (after reading the hero's things fresh), or walks through a door.
func open_station(sid: String) -> void:
	if shell.top() != self:
		return
	var st: Dictionary = TownMap.station(sid, stations)
	if st.is_empty():
		return
	if st.has("go") and not (st["go"] as Array).is_empty():
		var go: Array = st["go"]
		await shell.go_place(int(go[0]), int(go[1]))
		return
	await shell.refresh_all()
	var p: UiScreen = null
	if st.has("open"):
		match String(st["open"]):
			"StallsPanel":
				p = StallsPanel.new()
			"YardPanel":
				p = YardPanel.new()
			"DuelPanel":
				p = DuelPanel.new()
			"GuildPanel":
				p = GuildPanel.new()
			"TrainerPanel":
				p = TrainerPanel.new()
			"TavernPanel":
				var tp := TavernPanel.new()
				tp.page = int(st.get("page", 0))
				p = tp
			"HousePanel":
				var hp := HousePanel.new()
				hp.section = int(st.get("page", 0))
				p = hp
			"StreetPanel":
				var sp := StreetPanel.new()
				if st.has("plot"):
					sp.selected = int(st["plot"])
				p = sp
	else:
		match sid:
			"bank":
				p = BankPanel.new()
			"smith":
				p = SmithPanel.new()
			"merchants":
				p = MerchantPanel.new()
			"jeweller":
				p = JewellerPanel.new()
			"trainer":
				p = TrainerPanel.new()
			"gate":
				p = GatePanel.new()
			"market":
				p = MarketPanel.new()
			"post":
				p = PostPanel.new()
			"trade":
				p = TradePanel.new()
			"board":
				p = BoardPanel.new()
			"trial":
				p = TrialPanel.new()
			"jetty":
				p = FishPanel.new()
			"hearth":
				p = CookPanel.new()
			"forge":
				p = ForgePanel.new()
			"altar":
				p = BindPanel.new()
			"stable":
				var sp2 := StablePanel.new()
				sp2.at_station = true
				p = sp2
	if p != null and shell.top() == self:
		shell.open_panel(p)


func _open_home(cls_name: String, cls: GDScript) -> void:
	if shell.panel_of(cls_name) == null:
		shell.open_panel(cls.new())


## The place's own buttons under the hero's box: the places list, sitting at a fire, and by place the house or
## the street.
func _place_hud() -> void:
	var kind: int = int(shell.place[0])
	var pname: String = HomeMap.place_name(kind, int(shell.place[1]))
	# A plate under the place's name, so a fire or a roof behind it never drowns it.
	var pw: float = UiKit.text_width(pname, 16) + 28.0
	UiKit.frame(self, Rect2(UiKit.W / 2.0 - pw / 2.0, 6, pw, 26), Color(UiKit.GOLD_DIM, 0.6), Color(0.05, 0.042, 0.05, 0.8))
	UiKit.text(self, Vector2(UiKit.W / 2.0, 12), pname, 16, UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	button("places", Rect2(10, 84, 86, 26), "PLACES", true, false, 12, UiArt.glyph("places"))
	var fires: Array[Vector2] = HomeMap.fires_here(shell.place, shell.house.get("items", []))
	var at_fire: bool = false
	var at_bed: bool = false
	if members.has(me):
		for f in fires:
			if shown(me).distance_to(f) <= HomeMap.FIRE_REACH:
				at_fire = true
		for b in HomeMap.beds_here(shell.place, shell.house.get("items", [])):
			if shown(me).distance_to(b) <= HomeMap.BED_REACH:
				at_bed = true
	var sitting: bool = bool(shell.rest.get("sitting", false))
	var lie: String = "WAKE" if bool(shell.rest.get("bed", false)) else "STAND"
	button("sit", Rect2(102, 84, 70, 26), lie if sitting else ("SLEEP" if at_bed else "SIT"), at_fire or at_bed or sitting, sitting, 12, UiArt.glyph("sit"))
	if kind == HomeMap.HOUSE:
		button("house", Rect2(178, 84, 86, 26), "HOUSE", true, false, 12, UiArt.glyph("house"))
		button("stairs", Rect2(270, 84, 112, 26), "UPSTAIRS" if floor_no == 0 else "DOWNSTAIRS", true, false, 12, UiArt.glyph("stairs"))
		if bool(shell.house.get("mine", false)):
			button("build", Rect2(388, 84, 86, 26), "BUILD", true, build, 12, UiArt.glyph("house"))
	elif kind == HomeMap.STREET:
		button("street", Rect2(178, 84, 86, 26), "STREET", true, false, 12, UiArt.glyph("street"))
	elif kind == HomeMap.PLAZA:
		button("life", Rect2(178, 84, 120, 26), "HEARTHCRAFT", true, false, 12, UiArt.glyph("skills"))
	if bool(shell.rest.get("sitting", false)) or int(shell.rest.get("rested_ms", 0)) > 0:
		var ms: int = int(shell.rest.get("rested_ms", 0))
		var doing: String = "ASLEEP" if bool(shell.rest.get("bed", false)) else "SITTING"
		var txt: String = ("%s %ds  " % [doing, int(shell.rest.get("secs", 0))] if sitting else "") + ("RESTED +%d%%  %d:%02d" % [int(shell.rest.get("pct", 0)), ms / 60000, (ms / 1000) % 60] if ms > 0 else "")
		UiKit.text(self, Vector2(10, 114), txt, 12, UiKit.GOOD)


## Sits at a fire or stands up; the reply says how long and how rested she is.
func sit_or_stand() -> void:
	var sub: int = HomeWire.Q_STAND if bool(shell.rest.get("sitting", false)) else HomeWire.Q_SIT
	var r: Dictionary = await shell.act(HomeWire.hero_only(sub, shell.hero_id()))
	if int(r["t"]) == HomeWire.R_HOME and int(r.get("k", -1)) == HomeWire.K_REST:
		shell.rest = r
		_rest_poll = 0.0


## While she sits the gateway counts the minutes; ask now and then so the screen shows the rest she has earned.
func _poll_rest(delta: float) -> void:
	if not bool(shell.rest.get("sitting", false)):
		return
	_rest_poll += delta
	if _rest_poll < 5.0:
		return
	_rest_poll = 0.0
	var r: Dictionary = await shell.link.call_req(HomeWire.hero_only(HomeWire.Q_STATUS, shell.hero_id()))
	if int(r["t"]) == HomeWire.R_HOME and int(r.get("k", -1)) == HomeWire.K_REST:
		shell.rest = r


## The ride button in town: her mount comes (she stands still a moment) or she gets down. Refused without a mount.
func ride() -> void:
	var r: Dictionary = await shell.link.call_req(StableWire.ride(shell.hero_id()))
	if int(r["t"]) == GwWire.R_ERR:
		say(Shell.error_text(r), true)


func send_chat(text: String) -> void:
	var t: String = text.strip_edges()
	if t.is_empty():
		return
	var r: Dictionary = await shell.link.call_req(GwWire.chat(t.left(CHAT_MAX)))
	if int(r["t"]) == GwWire.R_ERR:
		say("SLOW DOWN" if int(r["code"]) == GwWire.E_SLOW_DOWN else Shell.error_text(r), true)


func on_key(e: InputEventKey) -> bool:
	if typing:
		if e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER:
			var t: String = chat_text
			chat_text = ""
			typing = false
			send_chat(t)
		elif e.keycode == KEY_ESCAPE:
			chat_text = ""
			typing = false
		elif e.keycode == KEY_BACKSPACE:
			chat_text = chat_text.left(maxi(0, chat_text.length() - 1))
		elif e.unicode >= 32 and e.unicode != 127 and chat_text.length() < CHAT_MAX:
			chat_text += char(e.unicode)
		return true
	if e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER:
		typing = true
		return true
	if build and e.keycode == KEY_R:
		HomeBuild.press(self, "b:turn")
		return true
	if build and e.keycode == KEY_ESCAPE:
		HomeBuild.leave(self)
		return true
	if e.keycode == KEY_ESCAPE:
		shell.open_panel(SettingsPanel.new())
		return true
	if ShellSettings.matches("interact", e):
		if not _prompt.is_empty():
			open_station(String(_prompt["id"]))
		return true
	if ShellSettings.matches("sheet", e):
		open_sheet()
		return true
	if ShellSettings.matches("bag", e):
		open_bag()
		return true
	if ShellSettings.matches("ride", e):
		ride()
		return true
	if e.keycode == KEY_B:
		open_bestiary()
		return true
	# The debug menu (job D1): test builds only; the server refuses every cheat on a release realm anyway.
	if e.keycode == KEY_F10 and OS.is_debug_build():
		if shell.panel_of("DebugPanel") == null:
			shell.open_panel(DebugPanel.new())
		return true
	return false
