class_name ArenaHud
extends RefCounted
## Arena: the HUD, the party bar, the off-screen markers and the heart, hat and star glyphs.
## Static helpers: `a` is the Arena that owns the state.

## The HUD strip: one 108 px panel per seat at PANEL_X and a 44 px column in the middle (CENTRE). Each panel's
## content starts PANEL_PAD in; the level-up tab and tray of a seat hang under its panel (ArenaTray).
const PANEL_X: Array[int] = [2, 110, 262, 370]
const PANEL_W := 108
const PANEL_PAD := 2
const CENTRE := Rect2(218, 0, 44, G.HUD_H)

static func _draw_hud(a: Arena) -> void:
	var ci := a.hud
	var dark := Color("0b0716")
	# The HUD band: the arena scrolls under it.
	ci.draw_rect(Rect2(0, 0, G.SCREEN.x, G.HUD_H), Color(dark, 0.92))
	ci.draw_rect(Rect2(0, G.HUD_H, G.SCREEN.x, 1), Color("2f2450"))
	_draw_offscreen(a, ci)
	# Player panels
	for slot in 4:
		var x: float = PANEL_X[slot] + PANEL_PAD
		var col := G.player_color(slot)
		if seat_tag(a.vp, slot) == "":
			continue
		var p: Dictionary = a.vp[slot]
		hud_text(ci, seat_tag(a.vp, slot), Vector2(x, 2), col, dark) # A: an apprentice
		hud_text(ci, "%07d" % p.score, Vector2(x + 18, 2), Color("fff6e0"), dark)
		vitals(a, ci, slot, x, p, dark)
		build(a, ci, slot, x, p, dark)
		satchel_marks(a, ci, slot, x, p, dark)
		if p.combo >= 5:
			var cc := Color.WHITE if int(a.time * 8) % 2 == 0 else G.player_fx(slot)
			hud_text(ci, "x%d" % p.combo, Vector2(x, 17), cc, dark)
		# Gold keeps to its own panel: four digits and more push the coin left.
		var gold_text := "%d" % p.get("gold", 0)
		var gx := minf(x + 85, x + PANEL_W - PANEL_PAD * 2 - 1 - PixelFont.text_width(gold_text))
		Sprites.draw_at(ci, "coin", Vector2(gx - 5, 23))
		hud_text(ci, gold_text, Vector2(gx, 17), Color("ffd23d"), dark)
	centre(a, ci, dark)
	reading_card(a, ci, dark)
	_draw_party_bar(a, ci, dark)
	ArenaDrawBoss.bar(a, ci, dark)
	ArenaDrawBoss.word(a, ci, dark)
	ArenaDrawWorld._draw_hint(a, ci)
	ArenaFateView._draw_reveals(a, ci, dark)
	ArenaDrawSatchel.draw_over(a, ci, dark)
	ArenaFateView._draw_card_reveal(a, ci, dark)
	ArenaFateView._draw_bets(a, ci, dark)
	# Banner
	if a.banner.t > 0.0:
		var k: float = 1.0 - a.banner.t / a.banner.max
		var slide := 0.0
		if k < 0.12:
			slide = (1.0 - k / 0.12) * 260.0
		elif a.banner.t < 0.3:
			slide = -(1.0 - a.banner.t / 0.3) * 260.0
		var y := 96.0
		if a.banner.act != "":
			ArenaFateView._draw_act_card(a, ci, k, slide)
		else:
			ArenaFateView._draw_banner(a, ci, dark, y, slide)
	ArenaOvertime.draw_hud(a, ci, dark) # the offer, Overtime's plate, THE TOWER HOLDS
	ArenaGifts.draw_hud(a, ci, dark) # a boss phase's gift: its line
	reading_reveal(a, ci, dark)
	ArenaTalk.draw(a, ci, dark)
	# The level-up cards go over the banners and the act card, so a banner never hides a tray's last row.
	if not a.game_over and not a.paused:
		ArenaTray._draw_draws(a, ci, dark)
	else:
		ArenaTray.hide_trays(a) # an open tray sits on a layer of its own, over this band
	# Screen flash
	var flash_a: float = Save.settings.flash_alpha(a.screen_flash.a)
	if flash_a > 0.0:
		ci.draw_rect(Rect2(Vector2.ZERO, G.SCREEN), Color(a.screen_flash, flash_a))
	if a.game_over:
		ArenaResultsView._draw_game_over(a, ci)
	elif a.paused:
		ArenaResultsView._draw_pause(a, ci)


