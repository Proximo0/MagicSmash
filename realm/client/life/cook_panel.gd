class_name CookPanel
extends LifePanel
## THE HEARTH (docs/realm/life.md, cooking): raw fish from her bag over the hall's fire. A fish asks a COOKING
## level; under its mastery some burn to nothing (the chance is the core's, LifeNames.cook_ok_pct); a cooked fish
## heals a share of her health from the belt. One request cooks a batch (LifeWire.cook); the gateway rolls it.

const ROW_H: float = 44.0
const COL_W: float = 250.0
const PER_COL: int = 7

var sel: int = 0


func opened() -> void:
	title = "THE HEARTH"
	super()
	# Open on the best fish she carries raw.
	for i in LifeNames.fish_rows().size():
		if shell.stack_count(GameNames.PLACE_BAG, LifeNames.raw_fish_kind(i)) > 0:
			sel = i


func paint_body(inner: Rect2) -> void:
	var y: float = skill_head(inner, LifeNames.COOKING)
	var x: float = inner.position.x
	var lv: int = level_of(LifeNames.COOKING)
	var rows: Array = LifeNames.fish_rows()
	for i in rows.size():
		var f: Dictionary = rows[i]
		var r := Rect2(x + (i / PER_COL) * (COL_W + 6.0), y + (i % PER_COL) * ROW_H, COL_W, ROW_H - 4.0)
		var have: int = shell.stack_count(GameNames.PLACE_BAG, LifeNames.raw_fish_kind(i))
		var locked: String = "ASKS COOKING %d" % int(f["gate"]) if lv < int(f["gate"]) else ""
		recipe_row("fish:%d" % i, r, LifeNames.raw_fish_kind(i), String(f["name"]), "COOKING %d   HEALS %d%%" % [int(f["gate"]), int(f["heal"])], "x%d" % have if have > 0 else "", locked, i == sel)
	_detail(Rect2(x + 2.0 * (COL_W + 6.0) + 8.0, y, inner.end.x - (x + 2.0 * (COL_W + 6.0) + 8.0), inner.end.y - y - 24.0))
	result_line(inner)


func _detail(r: Rect2) -> void:
	var f: Dictionary = LifeNames.fish(sel)
	if f.is_empty():
		return
	UiKit.frame(self, r, Color(UiKit.GOLD_DIM, 0.5), Color(0.055, 0.046, 0.055, 1.0))
	var x: float = r.position.x + 12.0
	var y: float = r.position.y + 10.0
	var lv: int = level_of(LifeNames.COOKING)
	var gate: int = int(f["gate"])
	var raw: int = LifeNames.raw_fish_kind(sel)
	var have: int = shell.stack_count(GameNames.PLACE_BAG, raw)
	draw_texture_rect(UiArt.stack_icon(LifeNames.cooked_kind(sel), 48), Rect2(x, y, 48, 48), false)
	UiKit.text(self, Vector2(x + 58, y + 2), String(f["cooked"]), 15, UiKit.BONE)
	UiKit.text(self, Vector2(x + 58, y + 24), "HEALS %d%% OF HER HEALTH" % int(f["heal"]), 12, UiKit.GOOD)
	y += 60.0
	y += UiKit.paragraph(self, Vector2(x, y), "Eaten from the belt in a field (keys 4 5 6). She carries %d of a kind; one rests %d s before the next." % [int(LifeNames.tables().get("food_carried", 4)), int(float(LifeNames.tables().get("food_rest_s", 6.0)))], r.size.x - 24.0, 12)
	y += 8.0
	UiKit.text(self, Vector2(x, y), "RAW IN YOUR BAG", 12, UiKit.BONE_DIM)
	UiKit.text(self, Vector2(r.end.x - 12, y), GameNames.commas(have), 13, UiKit.GOLD if have > 0 else UiKit.BAD, HORIZONTAL_ALIGNMENT_RIGHT)
	y += 20.0
	if lv < gate:
		UiKit.text(self, Vector2(x, y), "ASKS COOKING %d  (YOURS IS %d)" % [gate, lv], 13, UiKit.BAD)
		return
	var ok: int = LifeNames.cook_ok_pct(lv, gate)
	UiKit.text(self, Vector2(x, y), "COOKS WELL", 12, UiKit.BONE_DIM)
	UiKit.text(self, Vector2(r.end.x - 12, y), "%d IN 100" % ok, 13, UiKit.GOOD if ok >= 90 else UiKit.BONE, HORIZONTAL_ALIGNMENT_RIGHT)
	y += 18.0
	if ok < 100:
		y += UiKit.paragraph(self, Vector2(x, y), "The rest burn to nothing. Fewer burn as COOKING rises.", r.size.x - 24.0, 11) + 4.0
	UiKit.text(self, Vector2(x, y), "COOKING XP FOR EACH COOKED", 12, UiKit.BONE_DIM)
	UiKit.text(self, Vector2(r.end.x - 12, y), "+%d" % int(f["xp"]), 13, UiKit.BONE, HORIZONTAL_ALIGNMENT_RIGHT)
	var by: float = r.end.y - 44.0
	var bw: float = (r.size.x - 24.0 - 12.0) / 3.0
	button("cook:1", Rect2(x, by, bw, 34), "COOK 1", have >= 1 and not busy, false, 13)
	button("cook:5", Rect2(x + bw + 6, by, bw, 34), "COOK 5", have >= 5 and not busy, false, 13)
	button("cook:all", Rect2(x + 2 * (bw + 6), by, bw, 34), "ALL %d" % have if have > 0 else "ALL", have >= 1 and not busy, false, 13)
	if have == 0:
		UiKit.text(self, Vector2(x, by - 22.0), "None to cook: fish the river at THE JETTY.", 12, UiKit.BONE_DIM)


func press_body(id: String) -> void:
	if id.begins_with("fish:"):
		sel = int(id.trim_prefix("fish:"))
	elif id.begins_with("cook:"):
		var what: String = id.trim_prefix("cook:")
		var have: int = shell.stack_count(GameNames.PLACE_BAG, LifeNames.raw_fish_kind(sel))
		_cook(have if what == "all" else int(what))


func _cook(n: int) -> void:
	if n <= 0:
		return
	var fish: int = sel
	var r: Dictionary = await do(LifeWire.cook(shell.hero_id(), fish, n))
	done_sound(r, "sizzle")
	take_made(r, String(LifeNames.fish(fish).get("name", "FISH")), "COOKED", "BURNT")
