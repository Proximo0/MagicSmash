class_name LifeNames
extends RefCounted
## The life skills' names and numbers for the screens (rules 6, life skills), read once from the core's own tables
## through `RealmLink.life_tables()`: fish, metals, the forge, bound runes. Nothing here is a second copy of a
## number; the server judges every request whatever these say.
##
## Skills by index: 0 MINING, 1 HARVESTING, 2 HERBLORE, 3 FISHING, 4 RUNECRAFT, 5 COOKING, 6 SMITHING.

const MINING: int = 0
const FISHING: int = 3
const RUNECRAFT: int = 4
const COOKING: int = 5
const SMITHING: int = 6
## What each skill is for, as its panel's line.
const SKILL_NOTES: Array[String] = [
	"Mine ember veins for embers, and a field's ore once your level allows",
	"Cut seams for each field's own material, used to furnish a house",
	"Pick nightshade to brew healing draughts",
	"Fish the village river and the ponds in the glades",
	"Gather essence at bone cairns and bind it into runes at the stone",
	"Cook raw fish at the hearth: cooked fish heals from the belt",
	"Smelt ore into bars at the furnace, then forge gear at the anvil"]
const SKILL_COLOURS: Array[Color] = [Color(1.0, 0.55, 0.2), Color(0.78, 0.7, 0.55), Color(0.62, 0.4, 0.85), Color(0.5, 0.8, 0.95),
	Color(0.75, 0.68, 0.95), Color(0.95, 0.7, 0.4), Color(0.8, 0.82, 0.86)]

static var _t: Dictionary = {}


## The tables (see godot/src/life.rs for every key).
static func tables() -> Dictionary:
	if _t.is_empty():
		_t = RealmLink.life_tables()
	return _t


static func skill_name(skill: int) -> String:
	var names: PackedStringArray = tables().get("skills", PackedStringArray())
	return names[skill] if skill >= 0 and skill < names.size() else "SKILL %d" % skill


static func fish_rows() -> Array:
	return tables().get("fish", [])


static func fish(i: int) -> Dictionary:
	var rows: Array = fish_rows()
	return rows[i] if i >= 0 and i < rows.size() else {}


static func metals() -> Array:
	return tables().get("metals", [])


static func bound_rows() -> Array:
	return tables().get("bound", [])


## The FISHING level a field's ponds ask.
static func fish_gate(field: int) -> int:
	var gates: PackedInt64Array = tables().get("fish_gates", PackedInt64Array())
	return int(gates[field]) if field >= 0 and field < gates.size() else 1


## The level `xp` is worth (1 to 99), and the XP `level` needs: the core's curve.
static func level(xp: int) -> int:
	return RealmLink.life_level(xp)


static func xp_to_reach(lv: int) -> int:
	return RealmLink.life_xp_to_reach(lv)


## How far `xp` is into its level, 0..1 (1 at the top level).
static func level_part(xp: int) -> float:
	var lv: int = level(xp)
	if lv >= int(tables().get("level_max", 99)):
		return 1.0
	var lo: int = xp_to_reach(lv)
	var hi: int = xp_to_reach(lv + 1)
	return clampf(float(xp - lo) / float(maxi(1, hi - lo)), 0.0, 1.0)


# ---- stack kinds (store: potion 100 + p, material 1000 + m)
static func raw_fish_kind(i: int) -> int:
	return 1000 + int(tables().get("mat_fish", 100)) + i


static func cooked_kind(i: int) -> int:
	return 100 + int(tables().get("food_base", 8)) + i


static func ore_kind(tier: int) -> int:
	return 1000 + int(tables().get("mat_ore", 120)) + tier


static func bar_kind(tier: int) -> int:
	return 1000 + int(tables().get("mat_bar", 130)) + tier


static func essence_kind() -> int:
	return 1000 + int(tables().get("mat_essence", 140))


static func bound_kind(row: int) -> int:
	return 100 + int(tables().get("bound_base", 24)) + row


## What a stack of the life skills is called, or "" when `kind` is none of theirs (GameNames.stack_name asks first).
static func stack_name(kind: int) -> String:
	var t: Dictionary = tables()
	if kind >= 100 and kind < 200:
		var p: int = kind - 100
		if p >= int(t.get("food_base", 8)) and p < int(t.get("food_base", 8)) + fish_rows().size():
			return String(fish(p - int(t.get("food_base", 8))).get("cooked", ""))
		if p >= int(t.get("bound_base", 24)) and p < int(t.get("bound_base", 24)) + bound_rows().size():
			return String((bound_rows()[p - int(t.get("bound_base", 24))] as Dictionary).get("name", ""))
		return ""
	if kind < 1000 or kind >= 2000:
		return ""
	var m: int = kind - 1000
	var mf: int = int(t.get("mat_fish", 100))
	if m >= mf and m < mf + fish_rows().size():
		return "RAW " + String(fish(m - mf).get("name", ""))
	var mo: int = int(t.get("mat_ore", 120))
	if m >= mo and m < mo + metals().size():
		return String((metals()[m - mo] as Dictionary).get("name", "")) + " ORE"
	var mb: int = int(t.get("mat_bar", 130))
	if m >= mb and m < mb + metals().size():
		return String((metals()[m - mb] as Dictionary).get("name", "")) + " BAR"
	if m == int(t.get("mat_essence", 140)):
		return "ESSENCE OF THE DEAD"
	return ""


