class_name SmithPanel
extends PanelBase
## The smith: SALVAGE an item for embers, UPGRADE it a step (+1 to +10, +3% to its lines a step; a failed step above
## +5 costs the embers, never the item) and REROLL its lines. Sockets are the jeweller's (JewellerPanel). The prices
## are the loot crate's (GameNames); the gateway charges. Works on what is in her bag: take gear off first.

const TAB_NAMES: Array[String] = ["SALVAGE", "UPGRADE", "REROLL"]
const T_SALVAGE: int = 0
const T_UPGRADE: int = 1
const T_REROLL: int = 2

var tab: int = T_SALVAGE
var sel_item: int = 0
var last_result: String = ""


func opened() -> void:
	title = "THE SMITH"


func paint_body(inner: Rect2) -> void:
	var x: float = inner.position.x
	var y: float = inner.position.y
	tabs(TAB_NAMES, tab, Vector2(x, y - 4), 104.0)
	UiKit.text(self, Vector2(inner.end.x, y), "%s EMBERS   %s COIN" % [GameNames.commas(shell.stack_count(GameNames.PLACE_BAG, GameNames.KIND_EMBERS)), GameNames.commas(shell.coin())], 13, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	UiKit.text(self, Vector2(x, y + 40), "YOUR BAG", 13, UiKit.BONE_DIM)
	item_grid("it:", shell.items_at(GameNames.PLACE_BAG), Vector2(x, y + 62), 8, 5, 38.0, sel_item)
	UiKit.text(self, Vector2(x, y + 62 + 5 * 38 + 6), "Worn gear is not shown: take it off first.", 11, UiKit.BONE_DIM)
	var it: Dictionary = shell.item_by_id(sel_item)
	if it.is_empty() or int(it["place"]) != GameNames.PLACE_BAG:
		sel_item = 0
		UiKit.text(self, Vector2(x + 340, y + 70), "CHOOSE AN ITEM", 16, UiKit.BONE_DIM)
		UiKit.text(self, Vector2(x + 340, y + 100), last_result, 13, UiKit.GOLD)
		return
	var dx: float = x + 340
	UiKit.text(self, Vector2(dx, y + 40), GameNames.item_name(it), 18, GameNames.rarity_colour(int(it["rarity"])))
	UiKit.text(self, Vector2(dx, y + 64), "ITEM LEVEL %d  %s  %s" % [int(it["level"]), GameNames.RARITIES[int(it["rarity"])], GameNames.SLOTS[int(it["gear_slot"])]], 12, UiKit.BONE_DIM)
	var ly: float = y + 86
	for l in it["lines"]:
		UiKit.text(self, Vector2(dx, ly), "+%d %s" % [int(l[1]) * (100 + 3 * int(it["plus"])) / 100, GameNames.STATS[int(l[0])]], 13, UiKit.BONE)
		ly += 18
	var embers: int = shell.stack_count(GameNames.PLACE_BAG, GameNames.KIND_EMBERS)
	var coin: int = shell.coin()
	var uy: float = y + 190
	match tab:
		T_SALVAGE:
			UiKit.text(self, Vector2(dx, uy), "Breaks it into %d EMBERS (runes and cards in it come out first)." % GameNames.salvage_embers(it), 13, UiKit.BONE)
			button("do", Rect2(dx, uy + 34, 180, 36), "SALVAGE", not busy, false, 16)
		T_UPGRADE:
			var c: Array = GameNames.upgrade_cost(it)
			if c.is_empty():
				UiKit.text(self, Vector2(dx, uy), "Already +10.", 14, UiKit.GOLD)
			else:
				var plus: int = int(it["plus"])
				UiKit.text(self, Vector2(dx, uy), "+%d to +%d" % [plus, plus + 1], 15, UiKit.GOLD)
				UiKit.text(self, Vector2(dx, uy + 24), "COSTS %d EMBERS AND %s COIN" % [int(c[0]), GameNames.commas(int(c[1]))], 13, UiKit.BONE if (embers >= int(c[0]) and coin >= int(c[1])) else UiKit.BAD)
				UiKit.text(self, Vector2(dx, uy + 44), "CHANCE %d%%%s" % [GameNames.upgrade_chance(it), "" if GameNames.upgrade_chance(it) == 100 else "  (A failure costs the embers, not the item.)"], 12, UiKit.BONE_DIM)
				button("do", Rect2(dx, uy + 70, 180, 36), "UPGRADE", not busy and embers >= int(c[0]) and coin >= int(c[1]), false, 16)
		T_REROLL:
			var c2: Array = GameNames.reroll_cost(it)
			UiKit.text(self, Vector2(dx, uy), "New lines, the same kind of item.", 13, UiKit.BONE)
			UiKit.text(self, Vector2(dx, uy + 24), "COSTS %d EMBERS AND %s COIN" % [int(c2[0]), GameNames.commas(int(c2[1]))], 13, UiKit.BONE if (embers >= int(c2[0]) and coin >= int(c2[1])) else UiKit.BAD)
			button("do", Rect2(dx, uy + 54, 180, 36), "REROLL", not busy and embers >= int(c2[0]) and coin >= int(c2[1]), false, 16)
	UiKit.text(self, Vector2(dx, inner.end.y - 20), last_result, 13, UiKit.GOLD)


func press_body(id: String) -> void:
	if id.begins_with("tab:"):
		tab = int(id.trim_prefix("tab:"))
		last_result = ""
	elif id.begins_with("it:"):
		sel_item = int(id.trim_prefix("it:"))
	elif id == "do":
		_do_step()


func _do_step() -> void:
	var hero: int = shell.hero_id()
	var it: Dictionary = shell.item_by_id(sel_item)
	if it.is_empty():
		return
	var name: String = GameNames.item_name(it)
	var req: Array = []
	match tab:
		T_SALVAGE:
			req = GwWire.hero_item(GwWire.T_SALVAGE, hero, sel_item)
		T_UPGRADE:
			req = GwWire.hero_item(GwWire.T_UPGRADE, hero, sel_item)
		T_REROLL:
			req = GwWire.hero_item(GwWire.T_REROLL, hero, sel_item)
	var r: Dictionary = await do(req)
	done_sound(r, "anvil")
	if int(r["t"]) != GwWire.R_SMITH:
		return
	match tab:
		T_SALVAGE:
			last_result = "%s BROKEN: %d EMBERS" % [name, int(r["amount"])]
			sel_item = 0
		T_UPGRADE:
			sel_item = int(r["item"])
			last_result = ("%s IS NOW +%d" % [name, int(r["plus"])]) if bool(r["success"]) else "THE STEP FAILED: %d EMBERS LOST" % int(r["amount"])
		T_REROLL:
			sel_item = int(r["item"])
			last_result = "%s HAS NEW LINES" % name
	say(last_result, tab == T_UPGRADE and not bool(r["success"]))
