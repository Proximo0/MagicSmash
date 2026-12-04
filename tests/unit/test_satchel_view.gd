extends TestCase
## The satchel on screen (game/arena/draw_satchel.gd, ArenaHud.satchel_marks; docs/content_list.md § 46): what each
## EV_SATCHEL puts up (a box over her, the HUD's waiting flask, the lit pips and hearts, the ELIXIR's burst), the boxes'
## turns, and the keepsake's glint reading the view's `keep`.


func _arena(slots: Array) -> Arena:
	var a := Arena.new()
	a.fx = Fx.new()
	a.fx.calm = true
	a.time = 5.0
	for s: int in slots:
		a.vp[s] = {"slot": s, "pos": Vector2(140 + 100 * s, 150), "alive": true, "cls": 0, "ai": false, "invuln": 0.0,
			"keep": -1}
	return a


func _free(a: Arena) -> void:
	a.fx.free()
	a.root.free()
	a.free()
	_hush()


## The events played their sounds on the Sfx pool: stop them and the fades that would start more (a playback alive at
## exit is a leak warning).
static func _hush() -> void:
	for i: int in range(Sfx._fades.size()):
		if Sfx._fades[i] != null:
			(Sfx._fades[i] as Tween).kill()
			Sfx._fades[i] = null
	for pl: AudioStreamPlayer in Sfx._players:
		pl.stop()


func _ev(slot: int, what: int, detail: int) -> Array:
	return [World.EV_SATCHEL, 140.0 + 100 * slot, 150.0, slot, what + WorldSatchel.SHOW_STEP * detail]


## Each show the World sends puts up its own box, worded from the event and the wizard's row alone (a LAN guest has
## nothing else): the BOOK names her weapon as her class calls it; each box starts with her seat's tag; the piece she
## kept stays on her HUD (kept_piece).
func test_each_show_puts_up_its_box() -> void:
	var a := _arena([0, 1])
	a.vp[1].cls = Classes.ARCHER
	var ward := Loot.index_of("ward")
	var bow := Upgrades.weapon_entry(Classes.weapon(Classes.ARCHER, 0))
	ArenaEvents._handle_events(a, [_ev(0, WorldSatchel.SHOW_KEEPSAKE, ward * WorldSatchel.PIECE_STEP + Loot.KEEPSAKE_TIER),
		_ev(0, WorldSatchel.SHOW_KEEP, Loot.index_of("focus") * WorldSatchel.PIECE_STEP + Loot.LEGENDARY),
		_ev(0, WorldSatchel.SHOW_ELIXIR_PACKED, 0), _ev(0, WorldSatchel.SHOW_FLASK, 2),
		_ev(1, WorldSatchel.SHOW_BOOK, bow * WorldSatchel.PIECE_STEP + 2)])
	var boxes: Array = a.get_meta(ArenaDrawSatchel.META_BOXES)
	var words: Array = []
	for b: Dictionary in boxes:
		words.append([b.top, b.name])
	assert_eq(words, [["KEEPSAKE", "AEGIS CLOAK"], ["KEPT LEGENDARY", "CIRCLET OF THOTH"], ["ELIXIR", "SAVES HER ONCE"],
		["NOVA FLASK", "+2 NOVAS"], ["SIBYLLINE BOOK", Classes.card_name(Classes.ARCHER, bow) + " AT LEVEL 2"]])
	assert_eq(ArenaDrawSatchel.box_top(boxes[0]), "P1  KEEPSAKE", "her seat's tag first")
	assert_eq(ArenaDrawSatchel.box_top(boxes[4]), "P2  SIBYLLINE BOOK")
	assert_true(ArenaDrawSatchel.elixir_waits(a, 0), "the HUD's flask waits")
	assert_false(ArenaDrawSatchel.elixir_waits(a, 1))
	assert_eq(ArenaDrawSatchel.kept_piece(a, 0), [Loot.index_of("focus"), Loot.LEGENDARY], "her HUD's shield")
	assert_eq(ArenaDrawSatchel.kept_piece(a, 1), [])
	_free(a)


