extends TestCase
## Cards: monster card data, drop chances and socket stats (game/logic/cards.gd).


func test_one_card_per_enemy_type() -> void:
	assert_eq(Cards.count(), 22 + 8, "a card per kind of monster, then one per Seal")
	var keys := {}
	for i: int in range(Cards.count()):
		assert_false(keys.has(Cards.key(i)), "duplicate key " + Cards.key(i))
		keys[Cards.key(i)] = true
		assert_eq(Cards.index_of(Cards.key(i)), i)
		assert_true(Cards.socket(i) >= 0 and Cards.socket(i) < Cards.SOCKETS)
		# The album and the reveal draw these on a 50 px card and a 104 px socket box.
		assert_true(PixelFont.text_width(Cards.card_name(i).trim_prefix("THE "), 1) <= 96, Cards.key(i) + " name too wide")
		assert_true(PixelFont.text_width(Cards.bonus_text(i), 1) <= 88, Cards.key(i) + " bonus too wide")
		assert_true(PixelFont.text_width(Cards.lore(i), 1) <= 320, Cards.key(i) + " lore too wide")
	assert_eq(Cards.key(World.LICH), "lich")
	assert_eq(Cards.index_of("nope"), -1)


func test_every_socket_has_a_card() -> void:
	var per := [0, 0, 0]
	for i: int in range(Cards.count()):
		per[Cards.socket(i)] += 1
	for s: int in range(Cards.SOCKETS):
		assert_true(per[s] >= 2, Cards.SOCKET_NAMES[s] + " has too few cards")


func test_card_run_chance_and_the_card_a_kill_drops() -> void:
	assert_near(Cards.card_run_chance(0.01, 1.0), 0.01)
	assert_near(Cards.card_run_chance(0.01, 1.5), 0.015, 0.0001, "the Seals' card odds raise it")
	assert_near(Cards.card_run_chance(1.0, 1.5), 1.0)
	assert_eq(Cards.run_card(World.GOBLIN, false, -1), Cards.for_enemy(World.GOBLIN))
	assert_eq(Cards.run_card(World.LICH, false, Seals.card(5)), Cards.for_enemy(World.LICH), "a Lich visit: the Lich card")
	assert_eq(Cards.run_card(World.LICH, true, Seals.card(5)), Seals.card(5), "a Seal's Archlich: its Seal card")
	assert_eq(Cards.run_card(World.LICH, true, -1), Cards.for_enemy(World.LICH))
	assert_eq(Cards.run_card(99, false, -1), -1)


func test_socket_stats_only_count_cards_in_their_own_socket() -> void:
	var orc: int = World.ORC # staff, +10% damage
	var bat: int = World.BAT # hat, +10% speed
	var st := Cards.socket_stats([bat, -1, orc])
	assert_near(float(st[Loot.ST_MIGHT]), 0.10)
	assert_near(float(st[Loot.ST_SWIFT]), 0.10)
	var wrong := Cards.socket_stats([orc, orc, -1])
	for v: Variant in wrong:
		assert_eq(float(v), 0.0, "a card in the wrong socket counted")


func test_secrets_are_listed_once_and_words_answer() -> void:
	var keys := {}
	for row: Array in Secrets.ALL:
		assert_false(keys.has(row[0]), "duplicate secret " + row[0])
		keys[row[0]] = true
	for word: String in Secrets.WORDS:
		var key: String = Secrets.WORDS[word][1]
		assert_true(key == "" or keys.has(key), word + " points at an unlisted secret")
		assert_true(PixelFont.text_width(Secrets.WORDS[word][0], 1) <= 440, word + " reply too wide")
		for ch: String in word:
			assert_true("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.".contains(ch), word + " cannot be spelled on the board")
	assert_eq(Secrets.answer(" abracadabra ")[1], "abracadabra")
	assert_true(Secrets.answer("NOTHING").is_empty())
	var p := Profile.new()
	p.find_secret("cat")
	p.find_secret("not_listed")
	assert_eq(Secrets.found(p), 1)


## The eight Seal cards: socketable like the others, never dropped by a monster's own roll.
func test_seal_cards_follow_the_monsters() -> void:
	for level: int in range(2, Seals.MAX + 1):
		var c := Seals.card(level)
		assert_eq(Cards.key(c), "seal_%d" % (level - 1))
		assert_true(Cards.socket(c) >= 0 and Cards.socket(c) < Cards.SOCKETS)
		var sockets := [-1, -1, -1]
		sockets[Cards.socket(c)] = c
		var st := Cards.socket_stats(sockets)
		assert_true(float(st[Cards.CARDS[c][3]]) > 0.0, Cards.key(c) + " adds its stat when socketed")
	for i: int in range(Cards.count()):
		assert_eq(Cards.enemy(i) < 0, Cards.key(i).begins_with("seal_"), Cards.key(i))


