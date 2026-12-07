extends TestCase
## Seals: the difficulty ladder's data (game/logic/seals.gd).

const SCALARS := ["hp", "horde", "boss"]


func test_wizard_is_neutral_and_matches_world_defaults() -> void:
	var v := Seals.values(0)
	assert_eq(v, Seals.BASE.merged({"crystals": 1.0, "luck": 0}, true), "WIZARD is BASE")
	var w := World.new([0], 1)
	assert_near(w.seal_hp, float(v.hp))
	assert_eq(w.seal_potion_heal, int(v.potion_heal))
	assert_eq(w.seal_hand, int(v.hand))
	assert_eq(w.seal_ultra, bool(v.ultra))


func test_titles_and_numerals() -> void:
	assert_eq(Seals.title(-1), "APPRENTICE")
	assert_eq(Seals.title(0), "WIZARD")
	assert_eq(Seals.title(1), "ARCHMAGE")
	assert_eq(Seals.title(2), "SEAL I")
	assert_eq(Seals.title(9), "SEAL VIII")
	assert_eq(Seals.title(99), "SEAL VIII", "clamped")
	assert_eq(Seals.numeral(5), "IV")
	assert_eq(Seals.numeral(1), "")
	assert_eq(Seals.MIN, World.SEAL_EASY)
	assert_eq(Seals.MAX, World.SEAL_MAX)
	assert_eq(Seals.CRYSTALS.size(), Seals.MAX - Seals.MIN + 1)
	assert_eq(Seals.LUCK.size(), Seals.MAX - Seals.MIN + 1)
	assert_eq(Seals.RULES.size(), Seals.MAX - 1)


## APPRENTICE's foes: 0.30 of the health (0.45 from the late game of 6 Dec to the pace job of 7 Dec): with the Archlich's
## pace rule a fresh solo hero won 13 to 14 of 24 at 0.45 and 0.40, 17 at 0.30 (seeds 201 to 224; docs/handoff.md, Pace).
func test_apprentice_foes_have_less_health() -> void:
	assert_near(float(Seals.values(-1)["hp"]), 0.30, 0.0001)
	assert_eq(int(Seals.values(-1)["hearts"]), 4)
	assert_near(float(Seals.values(-1)["boss"]), 0.1, 0.0001)


## Each step moves its own values and only those: ARCHMAGE its four scalars, each Seal the three per-Seal
## scalars and its rule's values; crystals and luck rise every step from ARCHMAGE.
func test_each_step_moves_its_values_and_only_those() -> void:
	var easy := Seals.values(-1)
	var base := Seals.values(0)
	for k: String in base:
		var moved: bool = easy[k] != base[k]
		assert_eq(moved, Seals.APPRENTICE.has(k) or k == "crystals", "APPRENTICE moves " + k)
	var arch := Seals.values(1)
	for k: String in base:
		var moved: bool = arch[k] != base[k]
		assert_eq(moved, Seals.ARCHMAGE.has(k) or k == "crystals" or k == "luck", "ARCHMAGE moves " + k)
	for level: int in range(2, Seals.MAX + 1):
		var lo := Seals.values(level - 1)
		var hi := Seals.values(level)
		var rule: Dictionary = Seals.RULES[level - 2][2]
		for k: String in base:
			var moved: bool = hi[k] != lo[k]
			var expect: bool = SCALARS.has(k) or k == "crystals" or k == "luck" or rule.has(k)
			assert_eq(moved, expect, "%s moves %s" % [Seals.title(level), k])
		for k: String in SCALARS:
			assert_near(float(hi[k]) - float(lo[k]), float(Seals.PER_SEAL[k]), 0.0001, k)
		assert_true(float(hi.crystals) > float(lo.crystals))
		assert_true(int(hi.luck) > int(lo.luck))


func test_rules_are_cumulative() -> void:
	var top := Seals.values(Seals.MAX)
	for i: int in range(Seals.RULES.size()):
		var rule: Dictionary = Seals.RULES[i][2]
		for k: String in rule:
			assert_eq(top[k], rule[k], "SEAL VIII keeps " + k)
			assert_eq(Seals.values(i + 1)[k], Seals.BASE[k], "%s is not on below its Seal" % k)
	assert_near(float(top.hp), float(Seals.ARCHMAGE.hp) + float(Seals.PER_SEAL.hp) * 8)
	assert_eq(int(top.cap), 325)


