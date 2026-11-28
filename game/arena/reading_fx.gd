class_name ArenaReadingFx
extends Node2D
## Arena: what the Reading's rules look like as they act (job R2a: the seven of Wands and Cups; the Reading's own
## card, at the run's start and on the HUD, is R3's). World.EV_READING (Readings.SHOW_*) is drawn on three layers: this
## node, the room's top (over the wizards, under the floating words); `under`, just under the wizards (EIGHT OF WANDS's
## flight passes behind them); and `over`, a child of the HUD node made before the trays' layers (an open tray covers
## it). Words and pictures that belong to a wizard ride over her as she walks (RfTag), placed as they start so they keep
## off the other wizards, the other tags and the floating words, and the floating words keep off them (Fx.keep_clear).
## The run's first shows wait for R3's reveal and the act's card (START_AT), then come one wizard after the next
## (STAGGER). The header's Reading (World.W_READING) gives the looks no event carries: EIGHT OF WANDS's flight, words,
## pace mark, speed lines and quicker music; TWO OF CUPS's hearts passed round; FIVE OF CUPS's five cups; NINE OF
## CUPS's REDRAW FREE in the tray's footer (ArenaTray asks footer_redraw_word).

## The arena's meta key for this node (attach_reading_fx, reading_fx_of).
const META := &"reading_fx"
## The run's first looks wait at least START_AT seconds of the arena, for the act's card to go (ACT I over the middle
## for its 3.4 s) and for R3's reveal after it (ArenaHud.reading_reveal: the kept card large at the left, its words
## at twice the size, then its flight to the strip, 3.15 s: _reveal_up), START_LATEST at most (past the two, so the
## reveal ends first); then each kind plays one wizard after the next, STAGGER s apart.
const START_AT := 2.3
const START_LATEST := 7.0
const STAGGER := 0.4
## The suits' colours, from their painted cards (assets/art/cards/tarot/suit_*.png): the Wands' gold rays, their wood,
## roses and leaves; the Cups' water and gold, and the grey of a cup spilled.
const WANDS_GOLD := Color("ffc35a")
const WANDS_LIGHT := Color("fff2c0")
const WANDS_WOOD := Color("8a5a2e")
const WANDS_BARK := Color("c8925a")
const WANDS_ROSE := Color("e0405a")
const WANDS_LEAF := Color("6fbf5a")
const CUPS_BLUE := Color("8bdcff")
const CUPS_GOLD := Color("ffe08a")
const CUPS_GREY := Color("a8b4d0")
const HEART_RED := Color("ff3b5c")
const HEART_SHINE := Color("ffc0cc")
const HEART_DARK := Color("3a2240") # a lost heart (ArenaHud._heart's)
## NINE OF CUPS: what the redraws' count says on a free hand (the lessons' footer writes REDRAW before it), what today's
## footer says instead (its button has no word: the verb is spelled out), and the gap after it before the banishes'
## card, px (today's is 5: FREE stands apart from the banishes' count).
const FREE_WORD := "FREE"
const FREE_REDRAW := "REDRAW FREE"
const FREE_GAP := 10
## Tags: words (a picture, a rack of slots) over a wizard, over the TABLE (the highest head, at the party's middle) or
## at a SPOT of the room. Over her they sit TAG_HEAD px above her feet (her hat and her P-tag under them), under her
## TAG_FOOT px below; they may slide TAG_SHIFT px aside to keep off another's, keep TAG_GAP px clear, rise TAG_RISE px
## over their life and fade for its last TAG_FADE. EDGE px keep them on the screen.
const TABLE := -1
const SPOT := -2
const TAG_LIFE := 1.8
const TAG_HEAD := 34.0
const TAG_FOOT := 6.0
const TAG_SHIFT := 14.0
const TAG_ASIDE: Array[float] = [0.0, TAG_SHIFT * 0.5, -TAG_SHIFT * 0.5, TAG_SHIFT, -TAG_SHIFT] # over her, then aside
const TAG_GAP := 2.0
const TAG_RISE := 5.0
const TAG_FADE := 0.3
const TAG_TRIES := 8
const TAG_LIFT_MOST := 60.0 # a tag kept clear of the words climbs no higher over its wizard than this
const TAG_SETTLE := 40.0 # px/s a lifted tag comes back down while the place under it is clear
const EDGE := 2.0
## A wizard's body as the tags and the flight keep off it, from her feet: BODY_HALF px either side, BODY_UP px up (her
## P-tag in it), BODY_DOWN px down.
const BODY_HALF := 9.0
const BODY_UP := 33.0
const BODY_DOWN := 2.0
## Seconds each look lasts, and its sizes in px.
const SPELL_LIFE := 2.2 # ACE OF WANDS: her second spell's picture in a slot's frame, its name under it
const SPELL_ICON := 16
const ICON_BOX := 20
const ICON_FLASH := 0.12
## Spells whose picture is one tall shaft (BONE SPEAR's spear): shown thrown, an eighth of a turn over, so at 16 px it
## reads as a spear and not as a "!".
const ICON_TILTED: Array[int] = [World.SP_BONE]
const ICON_TILT := PI / 4.0
const JOIN_LIFE := 2.4 # FOUR OF WANDS: AN APPRENTICE JOINS! over it
const BLOOM_LIFE := 2.4 # the four wands planted round it
const BLOOM_GROW := 0.25
const PANEL_LIFE := 3.0 # its HUD panel blooms
const HEART_LIFE := 1.6 # FOUR OF WANDS, a full table: a heart more rising over each wizard
const FULL_LIFE := 2.6 # a wand by each of the four, the garland round them, +1 HEART EACH!
const WAND_OUT := 16.0 # the four wands stand this far out from the table's middle past each wizard
const WAND_RING := 26.0 # and never nearer the middle than this, so round a huddle they stand in a ring
const PIP_LIFE := 1.6 # a heart on the HUD lit (gained) or flashing (given)
const PIP_FLASH := 0.12
const FLIGHT_LIFE := 0.7 # TWO OF CUPS: a heart's flight from the one who gives it to the one hit
const FLIGHT_ARC := 18.0
const CHEST := 9.0 # px over her feet where a heart leaves her and lands
const SHARED_WORD := "SHARED!"
const RACK_LIFE := 2.6 # TEN OF WANDS: a rack of her slots over each wizard
const RACK_BOX := 10
const RACK_GAP := 1
const RACK_POP := 0.07
const RACK_ICON := 8
const GLOW_LIFE := 4.0 # the HUD's spell pips past the game's own cap glow this long, filled for the first GLOW_FILL
const GLOW_FILL := 0.4
const HEAL_WORDS := "THE CUPS HEAL ALL!" # FIVE OF CUPS: its heal, large over the table
const HEAL_LIFE := 2.4
const HEAL_WAIT := 10.0 # the heal waits at most this long for the banners (a boss's fall 3 s, its slot 2.4, the respite 3)
const WAVE_LIFE := 1.8 # five cups ride the heal up and out from the boss
const WAVE_REACH := 64.0
const WAVE_RISE := 34.0
const STREAM_LIFE := 0.55 # the heal's motes from the boss to each wizard it healed
const FILL_START := 0.35 # each wizard's hearts over her fill one by one from then, FILL_EACH apart, and hold
const FILL_EACH := 0.14
const FILL_HOLD := 1.1
const FILL_STEP := 6
const CUPS_LIFE := 3.6 # FIVE OF CUPS as the run starts: five cups over the table
const CUPS_POP := 0.07
const CUPS_SPILL := 0.8 # three spill (no potions)
const CUPS_HEAL := 1.7 # two stand lit (the bosses heal)
const CUP_W := 16
const CUP_GAP := 6
const DRY_LIFE := 0.6 # a potion kept off the floor rises where it would have fallen, then bursts
const DRY_SOUND_GAP := 2.0
const FLY_WORDS := "ALL A FIFTH FASTER!" # EIGHT OF WANDS as the run starts
const FLY_LIFE := 1.5 # eight wands fly across the room once, in the card's echelon
const FLY_SLOPE := 0.12
const FLY_ROW := Vector2(-7, 5) # each wand behind and below the one before
const FLY_WAND := 24.0
const FLY_IN := 10.0
const FLY_TRAIL := 40.0
const FLY_CLEAR := 4.0
const FLY_EDGE := 6.0
const FLY_MOTE := 0.04
const BOTTOM_BAR := 13.0 # the level-and-clock pill's band at the screen's foot
const BOSS_PILL_Y := 234.0 # the pill's top while a boss's bar is up under it (ArenaHud.centre)
const PACE_WORDS := "PACE x%.1f"
const WIND_EVERY := 0.06 # EIGHT OF WANDS: a speed line behind each moving wizard this often
const WIND_LIFE := 0.2
const WIND_LEN := 8.0
const WIND_BACK := 12.0
const WIND_SPREAD := 4.0

