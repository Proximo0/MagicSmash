extends TestCase
## The relics on screen (game/arena/relic_view.gd, ArenaRelicView; game/art/relic_art.gd, RelicArt; docs/content_list.md
## § 55): each icon whole, World.EV_RELIC routed to the look of the relic that acted, the first-act plate (only the
## first time, clear of every wizard's body and of a banner, on the screen), the raven circling whoever holds it, the
## stone and the burning on a foe's sprite, and the wizard row's P_RELICS reaching the view (the pause screen's holdings).

const KEYS: Array[String] = ["mjolnir", "medusa", "coal", "raven", "anubis", "obol", "hydra", "fleece"]


func _arena(slots: Array) -> Arena:
	var a := Arena.new()
	a.fx = Fx.new()
	a.fx.calm = true
	a.time = 5.0
	for s: int in slots:
		a.vp[s] = {"slot": s, "pos": Vector2(140 + 100 * s, 150), "alive": true, "cls": 0, "ai": false, "invuln": 0.0,
			"keep": -1, "relics": 0, "bombs": 1}
	ArenaRelicView.attach(a)
	return a


func _free(a: Arena) -> void:
	a.fx.free()
	a.root.free()
	a.free()
	for i: int in range(Sfx._fades.size()):
		if Sfx._fades[i] != null:
			(Sfx._fades[i] as Tween).kill()
			Sfx._fades[i] = null
	for pl: AudioStreamPlayer in Sfx._players:
		pl.stop()


## An EV_RELIC of seat `slot` (+ WorldRelics.FIRST when `first`) for relic `r` at `at`.
func _ev(slot: int, r: int, kind: int, detail: int, at: Vector2, first: bool = false) -> Array:
	return [World.EV_RELIC, at.x, at.y, slot + (WorldRelics.FIRST if first else 0), Vector3i(r, kind, detail)]


## P_RELICS bits for relics `rs` held at `tier` each.
func _bits(rs: Array, tier: int = Loot.COMMON) -> int:
	var bits := 0
	for r: int in rs:
		bits |= (tier + 1) << (3 * r)
	return bits


# ------------------------------------------------------------------ the icons --

## Every relic row has its 16 px icon, each letter a colour of the map's palette; armour has none (SatchelArt's); the
## reel shows a relic's own icon; the room's raven and ankh are whole.
func test_every_relic_has_its_icon() -> void:
	for r: int in range(Loot.RELIC_COUNT):
		var idx := Loot.relic_index(r)
		var key := Loot.item_key(idx)
		assert_eq(key, KEYS[r])
		assert_true(RelicArt.ICONS.has(key), key)
		var rows: Array = RelicArt.ICONS[key]
		assert_eq(rows.size(), RelicArt.ICON, key + " rows")
		for row: String in rows:
			assert_eq(row.length(), RelicArt.ICON, key + " " + row)
			for ch: String in row:
				assert_true(ch == "." or ch == "K" or RelicArt.PALETTE.has(ch), key + " letter " + ch)
		var t := RelicArt.tex(idx)
		assert_true(t != null, key)
		assert_eq(Vector2i(t.get_size()), Vector2i(RelicArt.ICON, RelicArt.ICON))
		assert_eq(RelicArt.reel_icon(idx, ArenaFateView.LOOT_ICON), t, "the reel lands on " + key + "'s own icon")
		assert_eq(RelicArt.icon_px(idx), RelicArt.ICON)
	assert_true(RelicArt.tex(Loot.index_of("might")) == null, "armour keeps SatchelArt's piece")
	assert_eq(RelicArt.icon_px(Loot.index_of("might")), SatchelArt.ICON)
	for name: String in RelicArt.SPRITES:
		var rows: Array = RelicArt.SPRITES[name]
		for row: String in rows:
			assert_eq(row.length(), (rows[0] as String).length(), name)
		assert_true(RelicArt.sprite(name) != null, name)


# ---------------------------------------------------------------- the events --

