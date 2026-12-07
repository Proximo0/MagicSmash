extends TestCase
## The relics (docs/content_list.md § 55; game/logic/world/relics.gd, WorldRelics; Loot's KIND_RELIC rows): eight chest
## finds that change how she plays, each shown by World.EV_RELIC every time it acts. Each rule, its strength by tier and
## by copies, the chests that roll them, the satchel round trip (KEEP, a keepsake, a version 3 save), the wizard row's
## P_RELICS, and a run without relics playing as before.

const DT := 1.0 / 60.0
const KEYS: Array[String] = ["mjolnir", "medusa", "coal", "raven", "anubis", "obol", "hydra", "fleece"]


## A world held in its intro (no horde comes) with its wizards at fixed spots, no hurt safety and no spell of their
## own (so only the relics touch the foes).
func _world(n: int = 1, seed_value: int = 5) -> World:
	var w := World.new(range(n), seed_value, Tuning.new())
	w.phase_t = 1e6
	for i: int in range(n):
		w.players[i].invuln = 0.0
		w.players[i].pos = Vector2(200 + 120 * i, 200)
		w.players[i].upgrades = {}
	return w


## A foe where it is put (a goblin unless `type`), `hp` tough, walking at `spd` (0: it holds still).
func _foe(w: World, at: Vector2, hp: float = 100.0, type: int = World.GOBLIN, spd: float = 0.0) -> World.Enemy:
	var e := w.spawn_enemy(type, 0, at)
	e.entering = false
	e.hp = hp
	e.maxhp = hp
	e.spd = spd
	return e


func _idx(key: String) -> int:
	return Loot.index_of(key)


## EV_RELIC events of `evs` for relic `r`: [a, kind, detail] each.
func _acts(evs: Array, r: int) -> Array:
	var out: Array = []
	for ev: Array in evs:
		if int(ev[0]) == World.EV_RELIC and (ev[4] as Vector3i).x == r:
			var b: Vector3i = ev[4]
			out.append([int(ev[3]), b.y, b.z])
	return out


func _step(w: World, n: int = 1) -> void:
	for _i: int in range(n):
		w.step(DT, {})


## Kills `n` fresh goblins for wizard `p` (each made where `at` is, killed at once).
func _kills(w: World, p: World.Player, n: int, at: Vector2 = Vector2(80, 60)) -> void:
	for _i: int in range(n):
		var e := _foe(w, at, 1.0)
		WorldEnemies._kill_enemy(w, e, p.slot)
	w.enemies = w.enemies.filter(func(e: World.Enemy) -> bool: return not e.dead)


# ------------------------------------------------------------------ the rows --

## Eight rows appended after the ten old ones (indices travel in events), each its own RELIC_* id; worn like armour;
## their names unique among items, cards, spells, arcana, Readings and deeds, and narrow enough for the KEEP box.
func test_the_rows() -> void:
	assert_eq(Loot.count(), 18)
	assert_eq(Loot.index_of("insight"), 9, "the old rows keep their indices")
	var ids := {}
	for i: int in range(KEYS.size()):
		var idx := _idx(KEYS[i])
		assert_eq(idx, 10 + i, KEYS[i])
		assert_eq(Loot.kind(idx), Loot.KIND_RELIC)
		assert_eq(Loot.relic_of(idx), i)
		assert_eq(Loot.relic_index(i), idx)
		assert_true(Loot.worn(idx) and Loot.is_worn_key(KEYS[i]))
		assert_false(Loot.is_armor_key(KEYS[i]), "a relic is no armour stat")
		assert_false(Loot.flat(idx), "a relic grows with its tier")
		ids[Loot.effect(idx)] = true
		assert_true(PixelFont.text_width(Loot.item_name(idx), 1) <= ArenaResultsView.KEEP_W - 4, Loot.item_name(idx))
		assert_eq(WorldRelics.credit_key(i), "relic_" + KEYS[i])
	assert_eq(ids.size(), Loot.RELIC_COUNT)
	assert_eq(Loot.relic_of(_idx("might")), -1)
	assert_eq(Loot.relic_of(-1), -1)
	assert_true(Loot.worn(_idx("ward")))
	assert_false(Loot.worn(_idx("elixir")))
	var names := {}
	for i: int in range(Loot.count()):
		names[Loot.item_name(i)] = "item"
	for i: int in range(Cards.count()):
		assert_false(names.has(Cards.card_name(i)), Cards.card_name(i))
	for s: int in range(Spells.STATS.size()):
		assert_false(names.has(Spells.spell_name(s)), Spells.spell_name(s))
	for i: int in range(Upgrades.count()):
		assert_false(names.has(Upgrades.display_name(i)), Upgrades.display_name(i))
	for row: Array in Readings.ROWS:
		assert_false(names.has(String(row[1])), String(row[1]))
	for row: Array in Achievements.LIST:
		assert_false(names.has(String(row[Achievements.C_NAME])), String(row[Achievements.C_NAME]))
	assert_eq(names.size(), Loot.count(), "every item its own name")


## The relics share a chest's draw so a solo run's twenty or so chests hold about eight of them; an ULTRA RARE chest
## holds a piece to wear, armour or relic (a keepsake either way).
func test_chests_roll_relics() -> void:
	var total := 0.0
	var relic_w := 0.0
	for i: int in range(Loot.count()):
		total += float(Loot.ITEMS[i][Loot.I_WEIGHT])
		if Loot.kind(i) == Loot.KIND_RELIC:
			relic_w += float(Loot.ITEMS[i][Loot.I_WEIGHT])
	assert_near(20.0 * relic_w / total, 8.0, 0.5, "about eight relics in twenty chests")
	var r := RandomNumberGenerator.new()
	r.seed = 4
	var relics := 0
	var worn := 0
	for _i: int in range(2000):
		if Loot.kind(Loot.roll_item(r, Loot.COMMON)) == Loot.KIND_RELIC:
			relics += 1
		if Loot.worn(Loot.roll_item(r, Loot.ULTRA)):
			worn += 1
	assert_near(relics / 2000.0, relic_w / total, 0.03)
	assert_eq(worn, 2000, "ULTRA RARE: always a piece she wears")


