class_name ArenaResultsView
extends RefCounted
## Arena: the game-over screen, result columns, moments and the pause screen.
## Static helpers: `a` is the Arena that owns the state.

## The class level-up lines (class_lines) under the columns: their colours, how many fit above the moments, and when
## they come in (game over seconds).
const CLASS_UP := Color("8bdcff")
const CLASS_SECOND := Color("ffd94d")
const CLASS_LINES_MAX := 4
const CLASS_LINES_AT := 1.4
## Their rows' step, px; the plate under a level that brings a second effect: how far its top sits over the first row
## (px, negative: above), the room it keeps round its words (px), the gap under it, and its skill icon's size.
const CLASS_LINE_STEP := 10
const PLATE_TOP := -3
const CLASS_PAD := 4
const PLATE_GAP := 2
const CLASS_ICON := 12
## The plate's shine (its top edge, the medallion's II) and the medallion's deep gold.
const PLATE_SHINE := Color("fff2b0")
const PLATE_DEEP := Color("7a5418")
## With deeds or a found card to show the ending line gives way: the totals line moves up and those lines sit under
## the pay line (Achievements.result_lines).
const DEED_FOOT_Y := 206
const DEED_FIRST_Y := 226
const DEED_STEP := 9
const DEED_PROMPT_Y := 256
## Under the pay lines of a lost run while the profile has no win yet: the climb is long and progress carries over.
## It takes one of the deed lines' places (Achievements.RESULT_LINES in all).
const CLIMB_HINT := "THE TOWER REMEMBERS. SPEND CRYSTALS IN THE SANCTUM."


## The damage page: its card top, row step and bar height, and the hint line the first page shows when it leads there.
const DMG_Y := 70
const DMG_TITLE_Y := 56
const DMG_ROW_Y := 18
const DMG_ROW_STEP := 17
const DMG_BAR_H := 3
const DMG_BAR_W := 66.0
const DMG_PAGE := 1


## Whether any wizard has damage to show, or the class rows wait for the damage page (class_rows_later): the first
## page's press then leads to the damage page.
static func has_damage_page(a: Arena) -> bool:
	if a.results == null:
		return false
	for slot: int in a.vp:
		if not a.results.damage_rows(int(slot)).is_empty():
			return true
	return class_rows_later(a)


## The first page's turn: to the second (the damage cards, NO DAMAGE when none, and the table's roads). True when it
## turned; the table leaves the results from the second page only (TableRules: the leader's road).
static func next_page(a: Arena) -> bool:
	if a.results_page == DMG_PAGE:
		return false
	a.results_page = DMG_PAGE
	Sfx.play("page_turn")
	return true


## The blinking line that leaves the results page (touch keeps its TAP words).
const RESULTS_DAMAGE_HINT: Array = [&"confirm", "DAMAGE"]
const RESULTS_CONTINUE_HINT: Array = [&"confirm", "CONTINUE"]

## The widest the results' title may stand, px.
const TITLE_MAX_W := 456

static func _draw_game_over(a: Arena, ci: CanvasItem) -> void:
	var fade := clampf(a.game_over_t / 1.0, 0.0, 1.0)
	var dark := Color("0b0716")
	ci.draw_rect(Rect2(Vector2.ZERO, G.SCREEN), Color(0.03, 0.0, 0.08, 0.82 * fade))
	if a.game_over_t < 0.6:
		return
	var title := "VICTORY!" if a.victory else "THE TOWER FALLS"
	if a.doom_fell and not a.victory:
		title = Lore.DOOM_LOSS # the run ended on THE LAST PAGE (DoomView)
	if ArenaOvertime.results_title(a) != "":
		title = ArenaOvertime.results_title(a) # THE TOWER HELD through Overtime
	var ts := 4 # the title's scale: a long one (THE LAST PAGE IS READ) steps down to fit the screen
	while ts > 1 and PixelFont.text_width(title, ts) > TITLE_MAX_W:
		ts -= 1
	var tw := PixelFont.text_width(title, ts)
	PixelFont.draw(ci, title, Vector2(240 - tw / 2.0, 10) + Vector2(2, 2), ts, dark)
	PixelFont.draw_gradient(ci, title, Vector2(240 - tw / 2.0, 10), ts, Color("ffd94d"), Color("8bff9e") if a.victory else Color("ff3b5c"), a.time * 3.0, 2.0)
	var sub := ("WON AT " if a.victory else "SURVIVED ") + ArenaFateView._clock(a.run_t) + "    TEAM SCORE %07d" % a.final_score
	if ArenaOvertime.results_sub(a) != "":
		sub = ArenaOvertime.results_sub(a) # the win's time and Overtime's
	PixelFont.draw_centered(ci, sub, 240, 44, 1, Color("8bff9e") if a.victory else Color("c9b8ff"), dark)
	if a.results_page == DMG_PAGE:
		_draw_damage_page(a, ci, dark)
		return
	_draw_result_columns(a, ci, dark, 58)
	_draw_keep(a, ci, dark)
	var foot := "BEST %07d    +%d CRYSTALS  (%d TO SPEND)" % [G.high_score, Save.profile.run_gain(a.crystals_earned), Save.profile.crystals]
	var deeds := _deed_lines(a)
	# Under the columns the KEEP boxes, the class level-up rows and the moments share the room (first_page).
	var lay := first_page(class_lines(Save.profile), keepsakes_won().size(), keep_shown(a), deeds.size())
	if int(lay.class_y) >= 0:
		_draw_class_lines(a, ci, dark, int(lay.class_y))
	_draw_moments(a, ci, dark, int(lay.moments_y), int(lay.moments))
	var drop := int(lay.drop)
	var y_foot := (FOOT_Y if deeds.is_empty() else DEED_FOOT_Y) + drop # new deeds take the ending's place
	if bool(lay.ending):
		PixelFont.draw_centered(ci, Lore.ending(a.victory, a.final_score), 240, ENDING_Y, 1, Color("e8dcc0"), dark)
	PixelFont.draw_centered(ci, foot, 240, y_foot, 1, Color("8bdcff"), dark)
	if not Save.profile.last_pay.is_empty(): # the run's step and what it paid
		PixelFont.draw_centered(ci, Seals.pay_line(Save.profile.last_pay) + ArenaOvertime.pay_words(a), 240, y_foot + 10, 1,
			Color("ffb347"), dark)
	DeedsBook.ring_results(a, Save.profile.last_pay.get("deeds", []))
	for i: int in range(deeds.size()): # what a deed opens in its own colour (DeedsBook.draw_result_line)
		DeedsBook.draw_result_line(ci, deeds[i], 240, DEED_FIRST_Y + drop + i * DEED_STEP,
			Color("c9b8ff") if deeds[i] == CLIMB_HINT else Color("ffd94d"), dark)
	var leads := has_damage_page(a)
	if a.turn_wait >= 0.0: # a turn waits for a seat still choosing her KEEP: what an unmarked box keeps, and the count
		var left := TableRules.TURN_WAITS % TableRules.wait_left(a.turn_wait, a.game_over_t)
		var wait_msg: Array = [&"confirm", ("DAMAGE" if leads else "CONTINUE") + " NOW   ", left]
		if G.touch_active:
			wait_msg = ["TAP: NOW   " + left]
		Glyphs.draw_hint_centered(ci, 240, int(lay.prompt_y), wait_msg, Glyphs.table_family(), Occult.GOLD, dark)
	elif a.game_over_t > 2.0 and int(a.time * 2.5) % 2 == 0:
		var msg: Array = RESULTS_DAMAGE_HINT if leads else RESULTS_CONTINUE_HINT
		if G.touch_active:
			msg = ["TAP FOR DAMAGE" if leads else "TAP TO CONTINUE"]
		Glyphs.draw_hint_centered(ci, 240, int(lay.prompt_y), msg, Glyphs.table_family(), Color.WHITE, dark)

