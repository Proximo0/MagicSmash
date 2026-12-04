class_name ArenaDrawSatchel
extends RefCounted
## Arena: a saved hero's satchel on screen (docs/content_list.md § 46; World.EV_SATCHEL, sent by WorldSatchel). As her
## run starts, a box over her for each thing she brought (her keepsake, the piece she kept, an ELIXIR, a NOVA FLASK, a
## SIBYLLINE BOOK), one after another once the act banner has gone, each with her seat's tag, its picture (SatchelArt),
## its light and sound, and its mark on her HUD panel lit as it comes (ArenaHud.satchel_marks). A worn keepsake is
## prismatic on her (World.P_KEEP, the view's `keep`): a soft aura behind her and a rainbow ring turning round her feet
## (under), and three twinkles that take turns on her (glint). The ELIXIR stands her up: she is held solid in a green
## flash (holds_solid), rings, green motes and her hearts rise off her, and ELIXIR! with her seat's FULL HEARTS goes up
## over her. Static helpers: `a` is the Arena that owns the state, kept in its meta (META_*).

const META_BOXES := "satchel_boxes"
const META_ELIXIR := "satchel_elixir"
const META_LIT := "satchel_lit"
const META_SHOUTS := "satchel_shouts"
const META_KEPT := "satchel_kept"
const META_STAND := "satchel_stand"
const META_BACK := "satchel_back"

## A box's seconds over her, the pause before the next one of the same seat, the pop-in, its middle above her feet
## (the chest reel's place), its height (two lines and their outline inside the frame), the icon column at its left
## and the room between two seats' boxes stacked where they would overlap.
const BOX_T := 2.2
const BOX_GAP := 0.2
const BOX_IN := 0.2
const BOX_UP := 34.0
const BOX_H := 20
const ICON_COL := 16
const BOX_STACK := 2.0
## A stripe of the seat's colour inside the box's left edge, px, and the seat's tag before the top line.
const SEAT_STRIPE := 2.0
const TAG_GAP := "  "
const BOX_FILL := Color(0.04, 0.0, 0.1, 0.85)
## A keepsake's prismatic light: hue turns a second and its saturation (the HUD gem's richer).
const PRISM_RATE := 0.45
const PRISM_SAT := 0.5
const PRISM_GEM_SAT := 0.75
## Its ring at her feet: RING_W x RING_H px and RING_THICK px thick round the seat's 22 x 9 ring, its hue running
## RING_HUES times round it.
const RING_W := 30
const RING_H := 14
const RING_THICK := 2
const RING_HUES := 1.0
const RING_ALPHA := 0.9
## And its aura: a soft pool of the prism's light AURA_R px round her middle (AURA_UP px over her feet), behind her.
const AURA_R := 13.0
const AURA_UP := 7.0
const AURA_ALPHA := 0.45
## Its twinkles: GLINT_SPOTS (from her feet) take turns, each lit GLINT_LIFE s of every GLINT_EVERY s, a third of a turn
## after the one before, with arms up to GLINT_ARM px; between them each spot keeps a dot of its colour.
const GLINT_EVERY := 1.5
const GLINT_LIFE := 0.5
const GLINT_ARM := 4.0
const GLINT_SPOTS: Array[Vector2] = [Vector2(-4, -24), Vector2(6, -14), Vector2(-6, -8)]
const GLINT_BACK := Color(0.05, 0.0, 0.1, 0.65)
const GLINT_DOT := 0.55
## The things a satchel holds, in the colours of their words: the ELIXIR's green and glass, the NOVA FLASK's gold, the
## SIBYLLINE BOOK's violet.
const ELIXIR_GREEN := Color("8bff9e")
const ELIXIR_GLASS := Color("d8fff6")
const NOVA_GOLD := Color("ffd94d")
const BOOK_INK := Color("c9b8ff")
const WORDS := Color("fff6e0")
## How long the HUD lights what changed: a mark as its box comes, the NOVA FLASK's new pips, the hearts an ELIXIR filled.
const LIT_T := 1.8
## The ELIXIR's stand: she is drawn solid STAND_SOLID s (no hurt blink), in a green flash for STAND_FLASH s; its rings
## run out to STAND_RING px over STAND_RING_T s on her feet, STAND_MOTES green motes rise STAND_RISE px off her.
const STAND_SOLID := 0.9
const STAND_FLASH := 0.5
const STAND_RING := 44.0
const STAND_RING_T := 0.7
const STAND_MOTES := 12
const STAND_RISE := 34.0
## The ELIXIR's shout over her for SHOUT_T s: ELIXIR! at twice the size SHOUT_UP px over her feet, her seat's tag and
## FULL HEARTS SHOUT_SUB px over it, all above the chest reel's place (a chest she opens a moment before keeps its box);
## on her the hearts it gave back (at most SHOUT_HEARTS) open in an arc over her chest (HEART_FROM px up) to HEART_ARC px
## across HEART_SPREAD radians, under any box.
const SHOUT_T := 1.6
const SHOUT_UP := 58.0
const SHOUT_SUB := 10.0
const SHOUT_WORDS := "FULL HEARTS"
const SHOUT_HEARTS := 8
const HEART_FROM := 12.0
const HEART_ARC := 18.0
const HEART_SPREAD := 2.1
const HEART_RED := Color("ff3b5c")
const HEART_SHINE := Color("ffc0cc")
const HEART_RIM := Color(0.05, 0.0, 0.1)