# ------------------------------------------------------- strength and copies --

## A relic's strength is its copies' RARITY_MUL joined by the copies rule (a later copy adds the less the stronger she
## holds it: below); P_RELICS carries each one's band (3 bits a relic: 0 none, else the tier whose strength it reaches
## + 1); the KEEP box's words read the numbers it plays with.
func test_strength_by_tier_and_copies() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	assert_false(w.relics_on)
	assert_eq(WorldRelics.power(p, Loot.RELIC_COAL), 0.0)
	assert_eq(WorldRelics.relic_bits(p), 0)
	WorldRelics.give(w, p, _idx("coal"), Loot.COMMON)
	assert_true(w.relics_on)
	assert_near(WorldRelics.power(p, Loot.RELIC_COAL), 1.0)
	WorldRelics.give(w, p, _idx("coal"), Loot.RARE)
	assert_near(WorldRelics.power(p, Loot.RELIC_COAL), 2.125, 0.0001, "a second copy adds 1.5 x (1 - 1 / 4)")
	WorldRelics.give(w, p, _idx("fleece"), Loot.ULTRA)
	assert_near(WorldRelics.power(p, Loot.RELIC_FLEECE), 5.0)
	var bits := WorldRelics.relic_bits(p)
	assert_eq(WorldRelics.bits_level(bits, Loot.RELIC_COAL), Loot.EPIC + 1, "2.125: past an EPIC's strength")
	assert_eq(WorldRelics.bits_level(bits, Loot.RELIC_FLEECE), Loot.ULTRA + 1)
	assert_eq(WorldRelics.bits_level(bits, Loot.RELIC_RAVEN), 0)
	assert_true(bits < 1 << 24, "exact in a float32")
	assert_eq(int(w.snapshot().p[World.P_RELICS]), bits)
	assert_eq(World.P_RELICS, World.P_KEEP + 1)
	assert_eq(World.P_FLOATS, World.P_RELICS + 1)
	WorldRelics.give(w, p, _idx("might"), Loot.EPIC) # armour is no relic: nothing
	assert_eq(WorldRelics.relic_bits(p), bits)
	var t := Tuning.new()
	assert_eq(Loot.relic_words(Loot.RELIC_MJOLNIR, 1.0, t), "2 BOLTS")
	assert_eq(Loot.relic_words(Loot.RELIC_MJOLNIR, 3.0, t), "6 BOLTS")
	assert_eq(Loot.relic_words(Loot.RELIC_ANUBIS, 2.0, t), "HEAL EVERY 40")
	assert_eq(Loot.relic_words(Loot.RELIC_OBOL, 1.5, t), "NOVA/100 GOLD")
	assert_eq(Loot.relic_words(Loot.RELIC_FLEECE, 5.0, t), "100% 2ND CHEST")
	assert_eq(Loot.armor_words(_idx("coal"), Loot.RARE), "15% IGNITE")
	for i: int in range(KEYS.size()):
		for tier: int in range(Loot.COMMON, Loot.LEGENDARY + 1):
			var words := Loot.armor_words(_idx(KEYS[i]), tier)
			assert_true(words != "" and PixelFont.text_width(words, 1) <= 82, words + " fits beside its picture")


## Worn at a run's start (a kept piece, a keepsake) a relic acts as one from a chest; armour is worn as ever.
func test_wear_takes_armour_or_relic() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	WorldRelics.wear(w, p, _idx("hydra"), Loot.KEEPSAKE_TIER)
	assert_near(WorldRelics.power(p, Loot.RELIC_HYDRA), 2.0)
	var hp := p.max_hp
	WorldRelics.wear(w, p, _idx("vigor"), Loot.EPIC)
	assert_eq(p.max_hp, hp + 2, "TROLL HIDE's hearts, as wear_armor")


# ------------------------------------------------------------------ the rules --

## MJOLNIR SHARD: every 12th kill she makes, lightning strikes the nearest foes in reach, 2 bolts a point of strength,
## each for its damage in foe health; each bolt is an event at its foe, the first naming the relic.
func test_mjolnir_strikes_every_twelfth_kill() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	WorldRelics.give(w, p, _idx("mjolnir"), Loot.COMMON)
	var near := _foe(w, p.pos + Vector2(30, 0))
	var next := _foe(w, p.pos + Vector2(-50, 0))
	var far := _foe(w, p.pos + Vector2(0, 30))
	far.pos = p.pos + Vector2(w.tune.relic_mjolnir_reach + 20.0, 0)
	_kills(w, p, int(w.tune.relic_mjolnir_kills) - 1)
	w.take_events()
	_step(w)
	assert_eq(_acts(w.take_events(), Loot.RELIC_MJOLNIR), [], "eleven kills: nothing")
	_kills(w, p, 1)
	_step(w)
	var acts := _acts(w.take_events(), Loot.RELIC_MJOLNIR)
	assert_eq(acts, [[WorldRelics.FIRST, WorldRelics.ACT, 0], [0, WorldRelics.ACT, 1]], "two bolts, the first named")
	var bolt := w.tune.relic_mjolnir_dmg * WorldWaves._hp_scale(w)
	assert_near(near.hp, 100.0 - bolt, 0.01, "the nearest")
	assert_near(next.hp, 100.0 - bolt, 0.01, "the next nearest")
	assert_near(far.hp, 100.0, 0.001, "out of reach")
	assert_eq(w.record.used_by(0, "relic_mjolnir"), 1)
	_kills(w, p, int(w.tune.relic_mjolnir_kills))
	_step(w)
	assert_eq(_acts(w.take_events(), Loot.RELIC_MJOLNIR).size(), 2, "and again, unnamed")
	assert_eq(w.record.used_by(0, "relic_mjolnir"), 2)
	assert_eq(Loot.relic_bolts(3.0, w.tune), 6, "a LEGENDARY shard: six bolts")
	assert_eq(Loot.relic_bolts(0.2, w.tune), 1, "at least one")


