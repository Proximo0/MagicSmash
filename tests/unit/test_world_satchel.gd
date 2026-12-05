extends TestCase
## The satchel in a run (game/logic/world/satchel.gd, WorldSatchel; docs/content_list.md § 45, § 46): what her pockets
## and her keepsake do from the first second, the ELIXIR at the down path (WorldPlayers.hurt_player), the wizard row's
## P_KEEP, and the armour each wizard finds (WorldDrops._open_chest, Results.finds).

const DT := 1.0 / 60.0


func _world(n: int = 1) -> World:
	var w := World.new(range(n), 7, Tuning.new())
	w.apply_meta({})
	return w


func _hero(cls: int, pockets: Array = [], keepsake: String = "", school: int = 0) -> Dictionary:
	var d := Hero.make(Races.HUMAN, cls, school).to_dict()
	d["pockets"] = pockets
	d["keepsake"] = keepsake
	return d


func _armor(key: String, tier: int) -> Dictionary:
	return {"kind": Hero.POCKET_ARMOR, "key": key, "tier": tier}


func _prov(key: String) -> Dictionary:
	return {"kind": Hero.POCKET_PROV, "key": key, "tier": Loot.COMMON}


## The satchel's events of `evs`: [slot, what, detail] each.
func _shows(evs: Array) -> Array:
	var out: Array = []
	for ev: Array in evs:
		if int(ev[0]) == World.EV_SATCHEL:
			out.append([int(ev[3]), int(ev[4]) % WorldSatchel.SHOW_STEP, int(ev[4]) / WorldSatchel.SHOW_STEP])
	return out


## Her keepsake counts at the EPIC value from the first second, P_KEEP names it, and it is credited once.
func test_a_keepsake_is_worn_at_the_epic_value() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	w.take_events()
	w.apply_hero(p, _hero(Classes.MAGE))
	var plain := float(p.armor[Loot.ST_MIGHT])
	var w2 := _world()
	var q: World.Player = w2.players[0]
	w2.take_events()
	w2.apply_hero(q, _hero(Classes.MAGE, [], "might"))
	assert_near(float(q.armor[Loot.ST_MIGHT]) - plain, Loot.value(Loot.index_of("might"), Loot.EPIC), 0.0001,
		"GAUNTLETS OF TYR at twice the base")
	assert_near(Loot.value(Loot.index_of("might"), Loot.EPIC), 2.0 * float(Loot.ITEMS[0][4]), 0.0001)
	assert_eq(int(w2.keeps[0]), Loot.index_of("might"))
	assert_eq(w2.record.used_by(0, "keepsake"), 1)
	assert_eq(_shows(w2.take_events()), [[0, WorldSatchel.SHOW_KEEPSAKE, Loot.index_of("might") * 8 + Loot.EPIC]])
	var row: PackedFloat32Array = w2.snapshot().p
	assert_eq(int(row[World.P_KEEP]), Loot.index_of("might"))
	assert_eq(int(w.snapshot().p[World.P_KEEP]), -1, "no keepsake: -1 (0 is GAUNTLETS OF TYR)")
	assert_eq(World.P_KEEP, World.P_CLASS_LEVEL + 1)
	assert_eq(World.P_FLOATS, World.P_KEEP + 2, "the relics' P_RELICS after it (WorldRelics)")
	for i: int in range(60):
		w2.step(DT, {0: PackedFloat32Array([0, 0, 0, 0, 0, 0])})
	assert_eq(w2.record.used_by(0, "keepsake"), 1, "once a run")
	assert_true(w2.record.to_dict()["finds"].is_empty(), "a keepsake worn is no find")


## A kept piece is worn at the tier it was found: TROLL HIDE's hearts too; it is credited to "pocket" and is no find.
func test_a_kept_piece_is_worn_at_its_tier() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	w.take_events()
	w.apply_hero(p, _hero(Classes.MAGE, [_armor("vigor", Loot.EPIC)]))
	var bare := _world()
	bare.apply_hero(bare.players[0], _hero(Classes.MAGE))
	var add := int(Loot.value(Loot.index_of("vigor"), Loot.EPIC))
	assert_eq(add, 2)
	assert_eq(p.max_hp, int(bare.players[0].max_hp) + add, "TROLL HIDE's two hearts")
	assert_eq(p.hp, p.max_hp)
	assert_eq(w.record.used_by(0, "pocket"), 1)
	assert_eq(_shows(w.take_events()), [[0, WorldSatchel.SHOW_KEEP, Loot.index_of("vigor") * 8 + Loot.EPIC]])
	assert_eq(w.record.finds_of(0), [], "a pocket's piece is no find: it cannot be kept a second time")
	var x := _world()
	x.apply_hero(x.players[0], _hero(Classes.MAGE, [_armor("focus", Loot.LEGENDARY)]))
	var y := _world()
	y.apply_hero(y.players[0], _hero(Classes.MAGE))
	assert_near(float(x.players[0].armor[Loot.ST_FOCUS]) - float(y.players[0].armor[Loot.ST_FOCUS]),
		Loot.value(Loot.index_of("focus"), Loot.LEGENDARY), 0.0001)


