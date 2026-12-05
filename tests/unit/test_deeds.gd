extends TestCase
## The eleven deeds of docs/content_list.md § 50 (game/logic/achievements.gd): their rows and rules, the record a
## profile keeps for them (runs lost, the evolutions taken, Overtime's end, a won Daily Draw: game/logic/profile.gd),
## the two cards they close on a new profile and an old save keeps, the save, and what the results screen and the
## Book of Deeds (game/ui/deeds_book.gd) say of them.

## § 50's rows in its order: [api, name, words, crystals].
const NEW_ROWS: Array = [
	["LEVEL_5", "THE FIRST PAGE", "Reach party level 5 in a run.", 5],
	["FALLS_5", "THE TOWER REMEMBERS", "Fall in five runs.", 10],
	["EVO_LODESTAR", "TRUE NORTH", "Evolve Arcane Bolt into Lodestar.", 15],
	["EVO_GREEK", "IT BURNS ON WATER", "Evolve Fireball into Greek Fire.", 15],
	["EVO_VEIL", "COLD COMFORT", "Evolve Frost Fan into Winter Veil.", 15],
	["EVO_DIES", "DAY OF WRATH", "Evolve Chain Lightning into Dies Irae.", 15],
	["EVO_HEX", "THE LONG STARE", "Evolve Hex into Evil Eye.", 15],
	["EVO_BLADES", "SHALL WE DANCE", "Evolve Spirit Blades into Danse Macabre.", 15],
	["TWO_ROADS", "TWO ROADS", "Evolve one spell both ways.", 25],
	["OVERTIME", "AFTER HOURS", "Last the whole of Overtime.", 30],
	["DAILY", "CARD OF THE DAY", "Win a Daily Draw.", 20],
]
## The six new evolutions' deeds and their catalog rows.
const EVO_DEEDS := {"EVO_LODESTAR": Upgrades.E_LODESTAR, "EVO_GREEK": Upgrades.E_GREEK, "EVO_VEIL": Upgrades.E_VEIL,
	"EVO_DIES": Upgrades.E_DIES, "EVO_HEX": Upgrades.E_HEX, "EVO_BLADES": Upgrades.E_BLADES}
const DAY := "2026-12-04"

var _dir := ""


## A record of one run: these party levels (one slot each) and these evolutions taken (catalog rows, by slot 0).
func _rec(levels: Array = [1], evos: Array = []) -> Results:
	var slots: Array = []
	for i: int in range(levels.size()):
		slots.append(i)
	var r := Results.new(slots)
	for i: int in range(levels.size()):
		r.set_stat(i, "level", float(levels[i]))
	for e: Variant in evos:
		r.note(300.0, Results.M_EVOLVE, 0, int(e))
	return r


func _lost(rec: Results = null) -> Dictionary:
	return {"score": 10, "seconds": 200.0, "kills": 30, "results": rec if rec != null else _rec()}


func _won(rec: Results = null, daily: String = "") -> Dictionary:
	var r := rec if rec != null else _rec([20])
	r.note(905.0, Results.M_ARCHLICH, 0)
	return {"score": 900, "seconds": 960.0, "kills": 3000, "liches": 3, "won": true, "results": r, "daily": daily,
		"party": {"classes": [Classes.MAGE], "races": [Races.HUMAN], "seal": 0}}


func _json(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d))


## A save as the build before § 50's deeds wrote it: today's to_dict without the evolutions' record.
func _old_save(p: Profile) -> Dictionary:
	var d := _json(p.to_dict())
	d.erase("evos")
	return d


# ------------------------------------------------------------------ the rows --

