class_name FishPanel
extends LifePanel
## THE JETTY (docs/realm/life.md, fishing): she casts into the village river and waits; when the cast is ripe the
## next request lands what bit (or nothing) and casts again (LifeWire.cast: the gateway keeps the time and rolls
## the fish by her FISHING level). She fishes on until REEL IN or the panel closes. The panel sits to one side so
## the water stays in sight; her rod, line and float are drawn over the town from here.

const LOG_LINES: int = 5
## A cast asked again this long after the gateway said it would be ripe (s).
const ASK_SLACK_S: float = 0.2
## Where the float sits, from the jetty station's point (world px: south of the jetty's end, in the stream).
const FLOAT_OFF: Vector2 = Vector2(4, 30)
const ROD_COL: Color = Color(0.42, 0.3, 0.2)
const LINE_COL: Color = Color(0.82, 0.84, 0.86, 0.7)
const FLOAT_COL: Color = Color(0.82, 0.2, 0.18)

var fishing: bool = false
## A cast of hers is in the water (as far as this panel knows).
var line_out: bool = false
var wait_left: float = 0.0
var wait_full: float = 4.0
var caught: int = 0
## The last casts' lines: [text, colour].
var notes: Array[Array] = []
## Seconds since the last catch (the float's splash), large when none.
var splash: float = 9.0


func opened() -> void:
	title = "THE JETTY"
	frame_rect = Rect2(588, 84, 352, 404)
	super()


func paint() -> void:
	draw_rect(Rect2(0, 0, UiKit.W, UiKit.H), Color(0, 0, 0, 0.16))
	_rod()
	UiKit.frame(self, frame_rect, UiKit.GOLD, Color(0.045, 0.036, 0.045, 0.97))
	UiKit.title(self, Vector2(frame_rect.get_center().x, frame_rect.position.y + 10), title, UiKit.title_size(title, frame_rect.size.x - 100.0))
	hit("swallow", frame_rect)
	button("close", Rect2(frame_rect.end.x - 40, frame_rect.position.y + 8, 30, 28), "", true, false, 14, UiArt.glyph("close"))
	paint_body(Rect2(frame_rect.position + Vector2(14, 56), frame_rect.size - Vector2(28, 70)))


func _process(delta: float) -> void:
	super(delta)
	splash += delta
	if fishing and not busy:
		wait_left -= delta
		if wait_left <= 0.0:
			_cast()


## The river's fish: the rows whose water is the village's.
static func river_fish() -> Array[int]:
	var out: Array[int] = []
	var rows: Array = LifeNames.fish_rows()
	for i in rows.size():
		if int((rows[i] as Dictionary).get("water", -1)) == 0:
			out.append(i)
	return out


func paint_body(inner: Rect2) -> void:
	var y: float = skill_head(inner, LifeNames.FISHING)
	var x: float = inner.position.x
	var w: float = inner.size.x
	var lv: int = level_of(LifeNames.FISHING)
	UiKit.text(self, Vector2(x, y - 4.0), "THE RIVER HOLDS", 12, UiKit.BONE_DIM)
	y += 14.0
	for i in river_fish():
		var f: Dictionary = LifeNames.fish(i)
		var have: int = shell.stack_count(GameNames.PLACE_BAG, LifeNames.raw_fish_kind(i))
		var locked: String = "BITES AT FISHING %d" % int(f["gate"]) if lv < int(f["gate"]) else ""
		recipe_row("row:%d" % i, Rect2(x, y, w, 40.0), LifeNames.raw_fish_kind(i), String(f["name"]), "FISHING %d   +%d XP" % [int(f["gate"]), int(f["xp"])], "x%d" % have if have > 0 else "", locked, false)
		y += 44.0
	y += 4.0
	if fishing:
		var part: float = 1.0 - clampf(wait_left / maxf(0.1, wait_full), 0.0, 1.0)
		UiKit.text(self, Vector2(x, y), "THE LINE IS OUT" + ".".repeat(1 + int(time * 2.0) % 3), 14, UiKit.BONE)
		UiKit.bar(self, Rect2(x, y + 22.0, w, 8.0), part, LifeNames.SKILL_COLOURS[LifeNames.FISHING])
	else:
		UiKit.paragraph(self, Vector2(x, y), "Cast and wait for the bite. She fishes on, cast after cast, until you reel in.", w, 12)
	y += 40.0
	button("cast", Rect2(x, y, w, 34), "REEL IN" if fishing else "CAST", true, fishing, 15)
	y += 44.0
	for i in mini(LOG_LINES, notes.size()):
		var row: Array = notes[notes.size() - 1 - i]
		UiKit.text(self, Vector2(x, y + i * 16.0), String(row[0]), 12, Color(row[1] as Color, 1.0 - 0.17 * i))
	UiKit.text(self, Vector2(x, inner.end.y - 16.0), "Cook them at THE HEARTH, or sell them raw.", 11, UiKit.BONE_DIM)
	if caught > 0:
		UiKit.text(self, Vector2(inner.end.x, inner.end.y - 36.0), "CAUGHT %d" % caught, 12, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)


