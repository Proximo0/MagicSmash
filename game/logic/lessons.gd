class_name Lessons
extends RefCounted
## The first-run lessons, the pure rule: which lesson a seat is shown now, from what she has learned (her book) and
## from the view's plain rows. One instance per run (ArenaLessonView keeps it); the triggers, the signals of what a
## seat did and the books are static. Nothing here reads a Node, Flags, Save, Net, PlayerInput or a clock: the view
## passes the lesson clock (`now`, its own seconds of play) and every row.
## A book is {"learned": {id: true}, "shown": {id: runs it was shown in}}; a saved hero's lives in Profile.talked
## as `lesson/<id>` and `lesson/<id>@<n>` keys (profile_book).

## Lesson ids.
const REVIVE := &"revive"
const CALL := &"call"
const REDRAW := &"redraw"
const BANISH := &"banish"
const PAIR := &"pair"
const EVOLVE := &"evolve"
const SHRINE := &"shrine"
const FATE := &"fate"
const CARDS := &"cards"
const MOVE := &"move"
## One lesson per skill on the nova button, in Classes.SK_* order (each is Classes.skill_key(s)); each is learned on
## its own.
const SKILL_IDS: Array[StringName] = [&"nova", &"provoke", &"volley", &"sanctuary", &"aegis"]
## id: [wait s (the trigger holds this long before a show starts), life s (seconds drawn before it ends), rest s
## (after a seat's show of the lesson ends, before her next of it, whatever its subject; 0: never again for that
## subject), shows a seat gets in a run]. The tray forms wait from when the hand can be read; `fate` waits out its 2.4 s banner.
const DATA := {
	REVIVE: [1.0, 10.0, 8.0, 3],
	CALL: [2.0, 6.0, 20.0, 2],
	REDRAW: [1.2, 8.0, 0.0, 3],
	BANISH: [1.2, 8.0, 0.0, 3],
	PAIR: [1.2, 8.0, 0.0, 3],
	EVOLVE: [1.2, 10.0, 0.0, 2],
	SHRINE: [1.0, 10.0, 15.0, 2],
	FATE: [2.5, 10.0, 15.0, 2],
	&"nova": [0.5, 5.0, 30.0, 2],
	&"provoke": [0.5, 5.0, 30.0, 2],
	&"volley": [0.5, 5.0, 30.0, 2],
	&"sanctuary": [0.5, 5.0, 30.0, 2],
	&"aegis": [0.5, 5.0, 30.0, 2],
	CARDS: [4.0, 6.0, 20.0, 3],
	MOVE: [3.0, 8.0, 0.0, 1],
}
## The marks drawn in the world, in the order they are placed each frame (then by slot).
const ORDER: Array[StringName] = [REVIVE, CALL, FATE, SHRINE, MOVE]

## A tray row's mark (row_mark).
const NONE := 0
const PAIRS := 1
const EVOLVES := 2

## Seconds of the lesson clock before anything is drawn.
const START_AFTER := 1.0
## Seconds of the lesson clock before the nova button's skill is taught.
const SKILL_AFTER := 10.0
## px: foes this near count toward the skill's crowd (inside the nova's 150 px, a literal in WorldPlayers._nova).
const NOVA_REACH := 100.0
## Foes within NOVA_REACH that make a crowd worth a skill.
const NOVA_FOES := 6
## Seconds the crowd may thin out before the skill's trigger lets go (a crowd thins and returns).
const SKILL_GONE := 1.0
## px: an altar this near a standing seat is taught.
const SHRINE_NEAR := 120.0
## Seconds of life an altar must still have to be taught (in its last 4 s it blinks, ArenaFateView._draw_shrines).
const ALTAR_STEADY := 4.0
## px past the altar's radius a payer may stand when her gold drops (positions ride the snapshot a frame late).
const PAY_SLACK := 2.0
## Seconds a seat stands in a rising ritual before she has learned the revive.
const LEARN_INSIDE := 0.5
## px a seat walks from where she first stood before she has learned to move.
const MOVE_PX := 8.0
## Seconds a show is drawn before it counts toward the run's cap and the book's runs.
const COUNTED_AFTER := 0.5
## Runs a lesson is shown in before it retires for that book, never learned.
const RUNS_SHOWN := 3
## Runs after which a profile is spared every lesson.
const VETERAN_RUNS := 10
## World marks with words drawn at once.
const WORLD_MAX := 3
## Seconds each of a tray form's two beats of words shows.
const BEAT := 2.5
## Seconds the banish lesson's ghost bar rests full before it grows again.
const GHOST_REST := 0.6
## The prefix of every lesson key in Profile.talked.
const KEY_PREFIX := "lesson/"
## altar_key: an altar's x is multiplied by this before its y is added (the arena is 760 x 400 px).
const ALTAR_KEY_ROW := 1000
## Slack for comparing seconds summed frame by frame.
const EPS := 0.000001