## Words, a picture or a rack of slots over a wizard (slot), the TABLE or a SPOT; placed (dx, below, lift) as it starts.
class RfTag:
	var slot := 0
	var words := ""
	var col := Color.WHITE
	var age := 0.0
	var life := 1.0
	var delay := 0.0
	var scale := 1
	var icon: Texture2D = null
	var icon_col := Color.WHITE
	var tilt := 0.0
	var rack := false
	var spot := Vector2.ZERO # a SPOT's place; for a wizard's, where she was (if she goes)
	var dx := 0.0
	var below := false
	var lift := 0.0
	var placed := false

var arena: Arena
var under: Node2D
var over: Node2D
var clock := 0.0
var _started := false
var _waiting: Array = [] # the run's first shows before they may play: [kind, b, pos]
var _due: Array = [] # and when each plays: [clock, kind, b, pos]
var _tags: Array[RfTag] = []
var _blooms: Array = [] # [slot, feet as it joined, age]
var _panels := {} # slot -> age: an apprentice's HUD panel blooming
var _hearts: Array = [] # [slot, age]
var _wands: Array = [] # [feet as it came, slot, age]: FOUR OF WANDS's at a full table, each beside her (wand_base)
var _pips: Array = [] # [slot, heart index, age, gained]: a HUD heart lit or flashing
var _flights: Array = [] # [giver slot, hit slot, giver feet, hit feet, age, arc px]
var _healed := {} # slot -> hearts FIVE OF CUPS gave back in this batch, waiting for its wave
var _heal_waiting: Array = [] # [at, healed, waited s]
var _waves: Array = [] # [centre, age]
var _fills: Array = [] # [slot, hearts before, max hearts, age]
var _cups := -1.0 # FIVE OF CUPS's five cups' age, -1: none
var _drys: Array = [] # [pos, age]
var _dry_told := false
var _glows := {} # slot -> {pip index: age}
var _fly := -1.0 # the flight of wands' age, -1: none
var _fly_y0 := 0.0
var _fly_mote := 0.0
var _wind := 0.0
var _wind_row := 0
var _streaks: Array = [] # [pos, dir, age]
var _music_paced := false


## Builds the Reading's looks into Arena `a` (its _ready, after the HUD node): this node over the room, `under` just
## under the wizards and `over` on the HUD. Returns the node.
static func attach_reading_fx(a: Arena) -> ArenaReadingFx:
	var n := ArenaReadingFx.new()
	n.arena = a
	a.root.add_child(n)
	n.under = Node2D.new()
	a.root.add_child(n.under)
	if a.wiz_layer != null and a.wiz_layer.get_parent() == a.root:
		a.root.move_child(n.under, a.wiz_layer.get_index())
	n.under.draw.connect(n._draw_under)
	if a.hud != null:
		n.over = Node2D.new()
		a.hud.add_child(n.over)
		n.over.draw.connect(n._draw_over)
	a.set_meta(META, n)
	return n


## The Reading's looks in Arena `a`, or null when none were attached (a test's bare Arena).
static func reading_fx_of(a: Arena) -> ArenaReadingFx:
	if not a.has_meta(META):
		return null
	var n: Object = a.get_meta(META)
	return n as ArenaReadingFx if is_instance_valid(n) else null


## World.EV_READING in Arena `a` (ArenaEvents): Readings.SHOW_* `kind` with its detail `b`, at `pos`.
static func reading_event(a: Arena, pos: Vector2, kind: int, b: Variant) -> void:
	var n := reading_fx_of(a)
	if n != null:
		n.take_show(pos, kind, b)


## The run's Reading as the header has it (World.W_READING): its Readings key, "" for none.
static func shown_reading(a: Arena) -> String:
	if a.vw.size() <= World.W_READING:
		return ""
	var i := int(a.vw[World.W_READING])
	return String(Readings.ROWS[i][0]) if i >= 0 and i < Readings.ROWS.size() else ""


## NINE OF CUPS: true while seat `slot`'s hand is redrawn for free (WorldLevels.free_redraw, from the header's Reading,
## the party level and her draws): her tray's footer says so and lets a redraw through with none left.
static func free_hand_redraw(a: Arena, slot: int) -> bool:
	return WorldLevels.free_redraw(shown_reading(a), a.party_level, ArenaTray._draws(a, slot))


## The redraws' count for seat `slot`: FREE_WORD on a free hand, else how many are left (the lessons' footer, which
## writes REDRAW before its count).
static func redraw_count_word(a: Arena, slot: int) -> String:
	if free_hand_redraw(a, slot):
		return FREE_WORD
	return str(int(a.vp[slot].get("redraws", 0))) if a.vp.has(slot) else "0"


## What the tray's footer writes after seat `slot`'s redraw button in footer form `form` (ArenaLessonView.tray_form):
## today's footer (&"") spells a free hand out as FREE_REDRAW; the lessons' REDRAW form has the word, so only FREE.
static func footer_redraw_word(a: Arena, slot: int, form: StringName) -> String:
	if free_hand_redraw(a, slot) and form != Lessons.REDRAW:
		return FREE_REDRAW
	return redraw_count_word(a, slot)


## Where EIGHT OF WANDS's pace mark sits on the screen: a plate as tall as the level-and-clock pill, left of it and of
## the Seal's plate (ArenaHud.centre and _draw_party_bar place those the same way), so nothing it shares the foot
## with moves. `words` is what it says beside its two chevrons.
static func pace_rect(a: Arena, words: String) -> Rect2:
	var pw := PixelFont.text_width("LV %d" % a.party_level, 1) + 6 + PixelFont.text_width(ArenaFateView._clock(a.run_t), 1) + 8
	var left := floorf(240.0 - pw / 2.0)
	if a.seal != 0:
		left -= 3.0 + PixelFont.text_width(Seals.title(a.seal), 1) + 8
	var w := 4.0 + 7.0 + 3.0 + PixelFont.text_width(words, 1) + 4.0
	return Rect2(left - 3.0 - w, _pill_top(a), w, 12)


## The top of the level-and-clock pill (over a boss's bar while one is up): the looks keep over it.
static func _pill_top(a: Arena) -> float:
	return BOSS_PILL_Y if a.boss_f > 0.0 else G.SCREEN.y - BOTTOM_BAR


## A wizard's body standing at `feet`, as the tags and the flight keep off it (her P-tag over her in it).
static func body_rect(feet: Vector2) -> Rect2:
	return Rect2(feet.x - BODY_HALF, feet.y - BODY_UP, BODY_HALF * 2.0, BODY_UP + BODY_DOWN)


func _process(delta: float) -> void:
	step_looks(delta)


func _exit_tree() -> void:
	if _music_paced:
		_music_at(1.0)


## Ages every look by `dt` seconds of the arena, lets the run's first shows out (START_AT, one wizard after the next),
## plays FIVE OF CUPS's heal once no banner covers it, keeps EIGHT OF WANDS's flight, wind and music going and the
## floating words off the tags; then asks the three layers to redraw.
func step_looks(dt: float) -> void:
	clock += dt
	var key := shown_reading(arena)
	if not _started and clock >= START_AT and ((not _act_card_up() and not _reveal_up(key)) or clock >= START_LATEST):
		_started = true
		var nth := {}
		for w: Array in _waiting:
			var kind := int(w[0])
			_due.append([clock + int(nth.get(kind, 0)) * STAGGER, kind, w[1], w[2]])
			nth[kind] = int(nth.get(kind, 0)) + 1
		_waiting.clear()
		_start_by_header(key)
	var now: Array = []
	for d: Array in _due:
		if clock >= float(d[0]):
			now.append(d)
	if not now.is_empty():
		_due = _due.filter(func(d: Array) -> bool: return clock < float(d[0]))
		for d: Array in now:
			_play_start(int(d[1]), d[2], d[3])
	_age_tags(dt)
	for list: Array in [_blooms, _hearts, _wands, _waves, _streaks]: # their age is their last field
		for row: Array in list:
			row[row.size() - 1] = float(row[row.size() - 1]) + dt
	for pip: Array in _pips:
		pip[2] = float(pip[2]) + dt
	for slot: int in _panels.keys():
		_panels[slot] = float(_panels[slot]) + dt
		if float(_panels[slot]) >= PANEL_LIFE:
			_panels.erase(slot)
	_step_drys(dt)
	_step_flights(dt)
	_step_heals(dt)
	_step_fills(dt)
	_step_cups(dt)
	_step_fly(dt)
	_blooms = _blooms.filter(func(r: Array) -> bool: return float(r[2]) < BLOOM_LIFE)
	_hearts = _hearts.filter(func(r: Array) -> bool: return float(r[1]) < HEART_LIFE)
	_wands = _wands.filter(func(r: Array) -> bool: return float(r[2]) < FULL_LIFE)
	_pips = _pips.filter(func(r: Array) -> bool: return float(r[2]) < PIP_LIFE)
	_waves = _waves.filter(func(r: Array) -> bool: return float(r[1]) < WAVE_LIFE)
	_streaks = _streaks.filter(func(r: Array) -> bool: return float(r[2]) < WIND_LIFE)
	for slot: int in _glows.keys():
		var pips: Dictionary = _glows[slot]
		for k: int in pips.keys():
			pips[k] = float(pips[k]) + dt
			if float(pips[k]) >= GLOW_LIFE:
				pips.erase(k)
	if key == "r_wands_8":
		_blow_wind(dt)
		if not _music_paced:
			_music_paced = true
			_music_at(float(Readings.values(key).get("pace", 1.0)))
	_keep_words_off()
	queue_redraw()
	if under != null:
		under.queue_redraw()
	if over != null:
		over.queue_redraw()


