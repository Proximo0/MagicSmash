class_name ArenaLessonView
extends RefCounted
## Arena: the first-run lessons on screen (job U5). Each lesson is a mark and a few words at the thing itself: the
## fallen wizard's ring (revive, call), the tray's footer and rows (redraw, banish, pair, evolve), the altars'
## labels (shrine, fate), the seat's own column under her HUD panel (the nova button's skill), her draw marker
## (cards) and her feet (move). The rule of what shows is Lessons (pure); this file keeps the run's state, notices
## what each seat did, places the world marks and draws. The infinity mark on a tray row that completes a pair is
## drawn in every run, scripted ones too (draw_row_marks).
## Static helpers: `a` is the Arena that owns the state; the state lives in its metadata (META). _lesson_step runs
## once per new a.time, from whichever hook is called first in a frame; it never draws, the hooks draw what it kept.

const META := &"lessons"
## The books of the seats with no saved hero (guests: "never stored, earns nothing"), by device, for the launch.
static var _guest_books := {}

## Tray footer forms, px from the tray's left edge or between parts (Contract 8 and 9 of job U5).
const FORM_X := 3 # a form's first column, as today's footer
const MORE_W := 22 # today's +N card back and its number
const BUTTON_GAP := 2 # a footer button's picture to its word (today's redraw button to its count)
const COUNT_GAP := 3 # clear px between REDRAW or HOLD TO BANISH and the count after it
const CARD_GAP := 5 # a count's end to the struck card (today's footer)
const CARD_COUNT := 8 # the struck card's left edge to the banishes' count (today's footer)
const BANISH_WORD_X := 10 # Form B: HOLD TO BANISH
const GLYPH_X := 2 # Form P and E: the infinity glyph's outline
const BEAT_X := 15 # Form P and E: the beats' words
const KEY_CLEAR := 3 # every pixel of a form ends this many px before the tray button's face
const TRAY_KEY_X := 2 # the tray button's face ends this many px inside the tray's right edge
const KEY_UP := 1.0 # a footer's buttons and icons sit this many px above its text row (fy)
const ICON_SIZE := Vector2(5, 7) # today's footer icons: the +N card back and the struck card
const MORE_ICON_X := 1.0 # the +N card back's x in its MORE_W
const MORE_NUM_X := 8.0 # the +N's number's x in its MORE_W
## A tray row's infinity mark: its outline's top-left in the row, and its size with the outline.
const MARK_AT := Vector2(104, 1)
const MARK_SIZE := Vector2(11, 7)
## The 9x5 lemniscate (the Magician's sign), G a pixel.
const INFINITY: Array[String] = [".GG...GG.", "G..G.G..G", "G...G...G", "G..G.G..G", ".GG...GG."]
## Seconds a pulse takes around (sin of a.time times these), the pip frame's half blink, a chevron's step.
const EVOLVE_PULSE := 6.0
const FORM_PULSE := 8.0
const RIM_PULSE := 5.0
const PIP_BLINK := 0.25
const CHEVRON_STEP := 0.4
const GHOST_ALPHA := 0.35
## A pip's frame in the HUD panel (ArenaHud.build's icon rows), 1 px around its step: a spell's rows, an arcana's.
const PIP_SPELL_Y := 0.0
const PIP_SPELL_H := 11.0
const PIP_ARCANA_Y := 10.0
const PIP_ARCANA_H := 9.0
## World marks, px from the fallen wizard's feet (c), with R the ritual circle's radius.
const UNDER_GAP := 3 # revive and call UNDER her ring: top c.y + R + 3
const REVIVE_OVER := 12 # revive OVER: text top c.y - R - 12 (clear of her countdown at c.y - 30)
const CALL_OVER := 15 # call OVER: the button's outline top c.y - R - 15
const ARROW_OUT := 4.0 # the call's arrowhead centre R + 4 from her, toward the nearest friend
const ARROW_SIDE := 5.0 # its side
const ARROW_RIM := 2.0 # px its ink outline reaches past its fill, from its centre
const CHEVRON_OUT := 7 # '>' at x -R - 7
const CHEVRON_IN := 2 # '<' at x R + 2
const CHEVRON_Y := -3
const WORDS_LIGHT := 0.5 # a seat's colour lerped this far to white for her revive and call words
const MOVE_UNDER := 10 # move UNDER her feet: top feet.y + 10 (her body ends at + 8, ArenaTrayArt.WIZARD_BOX)
const MOVE_OVER := 52 # move OVER her head: top feet.y - 52 (clear of her pip and her draw marker)
## An altar's chevrons: x out from its centre by its ring (16 px, times TEAM_BIG for the team altar).
const ALTAR_RING := 16.0
const TEAM_BIG := 1.5
## A button mark: the button's face, BUTTON_WORD_GAP px, then the words, 1 px under the face's top; 11 px tall.
const BUTTON_WORD_GAP := 3
const MARK_H := 11.0
## The room for world marks: the play window inside the ring of edge arrows.
const ROOM_INSET := 6.0
## The skill plate: under her tab by PLATE_DROP px while it is up; its button PLATE_PAD px in, its words 2 px down.
const PLATE_DROP := 3
const PLATE_PAD := 3
const PLATE_WORDS_Y := 2
const PLATE_BUTTON_Y := 1 # its button's face 1 px under the plate's top
const PLATE_FILL := 0.85
const PLATE_RIM_ALPHA := 0.45 # the rim's alpha at the pulse's low, and how far the pulse lifts it
const GLASS_DT := 0.1 # s: the longest frame the plate's glass eases by (a hitch does not snap it)
## The charges' glow over the HUD's skill icons (ArenaHud.vitals: x + 72 + b * 7, y 10, 6 px each).
const GLOW_X := 72
const GLOW_Y := 10.0
const GLOW_STEP := 7
const GLOW_H := 6.0
const GLOW_MAX := 4
const GLOW_ALPHA := 0.45
## ArenaHud.build: the pips start 64 px into a panel's content.
const PIP_X := 64
## ArenaTray._draw_draws: the draw marker waits this long after the LEVEL UP call-out; its glow is 2 px around it.
const MARKER_WAIT := 0.6
const MARKER_GLOW := 2.0
## The cards button beside the marker: its picture 11 px right of the marker's left edge.
const CARDS_KEY_X := 11.0
## Screen bands kept clear of world marks: a banner, an act card, the fate reel's strip, the foot's pill, the
## foot's top with a boss up and without, one fate tag's height, the touch sticks' corners.
const BANNER_BAND := Rect2(0, 88, 480, 44)
const ACT_BAND := Rect2(0, 76, 480, 78)
const REEL_BAND := Rect2(0, 34, 480, 142)
const FOOT_PILL := Rect2(200, 255, 80, 15)
const FOOT_Y_BOSS := 234.0
const FOOT_Y := 257.0
const FOOT_TAG := 12.0
const STICK_CORNERS: Array[Rect2] = [Rect2(0, 180, 120, 90), Rect2(360, 180, 120, 90)]
const DARK := Color("0b0716")
const WHITE_TEXT := Color("fff6e0")
const REDRAW_GREEN := Color("8bff9e")
const SPENT := Color("5a4f70")
const BANISH_RED := Color("ff4d6a")
const BANISH_PINK := Color("ff8a9a")
const MORE_GOLD := Color("ffd94d")