func test_the_eleven_rows_follow_the_54_with_their_words_and_pay() -> void:
	assert_eq(Achievements.count(), 65)
	assert_eq(DeedsBook.count(), 65, "the Book lists all 65")
	for k: int in range(NEW_ROWS.size()):
		var want: Array = NEW_ROWS[k]
		var row: Array = Achievements.LIST[54 + k]
		assert_eq(row[Achievements.C_API], want[0], "§ 50's order after § 27's 54")
		assert_eq(row[Achievements.C_NAME], want[1], str(want[0]))
		assert_eq(row[Achievements.C_DESC], want[2], str(want[0]))
		assert_eq(int(row[Achievements.C_CRYSTALS]), int(want[3]), str(want[0]))
		assert_false(Achievements.is_secret(str(want[0])), str(want[0]) + " is no secret")
		assert_true(Achievements.RULES.has(want[0]), "a rule for " + str(want[0]))
	assert_eq(str(Achievements.LIST[53][Achievements.C_API]), "FIRST_CARD", "the 54 keep their places")


## Each new name is no item's, card's, spell's, arcana's, Reading's or other deed's.
func test_the_new_names_are_unique_in_the_game() -> void:
	var taken := {}
	for i: int in range(Loot.count()):
		taken[Loot.item_name(i)] = "item"
	for i: int in range(Cards.count()):
		taken[Cards.card_name(i)] = "card"
	for row: Array in Upgrades.CATALOG:
		taken[str(row[1])] = "spell or arcana"
	for sp: int in range(Spells.COUNT):
		taken[Spells.spell_name(sp)] = "spell"
	for row: Array in Readings.ROWS:
		taken[str(row[Readings.NAME])] = "Reading"
	var mine: Array = NEW_ROWS.map(func(r: Array) -> String: return str(r[1]))
	for row: Array in Achievements.LIST:
		if not mine.has(row[Achievements.C_NAME]):
			taken[str(row[Achievements.C_NAME])] = "deed"
	var seen := {}
	for n: String in mine:
		assert_false(taken.has(n), "%s is already a %s's name" % [n, taken.get(n, "")])
		assert_false(seen.has(n), "twice: " + n)
		seen[n] = true


# ----------------------------------------------------------------- the rules --

func test_the_first_page_needs_party_level_five_won_or_lost() -> void:
	assert_false(Achievements.earned(_rec([4, 4]), false, 300.0).has("LEVEL_5"), "level 4")
	assert_true(Achievements.earned(_rec([4, 5]), false, 300.0).has("LEVEL_5"), "the party's best level, lost")
	assert_true(Achievements.earned(_rec([9]), true, 960.0).has("LEVEL_5"), "won")
	assert_false(Achievements.earned(Results.new([0]), false, 300.0).has("LEVEL_5"), "no level in the record")


func test_the_tower_remembers_needs_five_runs_lost() -> void:
	var r := _rec()
	assert_false(Achievements.earned(r, false, 60.0, {"runs_lost": 4}).has("FALLS_5"))
	assert_true(Achievements.earned(r, false, 60.0, {"runs_lost": 5}).has("FALLS_5"))
	assert_true(Achievements.earned(r, true, 960.0, {"runs_lost": 6}).has("FALLS_5"), "counted over runs, whatever this one")
	assert_false(Achievements.earned(r, false, 60.0).has("FALLS_5"), "no count, no deed")


## Each of the six new evolutions earns its deed (and EVOLUTION) and no other evolution's; the first evolution of a
## school spell is not its second's deed.
func test_each_new_evolution_earns_its_deed_and_only_it() -> void:
	for api: String in EVO_DEEDS:
		var row: int = EVO_DEEDS[api]
		assert_false(Achievements.earned(_rec(), false, 10.0).has(api), api + " without its evolution")
		var got: Array = Achievements.earned(_rec([1], [row]), false, 60.0)
		assert_true(got.has(api), api)
		assert_true(got.has("EVOLVE"), "EVOLUTION with " + api)
		for other: String in EVO_DEEDS:
			assert_eq(got.has(other), other == api, "%s vs %s" % [api, other])
		assert_true(str(Achievements.row_of(api)[Achievements.C_DESC]).to_upper().contains(Upgrades.display_name(row)),
			api + " names its evolution")
	var lance: Array = Achievements.earned(_rec([1], [Upgrades.E_ARCANE]), false, 60.0)
	assert_true(lance.has("EVO_ARCANE"))
	assert_false(lance.has("EVO_LODESTAR"), "ASTRAL LANCE is not TRUE NORTH")
	var north: Array = Achievements.earned(_rec([1], [Upgrades.E_LODESTAR]), false, 60.0)
	assert_false(north.has("EVO_ARCANE"), "TRUE NORTH is not STRAIGHT AND NARROW")