## A Reading's show, from the World: the run's first ones wait for START_AT; the rest play at once.
func take_show(pos: Vector2, kind: int, b: Variant) -> void:
	var first := kind == Readings.SHOW_SPELL or kind == Readings.SHOW_JOIN or kind == Readings.SHOW_HEART \
		or (kind == Readings.SHOW_SLOTS and (b as Vector2i).y == 0)
	if first and not _started:
		_waiting.append([kind, b, pos])
		return
	if first:
		_play_start(kind, b, pos)
		return
	var feet := pos + Vector2(0, 14) # the World shows most of them 14 px over her feet, where the pick words go
	match kind:
		Readings.SHOW_SLOTS:
			var sb := b as Vector2i
			_glow(sb.x, sb.y - 1)
			_add_tag(sb.x, "SPELL %d OF %d!" % [sb.y, arena.slot_cap.x], WANDS_GOLD, TAG_LIFE, feet)
			arena.fx.ring(_feet(sb.x, feet), 2.0, 20.0, 0.4, WANDS_GOLD, 2.0)
			Sfx.play("card_flip", -4.0, 1.2, 0.2)
		Readings.SHOW_BOND:
			_give_heart(pos + Vector2(0, 6), b as Vector4)
		Readings.SHOW_HEALED:
			var hb := b as Vector2i
			_healed[hb.x] = int(_healed.get(hb.x, 0)) + hb.y
		Readings.SHOW_HEAL:
			if _heal_waiting.is_empty():
				_heal_waiting.append([pos, _healed.duplicate(), 0.0])
			else: # a phase and a death, or two phases, close together: one heal
				var h: Dictionary = _heal_waiting[0][1]
				for s: int in _healed:
					h[s] = int(h.get(s, 0)) + int(_healed[s])
			_healed.clear()
		Readings.SHOW_DRY:
			_drys.append([pos, 0.0])
			arena.fx.ring(pos - Vector2(0, 4), 2.0, 10.0, DRY_LIFE * 0.6, CUPS_BLUE, 1.0)
			if not _dry_told: # the first one says what it is
				_dry_told = true
				_add_tag(SPOT, "NO POTIONS!", CUPS_GREY, TAG_LIFE, pos - Vector2(0, 10))
		Readings.SHOW_WISH:
			_add_tag(int(b), "ARCANA ONLY!", CUPS_BLUE, TAG_LIFE, feet)
			arena.fx.sparkle(_feet(int(b), feet) - Vector2(0, 6), CUPS_BLUE, 12)
			Sfx.play("card_deal", -6.0, 1.3, 0.2)
		Readings.SHOW_FREE:
			_add_tag(int(b), "FREE REDRAW!", CUPS_BLUE, TAG_LIFE, feet)
			arena.fx.sparkle(_feet(int(b), feet) - Vector2(0, 6), CUPS_GOLD, 12)
			Sfx.play("coin", -6.0, 1.6, 0.15)


## The run's first shows, each at the wizard of its slot where she stands now (`pos` if she has gone).
func _play_start(kind: int, b: Variant, pos: Vector2) -> void:
	match kind:
		Readings.SHOW_SPELL:
			var sv := b as Vector2i
			var feet := _feet(sv.x, pos + Vector2(0, 14))
			var sp := Upgrades.spell_of(sv.y)
			var col := ArenaDrawFx._spell_color(arena, sp, sv.x)
			var cls := int(arena.vp.get(sv.x, {}).get("cls", 0))
			var t := _add_tag(sv.x, "+" + Classes.card_name(cls, sv.y) + "!", col, SPELL_LIFE, feet)
			t.icon = Still.weapon_tex(cls, sp, SPELL_ICON)
			t.icon_col = col
			t.tilt = ICON_TILT if ICON_TILTED.has(sp) and Still.weapon_icon(cls, sp) == "" else 0.0
			arena.fx.ring(feet, 2.0, 22.0, 0.45, col, 2.0)
			arena.fx.sparkle(feet - Vector2(0, 16), col, 14)
			Sfx.play("card_pick", -3.0, 1.1, 0.2)
			Sfx.play("powerup", -6.0, 1.3, 0.2)
		Readings.SHOW_JOIN:
			var slot := int(b)
			var feet := _feet(slot, pos + Vector2(0, 14))
			_blooms.append([slot, feet, 0.0])
			_panels[slot] = 0.0
			_add_tag(slot, "AN APPRENTICE JOINS!", WANDS_GOLD, JOIN_LIFE, feet)
			arena.fx.teleport(feet, G.player_fx(slot))
			arena.fx.ring(feet, 2.0, 30.0, 0.6, WANDS_GOLD, 2.0)
			arena.fx.sparkle(feet - Vector2(0, 14), WANDS_GOLD, 16)
			Sfx.play("portal", -2.0, 1.2, 0.3)
			Sfx.play("level_up", -6.0, 1.3, 0.3)
		Readings.SHOW_HEART:
			var slot := int(b)
			var feet := _feet(slot, pos + Vector2(0, 14))
			_hearts.append([slot, 0.0])
			_wands.append([feet, slot, 0.0])
			_pips.append([slot, int(arena.vp.get(slot, {}).get("max_hp", World.BASE_HEARTS)) - 1, 0.0, true])
			var words := "+%d HEART EACH!" % int(Readings.values(shown_reading(arena)).get("full_hearts", 1))
			if not _has_table_words(words):
				_add_tag(TABLE, words, HEART_RED, FULL_LIFE)
			arena.fx.ring(feet, 2.0, 18.0, 0.4, HEART_RED, 2.0)
			Sfx.play("heal", -2.0, 1.1, 0.3)
		Readings.SHOW_SLOTS:
			var slot := (b as Vector2i).x
			var feet := _feet(slot, pos + Vector2(0, 14))
			var t := _add_tag(slot, "", WANDS_GOLD, RACK_LIFE, feet)
			t.rack = true
			for k: int in range(Upgrades.SLOTS_EARLY.x, arena.slot_cap.x):
				_glow(slot, k)
			var words := "%d SPELLS, %d ARCANA!" % [arena.slot_cap.x, arena.slot_cap.y]
			if not _has_table_words(words):
				_add_tag(TABLE, words, WANDS_GOLD, RACK_LIFE)
			arena.fx.ring(feet, 2.0, 22.0, 0.45, WANDS_GOLD, 2.0)
			Sfx.play("rune_cast", -3.0, 0.9, 0.3)


## The run's first looks that come from the Reading itself, not from an event: EIGHT OF WANDS's flight of wands across
## the room and its words; TWO OF CUPS's hearts passed round the table, each wizard's to the next; FIVE OF CUPS's cups.
func _start_by_header(key: String) -> void:
	if key == "r_wands_8":
		_fly = 0.0
		_plan_flight()
		_add_tag(TABLE, FLY_WORDS, WANDS_GOLD, TAG_LIFE + 0.6)
		Sfx.play("arrow", -2.0, 0.7, 0.2)
		Sfx.play("orbit", -5.0, 1.4, 0.2)
	elif key == "r_cups_2" and _standing().size() >= 2:
		var people := _standing()
		for i: int in range(people.size()):
			var q: Dictionary = people[i]
			var next: Dictionary = people[(i + 1) % people.size()]
			_flights.append([int(q.slot), int(next.slot), q.pos, next.pos, 0.0, FLIGHT_ARC])
		_add_tag(TABLE, "HEARTS SHARED!", HEART_SHINE, TAG_LIFE + 0.4)
		Sfx.play("heal", -4.0, 1.2, 0.3)
	elif key == "r_cups_5":
		_cups = 0.0
		var spill := _add_tag(TABLE, "NO POTIONS!", CUPS_GREY, CUPS_HEAL - CUPS_SPILL - 0.05)
		spill.delay = CUPS_SPILL
		var heal := _add_tag(TABLE, "BOSSES HEAL ALL!", CUPS_GOLD, CUPS_LIFE - CUPS_HEAL)
		heal.delay = CUPS_HEAL
		Sfx.play("card_deal", -4.0, 0.9, 0.2)


# ================================================================ TAGS ===
## A tag of `words` in `col` over seat `slot` (TABLE, SPOT) for `life` s at `scale`; `spot` is a SPOT's place, or where
## a wizard's tag stays if she goes. Placed as it starts (_place).
func _add_tag(slot: int, words: String, col: Color, life: float, spot := Vector2.ZERO, scale := 1) -> RfTag:
	var t := RfTag.new()
	t.slot = slot
	t.words = words
	t.col = col
	t.life = life
	t.scale = scale
	t.spot = spot
	_tags.append(t)
	return t


func _has_table_words(words: String) -> bool:
	for t: RfTag in _tags:
		if t.slot == TABLE and t.words == words:
			return true
	return false