## Cards map to enemy kinds explicitly: every one of the 22 kinds has its card, Seal cards have no kind.
func test_cards_map_to_enemies_by_kind_not_index() -> void:
	assert_eq(Bestiary.count(), 22)
	for t: int in range(Bestiary.count()):
		var c := Cards.for_enemy(t)
		assert_true(c >= 0, "kind %d has a card" % t)
		assert_eq(Cards.enemy(c), t)
		assert_eq(Cards.run_card(t, false, -1), c)
		assert_true(MonsterCard.face_texture(t) != null, "a picture for its face: kind %d" % t)
	assert_eq(Cards.for_enemy(Bestiary.BLOAT), 20)
	assert_eq(Cards.for_enemy(Bestiary.GHOSTWRITER), 29)
	assert_eq(Cards.for_enemy(-1), -1)
	assert_eq(Cards.enemy(-1), -1)
	assert_eq(Cards.enemy(99), -1)
	for i: int in range(200):
		var r := RandomNumberGenerator.new()
		r.seed = i
		assert_true(Cards.enemy(Sanctum.roll_card(r)) >= 0, "pots and urns never hand out a Seal card")


## The album (game/ui/card_album.gd) pages its grid: every page's cells sit above the info panel, inside 270 px,
## and up/down reach every card.
func test_album_pages_fit_and_reach_every_card() -> void:
	var album := CardAlbum.new()
	assert_eq(CardAlbum.pages(), 3, "22 monster cards on two pages, the 8 Seal cards on a third")
	var places := CardAlbum.layout()
	for k: int in range(22):
		assert_true(Cards.enemy(places[k]) >= 0, "no gap and no Seal card among the first 22 places")
	for k: int in range(22, 24):
		assert_eq(places[k], -1)
	for i: int in range(Cards.count()):
		album.sel = i
		var r := album._cell(i)
		assert_true(r.end.y + 2 <= 202 and r.position.y >= 30, "card %d sits in the grid" % i)
		assert_true(r.end.x <= 472)
		assert_eq(places[CardAlbum.slot_of(i)], i)
	var seen := {}
	for start: int in range(CardAlbum.COLS):
		var i: int = places[start]
		for k: int in range(10):
			seen[i] = true
			i = CardAlbum._row_step(i, 1)
	assert_eq(seen.size(), Cards.count(), "down reaches every card")
	var up := CardAlbum._row_step(places[0], -1)
	assert_eq(CardAlbum.slot_of(up) % CardAlbum.COLS, 0, "up from the top wraps down the same column")
	assert_true(CardAlbum.slot_of(up) > 2 * CardAlbum.PAGE)
	var walked := {}
	var c := 0
	for k: int in range(Cards.count()):
		walked[c] = true
		c = CardAlbum._side_step(c, 1)
	assert_eq(walked.size(), Cards.count(), "right reaches every card, and wraps")
	assert_eq(c, 0)
	album.sel = 3
	album._turn(1)
	assert_eq(album.page(), 1)
	album._turn(1)
	assert_eq(album.page(), 2)
	album._turn(1)
	assert_eq(album.sel, 3, "three turns come home")
	album.sel = places[10 + CardAlbum.PAGE]
	album._turn(1)
	assert_eq(album.page(), 2, "a short page takes its last card")


## The monster cards are the ones a kind of monster drops (22); the Seal cards are not among them.
func test_monster_count_leaves_out_the_seal_cards() -> void:
	var n := 0
	for i: int in range(Cards.count()):
		n += 1 if Cards.enemy(i) >= 0 else 0
	assert_eq(Cards.monster_count(), n)
	assert_eq(Cards.monster_count(), 22)
	assert_true(Cards.monster_count() < Cards.count())


