class_name FishPanel
extends LifePanel
## THE JETTY (docs/realm/life.md, fishing; Curtis, 15 Dec 2026: "you wont catch anything unless you pay attention
## to the bites"). She casts into the village river; the gateway says when the fish will bite. On the bite the
## float plunges, the water splashes and the bite sounds: she must STRIKE (the button, SPACE or a click) within a
## second, then reel: hold to lift the marker and keep it in the wandering green zone until the catch bar fills
## (realm/core reel.rs, drawn here through RealmLink.reel_new / reel_step; the gateway replays the same reel from
## the button bits she sends, so only a fish truly played is paid). A strike too soon scares the fish off; a bite
## let go slackens the line. After a catch she casts again by herself; after MISSES_STOP missed bites in a row she
## reels in and waits for you. The panel sits to one side so the water stays in sight; her rod, line and float
## are drawn over the town from here.

const LOG_LINES: int = 4
## Where the float sits, from the jetty station's point (world px: south of the jetty's end, in the stream).
const FLOAT_OFF: Vector2 = Vector2(4, 30)
const ROD_COL: Color = Color(0.42, 0.3, 0.2)
const LINE_COL: Color = Color(0.82, 0.84, 0.86, 0.7)
const FLOAT_COL: Color = Color(0.82, 0.2, 0.18)
const BITE_COL: Color = Color(1.0, 0.95, 0.6)
const ZONE_COL: Color = Color(0.4, 0.85, 0.55)
## A bite not struck this long (s) past its window is taken as let go.
const LET_GO_S: float = 0.4
## The reel's numbers (RealmLink.reel_new): marker, zone centre, zone half width, catch bar, end.
const W_MARK: int = 0
const W_ZONE: int = 2
const W_HALF: int = 4
const W_BAR: int = 6
const W_END: int = 9
## What she is doing.
enum Line { NONE, WAIT, BITE, REEL, ASKING }

var fishing: bool = false
var line: Line = Line.NONE
## Seconds until the bite (WAIT), and left to strike it (BITE).
var bite_in: float = 0.0
var hook_left: float = 0.0
var misses: int = 0
var caught: int = 0
## The reel: its numbers, the steps played, the button bit of each, the time not yet stepped.
var reel: PackedInt64Array = PackedInt64Array()
var steps: int = 0
var bits: PackedByteArray = PackedByteArray()
var _carry: float = 0.0
var fish_on: int = -1
## The last casts' lines: [text, colour].
var notes: Array[Array] = []
## How many notes there were when the line now out was cast: while it is out, older ones (a miss before it) are not shown.
var notes_at_cast: int = 0
## Seconds since the last catch (the float's splash), large when none.
var splash: float = 9.0
## Autotest: play the strike and the reel with a steady hand (`--shots` scripted runs only).
var steady: bool = false


func opened() -> void:
	title = "THE JETTY"
	frame_rect = Rect2(588, 72, 352, 448)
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
	match line:
		Line.NONE:
			if fishing and not busy:
				_cast()
		Line.WAIT:
			bite_in -= delta
			if bite_in <= 0.0:
				# The window runs from the bite itself (a long frame may have passed it already).
				line = Line.BITE
				hook_left = float(LifeNames.tables().get("hook_ms", 1000)) / 1000.0 + bite_in
				Sfx.play("fish_bite")
		Line.BITE:
			hook_left -= delta
			if steady:
				_strike()
			elif hook_left < -LET_GO_S:
				_missed(LifeWire.MISS_LATE, misses + 1)
		Line.REEL:
			_carry += delta
			var step_s: float = float(LifeNames.tables().get("reel_step_ms", 50)) / 1000.0
			while _carry >= step_s and line == Line.REEL:
				_carry -= step_s
				_reel_step(RealmLink.reel_hand(reel) if steady else _held())