## § 43's numbers: ARCHMAGE x1.20 health and x1.25 boss health, each Seal +0.08 health, +0.05 horde and +0.10 boss;
## SEAL II's omens warn half as long (omen), SEAL VI draws a fate at each act boss (boss_fate); rules pile up.
func test_the_ladder_plays_section_43s_numbers() -> void:
	var hp := [1.20, 1.28, 1.36, 1.44, 1.52, 1.60, 1.68, 1.76, 1.84]
	var horde := [1.0, 1.05, 1.10, 1.15, 1.20, 1.25, 1.30, 1.35, 1.40]
	var boss := [1.25, 1.35, 1.45, 1.55, 1.65, 1.75, 1.85, 1.95, 2.05]
	for level: int in range(1, Seals.MAX + 1):
		var v := Seals.values(level)
		assert_near(float(v.hp), float(hp[level - 1]), 0.0001, Seals.title(level) + " health")
		assert_near(float(v.horde), float(horde[level - 1]), 0.0001, Seals.title(level) + " horde")
		assert_near(float(v.boss), float(boss[level - 1]), 0.0001, Seals.title(level) + " boss health")
	assert_near(float(Seals.values(2).omen), 1.0)
	assert_near(float(Seals.values(3).omen), 0.5, 0.0001, "SEAL II: rifts and omens warn half as long")
	assert_near(float(Seals.values(3).rift), 0.5)
	assert_false(bool(Seals.values(6).boss_fate))
	assert_true(bool(Seals.values(7).boss_fate), "SEAL VI: a cruel fate at each act boss")
	assert_true(bool(Seals.values(Seals.MAX).boss_fate) and float(Seals.values(Seals.MAX).omen) == 0.5, "rules pile up")


## ARCHMAGE is locked on a new profile (START_UNLOCKED 0) and the WIZARD win opens it. A profile the build before
## wrote (this exact file: a fresh profile after two runs, saved by main 6e4d3dad3) keeps ARCHMAGE open.
func test_archmage_is_won_on_a_new_profile_and_kept_on_an_old_one() -> void:
	assert_eq(Seals.START_UNLOCKED, 0)
	var p := Profile.new()
	assert_true(p.seal_open(Seals.MIN) and p.seal_open(0), "APPRENTICE and WIZARD are open")
	assert_false(p.seal_open(1), "ARCHMAGE is locked on a new profile")
	assert_eq(p.playable_seal(1), 0, "a lobby asking for it plays WIZARD")
	p.finish_run({"won": false, "seal": 0})
	assert_false(p.seal_open(1), "a loss opens nothing")
	p.finish_run({"won": true, "seal": 0})
	assert_true(p.seal_open(1), "the WIZARD win opens ARCHMAGE")
	assert_false(p.seal_open(2))
	var old: Variant = JSON.parse_string('{"best_time":640.0,"cards":{},"crystals":50,"deeds":[],"hero":0,' +
		'"heroes":[{"cls":"mage","level":1,"look":0,"name":"HERO","points":[0,0,0,0,0,0],"race":"human","school":0,' +
		'"sockets":["","",""],"xp":0}],"high_score":52000,"kills_total":2600,"pots_mask":0,"pots_run":-1,' +
		'"revives_total":0,"runs":2,"seal_best":-2,"seal_prizes":[],"seal_unlocked":1,"secrets":[],' +
		'"sockets":["","",""],"talked":[],"unlocks":{},"urns":0,"version":2,"wins":0,"wishes":0}')
	var q := Profile.from_dict(old)
	assert_true(q.seal_open(1), "an old profile keeps ARCHMAGE open")
	assert_false(q.seal_open(2))
	assert_eq(q.playable_seal(1), 1)
	assert_eq(q.crystals, 50)
	assert_eq(q.runs, 2)
	var back := Profile.from_dict(JSON.parse_string(JSON.stringify(q.to_dict())))
	assert_true(back.seal_open(1), "and still has it once saved again")


## TEN OF PENTACLES's step: the next one up (next_step, next_values); from SEAL VIII, SEAL VIII with PER_SEAL once
## more. The gold rim (rim) belongs to a profile that has won SEAL VIII.
func test_next_step_and_the_rim() -> void:
	for level: int in range(Seals.MIN, Seals.MAX):
		assert_eq(Seals.next_step(level), level + 1)
		assert_eq(Seals.next_values(level), Seals.values(level + 1), Seals.title(level))
	assert_eq(Seals.next_step(Seals.MAX), Seals.MAX, "none above SEAL VIII")
	var top := Seals.values(Seals.MAX)
	var more := Seals.next_values(Seals.MAX)
	for k: String in top:
		if Seals.PER_SEAL.has(k):
			assert_near(float(more[k]), float(top[k]) + float(Seals.PER_SEAL[k]), 0.0001, "one more step of " + k)
		else:
			assert_eq(more[k], top[k], "SEAL VIII's own " + k)
	assert_true(Seals.rim(Seals.MAX), "a SEAL VIII win wears the rim")
	assert_false(Seals.rim(Seals.MAX - 1))
	assert_false(Seals.rim(Seals.MIN - 1), "no win yet")


