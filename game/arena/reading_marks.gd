class_name ArenaReadingMarks
extends RefCounted
## Arena: what the Swords' and Pentacles' Readings (job R2b) and the ladder's new rules show as they act, in the
## arena's own style (words that pop, sparks, rings and columns of light, the pixel font, sounds from assets/audio):
## World.EV_READING's moments (on_event; the start's ones wait for the run's reveal, tick), THREE OF SWORDS's bite on
## every hit (on_hit), AMBUSH's rifts (on_rift), NINE OF PENTACLES's second item (on_second_item), SEVEN OF SWORDS's
## tome on the floor (draw_tome) and, over the room's dark on the wizards' layer (draw_world), the door shrine's call,
## the sword over each TEN OF SWORDS foe, the tome an elite will drop and the two items in a chest. The HUD strip's
## marks are ArenaReadingHud's. The first time each act comes it is a moment (job R4: ArenaReadingFx.tell, a plate or a
## band at 2x with the card's mark and name), later ones the small words with the suit's mark; the fx words stand in
## where no looks are attached. Static helpers: `a` is the Arena; the moments' clocks live in its metadata (META).

const META := "reading_marks"
## The Swords' steel and crimson, the Pentacles' gold, the party tome's magenta (the star tome's look it wears).
const STEEL := Color("d6e6ff")
const STEEL_BLUE := Color("7fa8ff")
const STEEL_DARK := Color("3a4a6e")
const CRIMSON := Color("ff2a4a")
const CRIMSON_DARK := Color("7a0a22")
const GOLD := Color("ffd23d")
const GOLD_DEEP := Color("a8741c")
const HEART := Color("ff3b5c")
const TOME := Color("ff4df2")
const TOME_DARK := Color("a01d9a")
const TOME_LIGHT := Color("ffa8f8")
const INK := Color("0b0716")
## Words over a wizard start this many px over her feet (clear of her hat); a moment's words live this long, s.
const WORDS_UP := 32.0
const WORDS_LIFE := 1.6
## Words keep this many px clear of the screen's sides.
const VIEW_EDGE := 3.0
## The run's reveal (job R3: the kept card shown large, then flown to the strip, ArenaHud.REVEAL_POP + REVEAL_HOLD +
## REVEAL_FLY) comes first, once the act card has gone; the start's moments wait this long after the banners clear,
## and never longer than START_WAIT after they came.
const AFTER_REVEAL := 3.1
const START_WAIT := 10.0
## The banner band (ArenaHud's, y 88 to 132 on the screen): words that would land in it go under her feet instead.
const BAND := Vector2(84.0, 136.0)
## THREE OF SWORDS's bite: a crimson slash this long through every hit, px, of this many sparks, for this long, s; and
## the X1.6 over a kill only the bite made, at most once in BITE_WORDS_GAP s for each wizard.
const BITE_LEN := 14.0
const BITE_SPARKS := 5
const BITE_LIFE := 0.2
const BITE_WORDS_GAP := 2.0
## THREE OF SWORDS's start: three swords pierce her heart (the card's picture), drawn on her as she moves (_draw_caps):
## blades this long, px, fanned this far apart, rad; they slide in CAP_REACH px over CAP_IN s, hold, and fade over the
## last CAP_OUT s of CAP_LIFE.
const CAP_BLADE := 9
const CAP_SPREAD := 0.62
const CAP_REACH := 10.0
const CAP_LIFE := 1.1
const CAP_IN := 0.15
const CAP_OUT := 0.35
## SEVEN OF SWORDS's tome on the floor: seven blades circle it this far out, px, a turn every TOME_TURN s.
const TOME_BLADES := 7
const TOME_RING := 12.0
const TOME_TURN := 3.0
## ACE OF PENTACLES: the door shrine's call (STAND HERE TO BET and its chevrons) shows the first DOOR_CALL s of the run.
const DOOR_CALL := 30.0
## AMBUSH: a rift warns half as long or less (its warning under this share of tune.rift_warning).
const AMBUSH_SHARE := 0.99
## SEVEN OF SWORDS: a party tome on the floor gone with more than TOME_LEFT s of its life left was read (the snapshot's
## pickups, frame to frame, matched within TOME_MATCH px), by the wizard within TOME_READER px of it.
const TOME_LEFT := 0.3
const TOME_MATCH := 10.0
const TOME_READER := 24.0
## Its book over an elite: TOME_BOOK px, in a glow TOME_GLOW px; NINE OF PENTACLES's X2 over a chest at X2_SCALE.
const TOME_BOOK := Vector2(11, 9)
const TOME_PILLAR := 1.4 # its fall's column of light, s, and its width (a level-up's is 1)
const TOME_PILLAR_W := 1.6
const TOME_GLOW := 12.0
const X2_SCALE := 2
## ACE OF PENTACLES's mark over the door shrine, px over its feet.
const DOOR_MARK_UP := 64.0