static var _ring_px: Array = []


## The view's half of an EV_SATCHEL (World.EV_SATCHEL: a = slot, b = WorldSatchel.SHOW_* + SHOW_STEP x detail).
static func on_event(a: Arena, ev: Array, pos: Vector2) -> void:
	var slot := int(ev[3])
	var what := int(ev[4]) % WorldSatchel.SHOW_STEP
	var detail := int(ev[4]) / WorldSatchel.SHOW_STEP
	match what:
		WorldSatchel.SHOW_KEEPSAKE, WorldSatchel.SHOW_KEEP:
			var idx := detail / WorldSatchel.PIECE_STEP
			var tier := clampi(detail % WorldSatchel.PIECE_STEP, Loot.COMMON, Loot.LEGENDARY)
			if idx < 0 or idx >= Loot.count():
				return
			if what == WorldSatchel.SHOW_KEEPSAKE:
				_queue(a, slot, what, "KEEPSAKE", Loot.item_name(idx), a.RARITY_COLORS[Loot.ULTRA], idx)
			else:
				_note(a, META_KEPT, slot, [idx, tier])
				_queue(a, slot, what, "KEPT " + String(Loot.RARITY_NAMES[tier]), Loot.item_name(idx), a.RARITY_COLORS[tier],
					idx)
		WorldSatchel.SHOW_ELIXIR_PACKED:
			_note(a, META_ELIXIR, slot, true)
			_queue(a, slot, what, "ELIXIR", "SAVES HER ONCE", ELIXIR_GREEN)
		WorldSatchel.SHOW_FLASK:
			_queue(a, slot, what, "NOVA FLASK", "+%d NOVAS" % detail, NOVA_GOLD, -1, detail)
		WorldSatchel.SHOW_BOOK:
			var row := detail / WorldSatchel.PIECE_STEP
			var cls := int((a.vp.get(slot, {}) as Dictionary).get("cls", 0))
			var weapon := Classes.card_name(cls, row) if row >= 0 and row < Upgrades.CATALOG.size() else "WEAPON"
			_queue(a, slot, what, "SIBYLLINE BOOK", "%s AT LEVEL %d" % [weapon, detail % WorldSatchel.PIECE_STEP], BOOK_INK)
		WorldSatchel.SHOW_ELIXIR:
			_note(a, META_ELIXIR, slot, false)
			_drink(a, slot, pos, detail)


## Whether an ELIXIR waits in seat `slot`'s satchel (since its SHOW_ELIXIR_PACKED, until she drinks it).
static func elixir_waits(a: Arena, slot: int) -> bool:
	return bool((a.get_meta(META_ELIXIR, {}) as Dictionary).get(slot, false))


## The piece seat `slot` kept and wears this run, [Loot index, tier], or [] for none (since its SHOW_KEEP).
static func kept_piece(a: Arena, slot: int) -> Array:
	return (a.get_meta(META_KEPT, {}) as Dictionary).get(slot, [])


static func _note(a: Arena, meta: String, slot: int, v: Variant) -> void:
	var d: Dictionary = a.get_meta(meta, {})
	d[slot] = v
	a.set_meta(meta, d)