const WORDS := {&"revive": "STEP IN TO RAISE", &"call": "CALL", &"redraw": "REDRAW", &"banish": "HOLD TO BANISH",
	&"stand": "STAND HERE", &"bet": "BET %dG", &"share": "SHARE %dG", &"move": "MOVE"}
## A tray form's two beats; `%d/%d` is filled with Spells.MAX_LEVEL twice (the tray chip's own notation).
const BEATS := {&"pair": ["MAKES A PAIR", "EVOLVES AT %d/%d"], &"evolve": ["PAIR COMPLETE", "SPELL EVOLVES"]}
## What each skill does (Classes.SKILLS, WorldPlayers._nova), longest first: the plate takes the first that fits.
const SKILL_WORDS := {&"nova": ["NOVA BLASTS FOES", "NOVA BLASTS"], &"provoke": ["PROVOKE TAUNTS", "PROVOKE LURES"],
	&"volley": ["VOLLEY ROLLS"], &"sanctuary": ["SANCTUARY HEALS", "SANCTUARY"], &"aegis": ["AEGIS SHIELDS"]}

## slot -> {"learned": {id: true}, "shown": {id: n}}: each seat's book as it was when she was seated.
var _books := {}
## slot -> {id: true}: learned this run.
var _done := {}
## slot -> {id: {subject: show}}; a show is {held, run, drawn, counted, ended}.
var _subjects := {}
## slot -> {id: the lesson clock when her last show of it ended, about any subject}: the rest is the seat's.
var _ended_at := {}
## slot -> {id: counted shows this run}.
var _counts := {}
## The queued [kind, slot, id] items (take_fresh).
var _fresh: Array = []
## The lesson clock at the last show_tick or show_drawn (learn ends a show then).
var _now := 0.0


func _init(books: Dictionary = {}) -> void:
	for slot: int in books.keys():
		add_seat(slot, books[slot])


## Seats `slot` with `book` (two seats may share one book; each keeps its own "learned" for the run).
func add_seat(slot: int, book: Dictionary) -> void:
	_books[slot] = {"learned": (book.get("learned", {}) as Dictionary).duplicate(),
		"shown": (book.get("shown", {}) as Dictionary).duplicate()}
	if not _done.has(slot):
		_done[slot] = {}
		_subjects[slot] = {}
		_counts[slot] = {}
		_ended_at[slot] = {}


static func empty_book() -> Dictionary:
	return {"learned": {}, "shown": {}}


## The ten lessons and the five skills.
static func all_ids() -> Array[StringName]:
	var out: Array[StringName] = [REVIVE, CALL, REDRAW, BANISH, PAIR, EVOLVE, SHRINE, FATE, CARDS, MOVE]
	out.append_array(SKILL_IDS)
	return out


static func learned_key(id: StringName) -> String:
	return KEY_PREFIX + String(id)


## The key that says `id` was shown in `n` runs (1 to RUNS_SHOWN).
static func shown_key(id: StringName, n: int) -> String:
	return "%s%s@%d" % [KEY_PREFIX, String(id), n]