func test_rewards() -> void:
	assert_near(Seals.crystal_mul(-1), 0.5)
	assert_near(Seals.crystal_mul(0), 1.0)
	assert_near(Seals.crystal_mul(9), 10.0)
	assert_eq(Seals.luck(1), 1)
	assert_eq(Seals.luck(9), 10)
	assert_eq(Seals.prize(-1), 0)
	assert_eq(Seals.prize(0), 0)
	assert_eq(Seals.prize(1), 50)
	assert_eq(Seals.prize(5), 50 * 25)
	assert_eq(Seals.card(1), -1)
	for level: int in range(2, Seals.MAX + 1):
		var c := Seals.card(level)
		assert_true(c >= 0 and Cards.enemy(c) == -1, Seals.title(level) + " has its own card, dropped by no monster")
		assert_eq(Seals.of_card(c), level)
	assert_eq(Seals.of_card(World.GOBLIN), Seals.MIN - 1)


func test_describe_names_the_rule() -> void:
	assert_eq(Seals.describe(2).begins_with("HUNGER"), true)
	assert_eq(Seals.describe(9).begins_with("DARKNESS"), true)
	assert_true(Seals.describe(-1) != "")


## The lobby row (title.gd LOBBY_SEAL_ROW): name at the left, the multiplier and prize at the right and the rule
## centred between, each separated by at least GAP px, for every step, open or locked, prize paid or not.
func test_the_lobby_rows_longest_text_fits_its_box() -> void:
	const GAP := 8
	var box: Rect2 = load("res://game/ui/title.gd").LOBBY_SEAL_ROW
	for level: int in range(Seals.MIN, Seals.MAX + 1):
		for open: bool in [true, false]:
			for prize: int in [0, Seals.prize(level)]:
				var t := Seals.row(level, open, prize)
				var need := 4 + PixelFont.text_width(t[0], 1) + GAP + PixelFont.text_width(t[1], 1) + GAP + PixelFont.text_width(t[2], 1) + 4
				assert_true(need <= int(box.size.x), "%s row is %d px wide" % [Seals.title(level), need])


## Lobby taps (title.gd lobby_tap_zone): the whole Seal row steps the ladder, the start zone begins below it.
func test_lobby_taps_on_the_seal_row_step_and_never_start() -> void:
	var title: GDScript = load("res://game/ui/title.gd")
	var box: Rect2 = title.LOBBY_SEAL_ROW
	for y: float in [box.position.y, box.position.y + box.size.y * 0.5, box.end.y - 0.5]:
		assert_eq(title.lobby_tap_zone(Vector2(box.position.x + 2, y)), -1, "left half at y %s" % y)
		assert_eq(title.lobby_tap_zone(Vector2(box.end.x - 2, y)), 1, "right half at y %s" % y)
	assert_eq(title.lobby_tap_zone(Vector2(240, box.end.y)), 2, "just below the row starts")
	assert_eq(title.lobby_tap_zone(Vector2(240, 236)), 2, "the TAP HERE TO START line")
	assert_eq(title.lobby_tap_zone(Vector2(240, box.position.y - 1)), 0, "the seats above do nothing")


## The results line (Seals.pay_line) fits the 480 px screen with a margin.
func test_the_results_line_fits() -> void:
	for level: int in range(Seals.MIN, Seals.MAX + 1):
		var pay := {"seal": level, "mul": Seals.crystal_mul(level), "bounty": 9999, "prize": Seals.prize(level), "card": Seals.card(level)}
		assert_true(PixelFont.text_width(Seals.pay_line(pay), 1) <= 470, Seals.pay_line(pay))
		pay["reading"] = 2.0 # TEN OF PENTACLES
		assert_true(PixelFont.text_width(Seals.pay_line(pay), 1) <= 470, Seals.pay_line(pay))
	assert_eq(Seals.pay_line({"seal": 0, "mul": 1.0, "bounty": 0, "prize": 0, "card": -1}), "WIZARD  BOUNTIES X1")
