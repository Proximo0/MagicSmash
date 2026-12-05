extends TestCase
## The satchel's saved half (docs/content_list.md § 46, § 45's provisions): a hero's pockets and keepsake, the
## profile's keepsakes, THE SATCHEL on the shelf, the counter's calls, booking a run's finds (KEEP), and the save's
## version 3 (a version 2 save written by main's code loses nothing). game/logic/hero.gd, profile.gd, loot.gd,
## results.gd's finds and game/autoload/save.gd.

## Written by main's code before job P2 (tests/unit/fixtures: a profile with every field to_dict wrote, three heroes)
## and the content keys that profile opened then.
const V2_FIXTURE := "res://tests/unit/fixtures/profile_v2_main.json"
const V2_OPENED := "res://tests/unit/fixtures/profile_v2_main_opened.json"
## Main's version 2 keys, written out: the profile's 23 and a hero's 9.
const V2_TOP_KEYS: Array[String] = ["best_time", "cards", "crystals", "deeds", "hero", "heroes", "high_score",
	"kills_total", "pots_mask", "pots_run", "revives_total", "runs", "seal_best", "seal_prizes", "seal_unlocked",
	"secrets", "sockets", "talked", "unlocks", "urns", "version", "wins", "wishes"]
const V2_HERO_KEYS: Array[String] = ["cls", "level", "look", "name", "points", "race", "school", "sockets", "xp"]
## The keys version 3 added to the profile: the satchel's keepsakes, then Overtime's bests and the Daily Draw's scores
## (docs/content_list.md § 49) and the evolutions taken (§ 50's TWO ROADS), joined with defaults.
const V3_TOP_KEYS: Array[String] = ["keepsakes", "ot_best", "daily_day", "daily_day_best", "daily_best", "evos"]

var _dir := ""


func _fresh_dir(name: String) -> String:
	_dir = OS.get_temp_dir().path_join("ms_test_satchel_%s_%d" % [name, OS.get_process_id()])
	DirAccess.make_dir_recursive_absolute(_dir)
	for f: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir + "/" + f)
	return _dir + "/profile.json"


func _cleanup() -> void:
	for f: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir + "/" + f)
	DirAccess.remove_absolute(_dir)


func _put(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _sorted(keys: Array) -> Array:
	var out := keys.duplicate()
	out.sort()
	return out


func _armor(key: String, tier: int) -> Dictionary:
	return {"kind": Hero.POCKET_ARMOR, "key": key, "tier": tier}


func _prov(key: String) -> Dictionary:
	return {"kind": Hero.POCKET_PROV, "key": key, "tier": Loot.COMMON}


func _json(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d))


## A profile of `n` heroes (a MAGE first, then KNIGHT, ARCHER, PRIEST) and plenty of crystals.
func _profile(n: int = 2) -> Profile:
	var p := Profile.new()
	p.crystals = 1000
	var classes := [Classes.MAGE, Classes.KNIGHT, Classes.ARCHER, Classes.PRIEST]
	p.heroes = []
	for i: int in range(n):
		p.heroes.append(Hero.make(Races.HUMAN, classes[i % classes.size()], 0, "H%d" % i))
	return p


## A record with these finds: slot -> [[armour key, tier], ...].
func _record(finds: Dictionary) -> Results:
	var r := Results.new(finds.keys())
	for slot: int in finds:
		for f: Array in finds[slot]:
			r.add_find(slot, Loot.index_of(f[0]), int(f[1]))
	return r


# ------------------------------------------------------------------ the save --

