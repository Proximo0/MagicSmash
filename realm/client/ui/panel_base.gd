class_name PanelBase
extends UiScreen
## A framed panel over the town (a station, the sheet, the bag, the settings): a dim backdrop, a frame with a
## title and a close button, and the drawing helpers the panels share: an item grid with each item's sockets, a
## list of stacks, and the tooltips (an item, a gem, and whatever a panel says of a hit with `tip`). Esc closes.
## Subclasses draw their inside in `paint_body(inner)`.

var title: String = ""
var frame_rect: Rect2 = Rect2(50, 30, 860, 480)
var mouse_pos: Vector2 = Vector2.ZERO
var busy: bool = false
## What a hit says of itself when the mouse rests on it, by hit id: a stack kind (read when it is asked for) or
## rows ready to draw (GameNames.note_lines). Filled again every frame.
var _tips: Dictionary = {}


func paint() -> void:
	_tips.clear()
	draw_rect(Rect2(0, 0, UiKit.W, UiKit.H), Color(0, 0, 0, 0.62))
	UiKit.frame(self, frame_rect, UiKit.GOLD, Color(0.045, 0.036, 0.045, 0.98))
	# Clear of the close button on the right (and its twin space on the left).
	UiKit.title(self, Vector2(frame_rect.get_center().x, frame_rect.position.y + 10), title, UiKit.title_size(title, frame_rect.size.x - 100.0))
	# The swallow: nothing behind the frame is clickable. Registered before the X so the X (the later hit) wins.
	hit("swallow", frame_rect)
	button("close", Rect2(frame_rect.end.x - 40, frame_rect.position.y + 8, 30, 28), "", true, false, 14, UiArt.glyph("close"))
	paint_body(Rect2(frame_rect.position + Vector2(14, 56), frame_rect.size - Vector2(28, 70)))
	_tooltip()


func paint_body(_inner: Rect2) -> void:
	pass


func on_press(id: String) -> void:
	if id == "close":
		close()
		return
	press_body(id)


func press_body(_id: String) -> void:
	pass


func on_hover(_id: String, pos: Vector2) -> void:
	mouse_pos = pos


func on_key(e: InputEventKey) -> bool:
	if e.keycode == KEY_ESCAPE:
		close()
		return true
	return key_body(e)


func key_body(_e: InputEventKey) -> bool:
	return false


## Runs a request through the shell (errors are shown), then reads her things again.
func do(req: Array, ok_text: String = "") -> Dictionary:
	if busy:
		return {"t": GwWire.R_LOST, "msg": "busy"}
	busy = true
	var r: Dictionary = await shell.act(req, ok_text)
	await shell.refresh_all()
	busy = false
	return r


# ---- helpers

## Draws `items` (already filtered to one place) in a grid by their slot; registers "<prefix><id>" hits. An item's
## sockets stand along the bottom of its cell; a PRISMATIC item's edge turns through the colours.
func item_grid(prefix: String, items: Array[Dictionary], origin: Vector2, cols: int, rows: int, cell: float, selected: int = 0) -> void:
	for i in cols * rows:
		var r := Rect2(origin + Vector2(i % cols, i / cols) * cell, Vector2(cell - 2, cell - 2))
		draw_rect(r, Color(0.06, 0.05, 0.06))
		draw_rect(r, Color(UiKit.GOLD_DIM, 0.35), false, 1.0)
	for it in items:
		var slot: int = int(it["slot"])
		if slot >= cols * rows:
			continue
		var r := Rect2(origin + Vector2(slot % cols, slot / cols) * cell, Vector2(cell - 2, cell - 2))
		var id: String = prefix + str(int(it["id"]))
		hit(id, r)
		item_cell(it, r, int(it["id"]) == selected)
		if hover_id == id:
			draw_rect(r, Color(1, 1, 1, 0.1))


