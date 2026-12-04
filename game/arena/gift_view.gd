class_name ArenaGifts
extends RefCounted
## Arena: the boss phase gifts on screen (Bosses.give_gifts; docs/content_list.md § 49). As a boss turns a phase its
## moment's banner names the gift (THE WHEEL TURNS, THE PAGE TURNS, THE NINTH PAGE) and a gift leaves the boss for
## each wizard with a flash in its colour: a potion in a red glow, a nova charge as a gold star. It flies
## Tuning.gift_flight s on a high arc to her, sparks trailing, and lands on her (EV_GIFT + GIFT_LANDS): a burst, a
## word over her (+POTION, +NOVA) and, for a charge, her newest HUD pip lit the way THE TOWER lights it.
## The moment's line stands low on the screen, over the run clock and the boss's bar, so the fight in the middle stays
## in view. Static helpers; `a` is the Arena that owns the state.

## How high a flight arcs over the straight line, px, and how far over her feet it lands.
const ARC := 38.0
const LAND_UP := 12.0
## A flight still waiting for its landing event this long after its clock ran out is dropped, s.
const LATE := 0.6
## The gifts' colours (Bosses.GIFT_*): the potion's red (World.PK_POTION's) and the nova star's gold.
const COLORS: Array[Color] = [Color("ff3b5c"), Color("ffe84d")]
const LIGHT: Array[Color] = [Color("ffc0cc"), Color("fff6d0")]
## The words a landing writes over her (Bosses.GIFT_*).
const WORDS: Array[String] = ["+POTION", "+NOVA"]
## Each moment's line (Bosses.AT_*): its name, the gift, the colour.
const BANNERS: Array = [
	["THE WHEEL TURNS", "A POTION FOR EACH WIZARD", Color("ff3b5c")],
	["THE PAGE TURNS", "A NOVA CHARGE FOR EACH WIZARD", Color("ffe84d")],
	["THE NINTH PAGE", "THE FALLEN RISE  -  A NOVA CHARGE FOR EACH WIZARD", Color("ff4df2")],
]
## A moment's launches come in one tick: one line and one sound for them all within this long, s.
const BATCH := 0.2
## The moment's line: how long it stands, s, its fade in and out, and its foot's y (over the clock pill and the bar).
const LINE_SECS := 2.8
const LINE_FADE := 0.25
const LINE_FOOT := 231.0
## The nova star, a 7 x 7 map (# gold, o white).
const STAR := ["...#...", "..###..", ".##o##.", "##ooo##", ".##o##.", "..###..", "...#..."]

## The gifts flying on this screen: {from, slot, kind, moment, t0, life}. One arena runs at a time; a flight from an
## older arena (its clock ahead of this one's) is dropped.
static var flights: Array = []
## The last launch batch (its Arena.time) and the last landing, {t, moment} (the autotest's shots key on them).
static var _batch_t := -10.0
static var last_land := {"t": -10.0, "moment": -1}
## The moment's line on screen: {moment, kind, t0} (empty for none).
static var _line := {}


## EV_GIFT: a = the wizard's slot, b = kind + Bosses.GIFT_MOMENT x moment (+ Bosses.GIFT_LANDS as it lands).
static func on_event(a: Arena, ev: Array) -> void:
	var b := int(ev[4])
	var kind := clampi(b & (Bosses.GIFT_LANDS - 1), 0, COLORS.size() - 1)
	var moment := clampi(b / Bosses.GIFT_MOMENT, 0, BANNERS.size() - 1)
	if b & Bosses.GIFT_LANDS != 0:
		_land(a, Vector2(ev[1], ev[2]), int(ev[3]), kind, moment)
	else:
		_launch(a, Vector2(ev[1], ev[2]), int(ev[3]), kind, moment)


## A gift leaves the boss at `from` for `slot`: the first of its moment's batch shows the banner and sounds.
static func _launch(a: Arena, from: Vector2, slot: int, kind: int, moment: int) -> void:
	_drop_stale(a)
	var life: float = a.world.tune.gift_flight if a.world != null else Tuning.shared().gift_flight
	flights.append({"from": from, "slot": slot, "kind": kind, "moment": moment, "t0": a.time, "life": maxf(life, 0.05)})
	var col: Color = COLORS[kind]
	a.fx.flash(from, 14.0, LIGHT[kind], 0.2)
	a.fx.burst(from, 8, 90.0, 0.4, 1.0, Color.WHITE, col, true, -30.0)
	if absf(a.time - _batch_t) < BATCH:
		return
	_batch_t = a.time
	_line = {"moment": moment, "kind": kind, "t0": a.time}
	a.fx.ring(from, 4.0, 40.0, 0.45, col, 2.0)
	Sfx.play("page_turn" if kind == Bosses.GIFT_NOVA else "card_deal", -2.0)
	Sfx.play("powerup", -6.0, 1.2)


## A gift reaches her at `pos`: a burst in its colour, its word over her; a charge lights her newest HUD pip.
static func _land(a: Arena, pos: Vector2, slot: int, kind: int, moment: int) -> void:
	for i: int in range(flights.size()):
		if int(flights[i].slot) == slot and int(flights[i].kind) == kind:
			flights.remove_at(i)
			break
	last_land = {"t": a.time, "moment": moment}
	var col: Color = COLORS[kind]
	var at := pos + Vector2(0, -8)
	a.fx.flash(at, 18.0, LIGHT[kind], 0.25)
	a.fx.ring(pos + Vector2(0, 4), 2.0, 18.0, 0.35, col, 2.0)
	a.fx.burst(at, 14, 80.0, 0.5, 1.0, Color.WHITE, col, true, -40.0)
	a.fx.text(pos + Vector2(0, -26), WORDS[kind], col, 1.2, 1)
	a.fx.pillars.append([pos + Vector2(0, 2), 0.35, 0.35, col])
	if kind == Bosses.GIFT_NOVA:
		ArenaDrawArcana.tower_flash[slot] = a.time # her newest nova pip lights (ArenaHud.vitals)
		Sfx.play("charge", -4.0, 1.4, 0.05)
	else:
		Sfx.play("heal", -1.0, 1.0, 0.05)


