extends TestCase
## The Readings' moments (game/arena/reading_fx.gd, job R4): the first time each act of the run's Reading comes, a
## plate in the banners' style over the place it acts (a band across the screen when it acts on the whole table) with
## the card's suit mark, its name and the act's words at twice the size; after that the small words with the suit's
## mark beside them. A moment waits for a banner and a boss's name box to clear, never covers a wizard's body, and the
## plates of wizards standing together are set apart by seat.


## A bare arena (test_reading_fx's) with a HUD node, the looks attached and seats `slots` standing under the Reading
## `key`, R3's reveal of it long over.
func _arena(slots: Array, key: String) -> Arena:
	_hush()
	var a := Arena.new()
	a.fx = Fx.new()
	a.fx.calm = true
	a.hud = Node2D.new()
	a.time = 10.0
	a.set_meta("reading_t0", 0.0)
	for s: int in slots:
		a.vp[s] = {"slot": s, "pos": Vector2(100 + 100 * s, 150), "alive": true, "cls": 0, "ai": false, "choices": [],
			"choice_lv": [1, 1, 1], "redraws": 2, "banishes": 2, "offer": 5, "draws": 0, "moving": false, "ghosts": [],
			"hp": 5, "max_hp": 5, "bombs": 3, "gold": 0, "lives": 1, "down": false}
	var w := PackedFloat32Array()
	w.resize(World.W_FLOATS)
	w[World.W_READING] = Readings.index_of(key)
	a.vw = w
	ArenaReadingFx.attach_reading_fx(a)
	return a


func _free_arena(a: Arena) -> void:
	for prop: Dictionary in a.get_property_list():
		var v: Variant = a.get(prop["name"])
		if is_instance_valid(v) and v is Node and v != a and (v as Node).get_parent() == null:
			(v as Node).free()
	a.free()
	ArenaFateView._arrive = {}
	if not _sounds.is_empty():
		Sfx._streams = _sounds
		_sounds = {}


var _sounds := {}


func _hush() -> void:
	if _sounds.is_empty():
		_sounds = Sfx._streams
		Sfx._streams = {}


## Steps the arena's clock, its banner and the looks `secs` seconds in frames of 1/60 s, as a run does.
func _live(a: Arena, n: ArenaReadingFx, secs: float) -> void:
	var left := secs
	while left > 0.0:
		var dt := minf(left, 1.0 / 60.0)
		a.time += dt
		if a.banner.t > 0.0:
			a.banner.t -= dt
		elif not a._banner_queue.is_empty():
			a.banner = a._banner_queue.pop_front()
		n.step_looks(dt)
		ArenaReadingMarks.tick(a)
		left -= dt


## The moments on the screen now (placed, not the small words).
func _moments(n: ArenaReadingFx) -> Array[ArenaReadingFx.RfTag]:
	var out: Array[ArenaReadingFx.RfTag] = []
	for t: ArenaReadingFx.RfTag in n._tags:
		if t.moment and t.placed and t.age >= t.delay:
			out.append(t)
	return out


## The small words with a suit's mark now (not the moments).
func _marked(n: ArenaReadingFx) -> Array[ArenaReadingFx.RfTag]:
	var out: Array[ArenaReadingFx.RfTag] = []
	for t: ArenaReadingFx.RfTag in n._tags:
		if not t.moment and t.key != "" and t.placed and t.age >= t.delay:
			out.append(t)
	return out


## Every standing wizard's body on the screen.
func _bodies(a: Arena) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for q: Dictionary in a.vp.values():
		if q.get("alive", false):
			out.append(ArenaReadingFx.body_rect((q.pos as Vector2) - a.cam))
	return out


func _give(a: Arena, giver: int, hit: int) -> void:
	var to: Vector2 = a.vp[hit].pos
	ArenaReadingFx.reading_event(a, a.vp[giver].pos, Readings.SHOW_BOND, Vector4(to.x, to.y - 6.0, giver, hit))