# ================================================================ STATE ===

## A run's lesson state. `on` false: nothing is taught, noticed or written. `follow_net`: seats come from
## Net.my_slots() (a test sets false and seats its own with seat_in). `profile` is what a saved hero's book reads and
## where it is written (a test passes a Profile.new(), never Save.profile).
static func make_state(on: bool, profile: Profile, follow_net: bool) -> Dictionary:
	return {"on": on, "profile": profile, "follow_net": follow_net, "lessons": Lessons.new(), "seats": {},
		"books": {}, "start_shown": {}, "shown_written": {}, "clock": 0.0, "last_time": -1.0, "stepped_at": -1.0e9,
		"prev": {}, "first_pos": {}, "since": {}, "inside_t": {}, "altars": [], "places": {}, "forms": {},
		"plates": {}, "crowd_at": {}, "ticked": {}, "layers": {}, "draw": _empty_draw()}


## What the hooks draw this frame, kept by _lesson_step.
static func _empty_draw() -> Dictionary:
	return {"world": [], "altars": {}, "forms": {}, "pips": {}, "ghost": {}, "plates": {}, "glows": {}, "cards": {}}


static func _state(a: Arena) -> Dictionary:
	if not a.has_meta(META):
		a.set_meta(META, make_state(not Flags.is_scripted_run() and not PlayerInput.bot, Save.profile, true))
	return a.get_meta(META)


## Seats `slot` on `device`: a saved hero reads the profile's book (one book for every such seat), any other seat
## this launch's guest book of its device.
static func seat_in(st: Dictionary, slot: int, device: int, saved_hero: bool) -> void:
	var key := "profile"
	if saved_hero:
		if not (st.books as Dictionary).has(key):
			var pr: Profile = st.profile
			var b := Lessons.profile_book(pr.talked, pr.runs, pr.revives_total, pr.deeds)
			st.books[key] = b
			st.start_shown[key] = (b.shown as Dictionary).duplicate()
	else:
		key = "guest/%d" % device
		if not _guest_books.has(device):
			_guest_books[device] = Lessons.empty_book()
		st.books[key] = _guest_books[device]
	st.seats[slot] = {"device": device, "book_key": key}
	(st.lessons as Lessons).add_seat(slot, st.books[key])


## This machine's human seats in the view now, in slot order (seating a newcomer while follow_net).
static func _seats_now(a: Arena, st: Dictionary) -> Array[int]:
	var out: Array[int] = []
	if st.follow_net:
		for r: Dictionary in Net.my_slots():
			var slot := int(r.slot)
			if not a.vp.has(slot) or bool(a.vp[slot].get("ai", false)):
				continue
			if not (st.seats as Dictionary).has(slot):
				seat_in(st, slot, int(r.device), Net.hero_of(int(r.device)) >= 0)
			out.append(slot)
	else:
		for slot: int in (st.seats as Dictionary).keys():
			if a.vp.has(slot) and not bool(a.vp[slot].get("ai", false)):
				out.append(slot)
	out.sort()
	return out


## One step of the lessons for the frame of a.time: the clock, what each seat did, every show, the world marks'
## places, and what each hook is to draw. It never draws.
static func _lesson_step(a: Arena) -> void:
	var st := _state(a)
	if not bool(st.on) or float(st.stepped_at) == a.time:
		return
	st.stepped_at = a.time
	var stop := a.paused or a.game_over or a.victory
	var dt := 0.0
	if float(st.last_time) >= 0.0 and not stop:
		dt = maxf(0.0, a.time - float(st.last_time))
	st.last_time = a.time
	st.clock = float(st.clock) + dt
	var seats := _seats_now(a, st)
	_notice(a, st, seats, dt)
	st.draw = _empty_draw()
	if not stop and float(st.clock) >= Lessons.START_AFTER:
		_run_shows(a, st, seats, dt)
	_write_fresh(st)


## Writes what the lessons hand back: a learned lesson into the profile's talked set or the guest book; a shown one
## once per run for each book.
static func _write_fresh(st: Dictionary) -> void:
	for item: Array in (st.lessons as Lessons).take_fresh():
		var seat: Dictionary = (st.seats as Dictionary).get(int(item[1]), {})
		if seat.is_empty():
			continue
		var key: String = seat.book_key
		var id: StringName = item[2]
		var book: Dictionary = st.books[key]
		var pr: Profile = st.profile
		if item[0] == "learned":
			if key == "profile":
				pr.talked[Lessons.learned_key(id)] = true
			else:
				book.learned[id] = true
			continue
		if not (st.shown_written as Dictionary).has(key):
			st.shown_written[key] = {}
		var written: Dictionary = st.shown_written[key]
		if written.has(id):
			continue
		written[id] = true
		if key == "profile":
			pr.talked[Lessons.shown_key(id, int((st.start_shown[key] as Dictionary).get(id, 0)) + 1)] = true
		else:
			book.shown[id] = int((book.shown as Dictionary).get(id, 0)) + 1


static func _skill_id(p: Dictionary) -> StringName:
	return StringName(Classes.skill_key(Classes.skill(int(p.get("cls", 0)))))


# ============================================================= NOTICING ===

## What each seat did since the last frame, from her view row and her own presses: every lesson's "learned".
static func _notice(a: Arena, st: Dictionary, seats: Array[int], dt: float) -> void:
	var lessons: Lessons = st.lessons
	var rows: Array = a.vp.values()
	var tune := Tuning.shared()
	for s: int in seats:
		var p: Dictionary = a.vp[s]
		var pos: Vector2 = p.pos
		if not (st.first_pos as Dictionary).has(s) and bool(p.alive):
			st.first_pos[s] = pos
		if (st.first_pos as Dictionary).has(s) and pos.distance_to(st.first_pos[s]) >= Lessons.MOVE_PX:
			lessons.learn(s, Lessons.MOVE)
		# A stay inside a fallen row's ring begins at her ritual's value then; it ends when she steps out or it rises.
		var was: Dictionary = (st.since as Dictionary).get(s, {})
		var since := {}
		for f: Dictionary in rows:
			var fs := int(f.slot)
			if fs != s and bool(f.get("down", false)) and bool(p.alive) \
					and (f.pos as Vector2).distance_to(pos) <= tune.ritual_radius:
				since[fs] = was.get(fs, float(f.get("revive", 0.0)))
		st.since[s] = since
		if Lessons.revive_learning(p, rows, since, tune.ritual_radius):
			st.inside_t[s] = float((st.inside_t as Dictionary).get(s, 0.0)) + dt
			if float(st.inside_t[s]) >= Lessons.LEARN_INSIDE - Lessons.EPS:
				lessons.learn(s, Lessons.REVIVE)
		var presses := int(PlayerInput.bomb_counts.get(int(st.seats[s].device), 0))
		var prev: Dictionary = (st.prev as Dictionary).get(s, {})
		if not prev.is_empty():
			if presses > int(prev.presses) and (bool(p.get("down", false)) or bool(prev.down)):
				lessons.learn(s, Lessons.CALL)
			if Lessons.skill_used(prev, p):
				lessons.learn(s, _skill_id(p))
			if Lessons.paid_solo(prev, p, (st.altars as Array) + a.vsh, tune.shrine_radius):
				lessons.learn(s, Lessons.SHRINE)
			if Lessons.stood_in_rising_pot(p, st.altars, a.vsh, tune.shrine_radius):
				lessons.learn(s, Lessons.FATE)
		st.prev[s] = {"gold": int(p.get("gold", 0)), "bombs": int(p.get("bombs", 0)), "pos": pos,
			"down": bool(p.get("down", false)), "alive": bool(p.alive), "presses": presses}
	st.altars = a.vsh.duplicate(true)


