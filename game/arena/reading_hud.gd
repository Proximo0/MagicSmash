class_name ArenaReadingHud
extends RefCounted
## Arena: the Swords' and Pentacles' Readings (job R2b) and the ladder's marks on the HUD strip and its banners, over
## the seats' panels (draw_hud, called with the lessons' marks: ArenaDrawWorld._draw_hint): the stars and coins that fly
## from a wizard to her panel (fly) and the flash where they land, ACE OF SWORDS's charges, THREE OF SWORDS's sword after
## her hearts, FOUR OF PENTACLES's heart that fills with gold, the plates by the clock (TEN OF SWORDS's blades to come,
## TEN OF PENTACLES's step), the Readings' banners held solid with TEN OF PENTACLES's rule under it, NINE OF PENTACLES's
## two item boxes tied together (chest_link), and the SEAL VIII win's gold rim and crown on her panel. The card on the
## HUD is job R3's. Static helpers: `a` is the Arena; the clocks live in ArenaReadingMarks' state.

## ArenaHud's panel rows: the hearts' row and their step, the charges' first mark and their step, the gold's row, px.
const HEARTS_Y := 10.0
const HEART_STEP := 7.0
const CHARGES_X := 72.0
const CHARGE_STEP := 7.0
const CHARGES_SHOWN := 4
const GOLD_Y := 17.0
## A charge flashes this long once a star lands on it, s (white for its first CHARGE_WHITE s); her gold heart and her
## gold counter for GOLD_FLASH s.
const CHARGE_FLASH := 1.2
const CHARGE_WHITE := 0.2
const GOLD_FLASH := 0.9
## What flies to the panel: a nova star to a charge, a coin to the gold, a heart to a heart of her strip. A flight
## takes FLY_TIME s, the next of a handful leaves FLY_STAGGER s after; ACE OF PENTACLES throws FLY_COINS; a landing's
## rays live LAND_LIFE s. A big one (a moment's, job R4) starts BIG_SCALE times its size and shrinks to it as it lands,
## BIG_SLOW times as long on its way, with a glow.
const FLY_NOVA := 0
const FLY_COIN := 1
const FLY_HEART := 2
const FLY_TIME := 0.55
const FLY_STAGGER := 0.12
const FLY_COINS := 5
const LAND_LIFE := 0.3
const BIG_SCALE := 3
const BIG_SLOW := 1.5
## THREE OF SWORDS on the strip as the run starts: the hearts past the cap flash white, then break in two and fall,
## CAP_STRIP_LIFE s in all (white for CAP_STRIP_WHITE), the sword after the last heart dropping in over CAP_DROP s.
const CAP_STRIP_LIFE := 1.8
const CAP_STRIP_WHITE := 0.45
const CAP_DROP := 0.25
## The plates by the clock: TEN OF SWORDS's count blinks its last seconds.
const PLATE_URGENT := 5.0
const CRYSTAL := Color("8bdcff")
## NINE OF PENTACLES's chains between two item boxes stand this far either side of their middle, px (inside the
## narrowest box).
const CHAIN_X := 16.0
const GOLD_EMPTY := Color("5a3c18")
## FOUR OF PENTACLES's heart, 7 by 6 px: each row top down, its runs [from x, width]; it fills from the bottom row up.
const GOLD_HEART: Array = [[Vector2i(1, 2), Vector2i(4, 2)], [Vector2i(0, 7)], [Vector2i(0, 7)], [Vector2i(1, 5)],
	[Vector2i(2, 3)], [Vector2i(3, 1)]]


## A star (FLY_NOVA, to charge `idx`), a coin (FLY_COIN) or a heart (FLY_HEART, to heart `idx`) leaves `from` (the
## world) for seat `slot`'s panel after `delay` s; `big` for a moment's.
static func fly(a: Arena, slot: int, from: Vector2, kind: int, idx: int, delay: float, big := false) -> void:
	(ArenaReadingMarks._state(a).flies as Array).append({"slot": slot, "from": a._on_screen(from), "kind": kind, "idx": idx,
		"t0": a.time + delay, "big": big})


