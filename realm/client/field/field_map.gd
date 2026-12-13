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
## Ready gathering nodes: ember vein, seam, nightshade.
const NODE_COLS: Array[Color] = [Color(1.0, 0.42, 0.12), Color(0.78, 0.7, 0.55), Color(0.62, 0.32, 0.85)]
const CHEST_COLS: Array[Color] = [Color(0.75, 0.3, 0.95), Color(0.95, 0.2, 0.25), Color(0.45, 0.42, 0.48)]
const HERO_COL: Color = Color(1.0, 0.92, 0.35)
const RARE_COL: Color = Color(1.0, 0.45, 0.15)
## A row of the key, in canvas px.
const KEY_PITCH: float = 14.0

var world: Dictionary = {}
var hero_at: Vector2 = Vector2.ZERO
var banked_at: int = -1
## Her own gravestone (`FieldGrave.mine`; {} when none stands).
var grave: Dictionary = {}
var _tex: ImageTexture = null
var _hash: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## The terrain picture (null until the terrain has come), for the corner map too.
func texture() -> Texture2D:
	return _tex


func needs_terrain(hash: int) -> bool:
	return hash != _hash or _tex == null


## The terrain's picture, rebuilt only when the terrain's hash changes.
func set_terrain(rgb: PackedByteArray, hash: int) -> void:
	if hash == _hash and _tex != null:
		return
	_hash = hash
	_tex = null
	if rgb.size() == 512 * 512 * 3:
		_tex = ImageTexture.create_from_image(Image.create_from_data(512, 512, false, Image.FORMAT_RGB8, rgb))


## A field px point on the map.
func at(p: Vector2) -> Vector2:
	return _origin() + p / FIELD_PX * SIDE


func _origin() -> Vector2:
	return Vector2(roundf((W - SIDE) / 2.0), roundf((H - SIDE) / 2.0))