## A tray take or redraw was sent for `slot` (ArenaTray._send_pick): her own press, click or tap.
static func on_pick(a: Arena, slot: int, value: int) -> void:
	var st := _state(a)
	if not bool(st.on) or not a.vp.has(slot):
		return
	if st.follow_net:
		_seats_now(a, st)
	if not (st.seats as Dictionary).has(slot):
		return
	var lessons: Lessons = st.lessons
	if value == Upgrades.REDRAW_INPUT:
		lessons.learn(slot, Lessons.REDRAW)
	elif value >= Upgrades.BANISH_INPUT:
		lessons.learn(slot, Lessons.BANISH)
	elif value >= 0:
		var p: Dictionary = a.vp[slot]
		var choices: Array = p.get("choices", [])
		if value < choices.size():
			var mark := Lessons.row_mark(Lessons.levels_of(p.get("spells", []), p.get("passives", [])), int(choices[value]))
			if mark == Lessons.PAIRS:
				lessons.learn(slot, Lessons.PAIR)
			elif mark == Lessons.EVOLVES:
				lessons.learn(slot, Lessons.EVOLVE)
	_write_fresh(st)


## `slot`'s tray was opened by her press, click or tap (ArenaTray._set_tray; a respite opens trays without it).
static func on_tray_opened(a: Arena, slot: int) -> void:
	var st := _state(a)
	if not bool(st.on) or not a.vp.has(slot):
		return
	if st.follow_net:
		_seats_now(a, st)
	if (st.seats as Dictionary).has(slot):
		(st.lessons as Lessons).learn(slot, Lessons.CARDS)
		_write_fresh(st)


# ================================================================ SHOWS ===

## One frame of show `id` about `subject` for seat `s`, remembered so a show whose trigger is no longer asked
## about ends (a fallen wizard who left, a hand that changed).
static func _tick(st: Dictionary, ticked: Dictionary, s: int, id: StringName, subject: int, on: bool) -> bool:
	ticked["%d|%s|%d" % [s, id, subject]] = [s, id, subject]
	return (st.lessons as Lessons).show_tick(s, id, subject, float(st.clock), on)


static func _end_unticked(st: Dictionary, ticked: Dictionary) -> void:
	for k: String in (st.ticked as Dictionary).keys():
		if not ticked.has(k):
			var e: Array = st.ticked[k]
			(st.lessons as Lessons).show_tick(int(e[0]), e[1], int(e[2]), float(st.clock), false)
	st.ticked = ticked


static func _run_shows(a: Arena, st: Dictionary, seats: Array[int], dt: float) -> void:
	var rows: Array = a.vp.values()
	var tune := Tuning.shared()
	var r_ring := tune.ritual_radius
	var ticked := {}
	var marks: Array = []
	var by_slot := a.vp.keys()
	by_slot.sort()
	# Revive: one mark per fallen wizard on screen, for every local standing seat but her.
	for fs: int in by_slot:
		var f: Dictionary = a.vp[fs]
		if not bool(f.get("down", false)):
			continue
		var on := ArenaDrawWorld.PLAY_WINDOW.has_point(a._on_screen(f.pos)) and Lessons.revive_on(rows, f, r_ring)
		var running: Array[int] = []
		for s: int in seats:
			if s != fs and bool(a.vp[s].alive) and _tick(st, ticked, s, Lessons.REVIVE, fs, on):
				running.append(s)
		if not running.is_empty():
			marks.append(_revive_mark(a, f, running, r_ring))
	# Call: her own nova button, while she is down and nobody is near.
	for s: int in seats:
		var p: Dictionary = a.vp[s]
		if bool(p.get("down", false)) and _tick(st, ticked, s, Lessons.CALL, 0,
				Lessons.call_on(rows, p, r_ring, tune.ritual_hold_radius, PlayerInput.bomb_muted)):
			marks.append(_call_mark(a, p, rows, r_ring))
	# The altars, each one subject (its key).
	var humans := 0
	for q: Dictionary in rows:
		if bool(q.alive) and not bool(q.get("ai", false)):
			humans += 1
	for r: Array in a.vsh:
		var team := int(r[0]) == Gamble.TEAM
		var id := Lessons.FATE if team else Lessons.SHRINE
		var seen := ArenaDrawWorld.PLAY_WINDOW.has_point(a._on_screen(Vector2(r[1], r[2])))
		var running: Array[int] = []
		for s: int in seats:
			var p: Dictionary = a.vp[s]
			var on := seen and (Lessons.fate_on(p, r, Lessons.SHRINE_NEAR, tune.shrine_radius) if team
				else Lessons.shrine_on(p, r, Lessons.SHRINE_NEAR, tune.shrine_radius))
			if _tick(st, ticked, s, id, Lessons.altar_key(r), on):
				running.append(s)
		if not running.is_empty():
			marks.append(_altar_mark(a, r, humans, running))
	# Move: the keyboard seats who have not walked yet.
	for s: int in seats:
		var p: Dictionary = a.vp[s]
		var dev := int(st.seats[s].device)
		var keys := (dev == G.DEV_KBM and not G.touch_active) or dev == G.DEV_KB2
		var on := keys and bool(p.alive) and (st.first_pos as Dictionary).has(s) \
				and (p.pos as Vector2).distance_to(st.first_pos[s]) < Lessons.MOVE_PX
		if _tick(st, ticked, s, Lessons.MOVE, 0, on):
			marks.append(_move_mark(a, p))
	# In each seat's own column, never placed: the tray's footer and rows, the skill plate, the cards button.
	for s: int in seats:
		_tray_lesson(a, st, ticked, s, dt)
		_skill_lesson(a, st, ticked, s, dt)
		_cards_lesson(a, st, ticked, s, dt)
	_end_unticked(st, ticked)
	_place_world(a, st, marks, dt)


# ========================================================== WORLD MARKS ===

## The width seat `slot`'s button for `action` takes: ArenaTray.button_width, the width ArenaTray.draw_button returns,
## so every layout here is measured on what the button will draw (Contract 16).
static func _button_w(a: Arena, action: StringName, slot: int) -> int:
	return ArenaTray.button_width(a, action, slot)


## 0 to 1 and back, `rate` radians a second of a.time.
static func _pulse(rate: float, t: float) -> float:
	return 0.5 + 0.5 * sin(t * rate)


static func _on_screen_rect(a: Arena, r: Rect2) -> Rect2:
	return Rect2(r.position - a.cam, r.size)