## TEN OF PENTACLES's banner subtitle: the step the run plays (one past SEAL VIII: SEAL VIII+) and its crystals.
static func step_line(a: Arena, played: int) -> String:
	return "THIS RUN PLAYS %s  -  CRYSTALS X%s" % [_step_title(a, played),
		Seals.mul_text(float(Readings.values("r_pent_10").get("crystals", 1.0)))]


static func _step_title(a: Arena, played: int) -> String:
	return Seals.title(played) + ("+" if a.seal >= Seals.MAX else "")


static func draw_hud(a: Arena, ci: CanvasItem) -> void:
	ArenaReadingMarks.tick(a)
	if a.game_over or a.victory:
		return
	var k := ArenaReadingMarks.key(a)
	var st := ArenaReadingMarks._state(a)
	for slot: int in range(4):
		if ArenaHud.seat_tag(a.vp, slot) == "":
			continue
		var p: Dictionary = a.vp[slot]
		var x: float = ArenaHud.PANEL_X[slot] + ArenaHud.PANEL_PAD
		if Seals.rim(Save.profile.seal_best) and a._is_local_slot(slot) and not bool(p.get("ai", false)):
			_draw_rim(a, ci, slot, x)
		if bool(p.get("down", false)):
			continue
		_draw_charge_flash(a, ci, x, p, float((st.charges as Dictionary).get(slot, -99.0)))
		if int(ArenaReadingMarks.rule(a, "heart_cap", 0)) > 0:
			_draw_heart_cap(ci, x, p, a.time - float((st.cap_strip as Dictionary).get(slot, -99.0)))
		if int(ArenaReadingMarks.rule(a, "gold_heal", 0)) > 0:
			_draw_gold_heart(a, ci, x, p, float((st.gold as Dictionary).get(slot, -99.0)))
	_draw_flies(a, ci, st)
	if k == "":
		return
	if float(ArenaReadingMarks.rule(a, "swords_from", 0.0)) > 0.0:
		_draw_swords_plate(a, ci)
	if bool(ArenaReadingMarks.rule(a, "next_step")):
		_draw_step_plate(a, ci)
	_draw_banner_back(a, ci)


## The stars and coins on their way to the panels, and where they landed: each lands on its charge (which then flashes,
## CHARGE_FLASH) or on the gold (GOLD_FLASH), a burst of rays where it lands.
static func _draw_flies(a: Arena, ci: CanvasItem, st: Dictionary) -> void:
	var flies: Array = st.flies
	var keep: Array = []
	for f: Dictionary in flies:
		var t: float = a.time - float(f.t0)
		var kind := int(f.kind)
		var to := _fly_target(a, int(f.slot), kind, int(f.idx))
		var big := bool(f.get("big", false))
		var time := FLY_TIME * (BIG_SLOW if big else 1.0)
		if t >= time:
			if kind == FLY_NOVA:
				(st.charges as Dictionary)[int(f.slot)] = a.time
				Sfx.play("star", -12.0, 1.4 + 0.1 * int(f.idx))
			elif kind == FLY_COIN:
				(st.gold as Dictionary)[int(f.slot)] = a.time
				Sfx.play("coin", -12.0, 1.5)
			else:
				Sfx.play("pickup", -10.0, 1.3 + 0.1 * int(f.idx))
			(st.lands as Array).append([to, a.time, kind])
			continue
		keep.append(f)
		if t < 0.0:
			continue
		var col := ArenaReadingMarks.STEEL if kind == FLY_NOVA else (ArenaReadingMarks.GOLD if kind == FLY_COIN else ArenaReadingMarks.HEART)
		var u := t / time
		for n: int in range(3, -1, -1): # its trail first, then itself
			var at := _fly_at(f.from as Vector2, to, maxf(0.0, t - n * 0.03) / time * FLY_TIME, int(f.idx)).floor()
			if n > 0:
				var tr := 2.0 if not big else 3.0
				ci.draw_rect(Rect2(at - Vector2(tr, tr) / 2.0, Vector2(tr, tr)), Color(col, 0.55 - 0.15 * n))
				continue
			if big:
				_draw_big_fly(a, ci, at, kind, int(f.slot), clampi(BIG_SCALE - int(u * BIG_SCALE), 1, BIG_SCALE), col)
				continue
			Sprites.glow(ci, at + Vector2(1, 1), 6.0, Color(col, 0.6))
			ci.draw_rect(Rect2(at + Vector2(-1, 0), Vector2(4, 2)), col)
			ci.draw_rect(Rect2(at + Vector2(0, -1), Vector2(2, 4)), col)
			ci.draw_rect(Rect2(at, Vector2(2, 2)), Color.WHITE)
	st.flies = keep
	var lands: Array = (st.lands as Array).filter(func(l: Array) -> bool: return a.time - float(l[1]) < LAND_LIFE)
	st.lands = lands
	for l: Array in lands:
		var u: float = (a.time - float(l[1])) / LAND_LIFE
		var c: Vector2 = l[0]
		var col := Color.WHITE.lerp(ArenaReadingMarks.STEEL_BLUE if int(l[2]) == FLY_NOVA else ArenaReadingMarks.GOLD, u)
		col.a = 1.0 - u
		var r := 2.0 + 6.0 * u
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			ci.draw_rect(Rect2((c + d * r).floor(), Vector2(1, 1)), col)
			ci.draw_rect(Rect2((c + d * (r - 2.0)).floor(), Vector2(1, 1)), col)