## TWO OF CUPS: the first heart that moves is a moment over the one who gave it (the card's mark, its name, SHARED at
## twice the size, held); the next is the small SHARED! with the Cups' mark beside it.
func test_the_first_act_is_a_moment_and_the_next_small_words_with_the_mark() -> void:
	var a := _arena([0, 1], "r_cups_2")
	var n := ArenaReadingFx.reading_fx_of(a)
	_live(a, n, ArenaReadingFx.START_LATEST + 3.0) # the start's hearts passed round are over
	n._tags.clear()
	_give(a, 1, 0)
	_live(a, n, ArenaReadingFx.MOMENT_IN)
	var big := _moments(n)
	assert_eq(big.size(), 1, "the first heart shared is a moment")
	assert_eq(big[0].key, "r_cups_2", "of the card")
	assert_eq(big[0].slot, 1, "over the one who gave it")
	assert_eq(big[0].words, "SHARED")
	assert_eq(big[0].scale, 2, "at twice the size")
	_live(a, n, ArenaReadingFx.MOMENT_HOLD - 0.1)
	assert_eq(_moments(n).size(), 1, "held")
	_live(a, n, ArenaReadingFx.MOMENT_OUT + 0.2)
	assert_eq(_moments(n).size(), 0, "then gone")
	_give(a, 1, 0)
	_live(a, n, 0.05)
	assert_eq(_moments(n).size(), 0, "the next is no moment")
	var small := _marked(n)
	assert_eq(small.size(), 1, "but the small words")
	assert_eq(small[0].words, "SHARED!")
	assert_eq(small[0].key, "r_cups_2", "with the Cups' mark beside them")
	assert_eq(small[0].scale, 1)
	assert_true(n.tag_size(small[0]).x >= PixelFont.text_width("SHARED!") + 2 + ArenaReadingFx.SMALL_PIP_W, "room for the mark")
	_free_arena(a)


## A moment never lands under a banner or a boss's name box: it waits for the banner, the ones queued behind it and the
## boss's picture to clear, then plays its whole hold.
func test_a_moment_waits_for_the_banners_and_the_boss_name_box() -> void:
	var a := _arena([0, 1], "r_swords_1")
	var n := ArenaReadingFx.reading_fx_of(a)
	_live(a, n, ArenaReadingFx.START_LATEST)
	ArenaFateView._banner(a, "THE LICH LORD", "MORVANE RISES", Color.WHITE, 2.6)
	ArenaFateView._banner(a, "RESPITE", "", Color.WHITE, 3.0, true)
	var at: Vector2 = a.vp[0].pos
	ArenaReadingMarks.on_event(a, [World.EV_READING, at.x, at.y, Readings.SHOW_ROW + Readings.index_of("r_swords_1"),
		Vector3i(0, 2, World.READ_ACTS)])
	_live(a, n, 1.0)
	assert_eq(_moments(n).size(), 0, "nothing under the boss's banner")
	_live(a, n, 2.0)
	assert_true(a.banner.t > 0.0 and String(a.banner.text) == "RESPITE", "the banner queued behind it")
	assert_eq(_moments(n).size(), 0, "nor under the one behind it")
	ArenaFateView._arrival(a, "cards/monsters", "lich", "THE LICH LORD", Color.WHITE)
	ArenaFateView._arrive.t0 = a.time + a.banner.t - 1.0 # the boss's picture outlasts the banner by a second and a half
	_live(a, n, a.banner.t + 0.05)
	assert_true(ArenaFateView._arrival_rect(a).has_area(), "the boss's picture is still in")
	assert_eq(_moments(n).size(), 0, "nor over the boss's picture")
	_live(a, n, ArenaFateView.ARRIVE_SECS)
	assert_false(ArenaFateView._arrival_rect(a).has_area())
	var big := _moments(n)
	assert_eq(big.size(), 1, "then it plays")
	assert_eq(big[0].key, "r_swords_1")
	assert_true(big[0].words.contains("NOVAS"), big[0].words)
	var born := big[0].age
	_live(a, n, ArenaReadingFx.MOMENT_IN + ArenaReadingFx.MOMENT_HOLD - born - 0.1)
	assert_eq(_moments(n).size(), 1, "its whole hold")
	_free_arena(a)