## NOVA FLASK: two more nova charges at the start; SIBYLLINE BOOK: her weapon at level 2 (a MAGE's school spell, a
## class's weapon, the starting spell of a seat with no hero); ELIXIR: waits, uncredited until she drinks it.
func test_the_provisions_at_the_start() -> void:
	var w := _world()
	var p: World.Player = w.players[0]
	var bombs := p.bombs
	w.take_events()
	w.apply_hero(p, _hero(Classes.MAGE, [_prov("novas")]))
	assert_eq(p.bombs, bombs + 2)
	assert_eq(w.record.used_by(0, "prov_novas"), 1)
	assert_eq(_shows(w.take_events()), [[0, WorldSatchel.SHOW_FLASK, 2]])
	for c: Array in [[Classes.MAGE, 2], [Classes.KNIGHT, 0], [Classes.ARCHER, 0], [Classes.PRIEST, 0]]:
		var bw := _world()
		var b: World.Player = bw.players[0]
		bw.take_events()
		bw.apply_hero(b, _hero(int(c[0]), [_prov("tome")], "", int(c[1])))
		var sp := Classes.weapon(int(c[0]), int(c[1]))
		assert_eq(Upgrades.weapon_level(b.upgrades, sp), 2, "%s's weapon at level 2" % Classes.class_name_of(int(c[0])))
		assert_eq(b.upgrades.size(), 1, "nothing else")
		assert_eq(bw.record.used_by(0, "prov_tome"), 1)
		assert_eq(_shows(bw.take_events()), [[0, WorldSatchel.SHOW_BOOK, Upgrades.weapon_entry(sp) * WorldSatchel.PIECE_STEP + 2]],
			"her weapon's row and its level, so the box names it")
	var nw := _world()
	var n: World.Player = nw.players[0]
	WorldSatchel.pack(nw, n, [_prov("tome")], "")
	assert_eq(Upgrades.weapon_level(n.upgrades, Wizards.start_spell(n.wizard)), 2, "a seat with no hero: her starting spell")
	var ew := _world()
	ew.take_events()
	ew.apply_hero(ew.players[0], _hero(Classes.MAGE, [_prov("elixir")]))
	assert_true(bool(ew.elixirs.get(0, false)))
	assert_eq(ew.record.used_by(0, "prov_elixir"), 0, "credited where it fires")
	assert_eq(_shows(ew.take_events()), [[0, WorldSatchel.SHOW_ELIXIR_PACKED, 0]])
	var none := _world()
	none.take_events()
	none.apply_hero(none.players[0], _hero(Classes.MAGE))
	assert_eq(_shows(none.take_events()), [], "an empty satchel shows nothing")
	assert_true(none.elixirs.is_empty() and none.keeps.is_empty())
	var junk := _world()
	WorldSatchel.pack(junk, junk.players[0], ["x", null, {"kind": "prov", "key": "insight", "tier": 0}], "elixir")
	assert_true(junk.record.uses.is_empty(), "nothing it cannot read")


## The ELIXIR: the first time her hearts would reach none she drinks it and stands at full hearts (no fall in a
## party, no life lost alone), credited prov_elixir; the next time she falls as she always did.
func test_the_elixir_saves_her_once() -> void:
	for n: int in [2, 1]:
		var w := _world(n)
		var p: World.Player = w.players[0]
		w.apply_hero(p, _hero(Classes.MAGE, [_prov("elixir")]))
		w.take_events()
		var lives := p.lives
		p.invuln = 0.0
		w.hurt_player(p, p.hp)
		assert_true(p.alive, "%d seats: she stands" % n)
		assert_false(p.down)
		assert_eq(p.hp, p.max_hp, "full hearts")
		assert_eq(p.lives, lives, "no life lost")
		assert_true(p.invuln > 0.0, "the hurt's safety holds")
		assert_eq(w.record.used_by(0, "prov_elixir"), 1)
		assert_eq(w.record.stat(0, "downs") + w.record.stat(0, "deaths"), 0.0)
		var shows := _shows(w.take_events())
		assert_eq(shows, [[0, WorldSatchel.SHOW_ELIXIR, p.max_hp]], "the burst and its words")
		assert_false(bool(w.elixirs.get(0, false)), "used up")
		p.invuln = 0.0
		w.hurt_player(p, p.hp)
		assert_false(p.alive, "%d seats: the second time she falls" % n)
		assert_eq(p.down, n > 1)
		assert_eq(p.lives, lives - (0 if n > 1 else 1))
		assert_eq(w.record.used_by(0, "prov_elixir"), 1)


