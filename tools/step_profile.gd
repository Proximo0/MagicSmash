extends RefCounted
## Where a World.step goes at the enemy cap: four bot wizards among Tuning.enemy_cap enemies that cannot die (the
## horde sim's peak), each phase of the step timed apart, one line per loadout. Every wizard holds the loadout's
## spells at the top level, evolved as the loadout says.
##   godot --headless --path . -s tools/tool.gd -- step_profile [--sets=4/1,2,4/6,1:2,2,4] [--evo=1] [--relics]
##       [--ticks=600]
## --sets: loadouts split by "/", each a list of World.SP_* numbers (default: each spell alone, then four legal
## four-spell loadouts). A number may carry its evolution id after a colon (CL § 52, A2: 0 none, 1 the first, 2 the
## second); --evo is the id of the rest (default 1). A spell without that evolution holds the highest it has below it.
## --relics: every wizard also holds all eight relics at ULTRA RARE, their damage off as sim_horde's relics row has it
## (the foes must not die), so the ravens, fangs and burns run every step.
## Columns are microseconds per step by the stopwatch, so run it on an idle box and read the lowest of a few runs.
## `hash` is the world's state hash after the run: an exact optimisation leaves it as it was.
## It repeats World.step's body: keep the two in step when the order of a step changes.

const SEED: int = 21
const DT: float = 1.0 / 60.0
const SETTLE: int = 60
const NAMES: Array = ["bots", "pre", "grid", "players", "sep", "enemies", "hazards", "gifts", "echoes", "shots", "runes",
	"bursts", "relics", "eshots", "pickups", "filter"]
const DEFAULT_SETS: Array = [[0], [1], [2], [3], [4], [5], [6], [7], [8], [1, 2, 3, 4], [6, 1, 2, 4], [7, 1, 2, 4],
	[4, 5, 0, 2]]


func run(args: PackedStringArray) -> int:
	var sets: Array = DEFAULT_SETS
	var ticks: int = 600
	var evo: int = 1
	var relics: bool = false
	for a: String in args:
		if a.begins_with("--sets="):
			sets = []
			for part: String in a.trim_prefix("--sets=").split("/"):
				var one: Array = []
				for x: String in part.split(","):
					one.append(x)
				sets.append(one)
		elif a.begins_with("--ticks="):
			ticks = maxi(1, int(a.trim_prefix("--ticks=")))
		elif a.begins_with("--evo="):
			evo = clampi(int(a.trim_prefix("--evo=")), 0, 2)
		elif a == "--relics":
			relics = true
	for loadout: Array in sets:
		_profile(_held(loadout, evo), ticks, relics)
	return 0


## [[spell, evolution id], ...] from a loadout's entries ("6", "1:2" or plain numbers): each id as written, else
## `evo`, lowered to the highest evolution the spell has.
static func _held(loadout: Array, evo: int) -> Array:
	var out: Array = []
	for x: Variant in loadout:
		var s := str(x)
		var sp := int(s.get_slice(":", 0))
		var id := clampi(int(s.get_slice(":", 1)), 0, 2) if s.contains(":") else evo
		while id > 0 and Upgrades.evo_entry(sp, id) < 0:
			id -= 1
		out.append([sp, id])
	return out