func press_body(id: String) -> void:
	if id != "cast":
		return
	if fishing:
		fishing = false
		line_out = false
		_note("SHE REELS IN", UiKit.BONE_DIM)
	else:
		fishing = true
		wait_left = 0.0


func _note(s: String, col: Color) -> void:
	notes.append([s, col])
	if notes.size() > 12:
		notes.pop_front()


func _cast() -> void:
	var was_out: bool = line_out
	var r: Dictionary = await do(LifeWire.cast(shell.hero_id()))
	if not is_instance_valid(self):
		return
	if int(r["t"]) != LifeWire.R_LIFE or int(r.get("k", -1)) != LifeWire.K_CAST:
		fishing = false
		line_out = false
		return
	var full: float = float(LifeNames.tables().get("river_cast_ms", 4000)) / 1000.0
	wait_left = float(int(r["wait_ms"])) / 1000.0 + ASK_SLACK_S
	wait_full = maxf(full, wait_left)
	if int(r["fish"]) != LifeWire.NO_FISH:
		var f: Dictionary = LifeNames.fish(int(r["fish"]))
		var n: int = int(r["count"])
		caught += n
		splash = 0.0
		Sfx.play("fish_catch")
		_note("%s%s   +%d XP" % ["%d " % n if n > 1 else "A ", String(f.get("name", "FISH")), int(r["xp"])], UiKit.GOOD)
		learned(LifeNames.FISHING, int(r["total"]))
	elif was_out and wait_left >= full - 0.5:
		_note("NOTHING BIT", UiKit.BONE_DIM)
	elif not was_out:
		Sfx.play("cast")
	line_out = true


## Her rod, the line and the float in the water, over the town (only on the plaza, at the jetty).
func _rod() -> void:
	var town: TownScreen = shell.base as TownScreen
	var st: Dictionary = TownMap.station("jetty")
	if town == null or st.is_empty() or not town.members.has(town.me):
		return
	var feet: Vector2 = town.shown(town.me)
	var at: Vector2 = st["at"]
	if feet.distance_to(at) > 60.0:
		return
	var hand: Vector2 = town.w2s(feet + Vector2(5, -16))
	var tip: Vector2 = town.w2s(feet + Vector2(11, -34))
	draw_line(hand, tip, ROD_COL, 2.0)
	if not line_out:
		return
	var bob: float = sin(time * 3.1) * 1.5 + (4.0 * maxf(0.0, 1.0 - splash * 2.5))
	var fl: Vector2 = town.w2s(at + FLOAT_OFF) + Vector2(0, bob)
	# The line sags a little between the tip and the float.
	var mid: Vector2 = (tip + fl) / 2.0 + Vector2(0, 10)
	draw_polyline(PackedVector2Array([tip, tip.lerp(mid, 0.5) + Vector2(0, 3), mid, mid.lerp(fl, 0.5) + Vector2(0, 2), fl]), LINE_COL, 1.0)
	draw_rect(Rect2(fl + Vector2(-2, -3), Vector2(4, 4)), FLOAT_COL)
	draw_rect(Rect2(fl + Vector2(-2, 1), Vector2(4, 2)), Color(0.9, 0.9, 0.88))
	# Rings: a slow one always, a wide one when something took the bait.
	var slow: float = fmod(time * 0.6, 1.0)
	draw_set_transform(fl + Vector2(0, 3), 0.0, Vector2(1.0, 0.4))
	draw_arc(Vector2.ZERO, 4.0 + 10.0 * slow, 0.0, TAU, 16, Color(0.75, 0.85, 0.95, 0.35 * (1.0 - slow)), 1.0)
	if splash < 1.0:
		draw_arc(Vector2.ZERO, 6.0 + 26.0 * splash, 0.0, TAU, 20, Color(0.85, 0.92, 1.0, 0.7 * (1.0 - splash)), 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
