class_name FieldSky
extends RefCounted
## The hour and the weather over the fields (28 Dec 2026, round 5). Both come from the real clock (UTC seconds), so
## every hero in the realm, on any machine, sees the same dawn, the same night and the same rain without a word on
## the wire: a day lasts DAY_S (24 minutes), and each field's weather changes every WEATHER_S, picked by a hash of
## the field and the slot. The look only: the rules and the horde do not change with the hour or the weather.
## Drawn by FieldAir (the dark, its lit pools, dawn and dusk, rain, fog, wind, snow, ash, fireflies), the ground
## (stars in the water, grass in the wind), FieldWild (bats at dusk, birds by day) and FieldClock (the dial).
## Dev and filming: `--day-s=N` makes a day N s long, `--hour=H` starts it at hour H (0..24), `--weather=rain` (clear,
## rain, storm, fog, wind, snow, ash) holds one weather.

## A day, s of real time.
const DAY_S: float = 1440.0
## The parts of a day (share of it from midnight): night ends, dawn ends, dusk begins, night begins. Darker than
## half for about a third of the day (8 of the 24 minutes), so most of a session is light enough to read.
const DAWN_FROM: float = 0.11
const DAY_FROM: float = 0.19
const DUSK_FROM: float = 0.75
const NIGHT_FROM: float = 0.83
const NIGHT: int = 0
const DAWN: int = 1
const DAY: int = 2
const DUSK: int = 3
const PART_NAMES: Array[String] = ["NIGHT", "DAWN", "DAY", "DUSK"]
## Dawn's rose-gold and dusk's ember over the field.
const DAWN_COL := Color(1.0, 0.62, 0.48)
const DUSK_COL := Color(1.0, 0.42, 0.18)

## Weather kinds.
const CLEAR: int = 0
const RAIN: int = 1
const STORM: int = 2
const FOG: int = 3
const WIND: int = 4
const FLAKES: int = 5
## What each kind brings: rain, fog, wind, flakes (snow or ash), lightning (0 or 1).
const KINDS: Array = [
	[0.0, 0.0, 0.15, 0.0, 0.0],
	[0.32, 0.25, 0.3, 0.0, 0.0],
	[0.55, 0.2, 0.75, 0.0, 1.0],
	[0.0, 1.0, 0.05, 0.0, 0.0],
	[0.0, 0.0, 1.0, 0.0, 0.0],
	[0.0, 0.25, 0.55, 1.0, 0.0],
]
## Each field's odds of each kind (0 THE FOOL'S ROAD .. 5 THE WORLD'S EDGE): clear, rain, storm, fog, wind, flakes.
## THE HERMIT'S PEAKS' flakes are snow, THE WORLD'S EDGE's are ash.
const ODDS: Array = [
	[3, 2, 1, 1, 3, 0],
	[2, 3, 2, 2, 1, 0],
	[1, 3, 2, 4, 0, 0],
	[2, 0, 0, 2, 2, 4],
	[3, 1, 2, 2, 2, 0],
	[1, 0, 2, 1, 2, 4],
]
## The weather's names for the dial (flakes by field: snow in the peaks, ash at the edge).
const KIND_NAMES: Array[String] = ["CLEAR", "RAIN", "STORM", "FOG", "WIND", "SNOW"]
## A spell of weather lasts this long (s); the next one blows in over the last BLEND_S of it.
const WEATHER_S: float = 210.0
const BLEND_S: float = 30.0

## The length of a day and the clock's offset (s), set by the dev flags.
static var day_s: float = DAY_S
static var offset_s: float = 0.0
## `--weather=NAME` (dev, filming): this kind in every spell (-1: the clock's).
static var forced: int = -1


## Seconds on the shared clock.
static func now_s() -> float:
	return Time.get_unix_time_from_system() + offset_s


## `--day-s=N` and `--hour=H` (dev, filming): a day N s long, and the clock set so it is hour H now.
static func set_dev(day_len: float, hour: float) -> void:
	if day_len > 0.0:
		day_s = day_len
	offset_s = 0.0
	if hour >= 0.0:
		var t: float = Time.get_unix_time_from_system()
		offset_s = hour / 24.0 * day_s - fmod(t, day_s)