## A big flight at `at` (its middle), `s` px a pixel of what it carries, in a glow of `col`: her nova's own mark (the
## class skill's icon, else the HUD's star), a coin, or a heart of her strip.
static func _draw_big_fly(a: Arena, ci: CanvasItem, at: Vector2, kind: int, slot: int, s: int, col: Color) -> void:
	Sprites.glow(ci, at, 6.0 + 4.0 * s, Color(col, 0.55))
	var ink := ArenaReadingMarks.INK
	match kind:
		FLY_NOVA:
			var cls := int((a.vp.get(slot, {}) as Dictionary).get("cls", 0))
			var tex := Still.icon(Still.skill_icon(Classes.skill(cls)), ArenaHud.SKILL_ICON)
			var size := Vector2(ArenaHud.SKILL_ICON, ArenaHud.SKILL_ICON) * s
			ci.draw_rect(Rect2((at - size / 2.0).floor() - Vector2.ONE, size + Vector2(2, 2)), Color(ink, 0.85))
			if tex != null:
				ci.draw_texture_rect(tex, Rect2((at - size / 2.0).floor(), size), false)
			else:
				for d: Vector2 in [Vector2(0, -2), Vector2(-2, 0), Vector2(0, 0), Vector2(2, 0), Vector2(0, 2)]:
					ci.draw_rect(Rect2(at.floor() + (d - Vector2.ONE) * s, Vector2(2, 2) * s), ArenaReadingMarks.STEEL)
		FLY_COIN:
			var r := 2.5 * s
			ci.draw_circle(at, r + 1.0, ink)
			ci.draw_circle(at, r, ArenaReadingMarks.GOLD)
			ci.draw_circle(at + Vector2(0.6, 0.6) * s, r * 0.45, ArenaReadingMarks.GOLD_DEEP)
			ci.draw_rect(Rect2((at - Vector2(1, 1) * s).floor(), Vector2(s, s)), Color.WHITE)
		_:
			ArenaReadingGlyphs.heart(ci, (at - Vector2(2.5, 2.5) * s).floor(), s, ArenaReadingMarks.HEART)


## A flight's place at `t` s: up from where it left in an arc that leans out to one side (by its number), easing in.
static func _fly_at(from: Vector2, to: Vector2, t: float, idx: int) -> Vector2:
	var u := clampf(t / FLY_TIME, 0.0, 1.0)
	var e := u * u * (3.0 - 2.0 * u)
	var side := 24.0 * (1.0 if idx % 2 == 0 else -1.0)
	return from.lerp(to, e) + Vector2(side * sin(u * PI), -18.0 * sin(u * PI))