## Each relic's event plays its own look: MJOLNIR's bolt from the screen's top to the foe, MEDUSA's gaze ring and the
## crack of a foe waking, the COAL's spark, the raven's dive and its strike, ANUBIS' ankh, the OBOL's coin flying to
## her nova pip (which lights as it lands), the HYDRA's fangs flying out at the World's angles (one gone as it hits),
## the FLEECE's column of gold.
func test_each_event_plays_its_look() -> void:
	var a := _arena([0])
	var n := ArenaRelicView.of(a)
	var foe := Vector2(220, 120)
	var her: Vector2 = a.vp[0].pos
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_MJOLNIR, WorldRelics.ACT, 0, foe)])
	assert_eq(a.fx.bolts.size(), 1, "a bolt")
	var pts: PackedVector2Array = a.fx.bolts[0][4]
	assert_near(pts[0].y, a.cam.y + G.HUD_H, 0.5, "from the screen's top, under the HUD")
	assert_true(pts[pts.size() - 1].distance_to(foe) < 6.0, "to the foe")
	var rings := a.fx.rings.size()
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_MEDUSA, WorldRelics.ACT, 2, her)])
	assert_true(a.fx.rings.size() > rings, "the gaze's ring")
	assert_true(n.gaze_left(0) > 0.0, "her eyes light")
	var parts := a.fx.parts.size()
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_MEDUSA, WorldRelics.END, 7, foe)])
	assert_true(a.fx.parts.size() > parts, "the stone cracks")
	parts = a.fx.parts.size()
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_COAL, WorldRelics.ACT, 7, foe)])
	assert_true(a.fx.parts.size() > parts, "the coal's spark")
	a.vp[0].relics = _bits([Loot.RELIC_RAVEN])
	n.step(0.1)
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_RAVEN, WorldRelics.ACT, 7, foe)])
	assert_eq(n.raven_goal(0), foe, "the raven dives at the foe")
	parts = a.fx.parts.size()
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_RAVEN, WorldRelics.END, 7, foe)])
	assert_true(a.fx.parts.size() > parts, "feathers where it strikes")
	assert_eq(n.raven_goal(0), Vector2.INF, "it flies back to her")
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_ANUBIS, WorldRelics.ACT, 3, her)])
	assert_eq(n.ankhs.size(), 1, "the ankh rises")
	ArenaDrawArcana.tower_flash.erase(0)
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_OBOL, WorldRelics.ACT, 2, her)])
	assert_eq(n.coins.size(), 1, "a coin flies to her HUD")
	n.step(ArenaRelicView.COIN_SECS + 0.05)
	assert_eq(n.coins.size(), 0)
	assert_true(ArenaDrawArcana.pip_flash(a, 0) > 0.0, "her newest nova pip lights as the coin lands")
	var turn := 5
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_HYDRA, WorldRelics.ACT, 3 + WorldRelics.FANG_STEP * turn, foe)])
	assert_eq(n.fangs.size(), 3, "three fangs")
	for k: int in range(3):
		var v: Vector2 = n.fangs[k][1]
		assert_near(v.angle_to(Vector2.from_angle(WorldRelics.fang_angle(turn, k, 3))), 0.0, 0.001, "the World's angles")
	n.step(0.05)
	var hit: Vector2 = n.fangs[1][0]
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_HYDRA, WorldRelics.END, 9, hit)])
	assert_eq(n.fangs.size(), 2, "the fang that hit is gone")
	var pillars := a.fx.pillars.size()
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_FLEECE, WorldRelics.ACT, 0, foe)])
	assert_true(a.fx.pillars.size() > pillars, "a column of gold where the gilded chest drops")
	_free(a)


