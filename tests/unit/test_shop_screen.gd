extends TestCase
## The shop's screen (game/ui/shop.gd, game/art/shop_art.gd; docs/content_list.md § 45) and the satchel screen
## (game/ui/satchel.gd, § 46): three shelves and a counter that hold every META row and every provision once, a buy
## that pays and levels, a provision that lands in a pocket (and the refusals in words), A CLEAN SLATE, the longest
## name fitting its place, and the satchel's page listing sockets, pockets and the keepsake.


func _profile(crystals: int = 5000) -> Profile:
	var p := Profile.new()
	p.heroes = [Hero.make(Races.HUMAN, Classes.MAGE, 0, "ELOWEN")]
	p.crystals = crystals
	return p


func _shop(p: Profile) -> Shop:
	var s := Shop.new()
	s.open(p)
	return s


func _index_of(key: String, kind: String = Shop.K_META) -> int:
	var all := Shop.things()
	for i: int in range(all.size()):
		if all[i].key == key and all[i].kind == kind:
			return i
	return -1


# ------------------------------------------------------------------ the shelves --

func test_the_shelves_hold_every_row_once() -> void:
	var all := Shop.things()
	var meta: Array[String] = []
	var prov: Array[String] = []
	for th: Dictionary in all:
		if th.kind == Shop.K_META:
			meta.append(th.key)
		else:
			prov.append(th.key)
	var want_meta: Array[String] = []
	for row: Array in Profile.META:
		want_meta.append(row[0])
	meta.sort()
	want_meta.sort()
	assert_eq(meta, want_meta, "every META row, once")
	var want_prov: Array[String] = []
	for row: Array in Profile.PROVISIONS:
		want_prov.append(row[Profile.PV_KEY])
	prov.sort()
	want_prov.sort()
	assert_eq(prov, want_prov, "every provision, once")
	assert_eq(Shop.SHELF_NAMES.size(), 4)
	assert_eq(Shop.shelf_things(0).size(), 6, "the STAT shelf")
	assert_eq(Shop.shelf_things(1).size(), 5, "the RUN shelf")
	assert_eq(Shop.shelf_things(2).size(), 3, "the DECK shelf")
	assert_eq(Shop.shelf_things(3).size(), 4, "A CLEAN SLATE and the three provisions")
	assert_eq(Profile.UNBUILT, [] as Array[String], "A CLEAN SLATE is on sale")


func test_every_thing_has_a_picture_a_name_and_words() -> void:
	for th: Dictionary in Shop.things():
		assert_true(ShopArt.has_picture(th.kind, th.key), "a picture for " + th.key)
		assert_true(Shop.thing_name(th).length() > 0)
		assert_true(Shop.thing_words(th).length() > 0, "words for " + th.key)


func test_the_pictures_are_rectangular() -> void:
	for key: String in ShopArt.MAPS:
		var rows: Array = ShopArt.MAPS[key]
		assert_eq(rows.size(), ShopArt.SIZE, key + " is as tall as it is wide")
		for r: String in rows:
			assert_eq(r.length(), ShopArt.SIZE, key + " row width")


# ----------------------------------------------------------------- the cursor --

func test_the_cursor_moves_between_shelves_and_things() -> void:
	var s := _shop(_profile())
	assert_eq(s.sel, 0)
	s.move(1, 0)
	assert_eq(Shop.things()[s.sel].key, "might")
	s.move(-1, 0)
	s.move(-1, 0)
	assert_eq(Shop.things()[s.sel].key, "luck", "wraps along a shelf")
	s.move(0, 1)
	assert_eq(Shop.things()[s.sel].shelf, 1)
	assert_eq(Shop.things()[s.sel].key, "favour", "the last of six lands on the last of five")
	s.move(0, 1)
	s.move(0, 1)
	assert_eq(Shop.things()[s.sel].shelf, 3, "down to the counter")
	s.move(0, 1)
	assert_eq(Shop.things()[s.sel].shelf, 0, "wraps down")


# ----------------------------------------------------------------------- a buy --

func test_a_buy_pays_and_levels() -> void:
	var p := _profile(200)
	var s := _shop(p)
	var i := _index_of("vigor")
	assert_eq(s.price(i), 150)
	assert_eq(s.why(i), "")
	assert_true(s.buy(i))
	assert_eq(p.crystals, 50)
	assert_eq(p.level("vigor"), 1)
	assert_eq(s.price(i), 350)
	assert_false(s.buy(i), "too dear")
	assert_eq(s.refusal(i), "NOT ENOUGH CRYSTALS")
	assert_eq(p.crystals, 50, "nothing paid for a refusal")


