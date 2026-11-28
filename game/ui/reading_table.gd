class_name ReadingTableView
extends RefCounted
## The Reading's table in the lobby (docs/systems.md): the dealt cards face up, a cursor and a vote mark for every
## seat in her colour, the count-down, the kept card's turn, and the buttons (a seat's own pad or keys). It draws a
## ReadingTable (the host runs it, a guest only sees it) and turns input into commands; the lobby sends them on.

const TOP := 36.0
const GAP := 12.0
const GAP_FOUR := 4.0
const DEAL_IN := 0.45
const CHIP_W := 16
const BAR_W := 200.0
const RED_FROM := 5
const FALL := 220.0
const SPARKS := 14
const FLIP_END := 0.75 ## share of the turn the card spends turning over

var open_t := 0.0 ## seconds since the cards were dealt
var cursor := {} ## local seat (slot) -> the card it points at
var _hand_key := ""


## Advances the clock; a new hand (the favour's deal) deals in again.
func tick(delta: float, tb: ReadingTable) -> void:
	open_t += delta
	var k := ",".join(tb.hand)
	if k != _hand_key:
		_hand_key = k
		open_t = 0.0
		for s: Variant in cursor:
			cursor[s] = clampi(int(cursor[s]), 0, maxi(tb.hand.size() - 1, 0))


static func gap_of(n: int) -> float:
	return GAP if n <= 3 else GAP_FOUR


## Card i's top-left when `n` cards are laid.
static func card_at(n: int, i: int) -> Vector2:
	var g := gap_of(n)
	var total := n * ReadingCard.W + (n - 1) * g
	return Vector2(floorf((G.SCREEN.x - total) / 2.0) + i * (ReadingCard.W + g), TOP)


## The card under a tap, -1 for none.
static func card_hit(n: int, p: Vector2) -> int:
	for i: int in range(n):
		if Rect2(card_at(n, i), Vector2(ReadingCard.W, ReadingCard.H)).has_point(p):
			return i
	return -1


## The pad's or keys' button for the favour (Y, + / =), the lobby's add-apprentice button; the table has no use for
## that one, so it calls THE READER'S FAVOUR.
static func favour_pressed(event: InputEvent) -> bool:
	if event is InputEventJoypadButton and event.pressed:
		return event.button_index == JOY_BUTTON_Y
	if event is InputEventKey and event.pressed and not event.echo:
		return event.physical_keycode in [KEY_EQUAL, KEY_KP_ADD, KEY_PLUS]
	return false


## `locals`: [{slot, device}] of the seats on this machine. Returns the commands: ["vote", slot, idx] or ["favour"].
func handle(event: InputEvent, tb: ReadingTable, locals: Array) -> Array:
	if tb.phase != ReadingTable.VOTING or tb.hand.is_empty():
		return []
	var n := tb.hand.size()
	var side: Array = PlayerInput.menu_side(event)
	if int(side[1]) != 0:
		for l: Dictionary in locals:
			if int(l.device) == int(side[0]):
				cursor[int(l.slot)] = clampi(int(cursor.get(int(l.slot), 0)) + int(side[1]), 0, n - 1)
				Sfx.play("menu_move")
		return []
	if favour_pressed(event):
		return [["favour"]] if tb.can_favour() else []
	var tap: bool = (event is InputEventScreenTouch and event.pressed) \
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if tap and not locals.is_empty():
		var hit := card_hit(n, (event as InputEventMouse).position if event is InputEventMouse else (event as InputEventScreenTouch).position)
		if hit >= 0:
			var slot := int((locals[0] as Dictionary).slot)
			cursor[slot] = hit
			return [["vote", slot, hit]]
		return []
	var dev := PlayerInput.confirm_device(event)
	if dev != PlayerInput.NO_DEVICE:
		for l: Dictionary in locals:
			if int(l.device) == dev and not tb.voted(int(l.slot)):
				return [["vote", int(l.slot), int(cursor.get(int(l.slot), 0))]]
	return []


