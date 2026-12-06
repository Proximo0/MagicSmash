extends TestCase
## The career tool's pure parts (tools/career.gd): the crystal spending policy, the plain stat build and a
## checkpoint's round trip.

const Career := preload("res://tools/career.gd")


## The policy buys the cheapest affordable level on the shelf, list order on ties, until nothing is affordable;
## a level a Seal win holds back is not bought.
func test_spending_buys_the_cheapest_level_first() -> void:
	var p := Profile.new()
	var cheapest := -1
	for i: int in p.shelf():
		if cheapest < 0 or p.next_cost(i) < p.next_cost(cheapest):
			cheapest = i
	p.crystals = p.next_cost(cheapest)
	var bought := Career.spend_crystals(p)
	assert_eq(bought, [str(Profile.META[cheapest][0])] as Array[String], "not the cheapest (first on a tie)")
	assert_eq(p.crystals, 0)
	p.crystals = 1000000
	Career.spend_crystals(p)
	for i: int in p.shelf():
		assert_eq(p.next_cost(i), -1, "a rich profile left %s unbought" % Profile.META[i][0])
	assert_eq(p.level("might"), 3, "RUNED STAFF 4 waits for the SEAL IV win")
	for key: String in Profile.UNBUILT:
		assert_eq(p.level(key), 0, key + " is off the shelf")
	p.seal_best = Seals.MAX
	# Every Seal won: the levels they held back, cheapest first, list order on a tie (220, 220, 700, 700, 750, 900, 1100).
	assert_eq(Career.spend_crystals(p), ["redraw", "banish", "might", "start_level", "favour", "satchel", "might"] as Array[String])


## With too few crystals for any level nothing is bought.
func test_spending_with_too_few_crystals_buys_nothing() -> void:
	var p := Profile.new()
	var least := 1 << 30
	for i: int in p.shelf():
		least = mini(least, p.next_cost(i))
	p.crystals = least - 1
	assert_eq(Career.spend_crystals(p).size(), 0)
	assert_eq(p.crystals, least - 1)


## The build alternates MIGHT and VIGOR (MIGHT first) and moves on when one is full.
func test_points_alternate_might_and_vigor() -> void:
	var h := Hero.new()
	h.level = 4
	var n := Hero.points_for(4)
	assert_eq(Career.spend_points(h), n)
	assert_eq(h.points[Loot.ST_MIGHT], (n + 1) / 2, "MIGHT first")
	assert_eq(h.points[Loot.ST_VIGOR], n / 2)
	h.points = [0, 0, 0, Hero.MAX_POINTS, 0, 0] as Array[int]
	h.level = 1
	while Hero.points_for(h.level) <= Hero.MAX_POINTS:
		h.level += 1
	var left := h.points_left()
	assert_eq(Career.spend_points(h), left, "a full VIGOR is skipped")
	assert_eq(h.points[Loot.ST_MIGHT], left)
	h.points = [Hero.MAX_POINTS, 0, 0, Hero.MAX_POINTS, 0, 0] as Array[int]
	h.level = Hero.MAX_LEVEL
	assert_eq(Career.spend_points(h), 0, "points with nowhere to go stay unspent")


## A checkpoint's text gives the same profile back: unlocks, crystals, heroes with their levels and points.
func test_a_checkpoint_round_trips() -> void:
	var p := Career.fresh_profile([SmashBot.CASUAL, -1, SmashBot.CASUAL] as Array[int],
		[[Classes.KNIGHT, Races.HUMAN], [Classes.PRIEST, Races.HUMAN], [Classes.MAGE, Races.HUMAN]])
	assert_eq(p.heroes.size(), 2, "an apprentice seat has no hero on the profile")
	p.crystals = 500
	Career.spend_crystals(p)
	(p.heroes[0] as Hero).add_xp(1000)
	Career.spend_points(p.heroes[0])
	var q := Career.profile_from_text(Career.checkpoint_text(p))
	assert_true(q != null)
	assert_eq(q.to_dict(), p.to_dict())
	assert_eq(q.bonuses(), p.bonuses())
	assert_eq((q.heroes[0] as Hero).cls, Classes.KNIGHT)
	assert_eq((q.heroes[1] as Hero).school, 2, "a mage's school is her seat's colour")


## The Reading a career run plays is the card the game's table keeps with nobody voting: none before a card is open,
## then the first card ReadingTable.make deals from the run's seed and the profile's open cards (never a PARTY card
## to a table of one).
func test_a_career_run_plays_the_reading_the_table_keeps() -> void:
	var p := Career.fresh_profile([SmashBot.CASUAL] as Array[int], [[Classes.MAGE, Races.HUMAN]])
	assert_eq(Career.table_reading(p, 7, 1), "", "a new profile has no Reading")
	p.deeds["BOSS_CHANDELIER"] = true
	var gifts: Array[String] = ["r_wands_1", "r_wands_4", "r_cups_1", "r_swords_1", "r_pent_1"]
	var seen := {}
	for s: int in range(40):
		var key := Career.table_reading(p, s, 1)
		assert_true(gifts.has(key), "only an open card is kept: " + key)
		assert_eq(key, ReadingTable.make(s, p.opened(), 1).hand[0], "the table's first card")
		seen[key] = true
	assert_true(seen.size() > 1, "the seed deals different cards")
	p.deeds["REVIVE_3"] = true # TWO OF CUPS, a PARTY card
	for s: int in range(40):
		assert_true(Career.table_reading(p, s, 1) != "r_cups_2", "a table of one is never dealt a PARTY card")


## What a run opened: a deed that opens rows names them, a deed that opens nothing is left out, a deck bought is named;
## nothing opened is "".
func test_a_run_names_what_it_opened() -> void:
	assert_eq(Career.opened_text([], [] as Array[String]), "")
	assert_eq(Career.opened_text(["KILLS_1K"], ["might"] as Array[String]), "", "no row opened")
	var t := Career.opened_text(["LEVEL_5", "KILLS_1K"], ["deck_hex"] as Array[String])
	assert_true(t.contains("LEVEL_5: THE STAR"), t)
	assert_false(t.contains("KILLS_1K"), t)
	assert_true(t.contains("deck_hex"), t)


## A run's line names a boss slain only when the run's record saw it fall (Results.moments): a boss that gave way to the
## next one (it left at the next boss's minute) was met, as the playtest's boss rows read it (PlaytestLib.boss_fell).
func test_a_boss_that_left_is_met_not_slain() -> void:
	var rec := Results.new([0])
	rec.note(310.0, Results.M_ACT_BOSS, 0, Bestiary.CHANDELIER)
	var fallen := Career.fallen(rec)
	assert_true(fallen.has("chandelier"))
	assert_false(fallen.has("ghostwriter"))
	var r := {"bosses": [{"kind": "chandelier", "final": false, "slain": true}, {"kind": "ghostwriter", "final": false, "slain": true},
		{"kind": "lich", "final": true, "slain": false}], "end": 905.0, "won": false, "unfinished": false}
	var line := Career.run_line(3, r, "", 2, 40, "", [] as Array[String], fallen)
	assert_true(line.contains("chandelier slain, ghostwriter met, archlich met"), line)
	rec.note(1000.0, Results.M_ARCHLICH, 0)
	assert_true(Career.fallen(rec).has("archlich"))
