class_name StablePanel
extends PanelBase
## The stable (realm_core::tables::beasts, gateway `stable`): every mount and pet, each in its rarity's colour, with
## what it is and how it comes; the ones her account owns can be chosen (one mount and one pet at a time, for
## every hero of the account to choose from). At the stable master's (the village's stable) the COMMON ones are
## sold for coin; everywhere else the list only shows. The STABLE button of the bag opens it from anywhere in town.
## A mount is speed and only while she rides (X summons it standing still, X again or a skill gets her down, a
## blow throws her); a pet is only company.

const ROW_M: float = 50.0
const ROW_P: float = 46.0
const COL_W: float = 268.0
const DETAIL_X: float = 556.0
const DIM: Color = Color(0.42, 0.39, 0.36)
## Sprite px kept round a walking beast's still outline (its legs reach farther than standing).
const PIC_MARGIN: float = 3.0
## The detail's picture box: tall enough for the tallest mount (the MARSH ELK) walking at twice its size.
const DETAIL_H: float = 172.0

## At the stable master's: the COMMON beasts can be bought here.
var at_station: bool = false
## Her stable as the gateway said it ({} until it answers): owned, mount, pet, kills.
var st: Dictionary = {}
## The beast picked (the store's number).
var picked: int = 1


func opened() -> void:
	title = "THE STABLE MASTER" if at_station else "THE STABLE"
	refresh()


func refresh() -> void:
	if shell == null or not shell.has_method("hero_id"):
		return
	var r: Dictionary = await shell.act(StableWire.list(shell.hero_id()))
	if is_instance_valid(self) and int(r["t"]) == StableWire.R_STABLE:
		st = r


func owns(beast: int) -> bool:
	return (st.get("owned", []) as Array).has(beast)


func paint_body(inner: Rect2) -> void:
	var x: float = inner.position.x
	var y: float = inner.position.y - 6.0
	UiKit.text(self, Vector2(x, y), "MOUNTS", 14, UiKit.GOLD)
	UiKit.text(self, Vector2(x + COL_W + 10.0, y), "PETS", 14, UiKit.GOLD)
	var ms: Array = BeastArt.mounts()
	for i in ms.size():
		_row(ms[i], Rect2(x, y + 22.0 + i * ROW_M, COL_W, ROW_M - 4.0))
	var ps: Array = BeastArt.pets()
	for i in ps.size():
		_row(ps[i], Rect2(x + COL_W + 10.0, y + 22.0 + i * ROW_P, COL_W, ROW_P - 4.0))
	var mine: int = (st.get("owned", []) as Array).size()
	UiKit.text(self, Vector2(x, y + 22.0 + ms.size() * ROW_M + 8.0), "IN YOUR STABLE: %d OF %d" % [mine, ms.size() + ps.size()], 12, UiKit.BONE_DIM)
	UiKit.paragraph(self, Vector2(x, y + 22.0 + ms.size() * ROW_M + 30.0), "[%s] calls your mount: stand still a moment. A skill or [%s] gets you down; a blow throws you. Riding, your weapon is still." % [ShellSettings.key_label(ShellSettings.key("ride")), ShellSettings.key_label(ShellSettings.key("ride"))], COL_W - 4.0, 11)
	_detail(BeastArt.beast_row(picked), Rect2(x + DETAIL_X, y, inner.end.x - x - DETAIL_X, inner.size.y))


