class_name ArenaDrawSkills
extends RefCounted
## Arena: how the heroes' skills (Classes.SKILLS) look past their names, and their second effects (class level
## Classes.SECOND_LEVEL, docs/content_list.md § 47). PROVOKE: its ring, crimson at the knight's feet while nothing can
## hurt her, and the mark on each foe it holds (World.STATUS_TAUNT), which turns into a shield with a falling arrow
## while the foe takes more (STATUS_EXPOSED: PROVOKE II) and throws a crimson spark at every hit it takes. AEGIS: its
## shield's gold rim on the heroes it covers and AEGIS II's swell and burst in its gold. NOVA II: a coat of ice and a
## snowflake on each foe it slowed, while the slow lasts. VOLLEY II: gold arrows with a streak, and a gold slash through
## each foe one passes. SANCTUARY: its ring, and SANCTUARY II's beam across the room to each fallen it raises, with a
## column of light on her as she stands. The first time a second effect acts in a run its name rises over the hero on
## a gold-rimmed plate, in place of the cast's word (EV_SECOND + WorldPlayers.SECOND_FIRST). While a skill's own unhurt
## seconds run (PROVOKE, VOLLEY, AEGIS) the hero is drawn steady, not blinking (skill_steady): its look says she is safe.
## Static helpers: `a` is the Arena that owns the state (what it saw cast lives in its meta, the *_META keys).

## PROVOKE's crimson (its ring, its mark), the deep red under it, the ink round a mark, and its mark's white and gold.
const TAUNT_RED := Color("ff4d4d")
const TAUNT_DEEP := Color("8a1424")
const TAUNT_INK := Color("1a0610")
const CRACK_WHITE := Color("fff6e0")
const CRACK_GOLD := Color("ffd94d")
## The mark over a held foe, one row of pixels a string (R red, D deep, W white, K ink): PROVOKE's anger mark, and
## PROVOKE II's shield with a falling arrow on it, "its guard is down: it takes more".
const TAUNT_MARK: Array[String] = [
	"KRK.KRK",
	"RRRKRRR",
	"KRK.KRK",
	"K.....K",
	"KRK.KRK",
	"RRRKRRR",
	"KRK.KRK",
]
const EXPOSED_MARK: Array[String] = [
	"KKKKKKKKK",
	"KRRRWRRRK",
	"KRRRWRRRK",
	"KRDRWRDRK",
	"KRWWWWWRK",
	".KRWWWRK.",
	".KRDWDRK.",
	"..KRRRK..",
	"...KRK...",
	"....K....",
]
## A foe whose guard PROVOKE II broke pulses towards this tint (ArenaDrawEnemies._draw_enemy).
const EXPOSED_TINT := Color(1.45, 0.78, 0.7)
## How near a hit must land to a foe whose guard is down to be its crimson spark, px.
const EXPOSED_NEAR := 12.0
## How high over a foe's sprite its mark floats, px, and how much higher over a hexed foe's eye.
const MARK_LIFT := 4.0
const MARK_OVER_HEX := 8.0
## While PROVOKE's safe seconds run, a crimson ring pulses at the knight's feet: its radii, px.
const TAUNT_AURA := Vector2(12.0, 4.5)
## NOVA II's frost: its ice blue, the white of its rim, the shards it throws, the ink under its mark.
const FROST_BLUE := Color("8bdcff")
const FROST_WHITE := Color("e8f8ff")
const FROST_DEEP := Color("3a7bd5")
const FROST_INK := Color("0b1430")
## The snowflake over each foe NOVA II left slowed, while the slow lasts (W white, B blue): "this one is frozen".
const FROST_MARK: Array[String] = [
	"...W...",
	".W.B.W.",
	"..BWB..",
	"WBWWWBW",
	"..BWB..",
	".W.B.W.",
	"...W...",
]
## The coat of ice on a foe NOVA II slowed: its own shape over its sprite in this pale blue, about this see-through, and
## how much a shimmer adds and takes away.
const FROST_COAT := Color("9fdcff")
const FROST_COAT_A := 0.4
const FROST_SHIMMER := 0.1
## The nova's reach (WorldPlayers._blast's radius), px: the foes NOVA II's frost lands on.
const NOVA_REACH := 150.0
## A frost or a guard mark flickers out over its last seconds.
const MARK_FADE := 0.5
## AEGIS's shield gold (its rim, AEGIS II's burst), its white and its deep gold.
const AEGIS_GOLD := Color("ffd35a")
const AEGIS_PALE := Color("fff2b0")
const AEGIS_DEEP := Color("b8862a")
## The rim round a shielded hero: its radii (px, an ellipse flattened by AEGIS_FLAT), and the last seconds of a level 5
## paladin's own shield, when it swells by AEGIS_GROW px, pulses faster and draws light in before it bursts.
const AEGIS_R := 17.0
const AEGIS_FLAT := 0.82
const AEGIS_SWELL := 0.8
const AEGIS_GROW := 9.0
## The last seconds of a shield that does not burst, when it flickers out.
const AEGIS_FLICKER := 0.5
## AEGIS II's burst: the flash on her, px, and how much of the screen it washes gold (a nova washes more).
const AEGIS_FLASH := 56.0
const AEGIS_WASH := 0.18
## VOLLEY II's arrow: its gold and white-hot head, its streak and shaft, px; how near a hit must be to one of its
## arrows to be drawn as a pierce, px; the slash through a foe it passes, its half length (px) and life (s).
const VOLLEY_GOLD := Color("ffbe3b")
const VOLLEY_HOT := Color("fff1c2")
const VOLLEY_STREAK := 22.0
const VOLLEY_SHAFT := 9.0
const PIERCE_NEAR := 14.0
const PIERCE_HALF := 10.0
const PIERCE_LIFE := 0.25
## The slash is drawn over the foes on the plain layer, so it shows over a foe flashing white from the hit: a deep gold
## band and a gold core.
const PIERCE_BAND := Color("ff9a1f")
const PIERCE_CORE := Color("ffe27a")
## SANCTUARY's light: its pale gold and white, the beam's gold, the step between the motes along it (px), how long it
## takes to run out to her and how long it lasts (s), and the column on a hero SANCTUARY II raises from afar (its
## seconds and its width, Fx.pillars), which follows her as she gets up.
const HOLY_GOLD := Color("fff0a8")
const HOLY_WHITE := Color("fffbea")
const HOLY_BEAM := Color("ffd66b")
const BEAM_MOTES := 8.0
const BEAM_RUN := 0.12
const BEAM_LIFE := 0.8
const HOLY_PILLAR := 1.3
const HOLY_PILLAR_WIDE := 1.5
## How far from where a fallen lies her raise may land to be hers, px.
const FALLEN_NEAR := 24.0
## The second effect's name over the hero, the first time in a run: its colour, life, pop and height over her feet;
## the plate under it: its ink, how far it reaches past the words and how far its diamonds reach past it, px.
const SECOND_GOLD := Color("ffd94d")
const SECOND_LIFE := 1.8
const SECOND_POP := 0.6
const SECOND_RISE := 24.0
const BANNER_INK := Color(0.05, 0.02, 0.1)
const BANNER_PAD := 2.0
const BANNER_TIP := 4.0