## A saved hero's book from her profile: its `lesson/` keys, then the proofs of what she has done (a profile from
## before the lessons carries them). Keys it does not know are left alone.
static func profile_book(talked: Dictionary, runs: int, revives_total: int, deeds: Dictionary) -> Dictionary:
	var b := empty_book()
	var ids := all_ids()
	for k: Variant in talked.keys():
		var key := str(k)
		if not key.begins_with(KEY_PREFIX):
			continue
		var rest := key.substr(KEY_PREFIX.length())
		var at := rest.find("@")
		if at < 0:
			if ids.has(StringName(rest)):
				b.learned[StringName(rest)] = true
			continue
		var id := StringName(rest.substr(0, at))
		var n_text := rest.substr(at + 1)
		if ids.has(id) and n_text.is_valid_int():
			b.shown[id] = maxi(int(b.shown.get(id, 0)), clampi(int(n_text), 0, RUNS_SHOWN))
	var spare: Array[StringName] = []
	if runs >= 1:
		spare.append_array([CARDS, MOVE])
	if revives_total >= 1:
		spare.append(REVIVE)
	var evolved := deeds.has("EVOLVE")
	for d: Variant in deeds.keys():
		evolved = evolved or str(d).begins_with("EVO_")
	if evolved:
		spare.append_array([PAIR, EVOLVE])
	if deeds.has("JACKPOT"):
		spare.append(SHRINE)
	if deeds.has("BLESSED") or deeds.has("CURSED"):
		spare.append(FATE)
	if runs >= VETERAN_RUNS:
		spare = ids
	for id: StringName in spare:
		b.learned[id] = true
	return b


# ================================================================ SHOWS ===

## [wait, life, rest, shows a run] of `id`.
static func _row(id: StringName) -> Array:
	return DATA.get(id, [0.0, 0.0, 0.0, 0])


func _subject(slot: int, id: StringName, subject: int) -> Dictionary:
	if not _subjects.has(slot):
		add_seat(slot, empty_book())
	var by_id: Dictionary = _subjects[slot]
	if not by_id.has(id):
		by_id[id] = {}
	var subs: Dictionary = by_id[id]
	if not subs.has(subject):
		subs[subject] = {"held": -1.0, "run": false, "drawn": 0.0, "counted": false, "ended": false}
	return subs[subject]


func _shows_of(slot: int, id: StringName) -> Dictionary:
	return (_subjects.get(slot, {}) as Dictionary).get(id, {})


## Counted shows of `id` this run and running ones not counted yet: what the run's cap is measured on.
func _active(slot: int, id: StringName) -> int:
	var n := shows(slot, id)
	for s: Dictionary in _shows_of(slot, id).values():
		if s.run and not s.counted:
			n += 1
	return n


## Ends a running show of `id` for `slot`; her rest of the lesson runs from `now`.
func _end_show(slot: int, id: StringName, s: Dictionary, now: float) -> void:
	s.run = false
	s.ended = true
	(_ended_at[slot] as Dictionary)[id] = now


## True when a new show of `id` may start for `slot`: not learned, not retired, below the run's cap.
func _may_start(slot: int, id: StringName) -> bool:
	if not _books.has(slot):
		return false
	var b: Dictionary = _books[slot]
	if (b.learned as Dictionary).has(id) or (_done[slot] as Dictionary).has(id):
		return false
	if int((b.shown as Dictionary).get(id, 0)) >= RUNS_SHOWN:
		return false
	return _active(slot, id) < int(_row(id)[3])


## True while `slot` still wants lesson `id`: not learned (in her book or this run), not retired, and a show of it
## runs or her shows of it this run are below its cap.
func wants(slot: int, id: StringName) -> bool:
	if not _books.has(slot):
		return false
	var b: Dictionary = _books[slot]
	if (b.learned as Dictionary).has(id) or (_done[slot] as Dictionary).has(id):
		return false
	if int((b.shown as Dictionary).get(id, 0)) >= RUNS_SHOWN:
		return false
	return showing(slot, id) or shows(slot, id) < int(_row(id)[3])


