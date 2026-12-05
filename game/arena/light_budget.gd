class_name LightBudget
extends RefCounted
## Arena: the light budget. When many additive things (bolts, flashes, shots, sparks) overlap, each one's light is
## capped so the sum stays about what `knee` of them give: the screen never washes to white and the monsters under the
## magic stay readable. Pure maths: `ArenaDrawFx`, `Fx` and `ArenaDrawEnemies` ask it, each with its own knee.

## The share of its light each of `count` overlapping things keeps: 1 up to `knee` of them, then `knee / count`, never
## below `floor_share` (a big spell still shows).
static func share(count: float, knee: float, floor_share: float) -> float:
	if count <= knee or knee <= 0.0:
		return 1.0
	return maxf(floor_share, knee / count)


## How busy the screen is, 0 (every kind within its knee, today's look) to 1 (every kind held to its floor): the lowest
## of the shares of the kinds, turned round, from `1` down to `floor_share`.
static func busy(lowest_share: float, floor_share: float) -> float:
	if lowest_share >= 1.0 or floor_share >= 1.0:
		return 0.0
	return clampf((1.0 - lowest_share) / (1.0 - floor_share), 0.0, 1.0)


## A value that goes from `calm` (busy 0) to `busy_value` (busy 1): the white a hit flash lays over a foe.
static func mix(busy_level: float, calm: float, busy_value: float) -> float:
	return lerpf(calm, busy_value, clampf(busy_level, 0.0, 1.0))