## Where on seat `slot`'s panel a flight lands: charge `idx`'s mark (the last shown one past CHARGES_SHOWN), or the coin
## by her gold.
static func _fly_target(a: Arena, slot: int, kind: int, idx: int) -> Vector2:
	var x: float = ArenaHud.PANEL_X[slot] + ArenaHud.PANEL_PAD
	if kind == FLY_NOVA:
		return Vector2(x + CHARGES_X + clampi(idx, 0, CHARGES_SHOWN - 1) * CHARGE_STEP + 3.0, HEARTS_Y + 3.0)
	if kind == FLY_HEART:
		var most := int((a.vp.get(slot, {}) as Dictionary).get("max_hp", World.BASE_HEARTS))
		var step := HEART_STEP if most <= World.BASE_HEARTS else 35.0 / most
		return Vector2(x + floorf(clampi(idx, 0, most - 1) * step) + 2.0, HEARTS_Y + 2.0)
	return Vector2(_gold_x(int((a.vp.get(slot, {}) as Dictionary).get("gold", 0)), x) - 5.0, GOLD_Y + 3.0)


## Where a panel's gold number `gold` starts, its content from `x` (as ArenaHud draws it: four digits and more push the
## coin left).
static func _gold_x(gold: int, x: float) -> float:
	return minf(x + 85, x + ArenaHud.PANEL_W - ArenaHud.PANEL_PAD * 2 - 1 - PixelFont.text_width("%d" % gold))


## ACE OF SWORDS: her charges flash as stars land on them (and as a boss comes with them full): white for a beat, then
## a steel glow and a bright frame round each that fade.
static func _draw_charge_flash(a: Arena, ci: CanvasItem, x: float, p: Dictionary, t0: float) -> void:
	var age := a.time - t0
	var k := 1.0 - age / CHARGE_FLASH
	if k <= 0.0:
		return
	var n := mini(int(p.get("bombs", 0)), CHARGES_SHOWN)
	if n <= 0:
		return
	var white := clampf(1.0 - age / CHARGE_WHITE, 0.0, 1.0)
	Sprites.glow(ci, Vector2(x + CHARGES_X + n * CHARGE_STEP * 0.5, HEARTS_Y + 3.0), 10.0 + 4.0 * n,
		Color(ArenaReadingMarks.STEEL_BLUE, 0.55 * k))
	for b: int in range(n):
		var at := Vector2(x + CHARGES_X + b * CHARGE_STEP, HEARTS_Y)
		ci.draw_rect(Rect2(at - Vector2(1, 1), Vector2(8, 8)), Color(Color.WHITE, 0.95 * k), false, 1.0)
		if white > 0.0:
			ci.draw_rect(Rect2(at, Vector2(6, 6)), Color(Color.WHITE, 0.9 * white))