## The dev flags straight from the command line (the shell's town, which has no flag parser of its own for them):
## `--day-s=N`, `--hour=H`, `--weather=NAME`, or HH_HOUR / HH_DAY_S in the environment. Nothing given: nothing
## changes.
static func from_args() -> void:
	var day_len: float = -1.0
	var hour: float = -1.0
	for a: String in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"day-s":
				day_len = float(kv[1])
			"hour":
				hour = float(kv[1])
			"weather":
				force_weather(kv[1])
	# The same from the environment (HH_HOUR, HH_DAY_S): for test runs whose flags are not ours, such as
	# `HH_HOUR=12 realm/check_client.sh` for the town's shots by day.
	if hour < 0.0 and not OS.get_environment("HH_HOUR").is_empty():
		hour = float(OS.get_environment("HH_HOUR"))
	if day_len < 0.0 and not OS.get_environment("HH_DAY_S").is_empty():
		day_len = float(OS.get_environment("HH_DAY_S"))
	if day_len > 0.0 or hour >= 0.0:
		set_dev(day_len, hour)


## `--weather=NAME`: one of KIND_NAMES (lower case; "ash" is FLAKES too), or anything else for the clock's own.
static func force_weather(name: String) -> void:
	var up: String = name.to_upper()
	forced = FLAKES if up == "ASH" else KIND_NAMES.find(up)


## Where in the day `t` falls: 0 midnight, 0.5 noon.
static func day_at(t: float) -> float:
	return fposmod(t, day_s) / day_s


## The part of the day at `u` (NIGHT, DAWN, DAY, DUSK).
static func part(u: float) -> int:
	if u < DAWN_FROM or u >= NIGHT_FROM:
		return NIGHT
	if u < DAY_FROM:
		return DAWN
	if u < DUSK_FROM:
		return DAY
	return DUSK


## How dark it is at `u`: 0 by day, 1 at night, easing through dawn and dusk.
static func dark(u: float) -> float:
	return clampf(1.0 - smoothstep(DAWN_FROM, DAY_FROM, u) + smoothstep(DUSK_FROM, NIGHT_FROM, u), 0.0, 1.0)


## Dawn's and dusk's glow at `u` (0..1, strongest in the middle of each) and its colour.
static func warm(u: float) -> float:
	var d1: float = 1.0 - absf(u - (DAWN_FROM + DAY_FROM) * 0.5) / ((DAY_FROM - DAWN_FROM) * 0.75)
	var d2: float = 1.0 - absf(u - (DUSK_FROM + NIGHT_FROM) * 0.5) / ((NIGHT_FROM - DUSK_FROM) * 0.75)
	return clampf(maxf(d1, d2), 0.0, 1.0)


## Sunrise and sunset (the middle of dawn and of dusk): the sun is up between them, the moon the rest.
static func sun_up() -> float:
	return (DAWN_FROM + DAY_FROM) * 0.5


static func sun_down() -> float:
	return (DUSK_FROM + NIGHT_FROM) * 0.5


static func warm_col(u: float) -> Color:
	return DAWN_COL if u < 0.5 else DUSK_COL


## The weather kind of `field` in spell `slot` (a whole-number hash: the same on every client).
static func kind_of(field: int, slot: int) -> int:
	if forced >= 0:
		return forced
	var odds: Array = ODDS[clampi(field, 0, ODDS.size() - 1)]
	var total: int = 0
	for o: int in odds:
		total += o
	var h: int = FieldLife.cell_hash(slot, field, 4049) % maxi(total, 1)
	for k in odds.size():
		h -= int(odds[k])
		if h < 0:
			return k
	return CLEAR


## The weather over `field` at `t`: [rain, fog, wind, flakes, lightning] (each 0..1), the next spell blowing in over
## the last BLEND_S of each.
static func weather(field: int, t: float) -> PackedFloat32Array:
	var slot: int = floori(t / WEATHER_S)
	var into: float = t - float(slot) * WEATHER_S
	var a: Array = KINDS[kind_of(field, slot)]
	var b: Array = KINDS[kind_of(field, slot + 1)]
	var k: float = smoothstep(WEATHER_S - BLEND_S, WEATHER_S, into)
	var out := PackedFloat32Array()
	for i in a.size():
		out.append(lerpf(float(a[i]), float(b[i]), k))
	return out


## The weather's name over `field` at `t` for the dial (the spell now; flakes are ASH at THE WORLD'S EDGE).
static func weather_name(field: int, t: float) -> String:
	var k: int = kind_of(field, floori(t / WEATHER_S))
	if k == FLAKES and field == 5:
		return "ASH"
	return KIND_NAMES[k]