## MJOLNIR SHARD's bolt never runs through her: for foes all round her (not touching her), at her side of the screen
## or the other, it comes from the screen's top under the HUD to the foe and keeps BOLT_CLEAR off her body.
func test_the_bolt_goes_past_her() -> void:
	var a := _arena([0])
	var n := ArenaRelicView.of(a)
	for her: Vector2 in [Vector2(240, 150), Vector2(12, 200), Vector2(470, 120)]:
		var body := ArenaReadingFx.body_rect(her)
		for dx: int in range(-60, 61, 6):
			for dy: int in range(-90, 91, 6):
				var to := her + Vector2(dx, dy)
				if body.grow(ArenaRelicView.BOLT_CLEAR).has_point(to) or to.y < G.HUD_H + 10.0 \
						or to.x < 0.0 or to.x > G.SCREEN.x:
					continue
				for i: int in range(4):
					var path := n.bolt_path(to, her)
					var why := "her %s, foe %s" % [str(her), str(to)]
					assert_near(path[0].y, G.HUD_H, 0.5, "from under the HUD: " + why)
					assert_true(path[0].x >= 0.0 and path[0].x <= G.SCREEN.x, "on the screen: " + why)
					assert_eq(path[path.size() - 1], to, "to the foe: " + why)
					var inside := false
					for s: int in range(path.size() - 1):
						for k: int in range(201):
							inside = inside or body.grow(ArenaRelicView.BOLT_CLEAR - 3.0).has_point(path[s].lerp(path[s + 1], k / 200.0))
					assert_false(inside, "clear of her body: " + why)
	_free(a)


## Nor where she walks while it lasts (`going`, px): a foe under her takes the bolt down the side she walks from, and
## it stays clear of her body all along her way.
func test_the_bolt_keeps_off_her_walk() -> void:
	var a := _arena([0])
	var n := ArenaRelicView.of(a)
	var her := Vector2(240, 150)
	for going: Vector2 in [Vector2(-28, 0), Vector2(28, 0), Vector2(-20, 12), Vector2(0, -24)]:
		var swept := ArenaReadingFx.body_rect(her).merge(ArenaReadingFx.body_rect(her + going)).grow(ArenaRelicView.BOLT_CLEAR)
		for dx: int in range(-60, 61, 6):
			for dy: int in range(0, 91, 6):
				var to := Vector2(her.x + dx, swept.end.y + 1.0 + dy)
				if to.y > G.SCREEN.y:
					continue
				for i: int in range(4):
					var path := n.bolt_path(to, her, going)
					var why := "walking %s, foe %s" % [str(going), str(to)]
					assert_eq(path[path.size() - 1], to, "to the foe: " + why)
					var inside := false
					for f: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
						var body := ArenaReadingFx.body_rect(her + going * f).grow(ArenaRelicView.BOLT_CLEAR - 3.0)
						for s: int in range(path.size() - 1):
							for k: int in range(101):
								inside = inside or body.has_point(path[s].lerp(path[s + 1], k / 100.0))
					assert_false(inside, "clear of her body all her way: " + why)
					if absf(going.x) >= 1.0 and is_equal_approx(path[1].y, swept.end.y): # the knee under her: it went round
						assert_true(signf(path[1].x - her.x) == -signf(going.x), "down the side she walks from: " + why)
	_free(a)


# ----------------------------------------------------------------- the plate --

## The plate comes the first time a relic of hers acts (the World's FIRST), names it and goes after PLATE_LIFE; later
## acts show only the effect. Two at once take turns.
func test_the_plate_only_the_first_time() -> void:
	var a := _arena([0])
	var n := ArenaRelicView.of(a)
	a.vp[0].relics = _bits([Loot.RELIC_COAL, Loot.RELIC_ANUBIS], Loot.RARE)
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_COAL, WorldRelics.ACT, 4, Vector2(200, 120), true)])
	assert_eq(n.plates.size(), 1)
	assert_eq(n.plate_words(n.plates[0]), "PROMETHEUS' COAL")
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_COAL, WorldRelics.ACT, 5, Vector2(200, 120))])
	assert_eq(n.plates.size(), 1, "no plate the second time")
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_ANUBIS, WorldRelics.ACT, 3, a.vp[0].pos, true)])
	assert_eq(n.plates.size(), 2)
	assert_true(n.plate_shown(n.plates[0]) and not n.plate_shown(n.plates[1]), "the second waits its turn")
	n.step(ArenaRelicView.PLATE_LIFE + 0.05)
	assert_eq(n.plates.size(), 1)
	assert_true(n.plate_shown(n.plates[0]))
	n.step(ArenaRelicView.PLATE_LIFE + 0.05)
	assert_eq(n.plates.size(), 0)
	_free(a)