## One frame of a show of `id` about `subject` for `slot`, `on` its trigger, `now` the lesson clock: it starts once
## the trigger has held for its wait and its rest has passed since the slot's last show of `id` ended, about any
## subject (a rest of 0: never again for that subject), while the slot's shows of `id` (counted and running) are
## below its cap; it ends the frame its trigger turns false. True while it runs.
func show_tick(slot: int, id: StringName, subject: int, now: float, on: bool) -> bool:
	_now = now
	var s := _subject(slot, id, subject)
	if not on:
		if s.run:
			_end_show(slot, id, s, now)
		s.held = -1.0
		return false
	if float(s.held) < 0.0:
		s.held = now
	if s.run:
		return true
	if not _may_start(slot, id):
		return false
	var row := _row(id)
	if s.ended and float(row[2]) <= 0.0:
		return false
	var last: Dictionary = _ended_at[slot]
	if last.has(id) and now - float(last[id]) < float(row[2]) - EPS:
		return false
	if now - float(s.held) < float(row[0]) - EPS:
		return false
	s.run = true
	s.drawn = 0.0
	s.counted = false
	return true


## The running show of `id` about `subject` was drawn this frame for `dt` s: its life runs, it counts once drawn
## COUNTED_AFTER s (the first count of an id for a slot in a run queues ["shown", slot, id]), and it ends when its
## life is spent.
func show_drawn(slot: int, id: StringName, subject: int, now: float, dt: float) -> void:
	_now = now
	var s := _subject(slot, id, subject)
	if not s.run:
		return
	s.drawn = float(s.drawn) + dt
	if not s.counted and float(s.drawn) >= COUNTED_AFTER - EPS:
		s.counted = true
		var counts: Dictionary = _counts[slot]
		counts[id] = int(counts.get(id, 0)) + 1
		if int(counts[id]) == 1:
			_fresh.append(["shown", slot, id])
	if float(s.drawn) >= float(_row(id)[1]) - EPS:
		_end_show(slot, id, s, now)


## True while a show of `id` runs for `slot`, about any subject.
func showing(slot: int, id: StringName) -> bool:
	for s: Dictionary in _shows_of(slot, id).values():
		if s.run:
			return true
	return false


## True while the show of `id` about `subject` runs for `slot`.
func showing_of(slot: int, id: StringName, subject: int) -> bool:
	var s: Dictionary = _shows_of(slot, id).get(subject, {})
	return bool(s.get("run", false))


## Seconds the running show of `id` has been drawn (the longest when two run), for beats and pulses; 0 for none.
func shown_for(slot: int, id: StringName) -> float:
	var best := 0.0
	for s: Dictionary in _shows_of(slot, id).values():
		if s.run:
			best = maxf(best, float(s.drawn))
	return best


## Counted shows of `id` for `slot` this run.
func shows(slot: int, id: StringName) -> int:
	return int((_counts.get(slot, {}) as Dictionary).get(id, 0))


## `slot` has learned `id` this run (other slots still want it): its shows end, and the first time it queues
## ["learned", slot, id].
func learn(slot: int, id: StringName) -> void:
	if not _done.has(slot):
		add_seat(slot, empty_book())
	for s: Dictionary in _shows_of(slot, id).values():
		if s.run:
			_end_show(slot, id, s, _now)
	var done: Dictionary = _done[slot]
	if done.has(id):
		return
	done[id] = true
	_fresh.append(["learned", slot, id])


## The queued [kind, slot, id] items ("shown", "learned"), then clears them.
func take_fresh() -> Array:
	var out := _fresh
	_fresh = []
	return out


# ============================================================= TRIGGERS ===
# Rows are the view's plain rows (Arena.vp values): a row "stands" when `alive` (a fallen row: alive false, down).

## True when no standing row is within `radius` of `at` (an apprentice counts).
static func nobody_inside(rows: Array, at: Vector2, radius: float) -> bool:
	for q: Dictionary in rows:
		if bool(q.get("alive", false)) and (q.pos as Vector2).distance_to(at) <= radius:
			return false
	return true