## The run's Reading from the snapshot header (World.W_READING): its key, "" for none or before the first snapshot.
static func key(a: Arena) -> String:
	if a.vw.size() <= World.W_READING:
		return ""
	var i := int(a.vw[World.W_READING])
	return Readings.ROWS[i][Readings.KEY] if i >= 0 and i < Readings.ROWS.size() else ""


## The value `name` of the run's Reading's row (Readings.values), `fallback` without it.
static func rule(a: Arena, name: String, fallback: Variant = false) -> Variant:
	return Readings.values(key(a)).get(name, fallback)


## THREE OF SWORDS: every wizard's hit bites (on_hit draws it).
static func bites(a: Arena) -> bool:
	return float(rule(a, "damage", 1.0)) != 1.0


## SEVEN OF SWORDS: the party tomes on the floor glow (draw_tome).
static func tomes_glow(a: Arena) -> bool:
	return bool(rule(a, "elite_tome"))


static func _state(a: Arena) -> Dictionary:
	if not a.has_meta(META):
		a.set_meta(META, {"charges": {}, "gold": {}, "flies": [], "lands": [], "later": [], "later_t": 0.0, "free_t": -1.0,
			"bite_t": {}, "miser": false, "caps": {}, "cap_strip": {}, "said": {}, "tomes": []})
	return a.get_meta(META)


## Where seat `slot` stands now (the event's place when she is not in view).
static func _seat_feet(a: Arena, slot: int, at: Vector2) -> Vector2:
	return (a.vp[slot] as Dictionary).pos if a.vp.has(slot) else at


## Where words `words` over feet `feet` go in the world: WORDS_UP over them, or under them when that would land in the
## banner band while a banner is up; in from the screen's sides so they read whole (_in_view).
static func _words_at(a: Arena, feet: Vector2, words: String) -> Vector2:
	var over := feet - Vector2(0, WORDS_UP)
	var y := a._on_screen(over).y
	if a.banner.t > 0.0 and y > BAND.x and y < BAND.y:
		return _in_view(a, feet + Vector2(0, 12), words)
	return _in_view(a, over, words)


## `at` moved in from the screen's sides as far as words `words` (scale 1) need to fit in view, VIEW_EDGE px clear.
static func _in_view(a: Arena, at: Vector2, words: String) -> Vector2:
	var half := PixelFont.text_width(words, 1) / 2.0 + VIEW_EDGE
	return Vector2(clampf(at.x, a.cam.x + half, a.cam.x + G.SCREEN.x - half), at.y)


## Reading `k`'s act `act` that comes to every wizard at once (an event each, seat `slot` at `feet`): the first time a
## band for the whole table (`words` at 2x, `sub` under them), said once for all of that batch; after that `small` over
## each ("" for none). Where no looks are attached, the fx words say `small`.
static func _say_all(a: Arena, k: String, act: String, words: String, sub: String, small: String, col: Color, slot: int,
		feet: Vector2) -> void:
	var n := ArenaReadingFx.reading_fx_of(a)
	if n == null:
		if small != "":
			a.fx.text(_words_at(a, feet, small), small, col, WORDS_LIFE, 1, ArenaEvents.POP_LIFE)
		return
	var said: Dictionary = _state(a).said
	if not n.told(k, act):
		n.tell(k, act, words, "", col, ArenaReadingFx.TABLE, Vector2.ZERO, sub)
		said[k + act] = a.time
	elif small != "" and float(said.get(k + act, -1.0)) != a.time:
		n.tell(k, act, "", small, col, slot, feet)


## Reading `k`'s act `act` at one place (seat `slot` at `feet`, or ArenaReadingFx.SPOT at `feet`): the first time a
## plate there (`words` at 2x), later `small` with the suit's mark; the fx words say `small` where no looks are attached.
static func _say(a: Arena, k: String, act: String, words: String, small: String, col: Color, slot: int, feet: Vector2) -> void:
	if not ArenaReadingFx.tell_in(a, k, act, words, small, col, slot, feet):
		a.fx.text(_words_at(a, feet, small) if slot >= 0 else _in_view(a, feet, small), small, col, WORDS_LIFE, 1,
			ArenaEvents.POP_LIFE)


## Words `words` of Reading `k` that are never a moment (a later act's), with the suit's mark, over seat `slot` (or at
## the SPOT `at`); the fx words where no looks are attached.
static func _say_small(a: Arena, k: String, words: String, col: Color, slot: int, at: Vector2, life := WORDS_LIFE) -> void:
	var n := ArenaReadingFx.reading_fx_of(a)
	if n == null:
		a.fx.text(at, words, col, life, 1, ArenaEvents.POP_LIFE)
		return
	n.mark_words(k, words, col, slot, at)