## MEDUSA'S GAZE: when she loses a heart every foe near her turns to stone for its seconds (cannot move or hurt, then
## wakes with a crack: an END event at it); a boss is only slowed. Longer by strength.
func test_medusa_turns_the_foes_near_her_to_stone() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	WorldRelics.give(w, p, _idx("medusa"), Loot.RARE)
	var close := _foe(w, p.pos + Vector2(20, 0), 100.0, World.GOBLIN, 40.0)
	var away := _foe(w, p.pos + Vector2(w.tune.relic_medusa_r + 30.0, 0))
	w.take_events()
	WorldPlayers.hurt_player(w, p, 1)
	var secs := w.tune.relic_medusa_secs * 1.5
	assert_near(close.stone_t, secs, 0.001)
	assert_true(close.status & World.ST_STONE != 0)
	assert_eq(away.stone_t, 0.0, "out of her gaze")
	var acts := _acts(w.take_events(), Loot.RELIC_MEDUSA)
	assert_eq(acts, [[WorldRelics.FIRST, WorldRelics.ACT, 1]])
	assert_eq(w.record.used_by(0, "relic_medusa"), 1)
	away.dead = true
	w.enemies.erase(away)
	var at := close.pos
	p.invuln = 0.0
	p.pos = close.pos + Vector2(2, 0) # touching it: a stone foe hurts nobody
	var hp := p.hp
	_step(w, 30)
	assert_eq(close.pos, at, "stone does not move")
	assert_eq(p.hp, hp, "nor hurt")
	p.pos = close.pos + Vector2(-150, 0)
	_step(w, int(secs / DT) - 28)
	assert_false(close.status & World.ST_STONE != 0, "it wakes")
	assert_true(close.pos != at, "and walks again")
	assert_eq(close.stone_t, 0.0)
	var ends := _acts(w.take_events(), Loot.RELIC_MEDUSA).filter(func(x: Array) -> bool: return x[1] == WorldRelics.END)
	assert_eq(ends, [[0, WorldRelics.END, close.id]], "with a crack")


func test_medusa_only_slows_a_boss() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	WorldRelics.give(w, p, _idx("medusa"), Loot.COMMON)
	var boss := _foe(w, p.pos + Vector2(24, 0), 1000.0, World.LICH)
	assert_true(boss.flags & Bestiary.F_BOSS != 0)
	WorldPlayers.hurt_player(w, p, 1)
	assert_near(boss.slow, w.tune.relic_medusa_secs, 0.001, "slowed")
	assert_false(WorldRelics.stone_hold(w, boss, DT), "never held")


## PROMETHEUS' COAL: a hit of hers may set its foe burning (chance by strength): it takes the burn's damage a tick at a
## time over the burn's seconds, then burns out. A relic's own damage lights nothing.
func test_coal_sets_foes_burning() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	w.tune.relic_coal_chance = 1.0
	WorldRelics.give(w, p, _idx("coal"), Loot.COMMON)
	var e := _foe(w, p.pos + Vector2(60, 0))
	w.take_events()
	WorldEnemies._damage_enemy(w, e, 1.0, 0, Vector2.ZERO)
	assert_true(e.status & World.ST_BURNING != 0)
	assert_near(e.burn_t, w.tune.relic_coal_secs, 0.001)
	assert_eq(_acts(w.take_events(), Loot.RELIC_COAL), [[WorldRelics.FIRST, WorldRelics.ACT, e.id]])
	assert_eq(w.burning.size(), 1)
	var before := e.hp
	_step(w, int(w.tune.relic_coal_secs / DT) + 4)
	var burn := w.tune.relic_coal_dps * WorldWaves._hp_scale(w) * w.tune.relic_coal_secs
	assert_near(before - e.hp, burn, burn * 0.2 + 0.01, "the burn's damage")
	assert_false(e.status & World.ST_BURNING != 0, "burnt out")
	assert_eq(w.burning.size(), 0)
	assert_eq(_acts(w.take_events(), Loot.RELIC_COAL), [], "its ticks light nothing more")
	assert_eq(w.record.used_by(0, "relic_coal"), 1)
	w.tune.relic_coal_chance = 0.0
	WorldEnemies._damage_enemy(w, e, 1.0, 0, Vector2.ZERO)
	assert_false(e.status & World.ST_BURNING != 0, "no chance, no fire")


## PROMETHEUS' COAL on a killing hit (most hits early on): the spark leaps to the nearest foe within relic_coal_leap of
## the one that fell, and sets that one burning; with none so near, nothing burns.
func test_coal_leaps_from_a_kill() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	w.tune.relic_coal_chance = 1.0
	WorldRelics.give(w, p, _idx("coal"), Loot.COMMON)
	var at := p.pos + Vector2(60, 0)
	var weak := _foe(w, at, 1.0)
	var near := _foe(w, at + Vector2(w.tune.relic_coal_leap - 4.0, 0))
	var far := _foe(w, at + Vector2(-w.tune.relic_coal_leap - 20.0, 0))
	w.take_events()
	w._build_grid() # as each step builds it before the spells hit
	WorldEnemies._damage_enemy(w, weak, 5.0, 0, Vector2.ZERO)
	assert_true(weak.dead, "the hit killed it")
	assert_true(near.status & World.ST_BURNING != 0, "the spark leapt to the foe beside it")
	assert_false(far.status & World.ST_BURNING != 0, "not to one further off")
	assert_eq(_acts(w.take_events(), Loot.RELIC_COAL), [[WorldRelics.FIRST, WorldRelics.ACT, near.id]])
	var lone := _foe(w, p.pos + Vector2(-120, 60), 1.0)
	w.enemies = w.enemies.filter(func(e: World.Enemy) -> bool: return e == lone)
	w.burning.clear()
	w._build_grid()
	WorldEnemies._damage_enemy(w, lone, 5.0, 0, Vector2.ZERO)
	assert_eq(_acts(w.take_events(), Loot.RELIC_COAL), [], "no foe beside it: no fire")