func _profile(held: Array, ticks: int, relics: bool) -> void:
	var slots: Array = [0, 1, 2, 3]
	var t := Tuning.new()
	t.enemy_hp_per_min = 50.0 # past the tuning range on purpose: nothing dies, the arena stays full
	if relics: # a relic's damage is in foe health, so it would kill them (sim_horde's relics row)
		t.relic_mjolnir_dmg = 0.0
		t.relic_raven_dmg = 0.0
		t.relic_hydra_dmg = 0.0
		t.relic_coal_dps = 0.0
	var w := World.new(slots, SEED, t)
	w.phase = World.PH_FIGHT
	w.wave = 12
	w.wave_time = 11.0 * 60.0
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for i: int in range(int(w.tune.enemy_cap)):
		var at := Vector2(rng.randf_range(G.ARENA.position.x + 20, G.ARENA.end.x - 20),
			rng.randf_range(G.ARENA.position.y + 20, G.ARENA.end.y - 20))
		w.spawn_enemy([World.GOBLIN, World.BAT, World.SLIME, World.SKELETON][i % 4], 0, at)
	var bots: Dictionary = {}
	for p: World.Player in w.players.values():
		p.invuln = 99999.0
		p.upgrades.clear()
		for h: Array in held:
			p.upgrades[Upgrades.weapon_entry(int(h[0]))] = Spells.MAX_LEVEL
			if int(h[1]) > 0:
				p.upgrades[Upgrades.evo_entry(int(h[0]), int(h[1]))] = 1
		WorldCasting._refresh_spell(w, p)
		if relics:
			for r: int in range(Loot.RELIC_COUNT):
				WorldRelics.give(w, p, Loot.relic_index(r), Loot.ULTRA)
		bots[p.slot] = SmashBot.new(SEED + p.slot)
	var acc: Array[int] = []
	acc.resize(NAMES.size())
	acc.fill(0)
	var shots_sum: int = 0
	var runes_sum: int = 0
	var hits: int = 0
	for i: int in range(SETTLE + ticks):
		var on: bool = i >= SETTLE
		var k: int = 0
		var a: int = Time.get_ticks_usec()
		var inputs: Dictionary = {}
		for s: int in bots:
			var inp: PackedFloat32Array = (bots[s] as SmashBot).decide_in_world(w, s)
			var p: World.Player = w.players[s]
			if not p.choices.is_empty():
				inp = SmashBot.with_pick(inp, p.choices, p.offer)
			inputs[s] = inp
		a = _lap(acc, k, a, on)
		k += 1
		var dt: float = WorldWaves.paced(w, DT)
		inputs = WorldApprentices.with_inputs(w, inputs)
		WorldLevels._update_levelups(w, inputs)
		w.time += dt
		w._tick += 1
		for d: int in 4:
			w.door_open[d] = maxf(0.0, w.door_open[d] - dt)
		w._fight(dt)
		a = _lap(acc, k, a, on)
		k += 1
		w._build_grid()
		w._plist.assign(w.players.values())
		a = _lap(acc, k, a, on)
		k += 1
		for p: World.Player in w.players.values():
			WorldPlayers._update_player(w, p, dt, inputs.get(p.slot, PackedFloat32Array()))
		a = _lap(acc, k, a, on)
		k += 1
		WorldEnemies._sep_fill(w)
		a = _lap(acc, k, a, on)
		k += 1
		for e: World.Enemy in w.enemies:
			if not e.dead:
				WorldEnemies._update_enemy(w, e, dt)
		a = _lap(acc, k, a, on)
		k += 1
		WorldHazards._update_hazards(w, dt)
		a = _lap(acc, k, a, on)
		k += 1
		Bosses._update_gifts(w, dt)
		a = _lap(acc, k, a, on)
		k += 1
		WorldCastEcho._update_echoes(w)
		a = _lap(acc, k, a, on)
		k += 1
		WorldCastBolts._update_shots(w, dt)
		a = _lap(acc, k, a, on)
		k += 1
		WorldCastCircles._update_runes(w, dt)
		a = _lap(acc, k, a, on)
		k += 1
		WorldCasting._update_bursts(w)
		a = _lap(acc, k, a, on)
		k += 1
		WorldRelics.relics_step(w, dt)
		a = _lap(acc, k, a, on)
		k += 1
		WorldEnemies._update_eshots(w, dt)
		a = _lap(acc, k, a, on)
		k += 1
		WorldDrops._update_pickups(w, dt)
		WorldDrops._update_urns(w)
		a = _lap(acc, k, a, on)
		k += 1
		w.enemies = w.enemies.filter(func(e: World.Enemy) -> bool: return not e.dead)
		w.shots = w.shots.filter(func(s: World.Shot) -> bool: return not s.dead)
		w.runes = w.runes.filter(func(c: World.Rune) -> bool: return c.age < c.life)
		w.eshots = w.eshots.filter(func(s: World.EShot) -> bool: return not s.dead)
		WorldPlayers._last_stand(w)
		var events: Array = w.take_events()
		a = _lap(acc, k, a, on)
		if on:
			shots_sum += w.shots.size()
			runes_sum += w.runes.size()
			for ev: Array in events:
				if ev[0] == World.EV_HIT:
					hits += 1
	var names: PackedStringArray = []
	for h: Array in held:
		names.append("%d:%d" % [h[0], h[1]])
	var line: String = "STEP [%s]%s" % [", ".join(names), " relics" if relics else ""]
	var step: int = 0
	for i: int in range(NAMES.size()):
		line += "  %s %d" % [NAMES[i], acc[i] / ticks]
		if i > 0:
			step += acc[i] / ticks
	print("%s | step %d (without bots)  shots %.1f circles %.1f hits %.1f  hash %d" % [
		line, step, float(shots_sum) / ticks, float(runes_sum) / ticks, float(hits) / ticks, w.state_hash()])


static func _lap(acc: Array[int], k: int, since: int, on: bool) -> int:
	var now: int = Time.get_ticks_usec()
	if on:
		acc[k] += now - since
	return now