## Main's own version 2 file (made by main's code, tests/unit/fixtures) opens everything it opened and loses nothing:
## not newer, every key it held comes back, every hero's satchel is empty, and its version 3 write reads back the same.
func test_main_s_version_2_save_loses_nothing() -> void:
	var text := FileAccess.get_file_as_string(V2_FIXTURE)
	var file: Dictionary = JSON.parse_string(text)
	assert_eq(int(file["version"]), 2, "the fixture is a version 2 save")
	assert_eq(_sorted(file.keys()), _sorted(V2_TOP_KEYS), "main's top-level keys")
	assert_eq(_sorted((file["heroes"][0] as Dictionary).keys()), _sorted(V2_HERO_KEYS), "main's hero keys")
	var path := _fresh_dir("v2main")
	_put(path, text)
	var p := Save.read_profile(path, path + ".old", true)
	assert_false(p.newer, "a version 2 save is not newer")
	var back := _json(p.to_dict())
	# What its record proves joins it (CL § 50, test_deeds): 38 runs lost are THE TOWER REMEMBERS, paid once.
	assert_eq(back["deeds"], (file["deeds"] as Array) + ["FALLS_5"], "every deed it held, then the proven one")
	assert_eq(int(back["crystals"]), int(file["crystals"]) + Achievements.crystals_of("FALLS_5"))
	for k: String in file:
		if k != "version" and k != "deeds" and k != "crystals":
			assert_eq(back[k] if k != "heroes" else _old_hero_keys(back[k]), file[k], k)
	assert_eq(int(back["version"]), Profile.VERSION)
	var opened: Array = (JSON.parse_string(FileAccess.get_file_as_string(V2_OPENED)) as Dictionary)["opened"]
	assert_eq(_sorted(p.opened().keys()), opened, "opens what main opened")
	assert_eq(p.keepsakes, [], "no keepsakes")
	for h: Hero in p.heroes:
		assert_eq(h.pockets, [], h.name + "'s pockets")
		assert_eq(h.keepsake, "", h.name + "'s keepsake")
	assert_eq(int(file["hero"]), p.hero, "the active hero")
	assert_eq(p.talked.keys(), ["0/first", "2/first", "lesson/move", "lesson/nova"], "talked, lessons too")
	assert_true(p.deeds.has("A_DEED_THIS_BUILD_DOES_NOT_KNOW"), "a deed this build does not know stays")
	assert_true(Save.write_profile(path, p), "written as version 3")
	var again := Save.read_profile(path, path + ".old", true)
	assert_eq(var_to_str(again.to_dict()), var_to_str(p.to_dict()), "the version 3 write reads back the same")
	assert_eq(int((JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary)["version"]), 3)
	_cleanup()


## Each hero dict cut to main's nine keys.
func _old_hero_keys(heroes: Array) -> Array:
	var out: Array = []
	for hd: Dictionary in heroes:
		var cut := {}
		for k: String in V2_HERO_KEYS:
			cut[k] = hd[k]
		out.append(cut)
	return out


## A version 2 save made here from today's to_dict (version 2, the keys of version 3 gone) has main's keys
## and round-trips: the same keys come back, the satchel empty, and its version 3 write reads back the same.
func test_a_version_2_save_made_here_round_trips() -> void:
	var p := _profile(3)
	p.crystals = 77
	p.unlocks = {"vigor": 1, "luck": 2}
	p.talked = {"1/first": true, "lesson/cards": true}
	p.hero = 1
	var d := _json(p.to_dict())
	d["version"] = 2
	for k: String in V3_TOP_KEYS:
		d.erase(k)
	for hd: Dictionary in d["heroes"]:
		hd.erase("pockets")
		hd.erase("keepsake")
	assert_eq(_sorted(d.keys()), _sorted(V2_TOP_KEYS))
	assert_eq(_sorted((d["heroes"][0] as Dictionary).keys()), _sorted(V2_HERO_KEYS))
	var path := _fresh_dir("v2here")
	_put(path, JSON.stringify(d))
	var q := Save.read_profile(path, path + ".old", true)
	assert_false(q.newer)
	var back := _json(q.to_dict())
	for k: String in d:
		if k != "version":
			assert_eq(back[k] if k != "heroes" else _old_hero_keys(back[k]), d[k], k)
	assert_true(Save.write_profile(path, q))
	assert_eq(var_to_str(Save.read_profile(path, path + ".old", true).to_dict()), var_to_str(q.to_dict()))
	_cleanup()