func _row(r: Dictionary, box: Rect2) -> void:
	var beast: int = int(r["beast"])
	var id: String = "b:%d" % beast
	hit(id, box)
	var have: bool = owns(beast)
	var used: bool = (int(st.get("mount", 0)) == int(r["id"]) and not bool(r["pet"])) or (int(st.get("pet", 0)) == int(r["id"]) and bool(r["pet"]))
	draw_rect(box, Color(0.09, 0.07, 0.08) if hover_id == id else Color(0.06, 0.05, 0.06))
	var col: Color = GameNames.rarity_colour(int(r["rarity"]), time)
	draw_rect(Rect2(box.position, Vector2(3, box.size.y)), col if have else Color(col, 0.35))
	var pic := Rect2(box.position + Vector2(6, 2), Vector2(box.size.y + 14.0, box.size.y - 4.0))
	_picture(r, pic, false, not have)
	var tx: float = pic.end.x + 8.0
	UiKit.text(self, Vector2(tx, box.position.y + 3), String(r["name"]), 13, col if have else Color(col, 0.55))
	var sub: String = GameNames.RARITIES[clampi(int(r["rarity"]), 0, GameNames.PRISMATIC)]
	if not bool(r["pet"]):
		sub += "   +%d%% SPEED" % int(r["speed"])
	UiKit.text(self, Vector2(tx, box.position.y + 20), sub, 10, UiKit.BONE_DIM if have else DIM)
	var mark: String = ("RIDING" if not bool(r["pet"]) else "WITH YOU") if used else ("OWNED" if have else "")
	if not mark.is_empty():
		UiKit.text(self, Vector2(box.end.x - 6, box.position.y + 3), mark, 10, UiKit.GOOD if used else UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(box, UiKit.GOLD if beast == picked else Color(UiKit.GOLD_DIM, 0.3), false, 1.0)


## The picked beast: walking, its words, how it comes, and what can be done with it here.
func _detail(r: Dictionary, area: Rect2) -> void:
	if r.is_empty():
		return
	var beast: int = int(r["beast"])
	var have: bool = owns(beast)
	var col: Color = GameNames.rarity_colour(int(r["rarity"]), time)
	var box := Rect2(area.position + Vector2(0, 20), Vector2(area.size.x, DETAIL_H))
	UiKit.frame(self, box, col, Color(0.04, 0.035, 0.04, 0.95))
	_picture(r, box.grow(-6), true, false)
	var y: float = box.end.y + 10.0
	UiKit.text(self, Vector2(area.position.x, y), String(r["name"]), 18, col)
	y += 24.0
	var sub: String = GameNames.RARITIES[clampi(int(r["rarity"]), 0, GameNames.PRISMATIC)] + (" PET" if bool(r["pet"]) else " MOUNT")
	if not bool(r["pet"]):
		sub += ":  +%d%% SPEED RIDDEN" % int(r["speed"])
	UiKit.text(self, Vector2(area.position.x, y), sub, 11, UiKit.BONE)
	y += 20.0
	y += UiKit.paragraph(self, Vector2(area.position.x, y), String(r["about"]), area.size.x, 12) + 8.0
	UiKit.text(self, Vector2(area.position.x, y), BeastArt.way(r), 11, UiKit.GOLD_DIM)
	y += 18.0
	if int(r["from"]) == BeastArt.FROM_BESTIARY and not have:
		UiKit.text(self, Vector2(area.position.x, y), "YOU HAVE SLAIN %s" % GameNames.commas(int(st.get("kills", 0))), 11, UiKit.BONE_DIM)
	var by: float = area.end.y - 40.0
	var pet: bool = bool(r["pet"])
	var id: int = int(r["id"])
	var used: bool = int(st.get("pet" if pet else "mount", 0)) == id
	if have:
		button("use", Rect2(area.position.x, by, 150, 32), ("PUT AWAY" if used else ("WALK WITH IT" if pet else "RIDE THIS ONE")), not busy and not st.is_empty())
	elif int(r["from"]) == BeastArt.FROM_STABLE:
		var price: int = int(r["n"])
		var can: bool = at_station and shell != null and shell.coin() >= price and not busy
		button("buy", Rect2(area.position.x, by, 200, 32), "BUY: %s COIN" % GameNames.commas(price) if at_station else "SOLD AT THE STABLE", can)


## A beast's picture fitted into `r` at a whole-number scale, cut to where it is drawn (a pet is small in its frame):
## walking in the detail, standing in a row; a beast she has not got is drawn dark.
func _picture(r: Dictionary, box: Rect2, walking: bool, dark: bool) -> void:
	var e: Dictionary = BeastArt.entry(("pet_" if bool(r["pet"]) else "mount_") + String(r["art"]))
	if e.is_empty():
		return
	var tex: Texture2D = e["tex"] if walking else e["still"]
	var n: int = int(e["n"]) if walking else 1
	var fw: float = float(tex.get_width()) / float(n)
	var used: Rect2 = _used(e).grow(PIC_MARGIN if walking else 0.0).intersection(Rect2(0, 0, fw, tex.get_height()))
	# A whole-number scale where it fits; a picture bigger than its box at 1x (a mount in a list row) is shrunk to
	# fit rather than drawn over the rows round it (15 Dec playtest: ears and hooves crossed the row frames).
	var fit: float = minf(box.size.x / used.size.x, box.size.y / used.size.y)
	var s: float = floorf(fit) if fit >= 1.0 else fit
	var f: int = BeastArt.frame_at(e, time, true) if walking else 0
	var sz: Vector2 = used.size * s
	var tint: Color = Color(0.16, 0.14, 0.16, 0.9) if dark else Color.WHITE
	draw_texture_rect_region(tex, Rect2((box.get_center() - sz / 2.0).round(), sz), Rect2(Vector2(fw * f, 0) + used.position, used.size), tint)


## Where the beast's still picture has pixels (cached in its entry).
func _used(e: Dictionary) -> Rect2:
	if not e.has("used"):
		var img: Image = (e["still"] as Texture2D).get_image()
		e["used"] = Rect2(img.get_used_rect()) if img != null and img.get_used_rect().has_area() else Rect2(0, 0, (e["still"] as Texture2D).get_width(), (e["still"] as Texture2D).get_height())
	return e["used"]


func press_body(id: String) -> void:
	if id.begins_with("b:"):
		picked = int(id.trim_prefix("b:"))
	elif id == "use":
		var r: Dictionary = BeastArt.beast_row(picked)
		var pet: bool = bool(r["pet"])
		var on: bool = int(st.get("pet" if pet else "mount", 0)) == int(r["id"])
		var m: int = int(st.get("mount", 0))
		var p: int = int(st.get("pet", 0))
		if pet:
			p = 0 if on else int(r["id"])
		else:
			m = 0 if on else int(r["id"])
		var got: Dictionary = await do(StableWire.choose(shell.hero_id(), m, p))
		if is_instance_valid(self) and int(got["t"]) == StableWire.R_STABLE:
			st = got
	elif id == "buy":
		var r2: Dictionary = BeastArt.beast_row(picked)
		var got2: Dictionary = await do(StableWire.buy(shell.hero_id(), picked), "%s IS IN YOUR STABLE" % String(r2["name"]))
		if is_instance_valid(self) and int(got2["t"]) == StableWire.R_STABLE:
			st = got2