## World.EV_READING: at its place, a = Readings.SHOW_ROW + the row's Readings index, b = Vector3i(seat or -1, a number,
## World.READ_*). Only the Swords' and Pentacles' rows are this file's (an event of another row or kind, or a b of
## another shape, is left alone). What the start gives waits for the run's reveal (tick plays it).
static func on_event(a: Arena, ev: Array) -> void:
	var i := int(ev[3]) - Readings.SHOW_ROW
	if i < 0 or i >= Readings.ROWS.size() or not ev[4] is Vector3i:
		return
	var k := String(Readings.ROWS[i][Readings.KEY])
	if not k.begins_with("r_swords_") and not k.begins_with("r_pent_"):
		return
	var v: Vector3i = ev[4]
	if v.z == World.READ_START:
		var st := _state(a)
		if (st.later as Array).is_empty():
			st.later_t = a.time
		(st.later as Array).append(ev)
		return
	_play(a, k, Vector2(ev[1], ev[2]), v)


## Every frame (ArenaReadingHud.draw_hud): the start's moments play once the banners have been clear AFTER_REVEAL s
## (the act card, then the run's reveal), or START_WAIT s after they came.
static func tick(a: Arena) -> void:
	var st := _state(a)
	if tomes_glow(a):
		_watch_tomes(a, st)
	var later: Array = st.later
	if later.is_empty():
		return
	if a.banner.t > 0.0 or not a._banner_queue.is_empty():
		st.free_t = -1.0
	elif float(st.free_t) < 0.0:
		st.free_t = a.time
	var ready := float(st.free_t) >= 0.0 and a.time - float(st.free_t) >= AFTER_REVEAL
	if not ready and a.time - float(st.later_t) < START_WAIT:
		return
	for ev: Array in later:
		_play(a, String(Readings.ROWS[int(ev[3]) - Readings.SHOW_ROW][Readings.KEY]), Vector2(ev[1], ev[2]), ev[4])
	later.clear()


## SEVEN OF SWORDS: a party tome that was on the floor last frame and is gone with more than TOME_LEFT s of its life left
## was read (by the wizard within TOME_READER px of it): the first time a plate says what it gave, later the small words.
static func _watch_tomes(a: Arena, st: Dictionary) -> void:
	var now: Array = []
	for p: Array in a.vk:
		if int(p[0]) == World.PK_TOME_PARTY:
			now.append([p[1], float(p[2])])
	for old: Array in st.tomes:
		var kept := false
		for cur: Array in now:
			kept = kept or (cur[0] as Vector2).distance_to(old[0]) <= TOME_MATCH
		if kept or float(old[1]) <= TOME_LEFT:
			continue
		var at: Vector2 = old[0]
		var slot := ArenaReadingFx.SPOT
		var best := TOME_READER
		for q: Dictionary in a.vp.values():
			var d := (q.pos as Vector2).distance_to(at)
			if bool(q.get("alive", false)) and d <= best:
				best = d
				slot = int(q.slot)
		_say(a, "r_swords_7", "read", "+1 SPELL LEVEL FOR ALL", "+1 SPELL LEVEL FOR ALL!", STEEL, slot, at)
	st.tomes = now


static func _play(a: Arena, k: String, at: Vector2, v: Vector3i) -> void:
	match k:
		"r_swords_1":
			_novas(a, v, _seat_feet(a, v.x, at))
		"r_swords_3":
			if v.z == World.READ_START:
				_cap(a, v, _seat_feet(a, v.x, at))
			else:
				_bite_kill(a, v, at)
		"r_swords_7":
			_tome_falls(a, at)
		"r_swords_10":
			ArenaFateView._banner(a, "TEN OF SWORDS", "ITS BLADES JOIN THE HORDE", STEEL_BLUE, 2.4, true)
			Sfx.play("bell_toll", -4.0, 1.2, 0.5)
			Sfx.play("charge", -4.0, 0.7, 0.3)
		"r_pent_1":
			_gold_given(a, v, _seat_feet(a, v.x, at))
		"r_pent_4":
			if v.x < 0:
				_no_shrine(a, at)
			else:
				_gold_heal(a, v, _seat_feet(a, v.x, at))
		"r_pent_10":
			ArenaFateView._banner(a, "TEN OF PENTACLES", ArenaReadingHud.step_line(a, v.y), GOLD, 3.4, true)
			Sfx.play("gong", -6.0, 1.2, 0.5)
			Sfx.play("coin", -2.0, 0.8)