## CL § 48: the ten new rows, in order, with their socket, stat, amount and words.
func test_the_ten_new_rows() -> void:
	var want := [
		["bloat", "THE POWDER KEG", Cards.STAFF, Cards.X_NOVA, 1.0, "+1 NOVA", Bestiary.BLOAT],
		["coffin", "THE LIGHT SLEEPER", Cards.HAT, Cards.X_XP, 0.08, "+8% XP", Bestiary.COFFIN],
		["guard", "THE SHIELD-BEARER", Cards.ROBE, Loot.ST_WARD, 0.08, "8% WARD", Bestiary.GUARD],
		["cinderling", "THE FIRESTARTER", Cards.HAT, Loot.ST_SWIFT, 0.08, "+8% SPEED", Bestiary.CINDERLING],
		["censor", "THE CENSOR", Cards.HAT, Loot.ST_FOCUS, 0.10, "-10% COOLDOWN", Bestiary.CENSOR],
		["hound", "THE PACK", Cards.STAFF, Loot.ST_MIGHT, 0.12, "+12% DAMAGE", Bestiary.HOUND],
		["shard", "THE FALLEN STAR", Cards.STAFF, Cards.X_LUCK, 1.0, "+1 LUCK", Bestiary.SHARD],
		["ten_of_swords", "THE TENTH BLADE", Cards.STAFF, Loot.ST_MIGHT, 0.15, "+15% DAMAGE", Bestiary.SWORDS],
		["chandelier", "THE CHANDELIER", Cards.ROBE, Loot.ST_VIGOR, 3.0, "+3 HEARTS", Bestiary.CHANDELIER],
		["ghostwriter", "THE GHOST WRITER", Cards.HAT, Cards.X_REDRAW, 1.0, "+1 REDRAW", Bestiary.GHOSTWRITER]]
	for k: int in range(want.size()):
		var i := 20 + k
		var w: Array = want[k]
		assert_eq(Cards.key(i), w[0])
		assert_eq(Cards.card_name(i), w[1])
		assert_eq(Cards.socket(i), w[2])
		assert_eq(int(Cards.CARDS[i][3]), w[3])
		assert_near(float(Cards.CARDS[i][4]), float(w[4]))
		assert_eq(Cards.bonus_text(i), w[5])
		assert_eq(Cards.enemy(i), w[6])
		assert_true(Cards.lore(i).ends_with("."))
	var per := [0, 0, 0]
	for i: int in range(Cards.count()):
		if Cards.enemy(i) >= 0:
			per[Cards.socket(i)] += 1
	assert_eq(per, [8, 7, 7], "HAT 8, ROBE 7, STAFF 7 among the 22 monster cards")


func test_card_names_are_unique_across_the_game() -> void:
	var seen := {}
	for i: int in range(Cards.count()):
		seen[Cards.card_name(i)] = seen.get(Cards.card_name(i), 0) + 1
	for n: String in seen:
		assert_eq(int(seen[n]), 1, "card name " + n)
	for i: int in range(Loot.count()):
		assert_false(seen.has(String(Loot.ITEMS[i][1])), "an item named as a card")
	for row: Array in Upgrades.CATALOG:
		assert_false(seen.has(String(row[1])), "an upgrade named as a card")


## The four stats no card had work in a run: socketed, they sit in socket_extras and nowhere else.
func test_card_only_stats_are_extras_not_armour() -> void:
	var st := Cards.socket_stats([Cards.index_of("coffin"), -1, Cards.index_of("bloat")])
	assert_eq(st.size(), Loot.STAT_COUNT)
	for v: Variant in st:
		assert_eq(float(v), 0.0, "an extra leaked into the armour layout")
	var ex := Cards.socket_extras([Cards.index_of("ghostwriter"), -1, Cards.index_of("bloat")])
	assert_eq(int(ex.novas), 1)
	assert_eq(int(ex.redraws), 1)
	assert_near(float(ex.xp), 0.0)
	var wrong := Cards.socket_extras([Cards.index_of("bloat"), -1, -1])
	assert_eq(int(wrong.novas), 0, "a card in the wrong socket counts for nothing")
	assert_eq(Cards.extras_words(Cards.index_of("shard")), "+1 LUCK")


## A world whose one wizard wears hero `h` (a human mage with these cards socketed), past its first step.
func _run_with(cards: Array[String], seed_value: int = 5) -> World:
	var w := World.new([0], seed_value, Tuning.new())
	var h := Hero.make(Races.HUMAN, Classes.MAGE, 0)
	for k: String in cards:
		h.sockets[Cards.socket(Cards.index_of(k))] = k
	w.apply_hero(w.players[0], h.to_dict())
	w.phase = World.PH_FIGHT
	return w


func test_a_socketed_powder_keg_starts_her_with_one_more_nova() -> void:
	var plain := _run_with([] as Array[String])
	var keg := _run_with(["bloat"] as Array[String])
	assert_eq(keg.players[0].bombs, plain.players[0].bombs + 1)