## How lit seat `slot`'s `what` ("novas", "hearts", "gem", "kept", "flask", "weapon") is on the HUD now, 1 when it has
## just changed, 0 when it is not; `count` is how many pips it lights (the NOVA FLASK's charges).
static func lit(a: Arena, slot: int, what: String) -> float:
	var e: Array = (a.get_meta(META_LIT, {}) as Dictionary).get("%d%s" % [slot, what], [-99.0, 0])
	return clampf(1.0 - (a.time - float(e[0])) / LIT_T, 0.0, 1.0)


static func lit_count(a: Arena, slot: int, what: String) -> int:
	var e: Array = (a.get_meta(META_LIT, {}) as Dictionary).get("%d%s" % [slot, what], [-99.0, 0])
	return int(e[1])


static func _light(a: Arena, slot: int, what: String, count: int = 0) -> void:
	var l: Dictionary = a.get_meta(META_LIT, {})
	l["%d%s" % [slot, what]] = [a.time, count]
	a.set_meta(META_LIT, l)


## The prismatic colour at `phase` (0..1 a turn) now, `sat` its saturation.
static func prism(a: Arena, phase: float = 0.0, sat: float = PRISM_SAT) -> Color:
	return Color.from_hsv(fposmod(a.time * PRISM_RATE + phase, 1.0), sat, 1.0)


## Queues one box over seat `slot`: `top` in its colour over `name`; `item` the Loot row its picture shows (-1: its
## kind's own picture), `count` what it lights (the NOVA FLASK's pips).
static func _queue(a: Arena, slot: int, what: int, top: String, name: String, col: Color, item: int = -1,
		count: int = 0) -> void:
	var boxes: Array = a.get_meta(META_BOXES, [])
	boxes.append({"slot": slot, "what": what, "top": top, "name": name, "col": col, "item": item, "count": count, "at": -1.0})
	a.set_meta(META_BOXES, boxes)


## What the satchel draws over the arena, on the HUD layer: the boxes over their wizards (step_boxes says which are
## up), kept on the screen and stacked where two would overlap, and the ELIXIR's shout.
static func draw_over(a: Arena, ci: CanvasItem, dark: Color) -> void:
	if a.game_over:
		return
	var placed: Array[Rect2] = []
	for b: Dictionary in step_boxes(a):
		var r := _box_rect(a, b)
		for _i in 4:
			var hit := false
			for o: Rect2 in placed:
				if o.grow(1.0).intersects(r):
					hit = true
					r.position.y = o.position.y - BOX_H - BOX_STACK
			if not hit:
				break
		placed.append(r)
		_draw_box(a, ci, dark, b, r)
	_draw_shouts(a, ci, dark)


## Starts each box whose turn it is (the act banner gone, the box before it of her seat done and BOX_GAP past) with its
## light and sound, drops the boxes done (and those of a seat gone) and returns the boxes up now, in order.
static func step_boxes(a: Arena) -> Array:
	var boxes: Array = a.get_meta(META_BOXES, [])
	if boxes.is_empty():
		return []
	var clear: bool = a.banner.t <= 0.0 and a._banner_queue.is_empty()
	var busy := {}
	var keep: Array = []
	var up: Array = []
	for b: Dictionary in boxes:
		var slot: int = b.slot
		if not a.vp.has(slot):
			continue
		if float(b.at) < 0.0 and clear and not busy.has(slot):
			b.at = a.time
			_box_light(a, b)
		var age := a.time - float(b.at)
		if float(b.at) < 0.0 or age < BOX_T + BOX_GAP:
			busy[slot] = true
			keep.append(b)
		if float(b.at) >= 0.0 and age < BOX_T:
			up.append(b)
	a.set_meta(META_BOXES, keep)
	return up


## The tag of seat `slot` a box starts with (P1 .. P4).
static func seat_tag(slot: int) -> String:
	return "P%d" % (slot + 1)


## Box `b`'s top line as drawn: her seat's tag, then its words.
static func box_top(b: Dictionary) -> String:
	return seat_tag(int(b.slot)) + TAG_GAP + String(b.top)


