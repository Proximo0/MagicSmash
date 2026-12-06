extends "res://tests/bot/cover/family.gd"
## The coverage family "relics" (docs/content_list.md § 55): each relic row of Loot.ITEMS, dealt by WorldRelics.give
## before the first step (as a chest gives one) and credited by its use counter, "relic_" + its key
## (WorldRelics.credit_key), where its effect lands. What a run's first CEILING seconds may not bring is staged in the
## smallest way: MJOLNIR SHARD stands one kill short of its strike; MEDUSA'S GAZE starts without her start-of-run
## safety, with a tough goblin on her and one at her side (away from the other seat), so its first touch is the hit
## that turns them (the horde's pace never decides it); ANUBIS' SCALES (ULTRA RARE) stands one kill short of its
## heart and she lacks a heart more than a potion gives back; CHARON'S OBOL (ULTRA RARE) stands a coin short of its
## charge; HYDRA'S TOOTH is ULTRA RARE (most kills burst); THE GOLDEN FLEECE is ULTRA RARE (every elite) and an elite
## with one hit in it stands on her far side from the other seat (the kill must be hers).

## Where the staged foes stand from her, px (the other seat starts to her right): MEDUSA's goblins, one within touch
## (World.Enemy.r + 5) and one at her left, and their health; the FLEECE's elite further left.
const BESIDE: Array[Vector2] = [Vector2(-4, 0), Vector2(-16, 16)]
const TOUGH := 40.0
const AHEAD := Vector2(-60, 0)


func family() -> String:
	return "relics"


## The credit keys, one per relic row in Loot.RELIC_* order.
func keys() -> Array[String]:
	var out: Array[String] = []
	for r: int in range(Loot.RELIC_COUNT):
		out.append(WorldRelics.credit_key(r))
	return out


func deal(w: World, p: World.Player, key: String) -> void:
	var r := keys().find(key)
	var idx := Loot.relic_index(r)
	match r:
		Loot.RELIC_MJOLNIR:
			WorldRelics.give(w, p, idx, Loot.COMMON)
			p.relic_kills = maxi(0, int(w.tune.relic_mjolnir_kills) - 1)
		Loot.RELIC_MEDUSA:
			WorldRelics.give(w, p, idx, Loot.COMMON)
			p.invuln = 0.0
			for at: Vector2 in BESIDE:
				var g := _foe(w, p.pos + at, World.GOBLIN)
				g.hp = TOUGH
				g.maxhp = TOUGH
		Loot.RELIC_ANUBIS:
			WorldRelics.give(w, p, idx, Loot.ULTRA)
			p.relic_heal_kills = Loot.relic_kills_per_heart(WorldRelics.power(p, r), w.tune) - 1
			p.hp = maxi(1, p.max_hp - 1 - w.seal_potion_heal)
		Loot.RELIC_OBOL:
			WorldRelics.give(w, p, idx, Loot.ULTRA)
			p.relic_gold = maxf(0.0, w.tune.relic_obol_gold / WorldRelics.power(p, r) - 1.0)
		Loot.RELIC_HYDRA:
			WorldRelics.give(w, p, idx, Loot.ULTRA)
		Loot.RELIC_FLEECE:
			WorldRelics.give(w, p, idx, Loot.ULTRA)
			var e := _foe(w, p.pos + AHEAD, World.GOBLIN)
			e.elite = true
			e.hp = 1.0
			e.maxhp = 1.0
		_:
			WorldRelics.give(w, p, idx, Loot.COMMON)


func credit(w: World, _p: World.Player, key: String) -> int:
	return w.record.used(key)


## A foe of `type` standing at `at`, in the room already (not walking in from a door).
static func _foe(w: World, at: Vector2, type: int) -> World.Enemy:
	var e := w.spawn_enemy(type, 0, at)
	e.entering = false
	return e