## ACE OF SWORDS: her charges, given at the start (+2) or filled back as a boss comes (READ_ACTS) or already full
## (READ_IDLE): a star flies from her to each charge given on her panel (ArenaReadingHud.fly), the words say it, and
## her charges flash as the stars land; full ones only flash.
static func _novas(a: Arena, v: Vector3i, feet: Vector2) -> void:
	var st := _state(a)
	if v.z == World.READ_IDLE:
		(st.charges as Dictionary)[v.x] = a.time
		a.fx.sparkle(feet + Vector2(0, -12), STEEL, 8)
		Sfx.play("rune_good", -10.0, 1.4)
		return
	if v.z == World.READ_START:
		_say_all(a, "r_swords_1", "start", "+%d NOVAS EACH" % v.y, "NOVA CHARGES, FILLED BACK AS EACH BOSS COMES", "", STEEL,
			v.x, feet)
	else:
		_say_all(a, "r_swords_1", "refill", "NOVAS REFILLED", "A BOSS IS HERE: EVERY WIZARD'S CHARGES ARE BACK",
			"NOVAS REFILLED +%d" % v.y, STEEL, v.x, feet)
	a.fx.flash(feet + Vector2(0, -8), 16.0, STEEL, 0.25)
	a.fx.burst(feet + Vector2(0, -10), 12, 80.0, 0.45, 1.5, Color.WHITE, STEEL_BLUE, true, 0.0, true)
	var have := int((a.vp.get(v.x, {}) as Dictionary).get("bombs", v.y))
	var big := ArenaReadingFx.reading_fx_of(a) != null
	for n: int in range(v.y):
		ArenaReadingHud.fly(a, v.x, feet + Vector2((n - (v.y - 1) * 0.5) * 10.0, -16.0), ArenaReadingHud.FLY_NOVA, have - v.y + n,
			n * ArenaReadingHud.FLY_STAGGER * (2.0 if big else 1.0), big)
	Sfx.play("nova", -10.0, 1.5, 0.2)
	Sfx.play("rune_good", -4.0, 1.2, 0.2)


## THREE OF SWORDS at the start: three swords pierce her heart (the card's three swords through a heart, _draw_caps)
## with a crimson flash, and the words name the cap and the bite.
static func _cap(a: Arena, v: Vector3i, feet: Vector2) -> void:
	var heart := feet + Vector2(0, -9)
	(_state(a).caps as Dictionary)[v.x] = a.time
	(_state(a).cap_strip as Dictionary)[v.x] = a.time
	a.fx.flash(heart, 12.0, CRIMSON, 0.3)
	var words := "%d HEARTS - HITS X%s" % [v.y, Seals.mul_text(float(Readings.values("r_swords_3").damage))]
	_say_all(a, "r_swords_3", "cap", words, "EVERY WIZARD'S HEARTS STOP AT %d, EVERY HIT BITES" % v.y, "", CRIMSON, v.x, feet)
	if ArenaReadingFx.reading_fx_of(a) == null:
		a.fx.text(_words_at(a, feet, words), words, CRIMSON, WORDS_LIFE, 1, ArenaEvents.POP_LIFE)
	Sfx.play("hit_3", -2.0, 0.7, 0.2)
	Sfx.play("charge", -6.0, 1.3, 0.2)


## THREE OF SWORDS: a wizard's hit bites, a crimson slash across the hit with a hot glow.
static func on_hit(a: Arena, pos: Vector2) -> void:
	var ang := a._fx_rng.randf_range(-2.4, -0.7)
	if not ArenaReadingFx.bite_at(a, pos, ang): # its looks draw the slash on a dark edge, over the crowd
		_slash(a, pos, ang, BITE_LEN, BITE_LIFE, BITE_SPARKS)
	a.fx.flash(pos, 7.0, CRIMSON, 0.1)


## THREE OF SWORDS: a kill only the bite made (World.EV_READING READ_ACTS at the foe): a crimson ring and shards, and
## the multiplier over it, at most once in BITE_WORDS_GAP s for each wizard.
static func _bite_kill(a: Arena, v: Vector3i, at: Vector2) -> void:
	var heart := at + Vector2(0, -6)
	a.fx.ring(heart, 2.0, 13.0, 0.25, CRIMSON, 2.0)
	_slash(a, heart, -PI / 4.0, BITE_LEN * 1.4, 0.3, 7)
	_slash(a, heart, -3.0 * PI / 4.0, BITE_LEN * 1.4, 0.3, 7)
	var st := _state(a)
	if a.time - float((st.bite_t as Dictionary).get(v.x, -99.0)) < BITE_WORDS_GAP:
		return
	(st.bite_t as Dictionary)[v.x] = a.time
	_say_small(a, "r_swords_3", "X%s!" % Seals.mul_text(float(Readings.values("r_swords_3").damage)), CRIMSON,
		ArenaReadingFx.SPOT, heart - Vector2(0, 12), 1.0)
	Sfx.play("hit_4", -6.0, 1.4)


