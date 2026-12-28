class_name VillageView
extends Node2D
## Draws the first town's village under TownScreen: the baked ground with its running river, every building and
## tree in order of depth with the heroes and townsfolk among them, the night laid over it all, and on top the
## things that give light of their own: flames' halos, embers, fireflies, moths at the lamps.
##
## Four sheets, back to front (each its own canvas item so each can have its own material):
##   ground  village_ground.gdshader      scene  plain: pictures, flames, heroes, creatures, smoke
##   night   village_night.gdshader (the picture so far times the light on it)      glow  added light
## TownScreen draws names and the HUD over them. The data is Village's (tools/town/bake.py made it).

const Z: float = TownScreen.ZOOM
const K: float = TownScreen.PIC_K
const DIR: String = "res://town/"
## Frames a second of the flames' strips.
const FIRE_FPS: float = 13.0
const HALL_EMBERS: int = 30
const SKY_EMBERS: int = 18
const CAMP_EMBERS: int = 9

var town: TownScreen = null
var life := VillageLife.new()
var fire_k: float = 1.0
## Every picture drawn this frame (the shell test reads it).
var drawn: int = 0

var _d: Dictionary = {}
var _ground: PaintLayer = null
var _scene: PaintLayer = null
var _night: PaintLayer = null
var _glow: PaintLayer = null
## The baked light as a picture the CPU can read (light_at); null where the renderer gives none.
var _light: Image = null
var _fire_tex: Texture2D = null
var _puff_tex: Texture2D = null
var _glow_tex: Texture2D = null
## Standing things, north first: {id, at, flip, tex, rect (world px)}.
var _things: Array[Dictionary] = []
## A station's picture by its id: the rectangle it covers, in world px.
var _station_rect: Dictionary = {}
var _fires: Array = []
var _glows: Array = []
var _smokes: Array = []
var _flies: Array = []
var _hall_fire: Vector2 = Vector2(-1, -1)
var _camp_fire: Vector2 = Vector2(-1, -1)
var _louvre: Vector2 = Vector2(-1, -1)