## A mark: its id, its order among its kind (a slot), its subject, the seats whose shows it draws, its key (the
## place kept frame to frame), its tries on the screen (UNDER then OVER, or an altar's one) and in the world.
static func _mark(id: StringName, order: int, subject: int, running: Array[int], key: String, world: Array[Rect2],
		a: Arena) -> Dictionary:
	var tries: Array[Rect2] = []
	for w: Rect2 in world:
		tries.append(_on_screen_rect(a, w))
	return {"id": id, "order": order, "subject": subject, "seats": running, "key": key, "world": world,
		"tries": tries, "place": -1}


static func _revive_mark(a: Arena, f: Dictionary, running: Array[int], r_ring: float) -> Dictionary:
	var c: Vector2 = f.pos
	var w := PixelFont.text_width(Lessons.WORDS[Lessons.REVIVE])
	var x := floorf(c.x - w / 2.0) - 1.0
	var world: Array[Rect2] = [Rect2(x, floorf(c.y + r_ring + UNDER_GAP) - 1.0, w + 2.0, PixelFont.H + 2.0),
		Rect2(x, floorf(c.y - r_ring - REVIVE_OVER) - 1.0, w + 2.0, PixelFont.H + 2.0)]
	var m := _mark(Lessons.REVIVE, int(f.slot), int(f.slot), running, "revive/%d" % int(f.slot), world, a)
	m.c = c
	m.ring = r_ring
	m.col = G.player_color(int(f.slot)).lerp(Color.WHITE, WORDS_LIGHT)
	return m


## A button mark's rect (its outline included) of `action` and `words` for `slot`, centred on `cx`, its top `top`.
static func _button_rect(a: Arena, action: StringName, slot: int, words: String, cx: float, top: float) -> Rect2:
	var span := _button_w(a, action, slot) + BUTTON_WORD_GAP + PixelFont.text_width(words)
	return Rect2(floorf(cx - span / 2.0) - 1.0, floorf(top), span + 2.0, MARK_H)


static func _call_mark(a: Arena, p: Dictionary, rows: Array, r_ring: float) -> Dictionary:
	var c: Vector2 = p.pos
	var s := int(p.slot)
	var words: String = Lessons.WORDS[Lessons.CALL]
	var world: Array[Rect2] = [_button_rect(a, &"nova", s, words, c.x, c.y - r_ring - CALL_OVER),
		_button_rect(a, &"nova", s, words, c.x, c.y + r_ring + UNDER_GAP)]
	var running: Array[int] = [s]
	var m := _mark(Lessons.CALL, s, 0, running, "call/%d" % s, world, a)
	m.c = c
	m.ring = r_ring
	m.to = Lessons.nearest_standing(rows, c, s)
	m.words = words
	m.col = G.player_color(s).lerp(Color.WHITE, WORDS_LIGHT)
	return m


static func _move_mark(a: Arena, p: Dictionary) -> Dictionary:
	var feet: Vector2 = p.pos
	var s := int(p.slot)
	var words: String = Lessons.WORDS[Lessons.MOVE]
	var world: Array[Rect2] = [_button_rect(a, &"move", s, words, feet.x, feet.y + MOVE_UNDER),
		_button_rect(a, &"move", s, words, feet.x, feet.y - MOVE_OVER)]
	var running: Array[int] = [s]
	var m := _mark(Lessons.MOVE, s, 0, running, "move/%d" % s, world, a)
	m.words = words
	m.col = WHITE_TEXT
	return m


static func _altar_mark(a: Arena, r: Array, humans: int, running: Array[int]) -> Dictionary:
	var lines := Lessons.altar_lines(r, humans)
	var key := Lessons.altar_key(r)
	var screen := ArenaFateView._shrine_label_rect(a, r, lines)
	var world: Array[Rect2] = [Rect2(screen.position + a.cam, screen.size)]
	var id := Lessons.FATE if int(r[0]) == Gamble.TEAM else Lessons.SHRINE
	var m := _mark(id, running[0], key, running, "altar/%d" % key, world, a)
	m.r = r
	m.lines = lines
	return m


## Places this frame's world marks in Lessons.ORDER, then by slot, at most Lessons.WORLD_MAX; a placed mark's
## shows are drawn (their life runs); one with no free place is not drawn this frame.
static func _place_world(a: Arena, st: Dictionary, marks: Array, dt: float) -> void:
	if marks.is_empty():
		st.places = {}
		return
	marks.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		var ox := Lessons.ORDER.find(x.id)
		var oy := Lessons.ORDER.find(y.id)
		return ox < oy or (ox == oy and int(x.order) < int(y.order)))
	var blocked := _blocked(a, st)
	var room := ArenaDrawWorld.PLAY_WINDOW.grow(-ROOM_INSET)
	var places := {}
	var placed := 0
	for m: Dictionary in marks:
		if placed >= Lessons.WORLD_MAX:
			break
		var tries: Array[Rect2] = m.tries
		var i := Lessons.place_mark(tries, blocked, room, int((st.places as Dictionary).get(m.key, -1)))
		if i < 0:
			continue
		places[m.key] = i
		m.place = i
		blocked.append(tries[i])
		placed += 1
		st.draw.world.append(m)
		if m.has("lines"):
			st.draw.altars[int(m.subject)] = m.lines
		for s: int in m.seats:
			(st.lessons as Lessons).show_drawn(s, m.id, int(m.subject), float(st.clock), dt)
	st.places = places


## What a world mark must not touch, on the screen (Contract 14 of job U5).
static func _blocked(a: Arena, st: Dictionary) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var covered := ArenaTray._tray_covered(a)
	for q: Dictionary in a.vp.values():
		if ArenaDrawWorld.in_the_run(q):
			out.append(ArenaTrayArt.wizard_body_at(a._on_screen(q.pos)))
	for slot: int in a.vp.keys():
		if ArenaTray._draws(a, slot) <= 0:
			continue
		if ArenaTray._tray_shown(a, slot) and not covered:
			var tr := ArenaTray._tray_rect(a, slot)
			out.append(tr.grow(1.0))
			var hs := ArenaTrayArt._hand_size((a.vp[slot].choices as Array).size(), 2.0 if a.lull_left > 0.0 else 1.0)
			var x0 := minf(tr.position.x, tr.end.x - hs.x)
			var x1 := maxf(tr.end.x, tr.position.x + hs.x)
			out.append(Rect2(x0, tr.end.y + 2.0, x1 - x0, hs.y + 2.0))
			continue
		out.append(ArenaTray._tab_rect(a, slot).grow(1.0))
		if _marker_drawn(a, slot):
			out.append(ArenaTray._marker_rect(a, slot).grow(MARKER_GLOW))
			if (st.draw.cards as Dictionary).has(slot):
				out.append(_cards_key_rect(a, slot))
	for pl: Dictionary in (st.draw.plates as Dictionary).values():
		out.append((pl.rect as Rect2).grow(1.0))
	if float(a.banner.t) > 0.0:
		out.append(ACT_BAND if str(a.banner.act) != "" else BANNER_BAND)
	if covered:
		out.append(REEL_BAND)
	if not ArenaTalk._line.is_empty():
		out.append(ArenaTalk.BOX)
	out.append(ArenaFateView._card_note_rect(a))
	out.append(ArenaFateView._arrival_rect(a))
	out.append(_foot_rect(a))
	if G.touch_active:
		out.append_array(STICK_CORNERS)
	return out