## A slash of `n` sparks along `ang` through `at`, `length` px, white at its heart and crimson at its ends.
static func _slash(a: Arena, at: Vector2, ang: float, length: float, life: float, n: int) -> void:
	var d := Vector2.from_angle(ang)
	for k: int in range(n):
		var u := float(k) / (n - 1) - 0.5
		var core := absf(u) < 0.2
		a.fx.spawn(at + d * u * length, d * u * 36.0, life * (1.0 - absf(u) * 0.5), 2.0,
			Color.WHITE if core else CRIMSON, CRIMSON_DARK, true, 6.0, 0.0, 1.0, core)


## SEVEN OF SWORDS: an elite's tome falls: a column of the tome's light, a ring, and the words say what it gives.
static func _tome_falls(a: Arena, at: Vector2) -> void:
	a.fx.level_up(at, TOME)
	a.fx.ring(at, 2.0, 30.0, 0.6, TOME, 2.0)
	a.fx.pillars.append([at, TOME_PILLAR, TOME_PILLAR, TOME, TOME_PILLAR_W]) # a taller, longer column of its light
	if ArenaReadingFx.tell_in(a, "r_swords_7", "tome", "PARTY TOME", "PARTY TOME!", TOME_LIGHT, ArenaReadingFx.SPOT,
			at - Vector2(0, 14)):
		Sfx.play("card_flip", -2.0, 1.1)
		Sfx.play("powerup", -4.0, 1.25)
		return
	# The line under first: words that meet move up (Fx._clear_spot), so the headline written second stays on top.
	var sub := "+1 SPELL LEVEL FOR ALL"
	a.fx.text(_in_view(a, at - Vector2(0, WORDS_UP - 1.0), sub), sub, STEEL, WORDS_LIFE, 1)
	a.fx.text(_in_view(a, at - Vector2(0, WORDS_UP + 8.0), sub), "PARTY TOME!", TOME.lerp(Color.WHITE, 0.3), WORDS_LIFE, 1,
		ArenaEvents.POP_LIFE)
	Sfx.play("card_flip", -2.0, 1.1)
	Sfx.play("powerup", -4.0, 1.25)


## SEVEN OF SWORDS: a party tome on the floor (ent layer, under the actors): a magenta glow, seven blades turning round
## it on the floor's ellipse, steel on a dark edge, the points glinting in turn.
static func draw_tome(a: Arena, ci: CanvasItem, pos: Vector2) -> void:
	var c := pos + Vector2(0, -2)
	var pulse := 0.5 + 0.5 * sin(a.time * 4.0 + pos.x)
	ci.draw_circle(pos + Vector2(0, 1), TOME_RING + 2.0, Color(TOME, 0.08 + 0.08 * pulse))
	ci.draw_arc(pos + Vector2(0, 1), TOME_RING + 1.0, 0.0, TAU, 28, Color(TOME_DARK, 0.6), 2.0)
	ci.draw_arc(pos + Vector2(0, 1), TOME_RING, 0.0, TAU, 28, Color(TOME, 0.35 + 0.35 * pulse), 1.0)
	var lit := int(a.time * 7.0) % TOME_BLADES
	for k: int in range(TOME_BLADES):
		var d := Vector2.from_angle(TAU * k / TOME_BLADES + a.time * TAU / TOME_TURN)
		# A blade stands on the ring point up, on the floor's ellipse: a dark edge, a steel blade, a crimson guard.
		var foot := (c + Vector2(d.x * TOME_RING, d.y * TOME_RING * 0.55)).floor()
		Sprites.rect(ci, Rect2(foot.x - 1, foot.y - 7, 3, 8), INK)
		Sprites.rect(ci, Rect2(foot.x, foot.y - 6, 1, 5), STEEL if k != lit else Color.WHITE)
		Sprites.rect(ci, Rect2(foot.x - 1, foot.y - 1, 3, 1), CRIMSON)
		if k == lit:
			Sprites.glow(ci, foot + Vector2(0, -6), 4.0, Color(STEEL, 0.8))


## NINE OF PENTACLES: the second item of a chest (its reel stacks over the first's; ArenaReadingHud.chest_link names
## it): gold coins leap from her.
static func on_second_item(a: Arena, slot: int, at: Vector2) -> void:
	a.fx.burst(_seat_feet(a, slot, at) + Vector2(0, -20), 14, 80.0, 0.6, 1.5, Color.WHITE, GOLD, true, 60.0)
	Sfx.play("coin", -2.0, 1.3)


