class_name WorldOvertime
extends RefCounted
## Overtime for World (`overtime`, docs/content_list.md § 49). Once the Archlich has fallen and the victory countdown
## has run, a run whose host profile holds THE LAST LICH (World.ot_open, apply_meta's "overtime") offers it for
## tune.ot_offer s and seat 1 decides (World.choose_overtime: the host's arena hears her pad or keys). Yes books the
## win first (EV_RESULTS and EV_BOOKED, what a game over would book), so a fall in Overtime loses nothing; then the
## horde returns with the mix and size it had when the Archlich fell (act III; WorldWaves._overtime_horde), an elite
## every tune.ot_elite_every s and no boss, each minute one ladder step harder (hp_mul, horde_mul). At tune.ot_minutes
## THE TOWER HOLDS: the field clears and the results follow tune.ot_hold s later. No, or the offer running out, ends
## the run as it always ended. Static helpers; the first argument is the World.

## Where Overtime stands (World.ot_state): never offered, offered, refused (or the offer ran out), played, held.
const OT_NONE := 0
const OT_OFFER := 1
const OT_DECLINED := 2
const OT_ON := 3
const OT_HELD := 4
## What EV_OVERTIME tells (its a): the offer opens (b its seconds), seat 1 said no or the offer ran out (b 1 when it
## ran out), Overtime begins (b its step: 1, a staged one's own), a new minute (b its step), THE TOWER HOLDS (b the
## last step).
const OTE_OFFER := 0
const OTE_NO := 1
const OTE_BEGIN := 2
const OTE_MINUTE := 3
const OTE_HOLDS := 4
## The snapshot's "ot" row, sent only once Overtime has been offered: its state, the offer's seconds left, Overtime's
## seconds and its step.
const F_STATE := 0
const F_LEFT := 1
const F_TIME := 2
const F_STEP := 3
const FLOATS := 4
## A staged Overtime (stage: --overtime, the coverage robot) won its run this long after the Archlich came, s; a staged
## offer (stage_offer: --overtime=offer) opens this long after its victory.
const STAGED_FIGHT := 60.0
const STAGED_VICTORY := 1.5


## Overtime's step on enemy health: 1 + tune.ot_hp_step x the step while it is played, else 1 (WorldWaves._hp_scale).
static func hp_mul(w: World) -> float:
	return 1.0 + w.tune.ot_hp_step * w.ot_step if w.ot_state == OT_ON else 1.0


## Overtime's step on the horde's budget: 1 + tune.ot_horde_step x the step while it is played, else 1.
static func horde_mul(w: World) -> float:
	return 1.0 + w.tune.ot_horde_step * w.ot_step if w.ot_state == OT_ON else 1.0


## The victory countdown ran out (World.step): opens the offer once when Overtime is open. True while the run waits
## for seat 1.
static func _offer(w: World) -> bool:
	if not w.ot_open or w.ot_state != OT_NONE:
		return w.ot_state == OT_OFFER
	w.ot_state = OT_OFFER
	w.ot_left = w.tune.ot_offer
	var c := w.party_center()
	w.emit(World.EV_OVERTIME, c.x, c.y, OTE_OFFER, w.tune.ot_offer)
	return true


## While the offer is up its clock runs and the end waits (World.step); running out is a no. True while it holds.
static func _holds_the_end(w: World, dt: float) -> bool:
	if w.ot_state != OT_OFFER:
		return false
	w.ot_left -= dt
	if w.ot_left > 0.0:
		return true
	w.ot_left = 0.0
	_decline(w, true)
	return false


## Seat 1's answer (World.choose_overtime): true when the offer was up and is now decided.
static func choose(w: World, yes: bool) -> bool:
	if w.ot_state != OT_OFFER or w.phase == World.PH_GAMEOVER:
		return false
	if yes:
		_begin(w)
	else:
		_decline(w, false)
	return true


static func _decline(w: World, ran_out: bool) -> void:
	w.ot_state = OT_DECLINED
	var c := w.party_center()
	w.emit(World.EV_OVERTIME, c.x, c.y, OTE_NO, 1 if ran_out else 0)


## Overtime begins: the win is booked with the record and a game over's numbers as they stand (EV_RESULTS, then
## EV_BOOKED), then the fight is on again from the Archlich's minute, `secs` into Overtime (0, or a staged one's), at
## that time's step.
static func _begin(w: World, secs: float = 0.0) -> void:
	var so_far := w.run_so_far()
	w.emit(World.EV_RESULTS, 0, 0, so_far.results, 0)
	w.emit(World.EV_BOOKED, w.wave_time, w.total_kills(), w.total_score(), w.liches_slain)
	w.won = false
	w.victory_t = 0.0
	w.ot_state = OT_ON
	w.ot_left = 0.0
	w.ot_time = secs
	w.ot_step = ot_step_at(w, secs)
	w.ot_elite_t = 0.0
	w.ot_from = w.wave_time
	w.ot_kills = w.total_kills()
	w.horde_budget = 0.0
	w._next_group = []
	var c := w.party_center()
	w.emit(World.EV_OVERTIME, c.x, c.y, OTE_BEGIN, w.ot_step)


