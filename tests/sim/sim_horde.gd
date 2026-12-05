extends "res://tests/sim/sim_base.gd"
## The horde at its peak: four bot wizards fight a full arena (Tuning.enemy_cap enemies, refilled by the horde)
## at minute 12, and World.step must stay inside its share of a 60 fps frame. Also reports when a 2-bot team
## first loses a life, which is the number balance work moves (bots dodge well, so treat it as a floor).

const SEED: int = 21
## Ticks measured at the peak, after a short settle.
const PEAK_TICKS: int = 600
## The peak is timed in this many equal windows and the cheapest one is the row's cost: the same code ran 2483 to
## 3217 us on one idle machine (a shared runner's neighbours, its clock speed), and that noise only ever adds. A
## real cost is in every window. The CPU clock ticks every 10 ms, 1.7% of a 200-tick window.
const PEAK_WINDOWS: int = 3
const SETTLE_TICKS: int = 60
## World.step's budget, microseconds of CPU time: a quarter of a 16.7 ms frame leaves room for drawing and the network.
## CPU time, not a stopwatch: a stopwatch also counts the time other processes hold the cores, so check_all failed
## this row 4 runs in 6 with no code change. Measured on one 4-core machine: alone 3.2-3.8 ms either way; beside
## 8 busy processes 7.9-8.5 ms by the stopwatch and 3.5-3.8 ms of CPU time.
const STEP_BUDGET_US: float = 4000.0
## tools/check_all.sh sets SIM_BUDGET_SCALE=2: beside its other Godot processes even CPU time rose to 5.1 ms (shared
## caches), so there only a gross regression fails. CI's sims-horde row runs alone and holds the real budget.
static func _budget_us() -> float:
	var scale: float = OS.get_environment("SIM_BUDGET_SCALE").to_float()
	return STEP_BUDGET_US * (scale if scale > 0.0 else 1.0)


## Survival probe: bots play until game over or this many minutes.
const SURVIVE_MINUTES: float = 8.0


func _bots(slots: Array) -> Dictionary:
	var bots: Dictionary = {}
	for s: int in slots:
		bots[s] = SmashBot.new(SEED + s)
	return bots


func _inputs(w: World, bots: Dictionary) -> Dictionary:
	var inputs: Dictionary = {}
	for s: int in bots:
		var inp: PackedFloat32Array = (bots[s] as SmashBot).decide_in_world(w, s)
		var p: World.Player = w.players[s]
		if not p.choices.is_empty():
			inp = SmashBot.with_pick(inp, p.choices, p.offer)
		inputs[s] = inp
	return inputs


## The mixed probe: the reserved bestiary kinds (stand-ins, default brains) join today's four in the crowd, and the
## floor is kept full of hazard rows (Hazards.CAP) of every hurting shape, so the budget holds with them on the field.
const MIXED_KINDS: Array = [World.GOBLIN, World.BAT, World.SLIME, World.SKELETON, Bestiary.BLOAT, Bestiary.COFFIN,
	Bestiary.GUARD, Bestiary.CINDERLING, Bestiary.CENSOR, Bestiary.HOUND, Bestiary.SHARD, Bestiary.SWORDS]
const MIXED_ROWS: Array = [Hazards.FIRE, Hazards.FLAME, Hazards.BLAST, Hazards.BEAM, Hazards.LANE]


## Tops the floor up to Hazards.CAP rows near the wizards (forced, so the regular caps do not thin it).
func _fill_hazards(w: World, rng: RandomNumberGenerator) -> void:
	var slots: Array = w.players.keys()
	while w.hazards.size() < Hazards.CAP:
		var p: World.Player = w.players[slots[rng.randi() % slots.size()]]
		var kind: int = MIXED_ROWS[rng.randi() % MIXED_ROWS.size()]
		var a: Vector2 = p.pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 120.0)
		var b: Vector2 = a + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(60.0, 200.0)
		var line: bool = Hazards.KINDS[kind][Hazards.K_SHAPE] == Hazards.LINE
		w.add_hazard(kind, a, b if line else a, rng.randf_range(5.0, 12.0) if line else rng.randf_range(13.0, 44.0),
			rng.randf_range(0.5, 2.0), rng.randf_range(1.0, 3.0), 0, 0, true)