## A version 3 profile with full pockets, worn keepsakes and two entries of one keepsake round-trips through JSON.
func test_a_version_3_profile_round_trips() -> void:
	var p := _profile(3)
	p.unlocks["satchel"] = 2
	p.keepsakes = ["might", "might", "ward"]
	p.heroes[0].keepsake = "might"
	p.heroes[1].keepsake = "might"
	p.heroes[2].keepsake = "ward"
	p.heroes[0].pockets = [_armor("focus", Loot.LEGENDARY), _prov("elixir"), _prov("novas")]
	p.heroes[1].pockets = [_prov("tome")]
	var d := _json(p.to_dict())
	assert_eq(int(d["version"]), 3)
	assert_eq(d["keepsakes"], ["might", "might", "ward"])
	assert_eq(_sorted((d["heroes"][0] as Dictionary).keys()), _sorted(V2_HERO_KEYS + ["pockets", "keepsake"]),
		"a hero's saved form has eleven keys")
	var q := Profile.from_dict(d)
	assert_eq(var_to_str(q.to_dict()), var_to_str(p.to_dict()))
	assert_eq(q.heroes[0].pockets[0], _armor("focus", Loot.LEGENDARY))
	assert_eq(typeof(q.heroes[0].pockets[0]["tier"]), TYPE_INT, "a tier is a whole number again")
	var path := _fresh_dir("v3")
	assert_true(Save.write_profile(path, p))
	assert_eq(var_to_str(Save.read_profile(path, path + ".old", true).to_dict()), var_to_str(p.to_dict()))
	_cleanup()


## A file newer than version 3 is loaded and never written over, as before.
func test_a_newer_save_than_version_3_is_kept() -> void:
	var path := _fresh_dir("newer")
	var text := "{\"version\": %d, \"crystals\": 5, \"keepsakes\": {\"one\": 1}}" % (Profile.VERSION + 1)
	_put(path, text)
	var p := Save.read_profile(path, path + ".old", true)
	assert_true(p.newer)
	assert_false(Save.write_profile(path, p))
	assert_eq(FileAccess.get_file_as_string(path), text)
	assert_eq(Profile.VERSION, 3)
	_cleanup()


# ----------------------------------------------------------------- pockets --

## clean_pocket keeps what a pocket can hold and gives {} for anything else; from_dict never raises on any value.
func test_clean_pocket_and_bad_values() -> void:
	assert_eq(Hero.clean_pocket(_armor("focus", Loot.EPIC)), _armor("focus", Loot.EPIC))
	assert_eq(Hero.clean_pocket({"kind": "armor", "key": "focus", "tier": 2.0}), _armor("focus", Loot.EPIC), "a JSON number")
	assert_eq(Hero.clean_pocket(_armor("focus", Loot.ULTRA)), _armor("focus", Loot.LEGENDARY), "no ULTRA in a pocket")
	assert_eq(Hero.clean_pocket(_armor("focus", -1)), _armor("focus", Loot.COMMON))
	assert_eq(Hero.clean_pocket({"kind": "prov", "key": "novas", "tier": 3}), _prov("novas"), "a provision is COMMON")
	for bad: Variant in [null, 3, "elixir", [1, 2], {"kind": "armor", "key": "elixir", "tier": 0},
			{"kind": "prov", "key": "might", "tier": 0}, {"kind": "hat", "key": "might", "tier": 0},
			{"kind": "armor", "key": "nope", "tier": 0}, {"kind": "armor", "key": "might", "tier": "2"},
			{"kind": "armor", "key": "might", "tier": [2]}, {"kind": "armor", "key": "might", "tier": null},
			{"kind": "armor", "key": "might"}, {"kind": ["armor"], "key": "might", "tier": 1}]:
		assert_eq(Hero.clean_pocket(bad), {}, "kept " + var_to_str(bad))
	var h := Hero.from_dict({"pockets": [_prov("elixir"), _prov("elixir"), "junk", null, _armor("ward", 9),
		_prov("tome"), _prov("novas")], "keepsake": "elixir"})
	assert_eq(h.pockets, [_prov("elixir"), _armor("ward", Loot.LEGENDARY), _prov("tome")],
		"a second ELIXIR dropped, junk dropped, at most max_pockets kept (the first ones)")
	assert_eq(h.keepsake, "", "a provision is no keepsake")
	for v: Variant in [null, 7, "x", [], {"a": 1}, [[1]]]:
		var hh := Hero.from_dict({"pockets": v, "keepsake": v})
		assert_eq(hh.pockets, [], "pockets from " + var_to_str(v))
		assert_eq(hh.keepsake, "", "keepsake from " + var_to_str(v))
	assert_eq(Hero.from_dict({"keepsake": "ward"}).keepsake, "ward")
	assert_eq(Hero.from_dict({}).pockets, [], "no key is an empty satchel")