## HUGINN'S FEATHER: the raven dives at the nearest foe in reach every so often; its hit lands as the dive ends (an END
## event at the foe), for its damage times her strength. Nothing in reach: no dive.
func test_the_raven_dives() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	WorldRelics.give(w, p, _idx("raven"), Loot.EPIC)
	var far := _foe(w, p.pos + Vector2(w.tune.relic_raven_reach + 40.0, 0))
	w.take_events()
	_step(w, int(w.tune.relic_raven_every / DT) + 10)
	assert_eq(_acts(w.take_events(), Loot.RELIC_RAVEN), [], "nothing in reach")
	var near := _foe(w, p.pos + Vector2(40, 10))
	_step(w, int(0.3 / DT) + int(w.tune.relic_raven_flight / DT) + 2)
	var acts := _acts(w.take_events(), Loot.RELIC_RAVEN)
	assert_eq(acts, [[WorldRelics.FIRST, WorldRelics.ACT, near.id], [0, WorldRelics.END, near.id]],
		"it dives at the one in reach, and strikes")
	assert_near(near.hp, 100.0 - w.tune.relic_raven_dmg * 2.0 * WorldWaves._hp_scale(w), 0.01, "x2: an EPIC feather")
	assert_eq(far.hp, 100.0)
	assert_eq(w.record.used_by(0, "relic_raven"), 1)
	_step(w, int(w.tune.relic_raven_every / DT) + int(w.tune.relic_raven_flight / DT) + 4)
	assert_eq(w.record.used_by(0, "relic_raven"), 2, "and again")


## ANUBIS' SCALES: every so many kills (fewer by strength) she heals a heart; at full hearts the heal waits for a heart
## she is missing.
func test_anubis_heals_a_heart() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	WorldRelics.give(w, p, _idx("anubis"), Loot.EPIC)
	var every := Loot.relic_kills_per_heart(2.0, w.tune)
	assert_eq(every, 40)
	p.hp = p.max_hp - 2
	w.take_events()
	_kills(w, p, every - 1)
	assert_eq(p.hp, p.max_hp - 2)
	_kills(w, p, 1)
	assert_eq(p.hp, p.max_hp - 1, "a heart")
	assert_eq(_acts(w.take_events(), Loot.RELIC_ANUBIS), [[WorldRelics.FIRST, WorldRelics.ACT, p.hp]])
	assert_eq(w.record.used_by(0, "relic_anubis"), 1)
	p.hp = p.max_hp
	_kills(w, p, every + 5)
	assert_eq(p.hp, p.max_hp)
	assert_eq(_acts(w.take_events(), Loot.RELIC_ANUBIS), [], "full: it waits")
	p.hp -= 1
	_kills(w, p, 1)
	assert_eq(p.hp, p.max_hp, "the waiting heal")


## CHARON'S OBOL: coins and gems fly to her from twice her magnet's reach; each 150 gold (less by strength) she picks up
## is a nova charge, an event at her naming her charges.
func test_obol_pulls_gold_and_buys_novas() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	var reach := w.tune.xp_magnet_radius * Upgrades.magnet_mul(p.upgrades) * p.reach_mul
	WorldDrops._drop(w, World.PK_COIN, p.pos + Vector2(reach * 1.5, 0), Vector2.ZERO)
	var coin: World.Pickup = w.pickups[w.pickups.size() - 1]
	var at := coin.pos
	_step(w, 5)
	assert_eq(coin.pos, at, "without the obol a coin lies where it fell")
	WorldRelics.give(w, p, _idx("obol"), Loot.COMMON)
	_step(w, 5)
	assert_true(coin.pos.distance_to(p.pos) < at.distance_to(p.pos), "it flies to her from twice as far")
	_step(w, 60)
	assert_eq(w.record.used_by(0, "relic_obol"), 1, "a coin the obol brought")
	w.take_events()
	var bombs := p.bombs
	var per := w.tune.relic_obol_gold
	var gem := World.Pickup.new()
	gem.kind = World.PK_GEM
	gem.pos = p.pos
	for _i: int in range(int(ceilf(per / Loot.GOLD_GEM)) - 1):
		WorldDrops._collect(w, p, gem)
	assert_eq(p.bombs, bombs, "not yet")
	WorldDrops._collect(w, p, gem)
	assert_eq(p.bombs, bombs + 1, "a nova charge")
	assert_eq(_acts(w.take_events(), Loot.RELIC_OBOL), [[WorldRelics.FIRST, WorldRelics.ACT, p.bombs]])
	assert_eq(w.record.used_by(0, "relic_obol"), 2)


## HYDRA'S TOOTH: a foe she kills may burst into three fangs that fly out evenly round and hit the first foe each meets.
func test_hydra_fangs_burst_from_a_kill() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	w.tune.relic_hydra_chance = 1.0
	WorldRelics.give(w, p, _idx("hydra"), Loot.COMMON)
	var victim := _foe(w, Vector2(300, 120), 1.0)
	var ring: Array[World.Enemy] = []
	for k: int in range(24):
		ring.append(_foe(w, victim.pos + Vector2.from_angle(k * TAU / 24.0) * 40.0))
	w.take_events()
	WorldEnemies._kill_enemy(w, victim, 0)
	var acts := _acts(w.take_events(), Loot.RELIC_HYDRA)
	assert_eq(acts.size(), 1)
	assert_eq(acts[0][0], WorldRelics.FIRST)
	assert_eq(int(acts[0][2]) % WorldRelics.FANG_STEP, 3, "three fangs")
	assert_eq(w.fangs.size(), 3)
	_step(w, int(w.tune.relic_hydra_life / DT) + 2)
	assert_eq(w.fangs.size(), 0)
	var hit := 0
	for e: World.Enemy in ring:
		if e.hp < 100.0:
			hit += 1
			assert_near(e.hp, 100.0 - w.tune.relic_hydra_dmg * WorldWaves._hp_scale(w), 0.01)
	assert_eq(hit, 3, "each fang its own foe")
	assert_eq(w.record.used_by(0, "relic_hydra"), 1)


