class_name ForgePanel
extends LifePanel
## THE FURNACE (docs/realm/life.md, smithing): SMELT ore from the fields' ember veins into bars (ore and embers
## in, a bar out), then FORGE bars and a little coin into a piece of gear at the anvil. A metal and a piece each
## ask a SMITHING level. A made piece is of her own level, kept inside its metal's ten levels, UNCOMMON at least,
## RARE or EPIC more often the further her SMITHING is past the piece's gate; its lines are rolled like a drop's.
## The gateway judges and rolls every request (LifeWire.smelt, LifeWire.forge).

const TAB_NAMES: Array[String] = ["SMELT", "FORGE"]
const T_SMELT: int = 0
const T_FORGE: int = 1
const ROW_H: float = 46.0
const METAL_W: float = 248.0
const PIECE_W: float = 256.0
const RARITY_UNCOMMON: int = 1

var tab: int = T_SMELT
var metal: int = 0
var piece: int = 0
## The item the anvil last gave her (0: none yet), to show what was made.
var last_item: int = 0


func opened() -> void:
	title = "THE FURNACE"
	super()
	# Open on the best metal she carries ore or bars of.
	for t in LifeNames.metals().size():
		if shell.stack_count(GameNames.PLACE_BAG, LifeNames.ore_kind(t)) > 0 or shell.stack_count(GameNames.PLACE_BAG, LifeNames.bar_kind(t)) > 0:
			metal = t


