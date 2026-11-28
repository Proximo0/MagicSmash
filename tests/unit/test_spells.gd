extends TestCase
## Spells: spell weapon stats and evolutions (game/logic/spells.gd), and how they line up with Upgrades.


func test_one_stat_row_and_evolution_per_spell() -> void:
	assert_eq(Spells.COUNT, World.SP_BLADES + 1)
	assert_eq(Spells.STATS.size(), Spells.COUNT)
	assert_eq(Spells.EVOS.size(), Spells.COUNT)


func test_levels_get_stronger() -> void:
	for sp: int in range(Spells.COUNT):
		for key: String in ["cd", "dmg", "n"]:
			assert_eq((Spells.STATS[sp][key] as Array).size(), Spells.MAX_LEVEL, "%s %s" % [Spells.spell_name(sp), key])
		for lv: int in range(2, Spells.MAX_LEVEL + 1):
			assert_true(Spells.cooldown(sp, lv, 0) <= Spells.cooldown(sp, lv - 1, 0), "%s cd rises at %d" % [Spells.spell_name(sp), lv])
			assert_true(Spells.damage(sp, lv, 0) >= Spells.damage(sp, lv - 1, 0), "%s dmg drops at %d" % [Spells.spell_name(sp), lv])
			assert_true(Spells.count(sp, lv, 0) >= Spells.count(sp, lv - 1, 0), "%s count drops at %d" % [Spells.spell_name(sp), lv])


## Every evolution, of either id, beats its spell's level 5 on worth a second (_worth). A second evolution is checked
## once its row is built (off Upgrades.UNBUILT, as every one is now: LODESTAR's worth is in _extra_worth, DIES IRAE's in
## _hits); a first evolution is checked built or not, as it always was.
func test_evolution_beats_max_level() -> void:
	var checked := 0
	for sp: int in range(Spells.COUNT):
		var top := _worth(sp, Spells.MAX_LEVEL, 0)
		for evo: int in range(1, Spells.evolutions(sp) + 1):
			if evo > 1 and Upgrades.UNBUILT.has(Upgrades.evo_entry(sp, evo)):
				continue
			var worth := _worth(sp, 0, evo)
			assert_true(worth > top, "%s %.1f dps-ish is not above %s's level 5 %.1f" % [str(Spells.evo_row(sp, evo)["name"]),
				worth, Spells.spell_name(sp), top])
			checked += 1
	assert_true(checked >= 11, "only %d evolutions checked" % checked)


## The share of LODESTAR's bolts that land on an elite or a boss, for the paper worth.
const LODESTAR_BIG_SHARE := 0.25


## What `sp` deals a second on paper at `lv` (or as evolution `evo`): damage x count / cooldown, plus the worth its
## evolution's row adds beyond its casts (_extra_worth).
static func _worth(sp: int, lv: int, evo: int) -> float:
	return Spells.damage(sp, lv, evo) * _hits(sp, lv, evo) / Spells.cooldown(sp, lv, evo) + _extra_worth(sp, evo)


## The damage multiples a cast of `sp` deals: its count, except a chain, whose jumps each keep `falloff` of the one
## before (DIES IRAE keeps all of it, the others CHAIN_FALLOFF).
static func _hits(sp: int, lv: int, evo: int) -> float:
	var n := Spells.count(sp, lv, evo)
	if Spells.cast_kind(sp) != "chain":
		return float(n)
	var keep := Spells.evo_value(sp, "falloff", evo, Spells.CHAIN_FALLOFF)
	var sum := 0.0
	for i: int in range(n):
		sum += pow(keep, i)
	return sum


## The worth a second an evolution's row adds that damage x count / cooldown does not see: GREEK FIRE's patches (n a
## cast, each burning patch_dmg every patch_tick for patch_life on a foe standing in it) and WINTER VEIL's mist
## (veil_dmg every veil_tick on each foe inside), and LODESTAR's big_mul (its damage again for each time an elite or a
## boss, which a hunting bolt finds, takes it: a LODESTAR_BIG_SHARE of the casts); 0 for every other row. A second evolution built later adds its keys.
static func _extra_worth(sp: int, evo: int) -> float:
	var row := Spells.evo_row(sp, evo)
	if row.has("patch_dmg"):
		return float(row["n"]) * float(row["patch_dmg"]) * float(row["patch_life"]) / float(row["patch_tick"]) / float(row["cd"])
	if row.has("veil_dmg"):
		return float(row["veil_dmg"]) / float(row["veil_tick"])
	if row.has("big_mul"):
		return float(row["dmg"]) * float(row["n"]) / float(row["cd"]) * (float(row["big_mul"]) - 1.0) * LODESTAR_BIG_SHARE
	return 0.0