## ACE OF PENTACLES: her gold at the start: coins thrown up off her fly to her gold on the panel, and the words.
static func _gold_given(a: Arena, v: Vector3i, feet: Vector2) -> void:
	for k: int in range(10):
		var d := Vector2.from_angle(-PI / 2.0 + a._fx_rng.randf_range(-1.1, 1.1))
		a.fx.spawn(feet + Vector2(0, -10), d * a._fx_rng.randf_range(50.0, 110.0), 0.8, 2.0, Color.WHITE, GOLD, false, 1.0, 220.0)
	for n: int in range(ArenaReadingHud.FLY_COINS):
		ArenaReadingHud.fly(a, v.x, feet + Vector2((n - 2) * 4.0, -12.0), ArenaReadingHud.FLY_COIN, n, n * ArenaReadingHud.FLY_STAGGER)
	_say_all(a, "r_pent_1", "gold", "+%d GOLD" % v.y, "A SHRINE WAITS AT THE DOOR", "+%d GOLD" % v.y, GOLD, v.x, feet)
	Sfx.play("coin", -1.0, 0.9)
	Sfx.play("coin", -3.0, 1.2, 0.0)


## FOUR OF PENTACLES: her gold reached a mark. A heart bought: coins spiral into her heart, it flashes red, and the
## words say the heart and the gold mark that bought it; at full hearts the mark passes dimly (nothing was healed).
static func _gold_heal(a: Arena, v: Vector3i, feet: Vector2) -> void:
	var heart := feet + Vector2(0, -9)
	if v.z == World.READ_START: # the rule, said once over her as the run starts
		a.fx.burst(heart, 8, 50.0, 0.5, 1.5, Color.WHITE, GOLD, true, 80.0)
		_say_all(a, "r_pent_4", "start", "NO SHRINES", "EVERY %d GOLD BUYS A HEART" % v.y, "", GOLD, v.x, feet)
		(_state(a).gold as Dictionary)[v.x] = a.time
		Sfx.play("coin", -4.0, 1.1)
		return
	if v.z != World.READ_ACTS:
		var full_words := "%d GOLD  HEARTS FULL" % v.y
		a.fx.text(_words_at(a, feet, full_words), full_words, GOLD_DEEP, 1.0, 1)
		Sfx.play("coin", -8.0, 0.7)
		return
	(_state(a).gold as Dictionary)[v.x] = a.time
	for k: int in range(10):
		var d := Vector2.from_angle(TAU * k / 10.0)
		a.fx.spawn(heart + d * 18.0, -d * 70.0, 0.26, 2.0, GOLD, HEART, true, 0.5)
	a.fx.flash(heart, 12.0, HEART, 0.3)
	a.fx.ring(heart, 14.0, 2.0, 0.3, GOLD, 1.0)
	var most := int((a.vp.get(v.x, {}) as Dictionary).get("hp", 1))
	ArenaReadingHud.fly(a, v.x, heart + Vector2(0, -4.0), ArenaReadingHud.FLY_HEART, maxi(most - 1, 0), 0.0,
		ArenaReadingFx.reading_fx_of(a) != null)
	_say(a, "r_pent_4", "heal", "+1 HEART", "+1 HEART AT %d GOLD" % v.y, HEART, v.x, feet)
	Sfx.play("heal", -2.0, 1.1)
	Sfx.play("coin", -3.0, 1.4)


## FOUR OF PENTACLES: a shrine was due and none came (World.EV_READING, seat -1, READ_IDLE at the party). The first
## time in a run the words say why, over a puff of the gold it keeps; later ones pass unsaid.
static func _no_shrine(a: Arena, at: Vector2) -> void:
	var st := _state(a)
	if bool(st.miser):
		return
	st.miser = true
	a.fx.burst(at + Vector2(0, -16), 16, 70.0, 0.7, 1.5, Color.WHITE, GOLD, true, 60.0)
	var words := "NO SHRINES - GOLD BUYS HEARTS"
	_say(a, "r_pent_4", "dry", "NO SHRINE COMES", words, GOLD, ArenaReadingFx.SPOT, at - Vector2(0, 22.0))
	Sfx.play("coin", -4.0, 0.8)


## AMBUSH (SEAL II): a rift that warns half as long (World.EV_RIFT's warning `life` under tune.rift_warning): a white
## ring that closes in its half-time over the usual two, and a crimson "!!" over it.
static func on_rift(a: Arena, pos: Vector2, spread: float, life: float) -> void:
	if life >= Tuning.shared().rift_warning * AMBUSH_SHARE:
		return
	a.fx.ring(pos, spread + 16.0, 2.0, life, Color(1.0, 0.85, 0.85), 1.0)
	a.fx.text(pos + Vector2(0, -16), "!!", CRIMSON, maxf(life, 0.4), 2, ArenaEvents.POP_LIFE)
	Sfx.play("zap", -10.0, 1.6)


## AMBUSH (SEAL II): an omen whose warning `warn` is shorter than World.OMEN_WARN says so in its banner's subtitle.
static func omen_sub(sub: String, warn: float) -> String:
	return sub + "  -  AMBUSH!" if warn < World.OMEN_WARN * AMBUSH_SHARE else sub