## What the arena saw cast and still shows, in its meta: the shields (slot -> [cast time, covered slots, level 5]), the
## unhurt seconds of each hero a skill covers (slot -> [the arena time they end, Classes.SK_*]), the pierces' slashes
## ([pos, direction, time]), SANCTUARY II's beams ([priest slot, fallen slot, time, from, to, its Fx pillar]) and the
## names on their plates ([the Fx text, slot]).
const SHIELDS_META := &"skill_shields"
const SAFE_META := &"skill_safe"
const STREAKS_META := &"skill_streaks"
const BEAMS_META := &"skill_beams"
const BANNERS_META := &"skill_banners"

## VOLLEY II's arrows ([slot, pos, vel] each) and the foes whose guard is down (their pos) in the snapshot the arena
## drew last, found once a frame for its hits (on_hit).
static var _volleys: Array = []
static var _exposed: Array = []
static var _hits_frame := -1


# ============================================================ EVENTS ===

## EV_SKILL (a class skill): its name over the hero ("PROVOKE!"), unless this same cast is the first time this run her
## second effect acts (`evs`, the batch it came in, holds that EV_SECOND: its name takes the place); PROVOKE's crimson
## ring to its radius; AEGIS's shield, kept for its seconds on the heroes in its radius (draw_over_wizards);
## SANCTUARY's ring of light to its radius. Each hero the skill makes unhurt is drawn steady while that lasts.
static func skill_event(a: Arena, ev: Array, pos: Vector2, evs: Array = []) -> void:
	var slot := int(ev[3])
	var sk := int(ev[4])
	if not _first_second_in(evs, slot):
		a.fx.text(pos + Vector2(0, -10), Classes.skill_name(sk) + "!", G.player_fx(slot), 1.0, 1)
	var me: Dictionary = a.vp.get(slot, {})
	var at: Vector2 = me.get("pos", pos)
	var safe := _skill_meta_dict(a, SAFE_META)
	match sk:
		Classes.SK_PROVOKE:
			var r := Classes.skill_value(sk, "radius")
			a.fx.ring(at, 6.0, r, 0.35, TAUNT_RED, 2.0)
			a.fx.ring(at, 2.0, r * 0.7, 0.3, TAUNT_DEEP, 1.0)
			safe[slot] = [a.time + Classes.skill_value(sk, "safe"), sk]
			Sfx.play("charge", -6.0, 0.8, 0.2)
		Classes.SK_VOLLEY:
			safe[slot] = [a.time + Classes.skill_value(sk, "safe"), sk]
		Classes.SK_AEGIS:
			var covered: Array = []
			for q: Dictionary in a.vp.values():
				if q.get("alive", false) and (q.pos as Vector2).distance_to(at) <= Classes.skill_value(sk, "radius"):
					covered.append(int(q.slot))
					safe[int(q.slot)] = [a.time + Classes.skill_value(sk, "safe"), sk]
			_shields(a)[slot] = [a.time, covered, Classes.has_second(int(me.get("cls_level", 0)))]
			a.fx.ring(at, 4.0, Classes.skill_value(sk, "radius"), 0.3, AEGIS_GOLD, 2.0)
			Sfx.play("orbit", -4.0, 0.8, 0.2)
		Classes.SK_SANCTUARY:
			a.fx.ring(at, 4.0, Classes.skill_value(sk, "radius"), 0.5, HOLY_GOLD, 2.0)
			a.fx.burst(at + Vector2(0, -6), 16, 50.0, 0.8, 1.5, HOLY_WHITE, HOLY_GOLD, true, -30.0, true)


## True when `evs` (one batch of events) holds slot `slot`'s first second effect of the run (EV_SECOND + SECOND_FIRST).
static func _first_second_in(evs: Array, slot: int) -> bool:
	for e: Variant in evs:
		if int(e[0]) == World.EV_SECOND and int(e[3]) == slot and int(e[4]) >= WorldPlayers.SECOND_FIRST:
			return true
	return false