## THREE OF SWORDS: after her (at most three) hearts a crimson-hilted sword stands point down on a dark edge: the cap.
## `age` s after the cap came (the run's start) the hearts it took flash white over the strip, break in two and fall,
## and the sword drops in.
static func _draw_heart_cap(ci: CanvasItem, x: float, p: Dictionary, age: float) -> void:
	var most := int(p.get("max_hp", 3))
	var at := Vector2(x + floorf(most * HEART_STEP), HEARTS_Y - 2.0)
	var ink := ArenaReadingMarks.INK
	if age >= 0.0 and age < CAP_STRIP_LIFE:
		for h: int in range(most, maxi(World.BASE_HEARTS, most + 1)):
			var hx := x + floorf(h * HEART_STEP) + 1.0
			var white := clampf(1.0 - age / CAP_STRIP_WHITE, 0.0, 1.0)
			if age < CAP_STRIP_WHITE:
				ArenaReadingGlyphs.heart(ci, Vector2(hx, HEARTS_Y), 1, Color.WHITE.lerp(ArenaReadingMarks.CRIMSON, 1.0 - white))
				continue
			var k := (age - CAP_STRIP_WHITE) / (CAP_STRIP_LIFE - CAP_STRIP_WHITE)
			var fall := roundf(14.0 * k * k)
			var c := Color(ArenaReadingMarks.CRIMSON_DARK.lerp(ArenaReadingMarks.CRIMSON, 0.5), 1.0 - k)
			ci.draw_rect(Rect2(hx - 1.0 - roundf(3.0 * k), HEARTS_Y + 1.0 + fall, 3, 3), c) # its halves, apart and falling
			ci.draw_rect(Rect2(hx + 3.0 + roundf(3.0 * k), HEARTS_Y + 1.0 + fall, 3, 3), c)
		if age < CAP_DROP:
			at.y -= roundf(10.0 * (1.0 - age / CAP_DROP))
		Sprites.glow(ci, at + Vector2(2, 5), 9.0, Color(ArenaReadingMarks.CRIMSON, 0.6 * (1.0 - age / CAP_STRIP_LIFE)))
	ci.draw_rect(Rect2(at + Vector2(1, -1), Vector2(3, 3)), ink)
	ci.draw_rect(Rect2(at + Vector2(-1, 1), Vector2(7, 3)), ink)
	ci.draw_rect(Rect2(at + Vector2(1, 3), Vector2(3, 7)), ink)
	ci.draw_rect(Rect2(at + Vector2(2, 0), Vector2(1, 2)), ArenaReadingMarks.CRIMSON) # the pommel and the grip
	ci.draw_rect(Rect2(at + Vector2(0, 2), Vector2(5, 1)), ArenaReadingMarks.CRIMSON) # the guard
	ci.draw_rect(Rect2(at + Vector2(2, 3), Vector2(1, 5)), ArenaReadingMarks.STEEL) # the blade
	ci.draw_rect(Rect2(at + Vector2(2, 8), Vector2(1, 1)), Color.WHITE) # its point


## FOUR OF PENTACLES: left of her gold a heart fills with gold from the bottom as her gold climbs to the next mark (a
## heart); it flashes red and white as a heart is bought (and as she starts).
static func _draw_gold_heart(a: Arena, ci: CanvasItem, x: float, p: Dictionary, t0: float) -> void:
	var step := float(Readings.values("r_pent_4").get("gold_heal", 100))
	var fill := clampf(fposmod(float(p.get("gold", 0.0)), step) / step, 0.0, 1.0)
	var at := Vector2(_gold_x(int(p.get("gold", 0)), x) - 16.0, GOLD_Y)
	var flash := clampf(1.0 - (a.time - t0) / GOLD_FLASH, 0.0, 1.0)
	for r: int in range(GOLD_HEART.size()):
		var c := ArenaReadingMarks.GOLD if fill * GOLD_HEART.size() > GOLD_HEART.size() - 1 - r else GOLD_EMPTY
		if flash > 0.0:
			c = ArenaReadingMarks.HEART.lerp(Color.WHITE, flash * 0.6)
		for seg: Vector2i in GOLD_HEART[r]:
			ci.draw_rect(Rect2(at + Vector2(seg.x, r), Vector2(seg.y, 1)), c)
	if fill > 0.5 or flash > 0.0:
		ci.draw_rect(Rect2(at + Vector2(1, 1), Vector2(1, 1)), Color(1, 1, 1, 0.8)) # a glint once it is half filled
	if flash > 0.0:
		ci.draw_rect(Rect2(at - Vector2(2, 2), Vector2(11, 10)), Color(ArenaReadingMarks.HEART, 0.7 * flash), false, 1.0)


## The pill's place (ArenaHud._draw_party_bar): [its left x, its width, its y].
static func _pill(a: Arena) -> Vector3:
	var pw := PixelFont.text_width("LV %d" % a.party_level, 1) + 6 + PixelFont.text_width(ArenaFateView._clock(a.run_t), 1) + 8
	return Vector3(floorf(240.0 - pw / 2.0), pw, 234.0 if a.boss_f > 0.0 else G.SCREEN.y - 13.0)