## The plate never covers a wizard's body (hers or another's) nor a banner, and stays on the screen under the HUD and
## over the bottom bar: a wizard just over her sends it below or aside, a banner up sends it off the band.
func test_the_plate_keeps_clear() -> void:
	var setups: Array = [
		[Vector2(240, 150), []],
		[Vector2(240, 150), [Vector2(240, 105)]],
		[Vector2(240, 150), [Vector2(240, 105), Vector2(240, 198)]],
		[Vector2(240, 60), [Vector2(200, 75)]],
		[Vector2(30, 230), [Vector2(60, 230)]],
		[Vector2(450, 140), [Vector2(450, 96), Vector2(420, 190), Vector2(470, 190)]],
	]
	for banner: bool in [false, true]:
		for s: Array in setups:
			var others: Array = s[1]
			var a := _arena(range(1 + others.size()))
			var n := ArenaRelicView.of(a)
			a.vp[0].pos = s[0]
			for i: int in range(others.size()):
				a.vp[i + 1].pos = others[i]
			if banner:
				a.banner.t = 2.0
			a.vp[0].relics = _bits([Loot.RELIC_HYDRA])
			ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_HYDRA, WorldRelics.ACT, 3, Vector2(300, 200), true)])
			n.step(0.1)
			var r := n.plate_rect(n.plates[0])
			var why := "%s banner=%s" % [str(s), str(banner)]
			for q: Dictionary in a.vp.values():
				assert_false(r.intersects(ArenaReadingFx.body_rect(q.pos)), "clear of P%d's body: %s" % [int(q.slot) + 1, why])
			if banner:
				assert_false(r.intersects(ArenaRelicView.banner_band(a)), "clear of the banner: " + why)
			var on := Rect2(r.position - a.cam, r.size)
			assert_true(on.position.y >= G.HUD_H and on.end.y <= ArenaReadingFx._pill_top(a), "under the HUD: " + why)
			assert_true(on.position.x >= 0.0 and on.end.x <= G.SCREEN.x, "on the screen: " + why)
			_free(a)


## A chest's reel over her (the relic it lands on may act at once) keeps the plate off it too: with wizards just over
## and under her the plate goes beside her, where the reel's box reaches; a plate up moves when a reel comes, and one
## that comes while the reel shows stands clear of it from the start.
func test_the_plate_keeps_off_the_reel() -> void:
	var a := _arena([0, 1, 2])
	var n := ArenaRelicView.of(a)
	a.vp[0].pos = Vector2(240, 150)
	a.vp[1].pos = Vector2(240, 105)
	a.vp[2].pos = Vector2(240, 198)
	a.vp[0].relics = _bits([Loot.RELIC_RAVEN, Loot.RELIC_COAL])
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_RAVEN, WorldRelics.ACT, 0, Vector2(260, 140), true)])
	n.step(0.1)
	var reel := {"slot": 0, "pos": a.vp[0].pos, "item": Loot.relic_index(Loot.RELIC_COAL), "tier": Loot.RARE, "t": 0.0,
		"shown": false}
	assert_true(n.plate_rect(n.plates[0]).intersects(n.reel_box(reel)), "the setup: the plate sits where the reel comes")
	a._reveals.append(reel)
	assert_false(n.plate_rect(n.plates[0]).intersects(n.reel_box(reel)), "a plate up moves off the reel")
	n.step(ArenaRelicView.PLATE_LIFE)
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_COAL, WorldRelics.ACT, 0, Vector2(260, 140), true)])
	n.step(0.1)
	var r := n.plate_rect(n.plates[0])
	assert_eq(n.plate_words(n.plates[0]), "PROMETHEUS' COAL")
	assert_false(r.intersects(n.reel_box(reel)), "a plate that comes while it shows stands clear of it")
	for q: Dictionary in a.vp.values():
		assert_false(r.intersects(ArenaReadingFx.body_rect(q.pos)), "and still clear of P%d's body" % [int(q.slot) + 1])
	_free(a)