## EV_SECOND: what the second effect looks like where it acts and, the first time this run, its name over the hero on
## its plate (in place of the cast's word: skill_event).
static func second_event(a: Arena, ev: Array, pos: Vector2) -> void:
	var slot := int(ev[3])
	var code := int(ev[4])
	var sk := code % WorldPlayers.SECOND_FIRST
	var me: Dictionary = a.vp.get(slot, {})
	var hero: Vector2 = me.get("pos", pos)
	match sk:
		Classes.SK_NOVA:
			_frost_foes(a, hero)
		Classes.SK_PROVOKE:
			_break_guards(a, hero)
		Classes.SK_VOLLEY:
			a.fx.flash(pos, 10.0, VOLLEY_GOLD, 0.12)
			a.fx.burst(pos, 10, 90.0, 0.3, 1.0, VOLLEY_HOT, VOLLEY_GOLD, true, 0.0, true)
			Sfx.play("arrow", -2.0, 1.35, 0.05)
			Sfx.play("zap", -10.0, 1.6, 0.05)
		Classes.SK_SANCTUARY:
			_holy_beam(a, slot, pos)
		Classes.SK_AEGIS:
			_shields(a).erase(slot)
	if code >= WorldPlayers.SECOND_FIRST and not me.is_empty():
		_second_banner(a, slot, hero, sk)


## The second effect's name rises over the hero, the first time this run: gold words with a white pop (Fx.text, so the
## other words keep clear of it), on a dark plate with a gold rim, a gold diamond at each end and her seat's colour
## under it, drawn under the words, over the rings and under the heroes (_draw_banners).
static func _second_banner(a: Arena, slot: int, hero: Vector2, sk: int) -> void:
	var words := Classes.second_name(sk)
	# Room for the plate round its words: each word already up keeps the plate's reach (banner_box) and a gap clear
	# while the name finds its spot (Fx.keep_clear lifts it over them).
	var n := a.fx.keep_clear.size()
	for up: Array in a.fx.texts:
		var reach := BANNER_PAD + BANNER_TIP + Fx.TEXT_GAP
		a.fx.keep_clear.append(Fx.word_rect(up[0], String(up[1]), int(up[5])).grow_individual(reach,
			BANNER_PAD + 1.0 + Fx.TEXT_GAP, reach, BANNER_PAD + Fx.TEXT_GAP))
	a.fx.text(hero + Vector2(0, -SECOND_RISE), words, SECOND_GOLD, SECOND_LIFE, 1, SECOND_POP)
	a.fx.keep_clear.resize(n)
	var t: Array = a.fx.texts.back() if not a.fx.texts.is_empty() else []
	if not t.is_empty() and String(t[1]) == words:
		_skill_meta_list(a, BANNERS_META).append([t, slot])
	Sfx.play("level_up", -6.0, 1.25, 0.3)


## EV_NOVA's look by its b (WorldPlayers.NOVA_*): the nova in her colour; NOVA II's with a ring of frost to its reach
## and ice flung out; AEGIS II's in the shield's gold, with a small flash on her and no pale disc over the room, two gold
## rings to the blast's reach and the shield's shards. Returns the colour the screen washes (skill_wash).
static func nova_look(a: Arena, pos: Vector2, slot: int, look: int) -> Color:
	var col := G.player_fx(slot)
	match look:
		WorldPlayers.NOVA_FROST:
			a.fx.nova(pos, col)
			a.fx.ring(pos, 4.0, NOVA_REACH, 0.75, FROST_BLUE, 3.0)
			for i: int in range(28):
				var d := Vector2.from_angle(i * TAU / 28.0 + a._fx_rng.randf() * 0.2)
				a.fx.spawn(pos + d * 8.0, d * a._fx_rng.randf_range(120.0, 230.0), a._fx_rng.randf_range(0.4, 0.75), 1.0,
					FROST_WHITE, FROST_DEEP, true, 3.5)
			Sfx.play("shoot_frost", -2.0, 0.55, 0.1)
			return col.lerp(FROST_BLUE, 0.6)
		WorldPlayers.NOVA_AEGIS:
			a.fx.flash(pos, AEGIS_FLASH, AEGIS_PALE, 0.18)
			a.fx.ring(pos, 12.0, NOVA_REACH, 0.5, AEGIS_GOLD, 4.0)
			a.fx.ring(pos, 6.0, NOVA_REACH * 0.8, 0.6, AEGIS_PALE, 2.0)
			for i: int in range(18):
				var d := Vector2.from_angle(i * TAU / 18.0)
				a.fx.spawn(pos + d * AEGIS_R, d * a._fx_rng.randf_range(140.0, 210.0), a._fx_rng.randf_range(0.35, 0.6), 2.0,
					AEGIS_PALE, AEGIS_DEEP, true, 3.0, 0.0, 1.0, true)
			for i: int in range(24):
				var d := Vector2.from_angle(a._fx_rng.randf() * TAU)
				a.fx.spawn(pos, d * a._fx_rng.randf_range(160.0, 280.0), a._fx_rng.randf_range(0.3, 0.6), 1.0,
					Color.WHITE, AEGIS_GOLD, true, 4.0, 0.0, 0.0, true)
			Sfx.play("gong", -6.0, 1.3, 0.1)
			return AEGIS_GOLD
	a.fx.nova(pos, col)
	return col


## The screen's wash for a nova of look `look` (EV_NOVA's b) in colour `col`: the nova's own (ArenaDrawArcana.nova_wash),
## but AEGIS II's burst washes only AEGIS_WASH of the screen, so the fight stays in view.
static func skill_wash(a: Arena, col: Color, look: int) -> Color:
	var wash := ArenaDrawArcana.nova_wash(a, col)
	if look == WorldPlayers.NOVA_AEGIS:
		wash.a = minf(wash.a, AEGIS_WASH)
	return wash