## The foot of the screen: the level and clock pill, or the whole width from the top of what is out there (a boss
## bar, a respite or step plate, the fate tags).
static func _foot_rect(a: Arena) -> Rect2:
	var tags := 0
	if a.fates.size() >= 2:
		tags = int(a.fates[0] > 0.0) + int(a.fates[1] > 0.0)
	var step_plate := a.seal != 0 and not (a.game_over or a.victory)
	if a.boss_f > 0.0 or a.lull_left > 0.0 or step_plate or tags > 0:
		var top := (FOOT_Y_BOSS if a.boss_f > 0.0 else FOOT_Y) - 1.0 - FOOT_TAG * tags
		return Rect2(0.0, top, G.SCREEN.x, G.SCREEN.y - top)
	return FOOT_PILL


## True on a frame ArenaTray._draw_draws draws `slot`'s marker over her (her tab is up).
static func _marker_drawn(a: Arena, slot: int) -> bool:
	if not a.vp.has(slot) or ArenaTray._draws(a, slot) <= 0 or not bool(a.vp[slot].alive):
		return false
	if ArenaTray._tray_shown(a, slot) and not ArenaTray._tray_covered(a):
		return false
	return a.time - float(a._tab_flash.get(slot, -10.0)) > MARKER_WAIT


## The cards button beside `slot`'s marker, its outline included.
static func _cards_key_rect(a: Arena, slot: int) -> Rect2:
	var marker := ArenaTray._marker_rect(a, slot)
	return Rect2(marker.position + Vector2(CARDS_KEY_X - 1.0, -1.0), Vector2(_button_w(a, &"cards", slot) + 2.0, MARK_H))


# ======================================================== SEAT LESSONS ===

## The tray's footer and rows for seat `s`: a form picked once per hand when it can be read.
static func _tray_lesson(a: Arena, st: Dictionary, ticked: Dictionary, s: int, dt: float) -> void:
	var lessons: Lessons = st.lessons
	var p: Dictionary = a.vp[s]
	var shown := ArenaTray._tray_shown(a, s) and not ArenaTray._tray_covered(a)
	var offer := int(p.get("offer", -1))
	var kept: Array = (st.forms as Dictionary).get(s, [])
	if shown and (kept.is_empty() or int(kept[0]) != offer) and _hand_readable(a, s):
		kept = [offer, _pick_form(a, st, s)]
		st.forms[s] = kept
	if kept.is_empty() or kept[1] == &"":
		return
	var form: StringName = kept[1]
	if not _tick(st, ticked, s, form, int(kept[0]), shown and int(kept[0]) == offer):
		return
	if not _form_fits(a, s, form):
		return # today's footer stays
	st.draw.forms[s] = form
	lessons.show_drawn(s, form, offer, float(st.clock), dt)
	if form == Lessons.PAIR or form == Lessons.EVOLVE:
		st.draw.pips[s] = _held_pips(a, s, form)
	elif form == Lessons.BANISH:
		st.draw.ghost[s] = lessons.shown_for(s, form)


## The test ArenaTray._send_pick makes before a hand takes a press, without the flip sound of _tray_turn.
static func _hand_readable(a: Arena, s: int) -> bool:
	var seen: Array = a._tray_dealt.get(s, [-1, -10.0, 7, false])
	return not bool(seen[3]) or a.time - float(seen[1]) >= a.TRAY_FLIP + a.TRAY_READ


static func _pick_form(a: Arena, st: Dictionary, s: int) -> StringName:
	var lessons: Lessons = st.lessons
	var p: Dictionary = a.vp[s]
	var levels := Lessons.levels_of(p.get("spells", []), p.get("passives", []))
	var choices: Array[int] = []
	var marks: Array[int] = []
	for idx: Variant in p.get("choices", []):
		choices.append(int(idx))
		marks.append(Lessons.row_mark(levels, int(idx)))
	var can := {}
	var shows := {}
	for id: StringName in [Lessons.EVOLVE, Lessons.PAIR, Lessons.REDRAW, Lessons.BANISH]:
		can[id] = lessons.wants(s, id)
		shows[id] = lessons.shows(s, id)
	return Lessons.hand_form(marks, choices, int(p.get("redraws", 0)), int(p.get("banishes", 0)), can, shows)


## The tray button's picture in `slot`'s footer, x: the seat's "cards" picture, ending TRAY_KEY_X px inside the tray
## (x0 + 109 for E and I, x0 + 103 for LB and L1, x0 + 105 for the Switch's L).
static func _tray_key_x(a: Arena, slot: int) -> float:
	return ArenaTray._tray_rect(a, slot).end.x - TRAY_KEY_X - _button_w(a, &"cards", slot)


static func _form_fits(a: Arena, s: int, form: StringName) -> bool:
	var p: Dictionary = a.vp[s]
	var end := form_end(form, ArenaTray.TRAY_X[s], _button_w(a, &"redraw", s), ArenaTray._draws(a, s) - 1,
		int(p.get("redraws", 0)), int(p.get("banishes", 0)))
	return end <= _tray_key_x(a, s) - KEY_CLEAR


## The last pixel column of a footer form from the tray's left edge `x0`: `kw` the redraw button's face, `more` the
## draws waiting behind this hand (the +N), the counts left.
static func form_end(form: StringName, x0: float, kw: int, more: int, redraws: int, banishes: int) -> float:
	var bw := PixelFont.text_width(str(banishes))
	match form:
		Lessons.REDRAW:
			var x := x0 + FORM_X + (MORE_W if more > 0 else 0)
			var card := footer_count_x(form, x, kw) + PixelFont.text_width(str(redraws)) + CARD_GAP
			return card + CARD_COUNT + bw - 1.0
		Lessons.BANISH:
			return x0 + BANISH_WORD_X + PixelFont.text_width(Lessons.WORDS[Lessons.BANISH]) + COUNT_GAP + bw - 1.0
		Lessons.PAIR, Lessons.EVOLVE:
			var widest := 0
			for w: String in _beats(form):
				widest = maxi(widest, PixelFont.text_width(w))
			return x0 + BEAT_X + widest - 1.0
	return x0


## Where the redraws' count goes after a redraw button `kw` wide at `x`: after the word REDRAW in Form R, right after
## the button in today's footer.
static func footer_count_x(form: StringName, x: float, kw: int) -> float:
	var at := x + kw + BUTTON_GAP
	if form == Lessons.REDRAW:
		at += PixelFont.text_width(Lessons.WORDS[Lessons.REDRAW]) + COUNT_GAP
	return at


static func _beats(form: StringName) -> Array[String]:
	var out: Array[String] = []
	for w: String in Lessons.BEATS.get(form, []):
		out.append(w % [Spells.MAX_LEVEL, Spells.MAX_LEVEL] if w.contains("%") else w)
	return out