## Profile.from_dict: unknown keepsakes are dropped, a keepsake worn by more heroes than the profile holds is taken
## off the later ones, and pockets past pocket_count() are dropped (the last ones).
func test_profile_from_dict_cleans_the_satchel() -> void:
	var p := _profile(3)
	p.keepsakes = ["might"]
	p.heroes[0].keepsake = "might"
	p.heroes[1].keepsake = "might"
	p.heroes[2].keepsake = "focus"
	p.heroes[0].pockets = [_prov("elixir"), _prov("novas"), _prov("tome")]
	var d := _json(p.to_dict())
	(d["keepsakes"] as Array).append("elixir")
	(d["keepsakes"] as Array).append(12)
	var q := Profile.from_dict(d)
	assert_eq(q.keepsakes, ["might"], "only armour keys")
	assert_eq([q.heroes[0].keepsake, q.heroes[1].keepsake, q.heroes[2].keepsake], ["might", "", ""],
		"one entry, one wearer; one the profile does not hold, none")
	assert_eq(q.heroes[0].pockets, [_prov("elixir")], "one pocket without THE SATCHEL")
	for v: Variant in [null, 5, "might", {"x": 1}]:
		var r := Profile.from_dict({"keepsakes": v, "heroes": [{"pockets": v, "keepsake": v}]})
		assert_true(r != null, "from_dict refused " + var_to_str(v))
		assert_eq(r.keepsakes, [])


## A hero has 1 + THE SATCHEL's level of pockets; THE SATCHEL is on the shelf: 300, then 900 after the SEAL III win.
func test_pockets_and_the_satchel_on_the_shelf() -> void:
	var p := _profile(2)
	p.crystals = 5000
	assert_eq(Profile.BASE_POCKETS, 1)
	assert_eq(p.pocket_count(), 1)
	assert_eq(Profile.max_pockets(), 3)
	assert_eq(p.pockets_free(0), 1)
	assert_eq(p.pockets_free(5), 0, "no such hero")
	assert_eq(p.pockets_free(-1), 0)
	assert_eq(Profile.UNBUILT, [] as Array[String])
	var i := Profile.meta_index("satchel")
	assert_true(Profile.shelf().has(i), "THE SATCHEL is on sale")
	assert_false(Profile.EFFECTS.has("satchel"), "no run effect: its pockets are the heroes'")
	assert_eq(p.closed_why(i), "")
	assert_eq(p.next_cost(i), 300)
	assert_true(p.buy(i))
	assert_eq(p.crystals, 4700)
	assert_eq(p.pocket_count(), 2)
	assert_eq(p.pockets_free(1), 2)
	assert_eq(p.closed_why(i), "WIN SEAL III")
	assert_false(p.buy(i), "level 2 before the SEAL III win")
	p.seal_best = 3
	assert_false(p.buy(i), "SEAL II is not enough")
	p.seal_best = 4
	assert_eq(p.next_cost(i), 900)
	assert_true(p.buy(i))
	assert_eq(p.crystals, 3800)
	assert_eq(p.pocket_count(), 3)
	assert_eq(p.closed_why(i), Profile.WHY_MAX)


