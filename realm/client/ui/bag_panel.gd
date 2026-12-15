class_name BagPanel
extends PanelBase
## The bag: 40 slots, her stacks, and what she wears (six slots). Click an item to see it; EQUIP wears it (a worn
## item of that slot goes back to the bag first), an unequip button takes a worn one off. A hero wears gear up to
## her class level. Every item shows its sockets (a gem in its colour, an empty one hollow); the mouse on an item or
## on a gem says what it adds.

var sel_item: int = 0
var last_result: String = ""


func opened() -> void:
	title = "THE BAG"
	shell.refresh_inventory()


func paint_body(inner: Rect2) -> void:
	var x: float = inner.position.x
	var y: float = inner.position.y - 8
	UiKit.text(self, Vector2(x, y), "BAG  %d / %d" % [shell.items_at(GameNames.PLACE_BAG).size(), GameNames.BAG_SLOTS], 14, UiKit.GOLD)
	# The stable's tab: her mounts and pets.
	# Left of the title's flourish (15 Dec playtest: at x + 236 it sat on the ornament).
	button("stable", Rect2(x + 150, y - 5, 98, 24), "STABLE", not busy, false, 12)
	item_grid("it:", shell.items_at(GameNames.PLACE_BAG), Vector2(x, y + 22), 8, 5, 42.0, sel_item)
	var rows: Array[Array] = shell.stacks_at(GameNames.PLACE_BAG)
	stack_rows("stk:", rows, Vector2(x, y + 22 + 5 * 42.0 + 10), 334.0, 22.0, 6, -1, "stacks")
	# What she wears.
	var wx: float = x + 370
	# At the column's right end: the title's rule runs over its left.
	UiKit.text(self, Vector2(wx + 450, y), "WORN", 14, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	var worn: Dictionary = {}
	for it in shell.items_at(GameNames.PLACE_WORN):
		worn[int(it["slot"])] = it
	for s in 6:
		var r := Rect2(wx, y + 22 + s * 40.0, 450, 36)
		draw_rect(r, Color(0.065, 0.055, 0.065))
		draw_rect(r, Color(UiKit.GOLD_DIM, 0.35), false, 1.0)
		UiKit.text(self, r.position + Vector2(8, 9), GameNames.SLOTS[s], 11, UiKit.BONE_DIM)
		if worn.has(s):
			var it: Dictionary = worn[s]
			hit("wornit:%d" % int(it["id"]), Rect2(r.position + Vector2(70, 0), Vector2(250, 36)))
			UiArt.draw_icon(self, UiArt.item_icon(s, int(it["rarity"]), 32, int(it.get("base", -1))), Rect2(r.position + Vector2(70, 2), Vector2(32, 32)))
			if int(it["rarity"]) >= GameNames.PRISMATIC:
				draw_rect(Rect2(r.position + Vector2(70, 2), Vector2(32, 32)), GameNames.prismatic_colour(time), false, 1.0)
			UiKit.item_title(self, r.position + Vector2(108, 3), it, 13, time)
			# Her sockets under the name: what is set in each, by its colour.
			socket_pips(it, r.position + Vector2(113, 27), 3.0, 9.0)
			if int(it.get("sockets", 0)) == 0:
				UiKit.text(self, r.position + Vector2(108, 20), "NO SOCKETS", 10, Color(0.4, 0.38, 0.34))
			button("off:%d" % int(it["id"]), Rect2(r.end.x - 90, r.position.y + 4, 84, 28), "TAKE OFF", not busy, false, 11)
		else:
			var ghost := Rect2(r.position + Vector2(70, 2), Vector2(32, 32))
			draw_rect(ghost, Color(0.045, 0.038, 0.045))
			draw_rect(ghost, Color(UiKit.GOLD_DIM, 0.3), false, 1.0)
			UiArt.draw_icon(self, UiArt.named_icon("slot_" + GameNames.SLOTS[s].to_lower()), ghost)
			UiKit.text(self, r.position + Vector2(108, 9), "NOTHING WORN", 12, Color(0.45, 0.42, 0.38))
	var it2: Dictionary = shell.item_by_id(sel_item)
	var by: float = y + 22 + 6 * 40.0 + 6
	if not it2.is_empty() and int(it2["place"]) == GameNames.PLACE_BAG:
		var lvl: int = int(shell.hero.get("level", 1))
		UiKit.item_title(self, Vector2(wx, by), it2, 14, time)
		var ok: bool = int(it2["level"]) <= lvl
		button("equip", Rect2(wx + 290, by - 4, 160, 30), "WEAR IT" if ok else "LEVEL %d NEEDED" % int(it2["level"]), ok and not busy, false, 12)
	UiKit.text(self, Vector2(x, inner.end.y - 14), last_result, 12, UiKit.GOLD)


func press_body(id: String) -> void:
	if id.begins_with("it:"):
		sel_item = int(id.trim_prefix("it:"))
	elif id.begins_with("off:"):
		var item: int = int(id.trim_prefix("off:"))
		var r: Dictionary = await do(GwWire.hero_item(GwWire.T_UNEQUIP, shell.hero_id(), item), "TAKEN OFF")
		if int(r["t"]) == GwWire.R_OK:
			last_result = "TAKEN OFF"
	elif id == "equip":
		await equip(sel_item)
	elif id == "stable":
		if shell.panel_of("StablePanel") == null:
			shell.open_panel(StablePanel.new())


func wheel_body(dir: int) -> void:
	scroll_by("stacks", dir, shell.stacks_at(GameNames.PLACE_BAG).size(), 6)


## Wears an item from the bag; the one already in that slot goes to the bag first.
func equip(item: int) -> Dictionary:
	var it: Dictionary = shell.item_by_id(item)
	if it.is_empty():
		return {}
	for w in shell.items_at(GameNames.PLACE_WORN):
		if int(w["slot"]) == int(it["gear_slot"]):
			var off: Dictionary = await do(GwWire.hero_item(GwWire.T_UNEQUIP, shell.hero_id(), int(w["id"])))
			if int(off["t"]) != GwWire.R_OK:
				return off
	var r: Dictionary = await do(GwWire.hero_item(GwWire.T_EQUIP, shell.hero_id(), item), "WORN: " + GameNames.item_name(it))
	if int(r["t"]) == GwWire.R_OK:
		last_result = "WORN: " + GameNames.item_name(it)
		sel_item = 0
	return r