## Flights of an older arena, or long past their clock, are gone.
static func _drop_stale(a: Arena) -> void:
	flights = flights.filter(func(f: Dictionary) -> bool: return float(f.t0) <= a.time and a.time - float(f.t0) < float(f.life) + LATE)


## Where a flight is now: from the boss to over her head on a high arc (her place now, so it follows her), eased.
static func flight_pos(a: Arena, f: Dictionary) -> Vector2:
	var k := clampf((a.time - float(f.t0)) / float(f.life), 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	var from: Vector2 = f.from
	var to := from
	var slot := int(f.slot)
	if a.vp.has(slot):
		to = (a.vp[slot].pos as Vector2) + Vector2(0, -LAND_UP)
	return from.lerp(to, e) + Vector2(0, -ARC * sin(PI * k))


## The flights, on the layer over the wizards (Arena._draw_eshots): a glow, the gift, and sparks left behind it.
static func draw(a: Arena) -> void:
	if flights.is_empty():
		return
	_drop_stale(a)
	var ci := a.eshot_layer
	for f: Dictionary in flights:
		var kind := int(f.kind)
		var col: Color = COLORS[kind]
		var p := flight_pos(a, f).round()
		var pulse := 0.5 + 0.5 * sin(a.time * 18.0 + float(f.slot))
		Sprites.glow(ci, p, 14.0 + 3.0 * pulse, Color(col, 0.5))
		if kind == Bosses.GIFT_POTION:
			Sprites.draw_at(ci, "potion", p + Vector2(0, 9), false, false, Color.WHITE, 2.0)
		else:
			_star(ci, p, col, pulse)
		# Its light on the floor's additive layer, and sparks left behind it.
		a.fx.flash(p, 12.0 + 4.0 * pulse, col, 0.05)
		for _i: int in range(2):
			a.fx.spawn(p + Vector2(a._fx_rng.randf_range(-3.0, 3.0), a._fx_rng.randf_range(-3.0, 3.0)), Vector2.ZERO,
				a._fx_rng.randf_range(0.25, 0.45), 2.0, Color.WHITE, col, true, 1.0, 30.0)


## The moment's line (ArenaHud._draw_hud): its name large in its colour, the gift under it, the gift's own picture at
## either end, on a dark plate low on the screen; it fades in, stands LINE_SECS s and fades out.
static func draw_hud(a: Arena, ci: CanvasItem, dark: Color) -> void:
	if _line.is_empty() or a.game_over:
		return
	var k := a.time - float(_line.t0)
	if k < 0.0 or k > LINE_SECS:
		_line = {}
		return
	var alpha := clampf(minf(k, LINE_SECS - k) / LINE_FADE, 0.0, 1.0)
	var words: Array = BANNERS[int(_line.moment)]
	var col: Color = words[2]
	var title := str(words[0])
	var sub := str(words[1])
	var tw := PixelFont.text_width(title, 2)
	var w := maxf(tw + 40.0, PixelFont.text_width(sub, 1) + 16.0)
	var plate := Rect2(floorf(240.0 - w / 2.0), LINE_FOOT - 29.0, w, 29.0)
	ci.draw_rect(plate, Color(dark, 0.82 * alpha))
	ci.draw_rect(Rect2(plate.position, Vector2(plate.size.x, 1)), Color(col, alpha))
	ci.draw_rect(Rect2(plate.position + Vector2(0, plate.size.y - 1), Vector2(plate.size.x, 1)), Color(col, alpha))
	if alpha < 0.99:
		return
	PixelFont.draw_gradient(ci, title, Vector2(240 - tw / 2.0, plate.position.y + 4), 2, Color.WHITE, col, a.time * 5.0, 1.0)
	PixelFont.draw_centered(ci, sub, 240, plate.position.y + 19, 1, Color("fff6e0"), dark)
	var kind := int(_line.kind)
	var pulse := 0.5 + 0.5 * sin(a.time * 6.0)
	for side: float in [-1.0, 1.0]:
		var at := Vector2(240 + side * (tw / 2.0 + 11.0), plate.position.y + 10)
		if kind == Bosses.GIFT_POTION:
			Sprites.draw_at(ci, "potion", at + Vector2(0, 5))
		else:
			_star(ci, at, COLORS[kind], pulse)


## The nova charge in flight: a gold star (STAR at 2x) with a white heart and a dark rim, its tips twinkling.
static func _star(ci: CanvasItem, mid: Vector2, col: Color, pulse: float) -> void:
	var top := mid - Vector2(7, 7)
	for pass_i: int in range(2):
		for y: int in range(STAR.size()):
			var row: String = STAR[y]
			for x: int in range(row.length()):
				var ch := row[x]
				if ch == ".":
					continue
				var cell := Rect2(top + Vector2(x, y) * 2.0, Vector2(2, 2))
				if pass_i == 0:
					Sprites.rect(ci, cell.grow(1), Sprites.OUTLINE)
				else:
					Sprites.rect(ci, cell, Color.WHITE if ch == "o" else col)
	var tip := Color(Color.WHITE, 0.4 + 0.6 * pulse)
	for d: Vector2 in [Vector2(-10, 0), Vector2(9, 0), Vector2(0, -10), Vector2(0, 9)]:
		Sprites.rect(ci, Rect2(mid + d - Vector2(0.5, 0.5), Vector2(2, 2)), tip)