## The held halves of the marked rows' pairs, as [place in her spells or arcana, arcana] for pip_rect.
static func _held_pips(a: Arena, s: int, form: StringName) -> Array:
	var p: Dictionary = a.vp[s]
	var spells: Array = p.get("spells", [])
	var passives: Array = p.get("passives", [])
	var levels := Lessons.levels_of(spells, passives)
	var want := Lessons.EVOLVES if form == Lessons.EVOLVE else Lessons.PAIRS
	var out: Array = []
	for idx: Variant in p.get("choices", []):
		if Lessons.row_mark(levels, int(idx)) != want:
			continue
		for held: int in Lessons.pair_partners(levels, int(idx)):
			var arcana := Upgrades.kind(held) == Upgrades.PASSIVE
			var list: Array = passives if arcana else spells
			for k: int in range(list.size()):
				if int(list[k][0]) == held and not out.has([k, arcana]):
					out.append([k, arcana])
	return out


## The nova button's skill for seat `s`: her plate under her panel and her charges' glow.
static func _skill_lesson(a: Arena, st: Dictionary, ticked: Dictionary, s: int, dt: float) -> void:
	var lessons: Lessons = st.lessons
	var p: Dictionary = a.vp[s]
	var id := _skill_id(p)
	var now := float(st.clock)
	var foes: Array[Vector2] = []
	for e: Dictionary in a.ve.values():
		foes.append(e.pos)
	var sealed := a.fates.size() >= 1 and a.fates[0] > 0.0
	var muted := PlayerInput.bomb_muted
	var full := Lessons.skill_on(p, foes, sealed, muted)
	if full:
		st.crowd_at[s] = now
	# A running show outlasts a thinning crowd by SKILL_GONE; a seal, a mute or her last charge end it at once.
	var on := now >= Lessons.SKILL_AFTER and (full or (lessons.showing(s, id) and Lessons.skill_ready(p, sealed, muted)
		and now - float((st.crowd_at as Dictionary).get(s, -1.0e9)) < Lessons.SKILL_GONE))
	var rect := plate_rect(a, s)
	var bodies: Array[Rect2] = []
	for q: Dictionary in a.vp.values():
		if ArenaDrawWorld.in_the_run(q):
			bodies.append(ArenaTrayArt.wizard_body_at(a._on_screen(q.pos)))
	var glass := ArenaTrayArt.tray_hides_wizard(rect, bodies)
	var alpha := ArenaTrayArt.tray_alpha_toward(float((st.plates as Dictionary).get(s,
		ArenaTrayArt.TRAY_GLASS if glass else ArenaTrayArt.TRAY_SOLID)), glass, minf(dt, GLASS_DT))
	st.plates[s] = alpha
	if not _tick(st, ticked, s, id, 0, on) or not _plate_free(a, rect):
		return
	var words := _plate_words(a, id, _button_w(a, &"nova", s))
	if words.is_empty():
		return # no words fit beside a wider button: not drawn rather than overlapping
	st.draw.plates[s] = {"rect": rect, "alpha": alpha, "words": words}
	var x := ArenaHud.PANEL_X[s] + ArenaHud.PANEL_PAD + GLOW_X
	st.draw.glows[s] = Rect2(x, GLOW_Y, GLOW_STEP * mini(int(p.get("bombs", 0)), GLOW_MAX) - 1, GLOW_H)
	lessons.show_drawn(s, id, 0, now, dt)


## The first of skill `id`'s words that fits a plate beside a nova button `kw` wide (the plate's width less its pads
## and the gap), or "" when none does: then the plate is not drawn.
static func _plate_words(a: Arena, id: StringName, kw: int) -> String:
	var room := a.TRAY_W - 2 * PLATE_PAD - BUTTON_WORD_GAP - kw
	for w: String in Lessons.SKILL_WORDS.get(id, []):
		if PixelFont.text_width(w) <= room:
			return w
	return ""


## False while the plate would be under the fate reel, Morvane's box or the card notice.
static func _plate_free(a: Arena, rect: Rect2) -> bool:
	if ArenaTray._tray_covered(a):
		return false
	if not ArenaTalk._line.is_empty() and rect.grow(1.0).intersects(ArenaTalk.BOX):
		return false
	var note := ArenaFateView._card_note_rect(a)
	return note.size.x <= 0.0 or not rect.grow(1.0).intersects(note)


## The cards button beside seat `s`'s draw marker, while her tab is up.
static func _cards_lesson(a: Arena, st: Dictionary, ticked: Dictionary, s: int, dt: float) -> void:
	var p: Dictionary = a.vp[s]
	var covered := ArenaTray._tray_covered(a)
	var tab_up := ArenaTray._draws(a, s) > 0 and not ArenaTray._tray_shown(a, s)
	var on := bool(p.alive) and tab_up and not covered and a.lull_left <= 0.0
	if not _tick(st, ticked, s, Lessons.CARDS, 0, on) or not _marker_drawn(a, s):
		return
	var key := _cards_key_rect(a, s)
	for q: Dictionary in a.vp.values():
		if int(q.slot) != s and ArenaDrawWorld.in_the_run(q) \
				and key.intersects(ArenaTrayArt.wizard_body_at(a._on_screen(q.pos))):
			return # never over another wizard: not drawn, its life does not run
	st.draw.cards[s] = true
	(st.lessons as Lessons).show_drawn(s, Lessons.CARDS, 0, float(st.clock), dt)


# ================================================================ HOOKS ===

## The wizards' layer (ArenaDrawWorld._draw_wizards, just before the fallen): the revive, call and move marks and
## the taught altars' labels, above the light map, under every wizard and spirit.
static func draw_world(a: Arena, ci: CanvasItem) -> void:
	_lesson_step(a)
	for m: Dictionary in (_state(a).draw.world as Array):
		var at: Rect2 = (m.world as Array)[int(m.place)]
		match m.id:
			Lessons.REVIVE:
				PixelFont.draw(ci, Lessons.WORDS[Lessons.REVIVE], at.position + Vector2.ONE, 1, m.col, Occult.INK)
				_draw_chevrons(a, ci, m.c, m.ring, m.col)
			Lessons.CALL:
				_draw_arrow(ci, m.c, m.to, m.ring, G.player_color(int(m.order)))
				_draw_button_mark(a, ci, at, &"nova", int(m.order), m.words, m.col)
			Lessons.MOVE:
				_draw_button_mark(a, ci, at, &"move", int(m.order), m.words, m.col)
			_:
				var r: Array = m.r
				ArenaFateView._draw_shrine_label(a, ci, r, m.lines)
				var big := TEAM_BIG if int(r[0]) == Gamble.TEAM else 1.0
				_draw_chevrons(a, ci, Vector2(r[1], r[2]), ALTAR_RING * big, a.SHRINE_COLORS[int(r[0])])


## The HUD (ArenaDrawWorld._draw_hint, under the banners and the trays): the charges' glow and the seat plates.
static func draw_hud(a: Arena, ci: CanvasItem) -> void:
	_lesson_step(a)
	var st := _state(a)
	if not bool(st.on):
		return
	var pulse := _pulse(RIM_PULSE, a.time)
	for g: Rect2 in (st.draw.glows as Dictionary).values():
		if g.size.x > 0.0:
			ci.draw_rect(g, Color(TarotArt.GOLD, GLOW_ALPHA * pulse))
	_plate_layers(a, st)