## PixelFont.draw at scale 1 (with an opaque outline, or none), two pictures a glyph (its outline, then its lit
## pixels) cut from one texture instead of one rect a lit pixel: the panels' names, scores and gold were some 900 rects
## a frame, and one texture keeps a line in one batch. The same pixels: every outline first, then every glyph, as
## PixelFont lays them. An outline that is not opaque goes to PixelFont (its rects overlap, and each overlap darkens).
static func hud_text(ci: CanvasItem, text: String, pos: Vector2, color: Color, outline := Color(0, 0, 0, 0)) -> void:
	if outline.a > 0.0 and outline.a < 1.0:
		PixelFont.draw(ci, text, pos, 1, color, outline)
		return
	var at := PackedVector2Array()
	for i: int in text.length():
		var slot: Variant = _hud_slot(text[i])
		if slot == null: # past HUD_SLOTS
			PixelFont.draw(ci, text, pos, 1, color, outline)
			return
		at.append(slot)
	pos = pos.floor()
	var step := float(PixelFont.W + 1)
	if outline.a > 0.0:
		var rim := Vector2(PixelFont.W + 2, PixelFont.H + 2)
		for i: int in at.size():
			ci.draw_texture_rect_region(_hud_tex, Rect2(pos + Vector2(i * step - 1.0, -1.0), rim), Rect2(at[i], rim), outline)
	var size := Vector2(PixelFont.W, PixelFont.H)
	var fill := Vector2(1.0, PixelFont.H + 3)
	for i: int in at.size():
		ci.draw_texture_rect_region(_hud_tex, Rect2(pos + Vector2(i * step, 0.0), size), Rect2(at[i] + fill, size), color)


## hud_text's texture: a slot a character it has drawn, made at its first use and never changed, each its outline
## (every pixel within one of PixelFont.cells, W+2 x H+2) over its lit pixels (W x H, from y H+3), white, a pixel
## apart. A character past HUD_SLOTS goes to PixelFont.
const HUD_SLOTS := 96
const HUD_SLOT := Vector2i(PixelFont.W + 3, 2 * PixelFont.H + 4)
static var _hud_img: Image = null
static var _hud_tex: ImageTexture = null
static var _hud_at := {} # character -> its slot's top left

static func _hud_slot(ch: String) -> Variant:
	var made: Variant = _hud_at.get(ch)
	if made != null or _hud_at.size() >= HUD_SLOTS:
		return made
	if _hud_img == null:
		_hud_img = Image.create(HUD_SLOTS * HUD_SLOT.x, HUD_SLOT.y, false, Image.FORMAT_RGBA8)
	var o := Vector2i(_hud_at.size() * HUD_SLOT.x, 0)
	for c: Vector2 in PixelFont.cells(ch):
		_hud_img.set_pixel(o.x + 1 + int(c.x), o.y + PixelFont.H + 3 + int(c.y), Color.WHITE)
		for dx: int in 3:
			for dy: int in 3:
				_hud_img.set_pixel(o.x + int(c.x) + dx, o.y + int(c.y) + dy, Color.WHITE)
	if _hud_tex == null:
		_hud_tex = ImageTexture.create_from_image(_hud_img)
	else:
		_hud_tex.update(_hud_img)
	_hud_at[ch] = Vector2(o)
	return _hud_at[ch]


## The Reading's card on the HUD (the run's Reading from the header's W_READING, on every seat's screen): a small card
## (the suit's mark and the number) with the number's word and the suit's word beside it, the block centred at
## READING_MID. The second seat's panel ends where the middle column (CENTRE, 218..262) starts: while it is shown the
## words have no room, and the card stands alone at READING_MID, inside the column, where the reveal flies it.
const READING_MID := 234.0
const READING_AT_Y := 3.0
const READING_GAP := 3
## The reveal at the run's start (it waits for the act banner to leave): seconds before the card pops in, how long it
## pops, how long it is held large, how long it flies to the strip. The big card stands at the left, off the
## wizards at the spawn and the banner, with its words at twice the size beside it.
const REVEAL_POP := 0.3
const REVEAL_HOLD := 2.2
const REVEAL_FLY := 0.65
const REVEAL_AT := Vector2(14, 34)
const REVEAL_TEXT_X := 138.0
const REVEAL_DIM := 0.35


## The run's Reading as a key, "" for none (or a header too short to say).
static func reading_key(a: Arena) -> String:
	if a.vw.size() <= World.W_READING:
		return ""
	var i := int(a.vw[World.W_READING])
	return Readings.ROWS[i][Readings.KEY] if i >= 0 and i < Readings.ROWS.size() else ""


## Seconds since the reveal began, -1 while the act banner still holds the screen.
static func reveal_t(a: Arena) -> float:
	if not a.has_meta("reading_t0"):
		if a.banner.t > 0.0 or not a._banner_queue.is_empty():
			return -1.0
		a.set_meta("reading_t0", a.time)
	return a.time - float(a.get_meta("reading_t0"))


static func reading_card(a: Arena, ci: CanvasItem, dark: Color) -> void:
	var key := reading_key(a)
	if key == "" or a.game_over:
		return
	var t := reveal_t(a)
	if t < REVEAL_POP + REVEAL_HOLD + REVEAL_FLY * 0.8:
		return
	var x := reading_card_x(a, key)
	ReadingCard.mini(ci, Vector2(x, READING_AT_Y), key)
	if not reading_card_labelled(a):
		return
	var light: Color = (ReadingCard.SUITS[ReadingCard.suit_of(key)] as Array)[1]
	var lines := ReadingCard.label_of(key)
	PixelFont.draw(ci, lines[0], Vector2(x + ReadingCard.MINI_W + READING_GAP, 5), 1, light, dark)
	PixelFont.draw(ci, lines[1], Vector2(x + ReadingCard.MINI_W + READING_GAP, 14), 1, Color("c9b8ff"), dark)


