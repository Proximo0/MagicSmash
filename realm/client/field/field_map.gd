class_name FieldMap
extends Control
## The field map (M, rebindable), drawn over the field in the 480 x 270 canvas while it is open: the terrain
## (`RealmLink.terrain_map`, a cell a pixel), the heart's two rings, the gate, the seven waystones (the one she banked
## at bright), the six altars, the shrines, the cursed chests (violet shut, red waking, grey spent), the rite (a pulsing red ring), standing camps (orange tents), ready gathering nodes (small squares), the named rares
## up now, her own gravestone with the time it has left (FieldGrave) and where she stands. The field goes on under
## it: it is a glance, not a pause.

const W: float = 480.0
const H: float = 270.0
const SIDE: float = 236.0
const FIELD_PX: float = 16384.0
const HEART_RINGS: Array[float] = [2500.0, 6000.0]
const PANEL: Color = Color(0.03, 0.025, 0.04, 0.9)
const EDGE: Color = Color(0.55, 0.45, 0.3, 0.9)
const TEXT: Color = Color(0.92, 0.92, 0.85)
const DIM: Color = Color(0.6, 0.6, 0.62)
const WAY_COL: Color = Color(0.45, 0.8, 1.0)
const ALTAR_COL: Color = Color(0.9, 0.55, 0.25)
const SHRINE_COL: Color = Color(0.95, 0.85, 0.5)
const RITE_COL: Color = Color(0.95, 0.15, 0.2)
const CAMP_COL: Color = Color(1.0, 0.55, 0.18)
## Ready gathering nodes: ember vein, seam, nightshade, fishing spot, cairn.
const NODE_COLS: Array[Color] = [Color(1.0, 0.42, 0.12), Color(0.78, 0.7, 0.55), Color(0.62, 0.32, 0.85), Color(0.55, 0.85, 0.95), Color(0.8, 0.78, 0.9)]
const CHEST_COLS: Array[Color] = [Color(0.75, 0.3, 0.95), Color(0.95, 0.2, 0.25), Color(0.45, 0.42, 0.48)]
const HERO_COL: Color = Color(1.0, 0.92, 0.35)
const RARE_COL: Color = Color(1.0, 0.45, 0.15)
## A row of the key, in canvas px.
const KEY_PITCH: float = 14.0
## Her stone's countdown stands this far from its mark's middle (canvas px).
const CLOCK_GAP: float = 6.0

## How many times the whole field's size the map draws at (the wheel, + and -), a held key's slide (canvas px a
## frame) and how big the marks grow zoomed in.
const ZOOMS: Array[float] = [1.0, 2.0, 4.0, 8.0]
const KEY_PAN_PX: float = 3.0
## The brooks on the map: cells a side (each FIELD_PX / BROOK_GRID px, two texels), and the walls' colour, left as is.
const BROOK_GRID: int = 256
const WALL_RGB := Vector3i(26, 24, 30)

var world: Dictionary = {}
## Her hero id (her story encounter is marked).
var hero_id: int = -1
var hero_at: Vector2 = Vector2.ZERO
var banked_at: int = -1
## Her own gravestone (`FieldGrave.mine`; {} when none stands).
var grave: Dictionary = {}
## The zoom (one of ZOOMS) and the field point in the middle of the map. Zoomed in, the map follows her until it is
## dragged; `reset_view` (a right click, or opening it) goes back to the whole field.
var zoom: float = 1.0
var centre: Vector2 = Vector2(FIELD_PX, FIELD_PX) / 2.0
var follows: bool = true
var _tex: ImageTexture = null
var _hash: int = 0
## The brooks' bake (round 6): the worker task (-1 none) and its [terrain hash, field, mask] once done.
var _brook_task: int = -1
var _brook_job: Array = []
## The map's own square: what is drawn in it is cut at its edge.
var _view: Control = Control.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.clip_contents = true
	_view.position = _origin()
	_view.size = Vector2(SIDE, SIDE)
	_view.draw.connect(_draw_view)
	add_child(_view)


func _process(_delta: float) -> void:
	if _brook_task >= 0 and WorkerThreadPool.is_task_completed(_brook_task):
		WorkerThreadPool.wait_for_task_completion(_brook_task)
		_brook_task = -1
		if _brook_job.size() == 3 and int(_brook_job[0]) == _hash and cells.size() == 512 * 512 * 3:
			_tex = ImageTexture.create_from_image(Image.create_from_data(512, 512, false, Image.FORMAT_RGB8, paint_brooks(cells, _brook_job[2], int(_brook_job[1]))))
	if visible:
		_view.queue_redraw()