## A banner that comes while a moment is up never lies over it: the moment in its band goes at once.
func test_a_banner_that_comes_ends_a_moment_in_its_band() -> void:
	var a := _arena([0, 1], "r_wands_8")
	var n := ArenaReadingFx.reading_fx_of(a)
	for s: int in [0, 1]:
		a.vp[s].pos = Vector2(120 + 200 * s, 60 + 160 * s) # one at the top, one at the foot: the band takes the middle
	_live(a, n, ArenaReadingFx.START_AT + ArenaReadingFx.MOMENT_IN)
	var big := _moments(n)
	assert_eq(big.size(), 1, "EIGHT OF WANDS's moment, a band for the whole table")
	assert_eq(big[0].slot, ArenaReadingFx.TABLE)
	var band := n.screen_rect(big[0])
	assert_true(band.intersects(Rect2(0, 88, 480, 44)), "in the middle, where a banner goes: %s" % [band])
	ArenaFateView._banner(a, "MINUTE 2", "", Color.WHITE, 1.8)
	_live(a, n, 0.15)
	assert_eq(_moments(n).size(), 0, "the banner's band is the banner's")
	_free_arena(a)


## A moment never covers a wizard: not over her own body nor over another's, a plate over one wizard or a band for the
## whole table, wherever they stand (bunched, one over another, at the top of the screen, at its foot).
func test_a_moment_never_covers_a_wizard() -> void:
	var stands: Array = [
		[Vector2(240, 150), Vector2(246, 152)],
		[Vector2(240, 150), Vector2(240, 118)],
		[Vector2(240, 60), Vector2(300, 62), Vector2(180, 64)],
		[Vector2(60, 240), Vector2(420, 236), Vector2(240, 150), Vector2(250, 100)],
		[Vector2(20, 140), Vector2(460, 140)],
	]
	for st: Array in stands:
		for key: String in ["r_cups_2", "r_swords_1"]:
			var slots: Array = []
			for i: int in range(st.size()):
				slots.append(i)
			var a := _arena(slots, key)
			for i: int in range(st.size()):
				a.vp[i].pos = st[i]
			var n := ArenaReadingFx.reading_fx_of(a)
			_live(a, n, ArenaReadingFx.START_LATEST + 4.0)
			if key == "r_cups_2":
				n._tags.clear()
				_give(a, 1, 0)
			else:
				ArenaReadingMarks.on_event(a, [World.EV_READING, 0.0, 0.0, Readings.SHOW_ROW + Readings.index_of(key),
					Vector3i(0, 2, World.READ_ACTS)])
			_live(a, n, ArenaReadingFx.MOMENT_IN + 0.1)
			var big := _moments(n)
			assert_eq(big.size(), 1, "%s %s: one moment" % [key, st])
			for t: ArenaReadingFx.RfTag in big:
				var r := n.screen_rect(t)
				for body: Rect2 in _bodies(a):
					assert_false(r.intersects(body), "%s %s: %s over a body %s" % [key, st, r, body])
				assert_true(r.position.y >= G.HUD_H and r.end.y <= G.SCREEN.y - ArenaReadingFx.BOTTOM_BAR, "%s on the screen: %s" % [key, r])
				assert_true(r.position.x >= 0.0 and r.end.x <= G.SCREEN.x, "%s on the screen: %s" % [key, r])
			_free_arena(a)