## The wave 3 cast kinds, one four-wizard row each (docs/wave3_plan.md): every wizard holds the spell evolved (the
## cleave row: WHIRLWIND, its full circle) on top of the first six at level 3, so its cost is measured at the cap.
## A third value is THE STAR's level each wizard holds too: her missiles make every cast bigger (the vigil row with
## THE STAR II places twice the circles a cast, the RUNE CIRCLE's and CONSECRATION's, on the densest clusters). A fourth
## value true: LODESTAR (a bolt that hunts: some forty in the air) and THE HIGH PRIESTESS III (every second cast twice)
## on ARCANE BOLT, FIREBALL and FROST FAN only (the slots of a wizard late in the run: three spells and the evolved one).
const WAVE3_ROWS: Array = [["horde_bone_spear_4p", World.SP_BONE], ["horde_vigil_candle_4p", World.SP_CANDLE],
	["horde_cleave_4p", World.SP_CLEAVE], ["horde_vigil_star2_4p", World.SP_CANDLE, 2],
	["horde_lodestar_echo_4p", World.SP_ARCANE, 1, true]]


## The second evolutions row (CL § 52, A2: evolution id 2): each wizard holds a different spell's second evolution,
## the spell numbered as her seat (ARCANE BOLT, FIREBALL, FROST FAN, STORM: every spell that has one), at the top level.
const SECOND_ROW := "horde_second_evo_4p"
## _peak's `extra` for "the spell numbered as the wizard's seat".
const EXTRA_SEAT := -2


## The Overtime row (docs/content_list.md § 49, its S letter): the four wizards hold Overtime at its last step, half a
## minute in (WorldOvertime.stage after a booked win), so its horde, its elites and its health step are on the field.
const OT_ROW := "horde_overtime_4p"