func setup(t: TownScreen) -> void:
	FieldSky.from_args()
	town = t
	_d = Village.data()
	show_behind_parent = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_fire_tex = load(DIR + "village_fire.png")
	_puff_tex = load(DIR + "village_puff.png")
	_glow_tex = load(DIR + "village_glow.png")
	# The plaza is the village's maps; a room (Village.use) has its own ground, light and mask beside them.
	var map: String = Village.current()
	var r: Rect2 = Village.rect()
	var gm := ShaderMaterial.new()
	gm.shader = load(DIR + "village_ground.gdshader")
	gm.set_shader_parameter("ground", load(DIR + map + "_ground.png"))
	gm.set_shader_parameter("mask", load(DIR + map + "_mask.png"))
	var nm := ShaderMaterial.new()
	nm.shader = load(DIR + "village_night.gdshader")
	if _d.get("tint", null) is Array:
		# indoors the dark is the room's own (warm, low), not the moon's
		var tc: Array = _d["tint"]
		nm.set_shader_parameter("moon", Vector3(float(tc[0]), float(tc[1]), float(tc[2])))
	var light_tex: Texture2D = load(DIR + map + "_light.png")
	nm.set_shader_parameter("light", light_tex)
	_light = light_tex.get_image()
	if _light != null and _light.is_compressed():
		_light.decompress()
	for m: ShaderMaterial in [gm, nm]:
		m.set_shader_parameter("origin", r.position)
		m.set_shader_parameter("size", r.size)
		m.set_shader_parameter("inv_zoom", 1.0 / Z)
	nm.set_shader_parameter("canvas", Vector2(UiKit.W, UiKit.H))
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_ground = _sheet(_paint_full, gm)
	_scene = _sheet(_paint_scene, null)
	_night = _sheet(_paint_full, nm)
	_glow = _sheet(_paint_glow, add)
	for row in _d.get("things", []):
		var id: String = String(row[0])
		var pic: Array = _d["pics"][id]
		var at := Vector2(float(row[1]), float(row[2]))
		var flip: bool = int(row[3]) == 1
		var ox: float = float(pic[2]) if not flip else float(pic[0]) - float(pic[2])
		var rect := Rect2(at - Vector2(ox, float(pic[3])) * K, Vector2(float(pic[0]), float(pic[1])) * K)
		var station: String = String(row[4]) if row.size() > 4 else id
		_things.append({"id": id, "at": at, "flip": flip, "tex": UiArt.texture("village_" + id), "rect": rect, "station": station})
		if not _station_rect.has(station):
			_station_rect[station] = rect
	_fires = _d.get("fires", [])
	_glows = _d.get("glows", [])
	_smokes = _d.get("smokes", [])
	for f in _fires:
		if String(f[3]) == "big":
			_hall_fire = Vector2(float(f[0]), float(f[1]))
		elif String(f[3]) == "mid":
			_camp_fire = Vector2(float(f[0]), float(f[1]))
	for s in _smokes:
		if bool(s[3]):
			_louvre = Vector2(float(s[0]), float(s[1]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for row in _d.get("fireflies", []):
		for i in int(row[4]):
			_flies.append([Vector2(rng.randf_range(float(row[0]), float(row[2])), rng.randf_range(float(row[1]), float(row[3]))), rng.randf() * TAU, rng.randf_range(0.6, 1.4)])
	life.setup(_d)


func _sheet(painter: Callable, mat: Material) -> PaintLayer:
	var l := PaintLayer.new()
	l.painter = painter
	l.material = mat
	add_child(l)
	return l


## The rectangle a station's picture covers on the screen (canvas px), or an empty one when it has none.
func station_screen_rect(id: String) -> Rect2:
	if not _station_rect.has(id):
		return Rect2()
	var r: Rect2 = _station_rect[id]
	return Rect2(town.w2s(r.position), r.size * Z)


## How strongly the fires, the lamps and the lit windows light the still scene at a world point, 0 to 1 (0 outside
## the village). What is written over the scene asks: a name stands on a darker plate where the light behind it
## would drown it.
func light_at(world: Vector2) -> float:
	if _light == null or _light.is_empty():
		return 0.0
	var r: Rect2 = Village.rect()
	var x: int = int((world.x - r.position.x) / r.size.x * _light.get_width())
	var y: int = int((world.y - r.position.y) / r.size.y * _light.get_height())
	if x < 0 or y < 0 or x >= _light.get_width() or y >= _light.get_height():
		return 0.0
	var c: Color = _light.get_pixel(x, y)
	return maxf(c.r, maxf(c.g, c.b))


func _process(delta: float) -> void:
	if town == null:
		return
	var t: float = town._clock
	fire_k = 0.86 + 0.07 * sin(t * 9.7) + 0.05 * sin(t * 23.1 + 1.3) + 0.04 * sin(t * 4.3 + 0.6)
	var view_pos: Vector2 = town.cam - Vector2(UiKit.W, UiKit.H) / (2.0 * Z)
	var gm: ShaderMaterial = _ground.material
	gm.set_shader_parameter("view_pos", view_pos)
	gm.set_shader_parameter("t", t)
	var nm: ShaderMaterial = _night.material
	nm.set_shader_parameter("view_pos", view_pos)
	nm.set_shader_parameter("fire_k", fire_k)
	nm.set_shader_parameter("lamp_k", 0.96 + 0.04 * sin(t * 6.1))
	# The shared clock (FieldSky): the town's night is the field's night; by day the glow (halos, fireflies, moths)
	# fades to a trace.
	var u: float = FieldSky.day_at(FieldSky.now_s())
	var dk: float = FieldSky.dark(u)
	nm.set_shader_parameter("daylight", 1.0 - dk)
	nm.set_shader_parameter("warm", FieldSky.warm(u))
	var wc: Color = FieldSky.warm_col(u)
	nm.set_shader_parameter("warm_col", Vector3(wc.r, wc.g, wc.b))
	_glow.modulate.a = 0.25 + 0.75 * dk
	nm.set_shader_parameter("me", town.shown(town.me) if town.members.has(town.me) else Vector2(-9999, -9999))
	var walkers: Array[Vector2] = []
	for id in town.members.keys():
		walkers.append(town.shown(id))
	for i in TownFolk.count():
		walkers.append(TownFolk.pose(i, t)[0])
	life.step(delta, walkers)


func _paint_full(c: CanvasItem) -> void:
	c.draw_rect(Rect2(0, 0, UiKit.W, UiKit.H), Color.WHITE)


## The world px the screen shows, a little wider (what stands just outside still reaches in).
func _view(grow: float) -> Rect2:
	return Rect2(town.cam - Vector2(UiKit.W, UiKit.H) / (2.0 * Z), Vector2(UiKit.W, UiKit.H) / Z).grow(grow)


## A village picture standing on `at` (world px), by its id.
func _pic(c: CanvasItem, id: String, at: Vector2, flip: bool, tint: Color = Color.WHITE) -> void:
	var pic: Array = _d["pics"].get(id, [])
	if pic.is_empty():
		return
	var ox: float = float(pic[2]) if not flip else float(pic[0]) - float(pic[2])
	var p: Vector2 = town.w2s(at - Vector2(ox, float(pic[3])) * K).round()
	var sz: Vector2 = Vector2(float(pic[0]), float(pic[1])) * K * Z
	# A negative width mirrors the picture where it stands.
	c.draw_texture_rect(UiArt.texture("village_" + id), Rect2(p, Vector2(-sz.x if flip else sz.x, sz.y)), false, tint)


func _paint_scene(c: CanvasItem) -> void:
	var t: float = town._clock
	var view: Rect2 = _view(8.0)
	_water_life(c, t, view)
	# A house's rugs lie under everything; its standing pieces are drawn by depth with the heroes.
	HomeDraw.flat_things(town, c)
	# Everything that stands, by the y of its foot: who is further north is drawn first.
	var items: Array = []
	for i in _things.size():
		var th: Dictionary = _things[i]
		if view.intersects(th["rect"]):
			items.append([(th["at"] as Vector2).y, 0, i])
	for i in _fires.size():
		var f: Array = _fires[i]
		if view.grow(40.0).has_point(Vector2(float(f[0]), float(f[1]))):
			items.append([float(f[2]), 1, i])
	for id in town.members.keys():
		items.append([town.shown(id).y, 2, id])
	for i in TownFolk.count():
		var fp: Array = TownFolk.pose(i, t)
		items.append([(fp[0] as Vector2).y, 3, [i, fp]])
	for w in life.walkers:
		if view.has_point(w["at"]):
			items.append([(w["at"] as Vector2).y, 4, w])
	if view.has_point(life.cat):
		items.append([life.cat.y, 5, null])
	for th in HomeDraw.depth_things(town):
		items.append([float(th[0]), 7, th[1]])
	for fl in life.flocks:
		if int(fl["state"]) == 0 and view.has_point(fl["home"]):
			items.append([(fl["home"] as Vector2).y, 6, fl])
	items.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	drawn = 0
	var hover: String = town.hover_id.trim_prefix("st:")
	var near: String = String(town._prompt.get("id", ""))
	var gate_lit: bool = town.gate_lit()
	for it in items:
		match int(it[1]):
			0:
				var th: Dictionary = _things[int(it[2])]
				var id: String = String(th["id"])
				var sid: String = String(th["station"])
				var lit: bool = (sid == hover or sid == near) and _station_rect.has(sid) and town.is_station(sid)
				var r: Rect2 = th["rect"]
				var p: Vector2 = town.w2s(r.position).round()
				var sz: Vector2 = r.size * Z
				var tint: Color = Color(1.3, 1.25, 1.15) if lit else Color.WHITE
				if id == "gate" and gate_lit:
					tint = Color.WHITE.lerp(Color(1.5, 1.38, 1.12), 0.5 + 0.5 * sin(t * 4.0))
				c.draw_texture_rect(th["tex"], Rect2(p, Vector2(-sz.x if bool(th["flip"]) else sz.x, sz.y)), false, tint)
				drawn += 1
			1:
				_flame(c, _fires[int(it[2])], t)
			2:
				town._hero(int(it[2]), c)
			3:
				town._folk(int(it[2][0]), it[2][1], c)
			4:
				_walker(c, it[2], t)
			5:
				_pic(c, "cat", life.cat, false)
			6:
				_flock(c, it[2], t, false)
			7:
				HomeDraw.thing_picture(town, it[2], c)
	for fl in life.flocks:
		if int(fl["state"]) in [1, 3]:
			_flock(c, fl, t, true)
	_smoke(c, t, view)


func _flame(c: CanvasItem, f: Array, t: float) -> void:
	var lay: Array = _d["flames"][String(f[3])]
	var n: int = int(lay[3])
	var fw: float = float(lay[1])
	var fh: float = float(lay[2])
	var at := Vector2(float(f[0]), float(f[1]))
	var frame: int = int(t * FIRE_FPS + at.x * 0.37) % n
	var sz: Vector2 = Vector2(fw, fh) * K * Z
	var p: Vector2 = town.w2s(at).round()
	c.draw_texture_rect_region(_fire_tex, Rect2(p - Vector2(sz.x / 2.0, sz.y - 2.0), sz), Rect2(frame * fw, float(lay[0]), fw, fh))


func _walker(c: CanvasItem, w: Dictionary, t: float) -> void:
	var step: bool = int((t + float(w["phase"])) * 5.0) % 2 == 0
	var id: String
	if w["kind"] == "sheep":
		id = ("sheep_a" if step else "sheep_b") if bool(w["moving"]) else ("sheep_g" if bool(w["graze"]) else "sheep_a")
	else:
		id = ("hen_a" if step else "hen_b") if bool(w["moving"]) else ("hen_p" if bool(w["graze"]) and int((t + float(w["phase"])) * 2.5) % 2 == 0 else "hen_a")
	var p: Vector2 = town.w2s(w["at"])
	c.draw_rect(Rect2(p + Vector2(-9 if w["kind"] == "sheep" else -4, -2), Vector2(18 if w["kind"] == "sheep" else 8, 4)), Color(0, 0, 0, 0.3))
	_pic(c, id, w["at"], bool(w["flip"]))


## Small birds: a few px each, drawn by hand. On the ground they hop; on the wing their wings beat.
func _flock(c: CanvasItem, fl: Dictionary, t: float, flying: bool) -> void:
	for b in fl["birds"]:
		var pose: Array = life.bird_pose(fl, b)
		if bool(pose[1]) != flying:
			continue
		var p: Vector2 = town.w2s(pose[0]).round()
		var s: float = -1.0 if bool(pose[2]) else 1.0
		var body := Color(0.3, 0.24, 0.2)
		if flying:
			var up: bool = int(t * 11.0 + float(b["hop"]) * 7.0) % 2 == 0
			c.draw_rect(Rect2(p + Vector2(-2, -1), Vector2(4, 2)), body)
			c.draw_rect(Rect2(p + Vector2(-4, -4 if up else 1), Vector2(3, 2)), body)
			c.draw_rect(Rect2(p + Vector2(1, -4 if up else 1), Vector2(3, 2)), body)
		else:
			var hop: float = -2.0 if float(b["hop"]) < 0.12 else 0.0
			c.draw_rect(Rect2(p + Vector2(-2, -3 + hop), Vector2(4, 3)), body)
			c.draw_rect(Rect2(p + Vector2(1.0 * s if s > 0.0 else -3.0, -5 + hop), Vector2(2, 2)), body)
			c.draw_rect(Rect2(p + Vector2(-2, -1 + hop), Vector2(4, 1)), Color(0.5, 0.42, 0.34))
			c.draw_rect(Rect2(p + Vector2(3.0 if s > 0.0 else -4.0, -4 + hop), Vector2(1, 1)), Color(0.8, 0.6, 0.2))


## What lives on and in the water, under everything that stands: fish as shadows, the rings they leave, ducks.
func _water_life(c: CanvasItem, t: float, view: Rect2) -> void:
	for f in life.fish:
		var at: Vector2 = life.fish_at(f)
		if not view.has_point(at) or life.under_deck(at):
			continue
		var p: Vector2 = town.w2s(at).round()
		var s: float = 1.0 if float(f["v"]) > 0.0 else -1.0
		var wag: float = roundf(sin(t * 7.0 + float(f["phase"])))
		var dark := Color(0.04, 0.08, 0.12, 0.5)
		c.draw_rect(Rect2(p + Vector2(-4, -1), Vector2(8, 2)), dark)
		c.draw_rect(Rect2(p + Vector2(-2, -2), Vector2(5, 4)), dark)
		c.draw_rect(Rect2(p + Vector2(-6.0 * s - (1.0 if s > 0.0 else 0.0), -2 + wag), Vector2(2, 3)), dark)
		c.draw_rect(Rect2(p + Vector2(-1, -1), Vector2(3, 1)), Color(0.36, 0.5, 0.56, 0.4))
		if float(f["ring"]) >= 0.0:
			var k: float = float(f["ring"]) / 1.6
			c.draw_set_transform(p, 0.0, Vector2(1.0, 0.45))
			c.draw_arc(Vector2.ZERO, 3.0 + 16.0 * k, 0.0, TAU, 20, Color(0.7, 0.82, 0.9, 0.5 * (1.0 - k)), 1.0)
			c.draw_arc(Vector2.ZERO, 1.0 + 9.0 * k, 0.0, TAU, 16, Color(0.7, 0.82, 0.9, 0.35 * (1.0 - k)), 1.0)
			c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for dk in life.ducks:
		var at2: Vector2 = dk["at"]
		if not view.has_point(at2):
			continue
		var bob: float = roundf(sin(t * 1.3 + float(dk["phase"])))
		var p2: Vector2 = town.w2s(at2).round()
		c.draw_set_transform(p2 + Vector2(0, 2), 0.0, Vector2(1.0, 0.4))
		c.draw_arc(Vector2.ZERO, 9.0 + 2.0 * sin(t * 2.0 + float(dk["phase"])), 0.0, TAU, 16, Color(0.6, 0.74, 0.82, 0.3), 1.0)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_pic(c, "duck", at2 + Vector2(0, bob * 0.5), float(dk["v"]) < 0.0)


## Smoke from every stack and the hall's louvre: puffs that climb, widen and thin; the wind takes them east.
func _smoke(c: CanvasItem, t: float, view: Rect2) -> void:
	const LIFE: float = 7.0
	for i in _smokes.size():
		var s: Array = _smokes[i]
		var at := Vector2(float(s[0]), float(s[1]))
		if not view.grow(60.0).has_point(at):
			continue
		var big: bool = bool(s[3])
		var n: int = 7 if big else 4
		for k in n:
			var age: float = fmod(t + float(k) * LIFE / float(n) + float(i) * 1.7, LIFE)
			var a: float = age / LIFE
			var p: Vector2 = town.w2s(at + Vector2(a * a * 26.0 + sin(age * 1.1 + float(k)) * 2.5, -age * (9.0 if big else 7.0)))
			var sc: float = (0.7 + a * 1.5) * (1.5 if big else 0.9)
			var sz: Vector2 = Vector2(24, 24) * K * Z * sc
			c.draw_texture_rect_region(_puff_tex, Rect2((p - sz / 2.0).round(), sz), Rect2(((k + i) % 4) * 24, 0, 24, 24), Color(1, 1, 1, (1.0 - a) * (0.55 if big else 0.4) * minf(age * 2.0, 1.0)))


func _spot(c: CanvasItem, at: Vector2, r: float, col: Color) -> void:
	var p: Vector2 = town.w2s(at)
	c.draw_texture_rect(_glow_tex, Rect2(p - Vector2(r, r) * Z, Vector2(r, r) * 2.0 * Z), false, col)


## Embers: `n` sparks that leave `from` and climb `rise` px over `life_s` seconds, leaning with the wind. No state:
## each is where the clock says it is.
func _embers(c: CanvasItem, t: float, from: Vector2, n: int, life_s: float, rise: float, spread: float, wind: float, seed: float) -> void:
	for k in n:
		var h: float = fmod(float(k) * 0.6180339 + seed, 1.0)
		var h2: float = fmod(float(k) * 0.3819660 + seed * 1.7, 1.0)
		var age: float = fmod(t * (0.8 + 0.4 * h2) + h * life_s, life_s)
		var a: float = age / life_s
		var x: float = (h - 0.5) * spread + sin(age * (2.0 + h2 * 2.0) + h * 20.0) * (3.0 + 6.0 * a) + wind * a * a
		var p: Vector2 = town.w2s(from + Vector2(x, -rise * a * (0.7 + 0.6 * h2))).round()
		var col: Color = Color(1.0, 0.9, 0.55).lerp(Color(1.0, 0.35, 0.1), a)
		col.a = (1.0 - a) * (1.0 - a) * (0.5 + 0.5 * sin(age * 9.0 + h * 30.0)) * 0.95
		var big: bool = h2 > 0.7 and a < 0.5
		c.draw_rect(Rect2(p, Vector2(2, 2) if big else Vector2(1, 1) * (2.0 if a < 0.25 else 1.0)), col)


## Light that is added: halos round every flame, lamp and lit window, the sparks of the fires, fireflies and moths.
func _paint_glow(c: CanvasItem) -> void:
	var t: float = town._clock
	var view: Rect2 = _view(60.0)
	for g in _glows:
		var at := Vector2(float(g[0]), float(g[1]))
		if not view.has_point(at):
			continue
		match String(g[3]):
			"fire":
				_spot(c, at, float(g[2]) * (0.94 + 0.08 * fire_k), Color(1.0, 0.5, 0.16, 0.26 * fire_k))
			"lamp":
				_spot(c, at, float(g[2]), Color(1.0, 0.72, 0.36, 0.3))
				# a moth or two that cannot leave the light
				for k in 2:
					var a: float = t * (1.7 + 0.6 * float(k)) + at.x * 0.13 + float(k) * 2.4
					var mp: Vector2 = town.w2s(at + Vector2(cos(a) * (5.0 + 2.0 * sin(a * 0.37)), sin(a * 1.3) * 4.0 - 1.0)).round()
					c.draw_rect(Rect2(mp, Vector2(1, 1)), Color(1.0, 0.92, 0.7, 0.8))
			"window":
				_spot(c, at, float(g[2]), Color(1.0, 0.68, 0.32, 0.16))
	if _hall_fire.x >= 0.0 and view.has_point(_hall_fire):
		# the hall's hearth: a wide warm breath over the green, its sparks under the roof, and more from the louvre
		_spot(c, _hall_fire + Vector2(0, 14), 150.0, Color(1.0, 0.46, 0.14, 0.1 * fire_k))
		_embers(c, t, _hall_fire + Vector2(0, -8), HALL_EMBERS, 2.4, 44.0, 26.0, 2.0, 0.13)
		if _louvre.x >= 0.0:
			_spot(c, _louvre, 20.0, Color(1.0, 0.42, 0.12, 0.2 * fire_k))
			_embers(c, t, _louvre + Vector2(0, -2), SKY_EMBERS, 5.5, 120.0, 10.0, 46.0, 0.57)
	HomeDraw.thing_glows(town, c, _glow_tex, fire_k)
	if town.gate_lit() and not TownMap.station("gate", town.stations).is_empty():
		# the lit way out: warm light breathing in the gatehouse's passage
		var gate: Vector2 = TownMap.station("gate", town.stations)["at"]
		_spot(c, gate + Vector2(0, -24), 46.0, Color(1.0, 0.74, 0.3, 0.16 + 0.2 * (0.5 + 0.5 * sin(t * 4.0))))
	if _camp_fire.x >= 0.0 and view.has_point(_camp_fire):
		_embers(c, t, _camp_fire + Vector2(0, -6), CAMP_EMBERS, 2.6, 40.0, 10.0, 8.0, 0.31)
	for f in _flies:
		var home: Vector2 = f[0]
		if not view.has_point(home):
			continue
		var ph: float = float(f[1])
		var sp: float = float(f[2])
		var at2: Vector2 = home + Vector2(sin(t * 0.31 * sp + ph) * 15.0 + sin(t * 0.83 + ph * 2.0) * 4.0, cos(t * 0.23 * sp + ph * 1.3) * 8.0 - 10.0)
		var on: float = maxf(0.0, sin(t * 1.3 * sp + ph * 3.0))
		on *= on
		if on < 0.05:
			continue
		_spot(c, at2, 4.0, Color(0.7, 1.0, 0.3, 0.45 * on))
		c.draw_rect(Rect2(town.w2s(at2).round(), Vector2(1, 1)), Color(0.85, 1.0, 0.5, on))