## The class level-ups this run paid (Profile.last_hero_levels: the saved heroes this machine's seats played), one
## [text, colour, seat slot or -1, skill or -1] row each: "P1 NAME REACHES CLASS LEVEL N" (the P<n> when `seats`, hero
## index -> slot, knows her seat), and under the level that brings her skill's second effect (Classes.SECOND_LEVEL) its
## name and words (HeroSheet.second_words), a row that carries her skill. Empty for a run that paid none (a scripted
## run books no hero).
static func class_lines(profile: Profile, seats: Dictionary = {}) -> Array:
	var out: Array = []
	var idx: Array = profile.last_hero_levels.keys()
	idx.sort()
	for i: Variant in idx:
		var gained := int(profile.last_hero_levels[i])
		if gained <= 0 or int(i) < 0 or int(i) >= profile.heroes.size():
			continue
		var h: Hero = profile.heroes[int(i)]
		var slot := int(seats.get(int(i), -1))
		var who := "P%d %s" % [slot + 1, h.name] if slot >= 0 else h.name
		out.append(["%s REACHES CLASS LEVEL %d" % [who, h.level], CLASS_UP, slot, -1])
		if h.level - gained < Classes.SECOND_LEVEL and h.level >= Classes.SECOND_LEVEL:
			var sk := Classes.skill(h.cls)
			out.append(["%s: %s" % [Classes.second_name(sk), HeroSheet.second_words(sk)], CLASS_SECOND, slot, sk])
	return out


## Hero index -> seat slot for the saved heroes this machine's seats played (Net.hero_of), for class_lines' P<n>.
static func hero_seat_slots() -> Dictionary:
	var out := {}
	for r: Dictionary in Net.my_slots():
		var idx := Net.hero_of(int(r.device))
		if idx >= 0 and not out.has(idx):
			out[idx] = int(r.slot)
	return out


## The class level-up rows under the columns from `y0`, once the columns are up, each rising into place; returns the
## height they took, px. A level that brings a second effect is the run's reward and stands apart: its two rows sit on a
## dark plate with a gold rim, her skill's icon at its left, the name's P<n> in her seat's colour and the new words in a
## gold that runs.
static func _draw_class_lines(a: Arena, ci: CanvasItem, dark: Color, y0: int) -> int:
	var lines := class_lines(Save.profile, hero_seat_slots())
	var shown := mini(lines.size(), CLASS_LINES_MAX)
	var y := y0
	var i := 0
	while i < shown:
		var row: Array = lines[i]
		var pair := i + 1 < shown and int((lines[i + 1] as Array)[3]) >= 0
		var k := clampf((a.game_over_t - CLASS_LINES_AT - i * 0.2) / 0.3, 0.0, 1.0)
		var rise := roundi((1.0 - k) * 4.0)
		if not pair:
			if k > 0.0:
				_draw_class_row(ci, row, 240, y + rise, Color(dark, k), k)
			y += CLASS_LINE_STEP
			i += 1
			continue
		var second: Array = lines[i + 1]
		var tw := maxi(PixelFont.text_width(String(row[0])), PixelFont.text_width(String(second[0])))
		var wide := tw + CLASS_ICON + 4 + 2 * CLASS_PAD
		var box := Rect2(floorf(240 - wide / 2.0), y + PLATE_TOP, wide, CLASS_LINE_STEP + PixelFont.H - 2 * PLATE_TOP)
		if k > 0.0:
			_draw_class_plate(ci, Rect2(box.position + Vector2(0, rise), box.size), int(second[3]), k)
			var mid := roundi(box.position.x + CLASS_PAD + CLASS_ICON + 4 + tw / 2.0)
			_draw_class_row(ci, row, mid, y + rise, Color(dark, k), k)
			var k2 := clampf((a.game_over_t - CLASS_LINES_AT - (i + 1) * 0.2) / 0.3, 0.0, 1.0)
			if k2 > 0.0:
				var text := String(second[0])
				var at := Vector2(mid - PixelFont.text_width(text) / 2.0, y + CLASS_LINE_STEP + rise).floor()
				PixelFont.draw(ci, text, at, 1, Color(dark, k2), Color(dark, k2))
				PixelFont.draw_gradient(ci, text, at, 1, PLATE_SHINE, Occult.GOLD, a.time * 4.0, 0.0)
		y += int(box.size.y) + PLATE_GAP
		i += 2
	return y - y0


## One class row centred on `cx` from `y`: its words in their colour, the P<n> that starts a named seat's in her colour.
static func _draw_class_row(ci: CanvasItem, row: Array, cx: int, y: int, dark: Color, k: float) -> void:
	var text := String(row[0])
	var at := Vector2(cx - PixelFont.text_width(text) / 2.0, y).floor()
	PixelFont.draw(ci, text, at, 1, Color(row[1] as Color, k), dark)
	if int(row[2]) >= 0:
		PixelFont.draw(ci, "P%d" % (int(row[2]) + 1), at, 1, Color(G.player_color(int(row[2])), k), dark)


## The plate under a level that brings a second effect: dark, a gold rim with a brighter top, and at its left skill
## `sk`'s icon or, while the skill has no icon file, a gold medallion with a roman II (its second effect); `k` its fade.
static func _draw_class_plate(ci: CanvasItem, box: Rect2, sk: int, k: float) -> void:
	ci.draw_rect(box, Color(Occult.INK, 0.88 * k))
	ci.draw_rect(box.grow(-0.5), Color(Occult.GOLD, 0.9 * k), false, 1.0)
	ci.draw_rect(Rect2(box.position + Vector2(1, 1), Vector2(box.size.x - 2, 1)), Color(PLATE_SHINE, 0.5 * k))
	var at := Vector2(box.position.x + CLASS_PAD, roundf(box.get_center().y - CLASS_ICON / 2.0))
	var tex := Still.icon(Still.skill_icon(sk), CLASS_ICON)
	if tex != null:
		ci.draw_texture(tex, at, Color(1, 1, 1, k))
		return
	var c := at + Vector2(CLASS_ICON, CLASS_ICON) / 2.0
	ci.draw_circle(c, CLASS_ICON / 2.0, Color(PLATE_DEEP, k))
	ci.draw_arc(c, CLASS_ICON / 2.0 - 0.5, 0.0, TAU, 20, Color(Occult.GOLD, k), 1.0)
	var bright := Color(PLATE_SHINE, k)
	for x: float in [-2.0, 1.0]: # the two strokes of the II, with a bar over and under them
		ci.draw_rect(Rect2(floorf(c.x + x), floorf(c.y) - 3.0, 1.0, 7.0), bright)
	ci.draw_rect(Rect2(floorf(c.x) - 3.0, floorf(c.y) - 3.0, 6.0, 1.0), bright)
	ci.draw_rect(Rect2(floorf(c.x) - 3.0, floorf(c.y) + 3.0, 6.0, 1.0), bright)


## The lines under the pay line: the cards found and the new deeds (Achievements.result_lines) and, with `hint` (a
## lost run on a profile with no win yet), CLIMB_HINT last, within the same Achievements.RESULT_LINES lines (fewer
## cards and deeds shown, the rest counted in "+K MORE DEEDS", or "+K MORE" when a card is among them).
static func foot_lines(deed_names: Array, hint: bool, cards: Array = []) -> Array[String]:
	deed_names = Achievements.shown_order(deed_names) # a deed that opens something is named first
	var lines: Array[String] = Achievements.result_lines(deed_names, cards)
	if not hint:
		return lines
	if lines.size() >= Achievements.RESULT_LINES:
		var keep := Achievements.RESULT_LINES - 2
		var shown_cards: Array = cards.slice(0, keep)
		lines = Achievements.result_lines(deed_names.slice(0, keep - shown_cards.size()), shown_cards)
		var left: int = cards.size() + deed_names.size() - keep
		lines.append("+%d MORE DEEDS" % left if cards.size() <= keep else "+%d MORE" % left)
	lines.append(CLIMB_HINT)
	return lines


## The Cards indices found in the run, in order (the record's card moments): the results' "CARD FOUND" lines.
static func _cards_found(a: Arena) -> Array:
	var out: Array = []
	if a.results != null:
		for m: Array in a.results.moments:
			if int(m[1]) == Results.M_CARD:
				out.append(int(m[3]))
	return out


