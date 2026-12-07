class_name DoomView
extends RefCounted
## Arena: THE LAST PAGE on screen, the words and decisions apart from the drawing (the Archlich's doom, Bosses.last_page).
## The snapshot's "boss_doom" is the seconds left (-1 when none is pending, which is also how it reads once the doom has
## fallen), so the view keeps the last value it saw. Static helpers, nothing drawn, no World read: a LAN client decides
## from the same snapshot it is sent.

## The omen banner comes when this many seconds are left, once a fight.
const OMEN_AT := 60.0
## The clock pulses in red under this many seconds left, and each second ticks with a sound under TICK_AT.
const WARN_AT := 30.0
const TICK_AT := 10.0
## The last seconds that toll a bell rather than the page's turn.
const TOLL_AT := 3
## A run that ends with the doom last seen this many seconds from its end (and the Archlich still standing) was lost to THE LAST PAGE.
const FELL_SLACK := 0.5
## How long the doom banner holds the screen before the results start, s.
const HOLD := 2.2
## The clock's pulse rate, Hz (its red breathes at this rate in the last WARN_AT s).
const PULSE_HZ := 2.0
## The omen's breath on the rim and runes: it swings from a dimmer pink to a lifted one, and its rate, Hz.
const BREATH_DIM := 0.45
const BREATH_LIFT := 0.2
const BREATH_HZ := 0.5


## The clock's text for `left` seconds: M:SS, rounding up so 0:00 only shows when the page turns.
static func clock_text(left: float) -> String:
	var s := maxi(0, ceili(left))
	return "%d:%02d" % [s / 60, s % 60]


## True in the last WARN_AT seconds, while a doom is pending.
static func urgent(left: float) -> bool:
	return left >= 0.0 and left <= WARN_AT


## True from the omen (OMEN_AT s left) while a doom is pending: the rim and runes breathe in her pink.
static func omened(left: float) -> bool:
	return left >= 0.0 and left <= OMEN_AT


## The pulse, 0..1, at `left` s and animation time `t`: in the last TICK_AT s a flash lands on each tick (it peaks as
## the second turns, its phase taken from `left`, and fades through it); before that a steady beat on `t`.
static func pulse(left: float, t: float) -> float:
	if left >= 0.0 and left <= TICK_AT:
		var f := left - floorf(left)
		return f * f
	return 0.5 + 0.5 * sin(t * TAU * PULSE_HZ)


## The digits' colour: bone-white while time is long; in the last WARN_AT s red, flashing toward white with the pulse.
static func ink(left: float, t: float) -> Color:
	if not urgent(left):
		return ArenaDrawBoss.BONE
	return ArenaDrawBoss.RED.lerp(Color.WHITE, pulse(left, t) * 0.55)


## The rim's and runes' colour: bone-white calm until the omen; from it `rim` (the bar's, her pink) breathing gently
## toward white; in the last WARN_AT s red and pulsing.
static func rim_ink(left: float, t: float, rim: Color) -> Color:
	if urgent(left):
		return rim.lerp(ArenaDrawBoss.RED, 0.6 + 0.4 * pulse(left, t))
	if omened(left):
		var k := 0.5 + 0.5 * sin(t * TAU * BREATH_HZ)
		return rim.darkened(BREATH_DIM * (1.0 - k)).lerp(Color.WHITE, BREATH_LIFT * k)
	return ArenaDrawBoss.BONE


## The omen's one crossing: it is due when a doom is pending, at most OMEN_AT s away, and not yet shown this fight.
static func omen_due(left: float, shown: bool) -> bool:
	return not shown and omened(left)


## The second to tick as the countdown passes it (TICK_AT s down to 1), or -1 for none: once a second, never once a
## frame, and not for a first value or the doom's own 0.
static func tick_second(prev: float, now: float) -> int:
	if prev < 0.0 or now <= 0.0 or now > TICK_AT:
		return -1
	var s := ceili(now)
	return s if s < ceili(prev) else -1


## Whether the sound for the last `second` s is the bell (the last TOLL_AT) rather than the page's turn.
static func tolls(second: int) -> bool:
	return second <= TOLL_AT


## While the clock runs (`left`, the snapshot's boss_doom, 0 or more) the run minutes keep quiet: the clock and its omen
## tell the time, where a minute's banner would only repeat Lore.MINUTES' last line ("HE IS COMING") over the fight.
static func minutes_quiet(left: float) -> bool:
	return left >= 0.0


## The run was lost to THE LAST PAGE: it is over, the Archlich still stands in the snapshot, the doom reads -1 now and
## was last seen at most FELL_SLACK s from its end.
static func fell(seen: float, now: float, over: bool, boss_standing: bool) -> bool:
	return over and boss_standing and now < 0.0 and seen >= 0.0 and seen <= FELL_SLACK