## EV_HIT (`pos`, by slot `slot`): a hit right by one of VOLLEY II's arrows is that arrow passing through the foe: a gold
## slash along its flight through the foe (_draw_streaks), a white flash and sparks where it comes out. A hit on a foe
## whose guard PROVOKE II broke throws a crimson spark (_crit_spark).
static func on_hit(a: Arena, pos: Vector2, slot: int) -> void:
	if slot < 0:
		return
	_hit_cache(a)
	for v: Array in _volleys:
		if int(v[0]) != slot or (v[1] as Vector2).distance_to(pos) > PIERCE_NEAR:
			continue
		var dn := (v[2] as Vector2).normalized()
		_skill_meta_list(a, STREAKS_META).append([pos, dn, a.time])
		a.fx.flash(pos + dn * 4.0, 6.0, VOLLEY_HOT, 0.08)
		for i: int in range(3):
			a.fx.spawn(pos + dn * 5.0, dn.rotated(a._fx_rng.randf_range(-0.5, 0.5)) * a._fx_rng.randf_range(60.0, 120.0),
				0.18, 1.0, VOLLEY_HOT, VOLLEY_GOLD, true, 4.0)
		break
	for at: Vector2 in _exposed:
		if at.distance_to(pos) <= EXPOSED_NEAR:
			_crit_spark(a, pos)
			break


## Finds, once a frame, VOLLEY II's arrows and the foes whose guard is down in the snapshot the arena drew last.
static func _hit_cache(a: Arena) -> void:
	var f := Engine.get_process_frames()
	if _hits_frame == f:
		return
	_hits_frame = f
	_volleys.clear()
	_exposed.clear()
	for s: Array in a.vs:
		if s.size() > 9 and s[9]:
			_volleys.append([int(s[3]), s[1], s[2]])
	for e: Dictionary in a.ve.values():
		if int(e.get("status", 0)) & World.STATUS_EXPOSED:
			_exposed.append(e.pos)


## PROVOKE II: a hit on a foe whose guard is down: a crimson star bursts from it, white at its heart.
static func _crit_spark(a: Arena, pos: Vector2) -> void:
	a.fx.flash(pos, 7.0, TAUNT_RED, 0.1)
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		a.fx.spawn(pos, d * 110.0, 0.14, 1.5, CRACK_WHITE, TAUNT_RED, true, 6.0, 0.0, 0.5, true)


## NOVA II: each foe in the blast's reach is marked frozen (its coat and snowflake, while its slow lasts) and sheds a
## puff of ice as the blast throws it back.
static func _frost_foes(a: Arena, at: Vector2) -> void:
	for e: Dictionary in a.ve.values():
		var p: Vector2 = e.pos
		if p.distance_to(at) > NOVA_REACH:
			continue
		e["nova_frost"] = true
		a.fx.burst(p + Vector2(0, -5), 6, 45.0, 0.6, 1.0, FROST_WHITE, FROST_BLUE, true, 30.0)


## PROVOKE II: each foe the provoke holds cracks: a crimson-gold flash on its guard; a gold ring to the provoke's radius.
static func _break_guards(a: Arena, at: Vector2) -> void:
	var r := Classes.skill_value(Classes.SK_PROVOKE, "radius")
	for e: Dictionary in a.ve.values():
		var p: Vector2 = e.pos
		if p.distance_to(at) > r:
			continue
		var top := p + Vector2(0, -float(SpritesEnemies.TOP[int(e.type)]) - MARK_LIFT)
		a.fx.flash(top, 6.0, CRACK_GOLD, 0.15)
		a.fx.burst(top, 4, 50.0, 0.3, 1.0, CRACK_WHITE, TAUNT_RED, true, 60.0)
	a.fx.ring(at, 10.0, r, 0.45, CRACK_GOLD, 1.0)
	Sfx.play("hit", -2.0, 0.6, 0.05)


## SANCTUARY II: a beam of gold light runs from the priest (slot `slot`) across the room to the fallen she raises at `to`,
## holds and fades (_draw_beams: both its ends follow them), motes rise along it, and a column of light stands on the
## fallen as she gets up (it follows her); her "DOWN!" words go.
static func _holy_beam(a: Arena, slot: int, to: Vector2) -> void:
	var fallen := _fallen_at(a, to, slot)
	var from: Vector2 = (a.vp.get(slot, {}) as Dictionary).get("pos", to)
	var pillar: Array = [to + Vector2(0, 2), HOLY_PILLAR, HOLY_PILLAR, HOLY_BEAM, HOLY_PILLAR_WIDE]
	a.fx.pillars.append(pillar)
	_skill_meta_list(a, BEAMS_META).append([slot, fallen, a.time, from, to, pillar])
	var src := from + Vector2(0, -10)
	var dst := to + Vector2(0, -6)
	var n := maxi(2, int(src.distance_to(dst) / BEAM_MOTES))
	for i: int in range(n + 1):
		var k := float(i) / n
		a.fx.spawn(src.lerp(dst, k), Vector2(0, -a._fx_rng.randf_range(6.0, 16.0)), 0.4 + 0.5 * k, 1.0,
			HOLY_WHITE, HOLY_BEAM, true, 1.0, -6.0, 0.0, true)
	a.fx.flash(dst, 18.0, HOLY_WHITE, 0.25)
	a.fx.ring(to, 4.0, 30.0, 0.6, HOLY_BEAM, 2.0)
	for i: int in range(14):
		a.fx.spawn(to + Vector2(a._fx_rng.randf_range(-6.0, 6.0), 0), Vector2(0, -a._fx_rng.randf_range(50.0, 110.0)),
			a._fx_rng.randf_range(0.6, 1.0), 1.5, HOLY_WHITE, HOLY_GOLD, true, 1.0, 0.0, 0.0, true)
	if fallen >= 0:
		_quiet_down_words(a, fallen)
	Sfx.play("bell_toll", -6.0, 1.5, 0.3)