## THE SATCHEL's row fits the shop's list (game/ui/title.gd _draw_unlocks): its name ends before its pips, its words
## before the widest price it can show.
func test_the_satchel_s_row_fits_the_shop_list() -> void:
	var row: Array = Profile.META[Profile.meta_index("satchel")]
	assert_true(44 + PixelFont.text_width(row[1], 1) + 5 <= 150, "the name runs into the pips")
	var widest := 0
	for price: String in ["300", "900", "WIN SEAL III", Profile.WHY_MAX]:
		widest = maxi(widest, PixelFont.text_width(price, 1))
	assert_true(190 + PixelFont.text_width(row[2], 1) + 4 <= 436 - widest, "the words run into the price")


# --------------------------------------------------------------- the counter --

## The counter's calls (job P3's screen): the price, the words, why she cannot buy one, and buying it into a pocket.
func test_the_counter_s_calls() -> void:
	assert_eq([Profile.provision_price("elixir"), Profile.provision_price("novas"), Profile.provision_price("tome")],
		[40, 25, 60], "CL § 45's prices")
	assert_eq(Profile.provision_price("might"), -1)
	assert_eq(Profile.provision_amount("novas"), 2, "two nova charges")
	assert_eq(Profile.provision_amount("tome"), 2, "her weapon at level 2")
	for row: Array in Profile.PROVISIONS:
		var key: String = row[Profile.PV_KEY]
		assert_true(Loot.index_of(key) >= 0, key + " is a chest item's key")
		assert_eq(Loot.kind(Loot.index_of(key)), Loot.KIND_CONSUMABLE)
		var words := Profile.provision_words(key)
		assert_true(words.length() > 0 and words.length() <= 28, "words fit: " + words)
		assert_false(words.contains("%"), "the amount is filled in: " + words)
	assert_eq(Profile.provision_words("novas"), "+2 NOVAS AT THE START")
	assert_eq(Profile.provision_words("nope"), "")
	var p := _profile(2)
	p.crystals = 100
	assert_eq(p.provision_why(0, "elixir"), "")
	assert_eq(p.provision_why(0, "nope"), Profile.WHY_UNBUILT)
	assert_eq(p.provision_why(9, "elixir"), Profile.WHY_UNBUILT, "no such hero")
	assert_true(p.buy_provision(0, "elixir"))
	assert_eq(p.crystals, 60)
	assert_eq(p.heroes[0].pockets, [_prov("elixir")])
	assert_eq(p.provision_why(0, "elixir"), Profile.WHY_PACKED, "one of each")
	assert_eq(p.provision_why(0, "novas"), Profile.WHY_NO_POCKET, "her one pocket is full")
	assert_false(p.buy_provision(0, "novas"))
	assert_eq(p.crystals, 60, "nothing paid for a refusal")
	assert_true(p.buy_provision(1, "tome"), "another hero's pockets are her own")
	assert_eq(p.crystals, 0)
	p.unlocks["satchel"] = 1
	assert_eq(p.provision_why(0, "novas"), "", "THE SATCHEL's second pocket")
	assert_false(p.buy_provision(0, "novas"), "too dear: no crystals")
	assert_eq(p.heroes[0].pockets.size(), 1)
	for w: String in [Profile.WHY_PACKED, Profile.WHY_NO_POCKET, Profile.WHY_UNBUILT]:
		assert_true(w.length() <= 12, w)


## give_pocket (tests, tools, the KEEP), empty_pocket and wear_keepsake.
func test_give_empty_and_wear() -> void:
	var p := _profile(2)
	p.unlocks["satchel"] = 1
	assert_true(p.give_pocket(0, _armor("vigor", Loot.EPIC)))
	assert_false(p.give_pocket(0, {"kind": "armor", "key": "nope", "tier": 0}))
	assert_true(p.give_pocket(0, _prov("novas")))
	assert_false(p.give_pocket(0, _prov("tome")), "no free pocket")
	assert_false(p.give_pocket(7, _prov("tome")))
	assert_true(p.give_pocket(1, _prov("tome")))
	assert_false(p.give_pocket(1, _prov("tome")), "one of each provision")
	assert_false(p.empty_pocket(0, 2))
	assert_false(p.empty_pocket(0, -1))
	assert_true(p.empty_pocket(0, 0))
	assert_eq(p.heroes[0].pockets, [_prov("novas")])
	assert_false(p.wear_keepsake(0, "might"), "the profile holds no such keepsake")
	p.keepsakes = ["might"]
	assert_true(p.wear_keepsake(0, "might"))
	assert_false(p.wear_keepsake(1, "might"), "one entry, one wearer")
	assert_true(p.wear_keepsake(0, "might"), "she may put on what she wears")
	assert_true(p.wear_keepsake(0, ""), "taken off")
	assert_true(p.wear_keepsake(1, "might"))
	assert_false(p.wear_keepsake(1, "elixir"))
	assert_false(p.wear_keepsake(5, ""))