func test_max_and_a_gate_are_said_in_words() -> void:
	var p := _profile(100000)
	var s := _shop(p)
	var sat := _index_of("satchel")
	assert_true(s.buy(sat))
	assert_eq(s.why(sat), "WIN SEAL III", "level 2 waits for a Seal")
	assert_eq(s.refusal(sat), "WIN SEAL III")
	assert_false(s.buy(sat))
	p.seal_best = Seals.MAX
	assert_true(s.buy(sat))
	assert_eq(s.why(sat), Profile.WHY_MAX)
	assert_eq(s.refusal(sat), "MAXED")
	assert_eq(s.level(sat), s.max_level(sat))


func test_a_deck_is_bought_once() -> void:
	var p := _profile(300)
	var s := _shop(p)
	var d := _index_of("deck_hex")
	assert_true(s.buy(d))
	assert_eq(p.crystals, 100, "THE WITCH'S DECK costs 200")
	assert_true(p.opened().has("w_hex"))
	assert_eq(s.why(d), Profile.WHY_MAX)


func test_the_next_level_words() -> void:
	assert_eq(Shop.level_words("might", 2), "+70% DAMAGE", "RUNED STAFF 2: +35% a level")
	assert_eq(Shop.level_words("vigor", 1), "+1 HEART")
	assert_eq(Shop.level_words("vigor", 2), "+2 HEARTS")
	assert_eq(Shop.level_words("start_level", 1), "THE PARTY STARTS AT LEVEL 2")
	assert_eq(Shop.level_words("satchel", 2), "3 POCKETS")
	assert_eq(Shop.level_words("might", 0), "NOTHING YET")


# ----------------------------------------------------------------- the counter --

func test_a_provision_lands_in_a_pocket_and_a_full_satchel_refuses() -> void:
	var p := _profile(500)
	var s := _shop(p)
	var el := _index_of("elixir", Shop.K_PROV)
	var nf := _index_of("novas", Shop.K_PROV)
	assert_eq(s.price(el), 40)
	assert_eq(s.why(el), "")
	assert_true(s.buy(el))
	assert_eq(p.crystals, 460)
	assert_true(p.heroes[0].has_provision("elixir"))
	assert_true(s.packed(el), "shows as packed")
	assert_eq(s.why(el), Profile.WHY_PACKED)
	assert_eq(s.refusal(el), "ALREADY PACKED")
	assert_eq(s.why(nf), Profile.WHY_NO_POCKET, "her one pocket is full")
	assert_eq(s.refusal(nf), "NO POCKET FREE")
	assert_false(s.buy(nf))
	assert_eq(p.crystals, 460)
	assert_false(p.heroes[0].has_provision("novas"), "the META row of the same key is another thing")
	assert_eq(p.level("novas"), 0)


func test_a_clean_slate_refunds_and_pays() -> void:
	var p := _profile(120)
	var s := _shop(p)
	var cs := _index_of("respec")
	var h: Hero = p.heroes[0]
	assert_eq(s.why(cs), Profile.WHY_NO_POINTS, "nothing spent yet")
	assert_eq(s.refusal(cs), "NO POINTS SPENT")
	assert_false(s.buy(cs))
	h.level = 4
	assert_true(h.spend_point(Loot.ST_MIGHT))
	assert_true(h.spend_point(Loot.ST_MIGHT))
	assert_eq(h.points_left(), 1)
	assert_eq(s.why(cs), "")
	assert_true(s.buy(cs))
	assert_eq(p.crystals, 70, "50 crystals")
	assert_eq(h.points_spent(), 0)
	assert_eq(h.points_left(), 3, "her points are back to spend")
	assert_eq(p.level("respec"), 0, "bought each time")
	h.spend_point(Loot.ST_FOCUS)
	assert_true(s.buy(cs), "again")
	assert_eq(p.crystals, 20)
	h.spend_point(Loot.ST_FOCUS)
	assert_false(s.buy(cs), "too dear")


# ----------------------------------------------------------------------- fit --