## The whole field again, following her.
func reset_view() -> void:
	zoom = ZOOMS[0]
	follows = true
	_keep_in()


## One step closer (`dir` -1) or further out (1). With `toward` (a canvas point on the map: the pointer) the field
## point under it stays under it; without, the map closes on her.
func zoom_by(dir: int, toward: Vector2 = Vector2.INF) -> void:
	var i: int = clampi(ZOOMS.find(zoom) - dir, 0, ZOOMS.size() - 1)
	if is_equal_approx(ZOOMS[i], zoom):
		return
	var on_map: bool = toward != Vector2.INF and Rect2(_origin(), Vector2(SIDE, SIDE)).has_point(toward)
	var held: Vector2 = field_at(toward) if on_map else Vector2.ZERO
	zoom = ZOOMS[i]
	if on_map:
		follows = false
		centre += held - field_at(toward)
	if is_equal_approx(zoom, ZOOMS[0]):
		follows = true
	_keep_in()


## Slides the map by canvas px (a drag, or Shift and the move keys): it stops following her.
func pan_px(d: Vector2) -> void:
	if d == Vector2.ZERO or zoom <= ZOOMS[0]:
		return
	if follows:
		centre = hero_at
	follows = false
	centre += d / (SIDE * zoom) * FIELD_PX
	_keep_in()


## The middle stays where the map never shows past the field's edge.
func _keep_in() -> void:
	if follows:
		centre = hero_at
	var half: float = FIELD_PX / zoom / 2.0
	centre = centre.clamp(Vector2(half, half), Vector2(FIELD_PX - half, FIELD_PX - half))


## The terrain picture (null until the terrain has come), for the corner map too.
func texture() -> Texture2D:
	return _tex


## The terrain's picture as it came (512 x 512 RGB8; empty before it did): FieldLife's crows read it.
var cells: PackedByteArray = PackedByteArray()


func needs_terrain(hash: int) -> bool:
	return hash != _hash or _tex == null


## The terrain's picture, rebuilt only when the terrain's hash changes. In a field with brooks (FieldBrook) their
## lines are found on a worker thread (about half a second of noise on a slow CPU) and painted in when ready, so the
## big map and the corner map show the streams; `cells` stays the terrain as it came.
func set_terrain(rgb: PackedByteArray, hash: int, field: int = -1) -> void:
	if hash == _hash and _tex != null:
		return
	_hash = hash
	_tex = null
	cells = rgb
	if rgb.size() == 512 * 512 * 3:
		_tex = ImageTexture.create_from_image(Image.create_from_data(512, 512, false, Image.FORMAT_RGB8, rgb))
		if FieldBrook.on(field) and _brook_task < 0:
			_brook_job = []
			_brook_task = WorkerThreadPool.add_task(_bake_brooks.bind(hash, field))


func _bake_brooks(hash: int, field: int) -> void:
	_brook_job = [hash, field, brook_mask(field)]


## Brook cells of `field` on a BROOK_GRID x BROOK_GRID grid over the field (1 where a brook's middle line crosses the
## cell): the noise is read at the cells' corners and a cell is marked where it passes 0.5 between them.
static func brook_mask(field: int) -> PackedByteArray:
	var n: int = BROOK_GRID
	var out := PackedByteArray()
	out.resize(n * n)
	if not FieldBrook.on(field):
		return out
	var s: int = FieldBrook.seed_of(field)
	var step: float = FIELD_PX / float(n)
	var prev := PackedFloat32Array()
	var row := PackedFloat32Array()
	prev.resize(n + 1)
	row.resize(n + 1)
	for y in n + 1:
		for x in n + 1:
			row[x] = FieldBrook.noise(Vector2(float(x), float(y)) * step, s) - 0.5
		if y > 0:
			for x in n:
				var lo: float = minf(minf(prev[x], prev[x + 1]), minf(row[x], row[x + 1]))
				var hi: float = maxf(maxf(prev[x], prev[x + 1]), maxf(row[x], row[x + 1]))
				if lo <= 0.0 and hi >= 0.0:
					out[(y - 1) * n + x] = 1
		var t: PackedFloat32Array = prev
		prev = row
		row = t
	return out