## The wizards' layer, over the room's dark (ArenaDrawWorld._draw_wizards): what the rules put on the floor and the
## foes, so it reads in a dark corner too.
static func draw_world(a: Arena, ci: CanvasItem) -> void:
	var k := key(a)
	if k == "":
		return
	if bool(rule(a, "door_shrine")) and a.run_t < DOOR_CALL:
		for r: Array in a.vsh:
			_door_call(a, ci, r)
	if bool(rule(a, "elite_tome")) or int(rule(a, "chest_items", 0)) > 1:
		_pickup_marks(a, ci, bool(rule(a, "elite_tome")))
	if bites(a):
		_draw_caps(a, ci)
	var tome := bool(rule(a, "elite_tome"))
	var swords := float(rule(a, "swords_from", 0.0)) > 0.0
	if not tome and not swords:
		return
	for e: Dictionary in a.ve.values():
		var top: float = SpritesEnemies.TOP[int(e.type)]
		if swords and int(e.type) == Bestiary.SWORDS:
			_sword_mark(a, ci, e, top)
		elif tome and bool(e.elite):
			_tome_mark(a, ci, (e.pos as Vector2) + Vector2(8, -6.0 - top + roundf(sin(a.time * 4.0 + float(e.t)))))


## THREE OF SWORDS's start (_cap): on each wizard it named, three swords fanned over her heart, points in, for CAP_LIFE s.
static func _draw_caps(a: Arena, ci: CanvasItem) -> void:
	var caps: Dictionary = _state(a).caps
	for slot: int in caps.keys():
		var age := a.time - float(caps[slot])
		if age >= CAP_LIFE or not a.vp.has(slot):
			caps.erase(slot)
			continue
		var heart: Vector2 = ((a.vp[slot] as Dictionary).pos as Vector2) + Vector2(0, -9)
		var fade := clampf((CAP_LIFE - age) / CAP_OUT, 0.0, 1.0)
		var slide := CAP_REACH * (1.0 - clampf(age / CAP_IN, 0.0, 1.0))
		for k: int in range(3):
			var d := Vector2.from_angle(-PI / 2.0 + (k - 1) * CAP_SPREAD)
			_cap_sword(ci, heart + d * (slide - 1.0), d, fade)


## One sword of _draw_caps, its point at `tip` and its hilt along `d`: a steel blade CAP_BLADE px with a white edge by
## the point, a crimson guard and grip, all on a dark outline, at alpha `fade`.
static func _cap_sword(ci: CanvasItem, tip: Vector2, d: Vector2, fade: float) -> void:
	var side := Vector2(-d.y, d.x)
	var dark := Color(INK, 0.85 * fade)
	for i: int in range(CAP_BLADE + 4):
		ci.draw_rect(Rect2((tip + d * i).floor() - Vector2.ONE, Vector2(3, 3)), dark)
	for n: int in range(-2, 3):
		ci.draw_rect(Rect2((tip + d * CAP_BLADE + side * n).floor() - Vector2.ONE, Vector2(3, 3)), dark)
	for i: int in range(CAP_BLADE):
		ci.draw_rect(Rect2((tip + d * i).floor(), Vector2.ONE), Color(Color.WHITE if i < 2 else STEEL, fade))
	for n: int in range(-2, 3):
		ci.draw_rect(Rect2((tip + d * CAP_BLADE + side * n).floor(), Vector2.ONE), Color(CRIMSON, fade))
	for i: int in range(1, 4):
		ci.draw_rect(Rect2((tip + d * (CAP_BLADE + i)).floor(), Vector2.ONE), Color(CRIMSON_DARK if i == 3 else CRIMSON, fade))


## ACE OF PENTACLES: the call at a solo shrine nobody holds yet: gold chevrons either side that close in, and STAND
## HERE TO BET over its price (a lesson that teaches the altar draws its own words: ArenaLessonView).
static func _door_call(a: Arena, ci: CanvasItem, r: Array) -> void:
	if int(r[0]) != Gamble.SOLO or float(r[4]) > 0.0 or ArenaLessonView.shrine_taught(a, r):
		return
	var at := Vector2(r[1], r[2])
	var pulse := 0.5 + 0.5 * sin(a.time * 6.0)
	var off := 17.0 - 3.0 * pulse
	PixelFont.draw_centered(ci, ">", at.x - off, at.y - 4.0, 1, GOLD, INK)
	PixelFont.draw_centered(ci, "<", at.x + off, at.y - 4.0, 1, GOLD, INK)
	PixelFont.draw_centered(ci, "STAND HERE TO BET", at.x, at.y - 42.0, 1, GOLD.lerp(Color.WHITE, 0.3 * pulse), INK)
	ArenaReadingGlyphs.suit_mark(ci, at + Vector2(-8.0, -DOOR_MARK_UP), "r_pent_1", 2, 0.75 + 0.25 * pulse) # the card's own