## Where box `b` stands this frame: over its wizard (rising into place as it pops in), on the screen, under the HUD.
static func _box_rect(a: Arena, b: Dictionary) -> Rect2:
	var k := clampf((a.time - float(b.at)) / BOX_IN, 0.0, 1.0)
	var w := float(maxi(PixelFont.text_width(box_top(b)), PixelFont.text_width(String(b.name))) + 8 + ICON_COL)
	var at: Vector2 = a._on_screen((a.vp[int(b.slot)] as Dictionary).pos as Vector2) + Vector2(0, -BOX_UP - 6.0 * (1.0 - k))
	at.x = clampf(at.x, w / 2.0 + 2.0, G.SCREEN.x - w / 2.0 - 2.0)
	at.y = maxf(at.y, G.HUD_H + 12.0)
	return Rect2((at - Vector2(w / 2.0, BOX_H / 2.0)).floor(), Vector2(w, BOX_H))


static func _draw_box(a: Arena, ci: CanvasItem, dark: Color, b: Dictionary, box: Rect2) -> void:
	var t := a.time - float(b.at)
	var k := clampf(t / BOX_IN, 0.0, 1.0)
	var fade := clampf((BOX_T - t) / 0.3, 0.0, 1.0)
	var col: Color = b.col
	var slot := int(b.slot)
	var keepsake := int(b.what) == WorldSatchel.SHOW_KEEPSAKE
	if keepsake:
		col = prism(a)
	ci.draw_rect(box, Color(BOX_FILL, BOX_FILL.a * fade))
	ci.draw_rect(box, Color(col, fade), false, 1.0)
	ci.draw_rect(Rect2(box.position + Vector2(1, 1), Vector2(SEAT_STRIPE, box.size.y - 2)), Color(G.player_color(slot), fade))
	if k < 1.0:
		ci.draw_rect(box.grow(-1), Color(Color.WHITE, 0.5 * (1.0 - k) * fade), false, 1.0)
	var mid := box.position + Vector2(2 + ICON_COL / 2.0, BOX_H / 2.0)
	_draw_box_icon(a, ci, b, mid, fade)
	var tx := box.position.x + ICON_COL + (box.size.x - ICON_COL) / 2.0
	var top := box_top(b)
	var x := floorf(tx - PixelFont.text_width(top) / 2.0)
	var tag := seat_tag(slot) + TAG_GAP
	PixelFont.draw(ci, tag, Vector2(x, box.position.y + 2), 1, Color(G.player_color(slot).lerp(Color.WHITE, 0.25), fade),
		Color(dark, fade))
	x += tag.length() * (PixelFont.W + 1)
	if keepsake:
		prism_words(a, ci, String(b.top), x, box.position.y + 2, fade, dark)
	else:
		PixelFont.draw(ci, String(b.top), Vector2(x, box.position.y + 2), 1, Color(col, fade), Color(dark, fade))
	PixelFont.draw_centered(ci, String(b.name), tx, box.position.y + 11, 1, Color(WORDS, fade), Color(dark, fade))


## A box's picture, its middle on `mid`: the piece in its tier's colour (a keepsake's in the prism's, with a twinkle),
## the ELIXIR's or the NOVA FLASK's flask, the SIBYLLINE BOOK.
static func _draw_box_icon(a: Arena, ci: CanvasItem, b: Dictionary, mid: Vector2, fade: float) -> void:
	match int(b.what):
		WorldSatchel.SHOW_KEEPSAKE:
			SatchelArt.draw_piece_mid(ci, int(b.item), mid, prism(a, 0.0, PRISM_GEM_SAT), fade)
			twinkle(a, ci, mid + Vector2(4, -4), 0.0, 0.5, fade)
		WorldSatchel.SHOW_KEEP:
			SatchelArt.draw_piece_mid(ci, int(b.item), mid, b.col as Color, fade)
		WorldSatchel.SHOW_ELIXIR_PACKED:
			SatchelArt.draw_flask(ci, "elixir", mid, fade)
		WorldSatchel.SHOW_FLASK:
			SatchelArt.draw_flask(ci, "novas", mid, fade)
		WorldSatchel.SHOW_BOOK:
			Sprites.draw_mid(ci, "tome_rune", mid, Color(1, 1, 1, fade))


## Words drawn from `x` with each letter a step further round the prism.
static func prism_words(a: Arena, ci: CanvasItem, text: String, x: float, y: float, alpha: float, dark: Color) -> void:
	x = floorf(x)
	for i in text.length():
		PixelFont.draw(ci, text[i], Vector2(x, y), 1, Color(prism(a, -i * 0.07), alpha), Color(dark, alpha))
		x += PixelFont.W + 1