## The second page: under each wizard's card her sources by damage, most first, each as NAME and share with a bar
## in the wizard's colour, or, turned with her own `cards`, her reading (the first page's card); under them the class
## rows the first page had no room for; then the table's roads for the leader (TableRules: PLAY AGAIN, THE SANCTUM,
## QUIT TO TITLE), on a LAN guest's machine whose road it is, and the line of presses (_draw_roads).
static func _draw_damage_page(a: Arena, ci: CanvasItem, dark: Color) -> void:
	PixelFont.draw_centered(ci, "DAMAGE", 240, DMG_TITLE_Y, 1, Color("ff4df2"), dark)
	var slots := _keep_column_slots(a)
	var colw := 112.0
	var x0 := 240.0 - colw * slots.size() / 2.0
	var later := class_rows_later(a)
	var most := damage_rows_most(a, later)
	var titles := _award_titles(a)
	for i in slots.size():
		var slot: int = slots[i]
		var cx := x0 + colw * (i + 0.5)
		var show := clampf((a.game_over_t - 0.8 - i * 0.25) / 0.3, 0.0, 1.0)
		if a.turned.has(slot):
			_draw_result_card(a, ci, dark, slot, cx, DMG_Y, slots.size() > 1, titles, show)
			continue
		var col := G.player_color(slot)
		var card := Rect2(cx - colw / 2.0 + 4, DMG_Y - 4, colw - 8, damage_card_h(most))
		ci.draw_rect(card, Color(col.r * 0.25, col.g * 0.2, col.b * 0.3, 0.75 * show))
		ci.draw_rect(card, Color(Occult.GOLD, 0.7 * show), false, 1.0)
		ci.draw_rect(card.grow(-2), Color(col.r, col.g, col.b, 0.45 * show), false, 1.0)
		PixelFont.draw_centered(ci, "P%d" % (slot + 1), cx, DMG_Y + 2, 2, col, dark)
		var rows: Array = a.results.damage_rows(slot, most) if a.results != null else []
		if rows.is_empty():
			PixelFont.draw_centered(ci, "NO DAMAGE", cx, DMG_Y + DMG_ROW_Y + 8, 1, Color("8a7aa8"), dark)
			continue
		var cls: int = int(a.vp[slot].cls)
		var y := DMG_Y + DMG_ROW_Y + 8
		for r: Array in rows:
			var pct := "%d%%" % int(r[2])
			PixelFont.draw(ci, Results.source_name(int(r[0]), cls), Vector2(cx - 46, y), 1, Color("e8dcc0"), dark)
			PixelFont.draw(ci, pct, Vector2(cx + 46 - PixelFont.text_width(pct, 1), y + 8), 1, Color.WHITE, dark)
			var bar := Rect2(cx - 46, y + 10, DMG_BAR_W, DMG_BAR_H)
			ci.draw_rect(bar, Color(0, 0, 0, 0.5 * show))
			ci.draw_rect(Rect2(bar.position, Vector2(DMG_BAR_W * float(r[2]) / 100.0, DMG_BAR_H)), Color(col, show))
			y += DMG_ROW_STEP
	if later: # the class rows the first page had no room for, under the cards
		_draw_class_lines(a, ci, dark, damage_class_y(most))
	_draw_roads(a, ci, dark)


## The table's roads on the second page (TableRules, job U2). The leader's machine: three rows in the pause menu's idiom
## (the chosen one gold on its band with the cursor, the others dim), the cursor on PLAY AGAIN first; a LAN guest's: who
## chooses, in their place. Under them the line of presses, steady; for a moment after a seat that is not the leader
## asked for a road, the note that says who chooses.
static func _draw_roads(a: Arena, ci: CanvasItem, dark: Color) -> void:
	if not a.is_host:
		PixelFont.draw_centered(ci, TableRules.GUEST_CHOOSES % host_first_seat(), 240, ROAD_Y + ROAD_STEP, 1, Occult.DIM, dark)
	else:
		for i: int in range(TableRules.ROADS.size()):
			var sel := i == a.road
			var label: String = TableRules.ROADS[i]
			var y := ROAD_Y + i * ROAD_STEP
			if sel:
				var w := PixelFont.text_width(label)
				Occult.highlight(ci, Rect2(240 - w / 2.0 - ROAD_PAD, y - 2, w + 2 * ROAD_PAD, ROAD_BAND_H), a.time)
				Occult.cursor(ci, Vector2(240 - w / 2.0 - ROAD_CURSOR, y + 3), a.time)
			PixelFont.draw_centered(ci, label, 240, y, 1, Occult.GOLD if sel else Occult.DIM, Occult.INK)
	if a.is_host and a.time - a.road_note_t < a.PAUSE_NOTE_SECS:
		PixelFont.draw_centered(ci, TableRules.NOT_LEADER_NOTE % (a._first_seat() + 1), 240, DEED_PROMPT_Y, 1,
			Color("ff8a8a"), dark)
		return
	var msg: Array = ROAD_HINT if a.is_host else GUEST_HINT
	if G.touch_active:
		msg = [ROADS_TOUCH if a.is_host else GUEST_TOUCH]
	Glyphs.draw_hint_centered(ci, 240, DEED_PROMPT_Y, msg, Glyphs.table_family(), Color(1, 1, 1, 0.6), dark)


## The line of presses under the roads (the leader's machine) and under a guest's line, and their touch words.
const ROAD_HINT: Array = [&"up_down", "MOVE   ", &"confirm", "CHOOSE   ", &"back", "BACK   ", &"cards", "TURN YOUR CARD"]
const GUEST_HINT: Array = [&"back", "LEAVE THE TABLE   ", &"cards", "TURN YOUR CARD"]
const ROADS_TOUCH := "TAP A ROAD    TAP THE TITLE TO GO BACK"
const GUEST_TOUCH := "TAP HERE TO LEAVE THE TABLE"
## The roads' rows: the first's words' top, the step, the chosen band's height and its room each side of the words, the
## cursor's centre left of them; and how far over the first band the page's other rows must end.
const ROAD_Y := 222
const ROAD_STEP := 10
const ROAD_BAND_H := 11
const ROAD_PAD := 16
const ROAD_CURSOR := 9
const ROAD_CLEAR := 3
## A card turned to her reading on the second page is the first page's card: this tall.
const READING_H := 88


## The P<n> of the host's first seat (the table's leader), for a guest's line: the lowest human seat of the host's machine.
static func host_first_seat() -> int:
	var best := -1
	for r: Dictionary in Net.roster:
		if int(r.get("peer", 0)) == 1 and not bool(r.get("ai", false)) and (best < 0 or int(r.slot) < best):
			best = int(r.slot)
	return maxi(best, 0) + 1


## A damage card's height for `most` rows.
static func damage_card_h(most: int) -> int:
	return DMG_ROW_Y + 12 + DMG_ROW_STEP * most


## The first class row's y on the second page: a plate's top DMG_CLASS_GAP px under the cards of `most` rows, or under a
## card turned to her reading when that is taller, so turning a card never covers them.
static func damage_class_y(most: int) -> int:
	return DMG_Y - 4 + maxi(damage_card_h(most), READING_H) + DMG_CLASS_GAP - PLATE_TOP


## The most damage rows a card shows on the second page: the tallest column's (Results.DAMAGE_ROWS at most), unless the
## class rows the first page had no room for (`rows`, class_lines) would then reach the roads; then as many as leave
## them room (the smallest shares go first).
static func damage_rows_shown(most: int, rows: Array) -> int:
	if rows.is_empty():
		return most
	var bottom := class_lines_size(rows).y
	var m := most
	while m > 1 and damage_class_y(m) + bottom > ROAD_Y - 2 - ROAD_CLEAR:
		m -= 1
	return m


## The rows the cards of this game over show on the second page (damage_rows_shown; 1 at least).
static func damage_rows_most(a: Arena, later: bool) -> int:
	var most := 1 # the tallest column sets every card's height
	for slot: int in _keep_column_slots(a):
		most = maxi(most, a.results.damage_rows(slot).size() if a.results != null else 0)
	return damage_rows_shown(most, class_lines(Save.profile) if later else [])


## Seat `slot`'s card on the second page (its damage card, or her reading when turned: the taller of the two), for a tap.
static func damage_card_rect(a: Arena, slot: int) -> Rect2:
	var cx := column_center(a, slot)
	if cx < 0.0:
		return Rect2()
	var h := maxi(damage_card_h(damage_rows_most(a, class_rows_later(a))), READING_H)
	return Rect2(cx - KEEP_COLW / 2.0 + 4, DMG_Y - 4, KEEP_COLW - 8, h)