## Each seat's plate on a layer of its own under a.hud, whose opacity eases to glass over a wizard (a draw call cannot
## take a layer's alpha). The layer draws behind a.hud's own drawing (show_behind_parent): over the arena, under the
## bets, the banners, Morvane, the tabs, the draw markers and the flash that a.hud paints after _draw_hint.
static func _plate_layers(a: Arena, st: Dictionary) -> void:
	var layers: Dictionary = st.layers
	for s: int in layers.keys():
		var n: Node2D = layers[s]
		if is_instance_valid(n):
			n.visible = (st.draw.plates as Dictionary).has(s)
	if a.hud == null:
		return
	for s: int in (st.draw.plates as Dictionary).keys():
		var n: Node2D = layers.get(s)
		if n == null or not is_instance_valid(n):
			n = Node2D.new()
			n.show_behind_parent = true
			n.draw.connect(_draw_plate.bind(a, n, s))
			a.hud.add_child(n)
			layers[s] = n
		n.modulate.a = float(st.draw.plates[s].alpha)
		n.visible = true
		n.queue_redraw()


## Seat `s`'s plate on its layer: a rim in her colour, pulsing, her nova button and what it does.
static func _draw_plate(a: Arena, ci: CanvasItem, s: int) -> void:
	var pl: Dictionary = (_state(a).draw.plates as Dictionary).get(s, {})
	if pl.is_empty():
		return
	var r: Rect2 = pl.rect
	var pulse := _pulse(RIM_PULSE, a.time)
	ci.draw_rect(r.grow(1.0), Color(G.player_color(s), PLATE_RIM_ALPHA * (1.0 + pulse)))
	ci.draw_rect(r, Color(DARK, PLATE_FILL))
	var kw := ArenaTray.draw_button(a, ci, r.position + Vector2(PLATE_PAD, PLATE_BUTTON_Y), &"nova", s)
	PixelFont.draw(ci, pl.words, r.position + Vector2(PLATE_PAD + kw + BUTTON_WORD_GAP, PLATE_WORDS_Y), 1, WHITE_TEXT,
		Occult.INK)


## ArenaFateView._draw_shrines asks: true while the lessons draw this altar's label (over the light map).
static func shrine_taught(a: Arena, r: Array) -> bool:
	_lesson_step(a)
	return (_state(a).draw.altars as Dictionary).has(Lessons.altar_key(r))


## The footer form `slot`'s tray draws this frame (&"" for today's footer).
static func tray_form(a: Arena, slot: int) -> StringName:
	_lesson_step(a)
	return (_state(a).draw.forms as Dictionary).get(slot, &"")


## ArenaTray._draw_tray's footer: draws the lesson's form and the tray button (the seat's "cards" picture, as
## today's footer has it), and returns true; false leaves today's footer to the tray.
static func draw_footer(a: Arena, ci: CanvasItem, slot: int, r: Rect2, fy: float, p: Dictionary, dark: Color) -> bool:
	var form := tray_form(a, slot)
	if form == &"":
		return false
	var x0 := r.position.x
	var redraws := int(p.get("redraws", 0))
	var banishes := int(p.get("banishes", 0))
	match form:
		Lessons.REDRAW:
			var x := x0 + FORM_X
			if ArenaTray._draws(a, slot) > 1:
				TarotArt.draw_back_icon(ci, Rect2(Vector2(x + MORE_ICON_X, fy - KEY_UP), ICON_SIZE), G.player_color(slot))
				PixelFont.draw(ci, "+%d" % (ArenaTray._draws(a, slot) - 1), Vector2(x + MORE_NUM_X, fy), 1, MORE_GOLD, dark)
				x += MORE_W
			var kw := ArenaTray.draw_button(a, ci, Vector2(x, fy - KEY_UP), &"redraw", slot)
			PixelFont.draw(ci, Lessons.WORDS[Lessons.REDRAW], Vector2(x + kw + BUTTON_GAP, fy), 1, REDRAW_GREEN, dark)
			_draw_tools(ci, footer_count_x(form, x, kw), fy, ArenaReadingFx.redraw_count_word(a, slot), redraws, banishes, dark)
		Lessons.BANISH:
			_draw_struck_card(ci, Vector2(x0 + FORM_X, fy - KEY_UP), banishes)
			var bw := PixelFont.text_width(Lessons.WORDS[Lessons.BANISH])
			PixelFont.draw(ci, Lessons.WORDS[Lessons.BANISH], Vector2(x0 + BANISH_WORD_X, fy), 1, BANISH_PINK, dark)
			PixelFont.draw(ci, str(banishes), Vector2(x0 + BANISH_WORD_X + bw + COUNT_GAP, fy), 1, BANISH_PINK, dark)
		_:
			draw_infinity(ci, Vector2(x0 + GLYPH_X, fy), TarotArt.GOLD)
			var beats := _beats(form)
			var t := (_state(a).lessons as Lessons).shown_for(slot, form)
			PixelFont.draw(ci, beats[int(t / Lessons.BEAT) % beats.size()], Vector2(x0 + BEAT_X, fy), 1, TarotArt.GOLD, dark)
	ArenaTray.draw_button(a, ci, Vector2(_tray_key_x(a, slot), fy - KEY_UP), &"cards", slot)
	return true


## Today's footer tools from the redraws' count on: the count `word` (ArenaReadingFx.redraw_count_word: FREE under NINE
## OF CUPS's free hand; spent: dim), the struck card, the banishes' count.
static func _draw_tools(ci: CanvasItem, x: float, fy: float, word: String, redraws: int, banishes: int, dark: Color) -> void:
	var live := redraws > 0 or word == ArenaReadingFx.FREE_WORD
	PixelFont.draw(ci, word, Vector2(x, fy), 1, REDRAW_GREEN if live else SPENT, dark)
	var card := x + PixelFont.text_width(word) + CARD_GAP
	_draw_struck_card(ci, Vector2(card, fy - KEY_UP), banishes)
	PixelFont.draw(ci, str(banishes), Vector2(card + CARD_COUNT, fy), 1, BANISH_PINK if banishes > 0 else SPENT, dark)


## Today's struck-out card (5x7, its dark rim 1 px around), red while banishes are left.
static func _draw_struck_card(ci: CanvasItem, at: Vector2, banishes: int) -> void:
	var col := BANISH_RED if banishes > 0 else SPENT
	TarotArt.draw_back_icon(ci, Rect2(at, ICON_SIZE), col)
	for d in int(ICON_SIZE.x): # the strike, corner to corner from its second row
		ci.draw_rect(Rect2(at + Vector2(d, d) + Vector2.DOWN, Vector2.ONE), col)


