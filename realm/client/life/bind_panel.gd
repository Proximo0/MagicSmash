class_name BindPanel
extends LifePanel
## THE BINDING STONE (docs/realm/life.md, runecraft): the essence of the dead, drawn from the cairns of the fields,
## is bound with embers into a rune: a bone tablet she breaks from the belt in a field. A rune asks a RUNECRAFT
## level. One request binds a batch (LifeWire.bind); the gateway takes the essence and the embers.

const ROW_H: float = 66.0
const LIST_W: float = 400.0

var sel: int = 0


func opened() -> void:
	title = "THE BINDING STONE"
	super()


func paint_body(inner: Rect2) -> void:
	var y: float = skill_head(inner, LifeNames.RUNECRAFT)
	var x: float = inner.position.x
	var lv: int = level_of(LifeNames.RUNECRAFT)
	var rows: Array = LifeNames.bound_rows()
	for i in rows.size():
		var b: Dictionary = rows[i]
		var r := Rect2(x, y + i * ROW_H, LIST_W, ROW_H - 6.0)
		var have: int = shell.stack_count(GameNames.PLACE_BAG, LifeNames.bound_kind(i))
		var locked: String = "ASKS RUNECRAFT %d" % int(b["gate"]) if lv < int(b["gate"]) else ""
		recipe_row("rune:%d" % i, r, LifeNames.bound_kind(i), String(b["name"]), String(b["note"]).to_upper(), "x%d" % have if have > 0 else "", locked, i == sel)
	var ey: float = y + rows.size() * ROW_H + 4.0
	draw_texture_rect(UiArt.stack_icon(LifeNames.essence_kind(), 20), Rect2(x, ey - 2.0, 20, 20), false)
	UiKit.text(self, Vector2(x + 26, ey), "%s ESSENCE OF THE DEAD   %s EMBERS" % [GameNames.commas(shell.stack_count(GameNames.PLACE_BAG, LifeNames.essence_kind())), GameNames.commas(shell.stack_count(GameNames.PLACE_BAG, GameNames.KIND_EMBERS))], 13, UiKit.GOLD)
	UiKit.text(self, Vector2(x, ey + 22.0), "Essence is drawn from the bone cairns out in the fields.", 11, UiKit.BONE_DIM)
	_detail(Rect2(x + LIST_W + 14.0, y, inner.end.x - (x + LIST_W + 14.0), inner.end.y - y - 24.0))
	result_line(inner)


func _detail(r: Rect2) -> void:
	var rows: Array = LifeNames.bound_rows()
	if sel < 0 or sel >= rows.size():
		return
	var b: Dictionary = rows[sel]
	UiKit.frame(self, r, Color(UiKit.GOLD_DIM, 0.5), Color(0.055, 0.046, 0.055, 1.0))
	var x: float = r.position.x + 12.0
	var y: float = r.position.y + 10.0
	var lv: int = level_of(LifeNames.RUNECRAFT)
	var gate: int = int(b["gate"])
	draw_texture_rect(UiArt.stack_icon(LifeNames.bound_kind(sel), 48), Rect2(x, y, 48, 48), false)
	UiKit.text(self, Vector2(x + 58, y + 2), String(b["name"]), 16, UiKit.BONE)
	UiKit.text(self, Vector2(x + 58, y + 26), String(b["note"]).to_upper(), 12, UiKit.GOOD)
	y += 62.0
	var rest: int = int(float(b["rest_s"]))
	var carry: String = "Broken from the belt in a field (keys 4 5 6). She carries %d." % int(b["carried"])
	if rest > 0:
		carry += " One rests %d s before the next." % rest
	y += UiKit.paragraph(self, Vector2(x, y), carry, r.size.x - 24.0, 12) + 10.0
	if lv < gate:
		UiKit.text(self, Vector2(x, y), "ASKS RUNECRAFT %d  (YOURS IS %d)" % [gate, lv], 13, UiKit.BAD)
		return
	UiKit.text(self, Vector2(x, y), "ONE RUNE TAKES", 12, UiKit.BONE_DIM)
	y += 22.0
	var essence: int = int(b["essence"])
	var embers: int = int(b["embers"])
	var ok: bool = need_line(Vector2(x, y), LifeNames.essence_kind(), essence)
	ok = need_line(Vector2(x, y + 24.0), GameNames.KIND_EMBERS, embers) and ok
	y += 54.0
	UiKit.text(self, Vector2(x, y), "RUNECRAFT XP FOR EACH", 12, UiKit.BONE_DIM)
	UiKit.text(self, Vector2(x + 300, y), "+%d" % int(b["xp"]), 13, UiKit.BONE, HORIZONTAL_ALIGNMENT_RIGHT)
	var can: int = _can_make(sel)
	var by: float = r.end.y - 44.0
	var bw: float = (r.size.x - 24.0 - 12.0) / 3.0
	button("bind:1", Rect2(x, by, bw, 34), "BIND 1", ok and not busy, false, 13)
	button("bind:5", Rect2(x + bw + 6, by, bw, 34), "BIND 5", can >= 5 and not busy, false, 13)
	button("bind:all", Rect2(x + 2 * (bw + 6), by, bw, 34), "ALL %d" % can if can > 0 else "ALL", can >= 1 and not busy, false, 13)


## How many of rune `row` her bag's essence and embers would bind.
func _can_make(row: int) -> int:
	var b: Dictionary = LifeNames.bound_rows()[row]
	return mini(shell.stack_count(GameNames.PLACE_BAG, LifeNames.essence_kind()) / maxi(1, int(b["essence"])), shell.stack_count(GameNames.PLACE_BAG, GameNames.KIND_EMBERS) / maxi(1, int(b["embers"])))


func press_body(id: String) -> void:
	if id.begins_with("rune:"):
		sel = int(id.trim_prefix("rune:"))
	elif id.begins_with("bind:"):
		var what: String = id.trim_prefix("bind:")
		_bind(_can_make(sel) if what == "all" else int(what))


func _bind(n: int) -> void:
	if n <= 0:
		return
	var row: int = sel
	var r: Dictionary = await do(LifeWire.bind(shell.hero_id(), row, n))
	done_sound(r, "bind")
	take_made(r, String((LifeNames.bound_rows()[row] as Dictionary).get("name", "RUNE")), "BOUND", "LOST")