## One item in a square: its picture on its rarity's tile, the smith's plus, its sockets.
func item_cell(it: Dictionary, r: Rect2, selected: bool = false) -> void:
	var rarity: int = int(it["rarity"])
	UiArt.draw_icon(self, UiArt.item_icon(int(it["gear_slot"]), rarity, 32, int(it.get("base", -1))), r.grow(-2))
	if rarity >= GameNames.PRISMATIC:
		draw_rect(r.grow(-1), GameNames.prismatic_colour(time, 0.33), false, 1.0)
		draw_rect(r, GameNames.prismatic_colour(time), false, 1.0)
	if selected:
		draw_rect(r, UiKit.GOLD, false, 2.0)
	elif rarity < GameNames.PRISMATIC:
		draw_rect(r, GameNames.rarity_colour(rarity), false, 1.0)
	if int(it.get("plus", 0)) > 0:
		UiKit.text(self, Vector2(r.end.x - 3, r.position.y + 1), "+%d" % int(it["plus"]), 10, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	socket_pips(it, r.position + Vector2(6, r.size.y - 6))


## An item at the side of a station: its name, its level, rarity and slot and, with `lines`, what it adds (in two
## columns past four lines). Returns the y under it.
func item_head(it: Dictionary, at: Vector2, lines: bool = true) -> float:
	UiKit.item_title(self, at, it, 18, time)
	var rarity: int = clampi(int(it["rarity"]), 0, GameNames.RARITIES.size() - 1)
	UiKit.text(self, at + Vector2(0, 24), "ITEM LEVEL %d  %s  %s" % [int(it["level"]), GameNames.RARITIES[rarity], GameNames.SLOTS[clampi(int(it["gear_slot"]), 0, 5)]], 12, UiKit.BONE_DIM)
	socket_pips(it, at + Vector2(UiKit.text_width(GameNames.item_name(it), 18) + 14.0, 12.0), 4.0, 11.0)
	if not lines:
		return at.y + 44.0
	var rows: Array = it["lines"]
	var per: int = rows.size() if rows.size() <= 4 else (rows.size() + 1) / 2
	var plus: int = int(it.get("plus", 0))
	for i in rows.size():
		var l: Array = rows[i]
		UiKit.text(self, at + Vector2((i / per) * 170.0, 46.0 + (i % per) * 18.0), "+%d %s" % [int(l[1]) * (100 + 3 * plus) / 100, GameNames.STATS[clampi(int(l[0]), 0, 5)]], 13, UiKit.BONE)
	return at.y + 46.0 + per * 18.0


## An item's sockets as a row of small stones, the first one's middle at `at`: a gem a diamond in its colour, a
## monster card a small bone square, an empty socket a dark hollow.
func socket_pips(it: Dictionary, at: Vector2, size: float = 3.0, gap: float = 8.0) -> void:
	var socketed: Array = it.get("socketed", [])
	for i in int(it.get("sockets", 0)):
		socket_pip(at + Vector2(i * gap, 0), size, int(socketed[i]) if i < socketed.size() else 0)


func socket_pip(c: Vector2, s: float, kind: int) -> void:
	if kind != 0 and not GameNames.is_gem(kind):
		var card := Rect2(c - Vector2(s - 1.0, s), Vector2(2.0 * s - 2.0, 2.0 * s))
		draw_rect(card.grow(1.0), Color(0, 0, 0, 0.9))
		draw_rect(card, GameNames.socket_colour(kind))
		return
	var pts := PackedVector2Array([c + Vector2(0, -s), c + Vector2(s, 0), c + Vector2(0, s), c + Vector2(-s, 0)])
	var out := PackedVector2Array([c + Vector2(0, -s - 1.0), c + Vector2(s + 1.0, 0), c + Vector2(0, s + 1.0), c + Vector2(-s - 1.0, 0)])
	draw_colored_polygon(out, Color(0, 0, 0, 0.9) if kind != 0 else Color(UiKit.BONE_DIM, 0.9))
	draw_colored_polygon(pts, GameNames.socket_colour(kind) if kind != 0 else Color(0.03, 0.03, 0.04))
	if kind != 0:
		draw_rect(Rect2(c + Vector2(-1.0, -s + 1.0), Vector2(1, 1)), Color(1, 1, 1, 0.75))


## A list of stacks (kind, count) with icons; "<prefix><kind>" hits. Returns the y after the last row.
func stack_rows(prefix: String, stacks: Array[Array], origin: Vector2, width: float, row_h: float, max_rows: int, selected: int = -1, scroll_name: String = "") -> float:
	var first: int = scroll_of(scroll_name) if not scroll_name.is_empty() else 0
	var y: float = origin.y
	for i in range(first, mini(stacks.size(), first + max_rows)):
		var s: Array = stacks[i]
		var kind: int = int(s[1])
		var r := Rect2(origin.x, y, width, row_h - 2)
		var id: String = prefix + str(kind)
		hit(id, r)
		_tips[id] = kind
		draw_rect(r, Color(0.1, 0.06, 0.06) if kind == selected else (Color(0.1, 0.085, 0.09) if hover_id == id else Color(0.065, 0.055, 0.065)))
		draw_rect(r, UiKit.GOLD if kind == selected else Color(UiKit.GOLD_DIM, 0.3), false, 1.0)
		UiArt.draw_icon(self, UiArt.stack_icon(kind, 20), Rect2(r.position + Vector2(3, 1), Vector2(row_h - 6, row_h - 6)))
		UiKit.text(self, r.position + Vector2(row_h + 2, (row_h - 15) / 2.0 - 1), GameNames.stack_name(kind), 12, UiKit.BONE)
		UiKit.text(self, Vector2(r.end.x - 6, r.position.y + (row_h - 15) / 2.0 - 1), GameNames.commas(int(s[2])), 12, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
		y += row_h
	if not scroll_name.is_empty() and stacks.size() > max_rows:
		UiKit.text(self, Vector2(origin.x + width, y), "%d-%d of %d (wheel)" % [first + 1, mini(stacks.size(), first + max_rows), stacks.size()], 10, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	return y


func on_wheel(dir: int, _pos: Vector2) -> void:
	wheel_body(dir)


func wheel_body(_dir: int) -> void:
	pass


## Says what a hit is when the mouse rests on it: a name, what it does in a sentence (wrapped), and a last line
## in gold (what it comes to for her now).
func tip(id: String, name: String, note: String, more: String = "") -> void:
	_tips[id] = [name, note, more]


## The same for a stack (a gem's three places, a monster card's points, a potion).
func tip_stack(id: String, kind: int) -> void:
	_tips[id] = kind


## The tooltip of what is under the mouse (or under the keys' frame): an item, a stack, a panel's own words.
func _tooltip() -> void:
	if hover_id.is_empty():
		return
	var at: Vector2 = mouse_pos + Vector2(16, 12)
	if nav_focus:
		var h: Dictionary = _hit_by_id(hover_id)
		if not h.is_empty():
			at = (h["rect"] as Rect2).position + Vector2((h["rect"] as Rect2).size.x + 8.0, 0)
	# Every item hit id holds "it:" (it:, bagit:, bankit:, wornit:); a stack's never does.
	if hover_id.contains("it:"):
		var it: Dictionary = shell.item_by_id(int(hover_id.substr(hover_id.rfind(":") + 1)))
		if not it.is_empty():
			item_tip(it, at)
			return
	if not _tips.has(hover_id):
		return
	var v: Variant = _tips[hover_id]
	if v is int:
		var lines: Array[Array] = GameNames.stack_lines(int(v))
		if not lines.is_empty():
			tip_box(lines, at, GameNames.socket_colour(int(v)) if GameNames.is_socketable(int(v)) else UiKit.GOLD_DIM)
	else:
		var words: Array = v
		tip_box(GameNames.note_lines(String(words[0]), String(words[1]), String(words[2])), at, UiKit.GOLD_DIM, 1)


func item_tip(it: Dictionary, at: Vector2) -> void:
	tip_box(GameNames.item_lines(it), at, GameNames.rarity_colour(int(it["rarity"]), time))


## A tooltip: rows of [text, size, colour, GameNames.LINE_*] in a frame, kept on the canvas. The first `head`
## rows are its header (a name, and what kind of thing it is) on a lit band, a rule under them.
func tip_box(lines: Array[Array], at: Vector2, edge: Color, head: int = 2) -> void:
	const PIP: float = 12.0
	const RULE: float = 7.0
	var w: float = 170.0
	var h: float = 12.0
	head = mini(head, lines.size())
	for l in lines:
		w = maxf(w, UiKit.text_width(String(l[0]), int(l[1])) + 24.0 + (PIP if int(l[3]) >= GameNames.LINE_SOCKET else 0.0))
		h += int(l[1]) + 5.0
	var ruled: bool = head > 0 and head < lines.size()
	if ruled:
		h += RULE
	var r := Rect2(at, Vector2(w, h))
	if r.end.x > UiKit.W - 4:
		r.position.x = UiKit.W - 4 - w
	if r.end.y > UiKit.H - 4:
		r.position.y = UiKit.H - 4 - h
	r.position = r.position.max(Vector2(4, 4)).round()
	# A soft shadow, so the tip stands over whatever is under it.
	draw_rect(Rect2(r.position + Vector2(3, 3), r.size), Color(0, 0, 0, 0.45))
	UiKit.frame(self, r, edge, Color(0.03, 0.025, 0.03, 0.98))
	var y: float = r.position.y + 6.0
	if head > 0:
		var hh: float = 0.0
		for i in head:
			hh += int(lines[i][1]) + 5.0
		draw_rect(Rect2(r.position + Vector2(3, 3), Vector2(r.size.x - 6, hh + 2.0)), Color(edge, 0.1))
	for i in lines.size():
		var l: Array = lines[i]
		if ruled and i == head:
			draw_line(Vector2(r.position.x + 8, roundf(y + 1) + 0.5), Vector2(r.end.x - 8, roundf(y + 1) + 0.5), Color(edge, 0.55), 1.0)
			y += RULE
		var x: float = r.position.x + 10.0
		var size: int = int(l[1])
		match int(l[3]):
			GameNames.LINE_PRISMATIC:
				UiKit.prismatic_text(self, Vector2(x, y), String(l[0]), size, time)
			GameNames.LINE_SOCKET, GameNames.LINE_EMPTY:
				# The stone itself is drawn by what the row names: its colour is the row's.
				var c := Vector2(x + 4.0, y + size / 2.0 + 2.0)
				if int(l[3]) == GameNames.LINE_EMPTY:
					socket_pip(c, 3.0, 0)
				else:
					var pts := PackedVector2Array([c + Vector2(0, -4), c + Vector2(4, 0), c + Vector2(0, 4), c + Vector2(-4, 0)])
					draw_colored_polygon(pts, l[2])
				UiKit.text(self, Vector2(x + PIP, y), String(l[0]), size, (l[2] as Color).lightened(0.3) if int(l[3]) == GameNames.LINE_SOCKET else l[2])
			_:
				UiKit.text(self, Vector2(x, y), String(l[0]), size, l[2])
		y += size + 5.0


## The button row of tabs: ids "tab:<i>".
## With `icons`, each tab wears its 16 px mark before its name.
func tabs(names: Array[String], current: int, origin: Vector2, w: float = 110.0, icons: Array[Texture2D] = []) -> void:
	for i in names.size():
		button("tab:%d" % i, Rect2(origin + Vector2(i * (w + 6.0), 0), Vector2(w, 28)), names[i], true, i == current, 13, icons[i] if i < icons.size() else null)
