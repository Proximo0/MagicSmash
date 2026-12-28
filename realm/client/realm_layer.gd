class_name RealmLayer
extends Node2D
## Two plain things drawn in field px: under the figures the field's edge (and the 64 px grid, a developer's
## aid shown only with the numbers panel, F3); over them
## this player's hero in her look, her name on a small plate over her head. Heroes carry no marks: no ring at her
## feet, nothing over her but her name (and she is the one the camera follows).

const FIELD: Vector2 = Vector2(16384, 16384)
const GRID: float = 64.0
const GRID_COL: Color = Color(1, 1, 1, 0.045)
const EDGE_COL: Color = Color(0.9, 0.3, 0.3, 0.6)
const DEAD_COL: Color = Color(0.55, 0.55, 0.6, 0.45)
## Grid lines are left out when they would be closer than this on screen (px).
const GRID_MIN_SCREEN_PX: float = 6.0
## Her name plate: quiet, so it tells her apart in a crowd without shouting. The name is drawn this far over her
## head (field px) and never larger than NAME_MAX of its crisp size when zoomed in.
const NAME_COL: Color = Color(0.92, 0.8, 0.45, 0.9)
const PLATE_COL: Color = Color(0.04, 0.035, 0.045, 0.62)
## Her name is drawn by a child this many z over her layer, so it stays over the damage numbers and the effects
## (FieldFx z 4) that float past her head in a crowd (28 Dec: a "14" sat on her name).
const NAME_Z: int = 3
const NAME_GAP: float = 5.0
const NAME_MAX: float = 1.0
## Under her feet: the same soft blob every figure stands on (figures_shadow.gdshader), drawn here for her.
const SHADOW_COL: Color = Color(0, 0, 0, 0.33)
const SHADOW_PX: Vector2 = Vector2(7.5, 3.4)
## A hero's height over her feet in field px when her entry does not say (a human stands 28).
const HERO_TALL: float = 30.0

var is_ground: bool = true
## The 64 px grid lines: off in normal play (the ground's own pictures show movement), on with F3.
var show_grid: bool = false
## Field px on screen.
var view: Rect2 = Rect2()
## Screen px per field px.
var px_scale: float = 1.0
## The hero's picture (a FieldArt entry: a still or a walk strip).
var hero_entry: Dictionary = {}
var hero_moving: bool = false
var hero_pos: Vector2 = Vector2.ZERO
var hero_flip: bool = false
var hero_alive: bool = true
## Her emote (1..8, TownEmotes.NAMES' order; 0 none) and its strip's frame (the core's timeline).
var hero_emote: int = 0
var hero_emote_frame: int = 0
## Her mount (BeastArt, 1..; 0 none), whether she rides it (the core's ride state: 0 on foot, 1 it is coming,
## 2 in the saddle), how far the summon has come (0..1) and her race (where she sits on it).
var hero_mount: int = 0
var hero_ride: int = 0
var hero_summon: float = 0.0
var hero_race: int = 0
## Her name for the plate ("" in the bare client: no plate).
var hero_name: String = ""
## Seconds (Time) of the last hit taken, attack started and death, for FieldAnim.
var hit_at: float = -100.0
var atk_at: float = -100.0
var died_at: float = -100.0
## What the last draw used, for the field test.
var last_state: int = 0
## Her name's own node (over the effects) and how high over her feet it stands (field px; < 0 hidden).
var _name_tag: Node2D = null
var _name_up: float = -1.0
var last_tint: Color = Color.WHITE


func _draw() -> void:
	if is_ground:
		_draw_grid()
	else:
		_draw_hero()


func _draw_grid() -> void:
	var w: float = 1.0 / px_scale
	if show_grid:
		var step: float = GRID
		while step * px_scale < GRID_MIN_SCREEN_PX:
			step *= 2.0
		var x0: float = maxf(0.0, floorf(view.position.x / step) * step)
		var x1: float = minf(FIELD.x, view.end.x)
		var y0: float = maxf(0.0, floorf(view.position.y / step) * step)
		var y1: float = minf(FIELD.y, view.end.y)
		var x: float = x0
		while x <= x1:
			draw_line(Vector2(x, y0), Vector2(x, y1), GRID_COL, w)
			x += step
		var y: float = y0
		while y <= y1:
			draw_line(Vector2(x0, y), Vector2(x1, y), GRID_COL, w)
			y += step
		# The field's edge (debug only: the ground draws it as a cliff).
		draw_rect(Rect2(Vector2.ZERO, FIELD), EDGE_COL, false, 2.0 * w)