## A tray row's mark (every run, scripted ones too): the infinity sign on a row that completes a pair or evolves;
## while a lesson's form shows, the pair's row pulses, and Form B's ghost hold bar grows on the rows it may banish.
static func draw_row_marks(a: Arena, ci: CanvasItem, slot: int, c: int, rr: Rect2, idx: int, levels: Dictionary) -> void:
	_lesson_step(a)
	var mark := Lessons.row_mark(levels, idx)
	var form: StringName = (_state(a).draw.forms as Dictionary).get(slot, &"")
	if form == Lessons.BANISH and mark == Lessons.NONE and Upgrades.kind(idx) != Upgrades.MINOR:
		var t := fmod(float(_state(a).draw.ghost.get(slot, 0.0)), ArenaTray.BANISH_HOLD + Lessons.GHOST_REST)
		var fill := minf(t / ArenaTray.BANISH_HOLD, 1.0)
		ci.draw_rect(Rect2(rr.position.x, rr.end.y - 2, rr.size.x * fill, 2), Color(BANISH_RED, GHOST_ALPHA))
	if mark == Lessons.NONE:
		return
	var col := TarotArt.GOLD
	if mark == Lessons.EVOLVES:
		col = WHITE_TEXT.lerp(TarotArt.GOLD, _pulse(EVOLVE_PULSE, a.time))
	if (form == Lessons.PAIR and mark == Lessons.PAIRS) or (form == Lessons.EVOLVE and mark == Lessons.EVOLVES):
		col = TarotArt.GOLD.lerp(Color.WHITE, _pulse(FORM_PULSE, a.time))
	draw_infinity(ci, rr.position + MARK_AT, col)


## The end of ArenaTray._draw_tray: Form P's and E's 1 px gold frame on the held halves' pips in her HUD panel.
static func draw_pip_frames(a: Arena, ci: CanvasItem, slot: int) -> void:
	_lesson_step(a)
	for e: Array in _lit_pips(a, slot):
		var r := pip_rect(a, slot, int(e[0]), bool(e[1]))
		ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), TarotArt.GOLD)
		ci.draw_rect(Rect2(r.position.x, r.end.y - 1, r.size.x, 1), TarotArt.GOLD)
		ci.draw_rect(Rect2(r.position.x, r.position.y + 1, 1, r.size.y - 2), TarotArt.GOLD)
		ci.draw_rect(Rect2(r.end.x - 1, r.position.y + 1, 1, r.size.y - 2), TarotArt.GOLD)


## The held halves' pips `slot`'s frames light this frame, as [place, arcana]: none in the off half of the blink
## (PIP_BLINK on, PIP_BLINK off, on the form's drawn seconds).
static func _lit_pips(a: Arena, slot: int) -> Array:
	var st := _state(a)
	var pips: Array = (st.draw.pips as Dictionary).get(slot, [])
	if pips.is_empty():
		return []
	var t := (st.lessons as Lessons).shown_for(slot, (st.draw.forms as Dictionary).get(slot, &""))
	return [] if fmod(t, PIP_BLINK * 2.0) >= PIP_BLINK else pips


## ArenaTray._draw_draw_marker: the cards button beside her marker (its outline 1 px clear of the marker's glow).
static func draw_cards_hint(a: Arena, ci: CanvasItem, slot: int, marker: Rect2) -> void:
	_lesson_step(a)
	if (_state(a).draw.cards as Dictionary).has(slot):
		ArenaTray.draw_button(a, ci, marker.position + Vector2(CARDS_KEY_X, 0), &"cards", slot, true)


# ============================================================== DRAWING ===

## The 9x5 infinity sign with a 1 px Occult.INK outline, 11x7 in all, the outline's top-left at `at`.
static func draw_infinity(ci: CanvasItem, at: Vector2, col: Color) -> void:
	for y: int in range(INFINITY.size()):
		for x: int in range(INFINITY[y].length()):
			if INFINITY[y][x] == "G":
				ci.draw_rect(Rect2(at + Vector2(x, y), Vector2(3, 3)), Occult.INK)
	for y: int in range(INFINITY.size()):
		for x: int in range(INFINITY[y].length()):
			if INFINITY[y][x] == "G":
				ci.draw_rect(Rect2(at + Vector2(x + 1, y + 1), Vector2.ONE), col)


## The frame of pip `k` (a spell, or an arcana) in seat `slot`'s HUD panel. It must move with ArenaHud.build.
static func pip_rect(a: Arena, slot: int, k: int, arcana: bool) -> Rect2:
	var p: Dictionary = a.vp.get(slot, {})
	var n_sp := clampi(maxi((p.get("spells", []) as Array).size(), a.slot_cap.x), 1, World.P_SLOTS)
	var n_pa := clampi(maxi((p.get("passives", []) as Array).size(), a.slot_cap.y), 0, World.P_SLOTS)
	var step := 9 if maxi(n_sp, n_pa) <= 4 else 7
	var px := ArenaHud.PANEL_X[slot] + ArenaHud.PANEL_PAD + PIP_X + k * step
	if arcana:
		return Rect2(px - 1, PIP_ARCANA_Y, step + 1, PIP_ARCANA_H)
	return Rect2(px - 1, PIP_SPELL_Y, step + 1, PIP_SPELL_H)


## Seat `slot`'s plate: in her tab's place under her HUD panel, or PLATE_DROP px under her tab while it is up.
static func plate_rect(a: Arena, slot: int) -> Rect2:
	var y := G.HUD_H + 1
	var tab_up := ArenaTray._draws(a, slot) > 0 and (not ArenaTray._tray_shown(a, slot) or ArenaTray._tray_covered(a))
	if tab_up:
		y += a.TAB_H + PLATE_DROP
	return Rect2(ArenaTray.TRAY_X[slot], y, a.TRAY_W, a.TAB_H)


## A button mark in `rect` (its outline included): the button with its dark outline, then the words.
static func _draw_button_mark(a: Arena, ci: CanvasItem, rect: Rect2, action: StringName, slot: int, words: String,
		col: Color) -> void:
	var face := rect.position + Vector2.ONE
	var kw := ArenaTray.draw_button(a, ci, face, action, slot, true)
	PixelFont.draw(ci, words, face + Vector2(kw + BUTTON_WORD_GAP, 1), 1, col, Occult.INK)


## The font's > and < either side of a ring of radius `ring` around `c`, stepping 1 px toward it and back.
static func _draw_chevrons(a: Arena, ci: CanvasItem, c: Vector2, ring: float, col: Color) -> void:
	var step := float(int(a.time / CHEVRON_STEP) % 2)
	var y := floorf(c.y) + CHEVRON_Y
	PixelFont.draw(ci, ">", Vector2(floorf(c.x - ring) - CHEVRON_OUT + step, y), 1, col, Occult.INK)
	PixelFont.draw(ci, "<", Vector2(floorf(c.x + ring) + CHEVRON_IN - step, y), 1, col, Occult.INK)


## The call's arrowhead: a filled triangle ARROW_SIDE px a side, 1 px outlined, centred ARROW_OUT px out of her
## ring toward `to` and pointing at it.
static func _draw_arrow(ci: CanvasItem, c: Vector2, to: Vector2, ring: float, col: Color) -> void:
	if not to.is_finite() or to.is_equal_approx(c):
		return
	var d := (to - c).normalized()
	var mid := c + d * (ring + ARROW_OUT)
	var out := ARROW_SIDE / sqrt(3.0)
	for pass_i: int in 2:
		var rad := out + (ARROW_RIM if pass_i == 0 else 0.0)
		var pts := PackedVector2Array([mid + d * rad, mid + d.rotated(TAU / 3.0) * rad, mid + d.rotated(-TAU / 3.0) * rad])
		ci.draw_colored_polygon(pts, Occult.INK if pass_i == 0 else col)