func test_a_socketed_ghost_writer_gives_a_redraw_and_the_fallen_star_chest_luck() -> void:
	var plain := _run_with([] as Array[String])
	var w := _run_with(["ghostwriter", "shard"] as Array[String])
	assert_eq(w.players[0].redraws, plain.players[0].redraws + 1)
	assert_near(w.players[0].luck, plain.players[0].luck + 1.0)


func test_a_socketed_light_sleeper_pays_more_xp_for_a_gem() -> void:
	var plain := _run_with([] as Array[String])
	var w := _run_with(["coffin"] as Array[String])
	assert_near(w.players[0].card_xp, 0.08)
	var gem := World.Pickup.new()
	gem.kind = World.PK_XP
	gem.value = 100
	var a := plain.party_xp
	plain._collect(plain.players[0], gem)
	var b := w.party_xp
	w._collect(w.players[0], gem)
	assert_eq(w.party_xp - b, plain.party_xp - a + 8, "+8% of a 100 XP gem")


## A card the hero does not wear changes nothing: the golden runs hold none.
func test_no_card_no_extras() -> void:
	var w := _run_with([] as Array[String])
	assert_eq(w.players[0].card_xp, 0.0)


func test_a_boss_card_drops_from_its_boss_in_a_card_run_that_names_it() -> void:
	for kind: int in [Bestiary.CHANDELIER, Bestiary.GHOSTWRITER]:
		var t := Tuning.new()
		t.card_run_chance = 1.0
		t.card_run_urn = 0.0
		t.loot_moment_from = 0.0
		t.loot_moment_to = 0.0
		var w := World.new([0], 3, t)
		var idx := Cards.for_enemy(kind)
		var choices := WorldDrops.run_card_choices(w)
		assert_true(choices.has(idx), "the run can name " + Cards.card_name(idx))
		w.run_loot.card_kind = (choices.find(idx) + 0.5) / choices.size()
		WorldDrops._roll_card(w, w.spawn_enemy(Bestiary.GOBLIN, 0, Vector2(150, 120)))
		var on_floor := 0
		for k: World.Pickup in w.pickups:
			on_floor += 1 if k.kind == World.PK_CARD else 0
		assert_eq(on_floor, 0, "not from a goblin")
		WorldDrops._roll_card(w, w.spawn_enemy(kind, 0, Vector2(150, 120)))
		var card: World.Pickup = null
		for k: World.Pickup in w.pickups:
			if k.kind == World.PK_CARD:
				card = k
		assert_true(card != null and card.value == idx, "its boss drops " + Cards.card_name(idx))


## The boss cards are half as likely as the others in a pot (as THE LICH).
func test_boss_cards_come_from_pots_at_half_the_odds() -> void:
	var seen := {}
	var r := RandomNumberGenerator.new()
	r.seed = 99
	for i: int in range(6000):
		var c := Sanctum.roll_card(r)
		seen[c] = int(seen.get(c, 0)) + 1
	var plain := float(seen[Cards.index_of("bloat")])
	for k: String in ["lich", "chandelier", "ghostwriter"]:
		var n := float(seen[Cards.index_of(k)])
		assert_true(n > plain * 0.35 and n < plain * 0.7, "%s %d against %d" % [k, int(n), int(plain)])
	for i: int in range(Cards.count()):
		if Cards.enemy(i) < 0:
			assert_false(seen.has(i), "a Seal card from a pot")


## An old save's sockets and cards still load: the old keys keep their places, an unknown key is dropped.
func test_old_saves_still_load() -> void:
	assert_eq(Cards.index_of("goblin"), 0)
	assert_eq(Cards.index_of("priest"), 11)
	assert_eq(Cards.index_of("seal_8"), 19)
	var h := Hero.from_dict({"sockets": ["bat", "gargoyle", "orc"], "race": 0, "cls": 0})
	assert_eq(h.sockets, ["bat", "gargoyle", "orc"])
	var h2 := Hero.from_dict({"sockets": ["bloat", "chandelier", "ten_of_swords"]})
	assert_eq(h2.sockets, ["", "chandelier", "ten_of_swords"],
		"a hat key in the robe slot is refused, a right key stays")


## The album's small cards (44 px of text) draw every monster card's name in at most two lines that fit.
func test_every_card_name_fits_the_small_card_in_two_lines() -> void:
	for i: int in range(Cards.count()):
		var lines := MonsterCard.name_lines(Cards.card_name(i), 44.0)
		assert_true(lines.size() >= 1 and lines.size() <= 2, Cards.key(i) + " lines")
		for l: String in lines:
			assert_true(PixelFont.text_width(l, 1) <= 44.0, "%s: %s" % [Cards.key(i), l])