## The slot of the hero nearest `at` (within FALLEN_NEAR px) other than `priest`: the fallen she raises there (the
## snapshot of the step she rose in is in the view before its events, so she already stands), or -1.
static func _fallen_at(a: Arena, at: Vector2, priest: int) -> int:
	var best := -1
	var near := FALLEN_NEAR
	for q: Dictionary in a.vp.values():
		var d := (q.pos as Vector2).distance_to(at)
		if int(q.slot) != priest and d <= near:
			best = int(q.slot)
			near = d
	return best


## Her fall's "P<n> DOWN!" words fade at once: she is getting up.
static func _quiet_down_words(a: Arena, slot: int) -> void:
	var words := "P%d DOWN!" % (slot + 1)
	for t: Array in a.fx.texts:
		if String(t[1]) == words:
			t[3] = minf(float(t[3]), 0.15)


# ============================================================= MARKS ===

## On the wizards' layer, with the hex's and LODESTAR's marks: over each foe a PROVOKE holds its mark, PROVOKE's anger
## mark or, while its guard is down (PROVOKE II), the shield with the falling arrow, which flares as each hit lands;
## over each foe NOVA II froze, while its slow lasts, a snowflake (above the guard's mark when both), and ice glinting.
static func draw_marks(a: Arena, ci: CanvasItem) -> void:
	for e: Dictionary in a.ve.values():
		var st := int(e.get("status", 0))
		if st & World.STATUS_TAUNT == 0 and not e.has("nova_frost"):
			continue
		var lift := MARK_LIFT + (MARK_OVER_HEX if st & World.ST_HEXED else 0.0) + (6.0 if e.get("elite", false) else 0.0)
		var top := (e.pos as Vector2) + Vector2(0, -float(SpritesEnemies.TOP[int(e.type)]) + roundf(sin(a.time * 4.0 + float(e.t))))
		if st & World.STATUS_TAUNT != 0:
			var exposed := st & World.STATUS_EXPOSED != 0
			var hit := float(e.get("flash", 0.0)) > 0.0
			_draw_rows(ci, EXPOSED_MARK if exposed else TAUNT_MARK, top + Vector2(0, -lift - (1.0 if hit and exposed else 0.0)),
				_taunt_pal(hit and exposed))
			lift += float((EXPOSED_MARK if exposed else TAUNT_MARK).size()) + 1.0
		_draw_frost(a, ci, e, top, lift)


## NOVA II's frost on the foe `e` while its slow lasts (its flag goes when the slow does): the snowflake `lift` px over
## its `top`, flickering out over the last MARK_FADE s, and two glints of ice on its body.
static func _draw_frost(a: Arena, ci: CanvasItem, e: Dictionary, top: Vector2, lift: float) -> void:
	if not e.get("nova_frost", false):
		return
	var left := float(e.get("slow", 0.0))
	if left <= 0.0:
		e.erase("nova_frost")
		return
	if left < MARK_FADE and int(a.time * 12.0) % 2 == 0:
		return
	_draw_rows(ci, FROST_MARK, top + Vector2(0, -lift), {"W": FROST_WHITE, "B": FROST_BLUE}, FROST_INK)
	var h := float(SpritesEnemies.TOP[int(e.type)])
	var seed_t := float(e.t)
	for i: int in range(2):
		if int(a.time * 6.0 + seed_t * 3.0 + i * 2.0) % 3 == 0:
			continue
		var g := (e.pos as Vector2) + Vector2(sin(seed_t * 7.0 + i * 2.6) * 4.0, -h * (0.35 + 0.3 * i))
		Sprites.rect(ci, Rect2(g.round(), Vector2(1, 1)), FROST_WHITE)
		Sprites.rect(ci, Rect2(g.round() + Vector2(0, 1), Vector2(1, 1)), Color(FROST_BLUE, 0.7))


## NOVA II's coat of ice on foe `e` (drawn from `key` at `feet`, right after its sprite: ArenaDrawEnemies._draw_enemy)
## while its slow lasts: its own shape in pale ice over it, see-through, with a shimmer running across the crowd; it
## flickers out over the last MARK_FADE s. A foe drawn from a still picture has no such shape and keeps its tint.
static func draw_frost_coat(a: Arena, ci: CanvasItem, e: Dictionary, key: String, feet: Vector2) -> void:
	if not e.get("nova_frost", false):
		return
	var left := float(e.get("slow", 0.0))
	if left <= 0.0 or (left < MARK_FADE and int(a.time * 12.0) % 2 == 0):
		return
	var k := FROST_COAT_A + FROST_SHIMMER * sin(a.time * 5.0 + float(e.t) * 3.0)
	Sprites.draw_at(ci, key, feet, bool(e.get("flip", false)), true, Color(FROST_COAT, k))


## PROVOKE's mark colours (R red, D deep, W the arrow, K ink); `flare` (a hit lands) lights the red and golds the arrow.
static func _taunt_pal(flare: bool) -> Dictionary:
	return {"R": TAUNT_RED.lightened(0.35) if flare else TAUNT_RED, "D": TAUNT_DEEP, "W": CRACK_GOLD if flare else CRACK_WHITE,
		"K": TAUNT_INK}


## The tint a foe's sprite takes from its PROVOKE: PROVOKE II's broken guard pulses crimson; nothing otherwise.
static func enemy_tint(a: Arena, e: Dictionary) -> Color:
	if int(e.get("status", 0)) & World.STATUS_EXPOSED == 0:
		return Color.WHITE
	return Color.WHITE.lerp(EXPOSED_TINT, 0.55 + 0.45 * sin(a.time * 6.0 + float(e.t)))