func _draw_hero() -> void:
	if hero_entry.is_empty():
		return
	var tex: Texture2D = hero_entry["tex"]
	var anim: int = int(hero_entry["anim"])
	var sc: float = float(hero_entry["scale"])
	# In the saddle she sits still where the mount's saddle is, and the mount is drawn over her legs.
	var riding: bool = hero_ride == 2 and hero_mount > 0 and hero_alive
	var moving: bool = hero_moving and not riding
	var seat: Vector2 = Vector2.ZERO
	if riding:
		var l: Vector2 = BeastArt.lift(hero_mount, hero_race)
		seat = Vector2(-l.x if hero_flip else l.x, -l.y)
	draw_set_transform(hero_pos + Vector2(0, 1), 0.0, SHADOW_PX * (2.2 if riding else 1.0))
	draw_circle(Vector2.ZERO, 1.0, SHADOW_COL)
	var now: float = Time.get_ticks_msec() / 1000.0
	var state: int = FieldAnim.state_of(hero_alive, now - hit_at, now - atk_at, moving)
	var strip: Texture2D = FieldAnim.strip_for(hero_entry, state)
	var n: int = anim
	var t: float = 0.0
	if strip != null:
		tex = strip
		n = int(hero_entry.get("hit_n", 1)) if state == FieldAnim.HIT else int(hero_entry.get("atk_n", FieldAnim.ATK_FRAMES))
		if state == FieldAnim.HIT:
			t = now - hit_at
		elif state == FieldAnim.ATTACK:
			t = now - atk_at
		elif state == FieldAnim.DIE:
			n = int(hero_entry.get("die_n", FieldAnim.DIE_FRAMES))
			t = now - died_at
	if hero_emote > 0 and hero_alive and not moving and not riding and state != FieldAnim.HIT:
		# An emote: its own strip at the core's frame (the walk's still picture when she has none).
		var em: Array = HeroLooks.emote(hero_entry, TownEmotes.NAMES[clampi(hero_emote - 1, 0, TownEmotes.NAMES.size() - 1)])
		if not em.is_empty():
			tex = em[0]
			n = int(em[1])
			strip = tex
			state = FieldAnim.EMOTE
			t = 0.0
	var fw: float = float(tex.get_width()) / float(n)
	var step: int = 0
	if state == FieldAnim.EMOTE:
		step = clampi(hero_emote_frame, 0, n - 1)
	elif strip != null:
		step = FieldAnim.frame_at(t, FieldAnim.HIT_S if state == FieldAnim.HIT else (FieldAnim.ATK_S if state == FieldAnim.ATTACK else FieldAnim.DIE_S), n) if n > 1 else 0
	elif anim > 1 and moving and hero_alive:
		step = int(fmod(now * float(hero_entry.get("fps", FieldArt.WALK_FPS)), float(anim)))
	var pad: float = float(hero_entry.get("foot_pad", 0.0))
	if state == FieldAnim.IDLE and not riding and hero_entry.has("still"):
		# Standing she takes her idle pose (the town's still), not the walk's first, mid-stride frame.
		tex = hero_entry["still"]
		fw = float(tex.get_width())
		step = 0
		pad = float(hero_entry.get("still_pad", pad))
	var size := Vector2(fw, tex.get_height()) * sc
	var since_death: float = now - died_at
	# On foot her feet stand on her place (the strip's clear rows under them dropped); in the saddle the mount's
	# lift, measured from the frame's bottom edge, places her.
	var drop: float = 0.0 if riding else pad * sc
	# Her feet across the frame (a staff or a cloak to one side): drawn that much the other way, as in town.
	var dx: float = 0.0 if riding else -float(hero_entry.get("still_dx" if state == FieldAnim.IDLE else "walk_dx", 0.0)) * sc * (-1.0 if hero_flip else 1.0)
	# Standing on foot, she breathes (FieldLife): her picture stretches a little up from her feet and back.
	var breath: float = FieldLife.breath(now, 0.0) if state == FieldAnim.IDLE and not riding and hero_alive else 1.0
	draw_set_transform(hero_pos + seat + Vector2(dx, drop), FieldAnim.tilt(state, strip != null, since_death, hero_flip), Vector2(-1.0 if hero_flip else 1.0, breath))
	last_state = state
	last_tint = FieldAnim.tint(state, strip != null, since_death, DEAD_COL)
	draw_texture_rect_region(tex, Rect2(Vector2(-size.x / 2.0, -size.y), size), Rect2(Vector2(fw * step, 0), Vector2(fw, tex.get_height())), last_tint)
	draw_set_transform(Vector2.ZERO)
	if hero_mount > 0 and hero_alive and hero_ride > 0:
		# Her mount: coming in over the summon, then carrying her.
		var a: float = 1.0 if riding else lerpf(BeastArt.SUMMON_ALPHA, 0.9, hero_summon)
		BeastArt.draw(self, BeastArt.mount_entry(hero_mount), hero_pos, 1.0, hero_flip, hero_moving and riding, now, 0, Color(1, 1, 1, a))
	_name_up = float(hero_entry.get("tall", HERO_TALL)) + NAME_GAP - seat.y - drop if hero_alive and not hero_name.is_empty() else -1.0
	if _name_tag == null:
		_name_tag = Node2D.new()
		_name_tag.name = "NameTag"
		_name_tag.z_index = NAME_Z
		_name_tag.draw.connect(func() -> void: _draw_name(_name_tag))
		add_child(_name_tag)
	_name_tag.queue_redraw()


## Her name on its plate over her feet (`_name_up` field px), on the sheet `c`: the same size on screen at every zoom.
func _draw_name(c: CanvasItem) -> void:
	if _name_up < 0.0:
		return
	var stretch: float = get_viewport().get_final_transform().x.x if is_inside_tree() else 1.0
	var fs: int = UiKit.crisp("jersey10", clampi(roundi(stretch / px_scale), 1, 8))
	var k: float = minf(1.0 / px_scale, NAME_MAX)
	var f: Font = UiKit.font()
	var w: float = f.get_string_size(hero_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	c.draw_set_transform(hero_pos + Vector2(0, -_name_up), 0.0, Vector2(k, k))
	c.draw_rect(Rect2(-w / 2.0 - 3.0, -float(fs) * 0.78, w + 6.0, float(fs) * 0.98), PLATE_COL)
	c.draw_string(f, Vector2(-w / 2.0, 0).round(), hero_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, NAME_COL)
	c.draw_set_transform(Vector2.ZERO)