func _age_tags(dt: float) -> void:
	for t: RfTag in _tags:
		t.age += dt
		if not t.placed and t.age >= t.delay:
			_place(t)
		elif t.placed and t.age >= t.delay:
			if t.below:
				_back_over_head(t)
			if not t.below:
				_keep_clear_of_words(t)
				_settle(t, dt)
	_tags.assign(_tags.filter(func(t: RfTag) -> bool: return t.age < t.delay + t.life))


## A tag put under her feet goes back over her head (or a little aside) as soon as there is room there.
func _back_over_head(t: RfTag) -> void:
	var dx := t.dx
	t.below = false
	for c: float in TAG_ASIDE:
		t.dx = c
		if not _tag_hit(t).has_area():
			return
	t.dx = dx
	t.below = true


## A lifted tag comes back down TAG_SETTLE px/s while the place under it keeps off every other wizard, tag, word and
## look (so the names of two wizards who started together come back over each as they walk apart).
func _settle(t: RfTag, dt: float) -> void:
	if t.lift <= 0.0:
		return
	var was := t.lift
	t.lift = maxf(0.0, t.lift - TAG_SETTLE * dt)
	if _tag_hit(t).has_area():
		t.lift = was


## A tag that walks into a floating word, another tag or a look over the table (a heart coming, a fill row) is lifted
## over it at once (_settle lets it down slowly); a wizard's body under it does not lift it (it keeps the place it found).
## A wizard's tag that can climb no higher (TAG_LIFT_MOST, the top of the screen) goes under her feet if there is room.
func _keep_clear_of_words(t: RfTag) -> void:
	for _i: int in range(TAG_TRIES):
		var mine := tag_rect(t)
		var top := INF
		for o: RfTag in _tags:
			if o != t and o.placed and o.age >= o.delay and mine.intersects(tag_rect(o).grow(TAG_GAP)):
				top = minf(top, tag_rect(o).grow(TAG_GAP).position.y)
		for w: Array in arena.fx.texts:
			var word := Fx.word_rect(w[0], w[1], w[5]).grow(TAG_GAP)
			if mine.intersects(word):
				top = minf(top, word.position.y)
		for box: Rect2 in _table_boxes():
			if mine.intersects(box):
				top = minf(top, box.position.y - TAG_GAP)
		if top == INF:
			return
		if t.lift >= TAG_LIFT_MOST or mine.position.y <= arena.cam.y + G.HUD_H + EDGE:
			_duck_under(t)
			return
		t.lift = minf(t.lift + ceilf(mine.end.y - top), TAG_LIFT_MOST)


## A wizard's tag stuck over her goes under her feet when that place is clear (_back_over_head brings it back up).
func _duck_under(t: RfTag) -> void:
	if t.slot < 0:
		return
	var lift := t.lift
	var dx := t.dx
	t.below = true
	t.lift = 0.0
	t.dx = 0.0
	if _tag_hit(t).has_area():
		t.below = false
		t.lift = lift
		t.dx = dx


## Where tag `t` goes as it starts: over her head, a little aside, or under her feet, the first that keeps off every
## other wizard, every tag and floating word up and the looks that stand over the table; else lifted over them.
func _place(t: RfTag) -> void:
	t.placed = true
	if t.slot >= 0:
		for c: float in TAG_ASIDE:
			t.dx = c
			if not _tag_hit(t).has_area():
				return
		t.dx = 0.0
		t.below = true
		if not _tag_hit(t).has_area():
			return
		t.below = false
	for _i: int in range(TAG_TRIES):
		var hit := _tag_hit(t)
		if not hit.has_area():
			return
		t.lift += ceilf(tag_rect(t).end.y - hit.position.y + TAG_GAP)


## The first thing tag `t` would cover where it is: another wizard's body (any, for one over the table or at a spot),
## another tag, a floating word, or a look over the table (the hearts, the fill rows, the five cups). Rect2() if none.
func _tag_hit(t: RfTag) -> Rect2:
	var mine := tag_rect(t)
	for q: Dictionary in _standing():
		if int(q.slot) != t.slot:
			var body := body_rect(q.pos)
			if mine.intersects(body):
				return body
	for o: RfTag in _tags:
		if o != t and o.placed and o.age >= o.delay:
			var theirs := tag_rect(o).grow(TAG_GAP)
			if mine.intersects(theirs):
				return theirs
	for w: Array in arena.fx.texts:
		var word := Fx.word_rect(w[0], w[1], w[5]).grow(TAG_GAP)
		if mine.intersects(word):
			return word
	for box: Rect2 in _table_boxes():
		if mine.intersects(box):
			return box
	return Rect2()


## The looks over the table that tags keep off: the hearts rising, each wizard's fill row, FIVE OF CUPS's five cups.
func _table_boxes() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r: Array in _hearts:
		out.append(Rect2(_heart_at(r) - Vector2(1, 1), Vector2(12, 12)))
	for f: Array in _fills:
		out.append(_fill_rect(f).grow(1.0))
	if _cups >= 0.0:
		out.append(_cups_rect())
	return out


## The floating words keep off the tags (Fx.text lifts them over its keep_clear boxes): the arena rebuilds those each
## frame before this node steps, so the tags are added after it.
func _keep_words_off() -> void:
	if arena.fx == null:
		return
	for t: RfTag in _tags:
		if t.placed and t.age >= t.delay:
			arena.fx.keep_clear.append(tag_rect(t))


## Tag `t`'s size, px: its words (and their outline), the picture's frame over them, the rack of slots.
func tag_size(t: RfTag) -> Vector2:
	var s := Vector2.ZERO
	if t.words != "":
		s = Vector2(PixelFont.text_width(t.words, t.scale) + 2.0 * t.scale, (PixelFont.H + 2.0) * t.scale)
	if t.icon != null:
		s = Vector2(maxf(s.x, ICON_BOX), s.y + ICON_BOX + TAG_GAP)
	if t.rack:
		s = Vector2(maxf(s.x, _rack_w()), s.y + _rack_h())
	return s


## The bottom middle of tag `t` in the room as it is drawn now: over (or under) her feet where she stands, over the
## table's highest head or at its spot; risen with its age, lifted where it was placed, and kept on the screen.
func tag_foot(t: RfTag) -> Vector2:
	var size := tag_size(t)
	var at: Vector2
	if t.slot == TABLE:
		at = _table_top() + Vector2(t.dx, -TAG_HEAD)
	elif t.slot == SPOT:
		at = t.spot + Vector2(t.dx, 0.0)
	elif t.below:
		at = _feet(t.slot, t.spot) + Vector2(t.dx, TAG_FOOT + size.y)
	else:
		at = _feet(t.slot, t.spot) + Vector2(t.dx, -TAG_HEAD)
	if not t.below:
		at.y -= t.lift + TAG_RISE * clampf((t.age - t.delay) / t.life, 0.0, 1.0)
	var cam := arena.cam
	at.x = clampf(at.x, cam.x + EDGE + size.x / 2.0, cam.x + G.SCREEN.x - EDGE - size.x / 2.0)
	at.y = clampf(at.y, cam.y + G.HUD_H + EDGE + size.y, cam.y + _pill_top(arena) - EDGE)
	return at.floor()


## Tag `t`'s box in the room as it is drawn now.
func tag_rect(t: RfTag) -> Rect2:
	var s := tag_size(t)
	var f := tag_foot(t)
	return Rect2(f.x - floorf(s.x / 2.0), f.y - s.y, s.x, s.y)


# ========================================================= THE RULES ===
## TWO OF CUPS: a heart leaves the wizard who holds the most (`feet`) for the one hit: SHARED! over her (at the screen's
## edge toward her when she is off it), a burst in her colour, her lost heart flashing on her HUD, and the heart's
## flight on a thread in her colour (_draw_flight).
func _give_heart(feet: Vector2, v: Vector4) -> void:
	var giver := int(v.z)
	var f: Array = [giver, int(v.w), feet, Vector2(v.x, v.y) + Vector2(0, 6), 0.0, FLIGHT_ARC]
	_flights.append(f)
	var from := flight_from(f)
	var col := flight_color(f)
	if _on_view(_feet(giver, feet) + Vector2(0, -CHEST)):
		_add_tag(giver, SHARED_WORD, HEART_SHINE, TAG_LIFE, feet)
		arena.fx.burst(from, 12, 70.0, 0.4, 1.0, Color.WHITE, col, true)
		arena.fx.ring(from, 2.0, 14.0, 0.3, col, 2.0)
	else:
		_add_tag(SPOT, SHARED_WORD, HEART_SHINE, TAG_LIFE, from + Vector2(0, -12))
	var lost := int(arena.vp.get(giver, {}).get("hp", 0))
	for pip: Array in _pips: # a hit of more hearts: the next heart along
		if int(pip[0]) == giver and not bool(pip[3]) and float(pip[2]) == 0.0:
			lost += 1
	_pips.append([giver, lost, 0.0, false])
	Sfx.play("heal", -8.0, 1.6, 0.15)
	Sfx.play("card_flip", -8.0, 1.5, 0.15)