## `rgb` (512 x 512) with the brook cells of `mask` painted in `field`'s light water, but not over walls.
static func paint_brooks(rgb: PackedByteArray, mask: PackedByteArray, field: int) -> PackedByteArray:
	var out: PackedByteArray = rgb.duplicate()
	var n: int = BROOK_GRID
	if mask.size() != n * n or rgb.size() != 512 * 512 * 3:
		return out
	var k: int = 512 / n
	var col: Color = (FieldBrook.FIELDS[clampi(field, 0, FieldBrook.FIELDS.size() - 1)][3] as Color).lerp(Color(0.35, 0.6, 0.85), 0.35)
	var c := PackedByteArray([col.r8, col.g8, col.b8])
	for i in mask.size():
		if mask[i] == 0:
			continue
		var cx: int = (i % n) * k
		var cy: int = (i / n) * k
		for dy in k:
			for dx in k:
				var o: int = ((cy + dy) * 512 + cx + dx) * 3
				if out[o] == WALL_RGB.x and out[o + 1] == WALL_RGB.y and out[o + 2] == WALL_RGB.z:
					continue
				out[o] = c[0]
				out[o + 1] = c[1]
				out[o + 2] = c[2]
	return out


## A field px point on the map.
func at(p: Vector2) -> Vector2:
	return _origin() + Vector2(SIDE, SIDE) / 2.0 + (p - centre) / FIELD_PX * SIDE * zoom


## The field px point under a canvas point of the map.
func field_at(q: Vector2) -> Vector2:
	return centre + (q - _origin() - Vector2(SIDE, SIDE) / 2.0) / (SIDE * zoom) * FIELD_PX


func _origin() -> Vector2:
	return Vector2(roundf((W - SIDE) / 2.0), roundf((H - SIDE) / 2.0))


## Words at `p`, with a pixel of shadow: on this Control, or on `on` (the map's square, inside its own drawing).
func _txt(p: Vector2, s: String, col: Color = TEXT, on: CanvasItem = null) -> void:
	var f: Font = UiKit.face("jersey10")
	var fs: int = UiKit.crisp("jersey10")
	var item: CanvasItem = on if on != null else self
	var ci: RID = item.get_canvas_item()
	var base: Vector2 = (p + Vector2(0, UiKit.cap("jersey10"))).round()
	f.draw_string(ci, base + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.85))
	f.draw_string(ci, base, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## How wide `_txt` draws `s` (canvas px).
static func _width(s: String) -> float:
	return UiKit.face("jersey10").get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.crisp("jersey10")).x


## Does her own gravestone stand in this field?
func shows_grave() -> bool:
	return not grave.is_empty() and bool(grave["here"])


## Where the countdown beside her stone's mark at `gp` is written (`w` wide): right of the mark and a little over
## it, or left of it where the square's right edge would cut the numbers, and never over the square's top or bottom.
func clock_at(gp: Vector2, w: float) -> Vector2:
	var o: Vector2 = _origin()
	var x: float = gp.x + CLOCK_GAP if gp.x + CLOCK_GAP + w <= o.x + SIDE else gp.x - CLOCK_GAP - w
	return Vector2(x, clampf(gp.y - 5.0, o.y, o.y + SIDE - KEY_PITCH))