## The cost of a step at the cap: every wizard holds the first six spells at level 3; `extra` >= 0 also gives each the
## spell numbered `extra` (EXTRA_SEAT: the one numbered as her seat) at the top level with its evolution `evo` (CL § 52,
## A2: 0 none, 1 the first, 2 the second; a spell without it holds none). "evo" in the result: every wizard holds it.
func _peak(mixed: bool = false, extra: int = -1, star: int = 0, lode: bool = false, overtime: bool = false, relics: bool = false,
		evo: int = 1) -> Dictionary:
	var slots: Array = [0, 1, 2, 3]
	# Enemies that cannot die keep the arena full, so the cost measured is the cost at the cap.
	var t := Tuning.new()
	t.enemy_hp_per_min = 50.0 # past the tuning range on purpose
	if relics: # a relic's damage is in foe health, so it would kill them: theirs is off and what runs each step is measured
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
	_top_up(w, rng, mixed)
	var held := true
	for p: World.Player in w.players.values():
		p.invuln = 99999.0
		for sp: int in range(World.SP_RUNE + 1): # the first six spells: the row as it was before wave 3
			p.upgrades[Upgrades.weapon_entry(sp)] = 3
		var ext: int = p.slot if extra == EXTRA_SEAT else extra
		if ext >= 0:
			p.upgrades[Upgrades.weapon_entry(ext)] = Spells.MAX_LEVEL
			if evo > 0 and Upgrades.evo_entry(ext, evo) >= 0:
				p.upgrades[Upgrades.evo_entry(ext, evo)] = 1
			held = held and Upgrades.evo_of(p.upgrades, ext) == evo
		if star > 0:
			p.upgrades[Upgrades.STAR] = star
		if lode:
			p.upgrades.erase(Upgrades.evo_entry(extra))
			p.upgrades[Upgrades.E_LODESTAR] = 1
			p.upgrades[Upgrades.PRIESTESS] = 3
			for sp: int in range(World.SP_FROST + 1, World.SP_RUNE + 1): # a wizard holds four spells at most: three here
				p.upgrades.erase(Upgrades.weapon_entry(sp))
		if relics: # every relic at ULTRA RARE (CL § 55): the raven dives, the coal's burns tick on the foes that cannot die
			for r: int in range(Loot.RELIC_COUNT):
				WorldRelics.give(w, p, Loot.relic_index(r), Loot.ULTRA)
	if overtime:
		WorldOvertime.stage(w, (w.tune.ot_minutes - 0.5) * 60.0)
		w.take_events()
	var bots := _bots(slots)
	for _i: int in range(SETTLE_TICKS):
		if mixed:
			_fill_hazards(w, rng)
		w.step(DT, _inputs(w, bots))
	var low: int = 1 << 30
	var rows_low: int = Hazards.CAP
	var us: float = INF
	var wall: float = INF
	var by_cpu := true
	var per: int = PEAK_TICKS / PEAK_WINDOWS
	for _win: int in range(PEAK_WINDOWS):
		var c0: int = _cpu_usec()
		var t0: int = Time.get_ticks_usec()
		for _i: int in range(per):
			if mixed:
				_fill_hazards(w, rng)
				rows_low = mini(rows_low, w.hazards.size())
			w.step(DT, _inputs(w, bots))
			w.take_events()
			low = mini(low, w.enemies.size())
		var win_wall: float = float(Time.get_ticks_usec() - t0) / per
		var c1: int = _cpu_usec()
		by_cpu = by_cpu and c0 >= 0 and c1 >= 0
		wall = minf(wall, win_wall)
		us = minf(us, float(c1 - c0) / per if by_cpu else win_wall)
	return {"us": us if by_cpu else wall, "wall": wall, "by_cpu": by_cpu, "low": low, "rows": rows_low,
		"ot": w.ot_state == WorldOvertime.OT_ON and w.ot_step == int(w.tune.ot_minutes), "evo": held}


## Fills the arena to Tuning.enemy_cap foes at random spots (MIXED_KINDS when `mixed`, else the four first kinds in
## turn).
static func _top_up(w: World, rng: RandomNumberGenerator, mixed: bool) -> void:
	var i := w.enemies.size()
	while w.enemies.size() < int(w.tune.enemy_cap):
		var at := Vector2(rng.randf_range(G.ARENA.position.x + 20, G.ARENA.end.x - 20),
			rng.randf_range(G.ARENA.position.y + 20, G.ARENA.end.y - 20))
		w.spawn_enemy(MIXED_KINDS[i % MIXED_KINDS.size()] if mixed else [World.GOBLIN, World.BAT, World.SLIME, World.SKELETON][i % 4], 0, at)
		i += 1


## CPU time this process has used so far, microseconds, or -1 where the OS does not say (anything but Linux; the
## budget then falls back to the stopwatch). From /proc/self/stat: fields 14 and 15 are user and system time in
## clock ticks of 10 ms, so over the 10 s measured here the reading is good to about 0.1%.
static func _cpu_usec() -> int:
	var f := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if f == null:
		return -1
	# The process name (field 2, in brackets) may hold spaces, so count fields from the bracket that ends it.
	var tail: PackedStringArray = f.get_line().rsplit(") ", true, 1)
	if tail.size() < 2:
		return -1
	var fields: PackedStringArray = tail[1].split(" ")
	if fields.size() < 13:
		return -1
	return (int(fields[11]) + int(fields[12])) * 10000