# -------------------------------------------------------------- the chest --

## The prismatic chest always holds a piece to wear: ULTRA rolls only the six armour rows and the eight relics (CL
## § 55), at their own weights, in one draw; LEGENDARY rolls as it did. Loot.index_of and item_key read the table's key column.
func test_ultra_rolls_only_armour() -> void:
	assert_eq(Loot.index_of("might"), 0)
	assert_eq(Loot.index_of("tome"), 8)
	assert_eq(Loot.index_of("nope"), -1)
	assert_eq(Loot.item_key(3), "vigor")
	assert_eq(Loot.item_key(99), "")
	assert_true(Loot.is_armor_key("ward"))
	assert_false(Loot.is_armor_key("elixir"))
	assert_false(Loot.is_armor_key(""))
	assert_eq(Loot.KEEPSAKE_TIER, Loot.EPIC)
	assert_near(float(Loot.RARITY_MUL[Loot.KEEPSAKE_TIER]), 2.0, 0.0001, "a keepsake counts twice the base")
	var armor_w := 0.0
	for i: int in range(Loot.count()):
		if Loot.worn(i): # armour or a relic (CL § 55)
			armor_w += float(Loot.ITEMS[i][Loot.I_WEIGHT])
	var r := RandomNumberGenerator.new()
	r.seed = 99
	var seen: Array[int] = []
	seen.resize(Loot.count())
	var n := 10000
	for _i: int in range(n):
		seen[Loot.roll_item(r, Loot.ULTRA)] += 1
	for i: int in range(Loot.count()):
		var want := float(Loot.ITEMS[i][Loot.I_WEIGHT]) / armor_w if Loot.worn(i) else 0.0
		assert_near(float(seen[i]) / n, want, 0.015, Loot.item_name(i) + " at ULTRA RARE")
	var one := RandomNumberGenerator.new()
	one.seed = 3
	Loot.roll_item(one, Loot.ULTRA)
	var ref := RandomNumberGenerator.new()
	ref.seed = 3
	ref.randf()
	assert_eq(one.state, ref.state, "one draw")
	var any_consumable := false
	var leg := RandomNumberGenerator.new()
	leg.seed = 5
	for _i: int in range(2000):
		any_consumable = any_consumable or Loot.kind(Loot.roll_item(leg, Loot.LEGENDARY)) == Loot.KIND_CONSUMABLE
	assert_true(any_consumable, "a LEGENDARY chest still rolls a NOVA FLASK or a SIBYLLINE BOOK")


# ------------------------------------------------------------ the booking --

## The seats this machine books: its own rows (another peer's are not), a saved hero's index, -1 for a guest seat
## and for an apprentice.
func test_satchel_seats() -> void:
	var roster := [
		{"slot": 0, "peer": 1, "device": G.DEV_KBM, "ai": false},
		{"slot": 1, "peer": 7, "device": 0, "ai": false},
		{"slot": 2, "peer": 1, "device": G.DEV_AI, "ai": true},
		{"slot": 3, "peer": 1, "device": 2, "ai": false},
	]
	assert_eq(Profile.satchel_seats(roster, 1, {G.DEV_KBM: 1, 2: -1, 0: 0}), {0: 1, 2: -1, 3: -1})
	assert_eq(Profile.satchel_seats(roster, 7, {0: 2}), {1: 2}, "a LAN guest books its own seat")
	assert_eq(Save.satchel_seats(), {}, "a scripted run books no satchel")