## The whole table. `colors[i]` is seat i's colour, `ais[i]` is true for an apprentice, `locals` are the slots on this
## machine (they get a cursor), `family` the Glyphs family of the buttons shown.
func draw(ci: CanvasItem, tb: ReadingTable, time: float, colors: Array, ais: Array, locals: Array, family: int) -> void:
	var n := tb.hand.size()
	_draw_cloth(ci)
	PixelFont.draw_centered(ci, "THE READING", 240, 7, 2, Color("ffd94d"), ReadingCard.INK)
	var sub := "THE TABLE KEEPS ONE CARD FOR THIS RUN"
	if n > 3:
		sub = "THE READER'S FAVOUR: A FOURTH CARD IS DEALT"
	if tb.phase != ReadingTable.VOTING:
		sub = "THE READING IS SET"
	PixelFont.draw_centered(ci, sub, 240, 24, 1, Color("c9b8ff"))
	var k := tb.turn_k() if tb.phase != ReadingTable.VOTING else 0.0
	if tb.phase == ReadingTable.DONE:
		k = 1.0
	for i: int in range(n):
		if tb.phase == ReadingTable.VOTING or i != tb.kept:
			_draw_card(ci, tb, i, n, k, time, colors)
	if tb.phase != ReadingTable.VOTING and tb.kept >= 0 and tb.kept < n:
		_draw_card(ci, tb, tb.kept, n, k, time, colors) # the kept card last, over the falling ones
	if tb.phase == ReadingTable.VOTING:
		_draw_cursors(ci, tb, n, time, colors, locals)
		_draw_seats(ci, tb, colors, ais, time)
		_draw_clock(ci, tb, time)
		_draw_hints(ci, tb, time, locals, family)
	else:
		PixelFont.draw_centered(ci, "KEPT", 240, 206, 2, Color("ffd94d"), ReadingCard.INK)


func _draw_card(ci: CanvasItem, tb: ReadingTable, i: int, n: int, k: float, time: float, colors: Array) -> void:
	var at := card_at(n, i)
	var deal := clampf((open_t - 0.08 * i) / DEAL_IN, 0.0, 1.0)
	var ease := 1.0 - pow(1.0 - deal, 3.0)
	at.y -= (1.0 - ease) * 120.0
	var voting := tb.phase == ReadingTable.VOTING
	var kept := i == tb.kept and not voting
	if voting:
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if deal < 0.5:
			ReadingCard.back(ci, at)
		else:
			ReadingCard.face(ci, at, tb.hand[i])
		_draw_marks(ci, tb, i, at, colors)
		return
	if not kept:
		var fall := k * k * FALL
		var fade := clampf(1.0 - k * 1.2, 0.0, 1.0)
		if fade > 0.0:
			var c0 := at + Vector2(ReadingCard.W, ReadingCard.H) / 2.0
			var tilt := (0.35 if i % 2 == 0 else -0.3) * k
			ci.draw_set_transform(c0 + Vector2(0, fall), tilt, Vector2.ONE)
			var h0 := Vector2(ReadingCard.W, ReadingCard.H) / -2.0
			ReadingCard.face(ci, h0, tb.hand[i])
			ci.draw_rect(Rect2(h0.floor(), Vector2(ReadingCard.W, ReadingCard.H)).grow(1), Color("160c28", 1.0 - fade))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	# The kept card slides to the middle, turns right over (its back shows at the edge) and is lit.
	var home := Vector2(floorf((G.SCREEN.x - ReadingCard.W) / 2.0), TOP)
	var slide := clampf(k / 0.35, 0.0, 1.0)
	var pos := at.lerp(home, slide)
	var u := minf(k / FLIP_END, 1.0) # the turn ends at FLIP_END, then the card stands whole (a pixel font breaks at odd widths)
	var sx := absf(cos(u * TAU))
	var show_back := u > 0.25 and u < 0.75
	var pulse := 1.0 # a pixel font stays whole only at whole scales
	var mid := pos + Vector2(ReadingCard.W, ReadingCard.H) / 2.0
	if k > FLIP_END * 0.9:
		var l0: Color = (ReadingCard.SUITS[ReadingCard.suit_of(tb.hand[i])] as Array)[1]
		_draw_glow(ci, mid, l0, clampf((k - FLIP_END * 0.9) * 4.0, 0.0, 1.0), time)
	ci.draw_set_transform(mid, 0.0, Vector2(maxf(sx, 0.02) * pulse, pulse))
	var half := Vector2(ReadingCard.W, ReadingCard.H) / -2.0
	if show_back:
		ReadingCard.back(ci, half)
	else:
		ReadingCard.face(ci, half, tb.hand[i], clampf((k - FLIP_END) / (1.0 - FLIP_END), 0.0, 1.0))
		_draw_marks(ci, tb, i, half, colors)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if k > FLIP_END * 0.9:
		var light: Color = (ReadingCard.SUITS[ReadingCard.suit_of(tb.hand[i])] as Array)[1]
		var g := clampf((k - FLIP_END * 0.9) * 4.0, 0.0, 1.0)
		for s: int in range(SPARKS):
			var a := TAU * s / SPARKS + time * 0.6
			var d := 70.0 + 44.0 * g + 6.0 * sin(time * 9.0 + s)
			var p := mid + Vector2(cos(a) * d * 1.1, sin(a) * d * 0.9)
			if p.y < TOP - 2.0:
				continue
			var al := clampf(1.3 - g * 0.5, 0.3, 1.0)
			ci.draw_rect(Rect2(p.floor(), Vector2(3, 3)), Color(light, al))
			ci.draw_rect(Rect2((p - Vector2(cos(a), sin(a)) * 5.0).floor(), Vector2(2, 2)), Color(light, al * 0.5))
			ci.draw_rect(Rect2((p - Vector2(cos(a), sin(a)) * 9.0).floor(), Vector2(1, 1)), Color(light, al * 0.3))