## Draws a mark, one row of pixels a string ("." clear, each other letter its colour in `pal`), with the middle of its
## bottom row at `at`, one rectangle a run of one letter; an `ink` colour is laid 1 px under it first.
static func _draw_rows(ci: CanvasItem, rows: Array[String], at: Vector2, pal: Dictionary, ink := Color(0, 0, 0, 0)) -> void:
	var wide := rows[0].length()
	var top := (at - Vector2(wide * 0.5, rows.size())).round()
	for pass_i: int in range(2 if ink.a > 0.0 else 1):
		var under := pass_i == 0 and ink.a > 0.0
		for y: int in range(rows.size()):
			var row := rows[y]
			var x := 0
			while x < wide:
				var ch := row[x]
				var run := 1
				while x + run < wide and row[x + run] == ch:
					run += 1
				if ch != ".":
					var col: Color = ink if under else pal.get(ch, ink)
					Sprites.rect(ci, Rect2(top.x + x, top.y + y + (1 if under else 0), run, 1), col)
				x += run


# ====================================================== HEROES' LOOK ===

## True while hero `p` (a view player) is inside the unhurt seconds of a skill the arena saw cast (PROVOKE's, VOLLEY's
## roll, an AEGIS that covers her): she is drawn steady then, not blinking out (ArenaDrawWorld._draw_player), so the
## hero who made the moment is in it.
static func skill_steady(a: Arena, p: Dictionary) -> bool:
	var row: Variant = _skill_meta_dict(a, SAFE_META).get(int(p.get("slot", -1)))
	return row is Array and a.time < float((row as Array)[0])


## On the wizards' layer, before the wizards: the plates under the second effects' names (over the rings, so no ring
## runs through the words, and under the heroes, so a hero who walks into one is still seen).
static func draw_under_wizards(a: Arena, ci: CanvasItem) -> void:
	_draw_banners(a, ci)


## On the wizards' layer, over the wizards: VOLLEY II's slashes and AEGIS's rims.
static func draw_over_wizards(a: Arena, ci: CanvasItem) -> void:
	_draw_streaks(a, ci)
	_draw_shields(a, ci)


## On the shots' layer (it adds light, under the wizards): the shields' rim light, PROVOKE's crimson at the knight's
## feet and SANCTUARY II's beams.
static func draw_glows(a: Arena, ci: CanvasItem) -> void:
	_draw_shield_light(a, ci)
	_draw_taunt_aura(a, ci)
	_draw_beams(a, ci)


## The shields this arena saw cast and still holding (slot -> [cast time, covered slots, level 5]).
static func _shields(a: Arena) -> Dictionary:
	return _skill_meta_dict(a, SHIELDS_META)


## A dictionary (or a list) the arena keeps in its meta under `key`, made empty the first time.
static func _skill_meta_dict(a: Arena, key: StringName) -> Dictionary:
	if not a.has_meta(key):
		a.set_meta(key, {})
	return a.get_meta(key)


static func _skill_meta_list(a: Arena, key: StringName) -> Array:
	if not a.has_meta(key):
		a.set_meta(key, [])
	return a.get_meta(key)


## How far through its seconds the shield `row` is (0 cast, 1 over), or -1 when it no longer holds.
static func _shield_k(a: Arena, row: Array) -> float:
	var k := (a.time - float(row[0])) / Classes.skill_value(Classes.SK_AEGIS, "safe")
	return k if k >= 0.0 and k < 1.0 else -1.0


## How far into its swell (0 to 1) the shield `row` cast by `slot` is on hero `qs` with `left` s to go: only a level 5
## paladin's own shield swells, over its last AEGIS_SWELL s; 0 otherwise.
static func _dome_swell(row: Array, qs: int, slot: int, left: float) -> float:
	if not bool(row[2]) or qs != slot or left >= AEGIS_SWELL:
		return 0.0
	return 1.0 - left / AEGIS_SWELL


## The rim's radius on hero `qs` at swell `u`: AEGIS_R, a pixel's breath while it holds, AEGIS_GROW more at the burst.
static func _dome_r(a: Arena, qs: int, u: float) -> float:
	return AEGIS_R + u * AEGIS_GROW + (1.0 if int(a.time * 8.0 + qs) % 2 == 0 else 0.0) * (1.0 - u)


## The points of an ellipse round `c` of radius `r` (flattened by AEGIS_FLAT), pixel-snapped, closed.
static func _dome_pts(c: Vector2, r: float) -> PackedVector2Array:
	var segs := 24
	var pts := PackedVector2Array()
	for i: int in range(segs + 1):
		var ang := i * TAU / segs
		pts.append((c + Vector2(cos(ang) * r, sin(ang) * r * AEGIS_FLAT)).round())
	return pts


## AEGIS's shield on each hero it covers while it holds: a gold rim over a deep gold one, with its sheen turning round
## it, nothing over the hero herself; it flickers out in its last moments, but a level 5 paladin's own swells, its rim
## pulsing faster and whiter, about to burst.
static func _draw_shields(a: Arena, ci: CanvasItem) -> void:
	var gone: Array = []
	var shields := _shields(a)
	for slot: int in shields:
		var row: Array = shields[slot]
		var k := _shield_k(a, row)
		if k < 0.0:
			gone.append(slot)
			continue
		var left := (1.0 - k) * Classes.skill_value(Classes.SK_AEGIS, "safe")
		for qs: int in row[1]:
			var q: Dictionary = a.vp.get(qs, {})
			if q.is_empty() or not q.get("alive", false):
				continue
			var u := _dome_swell(row, qs, slot, left)
			if u <= 0.0 and left < AEGIS_FLICKER and int(a.time * 16.0) % 2 == 0:
				continue
			var c: Vector2 = (q.pos as Vector2) + Vector2(0, -8)
			var r := _dome_r(a, qs, u)
			var pts := _dome_pts(c, r)
			ci.draw_polyline(pts, Color(AEGIS_DEEP, 0.6), 3.0)
			var rim := AEGIS_GOLD.lerp(AEGIS_PALE, u)
			if u > 0.0 and int(a.time * (6.0 + 18.0 * u)) % 2 == 0:
				rim = Color.WHITE
			ci.draw_polyline(pts, Color(rim, 0.95), 1.0)
			var spin := a.time * (3.0 + 6.0 * u) + float(qs)
			ci.draw_arc(c, r - 2.0, spin, spin + 0.9, 6, Color(AEGIS_PALE, 0.8), 1.0)
	for s: int in gone:
		shields.erase(s)