func paint_body(inner: Rect2) -> void:
	var y: float = skill_head(inner, LifeNames.SMITHING)
	var x: float = inner.position.x
	tabs(TAB_NAMES, tab, Vector2(x, y - 2.0), 104.0)
	UiKit.text(self, Vector2(inner.end.x, y + 4.0), "%s EMBERS   %s COIN" % [GameNames.commas(shell.stack_count(GameNames.PLACE_BAG, GameNames.KIND_EMBERS)), GameNames.commas(shell.coin())], 13, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	var top: float = y + 36.0
	var lv: int = level_of(LifeNames.SMITHING)
	var metals: Array = LifeNames.metals()
	for t in metals.size():
		var m: Dictionary = metals[t]
		var r := Rect2(x, top + t * ROW_H, METAL_W, ROW_H - 4.0)
		var locked: String = "ASKS SMITHING %d" % int(m["bar_gate"]) if lv < int(m["bar_gate"]) else ""
		if tab == T_SMELT:
			var ore: int = shell.stack_count(GameNames.PLACE_BAG, LifeNames.ore_kind(t))
			recipe_row("metal:%d" % t, r, LifeNames.bar_kind(t), "%s BAR" % String(m["name"]), "SMITHING %d" % int(m["bar_gate"]), "ORE x%d" % ore if ore > 0 else "", locked, t == metal)
		else:
			var bars: int = shell.stack_count(GameNames.PLACE_BAG, LifeNames.bar_kind(t))
			recipe_row("metal:%d" % t, r, LifeNames.bar_kind(t), String(m["name"]), "GEAR OF LEVELS %d TO %d" % [t * 10 + 1, t * 10 + 10], "x%d" % bars if bars > 0 else "", locked, t == metal)
	var dx: float = x + METAL_W + 12.0
	if tab == T_SMELT:
		_smelt(Rect2(dx, top, inner.end.x - dx, inner.end.y - top - 24.0))
	else:
		_pieces(Vector2(dx, top))
		var px: float = dx + PIECE_W + 12.0
		_forge(Rect2(px, top, inner.end.x - px, inner.end.y - top - 24.0))
	result_line(inner)


static func smelt_ore() -> int:
	return int(LifeNames.tables().get("smelt_ore", 2))


func _smelt(r: Rect2) -> void:
	var m: Dictionary = LifeNames.metals()[metal]
	UiKit.frame(self, r, Color(UiKit.GOLD_DIM, 0.5), Color(0.055, 0.046, 0.055, 1.0))
	var x: float = r.position.x + 14.0
	var y: float = r.position.y + 12.0
	var lv: int = level_of(LifeNames.SMITHING)
	draw_texture_rect(UiArt.stack_icon(LifeNames.bar_kind(metal), 48), Rect2(x, y, 48, 48), false)
	UiKit.text(self, Vector2(x + 60, y + 2), "%s BAR" % String(m["name"]), 16, UiKit.BONE)
	UiKit.text(self, Vector2(x + 60, y + 26), "FOR GEAR OF LEVELS %d TO %d AT THE ANVIL" % [metal * 10 + 1, metal * 10 + 10], 12, UiKit.BONE_DIM)
	y += 64.0
	var field_name: String = GameNames.FIELDS[metal] if metal < GameNames.FIELDS.size() else "THE FIELDS"
	y += UiKit.paragraph(self, Vector2(x, y), "%s ORE comes from the ember veins of %s, to a miner of MINING %d." % [String(m["name"]), field_name, int(m["ore_gate"])], r.size.x - 28.0, 12) + 10.0
	if lv < int(m["bar_gate"]):
		UiKit.text(self, Vector2(x, y), "ASKS SMITHING %d  (YOURS IS %d)" % [int(m["bar_gate"]), lv], 13, UiKit.BAD)
		return
	UiKit.text(self, Vector2(x, y), "ONE BAR TAKES", 12, UiKit.BONE_DIM)
	y += 22.0
	var ok: bool = need_line(Vector2(x, y), LifeNames.ore_kind(metal), smelt_ore())
	ok = need_line(Vector2(x, y + 24.0), GameNames.KIND_EMBERS, int(m["embers"])) and ok
	y += 54.0
	UiKit.text(self, Vector2(x, y), "SMITHING XP FOR EACH", 12, UiKit.BONE_DIM)
	UiKit.text(self, Vector2(x + 300, y), "+%d" % int(m["xp"]), 13, UiKit.BONE, HORIZONTAL_ALIGNMENT_RIGHT)
	var can: int = _can_smelt(metal)
	var by: float = r.end.y - 46.0
	var bw: float = 140.0
	button("smelt:1", Rect2(x, by, bw, 34), "SMELT 1", ok and not busy, false, 13)
	button("smelt:5", Rect2(x + bw + 8, by, bw, 34), "SMELT 5", can >= 5 and not busy, false, 13)
	button("smelt:all", Rect2(x + 2 * (bw + 8), by, bw, 34), "ALL %d" % can if can > 0 else "ALL", can >= 1 and not busy, false, 13)


func _can_smelt(t: int) -> int:
	var m: Dictionary = LifeNames.metals()[t]
	return mini(shell.stack_count(GameNames.PLACE_BAG, LifeNames.ore_kind(t)) / maxi(1, smelt_ore()), shell.stack_count(GameNames.PLACE_BAG, GameNames.KIND_EMBERS) / maxi(1, int(m["embers"])))


## The base the anvil makes for a slot: the weapon of her class, the cut of her race (the gateway's rule).
func base_of(slot: int) -> int:
	var variant: int = int(shell.hero.get("class", 0)) % 6 if slot == 0 else int(shell.hero.get("race", 0)) % 3
	return slot * 100 + metal * 10 + variant


func item_level() -> int:
	return LifeNames.forge_level(metal, int(shell.hero.get("level", 1)))


func _pieces(at: Vector2) -> void:
	var lv: int = level_of(LifeNames.SMITHING)
	var coin: int = LifeNames.forge_coin(item_level())
	for s in GameNames.SLOTS.size():
		var r := Rect2(at.x, at.y + s * ROW_H, PIECE_W, ROW_H - 4.0)
		var id: String = "piece:%d" % s
		var gate: int = LifeNames.forge_gate(metal, s)
		var locked: bool = lv < gate
		hit(id, r)
		draw_rect(r, ROW_BG_SEL if s == piece else (ROW_BG_HOVER if hover_id == id else ROW_BG))
		draw_rect(r, UiKit.GOLD if s == piece else Color(UiKit.GOLD_DIM, 0.3), false, 1.0)
		draw_texture_rect(UiArt.item_icon(s, RARITY_UNCOMMON, 32, base_of(s)), Rect2(r.position + Vector2(6, 5), Vector2(32, 32)), false, Color(1, 1, 1, 0.4) if locked else Color.WHITE)
		UiKit.text(self, r.position + Vector2(46, 4), GameNames.base_name(base_of(s)), 14, LOCKED if locked else UiKit.BONE)
		if locked:
			UiKit.text(self, r.position + Vector2(46, 22), "ASKS SMITHING %d" % gate, 11, UiKit.BAD.darkened(0.15))
		else:
			UiKit.text(self, r.position + Vector2(46, 22), "%s   %d BARS   %s COIN" % [GameNames.SLOTS[s], LifeNames.forge_bars(s), GameNames.commas(coin)], 11, UiKit.BONE_DIM)


func _forge(r: Rect2) -> void:
	var m: Dictionary = LifeNames.metals()[metal]
	UiKit.frame(self, r, Color(UiKit.GOLD_DIM, 0.5), Color(0.055, 0.046, 0.055, 1.0))
	var x: float = r.position.x + 12.0
	var y: float = r.position.y + 10.0
	var w: float = r.size.x - 24.0
	var lv: int = level_of(LifeNames.SMITHING)
	var gate: int = LifeNames.forge_gate(metal, piece)
	var base: int = base_of(piece)
	var il: int = item_level()
	draw_texture_rect(UiArt.item_icon(piece, RARITY_UNCOMMON, 48, base), Rect2(x, y, 48, 48), false)
	UiKit.text(self, Vector2(x + 58, y + 2), GameNames.base_name(base), 15, GameNames.rarity_colour(RARITY_UNCOMMON))
	UiKit.text(self, Vector2(x + 58, y + 24), "ITEM LEVEL %d  %s" % [il, GameNames.SLOTS[piece]], 12, UiKit.BONE_DIM)
	y += 58.0
	if lv < gate:
		UiKit.text(self, Vector2(x, y), "ASKS SMITHING %d  (YOURS IS %d)" % [gate, lv], 13, UiKit.BAD)
		_last_made(x, y + 30.0, w)
		return
	var ch: Array[int] = LifeNames.forge_chances(lv - gate)
	UiKit.text(self, Vector2(x, y), "UNCOMMON %d%%" % (100 - ch[0] - ch[1]), 12, GameNames.rarity_colour(1))
	UiKit.text(self, Vector2(x + w / 2.0, y), "RARE %d%%" % ch[0], 12, GameNames.rarity_colour(2), HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.text(self, Vector2(x + w, y), "EPIC %d%%" % ch[1], 12, GameNames.rarity_colour(3) if ch[1] > 0 else LOCKED, HORIZONTAL_ALIGNMENT_RIGHT)
	y += 20.0
	# The piece just made takes the words' place (they are the same for every piece).
	var made_h: float = _last_made(x, y, w)
	y += made_h if made_h > 0.0 else UiKit.paragraph(self, Vector2(x, y), "Made at your level, kept within %s's levels %d to %d. Its lines are rolled like a drop's; better odds the more SMITHING you have past %d." % [String(m["name"]), metal * 10 + 1, metal * 10 + 10, gate], w, 11) + 8.0
	var bars: int = LifeNames.forge_bars(piece)
	var coin: int = LifeNames.forge_coin(il)
	var have_bars: int = shell.stack_count(GameNames.PLACE_BAG, LifeNames.bar_kind(metal))
	draw_texture_rect(UiArt.stack_icon(LifeNames.bar_kind(metal), 20), Rect2(x, y - 2.0, 20, 20), false)
	UiKit.text(self, Vector2(x + 26, y), "%d BARS" % bars, 13, UiKit.BONE if have_bars >= bars else UiKit.BAD)
	UiKit.text(self, Vector2(x + w, y), "YOU HAVE %d" % have_bars, 12, UiKit.BONE_DIM if have_bars >= bars else UiKit.BAD, HORIZONTAL_ALIGNMENT_RIGHT)
	y += 22.0
	draw_texture_rect(UiArt.stack_icon(GameNames.KIND_COIN, 20), Rect2(x, y - 2.0, 20, 20), false)
	UiKit.text(self, Vector2(x + 26, y), "%s COIN" % GameNames.commas(coin), 13, UiKit.BONE if shell.coin() >= coin else UiKit.BAD)
	UiKit.text(self, Vector2(x + w, y), "+%d XP" % (int(m["forge_xp"]) * bars), 12, UiKit.BONE_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	y += 28.0
	button("forge", Rect2(x, y, w, 34), "FORGE", have_bars >= bars and shell.coin() >= coin and not busy, false, 15)


## What the anvil last gave her at `(x, y)`: its name in its rarity's colour and its lines, two to a row. Returns
## the height drawn (0 when nothing has been made yet).
func _last_made(x: float, y: float, w: float) -> float:
	var it: Dictionary = shell.item_by_id(last_item) if last_item != 0 else {}
	if it.is_empty():
		return 0.0
	var lines: Array = it["lines"]
	UiKit.text(self, Vector2(x, y), "MADE: %s" % GameNames.item_name(it), 13, GameNames.rarity_colour(int(it["rarity"])))
	var n: int = mini(lines.size(), 4)
	for i in n:
		var l: Array = lines[i]
		UiKit.text(self, Vector2(x + 8.0 + (i % 2) * w / 2.0, y + 18.0 + (i / 2) * 15.0), "+%d %s" % [int(l[1]), GameNames.STATS[int(l[0])]], 12, UiKit.BONE)
	return 18.0 + ceilf(n / 2.0) * 15.0 + 8.0


func press_body(id: String) -> void:
	if id.begins_with("tab:"):
		tab = int(id.trim_prefix("tab:"))
		result = ""
	elif id.begins_with("metal:"):
		metal = int(id.trim_prefix("metal:"))
	elif id.begins_with("piece:"):
		piece = int(id.trim_prefix("piece:"))
	elif id.begins_with("smelt:"):
		var what: String = id.trim_prefix("smelt:")
		_do_smelt(_can_smelt(metal) if what == "all" else int(what))
	elif id == "forge":
		_do_forge()


func _do_smelt(n: int) -> void:
	if n <= 0:
		return
	var t: int = metal
	var r: Dictionary = await do(LifeWire.smelt(shell.hero_id(), t, n))
	done_sound(r, "smelt")
	take_made(r, "%s BAR%s" % [String((LifeNames.metals()[t] as Dictionary)["name"]), "" if n == 1 else "S"], "SMELTED", "LOST")


func _do_forge() -> void:
	var r: Dictionary = await do(LifeWire.forge(shell.hero_id(), metal, piece))
	done_sound(r, "anvil")
	if not is_instance_valid(self) or int(r["t"]) != LifeWire.R_LIFE or int(r.get("k", -1)) != LifeWire.K_FORGE:
		result = ""
		return
	last_item = int(r["item"])
	result = "MADE %s %s, ITEM LEVEL %d   +%s SMITHING XP" % [GameNames.RARITIES[clampi(int(r["rarity"]), 0, 4)], GameNames.base_name(int(r["base"])), int(r["level"]), GameNames.commas(int(r["xp"]))]
	if bool(r["mailed"]):
		result += "   YOUR BAG IS FULL: IT WAITS AT THE POST"
	result_bad = false
	learned(LifeNames.SMITHING, int(r["total"]))