## A hurt that leaves hearts does not drink it.
func test_the_elixir_waits_for_the_last_heart() -> void:
	var w := _world(2)
	var p: World.Player = w.players[0]
	w.apply_hero(p, _hero(Classes.MAGE, [_prov("elixir")]))
	p.invuln = 0.0
	w.hurt_player(p, 1)
	assert_true(bool(w.elixirs.get(0, false)))
	assert_eq(w.record.used_by(0, "prov_elixir"), 0)


## Chests: every piece she wears that a wizard opens (armour or a relic, CL § 55) is her find (the opener's slot, an
## apprentice's too), a consumable is none; the prismatic chest holds a piece to wear at ULTRA RARE.
func test_open_chest_records_armour_finds() -> void:
	var w := _world(2)
	var p: World.Player = w.players[1]
	var seen_consumable := false
	for i: int in range(200):
		var k := World.Pickup.new()
		k.kind = World.PK_CHEST
		k.pos = p.pos
		var before := w.record.finds_of(1).size()
		WorldDrops._open_chest(w, p, k)
		var ev: Array = w.take_events().back()
		var item := int(ev[4]) / 8
		if Loot.worn(item):
			assert_eq(w.record.finds_of(1).size(), before + 1)
			assert_eq(w.record.finds_of(1).back(), [item, int(ev[4]) % 8])
		else:
			seen_consumable = true
			assert_eq(w.record.finds_of(1).size(), before, "a consumable is no find")
	assert_true(seen_consumable)
	assert_eq(w.record.finds_of(0), [], "only the opener's")
	for s: int in [11, 12, 13, 14, 15, 16, 17, 18]:
		var u := World.new([0], s, Tuning.new())
		var k := World.Pickup.new()
		k.kind = World.PK_CHEST_ULTRA
		k.value = 5
		WorldDrops._open_chest(u, u.players[0], k)
		var f: Array = u.record.finds_of(0)
		assert_eq(f.size(), 1, "seed %d: the prismatic chest holds a piece to wear" % s)
		assert_eq(int(f[0][1]), Loot.ULTRA)
		assert_true(Loot.worn(int(f[0][0])))


## Results.finds travel in to_dict (JSON too: a LAN guest books its own seats') and from_dict keeps only good entries.
func test_finds_round_trip() -> void:
	var r := Results.new([0, 1])
	r.add_find(0, Loot.index_of("focus"), Loot.EPIC)
	r.add_find(0, Loot.index_of("might"), Loot.ULTRA)
	r.add_find(1, Loot.index_of("ward"), Loot.COMMON)
	var back := Results.from_dict(JSON.parse_string(JSON.stringify(r.to_dict())))
	assert_eq(back.finds_of(0), [[Loot.index_of("focus"), Loot.EPIC], [Loot.index_of("might"), Loot.ULTRA]])
	assert_eq(back.finds_of(1), [[Loot.index_of("ward"), Loot.COMMON]])
	assert_eq(back.finds_of(3), [])
	var bad := Results.from_dict({"finds": {"x": [[0, 1]], "0": [[Loot.index_of("elixir"), 1], [0, 9], [0], "a", [0, "1"],
		[2, 2]], "1": "nope", "2": [[99, 1]]}})
	assert_eq(bad.finds_of(0), [[2, 2]], "a consumable, a tier past ULTRA, a short or odd entry are dropped")
	assert_eq(bad.finds_of(1), [])
	assert_eq(bad.finds_of(2), [])
	assert_eq(Results.from_dict({"finds": 5}).finds, {})
	assert_eq(Results.from_dict({}).finds, {})


## A run with no satchel plays as before: no event, no credit, every row's P_KEEP -1, the hash unmoved by WorldSatchel.
func test_no_satchel_changes_nothing() -> void:
	var a := _world(2)
	var b := _world(2)
	WorldSatchel.pack(b, b.players[0], [], "")
	b.apply_hero(b.players[1], Hero.make(Races.ELF, Classes.ARCHER).to_dict())
	a.apply_hero(a.players[1], Hero.make(Races.ELF, Classes.ARCHER).to_dict())
	for i: int in range(120):
		a.step(DT, {0: PackedFloat32Array([1, 0, 0, 0, 0, 0]), 1: PackedFloat32Array([0, 1, 0, 0, 0, 0])})
		b.step(DT, {0: PackedFloat32Array([1, 0, 0, 0, 0, 0]), 1: PackedFloat32Array([0, 1, 0, 0, 0, 0])})
	assert_eq(a.state_hash(), b.state_hash())
	var pl: PackedFloat32Array = b.snapshot().p
	for i: int in range(0, pl.size(), World.P_FLOATS):
		assert_eq(int(pl[i + World.P_KEEP]), -1)
	assert_true(b.record.uses.is_empty() or not (b.record.uses as Dictionary).has("keepsake"))