## HYDRA'S TOOTH: the fangs in flight never pass relic_hydra_cap over every wizard, so a chain of kills cannot grow
## without end (a burst of fangs that kill sets off more bursts): a burst past it throws only what is left, none at it.
func test_hydra_fangs_never_pass_their_cap() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	w.tune.relic_hydra_chance = 1.0
	w.tune.relic_hydra_cap = 4.0
	WorldRelics.give(w, p, _idx("hydra"), Loot.COMMON)
	for k: int in range(3):
		WorldEnemies._kill_enemy(w, _foe(w, Vector2(200 + 60 * k, 120), 1.0), 0)
	assert_eq(w.fangs.size(), 4, "three, then the one left under the cap, then none")

## THE GOLDEN FLEECE: an elite she slays may drop a second chest, gilded (always at ULTRA RARE); it opens rare or better.
func test_fleece_gilds_a_second_chest() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	WorldRelics.give(w, p, _idx("fleece"), Loot.ULTRA)
	var plain := _foe(w, Vector2(300, 120), 1.0)
	WorldEnemies._kill_enemy(w, plain, 0)
	assert_eq(w.pickups.filter(func(k: World.Pickup) -> bool: return k.kind == World.PK_CHEST_GILT).size(), 0)
	var elite := _foe(w, Vector2(300, 120), 1.0, World.ORC)
	elite.elite = true
	w.take_events()
	WorldEnemies._kill_enemy(w, elite, 0)
	var gilt: Array = w.pickups.filter(func(k: World.Pickup) -> bool: return k.kind == World.PK_CHEST_GILT)
	assert_eq(gilt.size(), 1)
	assert_eq(w.pickups.filter(func(k: World.Pickup) -> bool: return k.kind == World.PK_CHEST).size(), 1, "and its own")
	assert_eq(_acts(w.take_events(), Loot.RELIC_FLEECE), [[WorldRelics.FIRST, WorldRelics.ACT, 0]])
	assert_eq(w.record.used_by(0, "relic_fleece"), 1)
	w.take_events()
	WorldDrops._collect(w, p, gilt[0])
	var chest: Array = w.take_events().filter(func(ev: Array) -> bool: return int(ev[0]) == World.EV_CHEST)
	assert_eq(chest.size(), 1)
	assert_true(int(chest[0][4]) % 8 >= Loot.RARE, "rare or better")
	var bot := SmashBot.new(1)
	assert_true(bot._pickup_worth(World.PK_CHEST_GILT) >= bot._pickup_worth(World.PK_CHEST_RARE), "a bot wants it")


## A chest's relic is given at its tier and noted as her find (KEEP, keepsakes) as armour is.
func test_a_chest_gives_its_relic() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	WorldDrops._chest_item(w, p, _idx("raven"), Loot.LEGENDARY)
	assert_near(WorldRelics.power(p, Loot.RELIC_RAVEN), 3.0)
	assert_eq(w.record.finds_of(0), [[_idx("raven"), Loot.LEGENDARY]])


# ------------------------------------------------ the climb's two rules --

## Rule a (docs/handoff.md, "Stage 5: the climb"): a relic's hit on a boss counts in the boss's own health,
## relic_boss_share of its full health for each foe health the hit is worth, whatever the minute: a bolt of MJOLNIR
## SHARD takes the same share at minute 2 and at minute 14, where a foe of the horde has grown enemy_hp_growth^12 times.
func test_rule_a_a_relic_hit_on_a_boss_is_a_share_of_its_own_health() -> void:
	for minute: int in [2, 14]:
		var w := _world()
		w.wave = minute
		var p: World.Player = w.players[0]
		WorldRelics.give(w, p, _idx("mjolnir"), Loot.COMMON)
		var boss := _foe(w, p.pos + Vector2(30, 0), 20000.0, World.LICH)
		_kills(w, p, int(w.tune.relic_mjolnir_kills))
		_step(w)
		var share := w.tune.relic_mjolnir_dmg * w.tune.relic_boss_share
		assert_true(share > 0.0 and share < 0.05, "a bolt takes a small share: %.4f" % share)
		assert_near(boss.hp, 20000.0 * (1.0 - share), 0.01, "minute %d: one bolt, %.2f%% of its health" % [minute, 100.0 * share])
		assert_true(w.tune.relic_mjolnir_dmg * WorldWaves._hp_scale(w) != 20000.0 * share, "not the horde's foe health")


## Rule a for the other three relics that strike: the raven's dive, a fang of HYDRA'S TOOTH and PROMETHEUS' COAL's burn
## each take their foe health times relic_boss_share of a boss's full health.
func test_rule_a_the_raven_a_fang_and_a_burn_on_a_boss() -> void:
	var w := _world()
	w.wave = 12
	var p: World.Player = w.players[0]
	WorldRelics.give(w, p, _idx("raven"), Loot.EPIC)
	var boss := _foe(w, p.pos + Vector2(40, 10), 30000.0, World.LICH)
	_step(w, int(w.tune.relic_raven_every / DT) + int(w.tune.relic_raven_flight / DT) + 3)
	var dive := w.tune.relic_raven_dmg * 2.0 * w.tune.relic_boss_share * 30000.0
	assert_near(boss.hp, 30000.0 - dive, 0.01, "an EPIC raven's dive")
	var q := _world()
	q.wave = 12
	var r: World.Player = q.players[0]
	q.tune.relic_hydra_chance = 1.0
	WorldRelics.give(q, r, _idx("hydra"), Loot.COMMON)
	var victim := _foe(q, Vector2(300, 120), 1.0)
	var big := _foe(q, victim.pos + Vector2(30, 0), 30000.0, World.LICH)
	WorldEnemies._kill_enemy(q, victim, 0)
	q.fangs.resize(1)
	(q.fangs[0] as WorldRelics.Fang).vel = Vector2(q.tune.relic_hydra_speed, 0)
	_step(q, int(q.tune.relic_hydra_life / DT) + 2)
	assert_near(big.hp, 30000.0 - q.tune.relic_hydra_dmg * q.tune.relic_boss_share * 30000.0, 0.01, "a fang")
	var c := _world()
	c.wave = 12
	var s: World.Player = c.players[0]
	c.tune.relic_coal_chance = 1.0
	WorldRelics.give(c, s, _idx("coal"), Loot.COMMON)
	var lit := _foe(c, s.pos + Vector2(60, 0), 30000.0, World.LICH)
	WorldEnemies._damage_enemy(c, lit, 1.0, 0, Vector2.ZERO)
	assert_near(lit.burn_dps, c.tune.relic_coal_dps * c.tune.relic_boss_share * 30000.0, 0.001, "a burn a second")