## The map's square: the terrain and every mark, in this Control's own coordinates (the transform takes the
## square's corner off), cut at the square's edge.
func _draw_view() -> void:
	_keep_in()
	var v: Control = _view
	v.draw_set_transform(-_origin())
	if _tex != null:
		v.draw_texture_rect(_tex, Rect2(at(Vector2.ZERO), Vector2(SIDE, SIDE) * zoom), false)
	var sites: PackedFloat32Array = world.get("sites", PackedFloat32Array())
	if sites.size() >= 30:
		var heart: Vector2 = at(Vector2(sites[2], sites[3]))
		for r in HEART_RINGS:
			v.draw_arc(heart, r / FIELD_PX * SIDE * zoom, 0.0, TAU, 64, Color(0.7, 0.55, 0.9, 0.45), 1.0)
		var gate: Vector2 = at(Vector2(sites[0], sites[1]))
		v.draw_rect(Rect2(gate - Vector2(4, 2), Vector2(8, 3)), TEXT)
		for k in 7:
			var p: Vector2 = at(Vector2(sites[4 + k * 2], sites[5 + k * 2]))
			v.draw_circle(p, 3.0 if k == banked_at else 2.0, WAY_COL if k == banked_at else WAY_COL.darkened(0.25))
		for k in 6:
			var p2: Vector2 = at(Vector2(sites[18 + k * 2], sites[19 + k * 2]))
			v.draw_rect(Rect2(p2 - Vector2(2, 2), Vector2(4, 4)), ALTAR_COL)
	var quiet: PackedFloat32Array = world.get("quiet", PackedFloat32Array())
	for i in range(0, quiet.size() - 3, 4):
		if quiet[i + 3] >= 0.0:
			var q: Vector2 = at(Vector2(quiet[i], quiet[i + 1]))
			v.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -3), q + Vector2(3, 0), q + Vector2(0, 3), q + Vector2(-3, 0)]), SHRINE_COL)
	var chests: PackedFloat32Array = world.get("chests", PackedFloat32Array())
	for i in range(0, chests.size() - 3, 4):
		var c: Vector2 = at(Vector2(chests[i], chests[i + 1]))
		var col: Color = CHEST_COLS[clampi(int(chests[i + 2]), 0, 2)]
		v.draw_rect(Rect2(c - Vector2(2, 1), Vector2(5, 4)), col)
		v.draw_rect(Rect2(c - Vector2(2, 2), Vector2(5, 1)), col.lightened(0.3))
	var rares: PackedFloat32Array = world.get("rares", PackedFloat32Array())
	for k in range(0, rares.size() - 6, 7):
		var rp: Vector2 = at(Vector2(rares[k], rares[k + 1]))
		v.draw_circle(rp, 3.0, RARE_COL)
		v.draw_arc(rp, 3.5, 0.0, TAU, 12, Color(0, 0, 0, 0.8), 1.0)
	var camps: PackedFloat32Array = world.get("camps", PackedFloat32Array())
	for k in range(0, camps.size() - 7, 8):
		if int(camps[k + 2]) == 0:
			continue
		var cp: Vector2 = at(Vector2(camps[k], camps[k + 1]))
		v.draw_colored_polygon(PackedVector2Array([cp + Vector2(-4, 3), cp + Vector2(0, -4), cp + Vector2(4, 3)]), CAMP_COL)
		v.draw_polyline(PackedVector2Array([cp + Vector2(-4, 3), cp + Vector2(0, -4), cp + Vector2(4, 3), cp + Vector2(-4, 3)]), Color(0, 0, 0, 0.8), 1.0)
	var nodes: PackedFloat32Array = world.get("nodes", PackedFloat32Array())
	for k in range(0, nodes.size() - FieldNodes.STRIDE + 1, FieldNodes.STRIDE):
		if int(nodes[k + 3]) == 0:
			var np: Vector2 = at(Vector2(nodes[k], nodes[k + 1])).round()
			v.draw_rect(Rect2(np - Vector2(1, 1), Vector2(3, 3)), NODE_COLS[clampi(int(nodes[k + 2]), 0, NODE_COLS.size() - 1)])
	var lan: PackedFloat32Array = world.get("lantern", PackedFloat32Array())
	if lan.size() >= 11:
		# THE BESET LANTERN: a gold flame mark that beats while it is lit.
		var lp: Vector2 = at(Vector2(lan[0], lan[1]))
		var lb: float = 0.6 + 0.4 * sin(float(Time.get_ticks_msec()) / (120.0 if int(lan[2]) == 2 else 300.0))
		v.draw_arc(lp, 6.0, 0.0, TAU, 20, Color(FieldLantern.FLAME, lb), 2.0)
		v.draw_circle(lp, 2.0, FieldLantern.FLAME_HOT)
	# THE DESCENT's crypt stair: a cold arrow pointing down, outlined.
	var dsc: PackedFloat32Array = world.get("descent", PackedFloat32Array())
	if dsc.size() >= 3 and int(dsc[0]) == 0:
		var dp: Vector2 = at(Vector2(dsc[1], dsc[2])).round()
		var arrow := PackedVector2Array([dp + Vector2(-4, -3), dp + Vector2(4, -3), dp + Vector2(0, 4)])
		v.draw_colored_polygon(arrow, FieldDescent.COLD)
		arrow.append(arrow[0])
		v.draw_polyline(arrow, Color(0, 0, 0, 0.8), 1.0)
	var rite: PackedFloat32Array = world.get("rite", PackedFloat32Array())
	if rite.size() >= 6:
		var tp: Vector2 = at(Vector2(rite[0], rite[1]))
		var pulse: float = 0.6 + 0.4 * sin(float(Time.get_ticks_msec()) / 180.0)
		v.draw_arc(tp, 6.0, 0.0, TAU, 20, Color(RITE_COL.r, RITE_COL.g, RITE_COL.b, pulse), 2.0)
		v.draw_circle(tp, 2.0, RITE_COL)
	# Her story encounter (FieldTale): its flame.
	var tale: Dictionary = FieldTale.mine(world.get("tales", PackedFloat32Array()), hero_id)
	if not tale.is_empty():
		FieldTale.mark(v, at(tale["at"] as Vector2))
	# Her gravestone, with its countdown beside it (left of it when the square's edge would cut the numbers; none
	# beside a mark that lies outside the square, zoomed in).
	if shows_grave():
		var gp: Vector2 = at(grave["at"] as Vector2)
		var secs: float = float(grave["secs"])
		FieldGrave.mark(v, gp, secs)
		if Rect2(_origin(), Vector2(SIDE, SIDE)).has_point(gp):
			_txt(clock_at(gp, _width(FieldGrave.clock(secs))), FieldGrave.clock(secs), FieldGrave.LATE if secs < FieldGrave.LATE_S else FieldGrave.GOLD, v)
	# Where she stands, blinking.
	var me: Vector2 = at(hero_at)
	var on: bool = int(Time.get_ticks_msec() / 300) % 2 == 0
	v.draw_circle(me, 3.0, HERO_COL if on else HERO_COL.darkened(0.4))
	v.draw_arc(me, 5.0, 0.0, TAU, 16, Color(0, 0, 0, 0.8), 1.0)