## Where heart flight `f` leaves from in the room: the giver's chest, or where the line from the one hit to her leaves
## the screen when she is off it.
func flight_from(f: Array) -> Vector2:
	var g := _feet(int(f[0]), f[2]) + Vector2(0, -CHEST)
	return _onto_view(g, _feet(int(f[1]), f[3]) + Vector2(0, -CHEST))


## The colour of flight `f`'s thread and the heart's rim: the giver's.
func flight_color(f: Array) -> Color:
	return G.player_fx(int(f[0]))


func _step_flights(dt: float) -> void:
	for f: Array in _flights:
		var was := float(f[4])
		f[4] = was + dt
		if was < FLIGHT_LIFE and float(f[4]) >= FLIGHT_LIFE:
			_heart_lands(f)
	_flights = _flights.filter(func(r: Array) -> bool: return float(r[4]) < FLIGHT_LIFE)


## A heart from TWO OF CUPS reaches the one who was hit and breaks on the blow: a ring in the giver's colour, shards.
func _heart_lands(f: Array) -> void:
	var at := _feet(int(f[1]), f[3]) + Vector2(0, -CHEST)
	var col := flight_color(f)
	arena.fx.flash(at, 8.0, HEART_RED, 0.12)
	arena.fx.ring(at, 2.0, 16.0, 0.3, col, 2.0)
	arena.fx.burst(at, 8, 60.0, 0.35, 1.0, HEART_SHINE, HEART_RED, true, 80.0)


## FIVE OF CUPS's heals wait while a banner is up or queued (a boss's fall and those behind it), HEAL_WAIT s at most,
## then play.
func _step_heals(dt: float) -> void:
	if _heal_waiting.is_empty():
		return
	for h: Array in _heal_waiting:
		h[2] = float(h[2]) + dt
	if _banner_up() and float(_heal_waiting[0][2]) < HEAL_WAIT:
		return
	var h0: Array = _heal_waiting.pop_front()
	_play_heal(h0[0], h0[1])


## FIVE OF CUPS heals the table from the boss at `at` (or the table's middle when the boss is off the screen):
## THE CUPS HEAL ALL! large over the table, a wave of light with five cups riding it up and out, motes to each wizard
## it healed and her hearts filling over her one by one (`healed`: slot -> hearts given back; a wizard already full
## shines once), each also lit on the HUD.
func _play_heal(at: Vector2, healed: Dictionary) -> void:
	var centre := at if _on_view(at) else _table_top() + Vector2(0, -10)
	_waves.append([centre, 0.0])
	arena.fx.flash(centre, 30.0, CUPS_BLUE, 0.25)
	arena.fx.ring(centre, 6.0, 160.0, 1.0, CUPS_BLUE, 3.0)
	arena.fx.ring(centre, 2.0, 120.0, 0.8, Color.WHITE, 2.0)
	arena.fx.burst(centre, 24, 140.0, 0.9, 2.0, Color.WHITE, CUPS_BLUE, true)
	for q: Dictionary in _standing():
		var slot := int(q.slot)
		var most := int(q.get("max_hp", World.BASE_HEARTS))
		var n := clampi(int(healed.get(slot, 0)), 0, most)
		_fills.append([slot, most - n, most, 0.0])
		if n <= 0:
			continue
		var to := (q.pos as Vector2) + Vector2(0, -CHEST)
		for i: int in range(10):
			var life := STREAM_LIFE * arena._fx_rng.randf_range(0.6, 1.0)
			arena.fx.spawn(centre, (to - centre) / life, life, 1.0, Color.WHITE, CUPS_BLUE, true, 0.0)
	_add_tag(TABLE, HEAL_WORDS, CUPS_BLUE, HEAL_LIFE, Vector2.ZERO, 2)
	Sfx.play("heal", 0.0, 0.9, 0.3)
	Sfx.play("wave_clear", -3.0, 1.2, 0.3)


## Each fill row's hearts pop in one by one (a sparkle and a rising note each); a row goes once it has held.
func _step_fills(dt: float) -> void:
	for f: Array in _fills:
		var was := float(f[3])
		f[3] = was + dt
		for j: int in range(int(f[1]), int(f[2])):
			var t := FILL_START + (j - int(f[1])) * FILL_EACH
			if was < t and float(f[3]) >= t:
				arena.fx.sparkle(_fill_rect(f).position + Vector2(j * FILL_STEP + 2, 2), CUPS_BLUE, 6)
				Sfx.play("pickup", -9.0, 1.2 + 0.08 * (j - int(f[1])), 0.04)
	_fills = _fills.filter(func(f: Array) -> bool: return float(f[3]) < _fill_life(f))


func _fill_life(f: Array) -> float:
	return FILL_START + (int(f[2]) - int(f[1])) * FILL_EACH + FILL_HOLD


## A fill row's box in the room: her hearts in a row over her head, over her P-tag.
func _fill_rect(f: Array) -> Rect2:
	var most := int(f[2])
	var feet := _feet(int(f[0]), Vector2.ZERO)
	var w := float(most * FILL_STEP - 1)
	return Rect2(Vector2(feet.x - floorf(w / 2.0), feet.y - TAG_HEAD - 5.0).floor(), Vector2(w, 5))


## FIVE OF CUPS's cups as the run starts: three spill at CUPS_SPILL (a splash of water each), two are lit at CUPS_HEAL.
func _step_cups(dt: float) -> void:
	if _cups < 0.0:
		return
	var was := _cups
	_cups += dt
	var r := _cups_rect()
	for i: int in range(5):
		var at := r.position + Vector2(i * (CUP_W + CUP_GAP) + CUP_W / 2.0, CUP_W / 2.0)
		if i % 2 == 0 and was < CUPS_SPILL and _cups >= CUPS_SPILL:
			arena.fx.burst(at + Vector2(6, 2), 8, 50.0, 0.5, 1.0, Color.WHITE, CUPS_BLUE, true, 160.0)
		if i % 2 == 1 and was < CUPS_HEAL and _cups >= CUPS_HEAL:
			arena.fx.ring(at, 2.0, 14.0, 0.4, CUPS_GOLD, 2.0)
			arena.fx.sparkle(at, CUPS_GOLD, 8)
	if was < CUPS_SPILL and _cups >= CUPS_SPILL:
		Sfx.play("slime", -6.0, 1.5, 0.2)
	if was < CUPS_HEAL and _cups >= CUPS_HEAL:
		Sfx.play("heal", -4.0, 1.2, 0.2)
	if _cups >= CUPS_LIFE:
		_cups = -1.0


## FIVE OF CUPS's five cups in a row over the table's highest head.
func _cups_rect() -> Rect2:
	var w := 5.0 * CUP_W + 4.0 * CUP_GAP
	var top := _table_top()
	return Rect2(Vector2(top.x - floorf(w / 2.0), top.y - TAG_HEAD - CUP_W).floor(), Vector2(w, CUP_W))


func _step_drys(dt: float) -> void:
	for r: Array in _drys:
		var was := float(r[1])
		r[1] = was + dt
		if was < DRY_LIFE and float(r[1]) >= DRY_LIFE:
			_potion_bursts(r[0])
	_drys = _drys.filter(func(r: Array) -> bool: return float(r[1]) < DRY_LIFE)


## FIVE OF CUPS: the potion that rose where one would have fallen bursts into water and is gone.
func _potion_bursts(pos: Vector2) -> void:
	arena.fx.burst(pos - Vector2(0, 8), 9, 60.0, 0.45, 1.0, Color.WHITE, CUPS_BLUE, true, 160.0)
	arena.fx.flash(pos - Vector2(0, 8), 5.0, CUPS_BLUE, 0.08)
	Sfx.play("candle", -12.0, 1.7, DRY_SOUND_GAP)


func _glow(slot: int, pip: int) -> void:
	if pip < 0:
		return
	if not _glows.has(slot):
		_glows[slot] = {}
	(_glows[slot] as Dictionary)[pip] = 0.0


## EIGHT OF WANDS's flight: the band it crosses the room in, the one that keeps every wand clearest of the wizards.
func _plan_flight() -> void:
	var best := INF
	var y := G.HUD_H + FLY_EDGE
	var last := G.SCREEN.y - BOTTOM_BAR - FLY_EDGE - FLY_ROW.y * 7.0 - FLY_SLOPE * _fly_travel()
	_fly_y0 = y
	while y <= last:
		var score := _fly_score(y)
		if score < best:
			best = score
			_fly_y0 = y
		y += 2.0


## How badly the flight from `y0` passes the wizards: a thousand for each wand crossing one, less the room it keeps.
func _fly_score(y0: float) -> float:
	var crossings := 0
	var room := 60.0
	for q: Dictionary in _standing():
		var body := body_rect((q.pos as Vector2) - arena.cam).grow(FLY_CLEAR)
		if not ArenaDrawWorld.PLAY_WINDOW.grow(BODY_UP).intersects(body):
			continue
		for k: int in range(8):
			var base := _fly_base(k, y0)
			var y_l := base.y + FLY_SLOPE * (body.position.x - base.x)
			var y_r := base.y + FLY_SLOPE * (body.end.x - base.x)
			if maxf(y_l, y_r) >= body.position.y and minf(y_l, y_r) <= body.end.y:
				crossings += 1
			else:
				room = minf(room, minf(absf(y_l - body.position.y), absf(y_r - body.end.y)))
	return crossings * 1000.0 - room


