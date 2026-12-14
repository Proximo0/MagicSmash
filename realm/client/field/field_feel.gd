class_name FieldFeel
extends RefCounted
## The field's feel on top of what the game says (docs/realm/client.md, "Feel"): the hit-stop (the figures hold
## still for a few frames on a big blow), the runs of sounds whose pitch climbs while they come quickly, and her
## kill streak. Pure: every time comes in as `now` (seconds), so a test can drive it.
##
## Hit-stop: a boss slain, an elite or a champion she is credited with, a crit that kills, a heavy blow on her, or
## a dozen of her kills in one tick each ask for a stop of a few frames. A horde must not freeze the screen, so
## stops are rationed twice: never two within STOP_GAP_S, and a budget that refills at STOP_SHARE of a second a
## second (at most STOP_BUDGET_S banked) pays for each one; a stop the budget cannot pay is skipped, not shortened.

## Stop lengths (s): a boss slain, an elite or champion slain, her crit that killed, a heavy blow on her, a crowd.
const STOP_BOSS_S: float = 0.14
const STOP_BIG_S: float = 0.07
const STOP_CRIT_S: float = 0.045
const STOP_HURT_S: float = 0.06
const STOP_CROWD_S: float = 0.05
## Her kills in one tick that make a crowd's stop.
const CROWD_KILLS: int = 12
const STOP_GAP_S: float = 0.35
const STOP_SHARE: float = 0.08
const STOP_BUDGET_S: float = 0.2
## Kill flags (FieldFx.ELITE 1, CHAMPION 2) and the boss's.
const BOSS_FLAG: int = 4

## Runs: a pitch climbs a step each time its sound plays while the plays come within the run's gap, along this
## scale (semitones: a minor pentatonic, dark but it climbs), and holds at the top; a pause starts again at the root.
const SCALE: Array[int] = [0, 3, 5, 7, 10, 12, 15, 17, 19, 22, 24]
## Her kill streak: kills she is credited with, none more than STREAK_GAP_S apart. Crossing a mark says so.
const STREAK_GAP_S: float = 2.5
const STREAK_MARKS: Array[int] = [25, 50, 100, 250, 500, 1000, 2500, 5000, 10000]

var stop_until: float = -1.0
## Stops granted and refused (the tests read them).
var stops: int = 0
var refused: int = 0
var streak: int = 0
var _budget: float = STOP_BUDGET_S
var _budget_at: float = 0.0
var _last_stop: float = -1000.0
var _streak_at: float = -1000.0
## name -> [count, last time].
var _runs: Dictionary = {}


## True while the figures hold still.
func stopped(now: float) -> bool:
	return now < stop_until


## Asks for a stop of `secs` from `now`: granted (true) unless one ran within STOP_GAP_S or the budget is short.
## A longer stop asked during a shorter one stretches it (paid for its extra length only).
func ask_stop(now: float, secs: float) -> bool:
	_budget = minf(_budget + maxf(now - _budget_at, 0.0) * STOP_SHARE, STOP_BUDGET_S)
	_budget_at = now
	if now < stop_until:
		var extra: float = now + secs - stop_until
		if extra <= 0.0 or extra > _budget:
			return false
		_budget -= extra
		stop_until = now + secs
		return true
	if now - _last_stop < STOP_GAP_S or secs > _budget:
		refused += 1
		return false
	_budget -= secs
	_last_stop = now
	stop_until = now + secs
	stops += 1
	return true


## The stop a tick's event rows ask for (RealmLink.event_rows; a kill's last int is 1 when it credits her), 0 none.
static func stop_of_events(ev: PackedInt32Array) -> float:
	var secs: float = 0.0
	var mine: int = 0
	for i in ev.size() / FieldFx.EV_STRIDE:
		var o: int = i * FieldFx.EV_STRIDE
		if ev[o] != FieldFx.EV_KILL:
			continue
		var flags: int = ev[o + 4]
		if flags & BOSS_FLAG:
			secs = maxf(secs, STOP_BOSS_S)
		if ev[o + 7] != 1:
			continue
		mine += 1
		if flags & (FieldFx.ELITE | FieldFx.CHAMPION):
			secs = maxf(secs, STOP_BIG_S)
	if mine >= CROWD_KILLS:
		secs = maxf(secs, STOP_CROWD_S)
	return secs


## The stop a frame's damage rows ask for (RealmLink.damage_rows: rank +4 a kill, +8 her crit): a crit that killed.
static func stop_of_damage(rows: PackedInt32Array) -> float:
	for i in rows.size() / 4:
		if rows[i * 4 + 3] & 12 == 12:
			return STOP_CRIT_S
	return 0.0


## The pitch of a run's `step`-th play (0 the root).
static func pitch_of(step: int) -> float:
	return pow(2.0, SCALE[clampi(step, 0, SCALE.size() - 1)] / 12.0)


## One more play of the run `name` at `now`: its step (0 after a pause longer than `gap`, else one more than last).
func run_step(name: String, now: float, gap: float) -> int:
	var r: Array = _runs.get(name, [-1, -1000.0])
	var step: int = int(r[0]) + 1 if now - float(r[1]) <= gap else 0
	_runs[name] = [step, now]
	return step


## Her credited kills of a tick at `now` added to the streak: the mark it crossed (0 none). A pause of more than
## STREAK_GAP_S since her last kill starts a new streak.
func add_kills(n: int, now: float) -> int:
	if n <= 0:
		return 0
	if now - _streak_at > STREAK_GAP_S:
		streak = 0
	_streak_at = now
	var before: int = streak
	streak += n
	var crossed: int = 0
	for m in STREAK_MARKS:
		if before < m and streak >= m:
			crossed = m
	return crossed


## Her credited kills in an event block.
static func mine_of(ev: PackedInt32Array) -> int:
	var n: int = 0
	for i in ev.size() / FieldFx.EV_STRIDE:
		var o: int = i * FieldFx.EV_STRIDE
		if ev[o] == FieldFx.EV_KILL and ev[o + 7] == 1:
			n += 1
	return n