## A small four-point twinkle at `at` that lights GLINT_LIFE s of every GLINT_EVERY s (`phase` shifts it, a share of
## the turn), in the prism's colour `hue` turns on; between lights a dot of its colour stays (GLINT_DOT).
static func twinkle(a: Arena, ci: CanvasItem, at: Vector2, phase: float, hue: float, alpha: float = 1.0) -> void:
	var k := fposmod(a.time / GLINT_EVERY + phase, 1.0) * GLINT_EVERY / GLINT_LIFE
	var col := prism(a, hue, PRISM_GEM_SAT)
	var p := at.floor()
	if k >= 1.0:
		ci.draw_rect(Rect2(p, Vector2.ONE), Color(col, GLINT_DOT * alpha))
		return
	var arm := roundf(GLINT_ARM * sin(k * PI))
	ci.draw_rect(Rect2(p - Vector2(arm + 1, 1), Vector2(arm * 2 + 3, 3)), Color(GLINT_BACK, GLINT_BACK.a * alpha))
	ci.draw_rect(Rect2(p - Vector2(1, arm + 1), Vector2(3, arm * 2 + 3)), Color(GLINT_BACK, GLINT_BACK.a * alpha))
	ci.draw_rect(Rect2(p - Vector2(arm, 0), Vector2(arm * 2 + 1, 1)), Color(col, alpha))
	ci.draw_rect(Rect2(p - Vector2(0, arm), Vector2(1, arm * 2 + 1)), Color(col, alpha))
	if arm >= 3.0: # at its brightest: a pale heart and the diagonals in the far side of the prism
		ci.draw_rect(Rect2(p - Vector2(1, 1), Vector2(3, 3)), Color(col.lerp(Color.WHITE, 0.6), alpha))
		for d: Vector2 in [Vector2(-2, -2), Vector2(2, -2), Vector2(-2, 2), Vector2(2, 2)]:
			ci.draw_rect(Rect2(p + d, Vector2.ONE), Color(prism(a, hue + 0.5, PRISM_GEM_SAT), alpha))
	ci.draw_rect(Rect2(p, Vector2.ONE), Color(Color.WHITE, alpha))


## The light and sound of a box as it comes up over her; its mark on her HUD panel lights with it.
static func _box_light(a: Arena, b: Dictionary) -> void:
	var slot: int = b.slot
	var feet: Vector2 = (a.vp[slot] as Dictionary).pos
	var at := feet + Vector2(0, -12)
	match int(b.what):
		WorldSatchel.SHOW_KEEPSAKE:
			a.fx.ring(feet, 3.0, 34.0, 0.7, prism(a), 2.0)
			a.fx.ring(feet, 2.0, 22.0, 0.5, prism(a, 0.5), 1.0)
			for i in 18:
				var ang := TAU * i / 18.0
				a.fx.spawn(at, Vector2(cos(ang), sin(ang)) * 80.0, 0.7, 2.0, Color.WHITE, prism(a, i / 18.0), true, 2.5, -30.0)
			_light(a, slot, "gem")
			Sfx.play("star", -2.0, 1.2)
			Sfx.play("powerup", -6.0, 1.3)
		WorldSatchel.SHOW_KEEP:
			a.fx.burst(at, 14, 70.0, 0.6, 1.5, Color.WHITE, b.col, true)
			a.fx.ring(feet, 3.0, 24.0, 0.5, b.col, 2.0)
			_light(a, slot, "kept")
			Sfx.play("powerup", -4.0)
		WorldSatchel.SHOW_ELIXIR_PACKED:
			a.fx.sparkle(at, ELIXIR_GREEN, 12)
			_light(a, slot, "flask")
			Sfx.play("pickup", -6.0, 1.2)
		WorldSatchel.SHOW_FLASK:
			a.fx.sparkle(at, NOVA_GOLD, 14)
			_light(a, slot, "novas", int(b.count))
			Sfx.play("nova", -10.0, 1.5)
			Sfx.play("pickup", -6.0, 1.4)
		WorldSatchel.SHOW_BOOK:
			for i in 10: # loose pages, turning as they rise
				a.fx.spawn(at + Vector2(a.fx.rng.randf_range(-6.0, 6.0), 0), Vector2(a.fx.rng.randf_range(-30.0, 30.0),
					a.fx.rng.randf_range(-70.0, -30.0)), a.fx.rng.randf_range(0.5, 0.9), 2.0, WORDS, BOOK_INK, false, 1.5)
			a.fx.ring(feet, 3.0, 24.0, 0.5, BOOK_INK, 2.0)
			_light(a, slot, "weapon")
			Sfx.play("page_turn")
			Sfx.play("powerup", -6.0, 1.2)