## The revive's trigger on fallen row `fallen`: she is down and nobody stands in her ring.
static func revive_on(rows: Array, fallen: Dictionary, radius: float) -> bool:
	return bool(fallen.get("down", false)) and nobody_inside(rows, fallen.pos, radius)


## The call's trigger for a fallen seat: down, her nova not muted, nobody in her ring, someone standing and nobody
## within `hold_radius` (there the revive's own lesson does the work).
static func call_on(rows: Array, me: Dictionary, radius: float, hold_radius: float, muted: bool) -> bool:
	if not bool(me.get("down", false)) or muted or not nobody_inside(rows, me.pos, radius):
		return false
	var anyone := false
	for q: Dictionary in rows:
		if not bool(q.get("alive", false)):
			continue
		anyone = true
		if (q.pos as Vector2).distance_to(me.pos) <= hold_radius:
			return false
	return anyone


## The standing row nearest `at`, not of `except_slot`; Vector2.INF when none stands.
static func nearest_standing(rows: Array, at: Vector2, except_slot: int) -> Vector2:
	var best := Vector2.INF
	var best_d := INF
	for q: Dictionary in rows:
		if not bool(q.get("alive", false)) or int(q.get("slot", -1)) == except_slot:
			continue
		var d := (q.pos as Vector2).distance_to(at)
		if d < best_d:
			best_d = d
			best = q.pos
	return best


## An altar row's key (altars never move, and Arena.vsh is rebuilt at every snapshot).
static func altar_key(r: Array) -> int:
	return roundi(float(r[1])) * ALTAR_KEY_ROW + roundi(float(r[2]))


static func _altar_at(r: Array) -> Vector2:
	return Vector2(float(r[1]), float(r[2]))


## The solo altar's trigger for `me`: steady, nobody charging it, she stands near it and off it, and she can pay
## (only she can: WorldShrines._update_shrines).
static func shrine_on(me: Dictionary, r: Array, near: float, shrine_radius: float) -> bool:
	if int(r[0]) != Gamble.SOLO or float(r[3]) < ALTAR_STEADY or float(r[4]) != 0.0:
		return false
	if not bool(me.get("alive", false)) or int(me.get("gold", 0)) < int(r[5]):
		return false
	var d := (me.pos as Vector2).distance_to(_altar_at(r))
	return d <= near and d >= shrine_radius


## The team altar's trigger for `me`: steady, its pot not full, she stands near it and off it. Gold is not asked: a
## wizard with none still counts toward the two who must stand in it (WorldShrines._pot_need).
static func fate_on(me: Dictionary, r: Array, near: float, shrine_radius: float) -> bool:
	if int(r[0]) != Gamble.TEAM or float(r[3]) < ALTAR_STEADY or float(r[4]) >= 1.0:
		return false
	if not bool(me.get("alive", false)):
		return false
	var d := (me.pos as Vector2).distance_to(_altar_at(r))
	return d <= near and d >= shrine_radius


## A taught altar's label, bottom line first (as ArenaFateView._draw_shrines lists them). `humans`: rows standing
## with ai false. With one human the team altar is hers to bet alone, so it says BET and no 1 MORE.
static func altar_lines(r: Array, humans: int) -> Array[String]:
	var price := int(r[5])
	var stand: String = WORDS[&"stand"]
	if int(r[0]) == Gamble.TEAM and humans >= 2:
		var out: Array[String] = [(WORDS[&"share"] as String) % price]
		var need := int(r[6])
		if need > 0:
			out.append("2 WIZARDS" if need >= 2 else "1 MORE")
		out.append(stand)
		return out
	var solo: Array[String] = [(WORDS[&"bet"] as String) % price, stand]
	return solo


## The skill's ready part: she stands, holds a charge, novas are not sealed and her button is not muted.
static func skill_ready(me: Dictionary, sealed: bool, muted: bool) -> bool:
	return bool(me.get("alive", false)) and int(me.get("bombs", 0)) >= 1 and not sealed and not muted