## Where wand `k` of the eight starts its flight from `y0`, its tip on the screen.
func _fly_base(k: int, y0: float) -> Vector2:
	return Vector2(-FLY_IN + FLY_ROW.x * k, y0 + FLY_ROW.y * k)


## How far the first wand's tip goes across the screen, px: in from the left until the last wand is out on the right.
func _fly_travel() -> float:
	return G.SCREEN.x + FLY_IN * 2.0 - FLY_ROW.x * 7.0 + FLY_WAND


## The eight wands' tips on the screen `age` s into the flight.
func fly_tips(age: float) -> Array[Vector2]:
	var vx := _fly_travel() / FLY_LIFE
	var out: Array[Vector2] = []
	for k: int in range(8):
		out.append(_fly_base(k, _fly_y0) + Vector2(vx, vx * FLY_SLOPE) * age)
	return out


func _step_fly(dt: float) -> void:
	if _fly < 0.0:
		return
	_fly_mote += dt
	var dir := Vector2(1.0, FLY_SLOPE).normalized()
	while _fly_mote >= FLY_MOTE:
		_fly_mote -= FLY_MOTE
		for tip: Vector2 in fly_tips(_fly):
			var tail := tip + arena.cam - dir * FLY_WAND
			arena.fx.spawn(tail, -dir * 30.0 + Vector2(0, arena._fx_rng.randf_range(-8.0, 8.0)), 0.35, 1.0, WANDS_LIGHT,
				WANDS_GOLD, true, 2.0)
	_fly = _fly + dt if _fly + dt < FLY_LIFE else -1.0


## EIGHT OF WANDS's speed lines: three short pale lines in turn behind every wizard on the move, along her way.
func _blow_wind(dt: float) -> void:
	_wind += dt
	while _wind >= WIND_EVERY:
		_wind -= WIND_EVERY
		_wind_row = (_wind_row + 1) % 3
		for q: Dictionary in arena.vp.values():
			var ghosts: Array = q.get("ghosts", [])
			if not q.get("moving", false) or not q.get("alive", false) or ghosts.size() < 5:
				continue
			var way: Vector2 = (q.pos as Vector2) - (ghosts[4] as Vector2)
			if way.length() < 1.0:
				continue
			var dir := way.normalized()
			var side := Vector2(-dir.y, dir.x)
			var at := (q.pos as Vector2) + Vector2(0, -10) + side * (_wind_row - 1) * WIND_SPREAD - dir * WIND_BACK
			_streaks.append([at, dir, 0.0])


## EIGHT OF WANDS plays the music at the run's pace: Sfx's one player on its Music bus (Sfx has no call for its pitch).
static func _music_at(pitch: float) -> void:
	for c: Node in Sfx.get_children():
		if c is AudioStreamPlayer and (c as AudioStreamPlayer).bus == Sfx.BUS_MUSIC:
			(c as AudioStreamPlayer).pitch_scale = pitch


## True while the act's card (ArenaFateView._act_card: ACT I as the run starts) is up or waiting to come.
func _act_card_up() -> bool:
	if arena.banner.t > 0.0 and String(arena.banner.act) != "":
		return true
	for b: Dictionary in arena._banner_queue:
		if String(b.get("act", "")) != "":
			return true
	return false


## True while R3's reveal of the Reading `key` (ArenaHud.reveal_t: from the act card's going) is on the screen, its pop,
## hold and flight; false with no Reading.
func _reveal_up(key: String) -> bool:
	if key == "":
		return false
	var t := ArenaHud.reveal_t(arena)
	return t >= 0.0 and t < ArenaHud.REVEAL_POP + ArenaHud.REVEAL_HOLD + ArenaHud.REVEAL_FLY


## True while a banner is up or waiting (a boss's fall, a minute's): FIVE OF CUPS's heal waits for it.
func _banner_up() -> bool:
	return arena.banner.t > 0.0 or not arena._banner_queue.is_empty()


## The wizards standing in the run (the arena's view of them).
func _standing() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for q: Dictionary in arena.vp.values():
		if q.get("alive", false):
			out.append(q)
	return out


## Where seat `slot` stands (her feet), or `fallback` if she has gone.
func _feet(slot: int, fallback: Vector2) -> Vector2:
	if not arena.vp.has(slot):
		return fallback
	return arena.vp[slot].pos as Vector2


## The middle of the standing table's feet (the screen's middle when nobody stands).
func _table_feet() -> Vector2:
	var people := _standing()
	if people.is_empty():
		return arena.cam + G.SCREEN / 2.0
	var c := Vector2.ZERO
	for q: Dictionary in people:
		c += q.pos as Vector2
	return c / float(people.size())


## The point over the table where its looks stand: the table's middle across, the highest wizard's feet down.
func _table_top() -> Vector2:
	var people := _standing()
	if people.is_empty():
		return arena.cam + G.SCREEN / 2.0
	var top := INF
	for q: Dictionary in people:
		top = minf(top, (q.pos as Vector2).y)
	return Vector2(_table_feet().x, top)


## True when room point `p` is inside the screen's play window, off the HUD (ArenaHud.arrow_view).
func _on_view(p: Vector2) -> bool:
	return ArenaHud.arrow_view().has_point(p - arena.cam)


## Room point `p`, or, when it is off the screen, where the line to it from `toward` (on the screen) leaves the screen.
func _onto_view(p: Vector2, toward: Vector2) -> Vector2:
	var view := ArenaHud.arrow_view()
	var sp := p - arena.cam
	if view.has_point(sp):
		return p
	var st := toward - arena.cam
	if not view.has_point(st):
		return Vector2(clampf(sp.x, view.position.x, view.end.x - 1.0), clampf(sp.y, view.position.y, view.end.y - 1.0)) + arena.cam
	var d := sp - st
	var k := 1.0
	if d.x > 0.0:
		k = minf(k, (view.end.x - 1.0 - st.x) / d.x)
	elif d.x < 0.0:
		k = minf(k, (view.position.x - st.x) / d.x)
	if d.y > 0.0:
		k = minf(k, (view.end.y - 1.0 - st.y) / d.y)
	elif d.y < 0.0:
		k = minf(k, (view.position.y - st.y) / d.y)
	return st + d * maxf(k, 0.0) + arena.cam


## Where FOUR OF WANDS's bloom stands: round the apprentice's feet wherever she is (where she joined, if she goes).
func bloom_feet(r: Array) -> Vector2:
	return _feet(int(r[0]), r[1]).floor()


## A full table's heart over seat `r[0]`, rising with its age.
func _heart_at(r: Array) -> Vector2:
	var k := float(r[1]) / HEART_LIFE
	return (_feet(int(r[0]), Vector2.ZERO) + Vector2(-5, -TAG_HEAD - 12 - 6 * k)).floor()


## Where heart `h` of seat `slot` (of `most`) is on her HUD panel (ArenaHud.vitals lays them out this way).
static func _hud_heart(slot: int, h: int, most: int) -> Vector2:
	var step := 7.0 if most <= World.BASE_HEARTS else 35.0 / most
	return Vector2(ArenaHud.PANEL_X[slot] + ArenaHud.PANEL_PAD + floorf(h * step), 10)


# ================================================================ DRAW ===
func _draw() -> void:
	for r: Array in _blooms:
		_draw_bloom(r)
	_draw_full_table()
	for r: Array in _hearts:
		var k := float(r[1]) / HEART_LIFE
		ArenaReadingGlyphs.heart(self, _heart_at(r), 2, Color(HEART_RED, 1.0 - k * k))
	for r: Array in _drys:
		var k := clampf(float(r[1]) / DRY_LIFE, 0.0, 1.0)
		Sprites.draw_at(self, "potion", ((r[0] as Vector2) - Vector2(0, roundf(6.0 * k))).floor(), false, k > 0.8)
	for s: Array in _streaks:
		var k := float(s[2]) / WIND_LIFE
		var a: Vector2 = s[0]
		draw_line(a, a - (s[1] as Vector2) * WIND_LEN * (1.0 - 0.4 * k), Color(WANDS_LIGHT, 0.6 * (1.0 - k)), 1.0)
	for r: Array in _waves:
		_draw_wave(r[0], float(r[1]))
	if _cups >= 0.0:
		_draw_cups()
	for f: Array in _fills:
		_draw_fill(f)
	for f: Array in _flights:
		_draw_flight(f)
	for t: RfTag in _tags:
		if t.placed and t.age >= t.delay:
			_draw_tag(t)