## TWO ROADS: both evolutions of one spell, this run's and the earlier runs' (party "evos", Upgrades keys) together.
func test_two_roads_needs_both_evolutions_of_one_spell() -> void:
	var north := _rec([1], [Upgrades.E_LODESTAR])
	assert_false(Achievements.earned(north, false, 60.0).has("TWO_ROADS"), "one road")
	assert_true(Achievements.earned(north, false, 60.0, {"evos": ["e_arcane"]}).has("TWO_ROADS"), "the other came before")
	assert_true(Achievements.earned(_rec(), false, 60.0, {"evos": ["e_fire", "e_greek"]}).has("TWO_ROADS"),
		"both from earlier runs")
	assert_false(Achievements.earned(north, false, 60.0, {"evos": ["e_fire"]}).has("TWO_ROADS"), "two spells, one road each")
	assert_true(Achievements.earned(_rec([1, 1], [Upgrades.E_FROST, Upgrades.E_VEIL]), false, 60.0).has("TWO_ROADS"),
		"both in one run")
	assert_false(Achievements.earned(_rec([1], [Upgrades.E_HEX, Upgrades.E_BLADES]), false, 60.0).has("TWO_ROADS"),
		"a spell with one evolution has one road")
	assert_true(Achievements.both_roads(["e_storm", "e_dies"]))
	assert_false(Achievements.both_roads(["e_storm", "e_frost", "e_hex"]))


func test_after_hours_needs_the_whole_of_overtime() -> void:
	var r := _rec([20])
	assert_false(Achievements.earned(r, true, 960.0).has("OVERTIME"), "no Overtime played")
	r.overtime = {"secs": Achievements.OVERTIME_SECONDS - 1.0, "step": 10, "kills": 400, "held": false}
	assert_false(Achievements.earned(r, true, 960.0).has("OVERTIME"), "a fall at 9:59")
	r.overtime = {"secs": Achievements.OVERTIME_SECONDS, "step": 10, "kills": 400, "held": true}
	assert_true(Achievements.earned(r, true, 960.0).has("OVERTIME"), "THE TOWER HELD")
	assert_eq(Achievements.overtime_deeds(Achievements.OVERTIME_SECONDS), ["OVERTIME"] as Array[String])
	assert_eq(Achievements.overtime_deeds(420.0), [] as Array[String])
	assert_near(Achievements.OVERTIME_SECONDS, Tuning.new().ot_minutes * 60.0, 0.001, "+10:00 is the whole of it")


func test_card_of_the_day_needs_a_won_daily_draw() -> void:
	var r := _rec([20])
	assert_true(Achievements.earned(r, true, 960.0, {"daily": true}).has("DAILY"))
	assert_false(Achievements.earned(r, false, 400.0, {"daily": true}).has("DAILY"), "lost")
	assert_false(Achievements.earned(r, true, 960.0, {"daily": false}).has("DAILY"), "not a Daily Draw")
	assert_false(Achievements.earned(r, true, 960.0).has("DAILY"))


# --------------------------------------------------------------- the profile --

