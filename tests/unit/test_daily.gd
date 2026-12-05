extends TestCase
## The Daily Draw (`daily`, docs/content_list.md § 49; Daily): one run a day, the same for everyone. The menu reads
## the date (UTC) and hands its key in; Daily turns it into the seed and the day's Reading (dealt, not chosen) with no
## clock; World.apply_daily plays it; the profile keeps the day's best score and the best ever, and the first Daily
## Draw finished each day pays crystals x Daily.FIRST_PAY.

const DAY := "2026-11-28"


func test_the_seed_comes_from_the_date() -> void:
	assert_eq(Daily.seed_of(DAY), 1769228542, "FNV-1a of the salted key: the same on every machine and build")
	assert_eq(Daily.seed_of("2026-11-29"), 1786006161)
	assert_eq(Daily.seed_of("2027-01-01"), 1676449307)
	assert_true(Daily.seed_of(DAY) > 0)
	assert_eq(Daily.key_of(2026, 11, 28), DAY)
	assert_eq(Daily.key_of(2027, 1, 1), "2027-01-01")
	assert_true(Daily.is_key(DAY))
	assert_true(Daily.is_key("2028-02-29"), "a leap day")
	for bad: String in ["", "2026-13-01", "2026-02-30", "2027-02-29", "26-11-28", "2026-11-28x", "2026/11/28", "abcd-ef-gh"]:
		assert_false(Daily.is_key(bad), bad)
	assert_eq(Daily.label(DAY), "28 NOV 2026")


func test_the_date_dictionary_of_the_menu_becomes_a_key() -> void:
	assert_eq(Daily.key_from_date({"year": 2026, "month": 11, "day": 28}), DAY)
	assert_eq(Daily.key_from_date({}), "", "no date, no Daily Draw")


func test_the_days_reading_is_dealt_not_chosen() -> void:
	var r := Daily.reading_of(DAY)
	assert_eq(Daily.reading_of(DAY), r, "the same card for everyone that day")
	assert_true(Readings.index_of(r) >= 0, "a Reading row")
	assert_false(Readings.UNBUILT.has(r), "never an unbuilt row")
	assert_false(Readings.party_only(r), "never a card a solo table could not hold")
	var none: Array[String] = []
	var seen := {}
	for d: int in range(1, 31):
		var k := Daily.reading_of(Daily.key_of(2026, 11, d), none)
		assert_false(Readings.party_only(k))
		seen[k] = true
	assert_true(seen.size() >= 5, "the days deal different cards: %s" % [seen.keys()])


func test_a_daily_world_plays_the_days_seed_and_reading() -> void:
	var a := World.new([0, 1], 77)
	var b := World.new([0, 1], 12345)
	a.apply_daily(DAY)
	b.apply_daily(DAY)
	assert_eq(a.rng.seed, Daily.seed_of(DAY))
	assert_eq(a.rng.state, b.rng.state, "the same day, the same run")
	assert_eq(var_to_str(a.run_loot), var_to_str(b.run_loot), "and the same loot moments")
	assert_eq(a.reading, Daily.reading_of(DAY), "the day's Reading is dealt")
	assert_eq(a.daily, DAY)
	for i: int in 400:
		a.step(1.0 / 60.0, {})
		b.step(1.0 / 60.0, {})
	assert_eq(a.state_hash(), b.state_hash(), "two tables play one run")
	assert_eq(a.record.used("daily"), 1, "credited once the day's run is under way")
	var c := World.new([0, 1], 12345)
	c.apply_daily("2026-11-29")
	assert_true(c.rng.seed != a.rng.seed, "another day, another run")
	var d := World.new([0], 5)
	d.apply_daily("not a date")
	assert_eq(d.daily, "", "a bad key changes nothing")
	assert_eq(d.rng.seed, 5)