## The ELIXIR stands her up at full hearts: the flask breaks over her in a green flash, she is held solid (holds_solid)
## while rings and motes rise off her (glints draws them on her), ELIXIR! and her FULL HEARTS go up, her hearts light.
static func _drink(a: Arena, slot: int, pos: Vector2, back: int) -> void:
	var at := pos + Vector2(0, -10)
	a.fx.flash(at, 30.0, ELIXIR_GREEN, 0.25)
	for i in 9: # the flask's glass
		var ang := -PI * 0.5 + (i - 4) * 0.33
		a.fx.spawn(pos + Vector2(0, -26), Vector2(cos(ang), sin(ang)) * 75.0, 0.6, 1.0, ELIXIR_GLASS, Color(ELIXIR_GLASS, 0.0),
			false, 1.0, 240.0)
	a.fx.anim("fx_burst", 4, pos + Vector2(0, -26), 0.35, ELIXIR_GLASS)
	_note(a, META_STAND, slot, a.time)
	_note(a, META_BACK, slot, back)
	var shouts: Array = a.get_meta(META_SHOUTS, [])
	shouts.append({"slot": slot, "at": a.time, "pos": pos, "back": back})
	a.set_meta(META_SHOUTS, shouts)
	a._add_shake(2.0)
	_light(a, slot, "hearts")
	Sfx.play("revive", -2.0, 1.1)
	Sfx.play("heal", -2.0)


## Seconds since seat `slot` drank her ELIXIR (a large number when she has not).
static func since_stand(a: Arena, slot: int) -> float:
	return a.time - float((a.get_meta(META_STAND, {}) as Dictionary).get(slot, -99.0))


## Whether wizard `p` (a view dict) is held solid now: STAND_SOLID s after her ELIXIR the hurt's blink does not hide
## her (ArenaDrawWorld._draw_player asks), so she is seen standing again.
static func holds_solid(a: Arena, p: Dictionary) -> bool:
	return since_stand(a, int(p.get("slot", -1))) < STAND_SOLID


## Whether wizard `p` is blinked out this frame (the hurt's blink, as ArenaDrawWorld._draw_player draws it).
static func _blinked(a: Arena, p: Dictionary) -> bool:
	return float(p.get("invuln", 0.0)) > 0.0 and int(a.time * 20.0) % 2 == 0 and float(p.invuln) < 2.4 \
		and not holds_solid(a, p)


## Under wizard `p` (a view dict), before her sprite: a worn keepsake's aura behind her and its rainbow ring turning
## round her feet, outside the seat's own ring.
static func under(a: Arena, ci: CanvasItem, p: Dictionary) -> void:
	if int(p.get("keep", -1)) < 0:
		return
	if _ring_px.is_empty():
		_ring_px = _ring_rim(RING_W, RING_H, RING_THICK)
	var mid := (p.pos as Vector2).floor()
	Sprites.glow(ci, mid + Vector2(0, -AURA_UP), AURA_R, Color(prism(a, 0.5, PRISM_GEM_SAT), AURA_ALPHA))
	for px: Array in _ring_px:
		ci.draw_rect(Rect2(mid + (px[0] as Vector2), Vector2.ONE), Color(prism(a, float(px[1]) * RING_HUES, PRISM_GEM_SAT), RING_ALPHA))


## The rim pixels of a `w` x `h` oval round (0, 0), `thick` px thick (those not in the oval `thick` px inside it):
## [offset, its angle as a share of a turn] each.
static func _ring_rim(w: int, h: int, thick: int) -> Array:
	var out: Array = []
	for y in h:
		for x in w:
			if not _satchel_in_oval(x, y, w, h) or _satchel_in_oval(x - thick, y - thick, w - 2 * thick, h - 2 * thick):
				continue
			var off := Vector2(x - w / 2, y - h / 2)
			out.append([off, fposmod(off.angle() / TAU, 1.0)])
	return out