## True when the HUD card's words have room beside it: the second seat's panel is not shown.
static func reading_card_labelled(a: Arena) -> bool:
	return seat_tag(a.vp, 1) == ""


## The HUD card's left edge for Reading `key`: its block (the card, READING_GAP, the wider of its two words) centred at
## READING_MID, or READING_MID itself for the card alone (reading_card_labelled).
static func reading_card_x(a: Arena, key: String) -> float:
	if not reading_card_labelled(a):
		return READING_MID
	var lines := ReadingCard.label_of(key)
	var lw := maxi(PixelFont.text_width(lines[0]), PixelFont.text_width(lines[1]))
	return floorf(READING_MID - (ReadingCard.MINI_W + READING_GAP + lw) / 2.0)


## The kept card shown large at the left with "YOUR READING", its name and words at twice the size beside it, then
## flown to its place in the strip. The card drops in at its own size (a pixel font stays whole only at whole scales).
static func reading_reveal(a: Arena, ci: CanvasItem, dark: Color) -> void:
	var key := reading_key(a)
	if key == "" or a.game_over:
		return
	var t := reveal_t(a)
	var fly_at := REVEAL_POP + REVEAL_HOLD
	if t < 0.0 or t > fly_at + REVEAL_FLY * 0.8:
		return
	var size := Vector2(ReadingCard.W, ReadingCard.H)
	var home := Vector2(READING_MID, READING_AT_Y) + Vector2(ReadingCard.MINI_W, ReadingCard.MINI_H) / 2.0
	var mid := REVEAL_AT + size / 2.0
	var s := 1.0
	var words := 1.0
	if t < REVEAL_POP:
		var k := t / REVEAL_POP
		mid.y -= (1.0 - pow(k, 0.5)) * 60.0
		words = 0.0
	elif t > fly_at:
		var k := clampf((t - fly_at) / REVEAL_FLY, 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		mid = mid.lerp(home, k)
		s = lerpf(1.0, ReadingCard.MINI_W / size.x, k)
		words = 0.0
	ci.draw_rect(Rect2(0, 32, G.SCREEN.x, G.SCREEN.y - 32), Color(dark, reveal_dim(a)))
	ci.draw_set_transform(mid, 0.0, Vector2(s, s))
	ReadingCard.face(ci, -size / 2.0, key, 1.0 if t < fly_at else 0.0, false)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if words > 0.0:
		var light: Color = (ReadingCard.SUITS[ReadingCard.suit_of(key)] as Array)[1]
		var y := REVEAL_AT.y + 4.0
		PixelFont.draw(ci, "YOUR READING", Vector2(REVEAL_TEXT_X, y), 2, Color("ffd94d"), dark)
		y += 22.0
		for line: String in ReadingCard.words_of(key):
			PixelFont.draw(ci, line, Vector2(REVEAL_TEXT_X, y), 2, Color("fff6e0"), dark)
			y += 16.0


## How dark the reveal lays the room under the strip now: REVEAL_DIM while the card is held, rising as it pops and
## falling as it flies, 0 with no reveal on the screen (reading_reveal; ArenaReadingFx dims its own plate by it).
static func reveal_dim(a: Arena) -> float:
	if reading_key(a) == "" or a.game_over:
		return 0.0
	var t := reveal_t(a)
	var fly_at := REVEAL_POP + REVEAL_HOLD
	if t < 0.0 or t > fly_at + REVEAL_FLY * 0.8:
		return 0.0
	if t < REVEAL_POP:
		return REVEAL_DIM * (t / REVEAL_POP)
	if t > fly_at:
		var k := clampf((t - fly_at) / REVEAL_FLY, 0.0, 1.0)
		return REVEAL_DIM * (1.0 - k * k * (3.0 - 2.0 * k))
	return REVEAL_DIM


## What a seat's panel is headed with: P1 for a human's, A1 for an apprentice's, nothing for an empty seat (seats are
## taken in the lobby: none joins a run, so an empty seat stays empty). `seats` is the arena's view of the wizards.
static func seat_tag(seats: Dictionary, slot: int) -> String:
	if not seats.has(slot):
		return ""
	var p: Dictionary = seats[slot]
	return ("A%d" if p.get("ai", false) else "P%d") % (slot + 1)


## A seat's vitals in its panel (content from `x`): hearts, lives (small hats) and nova charges (stars) on the
## second row, and "..." on the third while the wizard waits to respawn. A fallen wizard's hearts give way to DOWN
## and the seconds until she gets up by herself (none on her last life), over a bar of the ritual's progress; her
## call's arrow at the screen's edge is drawn from here too.
static func vitals(a: Arena, ci: CanvasItem, slot: int, x: float, p: Dictionary, dark: Color) -> void:
	var col := G.player_color(slot)
	if p.get("down", false):
		var left: float = p.get("down_left", -1.0)
		var blink := int(a.time * 2.0) % 2 == 0
		# Row two is 8 px tall between the score and the third row: the 7 px text fits only without an outline.
		PixelFont.draw(ci, "DOWN", Vector2(x, 9), 1, Color("ff6a4d") if blink else Color("fff6e0"))
		if left > 0.0:
			PixelFont.draw(ci, "%d" % ceili(left), Vector2(x + 24, 9), 1, col.lerp(Color.WHITE, 0.5)) # ends 3 px before the hats at x + 38
		var prog := clampf(float(p.get("revive", 0.0)), 0.0, 1.0)
		if prog > 0.0:
			ci.draw_rect(Rect2(x, 16, 23, 1), Color(dark, 1.0).lightened(0.15))
			ci.draw_rect(Rect2(x, 16, 23 * prog, 1), col.lerp(Color.WHITE, 0.4))
	else:
		var mh: int = p.get("max_hp", World.BASE_HEARTS)
		var hstep := 7.0 if mh <= World.BASE_HEARTS else 35.0 / mh
		# The lost hearts THE DEVIL counts burn (the first ones lost, next to her full hearts).
		var burning := int(p.hp) + ArenaDrawFx.devil_hearts_burning(p)
		for h in mh:
			_heart(a, ci, Vector2(x + floorf(h * hstep), 10), h < p.hp, h >= p.hp and h < burning)
	for l in mini(p.lives, 5):
		_hat(a, ci, Vector2(x + 38 + l * 6, 10), col)
	var skill := Still.icon(Still.skill_icon(Classes.skill(int(p.get("cls", 0)))), SKILL_ICON)
	var lit := ArenaDrawArcana.pip_flash(a, slot) # THE TOWER gave a charge back: its pip, the newest, flashes
	for b in mini(p.bombs, 4):
		if lit > 0.0 and b == mini(p.bombs, 4) - 1:
			# The pip lights as itself: a gold frame that closes in on it, the star drawn pale on top.
			var g := floorf(3.0 * lit)
			ci.draw_rect(Rect2(x + 71 + b * 7 - g, 9 - g, 8 + 2 * g, 8 + 2 * g), Color(ArenaDrawArcana.GOLD, 0.9 * lit), false, 1.0)
			ci.draw_rect(Rect2(x + 72 + b * 7, 10, 6, 6), Color(ArenaDrawArcana.GOLD, 0.35 * lit))
		if skill != null:
			ci.draw_texture(skill, Vector2(x + 72 + b * 7, 10)) # the class skill's own mark in place of the star
		else:
			_star(a, ci, Vector2(x + 72 + b * 7, 10))
	if not p.alive and not p.get("down", false) and p.lives > 0:
		PixelFont.draw(ci, "...", Vector2(x + 40, 17), 1, col)


## A seat's satchel on her panel (CL § 46; ArenaDrawSatchel), on the third row SATCHEL_MARK_X in (clear of the combo
## and the respawn dots): her worn keepsake's gem in the prism's colours with its twinkle, the shield of the piece she
## kept in its tier's colour, a waiting ELIXIR's green flask. Each is framed for a moment as its box comes up over her,
## so the eye joins the mark to its name; the pips a NOVA FLASK added are framed in gold, her weapon's slot in the
## SIBYLLINE BOOK's violet, the hearts an ELIXIR filled in green.
const SATCHEL_MARK_X := 26.0
const SATCHEL_MARK_STEP := 9.0
const SATCHEL_MARK_Y := 17.0

static func satchel_marks(a: Arena, ci: CanvasItem, slot: int, x: float, p: Dictionary, _dark: Color) -> void:
	var mx := x + SATCHEL_MARK_X
	if int(p.get("keep", -1)) >= 0:
		SatchelArt.draw_gem(ci, Vector2(mx, SATCHEL_MARK_Y), ArenaDrawSatchel.prism(a, slot * 0.25, ArenaDrawSatchel.PRISM_GEM_SAT))
		ArenaDrawSatchel.twinkle(a, ci, Vector2(mx + 5, SATCHEL_MARK_Y + 1), slot * 0.37, slot * 0.25 + 0.5)
		_satchel_mark_lit(a, ci, slot, "gem", mx, ArenaDrawSatchel.prism(a, slot * 0.25, ArenaDrawSatchel.PRISM_GEM_SAT))
		mx += SATCHEL_MARK_STEP
	var kept := ArenaDrawSatchel.kept_piece(a, slot)
	if not kept.is_empty():
		var tier_col: Color = a.RARITY_COLORS[clampi(int(kept[1]), Loot.COMMON, Loot.LEGENDARY)]
		SatchelArt.draw_shield(ci, Vector2(mx, SATCHEL_MARK_Y), tier_col)
		_satchel_mark_lit(a, ci, slot, "kept", mx, tier_col)
		mx += SATCHEL_MARK_STEP
	if ArenaDrawSatchel.elixir_waits(a, slot):
		SatchelArt.draw_flask(ci, "elixir", Vector2(mx + 3.5, SATCHEL_MARK_Y + 4.5))
		_satchel_mark_lit(a, ci, slot, "flask", mx, ArenaDrawSatchel.ELIXIR_GREEN)
	var shown := mini(int(p.bombs), 4)
	var nl := ArenaDrawSatchel.lit(a, slot, "novas")
	if nl > 0.0:
		var g := floorf(2.0 * nl)
		for b in range(maxi(0, shown - ArenaDrawSatchel.lit_count(a, slot, "novas")), shown):
			ci.draw_rect(Rect2(x + 71 + b * 7 - g, 9 - g, 8 + 2 * g, 8 + 2 * g), Color(ArenaDrawSatchel.NOVA_GOLD, 0.9 * nl), false, 1.0)
	var wl := ArenaDrawSatchel.lit(a, slot, "weapon")
	if wl > 0.0 and not (p.get("spells", []) as Array).is_empty():
		var wg := floorf(2.0 * wl)
		ci.draw_rect(Rect2(x + 63 - wg, 0 - wg, 10 + 2 * wg, 11 + 2 * wg), Color(ArenaDrawSatchel.BOOK_INK, 0.9 * wl), false, 1.0)
	var hl := ArenaDrawSatchel.lit(a, slot, "hearts")
	if hl > 0.0 and not p.get("down", false):
		ci.draw_rect(Rect2(x - 2, 9, 38, 7), Color(ArenaDrawSatchel.ELIXIR_GREEN, 0.9 * hl), false, 1.0)


## A satchel mark at `mx` on the third row framed in `col` while its box is new (ArenaDrawSatchel.lit), closing in.
static func _satchel_mark_lit(a: Arena, ci: CanvasItem, slot: int, what: String, mx: float, col: Color) -> void:
	var k := ArenaDrawSatchel.lit(a, slot, what)
	if k <= 0.0:
		return
	var g := floorf(2.0 * k)
	ci.draw_rect(Rect2(mx - 1 - g, SATCHEL_MARK_Y - 1 - g, 9 + 2 * g, 10 + 2 * g), Color(col, 0.9 * k), false, 1.0)


## The slot icons (`icons/spell_<key>`, `evo_<key>`, `passive_<key>`), reduced to these sizes, px: a spell's, a passive's.
const SLOT_ICON := 8
const PASSIVE_ICON := 6
## The nova charge's mark is the class skill's icon (`icons/skill_<key>`) at this size, px.
const SKILL_ICON := 6


## An icon in a build slot; false (draw the pips) when the slot's icon file does not exist. An evolved spell shows its
## `evo_` picture, else its spell's.
static func _slot_icon(ci: CanvasItem, upgrade_key: String, evolved: bool, at: Vector2, size: int, weapon: String = "") -> bool:
	var base := Still.icon_of(upgrade_key)
	var tex: Texture2D = null
	if evolved:
		tex = Still.icon("evo_" + base.trim_prefix("spell_"), size)
	if tex == null:
		tex = Still.icon(weapon, size) # a class weapon's own picture (`weapon_<skin>`), else its spell's
	if tex == null:
		tex = Still.icon(base, size)
	if tex == null:
		return false
	ci.draw_texture(tex, at.floor())
	return true


## A seat's build in its panel (content from `x`): one pip per spell slot in the order taken, filled by level (an
## evolved one glows white at the rim), and under it a thinner pip per passive slot; a free slot is a dim outline,
## so the player sees how many are left (the cap rises after the first boss).
static func build(a: Arena, ci: CanvasItem, _slot: int, x: float, p: Dictionary, _dark: Color) -> void:
	var spells: Array = p.get("spells", [])
	var passives: Array = p.get("passives", [])
	var cap: Vector2i = a.slot_cap
	var n_sp := clampi(maxi(spells.size(), cap.x), 1, World.P_SLOTS)
	var n_pa := clampi(maxi(passives.size(), cap.y), 0, World.P_SLOTS)
	# Four pips fit at 9 px a step; a fifth and sixth squeeze them to 7 px.
	var step := 9.0 if maxi(n_sp, n_pa) <= 4 else 7.0
	for k in n_sp:
		var px := x + 64 + k * step
		var wlv: int = int(spells[k][1]) if k < spells.size() else 0
		var sp := Upgrades.spell_of(int(spells[k][0])) if k < spells.size() else -1
		if wlv <= 0 or sp < 0:
			ci.draw_rect(Rect2(px, 3, step - 1, 4), Color("2a2140")) # a free slot: a dim frame
			ci.draw_rect(Rect2(px + 1, 4, step - 3, 2), Color("0b0716"))
			continue
		# Either evolution id (level MAX_LEVEL + id): id 2 shows as id 1 until a later job gives it a look of its own.
		var evolved := wlv > Spells.MAX_LEVEL
		if _slot_icon(ci, Upgrades.key(int(spells[k][0])), evolved, Vector2(px, 1), SLOT_ICON, Still.weapon_icon(int(p.get("cls", 0)), sp)):
			# The picture over a one pixel level bar (white at the rim once evolved).
			ci.draw_rect(Rect2(px, 9, step - 1, 1), Color.WHITE if evolved else Color("3a2f55"))
			ci.draw_rect(Rect2(px, 9, (step - 1) * mini(wlv, Spells.MAX_LEVEL) / Spells.MAX_LEVEL, 1), a.SPELL_COLORS[sp])
			continue
		ci.draw_rect(Rect2(px, 3, step - 1, 4), Color.WHITE if evolved else Color("3a2f55"))
		ci.draw_rect(Rect2(px + 1, 4, (step - 3) * mini(wlv, Spells.MAX_LEVEL) / Spells.MAX_LEVEL, 2), a.SPELL_COLORS[sp])
	for k in n_pa:
		var px := x + 64 + k * step
		if k >= passives.size():
			ci.draw_rect(Rect2(px, 8, step - 1, 2), Color("2a2140"))
			continue
		var idx := int(passives[k][0])
		var top := maxi(1, Upgrades.max_level(idx))
		if _slot_icon(ci, Upgrades.key(idx), false, Vector2(px, 11), PASSIVE_ICON):
			ci.draw_rect(Rect2(px, 11 + PASSIVE_ICON, step - 1, 1), Color("3a2f55"))
			ci.draw_rect(Rect2(px, 11 + PASSIVE_ICON, (step - 1) * mini(int(passives[k][1]), top) / top, 1), Color("ffd94d"))
			continue
		ci.draw_rect(Rect2(px, 8, step - 1, 2), Color("3a2f55"))
		ci.draw_rect(Rect2(px, 8, (step - 1) * mini(int(passives[k][1]), top) / top, 2), Color("ffd94d"))


## The 44 px column in the middle of the HUD strip (CENTRE). Empty for now.
static func centre(a: Arena, ci: CanvasItem, dark: Color) -> void:
	# The run's step (any but WIZARD) on a plate left of the level-and-clock pill, the way the lull's hangs right.
	if a.game_over or a.victory:
		return
	if a.seal != 0:
		var pw := PixelFont.text_width("LV %d" % a.party_level, 1) + 6 + PixelFont.text_width(ArenaFateView._clock(a.run_t), 1) + 8
		var step := Seals.title(a.seal)
		var sw := PixelFont.text_width(step, 1) + 8
		var sy := 234.0 if a.boss_f > 0.0 else G.SCREEN.y - 13.0
		var sx := floorf(240.0 - pw / 2.0) - 3.0 - sw
		ci.draw_rect(Rect2(sx, sy, sw, 12), Color(dark, 0.92))
		ci.draw_rect(Rect2(sx, sy - 1, sw, 1), Color("2f2450"))
		PixelFont.draw(ci, step, Vector2(sx + 4, sy + 3), 1, Color("8bff9e") if a.seal < 0 else Color("ffb347"), dark)
	# The fates in force: plain tags stacked over the level-and-clock pill at the foot of the screen.
	if a.fates.size() < 2:
		return
	var tags: Array[String] = []
	if a.fates[0] > 0.0:
		tags.append("NOVAS SEALED %d" % ceili(a.fates[0]))
	if a.fates[1] > 0.0:
		tags.append("NO POTIONS %d" % ceili(a.fates[1]))
	var y := (234.0 if a.boss_f > 0.0 else G.SCREEN.y - 13.0) - 12.0
	for tag: String in tags:
		var tw := PixelFont.text_width(tag, 1) + 8
		ci.draw_rect(Rect2(floorf(240.0 - tw / 2.0), y, tw, 11), Color(dark, 0.85))
		PixelFont.draw_centered(ci, tag, 240, y + 2, 1, Color("ff8a9a"), dark)
		y -= 12.0


## The party's one XP bar along the bottom edge of the HUD strip; at the foot of the screen (above the boss bar
## while a boss is up) the party level beside the run clock, and the lull's countdown next to them. The columns
## under the HUD strip belong to the wizards' card tabs and trays.
static func _draw_party_bar(a: Arena, ci: CanvasItem, dark: Color) -> void:
	var xf := clampf(float(a.party_xp) / float(maxi(1, a.party_need)), 0.0, 1.0)
	var y := G.HUD_H - 2.0
	var flash := clampf(1.0 - (a.time - a._lv_flash_t) / 0.6, 0.0, 1.0)
	ci.draw_rect(Rect2(0, y, G.SCREEN.x, 2), Color("1c2a24"))
	ci.draw_rect(Rect2(0, y, G.SCREEN.x * xf, 2), Color("5dff7a").lerp(Color.WHITE, flash))
	if flash > 0.0:
		ci.draw_rect(Rect2(0, y - 1, G.SCREEN.x, 3), Color(1, 1, 1, flash * 0.35))
	if a.game_over:
		return
	var lv := "LV %d" % a.party_level
	var clock := ArenaFateView._clock(a.run_t)
	var gap := 6
	var lw := PixelFont.text_width(lv, 1)
	var cw := PixelFont.text_width(clock, 1)
	var pw := lw + gap + cw + 8
	# The pill stays centred on its own and the lull plate hangs off its right side at one width, so nothing
	# jumps sideways when a lull starts or ends or its count drops a digit.
	var x0 := floorf(240.0 - pw / 2.0)
	var py := 234.0 if a.boss_f > 0.0 else G.SCREEN.y - 13.0
	var lc := Color("5dff7a").lerp(Color.WHITE, flash)
	ci.draw_rect(Rect2(x0, py, pw, 12), Color(dark, 0.92))
	ci.draw_rect(Rect2(x0, py - 1, pw, 1), Color("2f2450"))
	hud_text(ci, lv, Vector2(x0 + 4, py + 3), lc, dark)
	hud_text(ci, clock, Vector2(x0 + 4 + lw + gap, py + 3), Color("c9b8ff"), dark)
	if a.lull_left <= 0.0:
		return
	# The lull: a gold plate counting down, its bar draining; red in the last three seconds.
	var lull := "RESPITE %d" % ceili(a.lull_left)
	var rw := PixelFont.text_width("RESPITE 00", 1) + 8
	var lx := x0 + pw + 4
	var urgent := a.lull_left <= 3.0
	var pulse := 0.5 + 0.5 * sin(a.time * (10.0 if urgent else 4.0))
	var gc := Color("ffd94d").lerp(Color("ff6a4d"), pulse) if urgent else Color("ffd94d")
	ci.draw_rect(Rect2(lx - 1, py - 1, rw + 2, 14), Color(gc, 0.35 + 0.35 * pulse))
	ci.draw_rect(Rect2(lx, py, rw, 12), Color(dark, 0.95))
	PixelFont.draw(ci, lull, Vector2(lx + 4, py + 3), 1, gc, dark)
	ci.draw_rect(Rect2(lx + 1, py + 11, (rw - 2) * clampf(a.lull_left / a._lull_full, 0.0, 1.0), 1), gc)


## Arrows at the screen's edge pointing at what matters out of view: chests, cards and the Lich.
static func _draw_offscreen(a: Arena, ci: CanvasItem) -> void:
	var view := arrow_view()
	_draw_wizard_arrows(a, ci, view)
	var marks: Array = []
	for k: Array in a.vk:
		var kind: int = k[0]
		if kind == World.PK_CHEST or kind >= World.PK_CARD:
			marks.append([k[1], ArenaDrawFx._pickup_color(a, kind)])
	for e: Dictionary in a.ve.values():
		if e.type == World.LICH:
			marks.append([e.pos, Color("ff4df2") if a.boss_final else Color("4dfff0")])
	for m: Array in marks:
		var sp := a._on_screen(m[0])
		if view.grow(4).has_point(sp):
			continue
		var center := view.get_center()
		var d: Vector2 = (sp - center)
		# Where the line from the middle to the thing leaves the view.
		var tx := (view.size.x / 2.0) / maxf(absf(d.x), 0.001)
		var ty := (view.size.y / 2.0) / maxf(absf(d.y), 0.001)
		var at := center + d * minf(tx, ty)
		var dir := d.normalized()
		var side := Vector2(-dir.y, dir.x)
		var pulse := 0.6 + 0.4 * sin(a.time * 6.0)
		var col: Color = m[1]
		var tip := at
		var pts := PackedVector2Array([tip, tip - dir * 7.0 + side * 4.0, tip - dir * 7.0 - side * 4.0])
		ci.draw_colored_polygon(pts, Color(col, pulse))
		ci.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), Color(Occult.INK, 0.9), 1.0)