## One tick of Overtime (World._fight, in place of the run's minutes and horde): its clock, one step a minute, its
## horde, and THE TOWER HOLDS at tune.ot_minutes. The use counter "overtime" (the coverage robot's row) is credited
## where it acts: each group its horde sends (WorldWaves._overtime_horde) and each step it climbs.
static func _tick(w: World, dt: float) -> void:
	w.ot_time += dt
	if w.ot_time >= w.tune.ot_minutes * 60.0:
		_hold(w)
		return
	var step := ot_step_at(w, w.ot_time)
	if step > w.ot_step:
		w.ot_step = step
		w.record.use("overtime")
		var c := w.party_center()
		w.emit(World.EV_OVERTIME, c.x, c.y, OTE_MINUTE, step)
	WorldWaves._overtime_horde(w, dt)


## Overtime's step `secs` into it: one a minute, from 1, at most tune.ot_minutes.
static func ot_step_at(w: World, secs: float) -> int:
	return mini(1 + int(secs / 60.0), int(w.tune.ot_minutes))


## THE TOWER HOLDS: the field clears, the fallen rise, everyone is safe, and the results follow tune.ot_hold s later
## (World.step's victory countdown; the offer is not made again).
static func _hold(w: World) -> void:
	w.ot_time = w.tune.ot_minutes * 60.0
	w.ot_state = OT_HELD
	w.won = true
	w.victory_t = w.tune.ot_hold
	for o: World.Enemy in w.enemies:
		if not o.dead:
			o.dead = true
			w.emit(World.EV_DIE, o.pos.x, o.pos.y - o.r, o.type, -1)
	for s: World.EShot in w.eshots:
		s.dead = true
	w.spawn_queue.clear()
	w.horde_budget = 0.0
	w._next_group = []
	w.clear_hazards(true)
	WorldPlayers.raise_fallen(w, -1)
	for q: World.Player in w.players.values():
		q.invuln = maxf(q.invuln, w.tune.ot_hold + 1.0)
	var c := w.party_center()
	w.emit(World.EV_OVERTIME, c.x, c.y, OTE_HOLDS, w.ot_step)


## What the record says of Overtime: its seconds, step, kills and whether THE TOWER HELD ({} when none was played).
static func record_of(w: World) -> Dictionary:
	if w.ot_state != OT_ON and w.ot_state != OT_HELD:
		return {}
	return {"secs": w.ot_time, "step": w.ot_step, "kills": w.total_kills() - w.ot_kills, "held": w.ot_state == OT_HELD}


## The run ends (World._end_run): the record keeps how far Overtime went.
static func _note_end(w: World) -> void:
	var ot := record_of(w)
	if not ot.is_empty():
		w.record.overtime = ot


## World.run_so_far's record (`rec`, a to_dict copy) with Overtime as it stands, the World untouched.
static func so_far(w: World, rec: Dictionary) -> void:
	var ot := record_of(w)
	if not ot.is_empty():
		rec["overtime"] = ot


## The snapshot's "ot" row (F_*), only once Overtime has been offered, so a run without it is as it always was.
static func snapshot_ot(w: World, snap: Dictionary) -> void:
	if w.ot_state != OT_NONE:
		snap["ot"] = PackedFloat32Array([w.ot_state, w.ot_left, w.ot_time, w.ot_step])


## --overtime and the coverage robot (tests/bot/cover/boss_rewards.gd): a fresh run is staged as won at the Archlich's
## minute and goes straight into Overtime, `secs` into it, with the booking a real yes makes.
static func stage(w: World, secs: float = 0.0) -> void:
	_stage_win(w)
	w.ot_state = OT_OFFER
	_begin(w, clampf(secs, 0.0, w.tune.ot_minutes * 60.0 - 1.0))


## --overtime=offer: a fresh run is staged as just won (EV_VICTORY), so the offer opens STAGED_VICTORY s into the
## fight (once the doors are open).
static func stage_offer(w: World) -> void:
	_stage_win(w)
	w.victory_t = STAGED_VICTORY
	for q: World.Player in w.players.values():
		q.invuln = maxf(q.invuln, STAGED_VICTORY + 1.0)
	var c := w.party_center()
	w.emit(World.EV_VICTORY, c.x, c.y, (w.players.keys() as Array).min() if not w.players.is_empty() else 0, 0)


## A run staged as won at the Archlich's minute: the clock, the minute, every boss slain, the record's win moment, an
## open Overtime.
static func _stage_win(w: World) -> void:
	w.wave = w.final_minute()
	w.wave_time = maxf(w.wave_time, Bosses.final_time(w.schedule) + STAGED_FIGHT)
	w._final_called = true
	w.liches_slain = maxi(w.liches_slain, w.schedule.size())
	var first: int = (w.players.keys() as Array).min() if not w.players.is_empty() else 0
	w.record.note(w.wave_time, Results.M_ARCHLICH, first)
	w.won = true
	w.ot_open = true