## ACE OF WANDS: each wizard's second spell rises from her as a moment with its picture at twice the size and its
## name; two wizards standing on one spot have theirs set apart by seat (the first seat's to the left), never stacked
## into one block; a wizard standing alone has hers over her head.
func test_wizards_standing_together_have_their_moments_apart_by_seat() -> void:
	for apart: float in [0.0, 12.0, -12.0]:
		var a := _arena([0, 1], "r_wands_1")
		a.vp[0].pos = Vector2(240, 160)
		a.vp[1].pos = Vector2(240 + apart, 162)
		var n := ArenaReadingFx.reading_fx_of(a)
		ArenaReadingFx.reading_event(a, Vector2.ZERO, Readings.SHOW_SPELL, Vector2i(0, Upgrades.weapon_entry(World.SP_FROST)))
		ArenaReadingFx.reading_event(a, Vector2.ZERO, Readings.SHOW_SPELL, Vector2i(1, Upgrades.weapon_entry(World.SP_BONE)))
		_live(a, n, ArenaReadingFx.START_AT + ArenaReadingFx.STAGGER + ArenaReadingFx.MOMENT_IN)
		var by := {}
		for t: ArenaReadingFx.RfTag in _moments(n):
			by[t.slot] = t
		assert_eq(by.size(), 2, "a moment each (%s)" % apart)
		var t0: ArenaReadingFx.RfTag = by[0]
		var t1: ArenaReadingFx.RfTag = by[1]
		assert_true(t0.icon != null and t1.icon != null, "each with her spell's picture")
		assert_eq(t0.icon.get_width(), ArenaReadingFx.SPELL_ICON * 2, "at twice the size")
		assert_true(t0.words.contains("FROST") and t1.words.contains("BONE"), "%s / %s" % [t0.words, t1.words])
		var r0 := n.screen_rect(t0)
		var r1 := n.screen_rect(t1)
		assert_false(r0.grow(1.0).intersects(r1), "never stacked (%s): %s %s" % [apart, r0, r1])
		var left0 := apart >= 0.0 # on one spot, the first seat's goes left
		assert_eq(r0.get_center().x < r1.get_center().x, left0, "each to her own side (%s)" % apart)
		for body: Rect2 in _bodies(a):
			assert_false(r0.intersects(body) or r1.intersects(body), "off both bodies (%s)" % apart)
		_free_arena(a)
	var b := _arena([0, 1], "r_wands_1")
	b.vp[1].pos = Vector2(420, 150)
	var m := ArenaReadingFx.reading_fx_of(b)
	ArenaReadingFx.reading_event(b, Vector2.ZERO, Readings.SHOW_SPELL, Vector2i(0, Upgrades.weapon_entry(World.SP_FROST)))
	_live(b, m, ArenaReadingFx.START_AT + ArenaReadingFx.MOMENT_IN)
	var alone: ArenaReadingFx.RfTag = _moments(m)[0]
	assert_near(m.screen_rect(alone).get_center().x, (b.vp[0].pos as Vector2).x, 1.0, "alone: over her head")
	_free_arena(b)


## The Swords' and Pentacles' start (World.EV_READING, READ_START, one for each wizard): once the reveal is over, one
## band for the whole table says it (ACE OF SWORDS's +2 NOVAS EACH), not a word over every wizard, and her two new
## novas fly big from her to her panel.
func test_a_start_for_the_whole_table_is_one_band() -> void:
	var a := _arena([0, 1], "r_swords_1")
	var n := ArenaReadingFx.reading_fx_of(a)
	var row := Readings.SHOW_ROW + Readings.index_of("r_swords_1")
	for s: int in [0, 1]:
		var at: Vector2 = a.vp[s].pos
		ArenaReadingMarks.on_event(a, [World.EV_READING, at.x, at.y, row, Vector3i(s, 2, World.READ_START)])
	_live(a, n, ArenaReadingMarks.AFTER_REVEAL + ArenaReadingFx.MOMENT_IN)
	var big := _moments(n)
	assert_eq(big.size(), 1, "one moment")
	assert_eq(big[0].slot, ArenaReadingFx.TABLE, "a band for the table")
	assert_eq(big[0].words, "+2 NOVAS EACH")
	assert_eq(n.screen_rect(big[0]).size.x, G.SCREEN.x, "across the screen")
	var flies: Array = ArenaReadingMarks._state(a).flies
	assert_eq(flies.size(), 4, "two novas for each wizard")
	assert_true(bool((flies[0] as Dictionary).get("big", false)), "big")
	_free_arena(a)