## THE TOWER REMEMBERS on the fifth run lost: a win between them is no fall, and nothing comes twice.
func test_falls_are_counted_over_runs() -> void:
	var p := Profile.new()
	for i: int in range(4):
		p.finish_run(_lost())
		assert_false(p.has_deed("FALLS_5"), "run %d lost" % (i + 1))
	p.finish_run(_won())
	assert_false(p.has_deed("FALLS_5"), "a win is no fall")
	assert_eq(p.deed_facts().runs_lost, 4)
	var before := p.crystals
	var paid := p.finish_run(_lost())
	assert_true(p.has_deed("FALLS_5"), "the fifth run lost")
	assert_true((p.last_pay.deeds as Array).has("FALLS_5"))
	assert_eq(p.crystals, before + paid + int(p.last_pay.deeds_pay))
	assert_true(p.opened().has("life"), "JUDGEMENT opens")
	p.finish_run(_lost())
	assert_false((p.last_pay.deeds as Array).has("FALLS_5"), "once")


## TWO ROADS over two runs: the first road is kept in the profile (saved), the second earns it.
func test_two_roads_over_two_runs() -> void:
	var p := Profile.new()
	p.finish_run(_lost(_rec([8], [Upgrades.E_ARCANE])))
	assert_true(p.has_deed("EVO_ARCANE"))
	assert_false(p.has_deed("TWO_ROADS"))
	assert_true(p.evos_taken.has("e_arcane"), "the road taken is kept")
	p.finish_run(_lost(_rec([8], [Upgrades.E_GREEK])))
	assert_false(p.has_deed("TWO_ROADS"), "another spell's road")
	var q := Profile.from_dict(_json(p.to_dict()))
	assert_eq(q.evos_taken.keys(), ["e_arcane", "e_greek"], "saved")
	q.finish_run(_lost(_rec([8], [Upgrades.E_LODESTAR])))
	assert_true(q.has_deed("TWO_ROADS"))
	assert_true(q.has_deed("EVO_LODESTAR"))
	var fresh: Array = q.last_pay.deeds
	assert_true(fresh.has("TWO_ROADS") and fresh.has("EVO_LODESTAR"), "both named on the results screen")
	assert_eq(int(q.last_pay.deeds_pay), 25 + 15)


## AFTER HOURS from the record of a real Overtime held to its end: the World's record names it, and the profile books
## it as Overtime's part is booked (the win came first), paid once, on the results screen's lines.
func test_after_hours_from_an_overtime_record() -> void:
	var w := World.new([0, 1], 3, Tuning.new())
	w.tune.enemy_cap = 8.0
	for pl: World.Player in w.players.values():
		pl.invuln = 99999.0
	w.phase = World.PH_FIGHT
	WorldOvertime.stage(w, w.tune.ot_minutes * 60.0 - 1.0)
	var rec: Results = null
	for _i: int in range(int((1.0 + w.tune.ot_hold + 0.5) * 60.0)):
		w.step(1.0 / 60.0, {})
		for ev: Array in w.take_events():
			if int(ev[0]) == World.EV_RESULTS:
				rec = Results.from_dict(ev[3])
	assert_true(rec != null and bool(rec.overtime.get("held", false)), "THE TOWER HELD")
	assert_true(Achievements.earned(rec, true, w.wave_time).has("OVERTIME"), "the record earns AFTER HOURS")
	var p := Profile.new()
	p.finish_run(_won())
	assert_false(p.has_deed("OVERTIME"), "the win is booked before Overtime")
	var c0 := p.crystals
	var ot_pay := p.finish_overtime({"seconds": float(rec.overtime.secs), "kills": int(rec.overtime.kills), "seal": 0,
		"score": 2000})
	assert_true(p.has_deed("OVERTIME"))
	assert_eq(p.crystals, c0 + ot_pay + 30, "Overtime's crystals and the deed's")
	assert_eq((p.last_pay.deeds as Array)[0], "OVERTIME", "named first with the run's deeds: the latest")
	assert_true(int(p.last_pay.deeds_pay) >= 30, "the results screen counts its crystals")
	assert_eq(Achievements.result_lines(["OVERTIME"]), ["DEED: AFTER HOURS +30"] as Array[String])
	var q := Profile.new()
	q.finish_run(_won())
	q.finish_overtime({"seconds": 451.0, "kills": 900, "seal": 0, "score": 10})
	assert_false(q.has_deed("OVERTIME"), "a fall in Overtime")


