class_name Daily
extends RefCounted
## The Daily Draw (`daily`, docs/content_list.md § 49): one run a day that is the same for everyone. The menu reads the
## date (UTC) and hands its key in ("yyyy-mm-dd", key_from_date); this file turns the key into the run's seed and the
## day's Reading with no clock, so the logic stays pure. World.apply_daily plays it, Profile keeps the day's best score
## and the best ever and pays the day's first finish FIRST_PAY x. Opened by THE LAST LICH (Profile.OPENS "daily").
## The data file for the Daily Draw's numbers.

## The step every Daily Draw plays: WIZARD.
const SEAL := 0
## The first Daily Draw finished each day pays its crystals times this.
const FIRST_PAY := 1.5
## Salted into the seed, so the Daily Draw's runs are not the runs of a --seed or a table's dice.
const SALT := "FOUR OF WANDS DAILY DRAW "
## FNV-1a, 32 bits: the offset basis and the prime. The seed is the hash's low 31 bits (0 becomes 1: a World seeded
## 0 picks a random seed).
const FNV_BASIS := 2166136261
const FNV_PRIME := 16777619
const MASK_32 := 0xFFFFFFFF
const MASK_31 := 0x7FFFFFFF
const MONTHS: Array[String] = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
const MONTH_DAYS: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]


## "2026-11-28" for 2026, 11, 28.
static func key_of(year: int, month: int, day: int) -> String:
	return "%04d-%02d-%02d" % [year, month, day]


## The key of a date dictionary as Time.get_date_dict_from_system(true) gives it (the menu's), "" for none.
static func key_from_date(d: Dictionary) -> String:
	if not (d.has("year") and d.has("month") and d.has("day")):
		return ""
	var key := key_of(int(d.year), int(d.month), int(d.day))
	return key if is_key(key) else ""


## True for a real date written "yyyy-mm-dd".
static func is_key(key: String) -> bool:
	var parts := key.split("-")
	if key.length() != 10 or parts.size() != 3 or parts[0].length() != 4 or parts[1].length() != 2 or parts[2].length() != 2:
		return false
	for part: String in parts:
		if not part.is_valid_int() or part.begins_with("+") or part.begins_with("-"):
			return false
	var year := int(parts[0])
	var month := int(parts[1])
	var day := int(parts[2])
	if month < 1 or month > 12 or day < 1:
		return false
	var leap := (year % 4 == 0 and year % 100 != 0) or year % 400 == 0
	return day <= MONTH_DAYS[month - 1] + (1 if month == 2 and leap else 0)


## The day's World seed: FNV-1a of SALT + key, the same on every machine and build.
static func seed_of(key: String) -> int:
	var h := FNV_BASIS
	for b: int in (SALT + key).to_utf8_buffer():
		h = ((h ^ b) * FNV_PRIME) & MASK_32
	h &= MASK_31
	return h if h != 0 else 1


## The day's Reading, dealt and not chosen: one card from every built row (Readings.deal past any profile's locks, so
## every table gets the same one) for one seat (never a card a solo table could not hold), from the day's own dice.
static func reading_of(key: String, unbuilt: Array[String] = Readings.UNBUILT) -> String:
	var open := {}
	for row: Array in Readings.ROWS:
		open[row[Readings.KEY]] = true
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_of(key)
	var hand := Readings.deal(rng, open, 1, 1, unbuilt)
	return hand[0] if not hand.is_empty() else ""


## "28 NOV 2026", the way the lobby writes the day.
static func label(key: String) -> String:
	if not is_key(key):
		return ""
	return "%d %s %s" % [int(key.substr(8, 2)), MONTHS[int(key.substr(5, 2)) - 1], key.substr(0, 4)]