## Each box lights its own mark on her HUD as it comes up: the keepsake's gem, the kept piece's shield, the ELIXIR's
## flask, the BOOK's weapon slot (the NOVA FLASK its new pips: test_boxes_take_turns).
func test_each_box_lights_its_mark() -> void:
	var a := _arena([0])
	ArenaEvents._handle_events(a, [_ev(0, WorldSatchel.SHOW_KEEPSAKE, Loot.index_of("ward") * WorldSatchel.PIECE_STEP + 2),
		_ev(0, WorldSatchel.SHOW_KEEP, Loot.index_of("might") * WorldSatchel.PIECE_STEP + Loot.RARE),
		_ev(0, WorldSatchel.SHOW_ELIXIR_PACKED, 0), _ev(0, WorldSatchel.SHOW_BOOK, 2)])
	for what: String in ["gem", "kept", "flask", "weapon"]:
		ArenaDrawSatchel.step_boxes(a)
		assert_near(ArenaDrawSatchel.lit(a, 0, what), 1.0, 0.001, what + " lights as its box comes")
		a.time += ArenaDrawSatchel.BOX_T + ArenaDrawSatchel.BOX_GAP
	_free(a)


## The boxes wait for the act banner, then come one at a time for each seat (BOX_T up, BOX_GAP between) while another
## seat's come beside them; the NOVA FLASK's box lights the new pips.
func test_boxes_take_turns() -> void:
	var a := _arena([0, 1])
	a.banner.t = 1.0
	ArenaEvents._handle_events(a, [_ev(0, WorldSatchel.SHOW_FLASK, 2), _ev(0, WorldSatchel.SHOW_BOOK, 2),
		_ev(1, WorldSatchel.SHOW_ELIXIR_PACKED, 0)])
	assert_eq(ArenaDrawSatchel.step_boxes(a).size(), 0, "the act banner holds them")
	a.banner.t = 0.0
	var up := ArenaDrawSatchel.step_boxes(a)
	assert_eq(up.size(), 2, "seat 0's first and seat 1's")
	assert_eq(String(up[0].top), "NOVA FLASK")
	assert_eq(String(up[1].top), "ELIXIR")
	assert_near(ArenaDrawSatchel.lit(a, 0, "novas"), 1.0, 0.001, "the new pips light")
	assert_eq(ArenaDrawSatchel.lit_count(a, 0, "novas"), 2)
	a.time += ArenaDrawSatchel.BOX_T + ArenaDrawSatchel.BOX_GAP * 0.5
	assert_eq(ArenaDrawSatchel.step_boxes(a).size(), 0, "the gap between two boxes")
	assert_eq(ArenaDrawSatchel.lit(a, 0, "novas"), 0.0, "the pips' light is out")
	a.time += ArenaDrawSatchel.BOX_GAP
	up = ArenaDrawSatchel.step_boxes(a)
	assert_eq(up.size(), 1)
	assert_eq(String(up[0].top), "SIBYLLINE BOOK")
	a.time += ArenaDrawSatchel.BOX_T + ArenaDrawSatchel.BOX_GAP
	assert_eq(ArenaDrawSatchel.step_boxes(a).size(), 0)
	assert_eq((a.get_meta(ArenaDrawSatchel.META_BOXES) as Array).size(), 0, "all done")
	_free(a)