## A plate by the clock pill, `right` of it or left: dark, a rim line in `col` over it, its words in `col`.
static func _plate(ci: CanvasItem, pill: Vector3, text: String, col: Color, right: bool, icon: int = 0) -> Rect2:
	var sw := PixelFont.text_width(text, 1) + 8 + icon
	var sx := pill.x + pill.y + 4.0 if right else pill.x - 3.0 - sw
	var r := Rect2(sx, pill.z, sw, 12)
	ci.draw_rect(r, Color(ArenaReadingMarks.INK, 0.95))
	ci.draw_rect(Rect2(sx, pill.z - 1, sw, 1), col.darkened(0.3))
	PixelFont.draw(ci, text, Vector2(sx + 4 + icon, pill.z + 3), 1, col, ArenaReadingMarks.INK)
	return r


## TEN OF SWORDS: right of the clock, the minute its blades come (counting down, blinking its last seconds), then the
## XP it pays more while no respite hangs there.
static func _draw_swords_plate(a: Arena, ci: CanvasItem) -> void:
	var from := float(ArenaReadingMarks.rule(a, "swords_from", 0.0))
	var pill := _pill(a)
	if a.run_t < from:
		var left := from - a.run_t
		var col := ArenaReadingMarks.STEEL
		if left <= PLATE_URGENT and int(a.time * 6.0) % 2 == 0:
			col = ArenaReadingMarks.CRIMSON
		_plate(ci, pill, "SWORDS IN %s" % ArenaFateView._clock(ceilf(left)), col, true)
	elif a.lull_left <= 0.0:
		_plate(ci, pill, "XP X%s" % Seals.mul_text(float(ArenaReadingMarks.rule(a, "xp", 1.0))), ArenaReadingMarks.STEEL_BLUE, true)


## TEN OF PENTACLES: left of the clock (over the step's own plate), the step the run plays and its crystals, after a
## crystal.
static func _draw_step_plate(a: Arena, ci: CanvasItem) -> void:
	var played := Seals.next_step(a.seal)
	var text := "%s - CRYSTALS X%s" % [_step_title(a, played), Seals.mul_text(float(ArenaReadingMarks.rule(a, "crystals", 1.0)))]
	var r := _plate(ci, _pill(a), text, ArenaReadingMarks.GOLD, false, 6)
	var c := r.position + Vector2(5, 2)
	ci.draw_rect(Rect2(c + Vector2(1, 0), Vector2(2, 1)), CRYSTAL.lightened(0.4)) # a crystal: a pale point over a blue body
	ci.draw_rect(Rect2(c + Vector2(0, 1), Vector2(4, 5)), CRYSTAL)
	ci.draw_rect(Rect2(c + Vector2(1, 6), Vector2(2, 1)), CRYSTAL.darkened(0.4))
	ci.draw_rect(Rect2(c + Vector2(1, 2), Vector2(1, 2)), Color.WHITE)


## The Readings' own banners (TEN OF SWORDS, TEN OF PENTACLES), held solid: a dark band under ArenaHud's, so no word in
## the room shows through; under TEN OF PENTACLES's a second band says what the step played adds.
static func _draw_banner_back(a: Arena, ci: CanvasItem) -> void:
	if a.banner.t <= 0.0 or String(a.banner.act) != "":
		return
	var text := String(a.banner.text)
	if text != "TEN OF SWORDS" and text != "TEN OF PENTACLES":
		return
	var k: float = 1.0 - a.banner.t / a.banner.max
	var slide := 0.0
	if k < 0.12:
		slide = (1.0 - k / 0.12) * 260.0
	elif a.banner.t < 0.3:
		slide = -(1.0 - a.banner.t / 0.3) * 260.0
	var y := 96.0
	ci.draw_rect(Rect2(slide, y - 8, 480, 44), Color(ArenaReadingMarks.INK, 0.6))
	if text != "TEN OF PENTACLES":
		return
	var rule := Seals.describe(Seals.next_step(a.seal))
	ci.draw_rect(Rect2(slide, y + 36, 480, 12), Color(ArenaReadingMarks.INK, 0.85))
	ci.draw_rect(Rect2(slide, y + 48, 480, 1), a.banner.color)
	PixelFont.draw_centered(ci, rule, 240 + slide, y + 38, 1, ArenaReadingMarks.GOLD, ArenaReadingMarks.INK)