## A heart: red when full, dark when lost, and a smouldering ember when lost and THE DEVIL counts it (`burning`).
static func _heart(a: Arena, ci: CanvasItem, p: Vector2, full: bool, burning: bool = false) -> void:
	var c := Color("ff3b5c") if full else Color("3a2240")
	if burning:
		c = Color("6a1e1a").lerp(ArenaDrawFx.DEVIL_EMBER, 0.25 + 0.2 * sin(a.time * 7.0 + p.x))
	ci.draw_rect(Rect2(p + Vector2(0, 1), Vector2(5, 2)), c)
	ci.draw_rect(Rect2(p + Vector2(1, 0), Vector2(1, 1)), c)
	ci.draw_rect(Rect2(p + Vector2(3, 0), Vector2(1, 1)), c)
	ci.draw_rect(Rect2(p + Vector2(1, 3), Vector2(3, 1)), c)
	ci.draw_rect(Rect2(p + Vector2(2, 4), Vector2(1, 1)), c)
	if full:
		ci.draw_rect(Rect2(p + Vector2(1, 1), Vector2(1, 1)), Color("ffc0cc"))
	elif burning:
		ci.draw_rect(Rect2(p + Vector2(2, 2), Vector2(1, 1)), ArenaDrawFx.DEVIL_EMBER)


