class_name JewellerPanel
extends PanelBase
## The jeweller: SET a rune or a monster card into an item's socket and TAKE it out again, and FUSE three runes into
## one of the next grade. The prices are the loot crate's (GameNames); the gateway charges and judges.
## Works on what is in her bag: take gear off first.

const TAB_NAMES: Array[String] = ["SOCKETS", "FUSE"]
const T_SOCKETS: int = 0
const T_FUSE: int = 1
## Rows of what she carries that fits a socket, shown at once.
const CARRY_ROWS: int = 5

var tab: int = T_SOCKETS
var sel_item: int = 0
var sel_rune: int = 0
var last_result: String = ""


func opened() -> void:
	title = "THE JEWELLER"


func paint_body(inner: Rect2) -> void:
	var x: float = inner.position.x
	var y: float = inner.position.y
	tabs(TAB_NAMES, tab, Vector2(x, y - 4), 104.0)
	UiKit.text(self, Vector2(inner.end.x, y), "%s COIN" % GameNames.commas(shell.coin()), 13, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	if tab == T_FUSE:
		_fuse(inner)
		return
	UiKit.text(self, Vector2(x, y + 40), "YOUR BAG", 13, UiKit.BONE_DIM)
	item_grid("it:", shell.items_at(GameNames.PLACE_BAG), Vector2(x, y + 62), 8, 5, 38.0, sel_item)
	UiKit.text(self, Vector2(x, y + 62 + 5 * 38 + 6), "Worn gear is not shown: take it off first.", 11, UiKit.BONE_DIM)
	var it: Dictionary = shell.item_by_id(sel_item)
	var dx: float = x + 340
	if it.is_empty() or int(it["place"]) != GameNames.PLACE_BAG:
		sel_item = 0
		UiKit.text(self, Vector2(dx, y + 70), "CHOOSE AN ITEM", 16, UiKit.BONE_DIM)
		UiKit.text(self, Vector2(dx, y + 100), last_result, 13, UiKit.GOLD)
		return
	UiKit.text(self, Vector2(dx, y + 40), GameNames.item_name(it), 18, GameNames.rarity_colour(int(it["rarity"])))
	UiKit.text(self, Vector2(dx, y + 64), "ITEM LEVEL %d  %s  %s" % [int(it["level"]), GameNames.RARITIES[int(it["rarity"])], GameNames.SLOTS[int(it["gear_slot"])]], 12, UiKit.BONE_DIM)
	_socket_view(it, dx, y + 92)
	UiKit.text(self, Vector2(dx, inner.end.y - 20), last_result, 13, UiKit.GOLD)


func _socket_view(it: Dictionary, dx: float, y: float) -> void:
	var n: int = int(it["sockets"])
	if n == 0:
		UiKit.text(self, Vector2(dx, y), "This item has no sockets (RARE and better do).", 13, UiKit.BONE_DIM)
		return
	var socketed: Array = it["socketed"]
	var level: int = int(it["level"])
	for s in n:
		var k: int = int(socketed[s]) if s < socketed.size() else 0
		var ry: float = y + s * 34.0
		UiKit.text(self, Vector2(dx, ry + 6), "SOCKET %d" % (s + 1), 12, UiKit.BONE_DIM)
		if k == 0:
			UiKit.text(self, Vector2(dx + 76, ry + 6), "empty", 13, UiKit.BONE_DIM)
			var cost: int = GameNames.SOCKET_COIN_PER_LEVEL * level
			var can: bool = sel_rune != 0 and shell.stack_count(GameNames.PLACE_BAG, sel_rune) > 0 and shell.coin() >= cost
			button("fill:%d" % s, Rect2(dx + 250, ry, 190, 28), "SET IN (%s COIN)" % GameNames.commas(cost), can and not busy, false, 12)
		else:
			UiKit.text(self, Vector2(dx + 76, ry + 6), GameNames.stack_name(k), 13, UiKit.GOLD)
			var out: int = GameNames.UNSOCKET_COIN_PER_LEVEL * level
			button("take:%d" % s, Rect2(dx + 250, ry, 190, 28), "TAKE OUT (%s COIN)" % GameNames.commas(out), shell.coin() >= out and not busy, false, 12)
	var sy: float = y + n * 34.0 + 8
	UiKit.text(self, Vector2(dx, sy), "RUNES AND CARDS YOU CARRY", 12, UiKit.BONE_DIM)
	stack_rows("rune:", _carried(), Vector2(dx, sy + 18), 440.0, 22.0, CARRY_ROWS, sel_rune, "runes")


## What in her bag fits a socket.
func _carried() -> Array[Array]:
	var rows: Array[Array] = []
	for s in shell.stacks_at(GameNames.PLACE_BAG):
		if GameNames.is_socketable(int(s[1])):
			rows.append(s)
	return rows


func _fuse(inner: Rect2) -> void:
	var x: float = inner.position.x
	var y: float = inner.position.y + 44
	UiKit.text(self, Vector2(x, y), "Three runes of a grade fuse into one of the next. The three are gone for good; grade I to II costs %d COIN, II to III %d COIN." % [GameNames.FUSE_COIN[0], GameNames.FUSE_COIN[1]], 13, UiKit.BONE_DIM)
	for stat in 6:
		var ry: float = y + 34 + stat * 46.0
		UiKit.text(self, Vector2(x, ry + 8), GameNames.STATS[stat], 15, UiKit.BONE)
		for g in 2:
			var kind: int = GameNames.rune_kind(stat, g + 1)
			var have: int = shell.stack_count(GameNames.PLACE_BAG, kind)
			var bx: float = x + 160 + g * 300.0
			UiKit.text(self, Vector2(bx, ry + 8), "%s  x%d" % [GameNames.stack_name(kind), have], 13, UiKit.GOLD if have >= GameNames.FUSE_COUNT else UiKit.BONE_DIM)
			button("fuse:%d:%d" % [stat, g + 1], Rect2(bx + 150, ry, 130, 30), "FUSE 3 > 1", have >= GameNames.FUSE_COUNT and shell.coin() >= GameNames.FUSE_COIN[g] and not busy, false, 12)
	UiKit.text(self, Vector2(x, inner.end.y - 20), last_result, 13, UiKit.GOLD)


func press_body(id: String) -> void:
	if id.begins_with("tab:"):
		tab = int(id.trim_prefix("tab:"))
		last_result = ""
	elif id.begins_with("it:"):
		sel_item = int(id.trim_prefix("it:"))
	elif id.begins_with("rune:"):
		sel_rune = int(id.trim_prefix("rune:"))
	elif id.begins_with("fill:"):
		_socket(int(id.trim_prefix("fill:")))
	elif id.begins_with("take:"):
		_unsocket(int(id.trim_prefix("take:")))
	elif id.begins_with("fuse:"):
		var p: PackedStringArray = id.split(":")
		_fuse_runes(int(p[1]), int(p[2]))


func wheel_body(dir: int) -> void:
	scroll_by("runes", dir, _carried().size(), CARRY_ROWS)


func _socket(s: int) -> void:
	var r: Dictionary = await do(GwWire.socket(shell.hero_id(), sel_item, s, sel_rune))
	done_sound(r, "card")
	if int(r["t"]) == GwWire.R_SMITH:
		last_result = "SET IN: %s (%d COIN)" % [GameNames.stack_name(sel_rune), int(r["amount"])]
		say(last_result)


func _unsocket(s: int) -> void:
	var r: Dictionary = await do(GwWire.unsocket(shell.hero_id(), sel_item, s))
	done_sound(r, "card")
	if int(r["t"]) == GwWire.R_SMITH:
		last_result = "TAKEN OUT (%d COIN)" % int(r["amount"])
		say(last_result)


func _fuse_runes(stat: int, grade: int) -> void:
	var r: Dictionary = await do(GwWire.fuse(shell.hero_id(), stat, grade))
	done_sound(r, "card")
	if int(r["t"]) == GwWire.R_SMITH:
		last_result = "FUSED: %s" % GameNames.stack_name(int(r["amount"]))
		say(last_result)