## The skill's trigger: ready, and at least NOVA_FOES foes within NOVA_REACH of her. (When job C5 sends the refill
## timer, "a charge has just come back" joins this function and no other.)
static func skill_on(me: Dictionary, foes: Array[Vector2], sealed: bool, muted: bool) -> bool:
	if not skill_ready(me, sealed, muted):
		return false
	var n := 0
	var at: Vector2 = me.pos
	for f: Vector2 in foes:
		if f.distance_to(at) <= NOVA_REACH:
			n += 1
			if n >= NOVA_FOES:
				return true
	return false


# ================================================================ PAIRS ===

## The `levels` Upgrades asks for, rebuilt from the view's [Upgrades index, level] lists: a spell above
## Spells.MAX_LEVEL is evolved (MAX_LEVEL + its evolution id), so its evolution row is held at 1.
static func levels_of(spells: Array, passives: Array) -> Dictionary:
	var lv := {}
	for e: Array in spells:
		var idx := int(e[0])
		var level := int(e[1])
		lv[idx] = mini(level, Spells.MAX_LEVEL)
		if level > Spells.MAX_LEVEL:
			var ev := Upgrades.evo_entry(Upgrades.spell_of(idx), level - Spells.MAX_LEVEL)
			if ev >= 0:
				lv[ev] = 1
	for e: Array in passives:
		lv[int(e[0])] = int(e[1])
	return lv


## A tray row's mark: EVOLVES for an evolution (dealt only once its pair is complete), PAIRS for a row that
## completes a pair (Upgrades.pairs_with; the view has no banished rows), else NONE.
static func row_mark(levels: Dictionary, idx: int) -> int:
	if Upgrades.is_evolution(idx):
		return EVOLVES
	if Upgrades.pairs_with(levels, idx):
		return PAIRS
	return NONE


## The rows she holds that `idx` pairs with: for an arcana, the spells it would evolve; for a spell, the arcana of
## its evolution; for an evolution, its spell and its arcana.
static func pair_partners(levels: Dictionary, idx: int) -> Array[int]:
	var out: Array[int] = []
	if idx < 0 or idx >= Upgrades.count():
		return out
	if Upgrades.is_evolution(idx):
		out.append(Upgrades.evolves(idx))
		var arcana := Upgrades.partner_row(Upgrades.spell_of(idx), Upgrades.evo_id(idx))
		if arcana >= 0:
			out.append(arcana)
		return out
	if Upgrades.is_weapon(idx):
		var own := Upgrades.spell_of(idx)
		for evo: int in range(1, Upgrades.evo_rows(own).size() + 1):
			var arc := Upgrades.partner_row(own, evo)
			if arc >= 0 and Upgrades.level_of(levels, arc) > 0 and Upgrades._can_evolve(levels, own, evo, {}) \
					and not out.has(arc):
				out.append(arc)
		return out
	for sp: int in Spells.COUNT:
		if Upgrades.weapon_level(levels, sp) <= 0:
			continue
		for evo: int in range(1, Upgrades.evo_rows(sp).size() + 1):
			if Upgrades.partner_row(sp, evo) == idx and Upgrades._can_evolve(levels, sp, evo, {}):
				var row := Upgrades.weapon_entry(sp)
				if not out.has(row):
					out.append(row)
	return out