func _survive(slots: Array) -> Dictionary:
	var w := World.new(slots, SEED)
	var bots := _bots(slots)
	var lives_lost_at: float = -1.0
	var start_lives: int = 3 * slots.size()
	for _i: int in range(int(SURVIVE_MINUTES * 60.0 / DT)):
		w.step(DT, _inputs(w, bots))
		w.take_events()
		if lives_lost_at < 0.0:
			var lives: int = 0
			for p: World.Player in w.players.values():
				lives += p.lives
			if lives < start_lives:
				lives_lost_at = w.wave_time
		if w.phase == World.PH_GAMEOVER:
			break
	return {"t": w.wave_time, "first_loss": lives_lost_at, "over": w.phase == World.PH_GAMEOVER}


func run() -> Array:
	var peak := _peak()
	var cap: int = int(Tuning.shared().enemy_cap)
	var rows: Array = [
		row("horde_peak_cost_4p", peak.us <= _budget_us() and peak.low >= cap / 2,
			"us_per_step=%.0f %s (budget %.0f, stopwatch %.0f) enemies>=%d of cap %d" % [
				peak.us, "cpu" if peak.by_cpu else "stopwatch", _budget_us(), peak.wall, peak.low, cap]),
	]
	var mixed := _peak(true)
	rows.append(row("horde_mixed_cost_4p", mixed.us <= _budget_us() and mixed.low >= cap / 2,
		"us_per_step=%.0f %s (budget %.0f, stopwatch %.0f) enemies>=%d hazard rows>=%d with %d kinds" % [
			mixed.us, "cpu" if mixed.by_cpu else "stopwatch", _budget_us(), mixed.wall, mixed.low, mixed.rows, MIXED_KINDS.size()]))
	for r: Array in WAVE3_ROWS:
		var k := _peak(false, int(r[1]), int(r[2]) if r.size() > 2 else 0, r.size() > 3 and bool(r[3]))
		rows.append(row(str(r[0]), k.us <= _budget_us() and k.low >= cap / 2,
			"us_per_step=%.0f %s (budget %.0f, stopwatch %.0f) enemies>=%d of cap %d" % [
				k.us, "cpu" if k.by_cpu else "stopwatch", _budget_us(), k.wall, k.low, cap]))
	var second := _peak(false, EXTRA_SEAT, 0, false, false, false, 2)
	rows.append(row(SECOND_ROW, second.us <= _budget_us() and second.low >= cap / 2 and second.evo,
		"us_per_step=%.0f %s (budget %.0f, stopwatch %.0f) enemies>=%d of cap %d second_evolution_each=%s" % [
			second.us, "cpu" if second.by_cpu else "stopwatch", _budget_us(), second.wall, second.low, cap, second.evo]))
	var ot := _peak(false, -1, 0, false, true)
	rows.append(row(OT_ROW, ot.us <= _budget_us() and ot.low >= cap / 2 and ot.ot,
		"us_per_step=%.0f %s (budget %.0f, stopwatch %.0f) enemies>=%d of cap %d overtime_last_step=%s" % [
			ot.us, "cpu" if ot.by_cpu else "stopwatch", _budget_us(), ot.wall, ot.low, cap, ot.ot]))
	# Every wizard holds all eight relics at ULTRA RARE (their damage off): the ravens and the burns at the cap.
	var rel := _peak(false, -1, 0, false, false, true)
	rows.append(row("horde_relics_4p", rel.us <= _budget_us() and rel.low >= cap / 2,
		"us_per_step=%.0f %s (budget %.0f, stopwatch %.0f) enemies>=%d of cap %d, all eight relics each" % [
			rel.us, "cpu" if rel.by_cpu else "stopwatch", _budget_us(), rel.wall, rel.low, cap]))
	for n: int in [2]:
		var slots: Array = range(n)
		var s := _survive(slots)
		rows.append(row("survival_%dp" % n, null, "survived=%s first_life_lost=%s over=%s" % [
			_sim_clock(s.t), _sim_clock(s.first_loss) if s.first_loss >= 0.0 else "never", s.over]))
	return rows


static func _sim_clock(secs: float) -> String:
	var t: int = int(secs)
	return "%d:%02d" % [t / 60, t % 60]