## A road's row for a tap: the chosen band's height, as wide as the widest road's band.
static func road_rect(i: int) -> Rect2:
	var w := 0
	for label: String in TableRules.ROADS:
		w = maxi(w, PixelFont.text_width(label))
	return Rect2(240 - w / 2.0 - ROAD_PAD, ROAD_Y + i * ROAD_STEP - 2, w + 2 * ROAD_PAD, ROAD_STEP)


## What a tap or a click on the second page does: [TableRules action, road]. The mouse seat's own card turns; on the
## leader's machine a road's row takes it and the title above the cards takes the page back; on a guest's, the line of
## presses at the foot leaves the table.
static func roads_tap(a: Arena, at: Vector2) -> Array:
	var slot := a._seat_of_device(G.DEV_KBM)
	if slot >= 0 and damage_card_rect(a, slot).has_point(at):
		return [TableRules.TURN_CARD, -1]
	if not a.is_host:
		return [TableRules.LEAVE_TABLE if at.y >= DEED_PROMPT_Y - 4 else TableRules.NONE, -1]
	for i: int in range(TableRules.ROADS.size()):
		if road_rect(i).has_point(at):
			return [TableRules.CHOOSE, i]
	if at.y < DMG_Y - 4:
		return [TableRules.PAGE_BACK, -1]
	return [TableRules.NONE, -1]