## The footer's form for a hand: the first she wants and can be shown of evolve, pair, redraw and banish. Redraw
## needs redraws and no marked row (never teach her to throw a pair away); banish needs banishes and a row that is
## neither Minor Arcana nor marked; with both possible, the one with fewer shows this run (a tie: redraw). `can`
## is id -> wants, `shows` id -> this run's count. &"" for none.
static func hand_form(marks: Array[int], choices: Array[int], redraws: int, banishes: int, can: Dictionary,
		shows: Dictionary) -> StringName:
	if marks.has(EVOLVES) and bool(can.get(EVOLVE, false)):
		return EVOLVE
	if marks.has(PAIRS) and bool(can.get(PAIR, false)):
		return PAIR
	var marked := marks.has(EVOLVES) or marks.has(PAIRS)
	var r_ok := redraws > 0 and not marked and bool(can.get(REDRAW, false))
	var b_ok := false
	if banishes > 0 and bool(can.get(BANISH, false)):
		for c: int in range(choices.size()):
			var m: int = marks[c] if c < marks.size() else NONE
			if Upgrades.kind(choices[c]) != Upgrades.MINOR and m == NONE:
				b_ok = true
	if r_ok and b_ok:
		return REDRAW if int(shows.get(REDRAW, 0)) <= int(shows.get(BANISH, 0)) else BANISH
	if r_ok:
		return REDRAW
	if b_ok:
		return BANISH
	return &""


# ============================================================== SIGNALS ===

## True while `me` stands within `radius` of a fallen row whose ritual has risen above `since[its slot]`, the value
## it had when her present stay inside its ring began.
static func revive_learning(me: Dictionary, rows: Array, since: Dictionary, radius: float) -> bool:
	if not bool(me.get("alive", false)):
		return false
	for f: Dictionary in rows:
		if not bool(f.get("down", false)) or not since.has(int(f.slot)):
			continue
		if (f.pos as Vector2).distance_to(me.pos) <= radius and float(f.get("revive", 0.0)) > float(since[int(f.slot)]):
			return true
	return false


## True when her gold fell from `before` to `now` while she stood within shrine_radius + PAY_SLACK of a solo altar
## (gold buys nothing else in a run but the team pot). `shrines` are altar rows (the view passes last frame's and
## this frame's: a paid altar leaves the snapshot the moment it is paid).
static func paid_solo(before: Dictionary, now: Dictionary, shrines: Array, shrine_radius: float) -> bool:
	if int(now.get("gold", 0)) >= int(before.get("gold", 0)):
		return false
	for r: Array in shrines:
		if int(r[0]) != Gamble.SOLO:
			continue
		for at: Vector2 in [before.pos as Vector2, now.pos as Vector2]:
			if at.distance_to(_altar_at(r)) <= shrine_radius + PAY_SLACK:
				return true
	return false


## True when `me` stands within `shrine_radius` of a team altar whose pot (r[4], pot over price) is higher in `now`
## than the same altar's (altar_key) in `before`. A partner with no gold counts.
static func stood_in_rising_pot(me: Dictionary, before: Array, now: Array, shrine_radius: float) -> bool:
	if not bool(me.get("alive", false)):
		return false
	for r: Array in now:
		if int(r[0]) != Gamble.TEAM or (me.pos as Vector2).distance_to(_altar_at(r)) > shrine_radius:
			continue
		for b: Array in before:
			if altar_key(b) == altar_key(r) and float(r[4]) > float(b[4]):
				return true
	return false


## True when her charges fell (only the skill spends one: WorldPlayers._skill and _nova).
static func skill_used(before: Dictionary, now: Dictionary) -> bool:
	return int(now.get("bombs", 0)) < int(before.get("bombs", 0))


# ============================================================== PLACING ===

## The place to use of `tries`: `last` while that try is still free, else the first free one, else -1. A try is
## free when `room` encloses it and, grown 1 px, it meets none of `blocked`.
static func place_mark(tries: Array[Rect2], blocked: Array[Rect2], room: Rect2, last: int) -> int:
	if last >= 0 and last < tries.size() and _place_free(tries[last], blocked, room):
		return last
	for i: int in range(tries.size()):
		if _place_free(tries[i], blocked, room):
			return i
	return -1


static func _place_free(t: Rect2, blocked: Array[Rect2], room: Rect2) -> bool:
	if not room.encloses(t):
		return false
	var g := t.grow(1.0)
	for b: Rect2 in blocked:
		if b.size.x > 0.0 and b.size.y > 0.0 and g.intersects(b):
			return false
	return true