## keep_list: the armour finds below ULTRA RARE, each piece once, the highest tier first, ties in the order found.
func test_keep_list_order() -> void:
	var f := [[Loot.index_of("swift"), Loot.RARE], [Loot.index_of("might"), Loot.ULTRA], [Loot.index_of("focus"), Loot.EPIC],
		[Loot.index_of("ward"), Loot.RARE], [Loot.index_of("swift"), Loot.RARE], [Loot.index_of("greed"), Loot.COMMON]]
	assert_eq(Profile.keep_list(f), [[Loot.index_of("focus"), Loot.EPIC], [Loot.index_of("swift"), Loot.RARE],
		[Loot.index_of("ward"), Loot.RARE], [Loot.index_of("greed"), Loot.COMMON]])
	assert_eq(Profile.keep_list([]), [])
	assert_eq(Profile.keep_list([[Loot.index_of("elixir"), Loot.RARE]]), [], "no consumable")


## finish_run with the seats: each saved hero keeps her best find in a free pocket at once (KEEP's default), an ULTRA
## RARE piece joins the keepsakes and is worn by its finder when she wears none; a guest's and an apprentice's ULTRA
## find is the table's too; one hero on two slots is booked once.
func test_finish_run_books_the_satchel() -> void:
	var p := _profile(2)
	p.heroes[1].keepsake = "ward"
	p.keepsakes = ["ward"]
	var rec := _record({0: [["swift", Loot.RARE], ["focus", Loot.LEGENDARY], ["might", Loot.ULTRA]],
		1: [["vigor", Loot.EPIC], ["greed", Loot.ULTRA]], 2: [["ward", Loot.ULTRA], ["focus", Loot.EPIC]],
		3: [["might", Loot.RARE]]})
	p.finish_run({"seconds": 60.0, "results": rec, "seats": {0: 0, 1: 1, 2: -1, 3: 0}})
	assert_eq(p.heroes[0].pockets, [_armor("focus", Loot.LEGENDARY)], "the best piece is kept at once")
	assert_eq(p.heroes[1].pockets, [_armor("vigor", Loot.EPIC)])
	assert_eq(p.keepsakes, ["ward", "might", "greed", "ward"], "every ULTRA RARE find, a guest's too")
	assert_eq(p.last_keepsakes, [Loot.index_of("might"), Loot.index_of("greed"), Loot.index_of("ward")])
	assert_eq(p.last_keepsake_seats, [0, 1, 2], "and who found each, for its line")
	assert_eq(p.heroes[0].keepsake, "might", "the finder wears hers")
	assert_eq(p.heroes[1].keepsake, "ward", "she keeps the one she wears")
	assert_eq((p.last_keep as Dictionary).keys(), [0, 1], "no box for a guest seat, nor a second seat of hero 0")
	assert_eq(p.last_keep[0], {"hero": 0, "list": [[Loot.index_of("focus"), Loot.LEGENDARY], [Loot.index_of("swift"), Loot.RARE]],
		"pick": 0})
	var d := _json(p.to_dict())
	assert_eq(d["keepsakes"], ["ward", "might", "greed", "ward"], "saved")
	assert_false(d.has("last_keep"), "the choice is not saved, its pocket is")
	p.finish_run({"seconds": 30.0, "results": Results.new([0]), "seats": {0: 0}})
	assert_eq(p.last_keep, {}, "a new booking starts clean")
	assert_eq(p.last_keepsakes, [])
	var q := Profile.from_dict(p.to_dict())
	var heroes_before := var_to_str(q.heroes.map(func(h: Hero) -> Dictionary: return h.to_dict()))
	q.finish_run({"seconds": 30.0, "results": rec})
	q.finish_run({"seconds": 30.0, "seats": {0: 0}})
	assert_eq(var_to_str(q.heroes.map(func(h: Hero) -> Dictionary: return h.to_dict())), heroes_before,
		"a run without seats, or without a record, books no satchel")
	assert_eq(q.keepsakes, p.keepsakes)