## A press of the screen on the results: a touch, or the left mouse button.
static func is_results_tap(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		return event.pressed
	return event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT


## The device whose `cards` key or button this is (E the keyboard's, I the second keyboard's while it sits, a pad's left
## bumper), or PlayerInput.NO_DEVICE: on the second page it turns that seat's own card.
static func cards_device(event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in PlayerInput.binding_list(&"cards", "kb2") and G.local_devices.has(G.DEV_KB2):
			return G.DEV_KB2
		if event.physical_keycode in PlayerInput.binding_list(&"cards", "keys"):
			return G.DEV_KBM
	if event is InputEventJoypadButton and event.pressed and event.button_index in PlayerInput.binding_list(&"cards", "pad"):
		return event.device
	return PlayerInput.NO_DEVICE


## The tarot card each award is read as on the results screen (TarotArt emblem keys); no award draws The Star.
const AWARD_ARCANA := {"MVP": "power", "SLAYER": "death", "HIGH ROLLER": "magnet", "LUCKY": "sun",
	"GOLD DIGGER": "quick", "UNTOUCHABLE": "life", "TEAM PLAYER": "regen"}


## One column per wizard: name, award, then score, level, kills, damage and gold, revealed one by one. A party's
## columns add FELL/RAISED (times fallen / rituals helped finish), at 9 px a row so the card still holds them.
static func _draw_result_columns(a: Arena, ci: CanvasItem, dark: Color, y0: int) -> void:
	var slots := _keep_column_slots(a)
	if slots.is_empty():
		return
	var titles := _award_titles(a)
	var colw := 112.0
	var x0 := 240.0 - colw * slots.size() / 2.0
	for i in slots.size():
		var show := clampf((a.game_over_t - 0.8 - i * 0.25) / 0.3, 0.0, 1.0)
		if show > 0.0:
			_draw_result_card(a, ci, dark, slots[i], x0 + colw * (i + 0.5), y0, slots.size() > 1, titles, show)


## Slot -> the award its wizard earned this run (Results.awards), for the cards' corners.
static func _award_titles(a: Arena) -> Dictionary:
	var titles := {}
	if a.results != null:
		for aw: Array in a.results.awards():
			titles[int(aw[0])] = aw[1]
	return titles


## One wizard's reading card centred on `cx`, its words from `y0` (its top 4 px over them): the first page's column,
## and on the second page the card a seat turns with her `cards`. `party`: the table has two seats or more.
static func _draw_result_card(a: Arena, ci: CanvasItem, dark: Color, slot: int, cx: float, y0: int, party: bool,
		titles: Dictionary, show: float) -> void:
	var colw := 112.0
	var rows := [["SCORE", "score"], ["LEVEL", "level"], ["KILLS", "kills"], ["DAMAGE", "damage"], ["GOLD", "gold"]]
	if party:
		rows.append(["FELL/RAISED", "fallen"])
	var col := G.player_color(slot)
	# Each wizard's reading: a card face with their award's arcana in the corner.
	var card := Rect2(cx - colw / 2.0 + 4, y0 - 4, colw - 8, READING_H)
	ci.draw_rect(card, Color(col.r * 0.25, col.g * 0.2, col.b * 0.3, 0.75 * show))
	ci.draw_rect(card, Color(Occult.GOLD, 0.7 * show), false, 1.0)
	ci.draw_rect(card.grow(-2), Color(col.r, col.g, col.b, 0.45 * show), false, 1.0)
	var award: String = titles.get(slot, "")
	var arcana: String = AWARD_ARCANA.get(award, "w_star")
	var em := Rect2(card.position + Vector2(5, 4), Vector2(24, 24))
	ci.draw_rect(em.grow(1), Color(dark, show))
	ci.draw_texture_rect(TarotArt.emblem(arcana), em, false, Color(1, 1, 1, show))
	PixelFont.draw_centered(ci, "P%d" % (slot + 1), cx + 14, y0 + 2, 2, col, dark)
	if award != "":
		PixelFont.draw_centered(ci, award, cx + 14, y0 + 18, 1, Color("ffd94d"), dark)
	var y := y0 + (28 if party else 30)
	for r: Array in rows:
		var v: float = float(a.vp[slot].score) if r[1] == "score" else (a.results.stat(slot, r[1]) if a.results != null else 0.0)
		PixelFont.draw(ci, r[0], Vector2(cx - 46, y), 1, Color("8a7aa8"), dark)
		var txt := "%d" % int(v)
		if r[1] == "fallen":
			txt = "%d/%d" % [a.results.downs(slot), a.results.revives(slot)] if a.results != null else "0/0"
		PixelFont.draw(ci, txt, Vector2(cx + 46 - PixelFont.text_width(txt, 1), y), 1, Color.WHITE, dark)
		y += 9 if party else 10


## The team's best moments (at most `n` rows, never more than moment_rows), with the run time each happened at; a
## keepsake the run won leads them, on its own line (CL § 46). Under KEEP boxes one line only (_draw_keep_line): the
## keepsake, else the best moment while `n` leaves it a row (the class rows take its place: first_page).
static func _draw_moments(a: Arena, ci: CanvasItem, dark: Color, y0: int, n: int = Results.SHOWN_MOMENTS) -> void:
	if a.results == null or a.game_over_t < 1.8:
		return
	if keep_shown(a):
		_draw_keep_line(a, ci, dark, n > 0)
		return
	var won := keepsakes_won()
	var top: Array = a.results.top_moments(maxi(0, mini(n, moment_rows(a)) - KEEPSAKE_ROWS * won.size()))
	if top.is_empty() and won.is_empty():
		return
	PixelFont.draw_centered(ci, "BEST MOMENTS", 240, y0, 1, Color("ff4df2"), dark)
	var y := y0 + MOMENTS_HEAD
	for g: Array in won:
		_draw_keepsake_line(a, ci, dark, g, y)
		y += KEEPSAKE_LINE_H
	for i in top.size():
		if a.game_over_t < 2.0 + i * 0.3:
			break
		var m: Array = top[i]
		var line := ArenaFateView._clock(float(m[0])) + "  " + Results.moment_text(m)
		PixelFont.draw_centered(ci, line, 240, y, 1, G.player_fx(int(m[2])), dark)
		y += 10


## KEEP (docs/content_list.md § 46): under the column of each of this machine's seats that booked a kept piece
## (Profile.last_keep, from Save.finish_run) a box shows the piece in her pocket now: its picture and tier word in the
## tier's colour, what it gives (Loot.armor_words), its name between two arrows in her seat's colour, WORN NEXT RUN on
## its top edge. Her own sideways press steps it (her list, then NOTHING, then round), her confirm marks it KEPT (a tick,
## a doubled border, a sound) and her back takes the mark off; a click or a tap steps it on the box's outer thirds and
## marks it in the middle. Each step is saved at once, so nobody waits on anyone: the page's press turns the page as
## before (her confirm does once her own box is KEPT), and the damage page ends the choice. With a box the moments give
## way to one line under it (KEEP_LINE_Y): the keepsake the run won, else its best moment.
const KEEP_Y := 146
const KEEP_H := 40
const KEEP_W := 104
const KEEP_NOTHING := "NOTHING"
const KEEP_LEGEND := "WORN NEXT RUN"
## NOTHING's words in place of a tier and a stat: the pocket stays free for the counter's provisions (§ 45).
const KEEP_FREE := "EMPTY POCKET"
const KEEP_FREE_WHY := "FOR THE SHOP"
const KEEP_LINE_Y := 192
## Inside a box, px from its top-left: the tier word's line, the stat's, the name's, the press line's, the picture.
const KEEP_TIER_DY := 5
const KEEP_STAT_DY := 13
const KEEP_NAME_DY := 22
const KEEP_PRESS_DY := 31
const KEEP_ICON_AT := Vector2(4, 7)
## The piece's slot frame round its picture, px out from it.
const KEEP_SLOT_PAD := 1
## The boxes come in after the columns, one seat a KEEP_STAGGER after another, and take presses from KEEP_FROM s on;
## a step flashes the box for KEEP_POP s, the KEPT mark lands over KEEP_STAMP s.
const KEEP_FROM := 1.2
const KEEP_STAGGER := 0.25
const KEEP_POP := 0.25
const KEEP_STAMP := 0.45
const KEEP_COLW := 112.0
const KEEP_DIM := Color("8a7aa8")
const KEEP_INK := Color("fff6e0")
const KEEP_GREEN := Color("8bff9e")
const KEEP_FILL := Color(0.04, 0.0, 0.1, 0.9)
const KEEP_KEPT_TINT := 0.12
## The press line: her confirm marks the box; once KEPT, a tick, KEPT and her back to take the mark off.
const KEEP_PRESS: Array = [&"confirm", "KEEP"]
const KEEP_UNDO: Array = ["KEPT  ", &"back", "UNDO"]
const KEEP_TAP := "TAP: KEEP"
const KEEP_TAP_UNDO := "KEPT  TAP: UNDO"
## The tick before KEPT, one string a row ("#" lit), and the room after it.
const KEEP_TICK: Array[String] = ["......#", ".....##", "#...##.", "##.##..", ".###...", "..#...."]
const KEEP_TICK_GAP := 2
## The arrows either side of the name: a 3 px wide head against the box's edge, in her seat's colour.
const KEEP_ARROW_W := 3
## The keepsake's line (CL § 46): KEEPSAKE! round the prism, the piece's name, then YOURS FOR GOOD, on a dark band
## KEEPSAKE_PAD px wider than its words each side, from 3 px over them to 3 px under its picture, framed by a rainbow
## that runs round it (KEEPSAKE_DASH px a colour); its twinkles at the band's corners. In the moments it takes the room
## of KEEPSAKE_ROWS moments.
const KEEPSAKE_HEAD := "KEEPSAKE!"
const KEEPSAKE_TAIL := "YOURS FOR GOOD"
const KEEPSAKE_PAD := 6.0
const KEEPSAKE_BAND_UP := 3
const KEEPSAKE_BAND_H := 13.0
const KEEPSAKE_DASH := 3.0
const KEEPSAKE_ROWS := 2
const KEEPSAKE_LINE_H := 15

## The first page's room under the columns (first_page): the class rows' first y with no KEEP box (their place since
## class level 5) and under the boxes (a plate's top 1 px under them), the moments' y with no box and their header's
## height; the ending's, the foot's and the prompt's rows with no deeds, the foot lines' step (BEST, the pay line, and
## the prompt under the last of them), and the lowest row the prompt may take when the foot lines move down for the rows
## above them (its 7 rows end 1 px over the screen's edge). On the damage page the class rows a plate's top
## DMG_CLASS_GAP px under the cards.
const CLASS_Y := 147
const CLASS_KEEP_Y := KEEP_Y + KEEP_H + 1 - PLATE_TOP
const MOMENTS_Y := 150
const MOMENTS_HEAD := 14
const ENDING_Y := 208
const FOOT_Y := 224
const PROMPT_Y := 244
const FOOT_STEP := 10
const FOOT_LOW := 262
const DMG_CLASS_GAP := 4


## The size of the class rows `rows` (class_lines) as _draw_class_lines lays them out, CLASS_LINES_MAX at most:
## x the room they take (to the next line's place), y their last lit row under the first row's y (a plate's foot).
static func class_lines_size(rows: Array) -> Vector2i:
	var shown := mini(rows.size(), CLASS_LINES_MAX)
	var plate := CLASS_LINE_STEP + PixelFont.H - 2 * PLATE_TOP
	var h := 0
	var bottom := 0
	var i := 0
	while i < shown:
		if i + 1 < shown and int((rows[i + 1] as Array)[3]) >= 0:
			bottom = h + PLATE_TOP + plate - 1
			h += plate + PLATE_GAP
			i += 2
		else:
			bottom = h + PixelFont.H - 1
			h += CLASS_LINE_STEP
			i += 1
	return Vector2i(h, bottom)


## Where the first page's lines under the columns go (CL § 46 KEEP, § 47 class level 5), for the class rows `rows`
## (class_lines), `won` keepsakes the run won, `boxes` (KEEP boxes show) and `deeds` lines under the pay line:
## {"class_y": the first class row's y, -1 when they show on the damage page instead (class_rows_later); "moments_y"
## and "moments": the moments' y and rows (_draw_moments); "drop": px the foot lines move down; "prompt_y": the
## prompt's row; "ending": whether the ending line shows}. With no box the class rows keep their place (CLASS_Y) and
## the moments follow them in the rows left; under the boxes they take the one line's place, after the keepsake's
## band. The ending gives way to them as it does to deeds, and the foot lines move down (prompt_after) while the prompt
## stays over FOOT_LOW; rows that still do not fit leave the page as it is without them and show under the damage
## page's cards.
static func first_page(rows: Array, won: int, boxes: bool, deeds: int) -> Dictionary:
	var out := {"class_y": -1, "moments_y": KEEP_LINE_Y if boxes else MOMENTS_Y,
		"moments": 1 if boxes else Results.SHOWN_MOMENTS, "drop": 0, "ending": deeds == 0, "prompt_y": prompt_after(deeds, 0)}
	if rows.is_empty():
		return out
	var size := class_lines_size(rows)
	var lay := {"class_y": CLASS_Y, "moments_y": MOMENTS_Y + size.x,
		"moments": maxi(0, Results.SHOWN_MOMENTS - ceili(size.x / float(CLASS_LINE_STEP)))}
	var bottom := CLASS_Y + size.y
	if boxes:
		var band_foot := KEEP_LINE_Y - KEEPSAKE_BAND_UP + int(KEEPSAKE_BAND_H) - 1 # the keepsake's band, at the one line
		lay = {"class_y": CLASS_KEEP_Y if won == 0 else band_foot + 2 - PLATE_TOP, "moments_y": KEEP_LINE_Y, "moments": 0}
		bottom = int(lay.class_y) + size.y
	elif won > 0: # the moments' header and the keepsake's band still come under the rows
		var left := maxi(0, int(lay.moments) - KEEPSAKE_ROWS * won)
		bottom = maxi(bottom, int(lay.moments_y) + MOMENTS_HEAD + KEEPSAKE_LINE_H * won + CLASS_LINE_STEP * left - 4)
	var drop := maxi(0, bottom + 2 - (DEED_FOOT_Y if deeds > 0 else FOOT_Y))
	if prompt_after(deeds, drop) > FOOT_LOW:
		return out
	lay["drop"] = drop
	lay["prompt_y"] = prompt_after(deeds, drop)
	lay["ending"] = deeds == 0 and bottom + 2 <= ENDING_Y
	return lay


## The prompt's row under `deeds` deed lines when the foot lines move down `drop` px: with deeds it keeps its row
## (DEED_PROMPT_Y) until the last of them comes within a FOOT_STEP of it, then follows them; with none it stays a
## FOOT_STEP under the pay line.
static func prompt_after(deeds: int, drop: int) -> int:
	if deeds == 0:
		return PROMPT_Y + drop
	return maxi(DEED_PROMPT_Y, DEED_FIRST_Y + DEED_STEP * (deeds - 1) + drop + FOOT_STEP)


## The lines under the pay line (foot_lines) for this game over.
static func _deed_lines(a: Arena) -> Array[String]:
	return foot_lines(Save.profile.last_pay.get("deeds", []), not a.victory and Save.profile.wins == 0, _cards_found(a))


## Whether the class rows show on the damage page: the first page had no room for them (first_page).
static func class_rows_later(a: Arena) -> bool:
	var rows := class_lines(Save.profile)
	if rows.is_empty() or a.results == null:
		return false
	return int(first_page(rows, keepsakes_won().size(), _keep_booked(a), _deed_lines(a).size()).class_y) < 0


## The seats with a results column, in slot order (the columns' order).
static func _keep_column_slots(a: Arena) -> Array[int]:
	var out: Array[int] = []
	for slot in 4:
		if a.vp.has(slot):
			out.append(slot)
	return out


## The x of the middle of seat `slot`'s results column (the first page's and the damage page's), -1 without one.
static func column_center(a: Arena, slot: int) -> float:
	var slots := _keep_column_slots(a)
	var i := slots.find(slot)
	if i < 0:
		return -1.0
	return 240.0 - KEEP_COLW * slots.size() / 2.0 + KEEP_COLW * (i + 0.5)


## Whether KEEP boxes show: the first page of a game over with a column for a seat that booked a kept piece.
static func keep_shown(a: Arena) -> bool:
	return a.results_page != DMG_PAGE and _keep_booked(a)


## Whether a game over has a column for a seat that booked a kept piece (its first page shows KEEP boxes).
static func _keep_booked(a: Arena) -> bool:
	if not a.game_over:
		return false
	for slot: Variant in Save.profile.last_keep:
		if a.vp.has(int(slot)):
			return true
	return false


## Seat `slot`'s KEEP box on the screen, or an empty Rect2 when she has none (or no box shows).
static func keep_rect(a: Arena, slot: int) -> Rect2:
	if not keep_shown(a) or not Save.profile.last_keep.has(slot) or not a.vp.has(slot):
		return Rect2()
	return Rect2(floorf(column_center(a, slot) - KEEP_W / 2.0), KEEP_Y, KEEP_W, KEEP_H)


## Whether seat `slot`'s box is marked KEPT.
static func keep_kept(a: Arena, slot: int) -> bool:
	return (a.get_meta("keep_kept", {}) as Dictionary).has(slot)


## How many of this machine's seats still choose: a KEEP box shows and is not marked KEPT (a first-page turn waits
## for them: TableRules.must_wait).
static func keep_choosing(a: Arena) -> int:
	var n := 0
	for slot: Variant in Save.profile.last_keep:
		if keep_rect(a, int(slot)).has_area() and not keep_kept(a, int(slot)):
			n += 1
	return n


## The press line's parts for a box, KEPT or not, in `family`'s pictures (a touch screen's words name the tap).
static func keep_press(kept: bool, family: int) -> Array:
	if family == Glyphs.TOUCH:
		return [KEEP_TAP_UNDO] if kept else [KEEP_TAP]
	return KEEP_UNDO if kept else KEEP_PRESS


## The press line's width: a KEPT line's tick and its gap first.
static func keep_press_width(kept: bool, family: int) -> int:
	return Glyphs.hint_width(keep_press(kept, family), family) + (KEEP_TICK[0].length() + KEEP_TICK_GAP if kept else 0)


## A press on the results screen that is a seat's KEEP: her sideways press steps her box, her confirm marks it KEPT
## (once KEPT her confirm is the page's again), her back takes the mark off; a click or a tap on the mouse seat's box
## steps it on the outer thirds and marks it (or takes the mark off) in the middle. True when it was hers (consumed,
## never the page's).
static func keep_input(a: Arena, event: InputEvent) -> bool:
	if not keep_shown(a) or a.game_over_t < KEEP_FROM:
		return false
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		if not event.pressed or (event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT):
			return false
		var mouse_seat := a._seat_of_device(G.DEV_KBM)
		var r := keep_rect(a, mouse_seat) if mouse_seat >= 0 else Rect2()
		if not r.has_point(event.position):
			return false
		var third := r.size.x / 3.0
		var x: float = event.position.x - r.position.x
		if x < third:
			return keep_step(a, mouse_seat, -1)
		if x >= r.size.x - third:
			return keep_step(a, mouse_seat, 1)
		return keep_mark(a, mouse_seat, not keep_kept(a, mouse_seat))
	var side: Array = PlayerInput.menu_side(event)
	if int(side[1]) != 0:
		var slot := a._seat_of_device(int(side[0]))
		if slot < 0 or not keep_rect(a, slot).has_area():
			return false
		return keep_step(a, slot, int(side[1]))
	var dev := PlayerInput.confirm_device(event)
	if dev != PlayerInput.NO_DEVICE:
		var by := a._seat_of_device(dev)
		if by < 0 or not keep_rect(a, by).has_area() or keep_kept(a, by):
			return false
		return keep_mark(a, by, true)
	if PlayerInput.back_pressed(event):
		var back_seat := a._seat_of_device(PlayerInput.key_device(event))
		if back_seat < 0 or not keep_kept(a, back_seat):
			return false
		return keep_mark(a, back_seat, false)
	return false


## Steps seat `slot`'s kept piece `dir` places round her list and NOTHING (Profile.keep_pick) and saves; a KEPT mark
## comes off (she is choosing again). True when the seat has a KEEP entry (the press is hers even when the pocket
## refuses).
static func keep_step(a: Arena, slot: int, dir: int) -> bool:
	var e: Dictionary = Save.profile.last_keep.get(slot, {})
	if e.is_empty():
		return false
	var size: int = (e["list"] as Array).size()
	var at: int = int(e["pick"]) if int(e["pick"]) >= 0 else size
	at = posmod(at + dir, size + 1)
	if Save.profile.keep_pick(slot, at if at < size else -1):
		Save.write()
		Sfx.play("menu_move")
		if Net.mode == Net.Mode.CLIENT: # her host keeps her hero for the table's next run (PLAY AGAIN)
			Net.refresh_seat_heroes()
	else:
		Sfx.play("rune_bad", -8.0)
	_keep_note(a, "keep_steps", slot, a.time)
	_keep_note(a, "keep_dir", slot, dir)
	var kept: Dictionary = a.get_meta("keep_kept", {})
	kept.erase(slot)
	a.set_meta("keep_kept", kept)
	return true


## Marks seat `slot`'s box KEPT (`on`) or takes the mark off. Her pick is in her pocket either way (each step saves
## it): the mark says she has chosen. True when the seat has a KEEP entry.
static func keep_mark(a: Arena, slot: int, on: bool) -> bool:
	if not Save.profile.last_keep.has(slot):
		return false
	var kept: Dictionary = a.get_meta("keep_kept", {})
	if on:
		kept[slot] = a.time
		Sfx.play("rune_good", -4.0)
		Sfx.play("coin", -10.0, 1.3)
	else:
		kept.erase(slot)
		Sfx.play("menu_move", -4.0, 0.8)
	a.set_meta("keep_kept", kept)
	return true


static func _keep_note(a: Arena, meta: String, slot: int, v: Variant) -> void:
	var d: Dictionary = a.get_meta(meta, {})
	d[slot] = v
	a.set_meta(meta, d)


## Where the moments start and how many rows they show: one line under the boxes when boxes show.
static func moments_y(a: Arena) -> int:
	return KEEP_LINE_Y if keep_shown(a) else MOMENTS_Y


static func moment_rows(a: Arena) -> int:
	return 1 if keep_shown(a) else Results.SHOWN_MOMENTS


## The keepsakes the run won (Profile.last_keepsakes and their finders): [[Loot index, slot], ...].
static func keepsakes_won() -> Array:
	var out: Array = []
	var ks: Array = Save.profile.last_keepsakes
	var by: Array = Save.profile.last_keepsake_seats
	for i: int in range(ks.size()):
		out.append([int(ks[i]), int(by[i]) if i < by.size() else -1])
	return out


## The KEEP boxes, each under her column as it comes in.
static func _draw_keep(a: Arena, ci: CanvasItem, dark: Color) -> void:
	if not keep_shown(a):
		return
	var slots := _keep_column_slots(a)
	for i in slots.size():
		var slot: int = slots[i]
		var r := keep_rect(a, slot)
		var show := clampf((a.game_over_t - KEEP_FROM - i * KEEP_STAGGER) / 0.3, 0.0, 1.0)
		if r.has_area() and show > 0.0:
			_draw_keep_box(a, ci, dark, slot, r, show)


## One seat's box (KEEP above): the chest reel's look, the piece's picture, tier word, stat and name, the arrows, the
## press line; NOTHING dim, with the empty pocket's words; a step flashes it, KEPT doubles its border.
static func _draw_keep_box(a: Arena, ci: CanvasItem, dark: Color, slot: int, r: Rect2, show: float) -> void:
	var e: Dictionary = Save.profile.last_keep[slot]
	var list: Array = e["list"]
	var pick := int(e["pick"])
	var item := int(list[pick][0]) if pick >= 0 else -1
	var tier := clampi(int(list[pick][1]), Loot.COMMON, Loot.LEGENDARY) if pick >= 0 else -1
	var col: Color = a.RARITY_COLORS[tier] if tier >= 0 else KEEP_DIM
	var kept_at := float((a.get_meta("keep_kept", {}) as Dictionary).get(slot, -1.0))
	var kept := kept_at >= 0.0
	var pop := clampf(1.0 - (a.time - float((a.get_meta("keep_steps", {}) as Dictionary).get(slot, -9.0))) / KEEP_POP, 0.0, 1.0)
	var stamp := clampf(1.0 - (a.time - kept_at) / KEEP_STAMP, 0.0, 1.0) if kept else 0.0
	ci.draw_rect(r, Color(KEEP_FILL, KEEP_FILL.a * show))
	if kept: # chosen: the box takes a little of its tier's light and a second, lighter border
		ci.draw_rect(r.grow(-1), Color(col, KEEP_KEPT_TINT * show))
	ci.draw_rect(r, Color(col, show), false, 1.0)
	if kept:
		ci.draw_rect(r.grow(-1), Color(col.lerp(Color.WHITE, 0.45), show), false, 1.0)
	var flash := maxf(pop, stamp)
	if flash > 0.0:
		ci.draw_rect(r.grow(-1), Color(col.lerp(Color.WHITE, 0.6), 0.25 * flash * show))
		ci.draw_rect(r.grow(roundf(3.0 * (1.0 - stamp)) if stamp > 0.0 else 0.0), Color(Color.WHITE, 0.7 * flash * show), false, 1.0)
	var cx := r.get_center().x
	var lw := PixelFont.text_width(KEEP_LEGEND)
	ci.draw_rect(Rect2(floorf(cx - lw / 2.0) - 2, r.position.y - 3, lw + 4, 7), Color(KEEP_FILL, show))
	PixelFont.draw_centered(ci, KEEP_LEGEND, cx, r.position.y - 3, 1, Color(col.lerp(KEEP_DIM, 0.5), show), dark)
	var icon_at := r.position + RelicArt.keep_at(item, KEEP_ICON_AT) # a relic's taller icon sits higher (CL § 55)
	var icon_px := RelicArt.icon_px(item)
	var text_l := KEEP_ICON_AT.x + icon_px + KEEP_SLOT_PAD # the tier and stat lines' room, right of the slot
	var tx := r.position.x + text_l + (r.size.x - 1.0 - text_l) / 2.0
	var slot_r := Rect2(icon_at - Vector2.ONE * KEEP_SLOT_PAD, Vector2.ONE * (icon_px + 2 * KEEP_SLOT_PAD)) # the piece's slot
	ci.draw_rect(slot_r, Color(dark, show))
	ci.draw_rect(slot_r, Color(col, 0.55 * show), false, 1.0)
	if item >= 0:
		SatchelArt.draw_piece(ci, item, icon_at, col, show)
		PixelFont.draw_centered(ci, String(Loot.RARITY_NAMES[tier]), tx, r.position.y + KEEP_TIER_DY, 1, Color(col, show), dark)
		PixelFont.draw_centered(ci, Loot.armor_words(item, tier), tx, r.position.y + KEEP_STAT_DY, 1, Color(KEEP_INK, show), dark)
	else:
		_draw_empty_pocket(ci, icon_at, show)
		PixelFont.draw_centered(ci, KEEP_FREE, tx, r.position.y + KEEP_TIER_DY, 1, Color(KEEP_DIM, show), dark)
		PixelFont.draw_centered(ci, KEEP_FREE_WHY, tx, r.position.y + KEEP_STAT_DY, 1, Color(KEEP_DIM, show), dark)
	var name := Loot.item_name(item) if item >= 0 else KEEP_NOTHING
	var ink := (KEEP_INK if item >= 0 else KEEP_DIM).lerp(Color.WHITE, 0.5 * pop)
	PixelFont.draw_centered(ci, name, cx, r.position.y + KEEP_NAME_DY, 1, Color(ink, show), dark)
	_draw_keep_arrows(a, ci, dark, slot, r, r.position.y + KEEP_NAME_DY + 3, show * (0.6 if kept else 1.0))
	var fam := Glyphs.seat_family(slot)
	var py := r.position.y + KEEP_PRESS_DY
	var x0 := floorf(cx - keep_press_width(kept, fam) / 2.0)
	if kept:
		_draw_tick(ci, Vector2(x0, py), Color(KEEP_GREEN.lerp(Color.WHITE, stamp), show), dark)
		x0 += KEEP_TICK[0].length() + KEEP_TICK_GAP
	Glyphs.draw_hint(ci, Vector2(x0, py), keep_press(kept, fam), fam, Color(KEEP_GREEN if kept else Color.WHITE, show), dark)


## The arrows either side of a box's name, against its edges in her seat's colour (her sideways press steps the box):
## the one she last pressed lights white for a moment.
static func _draw_keep_arrows(a: Arena, ci: CanvasItem, dark: Color, slot: int, r: Rect2, mid_y: float, alpha: float) -> void:
	var col := G.player_color(slot).lerp(Color.WHITE, 0.3)
	var lit := clampf(1.0 - (a.time - float((a.get_meta("keep_steps", {}) as Dictionary).get(slot, -9.0))) / KEEP_POP, 0.0, 1.0)
	var last := int((a.get_meta("keep_dir", {}) as Dictionary).get(slot, 0))
	for side: int in [-1, 1]:
		var c := col.lerp(Color.WHITE, lit if side == last else 0.0)
		for k in KEEP_ARROW_W: # k 0 is the head's base against the box, each column out is 2 px shorter
			var x := (r.position.x - 1.0 - k) if side < 0 else (r.end.x + k)
			var half := float(KEEP_ARROW_W - 1 - k)
			ci.draw_rect(Rect2(x - 1, mid_y - half - 1, 3, half * 2.0 + 3.0), Color(dark, alpha))
		for k in KEEP_ARROW_W:
			var x := (r.position.x - 1.0 - k) if side < 0 else (r.end.x + k)
			var half := float(KEEP_ARROW_W - 1 - k)
			ci.draw_rect(Rect2(x, mid_y - half, 1, half * 2.0 + 1.0), Color(c, alpha))


## The tick before KEPT, over a dark rim.
static func _draw_tick(ci: CanvasItem, at: Vector2, col: Color, dark: Color) -> void:
	for pass_i in 2:
		for y in KEEP_TICK.size():
			for x in KEEP_TICK[y].length():
				if KEEP_TICK[y][x] != "#":
					continue
				if pass_i == 0:
					ci.draw_rect(Rect2(at + Vector2(x - 1, y - 1), Vector2(3, 3)), Color(dark, col.a))
				else:
					ci.draw_rect(Rect2(at + Vector2(x, y), Vector2.ONE), col)


## NOTHING's picture: an empty pocket, a dim outline with its flap.
static func _draw_empty_pocket(ci: CanvasItem, at: Vector2, alpha: float) -> void:
	var c := Color(KEEP_DIM, 0.8 * alpha)
	var p := at.floor() + Vector2(1, 2)
	ci.draw_rect(Rect2(p, Vector2(9, 8)), c, false, 1.0)
	ci.draw_rect(Rect2(p + Vector2(1, 2), Vector2(7, 1)), c)
	ci.draw_rect(Rect2(p + Vector2(4, 3), Vector2(1, 1)), c)


## The one line under the KEEP boxes: the keepsake the run won (keepsake_line), else BEST MOMENT and the run's best
## (with `moment`: no class rows took its place).
static func _draw_keep_line(a: Arena, ci: CanvasItem, dark: Color, moment: bool = true) -> void:
	var won := keepsakes_won()
	if not won.is_empty():
		_draw_keepsake_line(a, ci, dark, won[0], KEEP_LINE_Y)
		return
	var top: Array = a.results.top_moments(1)
	if not moment or top.is_empty() or a.game_over_t < 2.0:
		return
	var m: Array = top[0]
	var head := "BEST MOMENT   "
	var line := ArenaFateView._clock(float(m[0])) + "  " + Results.moment_text(m)
	var x := floorf(240.0 - PixelFont.text_width(head + line) / 2.0)
	PixelFont.draw(ci, head, Vector2(x, KEEP_LINE_Y), 1, Color("ff4df2"), dark)
	PixelFont.draw(ci, line, Vector2(x + head.length() * (PixelFont.W + 1), KEEP_LINE_Y), 1, G.player_fx(int(m[2])), dark)


## A keepsake the run won (`won`: [Loot index, finder slot]) on one line at `y`: on a dark band in a running rainbow,
## its finder's seat tag when the page has more than one column, its picture in the prism's colours, KEEPSAKE! a letter
## a step round the prism, its name and YOURS FOR GOOD, twinkles at the band's corners; it rings once.
static func _draw_keepsake_line(a: Arena, ci: CanvasItem, dark: Color, won: Array, y: float) -> void:
	if not a.has_meta("keepsake_rang"):
		a.set_meta("keepsake_rang", true)
		Sfx.play("star", -2.0, 1.2)
		Sfx.play("powerup", -6.0, 1.3)
	var idx := int(won[0])
	var by := int(won[1])
	var tag := (ArenaDrawSatchel.seat_tag(by) + " ") if by >= 0 and _keep_column_slots(a).size() > 1 else ""
	var name := "  " + Loot.item_name(idx) + "  "
	var tag_w := tag.length() * (PixelFont.W + 1)
	var icon_px := RelicArt.icon_px(idx) # a relic's 16 px icon (CL § 55)
	var w := tag_w + icon_px + 4 + PixelFont.text_width(KEEPSAKE_HEAD + name + KEEPSAKE_TAIL)
	var x0 := floorf(240.0 - w / 2.0)
	var band := Rect2(x0 - KEEPSAKE_PAD, y - KEEPSAKE_BAND_UP, w + 2.0 * KEEPSAKE_PAD, KEEPSAKE_BAND_H)
	ci.draw_rect(band, Color(dark, 0.92))
	_draw_rainbow_rim(a, ci, band)
	if not tag.is_empty():
		PixelFont.draw(ci, tag, Vector2(x0, y), 1, G.player_color(by).lerp(Color.WHITE, 0.3), dark)
		x0 += tag_w
	SatchelArt.draw_piece(ci, idx, Vector2(x0, y - 2 - (icon_px - SatchelArt.ICON) / 2), ArenaDrawSatchel.prism(a, 0.0, ArenaDrawSatchel.PRISM_GEM_SAT))
	var x := x0 + icon_px + 4
	ArenaDrawSatchel.prism_words(a, ci, KEEPSAKE_HEAD, x, y, 1.0, dark)
	x += KEEPSAKE_HEAD.length() * (PixelFont.W + 1)
	PixelFont.draw(ci, name, Vector2(x, y), 1, KEEP_INK, dark)
	x += name.length() * (PixelFont.W + 1)
	PixelFont.draw(ci, KEEPSAKE_TAIL, Vector2(x, y), 1, Color("c9b8ff"), dark)
	var corners: Array[Vector2] = [band.position, band.position + Vector2(band.size.x - 1, band.size.y - 1),
		band.position + Vector2(band.size.x - 1, 0), band.position + Vector2(0, band.size.y - 1)]
	for i in corners.size():
		ArenaDrawSatchel.twinkle(a, ci, corners[i], i * 0.25, i * 0.25)


## A 1 px rim round `r` whose colour runs round the prism along it (KEEPSAKE_DASH px a step), turning with time.
static func _draw_rainbow_rim(a: Arena, ci: CanvasItem, r: Rect2) -> void:
	var w := int(r.size.x)
	var h := int(r.size.y)
	var around := float(2 * (w + h))
	var at := 0
	while at < 2 * (w + h):
		var step := int(KEEPSAKE_DASH)
		var c := Color(ArenaDrawSatchel.prism(a, -at / around, ArenaDrawSatchel.PRISM_GEM_SAT), 0.95)
		var seg: Rect2
		if at < w:
			seg = Rect2(r.position.x + at, r.position.y, mini(step, w - at), 1)
		elif at < w + h:
			seg = Rect2(r.end.x - 1, r.position.y + at - w, 1, mini(step, w + h - at))
		elif at < 2 * w + h:
			var back := at - w - h
			seg = Rect2(r.end.x - back - mini(step, w - back), r.end.y - 1, mini(step, w - back), 1)
		else:
			var up := at - 2 * w - h
			seg = Rect2(r.position.x, r.end.y - up - mini(step, h - up), 1, mini(step, h - up))
		ci.draw_rect(seg, c)
		at += step


const PAUSE_HEAD_Y := 60
const PAUSE_HEAD_ASK_Y := 40
## The pause menu's keys, at the screen's foot (not drawn on touch, nor while the options panel shows its own); while
## QUIT TO TITLE's question is open the last word is NO.
const PAUSE_HINT: Array = [&"up_down", "MOVE   ", &"confirm", "CHOOSE   ", &"back", "RESUME"]
const PAUSE_ASK_HINT: Array = [&"up_down", "MOVE   ", &"confirm", "CHOOSE   ", &"back", "NO"]
const PAUSE_HINT_Y := 250

static func _draw_pause(a: Arena, ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, G.SCREEN), Color(0.03, 0.0, 0.08, 0.7))
	var head := "PAUSED" if a.pause_by < 0 else "PAUSED BY P%d" % (a.pause_by + 1)
	var top := Color.WHITE if a.pause_by < 0 else G.player_color(a.pause_by).lightened(0.45)
	var low := Color("b78cff") if a.pause_by < 0 else G.player_color(a.pause_by)
	var tw := PixelFont.text_width(head, 4)
	# The heading moves up while QUIT TO TITLE's question shows under it.
	PixelFont.draw_gradient(ci, head, Vector2(240 - tw / 2.0, PAUSE_HEAD_ASK_Y if a.pause_ask else PAUSE_HEAD_Y), 4, top, low,
		a.time * 4.0, 1.0)
	if a.pause_options:
		a.options.draw(ci, a.time)
		return
	if a.pause_ask:
		PixelFont.draw_centered(ci, "END THE RUN?", 240, 80, 2, Occult.GOLD, Occult.INK)
		PixelFont.draw_centered(ci, "WHAT YOU EARNED IS KEPT", 240, 99, 1, Occult.DIM, Occult.INK)
	var rows: Array = a._pause_rows()
	var panel := Rect2(170, 118, 140, 18 + rows.size() * 16)
	Occult.frame(ci, panel, a.time)
	Occult.candle(ci, Vector2(158, panel.end.y), a.time, 0.0, 10)
	Occult.candle(ci, Vector2(322, panel.end.y), a.time, 2.0, 10)
	for i in rows.size():
		var sel := i == a.pause_sel
		var y := 130 + i * 16
		var label: String = rows[i]
		if sel:
			var w := PixelFont.text_width(label)
			Occult.highlight(ci, Rect2(240 - w / 2.0 - 16, y - 3, w + 32, 13), a.time)
			Occult.cursor(ci, Vector2(240 - w / 2.0 - 9, y + 3), a.time)
		var col := Occult.GOLD if sel else Occult.DIM
		if a._pause_row_dim(i):
			col = col.darkened(0.55)
		PixelFont.draw_centered(ci, label, 240, y, 1, col, Occult.INK)
	if a.time - a.pause_note_t < a.PAUSE_NOTE_SECS:
		PixelFont.draw_centered(ci, "ONLY P%d CAN END THE RUN" % (a._first_seat() + 1), 240, panel.end.y + 12, 1,
			Color("ff8a8a"), Occult.INK)
	ArenaRelicView.draw_pause(a, ci) # what each wizard holds: her relics' icons (CL § 55)
	if not G.touch_active:
		Glyphs.draw_hint_centered(ci, 240, PAUSE_HINT_Y, PAUSE_ASK_HINT if a.pause_ask else PAUSE_HINT,
			Glyphs.table_family(), Color(1, 1, 1, 0.45), Occult.INK)