static func _hat(a: Arena, ci: CanvasItem, p: Vector2, c: Color) -> void:
	ci.draw_rect(Rect2(p + Vector2(2, 0), Vector2(1, 1)), c)
	ci.draw_rect(Rect2(p + Vector2(1, 1), Vector2(3, 2)), c)
	ci.draw_rect(Rect2(p + Vector2(0, 3), Vector2(5, 1)), c.darkened(0.3))


static func _star(a: Arena, ci: CanvasItem, p: Vector2) -> void:
	var c := Color("ffe84d")
	ci.draw_rect(Rect2(p + Vector2(2, 0), Vector2(1, 5)), c)
	ci.draw_rect(Rect2(p + Vector2(0, 2), Vector2(5, 1)), c)
	ci.draw_rect(Rect2(p + Vector2(1, 1), Vector2(3, 3)), c)
	ci.draw_rect(Rect2(p + Vector2(2, 2), Vector2(1, 1)), Color.WHITE)


## Where the edge arrows' tips sit: the play window less ARROW_INSET.
const ARROW_INSET := 6.0
## The least distance between two wizards' arrow tips, px.
const ARROW_SPREAD := 18.0


static func arrow_view() -> Rect2:
	return ArenaDrawWorld.PLAY_WINDOW.grow(-ARROW_INSET)


