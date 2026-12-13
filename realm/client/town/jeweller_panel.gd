class_name JewellerPanel
extends PanelBase
## The jeweller: SET a gem or a monster card into an item's socket and TAKE it out again, and COMBINE three gems of
## a kind and quality into one of the next. A gem adds by the piece it sits in (a weapon, armour, a charm), so each
## row says what it would add in the chosen piece; a gem's quality asks for an item level. The prices are the loot
## crate's (GameNames); the gateway charges and judges. Works on what is in her bag: take gear off first.

const TAB_NAMES: Array[String] = ["SOCKETS", "COMBINE"]
const T_SOCKETS: int = 0
const T_COMBINE: int = 1
## The gems she carries: a column a kind, a row a quality, every one in sight at once; under them a strip of her
## monster cards (the wheel turns it when she has more kinds than it holds).
const CELL: Vector2 = Vector2(70, 26)
const CARD_CELLS: int = 6
## The COMBINE table: a row a kind, a column a quality.
const KIND_W: float = 100.0
const STEP_W: float = 150.0
const STEP_H: float = 38.0

var tab: int = T_SOCKETS
var sel_item: int = 0
var sel_gem: int = 0
var last_result: String = ""


func opened() -> void:
	title = "THE JEWELLER"


func paint_body(inner: Rect2) -> void:
	var x: float = inner.position.x
	var y: float = inner.position.y
	tabs(TAB_NAMES, tab, Vector2(x, y - 4), 104.0)
	UiKit.text(self, Vector2(inner.end.x, y), "%s COIN" % GameNames.commas(shell.coin()), 13, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	if tab == T_COMBINE:
		_combine_table(inner)
		return
	UiKit.text(self, Vector2(x, y + 40), "YOUR BAG", 13, UiKit.BONE_DIM)
	item_grid("it:", shell.items_at(GameNames.PLACE_BAG), Vector2(x, y + 62), 8, 5, 38.0, sel_item)
	UiKit.text(self, Vector2(x, y + 62 + 5 * 38 + 6), "Worn gear is not shown: take it off first.", 11, UiKit.BONE_DIM)
	UiKit.paragraph(self, Vector2(x, y + 62 + 5 * 38 + 26), "A gem adds one thing in a weapon, another in armour and a third in a charm: rest the mouse on one to read all three. A finer gem asks for gear of a higher item level.", 300.0, 11, UiKit.BONE_DIM)
	var it: Dictionary = shell.item_by_id(sel_item)
	var dx: float = x + 340
	if it.is_empty() or int(it["place"]) != GameNames.PLACE_BAG:
		sel_item = 0
		it = {}
		UiKit.text(self, Vector2(dx, y + 70), "CHOOSE AN ITEM", 16, UiKit.BONE_DIM)
	else:
		item_head(it, Vector2(dx, y + 38), false)
		_socket_view(it, dx, y + 84)
	_carried_grid(it, dx, y + 210)
	UiKit.text(self, Vector2(dx, inner.end.y - 20), last_result, 13, UiKit.GOLD)


## The chosen item's sockets, a row each.
func _socket_view(it: Dictionary, dx: float, y: float) -> void:
	var n: int = int(it["sockets"])
	var gear_slot: int = int(it["gear_slot"])
	var level: int = int(it["level"])
	var most: int = GameNames.socket_cap(gear_slot, level)
	if n == 0:
		UiKit.text(self, Vector2(dx, y + 4), "This piece has no sockets.", 13, UiKit.BONE_DIM)
		UiKit.text(self, Vector2(dx, y + 22), "%s of item level %d drops with up to %d: rarer gear has more." % [_a_piece(gear_slot), level, most], 11, UiKit.BONE_DIM)
		return
	var socketed: Array = it["socketed"]
	for s in n:
		var k: int = int(socketed[s]) if s < socketed.size() else 0
		var ry: float = y + s * 30.0
		socket_pip(Vector2(dx + 6, ry + 14), 5.0, k)
		if k == 0:
			UiKit.text(self, Vector2(dx + 20, ry + 6), "EMPTY SOCKET", 13, UiKit.BONE_DIM)
			var cost: int = GameNames.SOCKET_COIN_PER_LEVEL * level
			var fits: bool = sel_gem == 0 or GameNames.socket_level(sel_gem) <= level
			var can: bool = sel_gem != 0 and fits and shell.stack_count(GameNames.PLACE_BAG, sel_gem) > 0 and shell.coin() >= cost
			var label: String = "SET IN (%s COIN)" % GameNames.commas(cost) if fits else "NEEDS ITEM LEVEL %d" % GameNames.socket_level(sel_gem)
			button("fill:%d" % s, Rect2(dx + 300, ry, 190, 26), label, can and not busy, false, 12)
		else:
			hit("sock:%d" % s, Rect2(dx, ry, 296, 26))
			tip_stack("sock:%d" % s, k)
			UiKit.text(self, Vector2(dx + 20, ry + 6), GameNames.stack_name(k), 13, GameNames.socket_colour(k).lightened(0.3))
			UiKit.text(self, Vector2(dx + 292, ry + 6), GameNames.socket_text(k, gear_slot), 13, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
			var out: int = GameNames.UNSOCKET_COIN_PER_LEVEL * level
			button("take:%d" % s, Rect2(dx + 300, ry, 190, 26), "TAKE OUT (%s COIN)" % GameNames.commas(out), shell.coin() >= out and not busy, false, 12)


static func _a_piece(gear_slot: int) -> String:
	return ["A weapon", "A helm", "A body piece", "A pair of gloves", "A pair of boots", "A charm"][clampi(gear_slot, 0, 5)]


## The gems and monster cards she carries, for the chosen piece (`it`, {} when none is chosen): a click chooses
## one, and the line over them says what it would add in that piece, or the item level it asks for.
func _carried_grid(it: Dictionary, dx: float, y: float) -> void:
	UiKit.text(self, Vector2(dx, y), "GEMS YOU CARRY", 12, UiKit.BONE_DIM)
	if sel_gem != 0 and shell.stack_count(GameNames.PLACE_BAG, sel_gem) == 0:
		sel_gem = 0
	if sel_gem != 0 and not it.is_empty():
		if GameNames.socket_level(sel_gem) > int(it["level"]):
			UiKit.text(self, Vector2(dx + 490, y), "%s NEEDS ITEM LEVEL %d" % [GameNames.stack_name(sel_gem), GameNames.socket_level(sel_gem)], 12, UiKit.BAD, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			UiKit.text(self, Vector2(dx + 490, y), "%s IN THIS PIECE: %s" % [GameNames.stack_name(sel_gem), GameNames.socket_text(sel_gem, int(it["gear_slot"]))], 12, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	elif sel_gem != 0:
		UiKit.text(self, Vector2(dx + 490, y), GameNames.stack_name(sel_gem), 12, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	var gy: float = y + 18
	for q in GameNames.GEM_QUALITIES.size():
		for g in GameNames.GEMS.size():
			_carried_cell(GameNames.gem_kind(g, q + 1), Rect2(dx + g * CELL.x, gy + q * CELL.y, CELL.x - 2, CELL.y - 2), it)
	# Her monster cards: one strip.
	var cards: Array[Array] = _cards()
	var cy: float = gy + GameNames.GEM_QUALITIES.size() * CELL.y + 2
	UiKit.text(self, Vector2(dx + 4, cy + 5), "CARDS", 11, UiKit.BONE_DIM)
	if cards.is_empty():
		UiKit.text(self, Vector2(dx + CELL.x, cy + 5), "none yet: a monster's card fits any socket", 11, Color(0.4, 0.38, 0.34))
		return
	var first: int = scroll_of("cards")
	for i in range(first, mini(cards.size(), first + CARD_CELLS)):
		_carried_cell(int(cards[i][1]), Rect2(dx + (1 + i - first) * CELL.x, cy, CELL.x - 2, CELL.y - 2), it)
	if cards.size() > CARD_CELLS:
		UiKit.text(self, Vector2(dx + 490, cy + CELL.y - 2), "%d-%d of %d (wheel)" % [first + 1, mini(cards.size(), first + CARD_CELLS), cards.size()], 9, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_RIGHT)


## One gem or card she may carry: its picture and how many; dim and deaf when she has none, edged in red when its
## quality asks for a higher item level than the chosen piece has.
func _carried_cell(kind: int, r: Rect2, it: Dictionary) -> void:
	var have: int = shell.stack_count(GameNames.PLACE_BAG, kind)
	var id: String = "gem:%d" % kind
	var fits: bool = it.is_empty() or GameNames.socket_level(kind) <= int(it["level"])
	draw_rect(r, Color(0.1, 0.06, 0.06) if kind == sel_gem else (Color(0.1, 0.085, 0.09) if hover_id == id else Color(0.065, 0.055, 0.065)))
	var edge: Color = Color(UiKit.GOLD_DIM, 0.3)
	if kind == sel_gem:
		edge = UiKit.GOLD
	elif have > 0 and not fits:
		edge = Color(UiKit.BAD, 0.6)
	draw_rect(r, edge, false, 1.0)
	draw_texture_rect(UiArt.stack_icon(kind, 24), Rect2(r.position + Vector2(3, 0), Vector2(24, 24)), false, Color(1, 1, 1, 1.0 if have > 0 else 0.22))
	if have == 0:
		return
	hit(id, r)
	tip_stack(id, kind)
	UiKit.text(self, Vector2(r.end.x - 5, r.position.y + 5), "x%s" % GameNames.commas(have), 12, UiKit.GOLD if fits else UiKit.BAD, HORIZONTAL_ALIGNMENT_RIGHT)


## The monster cards in her bag.
func _cards() -> Array[Array]:
	var rows: Array[Array] = []
	for s in shell.stacks_at(GameNames.PLACE_BAG):
		if GameNames.is_socketable(int(s[1])) and not GameNames.is_gem(int(s[1])):
			rows.append(s)
	return rows


## The COMBINE tab: every kind in every quality, how many she carries, and a button where three wait.
func _combine_table(inner: Rect2) -> void:
	var x: float = inner.position.x
	var y: float = inner.position.y + 36
	UiKit.text(self, Vector2(x, y), "Three gems of a kind and quality combine into one of the next quality. The three are gone for good.", 12, UiKit.BONE_DIM)
	var qualities: int = GameNames.GEM_QUALITIES.size()
	for q in qualities:
		var cx: float = x + KIND_W + q * STEP_W
		var word: String = GameNames.GEM_QUALITIES[q]
		UiKit.text(self, Vector2(cx, y + 22), "PLAIN" if word.is_empty() else word, 13, UiKit.GOLD)
		if q < GameNames.COMBINE_COIN.size():
			UiKit.text(self, Vector2(cx, y + 38), "3 make 1 for %s COIN" % GameNames.commas(GameNames.COMBINE_COIN[q]), 10, UiKit.BONE_DIM)
		else:
			UiKit.text(self, Vector2(cx, y + 38), "the best there is", 10, UiKit.BONE_DIM)
	for g in GameNames.GEMS.size():
		var ry: float = y + 58 + g * STEP_H
		draw_rect(Rect2(x, ry, inner.size.x, STEP_H - 4), Color(0.065, 0.055, 0.065) if g % 2 == 0 else Color(0.05, 0.043, 0.05))
		UiKit.text(self, Vector2(x + 8, ry + 9), GameNames.GEMS[g], 14, GameNames.GEM_COLOURS[g].lightened(0.25))
		for q in qualities:
			var kind: int = GameNames.gem_kind(g, q + 1)
			var have: int = shell.stack_count(GameNames.PLACE_BAG, kind)
			var cx: float = x + KIND_W + q * STEP_W
			var cell := Rect2(cx, ry + 2, 62, STEP_H - 8)
			hit("have:%d" % kind, cell)
			tip_stack("have:%d" % kind, kind)
			draw_texture_rect(UiArt.stack_icon(kind, 28), Rect2(cx, ry + 3, 28, 28), false, Color(1, 1, 1, 1.0 if have > 0 else 0.35))
			UiKit.text(self, Vector2(cx + 32, ry + 9), "x%d" % have, 13, UiKit.GOLD if have >= GameNames.COMBINE_COUNT else (UiKit.BONE if have > 0 else Color(0.4, 0.38, 0.34)))
			if q < GameNames.COMBINE_COIN.size():
				var can: bool = have >= GameNames.COMBINE_COUNT and shell.coin() >= GameNames.COMBINE_COIN[q] and not busy
				button("combine:%d:%d" % [g, q + 1], Rect2(cx + 66, ry + 3, 78, 28), "COMBINE", can, false, 11)
	UiKit.text(self, Vector2(x, inner.end.y - 20), last_result, 13, UiKit.GOLD)


func press_body(id: String) -> void:
	if id.begins_with("tab:"):
		tab = int(id.trim_prefix("tab:"))
		last_result = ""
	elif id.begins_with("it:"):
		sel_item = int(id.trim_prefix("it:"))
	elif id.begins_with("gem:"):
		sel_gem = int(id.trim_prefix("gem:"))
	elif id.begins_with("fill:"):
		_socket(int(id.trim_prefix("fill:")))
	elif id.begins_with("take:"):
		_unsocket(int(id.trim_prefix("take:")))
	elif id.begins_with("combine:"):
		var p: PackedStringArray = id.split(":")
		_combine(int(p[1]), int(p[2]))


func wheel_body(dir: int) -> void:
	if tab == T_SOCKETS:
		scroll_by("cards", dir, _cards().size(), CARD_CELLS)


func _socket(s: int) -> void:
	var it: Dictionary = shell.item_by_id(sel_item)
	var adds: String = "" if it.is_empty() else GameNames.socket_text(sel_gem, int(it["gear_slot"]))
	var r: Dictionary = await do(GwWire.socket(shell.hero_id(), sel_item, s, sel_gem))
	done_sound(r, "card")
	if int(r["t"]) == GwWire.R_SMITH:
		last_result = "SET IN: %s, %s (%d COIN)" % [GameNames.stack_name(sel_gem), adds, int(r["amount"])]
		say(last_result)


func _unsocket(s: int) -> void:
	var r: Dictionary = await do(GwWire.unsocket(shell.hero_id(), sel_item, s))
	done_sound(r, "card")
	if int(r["t"]) == GwWire.R_SMITH:
		last_result = "TAKEN OUT (%d COIN)" % int(r["amount"])
		say(last_result)


func _combine(gem: int, quality: int) -> void:
	var r: Dictionary = await do(GwWire.combine(shell.hero_id(), gem, quality))
	done_sound(r, "card")
	if int(r["t"]) == GwWire.R_SMITH:
		last_result = "COMBINED: %s" % GameNames.stack_name(int(r["amount"]))
		say(last_result)