func test_card_of_the_day_from_a_won_daily_draw() -> void:
	var p := Profile.new()
	p.finish_run(_won(null, DAY))
	assert_true(p.has_deed("DAILY"))
	assert_true((p.last_pay.deeds as Array).has("DAILY"))
	var lost := Profile.new()
	lost.finish_run(_lost().merged({"daily": DAY}))
	assert_false(lost.has_deed("DAILY"), "a Daily Draw lost")
	var plain := Profile.new()
	plain.finish_run(_won())
	assert_false(plain.has_deed("DAILY"), "a won run that was no Daily Draw")
	var bad := Profile.new()
	bad.finish_run(_won(null, "not-a-day"))
	assert_false(bad.has_deed("DAILY"))


# --------------------------------------------------------------- the unlocks --

## THE STAR (LEVEL_5) and JUDGEMENT (FALLS_5) close on a new profile, with LODESTAR and DIES IRAE that need them, and
## open with their deeds; a first run that reaches party level 5 opens THE STAR for the next.
func test_the_star_and_judgement_close_on_a_new_profile() -> void:
	var p := Profile.new()
	assert_false(p.opened().has("star"))
	assert_false(p.opened().has("life"))
	var shut := p.locked_rows()
	for row: int in [Upgrades.STAR, Upgrades.LIFE, Upgrades.E_LODESTAR, Upgrades.E_DIES]:
		assert_true(shut.has(row), Upgrades.display_name(row) + " is shut")
	p.deeds["LEVEL_5"] = true
	assert_true(p.opened().has("star"))
	assert_false(p.locked_rows().has(Upgrades.E_LODESTAR), "LODESTAR: ARCANE BOLT and THE STAR are open")
	p.deeds["FALLS_5"] = true
	assert_true(p.opened().has("life"))
	assert_false(p.locked_rows().has(Upgrades.E_DIES))
	var first := Profile.new()
	first.finish_run(_lost(_rec([5])))
	assert_true(first.has_deed("LEVEL_5"))
	assert_true(first.opened().has("star"), "THE STAR opens for the next run")
	assert_false(first.opened().has("life"))


## An old save (written before § 50's deeds: no "evos") gets on load what its record proves and keeps what it had:
## a won one keeps THE STAR and JUDGEMENT; five runs lost earn THE TOWER REMEMBERS; an Overtime held earns AFTER HOURS;
## its evolution deeds are roads taken. Each deed is paid once. A save this build wrote gains only what is proven.
func test_an_old_save_keeps_what_its_record_proves() -> void:
	var won := Profile.new()
	won.runs = 3
	won.wins = 1
	won.crystals = 100
	var p := Profile.from_dict(_old_save(won))
	assert_true(p.has_deed("LEVEL_5"), "a won run passed party level 5")
	assert_true(p.has_deed("FALLS_5"), "a won save keeps JUDGEMENT")
	assert_true(p.opened().has("star") and p.opened().has("life"))
	assert_eq(p.crystals, 100 + 5 + 10, "each paid once")
	var again := Profile.from_dict(_json(p.to_dict()))
	assert_eq(again.crystals, p.crystals, "never twice")
	assert_eq(again.deeds.keys(), p.deeds.keys())
	var lost := Profile.new()
	lost.runs = 6
	var l := Profile.from_dict(_old_save(lost))
	assert_true(l.has_deed("FALLS_5"), "six runs, all lost")
	assert_false(l.has_deed("LEVEL_5"), "no run proves party level 5")
	assert_false(l.opened().has("star"))
	var young := Profile.new()
	young.runs = 2
	var y := Profile.from_dict(_old_save(young))
	assert_true(y.deeds.is_empty(), "two runs lost prove nothing")
	assert_false(y.opened().has("star") or y.opened().has("life"), "a profile with no win earns them")
	var held := Profile.new()
	held.ot_best = {"3": Achievements.OVERTIME_SECONDS}
	held.deeds["EVO_ARCANE"] = true
	held.deeds["SEAL"] = true
	var h := Profile.from_dict(_old_save(held))
	assert_true(h.has_deed("OVERTIME"), "an Overtime held to 10:00")
	assert_eq(h.evos_taken.keys(), ["e_arcane", "e_rune"], "the evolution deeds are roads taken")
	var short := Profile.new()
	short.ot_best = {"3": 599.0}
	assert_false(Profile.from_dict(_old_save(short)).has_deed("OVERTIME"))
	var mine := Profile.new()
	mine.runs = 3
	mine.wins = 1
	var m := Profile.from_dict(_json(mine.to_dict()))
	assert_true(m.has_deed("LEVEL_5"), "proven by the win")
	assert_false(m.has_deed("FALLS_5"), "this build's save: two runs lost earn nothing")