func _txt(p: Vector2, s: String, col: Color = TEXT) -> void:
	var f: Font = UiKit.face("jersey10")
	var fs: int = UiKit.crisp("jersey10")
	var base: Vector2 = (p + Vector2(0, UiKit.cap("jersey10"))).round()
	f.draw_string(get_canvas_item(), base + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.85))
	f.draw_string(get_canvas_item(), base, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw() -> void:
	var o: Vector2 = _origin()
	draw_rect(Rect2(o - Vector2(6, 6), Vector2(SIDE + 12, SIDE + 12)), PANEL)
	draw_rect(Rect2(o - Vector2(6, 6), Vector2(SIDE + 12, SIDE + 12)), EDGE, false, 1.0)
	if _tex != null:
		draw_texture_rect(_tex, Rect2(o, Vector2(SIDE, SIDE)), false)
	var sites: PackedFloat32Array = world.get("sites", PackedFloat32Array())
	if sites.size() >= 30:
		var heart: Vector2 = at(Vector2(sites[2], sites[3]))
		for r in HEART_RINGS:
			draw_arc(heart, r / FIELD_PX * SIDE, 0.0, TAU, 64, Color(0.7, 0.55, 0.9, 0.45), 1.0)
		var gate: Vector2 = at(Vector2(sites[0], sites[1]))
		draw_rect(Rect2(gate - Vector2(4, 2), Vector2(8, 3)), TEXT)
		for k in 7:
			var p: Vector2 = at(Vector2(sites[4 + k * 2], sites[5 + k * 2]))
			draw_circle(p, 3.0 if k == banked_at else 2.0, WAY_COL if k == banked_at else WAY_COL.darkened(0.25))
		for k in 6:
			var p2: Vector2 = at(Vector2(sites[18 + k * 2], sites[19 + k * 2]))
			draw_rect(Rect2(p2 - Vector2(2, 2), Vector2(4, 4)), ALTAR_COL)
	var quiet: PackedFloat32Array = world.get("quiet", PackedFloat32Array())
	for i in range(0, quiet.size() - 3, 4):
		if quiet[i + 3] >= 0.0:
			var q: Vector2 = at(Vector2(quiet[i], quiet[i + 1]))
			draw_colored_polygon(PackedVector2Array([q + Vector2(0, -3), q + Vector2(3, 0), q + Vector2(0, 3), q + Vector2(-3, 0)]), SHRINE_COL)
	var chests: PackedFloat32Array = world.get("chests", PackedFloat32Array())
	for i in range(0, chests.size() - 3, 4):
		var c: Vector2 = at(Vector2(chests[i], chests[i + 1]))
		var col: Color = CHEST_COLS[clampi(int(chests[i + 2]), 0, 2)]
		draw_rect(Rect2(c - Vector2(2, 1), Vector2(5, 4)), col)
		draw_rect(Rect2(c - Vector2(2, 2), Vector2(5, 1)), col.lightened(0.3))
	var rares: PackedFloat32Array = world.get("rares", PackedFloat32Array())
	for k in range(0, rares.size() - 6, 7):
		var rp: Vector2 = at(Vector2(rares[k], rares[k + 1]))
		draw_circle(rp, 3.0, RARE_COL)
		draw_arc(rp, 3.5, 0.0, TAU, 12, Color(0, 0, 0, 0.8), 1.0)
	var camps: PackedFloat32Array = world.get("camps", PackedFloat32Array())
	for k in range(0, camps.size() - 7, 8):
		if int(camps[k + 2]) == 0:
			continue
		var cp: Vector2 = at(Vector2(camps[k], camps[k + 1]))
		draw_colored_polygon(PackedVector2Array([cp + Vector2(-4, 3), cp + Vector2(0, -4), cp + Vector2(4, 3)]), CAMP_COL)
		draw_polyline(PackedVector2Array([cp + Vector2(-4, 3), cp + Vector2(0, -4), cp + Vector2(4, 3), cp + Vector2(-4, 3)]), Color(0, 0, 0, 0.8), 1.0)
	var nodes: PackedFloat32Array = world.get("nodes", PackedFloat32Array())
	for k in range(0, nodes.size() - 5, 6):
		if int(nodes[k + 3]) == 0:
			var np: Vector2 = at(Vector2(nodes[k], nodes[k + 1])).round()
			draw_rect(Rect2(np - Vector2(1, 1), Vector2(3, 3)), NODE_COLS[clampi(int(nodes[k + 2]), 0, 2)])
	var rite: PackedFloat32Array = world.get("rite", PackedFloat32Array())
	if rite.size() >= 6:
		var tp: Vector2 = at(Vector2(rite[0], rite[1]))
		var pulse: float = 0.6 + 0.4 * sin(float(Time.get_ticks_msec()) / 180.0)
		draw_arc(tp, 6.0, 0.0, TAU, 20, Color(RITE_COL.r, RITE_COL.g, RITE_COL.b, pulse), 2.0)
		draw_circle(tp, 2.0, RITE_COL)
	# Her gravestone, with its countdown beside it.
	var here: bool = not grave.is_empty() and bool(grave["here"])
	if here:
		var gp: Vector2 = at(grave["at"] as Vector2)
		FieldGrave.mark(self, gp, float(grave["secs"]))
		_txt(gp + Vector2(6, -5), FieldGrave.clock(float(grave["secs"])), FieldGrave.LATE if float(grave["secs"]) < FieldGrave.LATE_S else FieldGrave.GOLD)
	# Where she stands, blinking.
	var me: Vector2 = at(hero_at)
	var on: bool = int(Time.get_ticks_msec() / 300) % 2 == 0
	draw_circle(me, 3.0, HERO_COL if on else HERO_COL.darkened(0.4))
	draw_arc(me, 5.0, 0.0, TAU, 16, Color(0, 0, 0, 0.8), 1.0)
	# The key: left of the map.
	var lx: float = 6.0
	var ly: float = o.y
	var field: int = int(world.get("field", 0))
	_txt(Vector2(lx, ly), GameNames.FIELDS[field] if field >= 0 and field < GameNames.FIELDS.size() else "THE FIELD", TEXT)
	var rows: Array = [["YOU", HERO_COL], ["WAYSTONE", WAY_COL], ["SHRINE", SHRINE_COL], ["ALTAR", ALTAR_COL],
		["CURSED CHEST", CHEST_COLS[0]], ["  WAKING", CHEST_COLS[1]], ["  SPENT", CHEST_COLS[2]], ["NAMED RARE", RARE_COL], ["RITE", RITE_COL], ["CAMP", CAMP_COL],
		["EMBER VEIN", NODE_COLS[0]], ["SEAM", NODE_COLS[1]], ["NIGHTSHADE", NODE_COLS[2]]]
	# Her stone's row sits under her own; the rows close up by a pixel, so the key is no taller with it.
	var pitch: float = KEY_PITCH
	if here:
		rows.insert(1, ["YOUR GRAVE", FieldGrave.MARK])
		pitch = floorf(KEY_PITCH * (rows.size() - 1) / rows.size())
	for j in rows.size():
		var y: float = ly + 20.0 + j * pitch
		draw_rect(Rect2(lx, y + 2, 5, 5), rows[j][1])
		_txt(Vector2(lx + 9, y), String(rows[j][0]), DIM)
	_txt(Vector2(lx, ly + 20.0 + rows.size() * pitch + 8.0), "%s  CLOSE" % ShellSettings.key_label(ShellSettings.key("map")), DIM)