## The shields' light, under the heroes: a soft gold band along each rim and, as a level 5 paladin's own swells, motes
## of gold drawn in to it from round about.
static func _draw_shield_light(a: Arena, ci: CanvasItem) -> void:
	var shields := _shields(a)
	for slot: int in shields:
		var row: Array = shields[slot]
		var k := _shield_k(a, row)
		if k < 0.0:
			continue
		var left := (1.0 - k) * Classes.skill_value(Classes.SK_AEGIS, "safe")
		for qs: int in row[1]:
			var q: Dictionary = a.vp.get(qs, {})
			if q.is_empty() or not q.get("alive", false):
				continue
			var u := _dome_swell(row, qs, slot, left)
			var c: Vector2 = (q.pos as Vector2) + Vector2(0, -8)
			var r := _dome_r(a, qs, u)
			ci.draw_polyline(_dome_pts(c, r), Color(AEGIS_GOLD, 0.22 + 0.3 * u), 5.0)
			if u <= 0.0:
				continue
			for i: int in range(10):
				var f := fmod(a.time * 2.5 + i * 0.31, 1.0)
				var ang := i * TAU / 10.0 + a.time * 1.2
				var rr := r * (1.9 - 0.9 * f)
				var m := c + Vector2(cos(ang) * rr, sin(ang) * rr * AEGIS_FLAT)
				Sprites.rect(ci, Rect2(m.round(), Vector2(1, 1)), Color(AEGIS_PALE, u * f))


## While PROVOKE's safe seconds run: a crimson ring at the knight's feet, pulsing (nothing can hurt her; she is drawn
## steady, skill_steady).
static func _draw_taunt_aura(a: Arena, ci: CanvasItem) -> void:
	var safe := _skill_meta_dict(a, SAFE_META)
	for slot: int in safe:
		var row: Array = safe[slot]
		if int(row[1]) != Classes.SK_PROVOKE or a.time >= float(row[0]):
			continue
		var q: Dictionary = a.vp.get(slot, {})
		if q.is_empty() or not q.get("alive", false):
			continue
		var left := float(row[0]) - a.time
		var pulse := 0.5 + 0.5 * sin(a.time * 10.0)
		var c: Vector2 = (q.pos as Vector2) + Vector2(0, 1)
		var pts := PackedVector2Array()
		for i: int in range(21):
			var ang := i * TAU / 20.0
			pts.append((c + Vector2(cos(ang) * (TAUNT_AURA.x + pulse), sin(ang) * (TAUNT_AURA.y + pulse * 0.5))).round())
		ci.draw_polyline(pts, Color(TAUNT_RED, (0.35 + 0.35 * pulse) * minf(1.0, left / MARK_FADE)), 2.0)


## SANCTUARY II's beams: from the priest to the fallen she raises, it runs out over BEAM_RUN s, then holds and fades: a
## soft 3 px band of gold with a white core and glows along it, a bright head where it meets her. Both ends follow
## them, and the beam's column stays on the raised hero for its life.
static func _draw_beams(a: Arena, ci: CanvasItem) -> void:
	var list := _skill_meta_list(a, BEAMS_META)
	if list.is_empty():
		return
	var keep: Array = []
	for b: Array in list:
		var age := a.time - float(b[2])
		if age < 0.0 or age >= HOLY_PILLAR:
			continue
		keep.append(b)
		var from: Vector2 = (a.vp.get(int(b[0]), {}) as Dictionary).get("pos", b[3])
		var to: Vector2 = b[4]
		if int(b[1]) >= 0:
			to = (a.vp.get(int(b[1]), {}) as Dictionary).get("pos", to)
		(b[5] as Array)[0] = to + Vector2(0, 2)
		if age >= BEAM_LIFE:
			continue
		var src := from + Vector2(0, -10)
		var tip := src.lerp(to + Vector2(0, -6), clampf(age / BEAM_RUN, 0.0, 1.0))
		var fade := 1.0 - clampf((age - BEAM_RUN) / (BEAM_LIFE - BEAM_RUN), 0.0, 1.0)
		Sprites.line(ci, src, tip, Color(HOLY_BEAM, 0.45 * fade), 1)
		Sprites.line(ci, src, tip, Color(HOLY_WHITE, 0.95 * fade))
		var n := maxi(1, int(src.distance_to(tip) / 14.0))
		for i: int in range(n + 1):
			Sprites.glow(ci, src.lerp(tip, float(i) / n), 6.0, Color(HOLY_BEAM, 0.22 * fade))
		Sprites.glow(ci, tip, 9.0, Color(HOLY_WHITE, 0.6 * fade))
	a.set_meta(BEAMS_META, keep)