## The lit card: a halo behind it and slow rays, in the suit's light.
func _draw_glow(ci: CanvasItem, mid: Vector2, light: Color, g: float, time: float) -> void:
	for r: int in range(6):
		ci.draw_circle(mid, 96.0 - r * 9.0, Color(light, 0.05 * g))
	for s: int in range(10):
		var a := TAU * s / 10.0 + time * 0.25
		var e := mid + Vector2(cos(a), sin(a)) * 150.0
		var side := Vector2(-sin(a), cos(a)) * 9.0
		ci.draw_colored_polygon(PackedVector2Array([mid, e + side, e - side]), Color(light, 0.09 * g))


## Every seat's vote on card i, a square in her colour with her number, along the card's foot.
func _draw_marks(ci: CanvasItem, tb: ReadingTable, i: int, at: Vector2, colors: Array) -> void:
	var x := at.x + 8.0
	var y := at.y + ReadingCard.H - 15.0
	for s: int in range(tb.votes.size()):
		if tb.votes[s] != i:
			continue
		var c: Color = colors[s] if s < colors.size() else Color.WHITE
		ci.draw_rect(Rect2(x - 1, y - 1, 15, 13), ReadingCard.INK)
		ci.draw_rect(Rect2(x, y, 13, 11), c)
		PixelFont.draw_centered(ci, "P%d" % (s + 1), x + 6.5, y + 2, 1, ReadingCard.INK)
		x += 17.0


## A seat that is still choosing: an arrow under the card it points at in her colour with her number, and one plain
## yellow frame on a card someone points at (a seat's own colour on a frame would read as another seat's).
func _draw_cursors(ci: CanvasItem, tb: ReadingTable, n: int, time: float, colors: Array, locals: Array) -> void:
	var framed := {}
	for l: Dictionary in locals:
		var s := int(l.slot)
		if tb.voted(s):
			continue
		var idx := clampi(int(cursor.get(s, 0)), 0, n - 1)
		var c: Color = colors[s] if s < colors.size() else Color.WHITE
		var r := Rect2(card_at(n, idx), Vector2(ReadingCard.W, ReadingCard.H)).grow(2.0)
		if not framed.has(idx):
			framed[idx] = true
			ci.draw_rect(r, Color("ffd94d"), false, 1.0)
		var cx := r.get_center().x + (s - 1.5) * 12.0
		var y := r.end.y + 3.0
		ci.draw_colored_polygon(PackedVector2Array([Vector2(cx - 4, y + 5), Vector2(cx + 4, y + 5), Vector2(cx, y)]), c)
		PixelFont.draw_centered(ci, "%d" % (s + 1), cx, y + 7, 1, c)