## Rule b: a relic's hit on the horde is in the foe health of the minute she found it, grown by relic_hp_growth a
## minute since, while the horde's grows by enemy_hp_growth: found at minute 3, a bolt fells a goblin of minute 3; at
## minute 9 it fells no goblin of minute 9; a copy found at minute 9 brings it a minute nearer (the copies rule's
## relic_copy_minutes 1, below): minute 4's foe health.
func test_rule_b_a_relic_strikes_in_the_foe_health_of_the_minute_she_found_it() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	var goblin: float = Bestiary.KINDS[World.GOBLIN][Bestiary.K_HP]
	w.wave = 3
	WorldRelics.give(w, p, _idx("mjolnir"), Loot.COMMON)
	var at3 := WorldWaves._hp_scale(w)
	var first := _foe(w, p.pos + Vector2(30, 0), goblin * at3)
	_kills(w, p, int(w.tune.relic_mjolnir_kills))
	_step(w)
	assert_true(first.dead, "found at minute 3, a bolt fells a goblin of minute 3")
	w.enemies = w.enemies.filter(func(e: World.Enemy) -> bool: return not e.dead)
	w.wave = 9
	var bolt := w.tune.relic_mjolnir_dmg * at3 * pow(w.tune.relic_hp_growth, 6)
	assert_true(w.tune.relic_hp_growth < w.tune.enemy_hp_growth, "the relic's grows slower than the horde's")
	assert_true(bolt < goblin * WorldWaves._hp_scale(w), "minute 9: a goblin of the minute outlives a bolt")
	var later := _foe(w, p.pos + Vector2(30, 0), 1000.0)
	_kills(w, p, int(w.tune.relic_mjolnir_kills))
	_step(w)
	assert_near(later.hp, 1000.0 - bolt, 0.01, "minute 3's foe health, grown relic_hp_growth a minute")
	WorldRelics.give(w, p, _idx("mjolnir"), Loot.COMMON)
	_kills(w, p, int(w.tune.relic_mjolnir_kills))
	_step(w)
	var lag := w.tune.relic_hp_growth / w.tune.enemy_hp_growth
	assert_near(later.hp, 1000.0 - bolt - w.tune.relic_mjolnir_dmg * WorldWaves._hp_scale(w) * pow(lag, 5), 0.01,
		"a copy found at minute 9: minute 4's foe health")


# --------------------------------------------------- the late game's copies rule --

## The copies rule (docs/handoff.md, "The late game"; WorldRelics.stacked): a first copy of a relic is whole; a later
## one adds its strength x (1 - her strength / relic_strength_cap 4), so copies stack toward 4 and none adds past it. A
## COMMON COAL is 1 (10% ignite); a RARE copy then adds 1.5 x 0.75 (2.125, not 2.5); each RARE copy after takes 0.625 of
## what is left to 4, so ten copies make 3.956 (40% ignite) where copies that add up made 14.5 (100%). An ULTRA RARE
## first copy is 5, whole; a copy after it adds nothing. With no ceiling (0) copies add up.
func test_copies_rule_a_later_copy_adds_less_toward_the_ceiling() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	assert_near(w.tune.relic_strength_cap, 4.0, 0.0001, "the ceiling")
	WorldRelics.give(w, p, _idx("coal"), Loot.COMMON)
	assert_near(WorldRelics.power(p, Loot.RELIC_COAL), 1.0, 0.0001, "a first copy is whole")
	WorldRelics.give(w, p, _idx("coal"), Loot.RARE)
	assert_near(WorldRelics.power(p, Loot.RELIC_COAL), 2.125, 0.0001, "a second adds 1.5 x (1 - 1 / 4)")
	for _i: int in range(8):
		WorldRelics.give(w, p, _idx("coal"), Loot.RARE)
	var pw := WorldRelics.power(p, Loot.RELIC_COAL)
	assert_near(pw, 4.0 - 3.0 * pow(0.625, 9), 0.0005, "ten copies: 3.956")
	assert_true(pw < 4.0, "never past the ceiling")
	assert_eq(Loot.relic_words(Loot.RELIC_COAL, pw, w.tune), "40% IGNITE")
	WorldRelics.give(w, p, _idx("hydra"), Loot.ULTRA)
	assert_near(WorldRelics.power(p, Loot.RELIC_HYDRA), 5.0, 0.0001, "an ULTRA RARE first copy is whole")
	WorldRelics.give(w, p, _idx("hydra"), Loot.ULTRA)
	assert_near(WorldRelics.power(p, Loot.RELIC_HYDRA), 5.0, 0.0001, "past the ceiling a copy adds nothing")
	assert_eq(WorldRelics.bits_level(WorldRelics.relic_bits(p), Loot.RELIC_HYDRA), Loot.ULTRA + 1)
	var t := Tuning.new()
	t.relic_strength_cap = 0.0
	assert_near(WorldRelics.stacked(t, 2.0, 1.5), 3.5, 0.0001, "no ceiling: copies add up")
	assert_near(WorldRelics.stacked(t, 0.0, 1.5), 1.5, 0.0001)