## A tag: its picture in a slot's frame (white for its first moment), its rack of slots, its words in the arena's pop;
## fading for the last TAG_FADE of its life.
func _draw_tag(t: RfTag) -> void:
	var r := tag_rect(t)
	var age := t.age - t.delay
	var alpha := clampf((t.life - age) / (t.life * TAG_FADE), 0.0, 1.0)
	var mid := r.position.x + floorf(r.size.x / 2.0)
	var y := r.position.y
	if t.icon != null:
		var box := Rect2(Vector2(mid - ICON_BOX / 2.0, y), Vector2(ICON_BOX, ICON_BOX))
		draw_rect(box.grow(1.0), Color(Occult.INK, alpha))
		ArenaReadingGlyphs.box(self, box, Color(t.icon_col, alpha), Color(Occult.INK, 0.92 * alpha))
		if t.tilt != 0.0:
			draw_set_transform(box.get_center(), t.tilt, Vector2.ONE)
			draw_texture(t.icon, -Vector2(SPELL_ICON, SPELL_ICON) / 2.0, Color(1, 1, 1, alpha))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_texture(t.icon, box.position + Vector2(2, 2), Color(1, 1, 1, alpha))
		if age < ICON_FLASH:
			draw_rect(box, Color(1, 1, 1, 0.85 * (1.0 - age / ICON_FLASH)))
		y += ICON_BOX + TAG_GAP
	if t.rack:
		_draw_rack(t, mid, y, age, alpha)
		y += _rack_h()
	if t.words != "":
		ArenaReadingGlyphs.pop_words(self, t.words, mid, y, t.scale, Color(t.col, alpha), age, ArenaEvents.POP_LIFE)


func _rack_w() -> float:
	return float(maxi(arena.slot_cap.x, 1) * (RACK_BOX + RACK_GAP) - RACK_GAP)


func _rack_h() -> float:
	return float(RACK_BOX * 2 + RACK_GAP)


## TEN OF WANDS's rack over a wizard: her spell slots in a row (hers filled with their pictures, those past the game's
## own cap glowing gold), her arcana slots under them (one the burden takes struck through); each pops in turn.
func _draw_rack(t: RfTag, mid: float, top: float, age: float, alpha: float) -> void:
	var p: Dictionary = arena.vp.get(t.slot, {})
	var spells: Array = p.get("spells", [])
	var n_sp := arena.slot_cap.x
	var x0 := mid - floorf(_rack_w() / 2.0)
	var pulse := 0.65 + 0.35 * sin(clock * 9.0)
	for k: int in range(n_sp):
		var shown := age - k * RACK_POP
		if shown < 0.0:
			continue
		var r := Rect2(x0 + k * (RACK_BOX + RACK_GAP), top, RACK_BOX, RACK_BOX)
		var extra := k >= Upgrades.SLOTS_EARLY.x
		ArenaReadingGlyphs.box(self, r, Color(WANDS_GOLD, alpha * pulse) if extra else Color("8a7aa8", alpha), Color(Occult.INK, 0.92 * alpha))
		if k < spells.size():
			var sp := Upgrades.spell_of(int(spells[k][0]))
			var tex := Still.weapon_tex(int(p.get("cls", 0)), sp, RACK_ICON) if sp >= 0 else null
			if tex != null:
				draw_texture(tex, r.position + Vector2(1, 1), Color(1, 1, 1, alpha))
		if shown < ICON_FLASH:
			draw_rect(r, Color(1, 1, 1, 0.9 * alpha))
	var n_pa := maxi(Upgrades.SLOTS_EARLY.y, arena.slot_cap.y)
	var xa := mid - floorf((n_pa * (RACK_BOX + RACK_GAP) - RACK_GAP) / 2.0)
	for k: int in range(n_pa):
		var shown := age - (n_sp + k) * RACK_POP
		if shown < 0.0:
			continue
		var r := Rect2(xa + k * (RACK_BOX + RACK_GAP), top + RACK_BOX + RACK_GAP, RACK_BOX, RACK_BOX)
		var lost := k >= arena.slot_cap.y
		ArenaReadingGlyphs.box(self, r, Color("5a4f70" if lost else "ffd94d", alpha), Color(Occult.INK, 0.92 * alpha))
		if lost:
			for d: int in range(RACK_BOX):
				draw_rect(Rect2(r.position + Vector2(d, d), Vector2.ONE), Color(HEART_RED, alpha))
		if shown < ICON_FLASH:
			draw_rect(r, Color(1, 1, 1, 0.9 * alpha))


## FOUR OF WANDS: four wands spring up round the apprentice, a garland strung between the back two (the card's bower).
func _draw_bloom(r: Array) -> void:
	var feet := bloom_feet(r)
	var age := float(r[2])
	var grow := clampf(age / BLOOM_GROW, 0.0, 1.0)
	var fade := clampf((BLOOM_LIFE - age) / 0.5, 0.0, 1.0)
	var h := roundf(15.0 * grow)
	var spots: Array[Vector2] = [Vector2(-13, -6), Vector2(13, -6), Vector2(-15, 5), Vector2(15, 5)]
	for s: Vector2 in spots:
		ArenaReadingGlyphs.wand(self, feet + s, Vector2(0, -1), h, fade)
	if grow < 1.0:
		return
	_draw_garland(feet + spots[0] + Vector2(0, -h), feet + spots[1] + Vector2(0, -h), 4.0, fade)


## Where full table wand `w` stands: beside its wizard, WAND_OUT px past her out from the table's middle and at least
## WAND_RING from it (round a huddle, a ring; a wizard at the very middle has her seat's quarter), so the garland round
## the four keeps outside them.
func wand_base(w: Array) -> Vector2:
	var centre := _table_feet()
	var out := _feet(int(w[1]), w[0]) - centre
	var dir := out.normalized() if out.length() > 0.5 else Vector2.RIGHT.rotated(TAU * int(w[1]) / 4.0)
	return (centre + dir * maxf(out.length() + WAND_OUT, WAND_RING)).floor()


## FOUR OF WANDS at a full table: a wand by each of the four, out from the table's middle, and the garland strung
## round them from wand to wand.
func _draw_full_table() -> void:
	if _wands.is_empty():
		return
	var centre := _table_feet()
	var round_table := _wands.duplicate()
	round_table.sort_custom(func(a: Array, b: Array) -> bool: return (wand_base(a) - centre).angle() < (wand_base(b) - centre).angle())
	var tops: Array[Vector2] = []
	var grown := true
	var fade := 1.0
	for w: Array in round_table:
		var age := float(w[2])
		var grow := clampf(age / BLOOM_GROW, 0.0, 1.0)
		grown = grown and grow >= 1.0
		var f := clampf((FULL_LIFE - age) / 0.5, 0.0, 1.0)
		fade = minf(fade, f)
		var base := wand_base(w)
		var h := roundf(18.0 * grow)
		ArenaReadingGlyphs.wand(self, base, Vector2(0, -1), h, f)
		tops.append(base + Vector2(0, -h))
	if not grown or tops.size() < 4:
		return
	for i: int in range(tops.size()):
		_draw_garland(tops[i], tops[(i + 1) % tops.size()], 6.0, fade)


## A garland of leaves with a rose every third, sagging `sag` px between `a` and `b`.
func _draw_garland(a: Vector2, b: Vector2, sag: float, fade: float) -> void:
	var n := maxi(int(a.distance_to(b) / 2.0), 2)
	for i: int in range(1, n):
		var t := float(i) / n
		var at := a.lerp(b, t) + Vector2(0, roundf(sin(t * PI) * sag))
		draw_rect(Rect2(at.floor(), Vector2.ONE * (2.0 if i % 3 == 0 else 1.0)), Color(WANDS_ROSE if i % 3 == 0 else WANDS_LEAF, fade))


## TWO OF CUPS: the heart leaves the one who gave it (lit white as it goes, rimmed in her colour) and arcs to the one
## hit on a thread in her colour; a faint line ahead shows where it goes.
func _draw_flight(f: Array) -> void:
	var k := clampf(float(f[4]) / FLIGHT_LIFE, 0.0, 1.0)
	var from := flight_from(f)
	var to := _feet(int(f[1]), f[3]) + Vector2(0, -CHEST)
	var col := flight_color(f)
	var arc := float(f[5])
	var e := k * k * (3.0 - 2.0 * k)
	var ahead := PackedVector2Array()
	var behind := PackedVector2Array()
	for j: int in range(13):
		var kj := float(j) / 12.0
		var p := from.lerp(to, kj) - Vector2(0, arc * sin(kj * PI))
		if kj <= e:
			behind.append(p)
		else:
			ahead.append(p)
	var at := from.lerp(to, e) - Vector2(0, arc * sin(e * PI))
	behind.append(at)
	if ahead.size() >= 1:
		ahead.insert(0, at)
	if ahead.size() >= 2:
		draw_polyline(ahead, Color(col, 0.35 * (1.0 - k)), 1.0)
	if behind.size() >= 2:
		draw_polyline(behind, Color(Occult.INK, 0.8), 4.0)
		draw_polyline(behind, Color(col, 0.95), 2.0)
		draw_polyline(behind, Color(HEART_SHINE, 0.7), 1.0)
	var c := HEART_RED.lerp(Color.WHITE, clampf(1.0 - k / 0.2, 0.0, 1.0))
	ArenaReadingGlyphs.heart(self, at.floor() - Vector2(5, 5), 2, c, col)