## NINE OF PENTACLES: a later item's box (centred on `at`, the HUD's coordinates) tied to the box `step` px under it by
## two gold chains CHAIN_X px either side of the middle, and over the top box while it shows "ONE CHEST - TWO ITEMS".
static func chest_link(a: Arena, ci: CanvasItem, at: Vector2, step: float) -> void:
	var y0 := floorf(at.y + ArenaFateView.REVEAL_H / 2.0)
	var y1 := floorf(at.y + step - ArenaFateView.REVEAL_H / 2.0)
	var spin := 0.5 + 0.5 * sin(a.time * 6.0)
	for side: float in [-1.0, 1.0]:
		var cx := floorf(at.x + side * CHAIN_X)
		var y := y0
		var n := 0
		while y < y1:
			var c := ArenaReadingMarks.GOLD.lerp(Color.WHITE, (spin if n % 2 == 0 else 1.0 - spin) * 0.5)
			if n % 2 == 0:
				ci.draw_rect(Rect2(cx - 1, y, 3, 2), c)
			else:
				ci.draw_rect(Rect2(cx, y, 1, 2), ArenaReadingMarks.GOLD_DEEP)
			y += 2.0
			n += 1
	# The header is wider than most boxes: kept whole on the screen as the boxes are (ArenaFateView._draw_reveals).
	var head := "ONE CHEST - TWO ITEMS"
	var half := PixelFont.text_width(head, 1) / 2.0 + 2.0
	PixelFont.draw_centered(ci, head, clampf(at.x, half, G.SCREEN.x - half), floorf(at.y - ArenaFateView.REVEAL_H / 2.0) - 10.0,
		1, ArenaReadingMarks.GOLD, ArenaReadingMarks.INK)


## The SEAL VIII win (Seals.rim of the profile's best): a gold frame round her panel with studs at its corners and a
## light that runs round it, a crown after her tag, and her tag in gold.
static func _draw_rim(a: Arena, ci: CanvasItem, slot: int, x: float) -> void:
	var r := Rect2(ArenaHud.PANEL_X[slot], 0, ArenaHud.PANEL_W, G.HUD_H - 1.0)
	ci.draw_rect(r, ArenaReadingMarks.GOLD, false, 1.0)
	ci.draw_rect(r.grow(-1), Color(ArenaReadingMarks.GOLD_DEEP, 0.8), false, 1.0)
	for c: Vector2 in [r.position, Vector2(r.end.x - 3, r.position.y), Vector2(r.position.x, r.end.y - 3), r.end - Vector2(3, 3)]:
		ci.draw_rect(Rect2(c, Vector2(3, 3)), ArenaReadingMarks.GOLD.lerp(Color.WHITE, 0.4))
	var run := fposmod(a.time * 40.0, (r.size.x + r.size.y) * 2.0)
	var spot := r.position + (Vector2(run, 0) if run < r.size.x else Vector2(r.size.x, run - r.size.x))
	if run >= r.size.x + r.size.y:
		var back := run - r.size.x - r.size.y
		spot = r.position + (Vector2(r.size.x - back, r.size.y) if back < r.size.x else Vector2(0, r.size.y - (back - r.size.x)))
	ci.draw_rect(Rect2(spot - Vector2(1, 1), Vector2(3, 3)), Color.WHITE)
	var tag := ArenaHud.seat_tag(a.vp, slot)
	PixelFont.draw_gradient(ci, tag, Vector2(x, 2), 1, Color.WHITE, ArenaReadingMarks.GOLD)
	var cx := x + PixelFont.text_width(tag, 1) + 1.0 # a crown: three points over a band
	ci.draw_rect(Rect2(cx, 6, 5, 2), ArenaReadingMarks.GOLD)
	for px: float in [0.0, 2.0, 4.0]:
		ci.draw_rect(Rect2(cx + px, 4, 1, 2), ArenaReadingMarks.GOLD.lerp(Color.WHITE, 0.3))