## The picture a life stack wears: "fish_3", "cooked_3", "ore_0", "bar_0", "essence", "bound_1" (the files are
## art/ui_stack_<name>.png, drawn by tools/char3d/life_icons.py), or "" when `kind` is none of theirs.
static func icon_name(kind: int) -> String:
	var t: Dictionary = tables()
	if kind >= 100 and kind < 200:
		var p: int = kind - 100
		var fb: int = int(t.get("food_base", 8))
		var bb: int = int(t.get("bound_base", 24))
		if p >= fb and p < fb + fish_rows().size():
			return "cooked_%d" % (p - fb)
		if p >= bb and p < bb + bound_rows().size():
			return "bound_%d" % (p - bb)
		return ""
	if kind < 1000 or kind >= 2000:
		return ""
	var m: int = kind - 1000
	var mf: int = int(t.get("mat_fish", 100))
	if m >= mf and m < mf + fish_rows().size():
		return "fish_%d" % (m - mf)
	var mo: int = int(t.get("mat_ore", 120))
	if m >= mo and m < mo + metals().size():
		return "ore_%d" % (m - mo)
	var mb: int = int(t.get("mat_bar", 130))
	if m >= mb and m < mb + metals().size():
		return "bar_%d" % (m - mb)
	if m == int(t.get("mat_essence", 140)):
		return "essence"
	return ""


## What a belt good does (a potion, a cooked fish, a bound rune), from the core's own row.
static func belt_note(potion: int) -> String:
	return String(RealmLink.potion_info(potion).get("note", ""))


## What the merchant pays for one of a life stack (0: he does not buy it): the core's `life_sell`, a cooked fish
## twice its raw fish (gateway prices.rs COOKED_SELL_MUL).
static func sell_price(kind: int) -> int:
	var t: Dictionary = tables()
	if kind >= 100 and kind < 200:
		var f: int = kind - 100 - int(t.get("food_base", 8))
		return int(fish(f).get("sell", 0)) * 2 if f >= 0 and f < fish_rows().size() else 0
	var m: int = kind - 1000
	var mf: int = int(t.get("mat_fish", 100))
	if m >= mf and m < mf + fish_rows().size():
		return int(fish(m - mf).get("sell", 0))
	var mo: int = int(t.get("mat_ore", 120))
	if m >= mo and m < mo + metals().size():
		return int((metals()[m - mo] as Dictionary).get("ore_sell", 0))
	var mb: int = int(t.get("mat_bar", 130))
	if m >= mb and m < mb + metals().size():
		return int((metals()[m - mb] as Dictionary).get("bar_sell", 0))
	if m == int(t.get("mat_essence", 140)):
		return int(t.get("essence_sell", 0))
	return 0


## The chance (percent) a fish with `gate` comes off the fire cooked at COOKING `lv` (core `cook_ok_pct`).
static func cook_ok_pct(lv: int, gate: int) -> int:
	var t: Dictionary = tables()
	return mini(100, int(t.get("cook_ok_pct", 55)) + maxi(0, lv - gate) * int(t.get("cook_ok_step_halves", 3)) / 2)


## The forge (core `forge_gate`, `forge_level`, `forge_coin`, `forge_chances`).
static func forge_gate(tier: int, slot: int) -> int:
	var gates: PackedInt64Array = tables().get("forge_slot_gate", PackedInt64Array())
	return int((metals()[tier] as Dictionary).get("bar_gate", 1)) + (int(gates[slot]) if slot < gates.size() else 0)


static func forge_bars(slot: int) -> int:
	var bars: PackedInt64Array = tables().get("forge_bars", PackedInt64Array())
	return int(bars[slot]) if slot >= 0 and slot < bars.size() else 0


static func forge_level(tier: int, class_level: int) -> int:
	return clampi(class_level, tier * 10 + 1, tier * 10 + 10)


static func forge_coin(item_level: int) -> int:
	var t: Dictionary = tables()
	return int(t.get("forge_coin_base", 7)) + int(t.get("forge_coin_per_level", 4)) * item_level


## [rare percent, epic percent] for a piece made `over` SMITHING levels past its gate.
static func forge_chances(over: int) -> Array[int]:
	var t: Dictionary = tables()
	var rare: int = mini(int(t.get("forge_rare_max", 60)), int(t.get("forge_rare_pct", 10)) + int(t.get("forge_rare_step", 2)) * over)
	var epic: int = 0
	if over > int(t.get("forge_epic_from", 20)):
		epic = mini(int(t.get("forge_epic_max", 10)), (over - int(t.get("forge_epic_from", 20))) / maxi(1, int(t.get("forge_epic_every", 2))))
	return [rare, epic]