## SEVEN OF SWORDS's tomes and NINE OF PENTACLES's chests on the floor: a tome's column of light, a chest's X2.
static func _pickup_marks(a: Arena, ci: CanvasItem, tomes: bool) -> void:
	for p: Array in a.vk:
		var kind: int = p[0]
		var pos: Vector2 = p[1]
		if tomes and kind == World.PK_TOME_PARTY:
			var pulse := 0.5 + 0.5 * sin(a.time * 5.0 + pos.x)
			Sprites.glow(ci, pos + Vector2(0, -4), 10.0, Color(TOME, 0.25 + 0.15 * pulse))
			for y: int in range(18):
				ci.draw_rect(Rect2(pos.x - 1, pos.y - 8 - y, 2, 1), Color(TOME, (0.5 + 0.3 * pulse) * (1.0 - y / 18.0)))
		elif not tomes and (kind == World.PK_CHEST or kind == World.PK_CHEST_RARE or kind == World.PK_CHEST_ULTRA \
				or kind == World.PK_CHEST_GILT):
			var bob := roundf(sin(a.time * 3.0 + pos.x) * 1.5)
			PixelFont.draw_centered(ci, "X2", pos.x, pos.y - 26.0 + bob, X2_SCALE, GOLD, INK)


## SEVEN OF SWORDS: over an elite's crown, the tome it will drop: a small magenta book.
static func _tome_mark(a: Arena, ci: CanvasItem, at: Vector2) -> void:
	var p := at.floor() + Vector2(-2, -3)
	var w := TOME_BOOK.x
	var h := TOME_BOOK.y
	Sprites.glow(ci, p + TOME_BOOK * 0.5, TOME_GLOW, Color(TOME, 0.22 + 0.12 * sin(a.time * 5.0)))
	ci.draw_rect(Rect2(p + Vector2(-1, -1), TOME_BOOK + Vector2(2, 2)), INK)
	ci.draw_rect(Rect2(p, TOME_BOOK), TOME)
	ci.draw_rect(Rect2(p + Vector2(0, h - 2), Vector2(w, 2)), TOME_DARK)
	ci.draw_rect(Rect2(p + Vector2(w / 2.0 - 1.0, 1), Vector2(2, h - 3)), TOME_DARK) # the spine
	ci.draw_rect(Rect2(p + Vector2(2, 2), Vector2(3, 1)), TOME_LIGHT)
	ci.draw_rect(Rect2(p + Vector2(w - 5.0, 2), Vector2(3, 1)), TOME_LIGHT)


## TEN OF SWORDS: each of its foes wears the card's steel: a cold ring on the floor at its feet and a sword point down
## over its head, so the card's blades read in the crowd and the dark.
static func _sword_mark(a: Arena, ci: CanvasItem, e: Dictionary, top: float) -> void:
	var feet: Vector2 = e.pos
	var pulse := 0.5 + 0.5 * sin(a.time * 4.0 + float(e.t))
	ci.draw_arc(feet + Vector2(0, 1), 11.0, 0.0, TAU, 24, Color(STEEL_BLUE, 0.45 + 0.35 * pulse), 1.0)
	Sprites.glow(ci, feet + Vector2(0, -top * 0.5), 12.0, Color(STEEL_BLUE, 0.18 + 0.1 * pulse))
	var tip := (feet + Vector2(0, -top - 4.0 + roundf(sin(a.time * 4.0 + float(e.t))))).floor()
	ci.draw_rect(Rect2(tip + Vector2(-3, -11), Vector2(7, 12)), Color(INK, 0.9))
	ci.draw_rect(Rect2(tip + Vector2(-1, -10), Vector2(3, 2)), CRIMSON) # the pommel and the grip
	ci.draw_rect(Rect2(tip + Vector2(-2, -8), Vector2(5, 1)), CRIMSON) # the guard
	ci.draw_rect(Rect2(tip + Vector2(0, -7), Vector2(1, 7)), STEEL.lerp(Color.WHITE, pulse)) # the blade, point down


## The step the run plays: the table's (the header's seal), or under TEN OF PENTACLES the next (Seals.next_step).
static func played_step(a: Arena) -> int:
	return Seals.next_step(a.seal) if bool(rule(a, "next_step")) else a.seal


## SEAL VI's line under a fate MISFORTUNE dealt at an act boss (ArenaFateView._draw_fate): the step names itself.
static func fate_line(a: Arena) -> String:
	return "%s - MISFORTUNE DRAWS FOR ALL" % Seals.title(played_step(a))