## FIVE OF CUPS: five cups, lit in the Cups' blue, ride the heal up and out from its middle, turning as they go.
func _draw_wave(centre: Vector2, age: float) -> void:
	var k := clampf(age / WAVE_LIFE, 0.0, 1.0)
	var e := 1.0 - (1.0 - k) * (1.0 - k)
	var fade := clampf((WAVE_LIFE - age) / 0.5, 0.0, 1.0)
	for i: int in range(5):
		var ang := TAU * i / 5.0 + age * 1.4 - PI / 2.0
		var at := centre + Vector2(cos(ang), sin(ang) * 0.55) * (12.0 + WAVE_REACH * e) - Vector2(0, WAVE_RISE * e)
		ArenaReadingGlyphs.chalice(self, (at - Vector2(7, 7)).floor(), 2, fade, CUPS_BLUE)


## FIVE OF CUPS as the run starts: five cups pop in over the table; three tip and spill, two stand lit in gold.
func _draw_cups() -> void:
	var r := _cups_rect()
	var fade := clampf((CUPS_LIFE - _cups) / 0.4, 0.0, 1.0)
	for i: int in range(5):
		var shown := _cups - i * CUPS_POP
		if shown < 0.0:
			continue
		var at := r.position + Vector2(i * (CUP_W + CUP_GAP) + 1, 1)
		var spilled := i % 2 == 0 and _cups >= CUPS_SPILL
		var lit := i % 2 == 1 and _cups >= CUPS_HEAL
		ArenaReadingGlyphs.chalice(self, at, 2, fade * (0.7 if spilled else 1.0), CUPS_GOLD if lit else Occult.INK, spilled)
		if shown < ICON_FLASH:
			draw_rect(Rect2(at, Vector2(14, 14)), Color(1, 1, 1, 0.8 * fade))


## FIVE OF CUPS: a wizard's hearts in a row over her: those she had in red, those the heal gave back popping in one by
## one from dark to white to red; a wizard already full shines once.
func _draw_fill(f: Array) -> void:
	var r := _fill_rect(f)
	var age := float(f[3])
	var before := int(f[1])
	var fade := clampf((_fill_life(f) - age) / 0.4, 0.0, 1.0)
	for j: int in range(int(f[2])):
		var pop := FILL_START + (j - before) * FILL_EACH if j >= before else FILL_START
		var c := HEART_RED
		if j >= before and age < pop:
			c = HEART_DARK
		elif age < pop + PIP_FLASH:
			c = Color.WHITE
		ArenaReadingGlyphs.heart(self, r.position + Vector2(j * FILL_STEP, 0), 1, Color(c, fade))


## EIGHT OF WANDS's flight, under the wizards: eight wands in the card's echelon, gold streaming behind each.
func _draw_under() -> void:
	if _fly < 0.0:
		return
	var dir := Vector2(1.0, FLY_SLOPE).normalized()
	for tip_s: Vector2 in fly_tips(_fly):
		var tip := (tip_s + arena.cam).floor()
		var tail := tip - dir * FLY_WAND
		for s: int in range(4):
			var a := tail - dir * (FLY_TRAIL * s / 4.0)
			var b := tail - dir * (FLY_TRAIL * (s + 1) / 4.0)
			under.draw_line(a, b, Color(WANDS_GOLD, 0.4 * (1.0 - s / 4.0)), 3.0)
		under.draw_line(tail, tail - dir * FLY_TRAIL * 0.5, Color(WANDS_LIGHT, 0.7), 1.0)
		ArenaReadingGlyphs.wand(under, tail, dir, FLY_WAND, 1.0)


## The HUD's part: EIGHT OF WANDS's pace mark beside the clock, TEN OF WANDS's glowing pips, an apprentice's panel
## blooming, the HUD hearts the Readings light or take, and the edge mark of a giver off the screen. Nothing over the
## pause or the results.
func _draw_over() -> void:
	if arena.game_over or arena.paused:
		return
	var key := shown_reading(arena)
	if key == "r_wands_8":
		_draw_pace(float(Readings.values(key).get("pace", 1.0)))
	for slot: int in _glows.keys():
		_draw_glows(slot, _glows[slot])
	for slot: int in _panels.keys():
		_draw_panel(slot, float(_panels[slot]))
	for pip: Array in _pips:
		_draw_pip(int(pip[0]), int(pip[1]), float(pip[2]), bool(pip[3]))
	for f: Array in _fills:
		for j: int in range(int(f[1]), int(f[2])):
			var t := float(f[3]) - FILL_START - (j - int(f[1])) * FILL_EACH
			if t >= 0.0 and t < PIP_LIFE:
				_draw_pip(int(f[0]), j, t, true, CUPS_BLUE)
	for f: Array in _flights:
		var g := _feet(int(f[0]), f[2]) + Vector2(0, -CHEST)
		if not _on_view(g):
			var at := flight_from(f) - arena.cam
			var pulse := 0.6 + 0.4 * sin(clock * 12.0)
			ArenaReadingGlyphs.heart(over, at.floor() - Vector2(5, 5), 2, Color(HEART_RED, pulse), flight_color(f))


## EIGHT OF WANDS's mark: a plate beside the clock, two bright chevrons lit in turn at the run's pace, and PACE x1.2.
## This layer is drawn over the HUD's, so R3's reveal dims the plate here as it dims the clock beside it (reveal_dim).
func _draw_pace(pace: float) -> void:
	var dark := Color("0b0716")
	var words := PACE_WORDS % pace
	var r := pace_rect(arena, words)
	over.draw_rect(r, Color(dark, 0.92))
	over.draw_rect(Rect2(r.position.x, r.position.y - 1, r.size.x, 1), Color("2f2450"))
	var lit := int(clock * 4.0 * pace) % 3
	for c: int in range(2):
		ArenaReadingGlyphs.chevron(over, r.position + Vector2(4 + 4 * c, 3), WANDS_LIGHT if lit == c else WANDS_GOLD)
	PixelFont.draw(over, words, r.position + Vector2(4 + 7 + 3, 3), 1, WANDS_GOLD, dark)
	var dim := ArenaHud.reveal_dim(arena)
	if dim > 0.0:
		over.draw_rect(Rect2(r.position.x, r.position.y - 1, r.size.x, r.size.y + 1), Color(dark, dim))


## TEN OF WANDS's pips: each spell pip of `slot`'s HUD panel past the game's own cap filled gold, then framed in gold,
## pulsing and fading (ArenaHud.build lays the pips out this way).
func _draw_glows(slot: int, pips: Dictionary) -> void:
	var p: Dictionary = arena.vp.get(slot, {})
	if p.is_empty():
		return
	var cap: Vector2i = arena.slot_cap
	var n_sp := clampi(maxi((p.get("spells", []) as Array).size(), cap.x), 1, World.P_SLOTS)
	var n_pa := clampi(maxi((p.get("passives", []) as Array).size(), cap.y), 0, World.P_SLOTS)
	var step := 9.0 if maxi(n_sp, n_pa) <= 4 else 7.0
	for k: int in pips.keys():
		var age := float(pips[k])
		var fade := 1.0 - age / GLOW_LIFE
		var pulse := 0.6 + 0.4 * sin(clock * 10.0)
		var r := Rect2(ArenaHud.PANEL_X[slot] + ArenaHud.PANEL_PAD + 64 + k * step - 1, 0, step + 1, 11)
		if age < GLOW_FILL:
			over.draw_rect(r, Color(WANDS_GOLD, 0.6 * (1.0 - age / GLOW_FILL)))
		ArenaReadingGlyphs.frame(over, r, Color(WANDS_GOLD, fade * pulse))


## FOUR OF WANDS: the apprentice's HUD panel blooms: a white flash, then a gold frame with her colour inside it, pulsing.
func _draw_panel(slot: int, age: float) -> void:
	var r := Rect2(ArenaHud.PANEL_X[slot], 0, ArenaHud.PANEL_W, G.HUD_H)
	var fade := clampf((PANEL_LIFE - age) / 0.6, 0.0, 1.0)
	var pulse := 0.6 + 0.4 * sin(clock * 8.0)
	if age < 0.25:
		over.draw_rect(r, Color(1, 1, 1, 0.3 * (1.0 - age / 0.25)))
	ArenaReadingGlyphs.frame(over, r, Color(WANDS_GOLD, fade * pulse))
	ArenaReadingGlyphs.frame(over, r.grow(-1.0), Color(G.player_color(slot), fade * 0.6))


## A HUD heart of `slot` (heart `h`) lit: gained (the Readings' gold, or `col`) or given away (red), a white flash first.
func _draw_pip(slot: int, h: int, age: float, gained: bool, col := WANDS_GOLD) -> void:
	var p: Dictionary = arena.vp.get(slot, {})
	if p.is_empty() or p.get("down", false):
		return
	var r := Rect2(_hud_heart(slot, h, int(p.get("max_hp", World.BASE_HEARTS))) - Vector2(1, 1), Vector2(7, 7))
	var fade := 1.0 - age / PIP_LIFE
	if age < PIP_FLASH:
		over.draw_rect(r, Color(1, 1, 1, 0.9))
	var pulse := 0.6 + 0.4 * sin(clock * 12.0)
	ArenaReadingGlyphs.frame(over, r.grow(1.0), Color(col if gained else HEART_RED, fade * pulse))