static func _satchel_in_oval(x: int, y: int, w: int, h: int) -> bool:
	if x < 0 or y < 0 or x >= w or y >= h:
		return false
	return Vector2((x + 0.5) / w * 2.0 - 1.0, (y + 0.5) / h * 2.0 - 1.0).length_squared() <= 1.0


## Over every wizard of `list` (view dicts), after them all so none hides one: a worn keepsake's twinkles, and the
## ELIXIR's stand on her who drank it.
static func glints(a: Arena, ci: CanvasItem, list: Array) -> void:
	for p: Dictionary in list:
		glint(a, ci, p)
		_draw_stand(a, ci, p)


## A worn keepsake's twinkles on wizard `p` (a view dict): three spots on her take turns, each in its own part of the
## prism, a dot of its colour between; they blink with her while she is safe after a hit.
static func glint(a: Arena, ci: CanvasItem, p: Dictionary) -> void:
	if int(p.get("keep", -1)) < 0 or _blinked(a, p):
		return
	var slot: int = p.slot
	for i in GLINT_SPOTS.size():
		twinkle(a, ci, (p.pos as Vector2) + GLINT_SPOTS[i], slot * 0.37 + i / float(GLINT_SPOTS.size()), slot * 0.25 + i / 3.0)


## The ELIXIR's stand on wizard `p`, while it lasts: a green flash over her (her own picture, white tinted green),
## rings running out on her feet, green motes rising off her and the hearts it gave back opening over her, all following
## her.
static func _draw_stand(a: Arena, ci: CanvasItem, p: Dictionary) -> void:
	var t := since_stand(a, int(p.slot))
	if t < 0.0 or t >= maxf(STAND_RING_T, SHOUT_T):
		return
	var feet := (p.pos as Vector2) + Vector2(0, 1)
	if t < STAND_FLASH:
		var still := Still.hero_name(int(p.get("cls", 0)), bool(p.get("ai", false)), int(p.get("race", -1)))
		var tint := Color(ELIXIR_GREEN.lerp(Color.WHITE, 0.35), 0.85 * (1.0 - t / STAND_FLASH))
		if still.is_empty() or not Still.draw(ci, still, feet, _facing(p), a.time + int(p.slot) * 0.5, bool(p.get("moving", false)),
				tint, true):
			Sprites.glow(ci, feet + Vector2(0, -10), 16.0, tint)
	if t < STAND_RING_T:
		var k := t / STAND_RING_T
		var r := lerpf(4.0, STAND_RING, 1.0 - pow(1.0 - k, 2.0))
		ci.draw_arc(feet, r, 0.0, TAU, maxi(16, int(r)), Color(ELIXIR_GREEN, 1.0 - k), 3.0)
		ci.draw_arc(feet, r * 0.62, 0.0, TAU, maxi(12, int(r * 0.62)), Color(Color.WHITE, 0.8 * (1.0 - k)), 1.0)
	var rise := clampf(t / SHOUT_T, 0.0, 1.0)
	for i in STAND_MOTES: # each mote its own place round her and its own pace, a green or a white plus
		var ang := TAU * i / float(STAND_MOTES) + int(p.slot)
		var pace := 0.6 + 0.4 * fposmod(i * 0.618, 1.0)
		var at := feet + Vector2(cos(ang) * (5.0 + 4.0 * fposmod(i * 0.37, 1.0)), -6.0 - STAND_RISE * rise * pace)
		var alpha := clampf(1.0 - rise * pace, 0.0, 1.0)
		var c := ELIXIR_GREEN if i % 3 else ELIXIR_GLASS
		var q := at.floor()
		ci.draw_rect(Rect2(q - Vector2(1, 0), Vector2(3, 1)), Color(c, alpha))
		ci.draw_rect(Rect2(q - Vector2(0, 1), Vector2(1, 3)), Color(c, alpha))
	if t >= SHOUT_T:
		return
	var fade := clampf((SHOUT_T - t) / 0.35, 0.0, 1.0)
	var n := clampi(int((a.get_meta(META_BACK, {}) as Dictionary).get(int(p.slot), 1)), 1, SHOUT_HEARTS)
	var open := HEART_ARC * (1.0 - pow(1.0 - clampf(t / (SHOUT_T * 0.5), 0.0, 1.0), 2.0))
	var mid := feet + Vector2(0, -HEART_FROM)
	for i in n:
		var ang := -PI / 2.0 + (HEART_SPREAD * (float(i) / (n - 1) - 0.5) if n > 1 else 0.0)
		var at := mid + Vector2(cos(ang), sin(ang)) * (4.0 + open) - Vector2(2, 2)
		_elixir_heart(ci, at.floor(), clampf(fade * 1.2 - i * 0.04, 0.0, 1.0))