## Who gets an edge arrow: every living wizard (human, spirit or apprentice) whose body is not wholly inside the play
## window. `people` are view dictionaries plus `slot`; `cam` the camera. Returns [{slot, tag, at}] in slot order, `at`
## the middle of her body on screen; the tag is P<n>, A<n> for an apprentice.
static func edge_arrows(people: Array, cam: Vector2) -> Array:
	var out: Array = []
	var sorted := people.duplicate()
	sorted.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x.slot) < int(y.slot))
	for p: Dictionary in sorted:
		var body := ArenaTrayArt.wizard_body_at(p.pos - cam)
		if not ArenaDrawWorld.in_the_run(p) or ArenaDrawWorld.PLAY_WINDOW.encloses(body):
			continue
		var tag := ("A%d" if p.get("ai", false) else "P%d") % (int(p.slot) + 1)
		out.append({"slot": int(p.slot), "tag": tag, "at": body.get_center()})
	return out


## Moves tips that sit closer than ARROW_SPREAD to an earlier one along their edge of `view`, so no two arrows overlap.
static func spread_tips(tips: Array[Vector2], view: Rect2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for t: Vector2 in tips:
		var along := 0 if (absf(t.x - view.position.x) < 0.5 or absf(t.x - view.end.x) < 0.5) else 1 # 0: the edge runs up and down
		var axis := 1 if along == 0 else 0
		var sign_dir := 1.0
		var tries := 0
		while tries < 12:
			var clash := false
			for o: Vector2 in out:
				if o.distance_to(t) < ARROW_SPREAD:
					clash = true
					break
			if not clash:
				break
			t[axis] += sign_dir * ARROW_SPREAD
			if t[axis] > view.end[axis] or t[axis] < view.position[axis]:
				sign_dir = -sign_dir
				t[axis] = clampf(t[axis], view.position[axis], view.end[axis]) + sign_dir * ARROW_SPREAD
			tries += 1
		out.append(t)
	return out


## One steady arrow in the seat's colour with her tag at the edge of the view for every wizard out of view; the one
## that just called for help blinks (ArenaDrawFallen.call_blink).
static func _draw_wizard_arrows(a: Arena, ci: CanvasItem, view: Rect2) -> void:
	var people: Array = []
	for slot: int in a.vp.keys():
		var p: Dictionary = a.vp[slot]
		people.append({"slot": slot, "pos": p.pos, "alive": p.alive, "down": p.get("down", false), "ai": p.get("ai", false)})
	var arrows := edge_arrows(people, a.cam)
	var center := view.get_center()
	var tips: Array[Vector2] = []
	for r: Dictionary in arrows:
		var d: Vector2 = (r.at as Vector2) - center
		var tx := (view.size.x / 2.0) / maxf(absf(d.x), 0.001)
		var ty := (view.size.y / 2.0) / maxf(absf(d.y), 0.001)
		tips.append(center + d * minf(tx, ty))
	tips = spread_tips(tips, view)
	for i in arrows.size():
		var slot: int = arrows[i].slot
		var dir: Vector2 = ((arrows[i].at as Vector2) - center).normalized()
		var side := Vector2(-dir.y, dir.x)
		var tip := tips[i]
		var col := G.player_color(slot)
		var pts := PackedVector2Array([tip, tip - dir * 9.0 + side * 5.0, tip - dir * 9.0 - side * 5.0])
		ci.draw_colored_polygon(pts, Color(col, ArenaDrawFallen.call_blink(a, slot)))
		ci.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), Color(Occult.INK, 0.9), 1.0)
		var label_at := (tip - dir * 17.0 - Vector2(PixelFont.text_width(arrows[i].tag) / 2.0, 3.0)).round()
		PixelFont.draw(ci, arrows[i].tag, label_at, 1, col, Occult.INK)
