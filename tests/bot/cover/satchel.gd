extends "res://tests/bot/cover/family.gd"
## The coverage family "satchel" (docs/content_list.md § 45 THE SATCHEL's provisions, § 46): what a saved hero's
## satchel brings into a run, dealt by WorldSatchel.pack before the first step (as World.apply_hero packs a hero's
## pockets and keepsake) and credited where it acts: each provision by "prov_" + its key, a kept piece by "pocket", a
## worn keepsake by "keepsake". The ELIXIR acts only when a hit would take her last heart, so she is dealt it with one
## heart in all and the first real hit of the run proves it.

## The kept piece and the keepsake the rows deal (any armour serves: one row each, not one per piece).
const KEPT_PIECE := {"kind": "armor", "key": "focus", "tier": Loot.RARE}
const KEEPSAKE := "ward"


func family() -> String:
	return "satchel"


## The credit keys: one row per provision of Profile.PROVISIONS, then the kept piece and the keepsake.
func keys() -> Array[String]:
	var out: Array[String] = []
	for row: Array in Profile.PROVISIONS:
		out.append("prov_" + String(row[Profile.PV_KEY]))
	out.append("pocket")
	out.append("keepsake")
	return out


func deal(w: World, p: World.Player, key: String) -> void:
	match key:
		"pocket":
			WorldSatchel.pack(w, p, [KEPT_PIECE], "")
		"keepsake":
			WorldSatchel.pack(w, p, [], KEEPSAKE)
		_:
			var prov := key.trim_prefix("prov_")
			WorldSatchel.pack(w, p, [{"kind": "prov", "key": prov, "tier": Loot.COMMON}], "")
			if prov == Profile.ELIXIR: # one heart in all, which no potion can add to: the first hit is the one
				p.max_hp = 1
				p.hp = 1


func credit(w: World, _p: World.Player, key: String) -> int:
	return w.record.used(key)