## Which way wizard `p`'s picture faces, as ArenaDrawWorld._draw_player turns it: left only when she aims sideways left.
static func _facing(p: Dictionary) -> int:
	var aim: Vector2 = p.get("aim", Vector2.RIGHT)
	if absf(aim.y) > absf(aim.x) * 1.1:
		return 1
	return -1 if aim.x < 0.0 else 1


## The ELIXIR's shouts up now: ELIXIR! over her at twice the size, white as it lands and then the elixir's green, with
## her seat's tag and FULL HEARTS over it (her hearts open on her: _draw_stand). Each follows her.
static func _draw_shouts(a: Arena, ci: CanvasItem, dark: Color) -> void:
	var shouts: Array = a.get_meta(META_SHOUTS, [])
	if shouts.is_empty():
		return
	var keep: Array = []
	for s: Dictionary in shouts:
		var t := a.time - float(s.at)
		if t >= SHOUT_T:
			continue
		keep.append(s)
		var slot := int(s.slot)
		var feet: Vector2 = s.pos
		if a.vp.has(slot):
			feet = (a.vp[slot] as Dictionary).pos
		var on := a._on_screen(feet)
		var fade := clampf((SHOUT_T - t) / 0.35, 0.0, 1.0)
		var land := clampf(t / 0.12, 0.0, 1.0)
		var text := "ELIXIR!"
		var tw := PixelFont.text_width(text, 2)
		var tx := clampf(on.x - tw / 2.0, 2.0, G.SCREEN.x - tw - 2.0)
		var ty := maxf(on.y - SHOUT_UP - 4.0 * (1.0 - land), G.HUD_H + 2.0 + SHOUT_SUB)
		PixelFont.draw(ci, text, Vector2(tx, ty), 2, Color(dark, fade), Color(dark, fade))
		var top := Color.WHITE.lerp(Color("eafff0"), land)
		PixelFont.draw_gradient(ci, text, Vector2(tx, ty), 2, Color(top, fade),
			Color(Color.WHITE.lerp(ELIXIR_GREEN, land), fade))
		var tag := seat_tag(slot) + TAG_GAP
		var sub_w := PixelFont.text_width(tag + SHOUT_WORDS)
		var sx := floorf(tx + tw / 2.0 - sub_w / 2.0)
		PixelFont.draw(ci, tag, Vector2(sx, ty - SHOUT_SUB), 1, Color(G.player_color(slot).lerp(Color.WHITE, 0.25), fade),
			Color(dark, fade))
		PixelFont.draw(ci, SHOUT_WORDS, Vector2(sx + tag.length() * (PixelFont.W + 1), ty - SHOUT_SUB), 1, Color(WORDS, fade),
			Color(dark, fade))
	a.set_meta(META_SHOUTS, keep)


## A 5 px heart (the HUD's) at `p` with its alpha, over a dark rim so it holds on any floor.
static func _elixir_heart(ci: CanvasItem, p: Vector2, alpha: float) -> void:
	for r: Rect2 in [Rect2(0, 1, 5, 2), Rect2(1, 0, 1, 1), Rect2(3, 0, 1, 1), Rect2(1, 3, 3, 1), Rect2(2, 4, 1, 1)]:
		ci.draw_rect(Rect2(p + r.position - Vector2.ONE, r.size + Vector2(2, 2)), Color(HEART_RIM, 0.7 * alpha))
	for r: Rect2 in [Rect2(0, 1, 5, 2), Rect2(1, 0, 1, 1), Rect2(3, 0, 1, 1), Rect2(1, 3, 3, 1), Rect2(2, 4, 1, 1)]:
		ci.draw_rect(Rect2(p + r.position, r.size), Color(HEART_RED, alpha))
	ci.draw_rect(Rect2(p + Vector2(1, 1), Vector2.ONE), Color(HEART_SHINE, alpha))