# ------------------------------------------------------------------ the save --

## The record round-trips through the save file: the evolutions taken, the deeds and the crystals; a key that is no
## evolution is dropped.
func test_the_record_round_trips_through_the_save() -> void:
	var p := Profile.new()
	p.runs = 7
	p.wins = 1
	p.crystals = 40
	p.finish_run(_lost(_rec([6], [Upgrades.E_ARCANE, Upgrades.E_LODESTAR])))
	assert_true(p.has_deed("TWO_ROADS"))
	_dir = OS.get_temp_dir().path_join("ms_test_deeds_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_dir)
	var path := _dir + "/profile.json"
	assert_true(Save.write_profile(path, p))
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_eq(d["evos"], ["e_arcane", "e_lodestar"])
	var q := Save.read_profile(path, path + ".old", true)
	assert_eq(var_to_str(q.to_dict()), var_to_str(p.to_dict()), "reads back the same")
	var r := Profile.from_dict({"evos": ["e_arcane", "w_fire", "no_such_row", 7]})
	assert_eq(r.evos_taken.keys(), ["e_arcane"], "only evolutions stay")
	assert_true(Profile.from_dict({"evos": 5}).evos_taken.is_empty(), "a wrong type is none")
	for f: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir + "/" + f)
	DirAccess.remove_absolute(_dir)


# ------------------------------------------------------------------- seen --

## A deed that opens something says so on the results screen, after the deed and in its own colour (opens_tail); the
## ones that open come first; every line fits the screen.
func test_a_deed_that_opens_a_card_says_so() -> void:
	var gap := Achievements.OPENS_GAP
	assert_eq(Achievements.result_lines(["LEVEL_5"]), ["DEED: THE FIRST PAGE +5" + gap + "THE STAR OPENS"] as Array[String])
	assert_eq(Achievements.result_lines(["FALLS_5"]), ["DEED: THE TOWER REMEMBERS +10" + gap + "JUDGEMENT OPENS"] as Array[String])
	assert_eq(Achievements.result_lines(["TEN_MINUTES"])[0],
		"DEED: HOLD THE TOWER +10" + gap + "THE KNIGHT, CLEAVE AND THE DWARF OPEN")
	assert_eq(Achievements.result_lines(["EVO_LODESTAR"]), ["DEED: TRUE NORTH +15"] as Array[String], "opens nothing")
	assert_eq(Achievements.opens_tail("DEED: THE FIRST PAGE +5" + gap + "THE STAR OPENS"), "THE STAR OPENS")
	assert_eq(Achievements.opens_tail("DEED: TRUE NORTH +15"), "")
	var first := Achievements.result_lines(["KILLS_1K", "EVO_LODESTAR", "LEVEL_5"])
	assert_true(first[0].begins_with("DEED: THE FIRST PAGE"), "a deed that opens comes first")
	assert_eq(first[1], "DEED: BODY COUNT +10", "then the rest as earned")
	for api: String in Achievements.api_names():
		for line: String in Achievements.result_lines([api]):
			assert_true(line.length() <= Achievements.RESULT_CHARS, "%s: %s" % [api, line])
	var lich: String = Achievements.result_lines(["ARCHLICH"])[0]
	assert_true(lich.ends_with("THE PALADIN AND 3 MORE OPEN"), "too long to name them all: " + lich)
	assert_eq(Achievements.opens_words("ARCHLICH", 99), "THE PALADIN, OVERTIME, THE DAILY DRAW AND TEN OF PENTACLES")
	assert_eq(Achievements.opens_words("BOSS_CHANDELIER", 99), "THE READING AND 5 OF ITS CARDS", "the Reading's cards")
	assert_eq(Achievements.result_lines(["BOSS_CHANDELIER"])[0],
		"DEED: BRING DOWN THE HOUSE +15" + gap + "THE READING AND 5 OF ITS CARDS OPEN")
	assert_eq(Achievements.opens_words("KILLS_1K", 99), "")
	assert_eq(Achievements.opens_words("ARCHLICH", 30), "THE PALADIN AND 3 MORE", "too little room")