func test_the_longest_name_fits_its_place() -> void:
	var longest := 0
	for th: Dictionary in Shop.things():
		var n := Shop.thing_name(th)
		longest = maxi(longest, n.length())
		assert_true(PixelFont.text_width(n, 1) <= Shop.NAME_WIDTH, n + " is wider than its box")
	assert_eq(longest, 19, "THE READER'S FAVOUR is the longest name")
	var widest := 0
	var shop := _shop(_profile(0))
	var sealed := _shop(_profile())
	for i: int in range(Shop.things().size()):
		var th: Dictionary = Shop.things()[i]
		for sh: Shop in [shop, sealed]:
			var w := sh.cell_tag_words(th)
			widest = maxi(widest, PixelFont.text_width(w, 1) + (9 if sh.why(i).begins_with(Profile.WHY_WIN) else 0))
	assert_true(widest <= Shop.CELL_W - 2.0, "the tag under a thing (and a padlock) fits its cell: %d" % widest)
	for th: Dictionary in Shop.things():
		for w: String in Shop.wrap_text(Shop.thing_words(th), Shop.TEXT_WIDTH):
			assert_true(PixelFont.text_width(w, 1) <= Shop.TEXT_WIDTH, "wrapped line fits: " + w)


func test_every_thing_fits_the_screen() -> void:
	var s := _shop(_profile())
	for i: int in range(Shop.things().size()):
		var r := s.cell_rect(i)
		assert_true(Rect2(0, 0, 480, 270).encloses(r), "cell %d is on screen" % i)
		for j: int in range(i):
			assert_false(r.intersects(s.cell_rect(j)), "cells %d and %d overlap" % [i, j])
	assert_true(Rect2(0, 0, 480, 270).encloses(Shop.PANEL))


# ------------------------------------------------------------------ the satchel --

func test_the_satchel_lists_sockets_pockets_and_keepsake() -> void:
	var p := _profile()
	p.unlocks["satchel"] = 1
	p.add_card(0)
	p.socket_card(0)
	assert_true(p.give_pocket(0, {"kind": Hero.POCKET_ARMOR, "key": "ward", "tier": Loot.RARE}))
	p.keepsakes = ["might", "greed"]
	assert_true(p.wear_keepsake(0, "greed"))
	var sa := Satchel.new()
	sa.open(p)
	var rows := sa.rows()
	var kinds: Array[String] = []
	for r: Dictionary in rows:
		kinds.append(r.kind)
	assert_eq(kinds.count(Satchel.R_SOCKET), Cards.SOCKETS, "her three sockets")
	assert_eq(kinds.count(Satchel.R_POCKET), 2, "a pocket for each THE SATCHEL gives her")
	assert_eq(kinds.count(Satchel.R_KEEP), 2, "the two keepsakes the profile holds")
	var words := sa.describe(rows[Cards.SOCKETS])
	assert_true(words.contains(Loot.armor_words(Loot.index_of("ward"), Loot.RARE)), "the kept piece says what it gives: " + words)


func test_one_press_takes_a_card_out_and_wears_a_keepsake() -> void:
	var p := _profile()
	p.add_card(0)
	p.socket_card(0)
	var s := Cards.socket(0)
	p.keepsakes = ["might"]
	var sa := Satchel.new()
	sa.open(p)
	assert_true(sa.press(s), "a socketed card comes out")
	assert_eq(p.socket_indices()[s], -1)
	assert_false(sa.press(s), "an empty socket has nothing to take out")
	var kr := Cards.SOCKETS + p.pocket_count()
	assert_eq(sa.rows()[kr].kind, Satchel.R_KEEP)
	assert_true(sa.press(kr), "wears it")
	assert_eq(p.heroes[0].keepsake, "might")
	assert_true(sa.press(kr), "a second press takes it off")
	assert_eq(p.heroes[0].keepsake, "")


func test_a_keepsake_another_hero_wears_is_refused_in_words() -> void:
	var p := _profile()
	p.heroes.append(Hero.make(Races.ELF, Classes.MAGE, 0, "OTHER"))
	p.keepsakes = ["might"]
	assert_true(p.wear_keepsake(1, "might"))
	var sa := Satchel.new()
	sa.open(p)
	var kr := Cards.SOCKETS + p.pocket_count()
	assert_false(sa.press(kr))
	assert_eq(sa.message, "WORN BY OTHER")


func test_every_pocket_tier_word_fits_its_box() -> void:
	for w: String in Loot.RARITY_NAMES:
		assert_true(PixelFont.text_width(w, 1) <= Satchel.TEXT_W, w + " runs past its pocket box")