## The ELIXIR: the flask leaves the HUD, her hearts light, she stands (held solid, her rings and motes: _draw_stand),
## the flask breaks over her, ELIXIR! and her FULL HEARTS go up over her, the hearts it gave back open on her.
func test_the_elixir_drunk() -> void:
	var a := _arena([0])
	ArenaEvents._handle_events(a, [_ev(0, WorldSatchel.SHOW_ELIXIR_PACKED, 0)])
	var parts := a.fx.parts.size()
	ArenaEvents._handle_events(a, [_ev(0, WorldSatchel.SHOW_ELIXIR, 3)])
	assert_false(ArenaDrawSatchel.elixir_waits(a, 0))
	assert_near(ArenaDrawSatchel.lit(a, 0, "hearts"), 1.0, 0.001)
	assert_near(ArenaDrawSatchel.since_stand(a, 0), 0.0, 0.001, "she stands now")
	assert_true(ArenaDrawSatchel.since_stand(a, 1) > ArenaDrawSatchel.STAND_SOLID, "nobody else")
	assert_true(a.fx.parts.size() >= parts + 9, "the flask's glass")
	var shouts: Array = a.get_meta(ArenaDrawSatchel.META_SHOUTS)
	assert_eq(shouts.size(), 1, "ELIXIR! at twice the size, her FULL HEARTS over it")
	assert_eq(int(shouts[0].back), 3, "with the three hearts it gave back")
	assert_eq(int((a.get_meta(ArenaDrawSatchel.META_BACK) as Dictionary)[0]), 3, "which open on her")
	_free(a)


## The ELIXIR holds her solid as she stands again: the hurt's blink does not hide her for STAND_SOLID s (her twinkles
## neither), then it does as before.
func test_the_elixir_holds_her_solid() -> void:
	var a := _arena([0])
	var p: Dictionary = a.vp[0]
	p.invuln = 1.0
	p.keep = Loot.index_of("ward")
	assert_false(ArenaDrawSatchel.holds_solid(a, p))
	ArenaEvents._handle_events(a, [_ev(0, WorldSatchel.SHOW_ELIXIR, 5)])
	assert_true(ArenaDrawSatchel.holds_solid(a, p), "held solid as she stands")
	a.time = 5.5 # a frame the hurt's blink would hide her in
	assert_false(ArenaDrawSatchel._blinked(a, p))
	a.time = 5.0 + ArenaDrawSatchel.STAND_SOLID + 0.1 # 6.0: a blink frame too
	assert_false(ArenaDrawSatchel.holds_solid(a, p), "then the hurt's blink as before")
	assert_true(ArenaDrawSatchel._blinked(a, p))
	_free(a)


## The glint and the HUD gem read the view's `keep` (P_KEEP); the prism turns with time; the keepsake's ring runs round
## the outside of the seat's 22 x 9 ring, in every part of the prism; its three twinkles take turns, one lit at a time.
func test_the_prism_turns() -> void:
	var a := _arena([0])
	var c0 := ArenaDrawSatchel.prism(a)
	a.time += 0.5
	assert_true(not c0.is_equal_approx(ArenaDrawSatchel.prism(a)), "the colour moves")
	assert_true(ArenaDrawSatchel.GLINT_LIFE < ArenaDrawSatchel.GLINT_EVERY, "a glint, then a rest")
	assert_near(ArenaDrawSatchel.GLINT_LIFE * ArenaDrawSatchel.GLINT_SPOTS.size(), ArenaDrawSatchel.GLINT_EVERY, 0.001,
		"the three twinkles take turns, back to back")
	var rim := ArenaDrawSatchel._ring_rim(ArenaDrawSatchel.RING_W, ArenaDrawSatchel.RING_H, ArenaDrawSatchel.RING_THICK)
	assert_true(rim.size() > 2 * (ArenaDrawSatchel.RING_W + ArenaDrawSatchel.RING_H), "a ring two pixels thick")
	var shares: Array[int] = [0, 0, 0, 0]
	for px: Array in rim:
		var off: Vector2 = px[0]
		var e := Vector2(off.x / 11.0, off.y / 4.5)
		assert_true(e.length() >= 0.95, "outside the seat's ring: %s" % off)
		shares[int(float(px[1]) * 4.0) % 4] += 1
	for n: int in shares:
		assert_true(n > 4, "the hue runs all round it")
	_free(a)