## The Book of Deeds lists the new deeds with their words and pay, says what a deed opens, and its last page holds the
## sixty-fifth.
func test_the_book_shows_the_new_deeds() -> void:
	var p := Profile.new()
	p.deeds["LEVEL_5"] = true
	var b := DeedsBook.new()
	b.open(p)
	var star := Achievements.api_names().find("LEVEL_5")
	assert_eq(b.row_text(star), ["THE FIRST PAGE", "Reach party level 5 in a run.", "+5", true, false])
	assert_eq(b.opens_text(star), "OPENED THE STAR")
	var north := Achievements.api_names().find("EVO_LODESTAR")
	assert_eq(b.row_text(north), ["TRUE NORTH", "Evolve Arcane Bolt into Lodestar.", "+15", false, false])
	assert_eq(b.opens_text(north), "")
	assert_eq(b.opens_text(Achievements.api_names().find("FALLS_5")), "OPENS JUDGEMENT")
	assert_eq(b.opens_text(Achievements.api_names().find("ARCHLICH")),
		"OPENS THE PALADIN, OVERTIME, THE DAILY DRAW AND TEN OF PENTACLES", "the panel names them all")
	assert_eq(b.opens_text(Achievements.api_names().find("CURSED")), "", "a secret keeps its secret")
	var last := DeedsBook.count() - 1
	b._select(last)
	assert_eq(b.top, DeedsBook.count() - DeedsBook.VISIBLE, "the last page holds the last deed")
	assert_eq(b.row_text(last)[0], "CARD OF THE DAY")
	for i: int in range(DeedsBook.count()):
		assert_true(PixelFont.text_width(b.opens_text(i)) <= DeedsBook.DESC_PANEL.size.x - 16.0, "the panel fits row %d" % i)
		assert_true(PixelFont.text_width(str(b.row_text(i)[1])) <= DeedsBook.DESC_PANEL.size.x - 16.0, "words of row %d" % i)



## The results screen rings once for a run's deeds (DeedsBook.deed_chime): a coin, a card turned too when a deed opens
## one, nothing for a run with none, nothing twice.
func test_the_results_ring_once_for_the_deeds() -> void:
	var screen := RefCounted.new()
	assert_eq(DeedsBook.deed_chime(screen, []), [] as Array[String], "no deed, no chime")
	assert_false(screen.has_meta(DeedsBook.RANG_META))
	assert_eq(DeedsBook.deed_chime(screen, ["KILLS_1K", "LEVEL_5"]), [DeedsBook.RING_COIN, DeedsBook.RING_CARD] as Array[String],
		"THE STAR opens: the card turns")
	assert_eq(DeedsBook.deed_chime(screen, ["LEVEL_5"]), [] as Array[String], "only once")
	assert_eq(DeedsBook.deed_chime(RefCounted.new(), ["EVO_LODESTAR"]), [DeedsBook.RING_COIN] as Array[String], "a coin alone")