## VOLLEY II's slashes, over the foes: a deep gold band with a gold core along the arrow's flight through each foe it
## passed, fading over PIERCE_LIFE s, longer on the side it came out of.
static func _draw_streaks(a: Arena, ci: CanvasItem) -> void:
	var list := _skill_meta_list(a, STREAKS_META)
	if list.is_empty():
		return
	var keep: Array = []
	for s: Array in list:
		var age := a.time - float(s[2])
		if age < 0.0 or age >= PIERCE_LIFE:
			continue
		keep.append(s)
		var f := 1.0 - age / PIERCE_LIFE
		var p: Vector2 = s[0]
		var dn: Vector2 = s[1]
		Sprites.line(ci, p - dn * PIERCE_HALF, p + dn * PIERCE_HALF * 1.6, Color(PIERCE_BAND, 0.8 * f), 1)
		Sprites.line(ci, p - dn * PIERCE_HALF, p + dn * PIERCE_HALF * 1.6, Color(PIERCE_CORE, f))
	a.set_meta(STREAKS_META, keep)


## VOLLEY II's arrow, on the shots' layer: a gold shaft with a white-hot head and gold fletching, and the streak it
## leaves, a 3 px band of gold fading behind it; a little warm light at its head, no halo round it.
static func draw_volley_arrow(_a: Arena, ci: CanvasItem, p: Vector2, v: Vector2, light := 1.0) -> void:
	var dn := v.normalized()
	var side := dn.orthogonal() * 2.0
	var tail := p - dn * VOLLEY_SHAFT
	Sprites.line(ci, p - dn * VOLLEY_STREAK, tail, Color(VOLLEY_GOLD, 0.2 * light), 1)
	Sprites.line(ci, p - dn * (VOLLEY_STREAK * 0.7), tail, Color(VOLLEY_GOLD, 0.35 * light))
	Sprites.glow(ci, p - dn * 2.0, 3.0, Color(VOLLEY_GOLD, 0.45 * light))
	Sprites.line(ci, tail, p, Color(VOLLEY_GOLD, lerpf(1.0, light, 0.7)))
	Sprites.line(ci, p - dn, p + dn * 2.0, Color(VOLLEY_HOT, lerpf(1.0, light, 0.7)))
	Sprites.line(ci, tail, tail - dn * 2.0 + side, Color(VOLLEY_GOLD, 0.8))
	Sprites.line(ci, tail, tail - dn * 2.0 - side, Color(VOLLEY_GOLD, 0.8))


## The second effects' names on their plates while their words last: a dark plate under the words (Fx.word_rect, a
## little wider), a 1 px gold rim, a gold diamond at each end, and the hero's seat colour along its foot; it fades with
## the words.
static func _draw_banners(a: Arena, ci: CanvasItem) -> void:
	var list := _skill_meta_list(a, BANNERS_META)
	if list.is_empty():
		return
	var keep: Array = []
	for b: Array in list:
		var t: Array = b[0]
		if float(t[3]) <= 0.0:
			continue
		keep.append(b)
		var k := float(t[3]) / float(t[4])
		var al := 1.0 if k >= 0.3 else k / 0.3
		var box := _plate_box(t)
		var gold := Color(SECOND_GOLD, al)
		Sprites.rect(ci, box, Color(BANNER_INK, 0.85 * al))
		_plate_rim(ci, box, gold)
		var mid := roundf(box.get_center().y)
		_plate_diamond(ci, Vector2(box.position.x - BANNER_TIP + 1.0, mid), gold)
		_plate_diamond(ci, Vector2(box.end.x + BANNER_TIP - 2.0, mid), gold)
		Sprites.rect(ci, Rect2(box.position.x + 3.0, box.end.y, box.size.x - 6.0, 1.0), Color(G.player_color(int(b[1])), al))
	a.set_meta(BANNERS_META, keep)


## The plate under words `t` (an Fx.texts row): their box, BANNER_PAD wider all round, on whole pixels.
static func _plate_box(t: Array) -> Rect2:
	var box := Fx.word_rect(t[0], String(t[1]), int(t[5])).grow(BANNER_PAD)
	return Rect2(box.position.round(), box.size.round())


## All a plate takes on screen (_draw_banners): the plate, its diamonds BANNER_TIP past each end and its seat line under it.
static func banner_box(t: Array) -> Rect2:
	return _plate_box(t).grow_individual(BANNER_TIP, 0.0, BANNER_TIP, 1.0)


## Each frame, as the wizards' boxes are (ArenaDrawFx._emit_trails): a word that rises while a plate is up goes over the
## whole plate, a gap clear (Fx.keep_clear), as it goes over a wizard.
static func keep_banners_clear(a: Arena) -> void:
	for b: Array in _skill_meta_list(a, BANNERS_META):
		var t: Array = b[0]
		if float(t[3]) > 0.0:
			a.fx.keep_clear.append(banner_box(t).grow(Fx.TEXT_GAP))


## A 1 px rim round rectangle `r`.
static func _plate_rim(ci: CanvasItem, r: Rect2, c: Color) -> void:
	Sprites.rect(ci, Rect2(r.position, Vector2(r.size.x, 1.0)), c)
	Sprites.rect(ci, Rect2(r.position.x, r.end.y - 1.0, r.size.x, 1.0), c)
	Sprites.rect(ci, Rect2(r.position.x, r.position.y + 1.0, 1.0, r.size.y - 2.0), c)
	Sprites.rect(ci, Rect2(r.end.x - 1.0, r.position.y + 1.0, 1.0, r.size.y - 2.0), c)


## A 3 px diamond (a plus) centred on `at`.
static func _plate_diamond(ci: CanvasItem, at: Vector2, c: Color) -> void:
	Sprites.rect(ci, Rect2(at.x - 1.0, at.y, 3.0, 1.0), c)
	Sprites.rect(ci, Rect2(at.x, at.y - 1.0, 1.0, 3.0), c)