## The reel's button: SPACE, or the mouse held down over the panel.
func _held() -> bool:
	return Input.is_key_pressed(KEY_SPACE) or (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and frame_rect.has_point(mouse_pos))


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
	var area := Rect2(x, y, w, 60.0)
	match line:
		Line.WAIT, Line.ASKING:
			UiKit.text(self, Vector2(x, y), "THE LINE IS OUT" + ".".repeat(1 + int(time * 2.0) % 3), 14, UiKit.BONE)
			UiKit.paragraph(self, Vector2(x, y + 22.0), "Watch the float. Strike when it plunges, not before.", w, 12)
		Line.BITE:
			var flash: bool = fmod(time * 8.0, 2.0) < 1.0
			draw_rect(area.grow(2.0), Color(BITE_COL.r, BITE_COL.g, BITE_COL.b, 0.25 if flash else 0.12))
			UiKit.text(self, Vector2(area.get_center().x, y + 8.0), "A BITE!  STRIKE NOW", 22, BITE_COL if flash else UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
			UiKit.bar(self, Rect2(x, y + 44.0, w, 6.0), clampf(hook_left / maxf(0.1, float(LifeNames.tables().get("hook_ms", 1000)) / 1000.0), 0.0, 1.0), BITE_COL)
		Line.REEL:
			_paint_reel(area)
		_:
			UiKit.paragraph(self, Vector2(x, y), "Cast, watch the float, strike the bite, then reel: hold SPACE or the mouse to lift the marker and keep it in the green.", w, 12)
	y += 68.0
	var label: String = "CAST"
	match line:
		Line.WAIT, Line.BITE, Line.ASKING:
			label = "STRIKE"
		Line.REEL:
			label = "HOLD TO REEL"
	button("cast", Rect2(x, y, w * 0.62, 34), label, line != Line.REEL, line == Line.BITE, 15)
	button("stop", Rect2(x + w * 0.65, y, w * 0.35, 34), "REEL IN", fishing, false, 13)
	y += 44.0
	var shown: int = notes.size() if line == Line.NONE else maxi(0, notes.size() - notes_at_cast)
	for i in mini(LOG_LINES, shown):
		var row: Array = notes[notes.size() - 1 - i]
		UiKit.text(self, Vector2(x, y + i * 16.0), String(row[0]), 12, Color(row[1] as Color, 1.0 - 0.17 * i))
	UiKit.text(self, Vector2(x, inner.end.y - 16.0), "Cook them at THE HEARTH, or sell them raw.", 11, UiKit.BONE_DIM)
	if caught > 0:
		UiKit.text(self, Vector2(inner.end.x, inner.end.y - 36.0), "CAUGHT %d" % caught, 12, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)


## The reel across `r`: the track (left to right: low to high), the green zone, her marker, the catch bar under.
func _paint_reel(r: Rect2) -> void:
	if reel.size() <= W_END:
		return
	var track_max: float = float(LifeNames.tables().get("reel_track", 1000))
	var full: float = float(LifeNames.tables().get("reel_full", 1000))
	var t := Rect2(r.position + Vector2(0, 18), Vector2(r.size.x, 22))
	UiKit.text(self, r.position, "REEL: HOLD SPACE OR THE MOUSE TO LIFT", 12, UiKit.BONE)
	draw_rect(t.grow(1.0), Color(0, 0, 0, 0.8))
	draw_rect(t, Color(0.07, 0.11, 0.15))
	var x_of := func(v: float) -> float: return t.position.x + clampf(v / track_max, 0.0, 1.0) * t.size.x
	var z0: float = x_of.call(float(reel[W_ZONE] - reel[W_HALF]))
	var z1: float = x_of.call(float(reel[W_ZONE] + reel[W_HALF]))
	var inside: bool = absi(reel[W_MARK] - reel[W_ZONE]) <= reel[W_HALF]
	draw_rect(Rect2(z0, t.position.y, z1 - z0, t.size.y), Color(ZONE_COL.r, ZONE_COL.g, ZONE_COL.b, 0.8 if inside else 0.5))
	var mx: float = x_of.call(float(reel[W_MARK]))
	draw_rect(Rect2(mx - 2.0, t.position.y - 4.0, 4.0, t.size.y + 8.0), UiKit.GOLD if inside else UiKit.GOLD.darkened(0.4))
	var bar := Rect2(r.position.x, t.end.y + 8.0, r.size.x, 8.0)
	UiKit.bar(self, bar, clampf(float(reel[W_BAR]) / full, 0.0, 1.0), LifeNames.SKILL_COLOURS[LifeNames.FISHING])
	UiKit.text(self, Vector2(r.end.x, r.position.y), "THE CATCH", 11, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_RIGHT)


func press_body(id: String) -> void:
	if id == "stop":
		_stop("SHE REELS IN")
	elif id == "cast":
		if line == Line.NONE:
			fishing = true
			misses = 0
		else:
			_strike()


func key_body(e: InputEventKey) -> bool:
	if e.pressed and not e.echo and e.keycode == KEY_SPACE:
		if line == Line.WAIT or line == Line.BITE:
			_strike()
			return true
		return line == Line.REEL
	return false


func _stop(why: String) -> void:
	fishing = false
	line = Line.NONE
	_note(why, UiKit.BONE_DIM)


func _note(s: String, col: Color) -> void:
	notes.append([s, col])
	if notes.size() > 12:
		notes.pop_front()
		notes_at_cast = maxi(0, notes_at_cast - 1)


func _cast() -> void:
	notes_at_cast = notes.size()
	line = Line.ASKING
	var r: Dictionary = await shell.link.call_req(LifeWire.cast(shell.hero_id()))
	if not is_instance_valid(self):
		return
	if int(r["t"]) != LifeWire.R_LIFE or int(r.get("k", -1)) != LifeWire.K_CAST:
		fishing = false
		line = Line.NONE
		say(Shell.error_text(r), true)
		return
	misses = int(r["misses"])
	bite_in = float(int(r["bite_ms"])) / 1000.0
	line = Line.WAIT
	Sfx.play("cast")


## A strike: on the bite it hooks the fish (the gateway judges the moment); before it, the fish is scared off.
func _strike() -> void:
	if line != Line.WAIT and line != Line.BITE:
		return
	line = Line.ASKING
	var r: Dictionary = await shell.link.call_req(LifeWire.hook(shell.hero_id()))
	if not is_instance_valid(self):
		return
	if int(r["t"]) == LifeWire.R_LIFE and int(r.get("k", -1)) == LifeWire.K_HOOK:
		fish_on = int(r["fish"])
		reel = RealmLink.reel_new(int(r["seed"]), int(r["level"]), int(r["gate"]))
		steps = 0
		bits = PackedByteArray()
		bits.resize(LifeWire.REEL_BYTES)
		_carry = 0.0
		line = Line.REEL
		return
	if int(r["t"]) == LifeWire.R_LIFE and int(r.get("k", -1)) == LifeWire.K_MISS:
		_missed(int(r["why"]), int(r["misses"]))
		return
	_stop("THE LINE TANGLED")


func _reel_step(held: bool) -> void:
	if held and steps / 8 < bits.size():
		bits[steps / 8] |= 1 << (steps % 8)
	reel = RealmLink.reel_step(reel, held)
	steps += 1
	if reel.size() <= W_END or reel[W_END] == int(LifeNames.tables().get("reel_going", 0)):
		return
	line = Line.ASKING
	_report()


## Sends the reel played; the gateway replays it and pays a landed fish.
func _report() -> void:
	var r: Dictionary = await shell.link.call_req(LifeWire.reel(shell.hero_id(), steps, bits))
	if not is_instance_valid(self):
		return
	if int(r["t"]) == LifeWire.R_LIFE and int(r.get("k", -1)) == LifeWire.K_REEL:
		var f: Dictionary = LifeNames.fish(int(r["fish"]))
		var n: int = int(r["count"])
		caught += n
		misses = 0
		splash = 0.0
		Sfx.play("fish_catch")
		_note("%s%s   +%d XP" % ["%d " % n if n > 1 else "A ", String(f.get("name", "FISH")), int(r["xp"])], UiKit.GOOD)
		learned(LifeNames.FISHING, int(r["total"]))
		line = Line.NONE
		shell.refresh_inventory()
		return
	if int(r["t"]) == LifeWire.R_LIFE and int(r.get("k", -1)) == LifeWire.K_MISS:
		_missed(int(r["why"]), int(r["misses"]))
		return
	_stop("THE LINE TANGLED")


## Nothing landed: say why; after MISSES_STOP in a row she stops casting by herself.
func _missed(why: int, in_a_row: int) -> void:
	misses = in_a_row
	var words: Array[String] = ["", "TOO SOON: THE FISH TOOK FRIGHT", "TOO LATE: THE BAIT IS GONE", "IT GOT AWAY"]
	_note(words[clampi(why, 0, 3)], UiKit.BONE_DIM)
	Sfx.play("line_slack")
	line = Line.NONE
	if misses >= int(LifeNames.tables().get("misses_stop", 2)):
		_stop("THE LINE WENT SLACK: SHE REELS IN AND WAITS FOR YOU")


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
	if line == Line.NONE:
		return
	var bob: float = sin(time * 3.1) * 1.5 + (4.0 * maxf(0.0, 1.0 - splash * 2.5))
	if line == Line.BITE:
		bob = 5.0 + sin(time * 40.0) * 1.0
	elif line == Line.REEL and reel.size() > W_ZONE:
		bob = sin(time * 12.0) * 2.0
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
	if line == Line.BITE:
		# The bite: rings racing out round the plunging float.
		for j in 3:
			var g: float = fmod(time * 3.0 + float(j) / 3.0, 1.0)
			draw_arc(Vector2.ZERO, 4.0 + 30.0 * g, 0.0, TAU, 20, Color(BITE_COL.r, BITE_COL.g, BITE_COL.b, 0.9 * (1.0 - g)), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