## The copies rule (WorldRelics.give): a later copy brings her relic's hits on the horde relic_copy_minutes (1) minute
## nearer the minute's foe health, never past the minute. MJOLNIR SHARD found at minute 3 and again at minute 9 strikes
## in minute 4's foe health (copies that brought it to the minute made it minute 9's, enemy_hp_growth^5, about 9 times as
## hard); more copies that minute bring it to minutes 5, 6, 7 and 8, then 9 and no further.
func test_copies_rule_a_later_copy_brings_its_hits_a_minute_nearer() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	assert_near(w.tune.relic_copy_minutes, 1.0, 0.0001, "a minute a copy")
	w.wave = 3
	WorldRelics.give(w, p, _idx("mjolnir"), Loot.COMMON)
	w.wave = 9
	var lag := w.tune.relic_hp_growth / w.tune.enemy_hp_growth
	var big := _foe(w, p.pos + Vector2(30, 0), 1e9)
	var minutes: Array[int] = [4, 5, 6, 7, 8, 9, 9]
	for k: int in range(minutes.size()):
		WorldRelics.give(w, p, _idx("mjolnir"), Loot.COMMON)
		var was := big.hp
		_kills(w, p, int(w.tune.relic_mjolnir_kills))
		_step(w)
		var bolt := w.tune.relic_mjolnir_dmg * WorldWaves._hp_scale(w) * pow(lag, 9 - minutes[k])
		assert_near(was - big.hp, bolt, bolt * 0.0001, "copy %d: minute %d's foe health" % [k + 2, minutes[k]])
	assert_true(pow(lag, -5.0) > 8.9, "minute 9's foe health is nearly 9 times minute 4's")


## The boss rule: a hit on a boss she did not cast (JUSTICE's bursts, MJOLNIR SHARD's bolts, HYDRA'S TOOTH's fangs;
## the raven and a burn below) takes at most boss_room_share of its full health a second (WorldEnemies.uncast_room), so
## it no longer grows with how fast the party kills; its room holds boss_room_secs seconds of it, so hits that come in a
## lump after a lull land whole. A Lich of 20,000 at 0.35% a second and 20 seconds has 1,400 of room: a JUSTICE burst of
## 5,000 takes the 1,400 (a goblin in the same burst takes all 5,000), one half a second later the 35 that came back; a
## bolt and a fang land whole; a minute of such bursts takes 1,400 + 59 x 70 = 5,530 (28%), not 300,000. A spell's hit
## is not held.
func test_boss_rule_a_hit_she_did_not_cast_takes_at_most_a_share_of_a_boss_a_second() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	var cap := w.tune.boss_room_share
	var secs := w.tune.boss_room_secs
	assert_true(cap > 0.0 and secs >= 1.0 and cap * (120.0 + secs) < 0.5,
		"two minutes of it from a full room stay under half a boss: %.4f a second, %.0f s of room" % [cap, secs])
	var boss := _foe(w, p.pos + Vector2(40, 0), 20000.0, World.LICH)
	var goblin := _foe(w, p.pos + Vector2(40, 12), 20000.0)
	w._build_grid()
	var per_s := cap * 20000.0
	var room := per_s * secs
	assert_true(room < 5000.0, "a burst of 5,000 is more than the room, %.0f" % room)
	w.bursts.append([boss.pos, 5000.0, p.slot])
	WorldCasting._update_bursts(w)
	assert_near(boss.hp, 20000.0 - room, 0.01, "a burst of 5,000 takes the full room, %.0f" % room)
	assert_near(goblin.hp, 15000.0, 0.01, "a foe of the horde takes the burst whole")
	w.time += 0.5
	w.bursts.append([boss.pos, 5000.0, p.slot])
	WorldCasting._update_bursts(w)
	assert_near(boss.hp, 20000.0 - room - 0.5 * per_s, 0.01, "half a second later: the half second's room that came back")
	# A bolt and a fang, each less than the room, land whole once it has come back.
	w.time += secs
	WorldRelics.give(w, p, _idx("mjolnir"), Loot.COMMON)
	var bolt := w.tune.relic_mjolnir_dmg * w.tune.relic_boss_share * 20000.0
	assert_true(bolt > 0.0 and bolt < room, "a bolt (%.0f) is less than the room" % bolt)
	var was := boss.hp
	_kills(w, p, int(w.tune.relic_mjolnir_kills))
	_step(w)
	assert_near(boss.hp, was - bolt, 0.01, "a bolt lands whole")
	w.time += secs
	w.tune.relic_hydra_chance = 1.0
	WorldRelics.give(w, p, _idx("hydra"), Loot.COMMON)
	var victim := _foe(w, boss.pos + Vector2(-30, 0), 1.0)
	WorldEnemies._kill_enemy(w, victim, p.slot)
	w.fangs.resize(1)
	(w.fangs[0] as WorldRelics.Fang).vel = Vector2(w.tune.relic_hydra_speed, 0)
	was = boss.hp
	_step(w, int(w.tune.relic_hydra_life / DT) + 2)
	var fang := w.tune.relic_hydra_dmg * w.tune.relic_boss_share * 20000.0
	assert_near(boss.hp, was - fang, 0.01, "a fang (%.0f) lands whole" % fang)
	# The room spent, a spell's hit still lands whole: only what she did not cast is held.
	w.time += secs
	w.bursts.append([boss.pos, 5000.0, p.slot])
	WorldCasting._update_bursts(w)
	was = boss.hp
	WorldEnemies._damage_enemy(w, boss, 3000.0, p.slot, Vector2.ZERO)
	assert_near(boss.hp, was - 3000.0, 0.01, "a spell's hit is not held")
	# A minute of bursts a second apart, after a lull that fills the room: the full room, then a second's worth each.
	w.time += 2.0 * secs
	was = boss.hp
	for _i: int in range(60):
		w.bursts.append([boss.pos, 5000.0, p.slot])
		WorldCasting._update_bursts(w)
		w.time += 1.0
	var minute := room + 59.0 * per_s
	assert_near(was - boss.hp, minute, 0.5, "a minute of bursts: %.0f, %.0f%% of the boss" % [minute, minute / 200.0])
	assert_true(not boss.dead and w.record.used_by(0, "justice") == 63, "each burst still shows and is credited")
	var h := w.state_hash()
	boss.uncast_left += 1.0
	assert_true(w.state_hash() != h, "the hash holds the boss's room")