func _draw() -> void:
	var o: Vector2 = _origin()
	draw_rect(Rect2(o - Vector2(6, 6), Vector2(SIDE + 12, SIDE + 12)), PANEL)
	draw_rect(Rect2(o - Vector2(6, 6), Vector2(SIDE + 12, SIDE + 12)), EDGE, false, 1.0)
	# The key: left of the map, on its own plate (the HUD shows through the open map's sides).
	var lx: float = 6.0
	var ly: float = o.y
	draw_rect(Rect2(2, o.y - 6, o.x - 12, SIDE + 12), PANEL)
	var field: int = int(world.get("field", 0))
	_txt(Vector2(lx, ly), GameNames.FIELDS[field] if field >= 0 and field < GameNames.FIELDS.size() else "THE FIELD", TEXT)
	var rows: Array = [["YOU", HERO_COL], ["WAYSTONE", WAY_COL], ["SHRINE", SHRINE_COL], ["ALTAR", ALTAR_COL],
		["CURSED CHEST", CHEST_COLS[0]], ["  WAKING", CHEST_COLS[1]], ["  SPENT", CHEST_COLS[2]], ["NAMED RARE", RARE_COL], ["RITE", RITE_COL], ["LANTERN", FieldLantern.FLAME], ["CAMP", CAMP_COL],
		["EMBER VEIN", NODE_COLS[0]], ["SEAM", NODE_COLS[1]], ["NIGHTSHADE", NODE_COLS[2]]]
	# Her stone's row sits under her own; the rows close up by a pixel, so the key is no taller with it.
	var pitch: float = KEY_PITCH
	if shows_grave():
		rows.insert(1, ["YOUR GRAVE", FieldGrave.MARK])
		pitch = floorf(KEY_PITCH * (rows.size() - 1) / rows.size())
	for j in rows.size():
		var y: float = ly + 20.0 + j * pitch
		draw_rect(Rect2(lx, y + 2, 5, 5), rows[j][1])
		_txt(Vector2(lx + 9, y), String(rows[j][0]), DIM)
	_txt(Vector2(lx, ly + 20.0 + rows.size() * pitch + 8.0), "%s  CLOSE" % ShellSettings.key_label(ShellSettings.key("map")), DIM)
	# The map's own keys: right of it.
	var rx: float = o.x + SIDE + 12.0
	draw_rect(Rect2(rx - 4, o.y - 6, W - rx + 2, 8 * 14.0 + 10), PANEL)
	var keys: Array[String] = ["ZOOM %dx" % roundi(zoom), "WHEEL  + -", "", "DRAG  SLIDE", "SHIFT+MOVE", "", "RIGHT CLICK", "WHOLE FIELD"]
	for j in keys.size():
		_txt(Vector2(rx, ly + j * 14.0), keys[j], TEXT if j == 0 else DIM)