## The catalog and Spells agree on every spell and every evolution of either id (its catalog row, built or not, is
## the evolution's in id order: its name, its description, its partner arcana and its requirements).
func test_catalog_matches_spells() -> void:
	for sp: int in range(Spells.COUNT):
		var w: int = Upgrades.weapon_entry(sp)
		assert_true(Upgrades.is_weapon(w))
		assert_eq(Upgrades.display_name(w), Spells.spell_name(sp))
		assert_eq(Upgrades.max_level(w), Spells.MAX_LEVEL)
		assert_eq(Upgrades.evo_rows(sp).size(), Spells.evolutions(sp), Spells.spell_name(sp) + ": catalog rows and evolution rows")
		if not Spells.has_evolution(sp):
			assert_eq(Upgrades.evo_entry(sp), -1, Spells.spell_name(sp) + " has an evolution row but no EVOS row")
			continue
		for evo: int in range(1, Spells.evolutions(sp) + 1):
			var ee: int = Upgrades.evo_entry(sp, evo)
			assert_true(Upgrades.is_evolution(ee), "%s evolution %d" % [Spells.spell_name(sp), evo])
			assert_eq(Upgrades.evo_id(ee), evo)
			assert_eq(Upgrades.spell_of(ee), sp)
			var row := Spells.evo_row(sp, evo)
			assert_eq(Upgrades.display_name(ee), str(row["name"]))
			assert_eq(Upgrades.description(ee), str(row["desc"]))
			var partner: int = _row_of(Spells.passive_partner(sp, evo))
			assert_true(partner >= 0, Spells.spell_name(sp) + " has no partner")
			assert_eq(Upgrades.kind(partner), Upgrades.PASSIVE, Spells.spell_name(sp) + " pairs with a spell")
			assert_eq(Upgrades.CATALOG[ee][5], [[w, Spells.MAX_LEVEL], [partner, 1]],
				Spells.spell_name(sp) + " evolution requirements do not match its partner")


static func _row_of(key: String) -> int:
	for i: int in range(Upgrades.count()):
		if Upgrades.key(i) == key:
			return i
	return -1


func test_rune_circle_grows_with_level_and_evolution() -> void:
	for lv: int in range(2, Spells.MAX_LEVEL + 1):
		assert_true(Spells.level_value(World.SP_RUNE, "r", lv, 0) >= Spells.level_value(World.SP_RUNE, "r", lv - 1, 0))
		assert_true(Spells.level_value(World.SP_RUNE, "life", lv, 0) >= Spells.level_value(World.SP_RUNE, "life", lv - 1, 0))
	var top_r: float = Spells.level_value(World.SP_RUNE, "r", Spells.MAX_LEVEL, 0)
	var top_life: float = Spells.level_value(World.SP_RUNE, "life", Spells.MAX_LEVEL, 0)
	assert_true(Spells.level_value(World.SP_RUNE, "r", 0, 1) > top_r, "the seal is not bigger")
	assert_true(Spells.level_value(World.SP_RUNE, "life", 0, 1) > top_life, "the seal does not last longer")
	assert_true(Spells.evo_value(World.SP_RUNE, "pull", 1, 0.0) > 0.0, "the seal does not pull")
	assert_eq(Spells.passive_partner(World.SP_RUNE), "magnet")
	assert_eq(Spells.level_value(World.SP_STAR, "speed", 3, 0), Spells.stat(World.SP_STAR, "speed"))


## A rune circle trades single-target damage for area: what one circle deals to one enemy standing in it, per
## second of cooldown, stays under Starfall's at every level (the horde-level balance is checked in sims).
func test_rune_circle_trades_focus_for_area() -> void:
	for lv: int in range(1, Spells.MAX_LEVEL + 1):
		var ticks: float = 1.0 + floorf((Spells.level_value(World.SP_RUNE, "life", lv, 0) - Spells.RUNE_ARM) / Spells.RUNE_TICK)
		var rune: float = Spells.damage(World.SP_RUNE, lv, 0) * ticks / Spells.cooldown(World.SP_RUNE, lv, 0)
		var star: float = Spells.damage(World.SP_STAR, lv, 0) * Spells.count(World.SP_STAR, lv, 0) / Spells.cooldown(World.SP_STAR, lv, 0)
		assert_true(rune < star, "level %d: rune %.2f vs starfall %.2f" % [lv, rune, star])


## Every spell names a cast kind World can cast, and only bolts carry bolt behaviours.
func test_every_spell_has_a_cast_kind() -> void:
	for sp: int in range(Spells.COUNT):
		if not Upgrades.UNBUILT.has(Upgrades.weapon_entry(sp)): # an unbuilt spell's caster comes with its row
			assert_true(WorldCasting.CASTS.has(Spells.cast_kind(sp)) or WorldCasting.ALWAYS_OUT.has(Spells.cast_kind(sp)),
				Spells.spell_name(sp) + " has no caster")
		if Spells.cast_kind(sp) != "bolt":
			for key: String in ["jitter", "home", "blast", "slow"]:
				assert_eq(Spells.bolt_value(sp, key, 0, 0.0), 0.0, "%s %s" % [Spells.spell_name(sp), key])
	assert_eq(Spells.bolt_value(World.SP_FROST, "slow", 0, 0.0), Spells.FROST_SLOW)
	assert_eq(Spells.bolt_value(World.SP_FROST, "slow", 1, 0.0), float(Spells.EVOS[World.SP_FROST]["slow"]))
	assert_true(Spells.bolt_value(World.SP_STAR, "home", 0, 0.0) > 0.0)
	assert_true(Spells.bolt_value(World.SP_FIRE, "blast", 0, 0.0) > 0.0)