func test_the_profile_keeps_the_days_best_and_pays_the_first_more() -> void:
	var p := Profile.new()
	var run := {"score": 1000, "seconds": 300.0, "kills": 500, "liches": 1, "won": false, "seal": 0, "daily": DAY}
	var plain := Profile.crystals_for_run(300.0, 500, 1)
	assert_eq(p.finish_run(run), roundi(plain * Daily.FIRST_PAY), "the first of the day pays x1.5")
	assert_eq(p.daily_best_on(DAY), 1000)
	assert_eq(p.daily_best, 1000)
	run.score = 2000
	assert_eq(p.finish_run(run), plain, "the second pays as any run")
	assert_eq(p.daily_best_on(DAY), 2000)
	run.score = 1500
	p.finish_run(run)
	assert_eq(p.daily_best_on(DAY), 2000, "the day's best is kept")
	run.daily = "2026-11-29"
	run.score = 700
	assert_eq(p.finish_run(run), roundi(plain * Daily.FIRST_PAY), "a new day pays x1.5 again")
	assert_eq(p.daily_best_on("2026-11-29"), 700, "a new day's best")
	assert_eq(p.daily_best_on(DAY), 0, "yesterday's is gone")
	assert_eq(p.daily_best, 2000, "the best ever stays")
	run.erase("daily")
	p.finish_run(run)
	assert_eq(p.daily_best_on("2026-11-29"), 700, "a plain run is no Daily Draw")
	var back := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	assert_eq(back.daily_best, 2000, "a save round trip")
	assert_eq(back.daily_best_on("2026-11-29"), 700)
	assert_true(Profile.from_dict({"daily_best": []}) == null, "a damaged score is damage")


## The save is version 3 (the satchel's): the Daily Draw's scores and Overtime's bests joined it with defaults, so a
## version 2 save (main's own file, tests/unit/fixtures) loads with none of them and keeps the rest.
func test_a_version_2_save_loads_with_no_daily_scores_or_overtime_bests() -> void:
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/unit/fixtures/profile_v2_main.json"))
	assert_eq(int(file["version"]), 2)
	for k: String in ["ot_best", "daily_day", "daily_day_best", "daily_best"]:
		assert_false(file.has(k), "a version 2 save has no " + k)
	var p := Profile.from_dict(file)
	assert_true(p != null and not p.newer)
	assert_eq(p.ot_best, {})
	assert_eq(p.daily_day, "")
	assert_eq(p.daily_day_best, 0)
	assert_eq(p.daily_best, 0)
	assert_eq(p.crystals, int(file["crystals"]) + Achievements.crystals_of("FALLS_5"),
		"the rest is kept, and the deed its 38 runs lost prove is paid (test_deeds)")
	assert_eq(p.high_score, int(file["high_score"]))
	assert_eq(p.heroes.size(), (file["heroes"] as Array).size())
	var d: Dictionary = JSON.parse_string(JSON.stringify(p.to_dict()))
	assert_eq(int(d["version"]), Profile.VERSION)
	assert_eq(var_to_str(Profile.from_dict(d).to_dict()), var_to_str(p.to_dict()), "its version 3 form reads back the same")


func test_the_last_lich_opens_the_daily_draw() -> void:
	var p := Profile.new()
	assert_false(p.opened().has("daily"))
	p.deeds["ARCHLICH"] = true
	assert_true(p.opened().has("daily"))


## The lobby's step row on the Daily Draw (title.gd LOBBY_SEAL_ROW): its name, the scores (the date too when they
## leave room) and the multiplier fit the box with seven-figure scores.
func test_the_daily_row_fits_the_step_row() -> void:
	const GAP := 8
	var title: GDScript = load("res://game/ui/title.gd")
	var box: Rect2 = title.LOBBY_SEAL_ROW
	var mid := "TODAY %d   BEST %d" % [9999999, 9999999]
	var right := "CRYSTALS X%s" % Seals.mul_text(Daily.FIRST_PAY)
	var need := 4 + int(title.STEP_ICON) + 3 + PixelFont.text_width("DAILY DRAW", 1) + GAP + PixelFont.text_width(mid, 1) + GAP \
		+ PixelFont.text_width(right, 1) + 4
	assert_true(need <= int(box.size.x), "the Daily Draw's row is %d px wide" % need)
	assert_eq(title.DAILY_VIEW, Seals.MIN - 1, "left of APPRENTICE on the ladder")


## The lobby's pick reaches Net: the date, and WIZARD for its step.
func test_net_carries_the_daily_draw() -> void:
	var was_seal := Net.seal
	var was_daily := Net.daily
	Net.set_seal(3)
	Net.set_daily(DAY)
	assert_eq(Net.daily, DAY)
	assert_eq(Net.seal, Daily.SEAL, "the step is WIZARD")
	Net.set_daily("x")
	assert_eq(Net.daily, "", "a bad key is no Daily Draw")
	Net.set_daily(was_daily)
	Net.set_seal(was_seal)