## A keepsake found by a guest seat is worn by the first saved hero of the booking who wears none.
func test_a_guest_s_keepsake_goes_to_a_free_wearer() -> void:
	var p := _profile(1)
	p.finish_run({"seconds": 60.0, "results": _record({0: [], 1: [["swift", Loot.ULTRA]]}), "seats": {0: 0, 1: -1}})
	assert_eq(p.heroes[0].keepsake, "swift")
	assert_eq(p.heroes[0].pockets, [], "nothing found to keep")
	assert_eq(p.last_keep, {})


## A hero whose pockets are full keeps nothing (no box), and an empty run keeps nothing.
func test_no_free_pocket_no_keep() -> void:
	var p := _profile(1)
	p.heroes[0].pockets = [_prov("elixir")]
	p.finish_run({"seconds": 60.0, "results": _record({0: [["focus", Loot.EPIC]]}), "seats": {0: 0}})
	assert_eq(p.heroes[0].pockets, [_prov("elixir")])
	assert_eq(p.last_keep, {})


## keep_pick steps the kept piece through her list and NOTHING; all or nothing.
func test_keep_pick_cycle_and_refusals() -> void:
	var p := _profile(1)
	p.unlocks["satchel"] = 1
	p.finish_run({"seconds": 60.0, "results": _record({0: [["swift", Loot.RARE], ["focus", Loot.LEGENDARY]]}), "seats": {0: 0}})
	var h: Hero = p.heroes[0]
	assert_eq(h.pockets, [_armor("focus", Loot.LEGENDARY)])
	assert_true(p.keep_pick(0, 1))
	assert_eq(h.pockets, [_armor("swift", Loot.RARE)], "the pick replaces the piece")
	assert_true(p.keep_pick(0, -1))
	assert_eq(h.pockets, [], "NOTHING frees the pocket for a provision")
	assert_eq(int(p.last_keep[0]["pick"]), -1)
	assert_true(p.buy_provision(0, "elixir"))
	assert_true(p.keep_pick(0, 0), "THE SATCHEL's second pocket takes it")
	assert_eq(h.pockets, [_prov("elixir"), _armor("focus", Loot.LEGENDARY)])
	assert_false(p.keep_pick(0, 2), "past the list")
	assert_false(p.keep_pick(0, -2))
	assert_false(p.keep_pick(3, 0), "no box for that seat")
	assert_true(p.keep_pick(0, 0), "the same pick again")
	assert_eq(h.pockets.size(), 2)
	assert_true(p.keep_pick(0, -1))
	assert_true(p.buy_provision(0, "novas"))
	assert_false(p.keep_pick(0, 0), "no free pocket left: nothing changes")
	assert_eq(h.pockets, [_prov("elixir"), _prov("novas")])
	assert_eq(int(p.last_keep[0]["pick"]), -1)


## The run that starts with them empties the pockets of the heroes it seats (Profile.begin_run); a scripted run never
## reads a satchel (clear_satchel) and Save.begin_run does nothing in one.
func test_begin_run_and_clear_satchel() -> void:
	var p := _profile(3)
	p.unlocks["satchel"] = 1
	p.keepsakes = ["might"]
	for h: Hero in p.heroes:
		h.pockets = [_prov("elixir"), _armor("ward", Loot.RARE)]
	p.heroes[2].keepsake = "might"
	p.begin_run([0, 2, 9, -1])
	assert_eq(p.heroes[0].pockets, [])
	assert_eq(p.heroes[1].pockets.size(), 2, "not seated: kept")
	assert_eq(p.heroes[2].pockets, [])
	assert_eq(p.heroes[2].keepsake, "might", "a keepsake is worn, never used up")
	var was: Profile = Save.profile
	Save.profile = p
	Save.begin_run([1])
	assert_eq(p.heroes[1].pockets.size(), 2, "a scripted run uses nothing up")
	Save.profile = was
	p.clear_satchel()
	for h: Hero in p.heroes:
		assert_eq([h.pockets, h.keepsake], [[], ""])
	assert_eq(p.keepsakes, [])