## Words the Readings put over the table (FIVE OF CUPS's heal after the first) keep off the boss's name box and the
## banner's band.
func test_the_table_words_keep_off_the_boss_name_box() -> void:
	var a := _arena([0, 1], "r_cups_5")
	var n := ArenaReadingFx.reading_fx_of(a)
	a.vp[0].pos = Vector2(400, 200)
	a.vp[1].pos = Vector2(430, 205)
	_live(a, n, ArenaReadingFx.START_LATEST + 4.0)
	for i: int in range(2): # the first heal is the moment, the second the words over the table
		n._tags.clear()
		ArenaReadingFx.reading_event(a, a.vp[0].pos, Readings.SHOW_HEALED, Vector2i(0, 1))
		ArenaReadingFx.reading_event(a, Vector2(380, 150), Readings.SHOW_HEAL, 1)
		_live(a, n, 0.1)
		ArenaFateView._arrival(a, "cards/monsters", "lich", "THE LICH LORD", Color.WHITE)
		_live(a, n, ArenaFateView.ARRIVE_SLIDE)
		var boss := ArenaFateView._arrival_rect(a)
		for t: ArenaReadingFx.RfTag in n._tags:
			if t.placed and t.age >= t.delay and boss.has_area():
				assert_false(n.screen_rect(t).intersects(boss), "heal %d: %s off the boss's picture %s" % [i, t.words, boss])
		ArenaFateView._arrive = {}
		_live(a, n, ArenaReadingFx.MOMENT_IN + ArenaReadingFx.MOMENT_HOLD + ArenaReadingFx.MOMENT_OUT)
	_free_arena(a)


## SEVEN OF SWORDS: the tome picked up (gone from the floor with life left, a wizard beside it) is a moment saying what it
## gave, at twice the size; one that rotted away (no life left) says nothing; the next read is the small words.
func test_the_party_tome_read_is_a_moment_and_one_that_rots_is_not() -> void:
	var a := _arena([0, 1], "r_swords_7")
	var n := ArenaReadingFx.reading_fx_of(a)
	_live(a, n, ArenaReadingFx.START_LATEST)
	n._tags.clear()
	var at := Vector2(300, 200)
	a.vp[1].pos = at + Vector2(6, 0)
	a.vk = [[World.PK_TOME_PARTY, at, 0.2]]
	_live(a, n, 0.05)
	a.vk = []
	_live(a, n, ArenaReadingFx.MOMENT_IN)
	assert_eq(_moments(n).size(), 0, "it rotted away: nothing read")
	a.vk = [[World.PK_TOME_PARTY, at, 9.0]]
	_live(a, n, 0.05)
	a.vk = []
	_live(a, n, ArenaReadingFx.MOMENT_IN)
	var big := _moments(n)
	assert_eq(big.size(), 1, "the tome read")
	assert_eq(big[0].words, "+1 SPELL LEVEL FOR ALL")
	assert_eq(big[0].slot, 1, "by the wizard beside it")
	assert_eq(big[0].scale, 2)
	_live(a, n, ArenaReadingFx.MOMENT_HOLD + ArenaReadingFx.MOMENT_OUT + 0.3)
	a.vk = [[World.PK_TOME_PARTY, at, 9.0]]
	_live(a, n, 0.05)
	a.vk = []
	_live(a, n, 0.05)
	assert_eq(_moments(n).size(), 0, "the next is no moment")
	assert_eq(_marked(n).size(), 1, "but the small words with the mark")
	_free_arena(a)


## FOUR OF PENTACLES says NO SHRINES at the start as one band for the table; ACE OF PENTACLES's +150 GOLD likewise.
func test_the_pentacles_start_is_one_band_for_the_table() -> void:
	for key: String in ["r_pent_1", "r_pent_4"]:
		var a := _arena([0, 1], key)
		var n := ArenaReadingFx.reading_fx_of(a)
		var row := Readings.SHOW_ROW + Readings.index_of(key)
		for s: int in [0, 1]:
			var at: Vector2 = a.vp[s].pos
			ArenaReadingMarks.on_event(a, [World.EV_READING, at.x, at.y, row, Vector3i(s, 150, World.READ_START)])
		_live(a, n, ArenaReadingMarks.AFTER_REVEAL + ArenaReadingFx.MOMENT_IN)
		var big := _moments(n)
		assert_eq(big.size(), 1, "%s: one band" % key)
		assert_eq(big[0].slot, ArenaReadingFx.TABLE)
		assert_true(big[0].words == ("+150 GOLD" if key == "r_pent_1" else "NO SHRINES"), big[0].words)
		_free_arena(a)