## The reader's cloth: deep violet, a lattice, a gold double rule round the edge. Opaque: nothing of the lobby shows.
func _draw_cloth(ci: CanvasItem) -> void:
	var w := int(G.SCREEN.x)
	var h := int(G.SCREEN.y)
	ci.draw_rect(Rect2(0, 0, w, h), Color("160c28"))
	var line := Color("221440")
	for x: int in range(-h, w, 16):
		ci.draw_line(Vector2(x, 0), Vector2(x + h, h), line, 1.0)
		ci.draw_line(Vector2(x + h, 0), Vector2(x, h), line, 1.0)
	var gold := Color("8a6a2a")
	ci.draw_rect(Rect2(3, 3, w - 6, h - 6), gold, false, 1.0)
	ci.draw_rect(Rect2(6, 6, w - 12, h - 12), Color(gold, 0.5), false, 1.0)


## How to vote, in each seat's own buttons: a row per kind of pad or keys at this machine.
func _draw_hints(ci: CanvasItem, tb: ReadingTable, time: float, locals: Array, family: int) -> void:
	var fams: Array = []
	var tags := {}
	for l: Dictionary in locals:
		var f: int = Glyphs.family_of(int(l.device))
		if not fams.has(f):
			fams.append(f)
			tags[f] = []
		(tags[f] as Array).append("P%d" % (int(l.slot) + 1))
	if fams.is_empty():
		fams.append(family)
		tags[family] = []
	var col := Color("8bff9e") if int(time * 2) % 2 == 0 else Color.WHITE
	var y := 244.0 if fams.size() == 1 else 238.0
	for f: int in fams:
		var parts: Array = []
		if fams.size() > 1:
			parts.append("+".join(tags[f]) + "  ")
		parts += [&"left_right", "CHOOSE  ", &"confirm", "VOTE"]
		if tb.can_favour():
			parts += ["  ", &"add_apprentice", "DEAL AGAIN"]
		Glyphs.draw_hint_centered(ci, 240, y, parts, f, col)
		y += 11.0


## The seats: a chip each, filled when she has voted.
func _draw_seats(ci: CanvasItem, tb: ReadingTable, colors: Array, ais: Array, time: float) -> void:
	var total := tb.seats * (CHIP_W + 4) - 4
	var x := floorf(240.0 - total / 2.0)
	var y := 196.0
	for s: int in range(tb.seats):
		var c: Color = colors[s] if s < colors.size() else Color.WHITE
		var done := tb.voted(s)
		var ai := s < ais.size() and bool(ais[s])
		var r := Rect2(x, y, CHIP_W, 11)
		ci.draw_rect(r, ReadingCard.INK)
		if done:
			ci.draw_rect(r, Color(c, 0.5 if ai else 1.0))
			PixelFont.draw_centered(ci, "P%d" % (s + 1), r.get_center().x, y + 2, 1, ReadingCard.INK)
		else:
			ci.draw_rect(r, c, false, 1.0)
			var blink := 0.55 + 0.45 * sin(time * 6.0 + s)
			PixelFont.draw_centered(ci, "P%d" % (s + 1), r.get_center().x, y + 2, 1, Color(c, blink))
		x += CHIP_W + 4


## The count-down: seconds and a bar that drains; red for the last five.
func _draw_clock(ci: CanvasItem, tb: ReadingTable, time: float) -> void:
	var urgent := tb.seconds_left() <= RED_FROM
	var c := Color("ff6a4d") if urgent else Color("ffd94d")
	var bar := Rect2(floorf(240.0 - BAR_W / 2.0), 213, BAR_W, 4)
	ci.draw_rect(bar.grow(1), ReadingCard.INK)
	ci.draw_rect(Rect2(bar.position, Vector2(BAR_W * clampf(tb.left / ReadingTable.VOTE_SECONDS, 0.0, 1.0), 4)), c)
	var text := "A SILENT SEAT ABSTAINS IN %d" % tb.seconds_left()
	if urgent and int(time * 4) % 2 == 0:
		c = Color.WHITE
	PixelFont.draw_centered(ci, text, 240, 222, 1, c)