## Floating words already up where the plate comes (a card's name over her) are lifted just over it, not drawn across it.
func test_words_up_lift_off_the_plate() -> void:
	var a := _arena([0])
	var n := ArenaRelicView.of(a)
	a.vp[0].pos = Vector2(240, 160)
	a.vp[0].relics = _bits([Loot.RELIC_OBOL])
	ArenaEvents._handle_events(a, [_ev(0, Loot.RELIC_OBOL, WorldRelics.ACT, 0, Vector2(240, 160), true)])
	n.step(0.0)
	var box := n.plate_rect(n.plates[0])
	a.fx.keep_clear.clear()
	a.fx.texts.clear()
	a.fx.text(box.get_center(), "RUNE CIRCLE!", Color.WHITE, 1.0)
	assert_true(Fx.word_rect(a.fx.texts[0][0], "RUNE CIRCLE!", 1).intersects(box), "the setup: the words cross the plate")
	n.step(0.05)
	var words := Fx.word_rect(a.fx.texts[0][0], "RUNE CIRCLE!", 1)
	assert_false(words.intersects(n.plate_rect(n.plates[0])), "lifted off it")
	assert_true(words.end.y <= box.position.y and words.end.y >= box.position.y - 4.0, "to just over it")
	_free(a)


# ------------------------------------------------------------ the room's looks --

## The raven circles over every wizard who holds HUGINN'S FEATHER, near her head, and over no one else.
func test_the_raven_circles_her() -> void:
	var a := _arena([0, 1])
	var n := ArenaRelicView.of(a)
	a.vp[1].relics = _bits([Loot.RELIC_RAVEN])
	for _i: int in range(30):
		n.step(1.0 / 30.0)
		var at := n.raven_at(1)
		assert_true(at.distance_to(a.vp[1].pos + ArenaRelicView.RAVEN_UP) <= ArenaRelicView.RAVEN_ORBIT.length() + 0.5,
			"over her head")
	assert_eq(n.raven_at(0), Vector2.INF, "none over P1")
	_free(a)


## Stone turns a foe grey (no colour in it), burning flickers it orange; anything else leaves it as it is.
func test_stone_and_fire_tint_the_foe() -> void:
	var a := _arena([0])
	var e := {"status": World.ST_STONE, "t": 0.0}
	var c := ArenaRelicView.foe_tint(a, e)
	assert_true(c.r < 0.9 and absf(c.r - c.g) < 0.05 and absf(c.g - c.b) < 0.08, "grey")
	e.status = World.ST_BURNING
	c = ArenaRelicView.foe_tint(a, e)
	assert_true(c.r >= c.g and c.g > c.b, "orange")
	e.status = 0
	assert_eq(ArenaRelicView.foe_tint(a, e), Color.WHITE)
	_free(a)


## The wizard row's P_RELICS reaches the view as `relics`; holdings reads it back as [relic, tier] (the pause screen).
func test_the_view_reads_p_relics() -> void:
	var w := World.new([0, 1], 7, Tuning.new())
	WorldRelics.give(w, w.players[1], Loot.relic_index(Loot.RELIC_OBOL), Loot.EPIC)
	WorldRelics.give(w, w.players[1], Loot.relic_index(Loot.RELIC_MJOLNIR), Loot.COMMON)
	var a := Arena.new()
	ArenaViewSync._apply_snapshot(a, w.snapshot(), true)
	assert_eq(int(a.vp[0].relics), 0)
	assert_eq(int(a.vp[1].relics), WorldRelics.relic_bits(w.players[1]))
	assert_eq(ArenaRelicView.holdings(a.vp[1]), [[Loot.RELIC_MJOLNIR, Loot.COMMON], [Loot.RELIC_OBOL, Loot.EPIC]])
	assert_eq(ArenaRelicView.holdings(a.vp[0]), [])
	for prop: Dictionary in a.get_property_list():
		var v: Variant = a.get(prop["name"])
		if v is Node and is_instance_valid(v) and v != a and (v as Node).get_parent() == null:
			(v as Node).free()
	a.free()