## The boss rule covers every hit on a boss she did not cast: the raven's dive and PROMETHEUS' COAL's burn share the room
## with the bursts. With the room spent by a JUSTICE burst, a dive (made worth 1,200 here) takes only the room that came
## back while the raven flew, and a burn (made 600 a second) only what comes back between its ticks; each still lands,
## shows and is credited.
func test_boss_rule_the_raven_and_a_burn_share_the_room() -> void:
	var w := _world()
	w.tune.relic_raven_dmg = 100.0
	var p: World.Player = w.players[0]
	WorldRelics.give(w, p, _idx("raven"), Loot.COMMON)
	var boss := _foe(w, p.pos + Vector2(40, 10), 20000.0, World.LICH)
	w._build_grid()
	var per_s := w.tune.boss_room_share * 20000.0
	w.bursts.append([boss.pos, 50000.0, p.slot])
	WorldCasting._update_bursts(w)
	var spent_at := w.time
	var was := boss.hp
	_step(w, int(w.tune.relic_raven_every / DT) + int(w.tune.relic_raven_flight / DT) + 3)
	var dive := 100.0 * w.tune.relic_boss_share * 20000.0
	var back := per_s * (boss.uncast_t - spent_at)
	assert_true(boss.uncast_t > spent_at and back < 0.5 * dive, "the room that came back (%.0f) is under the dive (%.0f)" % [back, dive])
	assert_near(was - boss.hp, back, 0.01, "the dive takes only the room that came back")
	assert_eq(w.record.used_by(0, "relic_raven"), 1, "the dive is credited")
	var c := _world()
	c.tune.relic_coal_chance = 1.0
	c.tune.relic_coal_dps = 600.0 / (c.tune.relic_boss_share * 20000.0)
	var s: World.Player = c.players[0]
	WorldRelics.give(c, s, _idx("coal"), Loot.COMMON)
	var lit := _foe(c, s.pos + Vector2(60, 0), 20000.0, World.LICH)
	c._build_grid()
	c.bursts.append([lit.pos, 50000.0, s.slot])
	WorldCasting._update_bursts(c)
	var spent := c.time
	WorldEnemies._damage_enemy(c, lit, 1.0, 0, Vector2.ZERO)
	assert_near(lit.burn_dps, 600.0, 0.01, "a burn of 600 a second")
	was = lit.hp
	_step(c, int(c.tune.relic_coal_secs / DT) + 4)
	var burnt := per_s * (lit.uncast_t - spent)
	assert_true(burnt < 0.5 * 600.0 * c.tune.relic_coal_secs, "the room that came back (%.0f) is under the burn" % burnt)
	assert_near(was - lit.hp, burnt, 0.01, "the burn takes only the room that came back between its ticks")


# ------------------------------------------------------------- the satchel --

## KEEP offers a relic below ULTRA RARE as it offers armour; an ULTRA RARE relic is a keepsake; a pocket and a
## keepsake carry relic keys through a hero's dict (a version 3 save), and the next run wears them.
func test_the_satchel_round_trip() -> void:
	assert_true(Results.find_ok([_idx("hydra"), Loot.EPIC]))
	assert_eq(Profile.keep_list([[_idx("coal"), Loot.RARE], [_idx("elixir"), Loot.EPIC], [_idx("obol"), Loot.ULTRA]]),
		[[_idx("coal"), Loot.RARE]], "a relic to keep; the ULTRA RARE one is a keepsake")
	var pocket := {"kind": Hero.POCKET_ARMOR, "key": "coal", "tier": Loot.RARE}
	assert_eq(Hero.clean_pocket(pocket), pocket)
	var h := Hero.make(Races.HUMAN, Classes.MAGE, 0)
	var d := h.to_dict()
	d["pockets"] = [pocket]
	d["keepsake"] = "obol"
	var back := Hero.from_dict(d)
	assert_eq(back.keepsake, "obol")
	assert_eq(back.pockets, [pocket])
	var w := _world()
	var p: World.Player = w.players[0]
	w.take_events()
	w.apply_hero(p, back.to_dict())
	assert_near(WorldRelics.power(p, Loot.RELIC_COAL), 1.5, 0.0001, "the kept relic at its tier")
	assert_near(WorldRelics.power(p, Loot.RELIC_OBOL), 2.0, 0.0001, "the keepsake at EPIC")
	assert_eq(int(w.keeps[0]), _idx("obol"))
	assert_true(w.relics_on)
	var prof := Profile.from_dict({"version": 3, "keepsakes": ["obol", "ward", "nope"]})
	assert_eq(prof.keepsakes, ["obol", "ward"])


# ------------------------------------------------------------ the plain run --

## A run where nobody holds a relic plays as before: no relic step, nothing in the hash, P_RELICS 0, no rng drawn.
func test_a_run_without_relics() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	_foe(w, p.pos + Vector2(30, 0))
	var h := []
	WorldRelics.hash_into(w, h)
	assert_eq(h, [])
	var state := w.rng.state
	WorldEnemies._damage_enemy(w, w.enemies[0], 1.0, 0, Vector2.ZERO)
	WorldRelics.relic_hurt(w, p)
	assert_eq(w.rng.state, state, "no draw")
	assert_eq(int(w.snapshot().p[World.P_RELICS]), 0)
	WorldRelics.give(w, p, _idx("raven"), Loot.COMMON)
	WorldRelics.hash_into(w, h)
	assert_eq(h.size(), 1, "hashed once she holds one")


## The autotest's --relic flag (films, the coverage robot): keys with an optional @tier, every wizard given them.
func test_the_relic_flag() -> void:
	assert_eq(WorldRelics.from_flag("coal,raven@3,nope"), [[_idx("coal"), Loot.COMMON], [_idx("raven"), Loot.LEGENDARY]])
	var w := _world(2)
	WorldRelics.give_all(w, WorldRelics.from_flag("hydra@2"))
	for p: World.Player in w.players.values():
		assert_near(WorldRelics.power(p, Loot.RELIC_HYDRA), 2.0)
