extends SceneTree
## The field client's pieces with no server: the art by file name with stand-ins, the sound hooks, the effect
## rows and events, the HUD's reads, the input mapping. Prints one line, FIELD_TEST ok|FAILED ..., and exits 1
## on failure.
## godot --headless --path realm/client -s res://tests/field_test.gd

var _problems: Array[String] = []
var _checks: int = 0


func _initialize() -> void:
	_art()
	_looks()
	_props()
	_glades()
	_vale()
	_anim()
	_sound()
	_sfx()
	_feel()
	_horde_sound()
	_bestiary()
	_music()
	_fx()
	_casts()
	_volleys()
	_wrap()
	_arms()
	_splats()
	_hud()
	_input()
	_stable()
	_omens()
	_lantern()
	_life()
	_round5()
	_nature()
	_descent()
	var ok: bool = _problems.is_empty()
	print("FIELD_TEST %s checks=%d%s" % ["ok" if ok else "FAILED", _checks, "" if ok else " problems=\"%s\"" % "; ".join(_problems)])
	quit(0 if ok else 1)


func _check(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_problems.append(what)


## Stands in for the field client behind the settings panel: counts the times FLEE went through.
class FleeProbe extends Node:
	var fled: int = 0

	func flee() -> void:
		fled += 1


func _props() -> void:
	var sites := PackedFloat32Array()
	for i in 15:
		sites.append(1000.0 + 300.0 * i)
		sites.append(2000.0 + 50.0 * i)
	var seen: int = 0
	for cy in 40:
		for cx in 40:
			var a: Array = FieldProps.prop_in_cell(3, cx, cy, 6400.0, sites)
			_check(a == FieldProps.prop_in_cell(3, cx, cy, 6400.0, sites), "prop scatter is deterministic")
			if not a.is_empty():
				seen += 1
				_check(FieldProps.is_clear(a[1], sites), "a prop stands clear of the sites")
	_check(seen > 20 and seen < 400, "props are sparse (%d)" % seen)
	_check(FieldHud.BOUNTY_SHORT.size() == WorldWire.BOUNTY_JOBS.size(), "every bounty job has a short name for the field")
	var mini := FieldMini.new()
	mini.hero_at = Vector2(8000, 8000)
	_check(mini.at(Vector2(8000, 8000)) == FieldMini.RECT.get_center() and mini.inside(mini.at(Vector2(9000, 7400))) and not mini.inside(mini.at(Vector2(12000, 8000))), "the corner map centres on her and shows what is near")
	mini.free()
	var air := FieldAir.new()
	air.set_field(3)
	air.step(0.5, Rect2(0, 0, 480, 270), true)
	_check(FieldAir.FIELDS.size() == 6 and air.field == 3 and float(air.material.get_shader_parameter("motes")) > 0.2, "each field has its own air (the peaks snow)")
	air.set_field(42)
	_check(air.field == 42 and air.material.get_shader_parameter("mist_col") == FieldAir.FIELDS[0][0], "an unknown field breathes the road's air")
	air.free()
	_check(FieldProps.hash3(1, 2, 3, 4) == FieldProps.hash3(1, 2, 3, 4) and FieldProps.hash3(1, 2, 3, 4) != FieldProps.hash3(2, 2, 3, 4), "prop hash depends on the field")
	_check(not FieldProps.is_clear(Vector2(1000, 2000), sites), "no prop on the gate")


## The vale's stones (FieldVale) as the bridge gives them: in the vale or not, the lesson she stands by, and each
## lesson's lines with her keys in them and no key left out.
func _vale() -> void:
	var v := PackedFloat32Array([8000.0, 16000.0, 2200.0, 8100.0, 15700.0, 0.0, 8000.0, 15200.0, 1.0, 7980.0, 14800.0, 2.0, 7900.0, 14400.0, 3.0])
	_check(FieldVale.stone_count(v) == 4 and FieldVale.stone_count(PackedFloat32Array()) == 0, "the vale's four stones")
	_check(FieldVale.inside(v, Vector2(8000, 15000)) and not FieldVale.inside(v, Vector2(8000, 13000)) and not FieldVale.inside(PackedFloat32Array(), Vector2(8000, 15000)), "in the vale or not")
	_check(FieldVale.lesson_near(v, Vector2(8130, 15720)) == 0 and FieldVale.lesson_near(v, Vector2(7900, 14420)) == 3 and FieldVale.lesson_near(v, Vector2(8000, 15450)) == -1, "the stone she stands by")
	var key := func(a: String) -> String: return "<%s>" % a
	for l in FieldVale.TITLES.size():
		var lines: PackedStringArray = FieldVale.lines(l, key)
		_check(lines.size() == 3, "lesson %d has three lines" % l)
		_check(not "\n".join(lines).contains("%s"), "lesson %d has every key" % l)
	_check(FieldVale.lines(0, key)[0].contains("<up>") and FieldVale.lines(3, key)[1].contains("<interact>"), "the keys are the right ones")
	_check(FieldVale.lines(9, key).is_empty(), "no lesson 9")


## The glades' drawing (FieldGlade) and creatures (GladeLife), with no field: the plan is the same for a place,
## nothing stands in the water, the beasts keep to dry ground and bolt from a hero, the flock rises and comes back.
func _glades() -> void:
	# One glade as the bridge gives it: middle, radius, the pond 128 px north of it, the bay beside the pond.
	var g := PackedFloat32Array([5000.0, 9000.0, 320.0, 5000.0, 8872.0, 96.0, 5032.0, 8840.0, 64.0])
	_check(FieldGlade.glade_at(g, Vector2(5100, 9100)) == 0 and FieldGlade.glade_at(g, Vector2(5400, 9000)) == -1, "a point is in a glade or in none")
	_check(FieldProps.in_glade(Vector2(5340, 9000), g) and not FieldProps.in_glade(Vector2(5380, 9000), g), "the dark props keep out of a glade and off its rim")
	var plan: Dictionary = FieldGlade.plan_of(1, g, 0)
	var again: Dictionary = FieldGlade.plan_of(1, g, 0)
	_check(str(plan) == str(again), "a glade's plan is the same every time")
	_check(str(plan) != str(FieldGlade.plan_of(2, g, 0)), "another field's glade is planted with its own trees")
	var life := GladeLife.new()
	life.setup(g, 0, 5)
	var trees: int = 0
	var wet: int = 0
	var north: float = -INF
	for s in plan["stand"]:
		var p: Vector2 = s[1]
		trees += 1 if bool(s[3]) else 0
		# Reeds stand in the shallows; nothing else stands in the water.
		wet += 1 if String(s[0]) != "reeds" and life.wet(p, 0.0) else 0
		_check(p.y >= north, "what stands is drawn north to south")
		north = p.y
		_check(ResourceLoader.exists("res://art/ui_village_%s.png" % String(s[0])), "the picture %s is in the art" % String(s[0]))
	_check(trees >= 8 and wet == 0, "a glade has its trees (%d) and nothing stands in its pond (%d)" % [trees, wet])
	_check((plan["blooms"] as Array).size() > 60 and (plan["tufts"] as PackedVector2Array).size() > 80, "flowers and grass")
	for pad in plan["pads"]:
		_check(life.wet(pad[0], 0.0), "a lily pad lies on the water")
	for id in ["deer_a", "deer_b", "deer_g", "rabbit_a", "rabbit_b", "heron", "duck"]:
		_check(ResourceLoader.exists("res://art/ui_village_%s.png" % id), "the picture %s is in the art" % id)
	# The creatures: on dry ground at first and after a long while with nobody near.
	_check(life.beasts.size() == 6 and life.flock.size() == GladeLife.BIRDS, "two hinds, a fawn, three rabbits and a flock")
	var far := Vector2(-9000, -9000)
	for i in 1200:
		life.step(0.05, far)
	var dry: bool = true
	for b in life.beasts:
		dry = dry and not life.wet(b["at"], 0.0) and (b["at"] as Vector2).distance_to(life.centre) < life.radius
	_check(dry, "after a minute of grazing every beast is on the glade's dry ground")
	_check(life.flock_state == 0 and life.risen == 0, "nobody near: the flock feeds")
	# A hero walks up to a hind: she bolts, and ends farther from the hero than she was.
	var hind: Dictionary = life.beasts[0]
	var hero: Vector2 = (hind["at"] as Vector2) + Vector2(40, 0)
	life.step(0.05, hero)
	_check(int(hind["mode"]) == 2 and not bool(hind["graze"]), "a hind bolts from a hero beside her")
	for i in 60:
		life.step(0.05, hero)
	_check((hind["at"] as Vector2).distance_to(hero) > GladeLife.DEER_SHY_PX, "she stops only when she is well away (%d px)" % int((hind["at"] as Vector2).distance_to(hero)))
	# The flock rises from a hero, sits in its tree, and comes down when she has gone.
	life.step(0.05, life.flock_home)
	_check(life.flock_state == 1 and life.risen == 1, "the flock rises from a hero in its midst")
	for i in 20:
		life.step(0.05, life.flock_home)
	var flying: int = 0
	for n in GladeLife.BIRDS:
		flying += 1 if bool(life.bird_at(n, 1.0)[1]) else 0
	_check(life.flock_state == 1 and flying == GladeLife.BIRDS, "a second on, every bird is on the wing (%d)" % flying)
	for i in 40:
		life.step(0.05, life.flock_home)
	_check(life.flock_state == 2 and (life.bird_at(0, 3.0)[0] as Vector2).distance_to(life.flock_perch) < 30.0, "it sits in its tree while she stays")
	for i in 400:
		life.step(0.05, far)
	_check(life.flock_state == 0 and (life.bird_at(0, 3.0)[0] as Vector2).distance_to(life.flock_home) < 30.0, "it comes down again when she has gone")
	# The pond's own life is a function of the clock: fish and ducks keep to the water, the dragonflies over it.
	var afloat: bool = true
	for i in 200:
		var t: float = float(i) * 0.37
		for n in GladeLife.FISH:
			afloat = afloat and life.fish_at(n, t).distance_to(life.pond) < life.pond_r - 8.0
		for n in GladeLife.DUCKS:
			afloat = afloat and (life.duck_at(n, t)[0] as Vector2).distance_to(life.pond) < life.pond_r - 8.0
		afloat = afloat and life.dragonfly_at(0, t).distance_to(life.pond) < life.pond_r + 12.0
	_check(afloat, "fish and ducks keep to the pond")
	var ring: Array = life.fish_ring(1, 100.0)
	_check(float(ring[1]) >= 0.0 and float(ring[1]) < 10.0 and (ring[0] as Vector2) == life.fish_at(1, 100.0 - float(ring[1])), "a fish's ring stays where it rose")
	# The two layers share one plan; the one over the figures draws nothing of its own making.
	var under := FieldGlade.new()
	under.set_glades(g, 1)
	_check(under.plans.size() == 1 and under.lives.size() == 1, "the field's glades are planned once")
	var plans_before: Array = under.plans
	under.set_glades(g, 1)
	_check(under.plans == plans_before, "the same glades are not planned again")
	under.hero_at = (under.lives[0].flock_home)
	_check(under.step(0.05) == 1 and under.step(0.05) == 0, "a flock's rising is told once, for the sound")
	_check(FieldSound.HOOKS.has("wings") and Sfx.GROUPS.has(String(FieldSound.HOOKS["wings"][0])), "the rising flock has its sound")
	_check(Music.AMBIENCES.has("glade") and ResourceLoader.exists(Music.AMB_DIR + "amb_glade.ogg"), "a glade has its own bed")
	under.free()


func _art() -> void:
	_check(RealmLink.kind_count() == 53, "the core has 53 kinds (42, the three of the night, the eight bands), got %d" % RealmLink.kind_count())
	_check(FieldArt.kind_key("plague rat") == "enemy_plague_rat", "kind key of a two-word name")
	_check(FieldArt.boss_key("THE GOAT PROPHET") == "boss_goat_prophet" and FieldArt.boss_key("MOTHER OF LEECHES") == "boss_mother_of_leeches", "a boss's art key is its slug")
	var kinds: Array[Dictionary] = FieldArt.monster_entries()
	var bosses: Array[Dictionary] = FieldArt.boss_entries(kinds)
	_check(bosses.size() == FieldArt.BOSS_ART and int(bosses[0]["anim"]) == 8 and bosses[0]["art"] == "walk", "each of the first bosses has art: its own or its carrier's")
	_check(kinds.size() == 53, "53 monster entries, got %d" % kinds.size())
	var sum: Dictionary = FieldArt.art_summary(kinds)
	# The Tower's eight are drawn; every other kind has a stand-in until its picture arrives.
	_check(int(sum["still"]) + int(sum["walk"]) >= 8, "the Tower's eight pictures are found by name: %s" % sum)
	_check(int(sum["stand-in"]) + int(sum["still"]) + int(sum["walk"]) == 53, "every kind has a picture")
	for e in kinds:
		var t: Texture2D = e["tex"]
		_check(t != null and t.get_width() > 4 and t.get_height() > 4, "a picture or a stand-in with a size")
		_check(int(e["anim"]) >= 1 and float(e["scale"]) > 0.0, "anim and scale are set")
	var heroes: Array[Dictionary] = FieldArt.hero_entries()
	_check(heroes.size() == 35, "35 hero entries (five races, seven classes), got %d" % heroes.size())
	var walk: Dictionary = FieldArt.hero_entry(1, 1)
	_check(walk["art"] == "walk" and int(walk["anim"]) == 8 and float(walk["scale"]) < 0.5, "elf knight is the 8-frame walk strip from its sidecar")
	_check((walk["tex"] as Texture2D).get_width() % 8 == 0, "a strip of eight whole frames")
	_check(is_equal_approx(float(walk["fps"]), 12.0), "the sidecar sets 12 fps")
	_check(int(walk["atk_n"]) == 8 and int(walk["hit_n"]) == 4 and int(walk["die_n"]) == 8, "atk, hit and die frame counts come from the sidecar")
	_check((walk["atk"] as Texture2D).get_width() % 8 == 0 and (walk["hit"] as Texture2D).get_width() % 4 == 0, "strips of whole frames")
	_sidecar()
	var novice: Dictionary = FieldArt.hero_entry(0, 0)
	_check(novice["art"] == "walk", "human novice is a walk strip")
	_check(int(FieldArt.art_summary(heroes)["walk"]) == 35, "all 35 heroes have walk strips")
	var old_style: Dictionary = FieldArt.entry_for("ground_0a", "res://ground")
	_check(not old_style.has("atk_n") and old_style["art"] == "still", "art without strips keeps the old defaults")
	var scare: Dictionary = FieldArt.entry_for(FieldArt.kind_key("scarecrow"))
	_check(scare["art"] == "walk" and int(scare["anim"]) == 8 and is_equal_approx(float(scare["fps"]), 12.0), "the scarecrow is an 8-frame walk strip at 12 fps")
	_check(is_equal_approx(float(scare["scale"]), 0.4667), "monsters are drawn at the heroes' scale")
	_check(int(scare["atk_n"]) == 8 and int(scare["hit_n"]) == 4 and int(scare["die_n"]) == 8, "a monster's atk, hit and die counts come from its sidecar")
	var scare_tex: Texture2D = scare["tex"]
	_check(scare_tex.get_width() % 8 == 0 and scare_tex.get_width() / 8 > 100, "monster frames are wider than the old stills")
	for m in ["bloated pilgrim", "penitent", "gravedigger", "hanged man", "wood witch", "bark wight", "lumberer", "drowned", "goat cultist"]:
		var me: Dictionary = FieldArt.entry_for(FieldArt.kind_key(m))
		_check(me.get("art", "") == "walk" and int(me.get("anim", 0)) == 8, "%s is an 8-frame walk strip" % m)
	# The night kinds (13 Dec 2026): each a full set of strips; the ghost floats and is seen through, alone of all kinds.
	var veiled: Array[int] = []
	for k in kinds.size():
		if float(kinds[k].get("veil", 1.0)) < 1.0:
			veiled.append(k)
	var ghost_at: int = -1
	for k in RealmLink.kind_count():
		var kind_name: String = String(RealmLink.kind_info(k).get("name", ""))
		if kind_name == "ghost":
			ghost_at = k
		if ["werewolf", "ghost", "vampire"].has(kind_name):
			var ne: Dictionary = kinds[k]
			_check(ne.get("art", "") == "walk" and int(ne.get("anim", 0)) == 8 and is_equal_approx(float(ne.get("scale", 0.0)), 0.4667), "the %s is an 8-frame walk strip at the heroes' scale" % kind_name)
			_check(int(ne.get("atk_n", 0)) == 8 and int(ne.get("hit_n", 0)) == 4 and int(ne.get("die_n", 0)) == 8, "with its attack, hit and death strips")
			_check((float(ne.get("hover", 0.0)) > 0.0) == (kind_name == "ghost"), "only the ghost floats")
	_check(ghost_at >= 42 and veiled == [ghost_at], "the ghost is seen through and no other kind is: %s" % str(veiled))
	var veils: PackedVector4Array = RealmBatch.veils_of(kinds)
	_check(veils.size() == RealmBatch.VEILS and int(veils[0].x) == ghost_at and veils[0].y > 0.3 and veils[0].y < 0.9 and veils[1].y == 0.0, "the shader is told which entry and how solid: %s" % str(veils))
	var many: Array[Dictionary] = []
	for k in 3:
		many.append({"veil": 0.5})
	many.append({})
	many.append({"veil": 1.0})
	many.append({"veil": 0.25})
	var packed: PackedVector4Array = RealmBatch.veils_of(many)
	_check(packed[2] == Vector4(2, 0.5, 0, 0) and packed[3] == Vector4(5, 0.25, 0, 0), "veiled entries are listed by their place, the solid and the missing skipped")
	# A figure's floats as the link writes them, and the card that stands the night kinds by the hero (--fake=night).
	var fig: PackedFloat32Array = RealmBatch.figure(Vector2(300, 200), 7, true, 5, 1, 2)
	_check(fig.size() == RealmBatch.STRIDE and fig[0] == -1.0 and fig[3] == 300.0 and fig[7] == 200.0 and fig[11] == 1.0, "a figure is sixteen floats: where, which way, solid")
	_check(int(fig[14]) == 7 + RealmBatch.STATE_STEP and int(fig[15]) == 5 + 2 * RealmBatch.BOB_STEP, "its entry with its state, its bob seed with its age")
	var card: PackedFloat32Array = FieldArt.night_card(Vector2(8000, 8000))
	var on_card: Dictionary = {}
	var deepest_first: bool = true
	for i in card.size() / RealmBatch.STRIDE:
		var o: int = i * RealmBatch.STRIDE
		on_card[int(card[o + 14])] = int(on_card.get(int(card[o + 14]), 0)) + 1
		deepest_first = deepest_first and (i == 0 or card[o + 7] >= card[o - RealmBatch.STRIDE + 7])
		_check(card[o + 15] > 0.0 and Vector2(card[o + 3], card[o + 7]).distance_to(Vector2(8000, 8000)) < 130.0, "a walking figure near the hero")
	_check(on_card == {ghost_at - 1: 2, ghost_at: 3, ghost_at + 1: 1} and deepest_first, "the card is a pair of werewolves, three ghosts and a vampire, drawn back to front: %s" % str(on_card))
	# The batch builds an atlas from these.
	var holder := Node.new()
	var batch := RealmBatch.new(holder, kinds, 1)
	_check(batch.count == 0, "a batch starts empty")
	var told: PackedVector4Array = batch.material.get_shader_parameter("veils")
	_check(told.size() == RealmBatch.VEILS and int(told[0].x) == ghost_at, "and tells its shader the veils")
	holder.free()
	# The ground: a tile for each of the six fields, shown by FieldGround.
	var soil := FieldGround.new()
	_check(soil.field == -1 and soil.material == null, "no ground before a field is known")
	for f in 6:
		soil.set_field(f, 1000.0)
		_check(soil.field == f and soil.material != null and soil.size == Vector2(1000, 1000) + Vector2.ONE * 2.0 * FieldGround.BEYOND_PX and soil.position == -Vector2.ONE * FieldGround.BEYOND_PX, "field %d has its ground tile, reaching past the edge" % f)
	soil.set_field(77, 1000.0)
	_check(soil.field == 5, "a field with no tile keeps the ground that was shown")
	soil.set_scale_px(0.1)
	_check(is_equal_approx(float((soil.material as ShaderMaterial).get_shader_parameter("detail")), FieldGround.MIN_DETAIL), "far out the ground fades toward its mean colour")
	soil.free()


## A strip's frames, fps and scale come from its .json next to it; a bad count falls back to 4.
## Heroes by look (HeroLooks, RealmLooks, HeroBatch): the pictures, the core's tables and the batch agree, and a
## look changes what is drawn and nothing else. That the hero shader draws what RealmLooks.bake composes is checked
## on a real renderer by tests/looks_check.gd (check_client.sh).
func _looks() -> void:
	var info: Dictionary = HeroLooks.info()
	_check(not info.is_empty(), "hero_looks.json is there")
	var counts: PackedInt32Array = RealmLooks.counts()
	var lay: PackedInt32Array = RealmLooks.layout()
	# The pictures were made for the core's choices: one more than the named ones (0 is shaven, bare, none).
	_check((info["hairs"] as Array).size() + 1 == counts[0] and (info["hair_colours"] as Array).size() == counts[1] and (info["faces"] as Array).size() + 1 == counts[3]
		and (info["cloaks"] as Array).size() + 1 == counts[4] and (info["dyes"] as Array).size() == counts[5], "the art has every hair, face, cloak and colour the core lets a hero choose")
	for race in FieldArt.RACES:
		_check(((info["skins"] as Dictionary).get(race, []) as Array).size() == counts[2], "%s has the core's %d skins" % [race, counts[2]])
	_check(int(info["rows"]) >= lay[11] + FieldArt.CLASSES.size(), "the head tiles have a row for every class's headgear")
	var hides: Array = info["gear_hides"]
	for c in FieldArt.CLASSES.size():
		_check(int(hides[c]) == lay[12 + c], "what the %s's headgear hides is the core's" % FieldArt.CLASSES[c])
	var pal: PackedByteArray = HeroLooks.palette()
	var worn: PackedInt32Array = RealmLooks.worn_layout()
	var pal_rows: int = worn[2] + worn[3] * worn[1]
	_check(pal.size() == lay[3] * pal_rows * 4, "the palette picture is %d tones by %d rows (the worn armour tiers past %d)" % [lay[3], pal_rows, worn[2]])
	# The armour she wears (13 Dec 2026): a knight in GILDED mail is not the knight in none; her colours stay hers.
	var plain: int = RealmLooks.own(0, 1)
	var gilded: int = RealmLooks.with_worn(plain, 5)
	_check(RealmLooks.worn(gilded) == 5 and RealmLooks.worn(RealmLooks.shown(0, 1, gilded)) == 5 and RealmLooks.with_worn(gilded, 0) == plain, "a look carries the worn tier")
	var a_img: Image = (HeroLooks.entry(1, 0, plain)["still"] as ImageTexture).get_image()
	var b_img: Image = (HeroLooks.entry(1, 0, gilded)["still"] as ImageTexture).get_image()
	var differ: int = 0
	for y in a_img.get_height():
		for x in a_img.get_width():
			if a_img.get_pixel(x, y) != b_img.get_pixel(x, y):
				differ += 1
	_check(differ > 60, "the knight's plate takes the GILDED finish: %d px differ" % differ)
	var tile := Vector2i(int(info["tile"][0]), int(info["tile"][1]))
	var ctile := Vector2i(int(info["cloak_tile"][0]), int(info["cloak_tile"][1]))
	for r in FieldArt.RACES.size():
		var p: Dictionary = HeroLooks.parts(r)
		_check(not p.is_empty() and p["heads_size"] == Vector2i(tile.x * int(info["buckets"]), tile.y * int(info["rows"])) and p["cloaks_size"] == Vector2i(ctile.x * int(info["cloak_buckets"]), ctile.y * (counts[4] - 1)),
			"%s's head and cloak tiles are whole" % FieldArt.RACES[r])
		for c in FieldArt.CLASSES.size():
			for strip in HeroLooks.FIGHT + [HeroLooks.IDLE]:
				var raw: Dictionary = HeroLooks.raw(c, r, strip)
				_check(not raw.is_empty() and (raw["marks"] as PackedInt32Array).size() == int(raw["frames"]) * 6, "%s %s has her %s strip and its marks" % [FieldArt.RACES[r], FieldArt.CLASSES[c], strip])
				if raw.is_empty():
					continue
				# Every head and cloak turn a frame names is a column of the tiles.
				var marks: PackedInt32Array = raw["marks"]
				var turns_ok: bool = true
				for f in int(raw["frames"]):
					turns_ok = turns_ok and marks[f * 6 + 2] >= 0 and marks[f * 6 + 2] < int(info["buckets"]) and marks[f * 6 + 5] >= 0 and marks[f * 6 + 5] < int(info["cloak_buckets"])
				_check(turns_ok, "%s %s's %s frames name turns the tiles have" % [FieldArt.RACES[r], FieldArt.CLASSES[c], strip])
	# A look is drawn: her own, another's, and a stored value from before looks.
	var own: Dictionary = FieldArt.hero_entry(1, 0)
	_check(own == FieldArt.hero_entry(1, 0, RealmLooks.own(0, 1)) and own == FieldArt.hero_entry(1, 0, 0x0203), "no look, her own look and a value from before looks are one picture, kept")
	var f: PackedInt32Array = RealmLooks.fields(0, 1, 0)
	_check(f.size() == 9 and RealmLooks.pack(f) == RealmLooks.own(0, 1), "a look is nine choices and packs back")
	var bad: PackedInt32Array = f.duplicate()
	bad[HeroLooks.HAIR_COLOUR] = counts[1]
	_check(RealmLooks.pack(bad) == -1, "a choice the tables do not hold makes no look")
	var seen: Dictionary = {}
	var base: PackedByteArray = (own["still"] as ImageTexture).get_image().get_data()
	for which in 9:
		var g: PackedInt32Array = f.duplicate()
		# Her helm off first, so hair and face show; then one choice changed.
		g[HeroLooks.BARE_HEAD] = 1
		if which != HeroLooks.BARE_HEAD:
			g[which] = (g[which] + 1) % maxi(counts[[0, 1, 2, 3, 0, 4, 5, 5, 5][which]], 2)
		if which == HeroLooks.CLOAK_COLOUR or which == HeroLooks.HAIR_COLOUR:
			g[HeroLooks.CLOAK] = 1
			g[HeroLooks.HAIR] = 2
		var e: Dictionary = FieldArt.hero_entry(1, 0, RealmLooks.pack(g))
		var px: PackedByteArray = (e["still"] as ImageTexture).get_image().get_data()
		_check(px.size() == base.size() and px != base, "changing choice %d changes her picture" % which)
		seen[px] = true
		_check((e["tex"] as Texture2D).get_size() == (own["tex"] as Texture2D).get_size() and int(e["anim"]) == 8 and e["art"] == "walk", "and nothing else about her entry")
	_check(seen.size() == 9, "nine choices, nine different pictures (%d)" % seen.size())
	_check(float(own["tall"]) > 24.0 and float(own["tall"]) < 40.0 and float(FieldArt.hero_entry(1, 2)["tall"]) < float(own["tall"]), "a hero's height is read off her picture (a dwarf is shorter)")
	_check(HeroLooks.has_gear(1, 0) and not HeroLooks.has_gear(4, 0) and not HeroLooks.has_gear(0, 3), "a knight has a helm, a priest and a novice go bare")
	_check(HeroLooks.names(HeroLooks.HAIR, 0).size() == counts[0] and HeroLooks.names(HeroLooks.SKIN, 3).size() == counts[2] and HeroLooks.names(HeroLooks.FIRST, 0).size() == counts[5]
		and HeroLooks.names(HeroLooks.HAIR, 0)[0] == "SHAVEN" and HeroLooks.names(HeroLooks.CLOAK, 0)[0] == "NONE", "every choice has its names for the builder")
	_check(HeroLooks.swatch(HeroLooks.SKIN, 3, 0).g > HeroLooks.swatch(HeroLooks.SKIN, 3, 0).r and HeroLooks.swatch(HeroLooks.SKIN, 0, 0).r > HeroLooks.swatch(HeroLooks.SKIN, 0, 0).g, "an orc's first skin is green, a human's is not")
	# The batch: one atlas, a row a strip in its table, a figure's sixteen floats with her look in the colour.
	var holder := Node.new()
	var hb := HeroBatch.new(holder, 2)
	_check(hb.heroes == FieldArt.CLASSES.size() * FieldArt.RACES.size() and hb.strips_a_hero == HeroLooks.strip_names().size() and holder.get_child_count() == 4, "the heroes' batch has its figures and its shadows")
	_check(hb.atlas_size.x <= RealmBatch.ATLAS_SIDE_MAX and hb.atlas_size.y <= RealmBatch.ATLAS_SIDE_MAX, "the heroes' atlas is %s" % hb.atlas_size)
	var look: int = RealmLooks.varied(1, 2, 9)
	var fig: PackedFloat32Array = HeroBatch.figure(Vector2(10, 20), 2, 1, look, true, 3, 0, 0, 1)
	var back: int = roundi(fig[8] * 1024.0) | (roundi(fig[9] * 1024.0) << 10) | ((roundi(fig[10] * 1024.0) & 255) << 20)
	_check(fig.size() == 16 and (back | (1 << 31)) == look and roundi(fig[10] * 1024.0) >> 8 == 1 and fig[0] == -1.0 and int(fig[14]) == 2 * FieldArt.RACES.size() + 1, "a figure carries her look and the hurt flag in its colour")
	hb.fill(fig)
	hb.set_blend(0.5)
	_check(hb.count == 1, "the batch takes the link's buffer")
	holder.free()
	# The townsfolk each have a look of their own, the same every time.
	var folk: Dictionary = {}
	for i in TownFolk.count():
		folk[TownFolk.look_of(i)] = true
		_check(TownFolk.look_of(i) == TownFolk.look_of(i) and RealmLooks.shown(TownFolk.race_of(i), TownFolk.class_of(i), TownFolk.look_of(i)) == TownFolk.look_of(i), "walker %d has a look a hero can wear" % i)
	_check(folk.size() >= mini(TownFolk.count(), 4), "the townsfolk are not copies of one figure")


func _sidecar() -> void:
	var dir: String = OS.get_temp_dir().path_join("field_test_sidecar")
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir.path_join("hero_x_y_walk.json"), FileAccess.WRITE)
	f.store_string('{"frames":8,"fps":16,"scale":0.25}')
	f.close()
	var p: Dictionary = FieldArt.walk_params("hero_x_y", dir, 320)
	_check(int(p["anim"]) == 8 and is_equal_approx(float(p["fps"]), 16.0) and is_equal_approx(float(p["scale"]), 0.25), "sidecar sets 8 frames, 16 fps, scale 0.25")
	_check(int(FieldArt.walk_params("hero_x_y", dir, 322)["anim"]) == 4, "a frame count that does not divide the width falls back to 4")
	var d: Dictionary = FieldArt.walk_params("hero_none", dir, 168)
	_check(int(d["anim"]) == 4 and is_equal_approx(float(d["scale"]), 0.5), "no sidecar: 4 frames at 0.5")
	DirAccess.remove_absolute(dir.path_join("hero_x_y_walk.json"))
	DirAccess.remove_absolute(dir)
	# Two strips of different frame counts share one atlas.
	var img := Image.create(80, 10, false, Image.FORMAT_RGBA8)
	var holder := Node.new()
	var mixed: Array[Dictionary] = [
		{"tex": ImageTexture.create_from_image(img), "anim": 4, "fps": 8.0, "scale": 0.5, "art": "walk"},
		{"tex": ImageTexture.create_from_image(img), "anim": 8, "fps": 16.0, "scale": 0.25, "art": "walk", "hover": 10.0}]
	var b := RealmBatch.new(holder, mixed, 1)
	_check(b.strip_info(0).x == 4.0 and b.strip_info(1).x == 8.0 and b.strip_info(0).z == 8.0 and b.strip_info(1).z == 16.0, "one batch holds strips of 4 and 8 frames with their own fps")
	_check(b.strip_info(0).w == 0.0 and b.strip_info(1).w == 10.0, "a floating kind's hover reaches the shader")
	_check(float(FieldArt.entry_for("enemy_carrion_crow").get("hover", 0.0)) > 0.0 and float(FieldArt.entry_for("enemy_plague_rat").get("hover", 1.0)) == 0.0, "the crow's sidecar says it floats, the rat's does not")
	var shadow_info: PackedVector4Array = b.shadow_material.get_shader_parameter("info") if b.shadow_material != null else PackedVector4Array()
	_check(b.shadow_material != null and b._shadows.size() == 2 and shadow_info.size() > 1 and shadow_info[1].w == 10.0 and holder.get_child_count() == 4, "a batch with a floating kind sets up its blob shadow")
	holder.free()
	var flat: Array[Dictionary] = [{"tex": ImageTexture.create_from_image(img), "anim": 4, "fps": 8.0, "scale": 0.5, "art": "walk"}]
	var holder_flat := Node.new()
	var bf := RealmBatch.new(holder_flat, flat, 1)
	_check(bf.shadow_material != null and bf._shadows.size() == 2 and holder_flat.get_child_count() == 4, "a batch with no floating kind still has its blob layer (contact shadows)")
	holder_flat.free()
	# With strips: entry 0 has a die strip of 2 frames, entry 1 none; they sit after the main entries (2 + 3 * kind + 2 for die).
	var with_die: Array[Dictionary] = [
		{"tex": ImageTexture.create_from_image(img), "anim": 4, "fps": 8.0, "scale": 0.5, "art": "walk", "die": ImageTexture.create_from_image(img), "die_n": 2},
		{"tex": ImageTexture.create_from_image(img), "anim": 8, "fps": 16.0, "scale": 0.25, "art": "walk"}]
	var holder2 := Node.new()
	var bs := RealmBatch.new(holder2, with_die, 1, false, true)
	_check(int(bs.material.get_shader_parameter("extra_base")) == 2, "extra strips start after the main entries")
	_check(bs.strip_info(2 + 2).x == 2.0 and bs.strip_rect(2 + 2).z == 40.0 and bs.strip_rect(2 + 0).z == 0.0 and bs.strip_rect(2 + 3 + 2).z == 0.0, "a die strip is packed for the kind that has one, none for the rest")
	holder2.free()
	_atlas()


## The atlas the game really builds: the monster kinds and the bosses with their atk, hit and die strips (as
## realm_client.gd makes the monsters' batch), and the 24 heroes. A side over the limit is a texture some graphics
## drivers refuse, and then every monster is a black box (the 5,506 x 16,789 px atlas of Dec 2026): new art that no
## longer fits fails here, not on a player's screen. The monsters' atlas is pages of PAGE_SIDE (more art adds pages);
## its line says how full the pages are and how many more kinds of a typical size fit before another page is needed.
func _real_atlas() -> void:
	var kinds: Array[Dictionary] = FieldArt.monster_entries()
	var monsters: Array[Dictionary] = kinds.duplicate()
	monsters.append_array(FieldArt.boss_entries(kinds))
	var mons: Array[Dictionary] = RealmBatch.atlas_strips(monsters, true)
	var msizes: Array[Vector2i] = RealmBatch.atlas_sizes(mons)
	var mframes: Array[int] = RealmBatch.atlas_frames(mons)
	var paged: Dictionary = RealmBatch.best_paged_layout(msizes, mframes)
	var page: Vector2i = paged["size"]
	var pat: Array[Vector2i] = []
	pat.assign(paged["at"])
	var ppage: PackedInt32Array = paged["page"]
	var pcols: PackedInt32Array = paged["cols"]
	var pinside: bool = true
	var poverlaps: int = 0
	var blocks: Array[Rect2i] = []
	for i in msizes.size():
		var f: int = mframes[i]
		var fw: int = msizes[i].x / f
		var block := Rect2i(pat[i], Vector2i(pcols[i] * fw, ((f + pcols[i] - 1) / pcols[i]) * msizes[i].y))
		blocks.append(block)
		if msizes[i] == Vector2i.ZERO:
			continue
		pinside = pinside and Rect2i(Vector2i.ZERO, page).encloses(block) and ppage[i] >= 0 and ppage[i] < int(paged["pages"])
		for j in i:
			if msizes[j] != Vector2i.ZERO and ppage[j] == ppage[i] and blocks[j].intersects(block):
				poverlaps += 1
	_check(bool(paged["fits"]) and page.x <= RealmBatch.PAGE_SIDE and page.y <= RealmBatch.PAGE_SIDE, "the monsters' atlas pages are %s, within %d px a side" % [page, RealmBatch.PAGE_SIDE])
	_check(pinside and poverlaps == 0, "every real monster strip lies inside its page, none overlapping (%d overlaps)" % poverlaps)
	_check(kinds.size() + FieldArt.BOSS_ART < RealmBatch.STATE_STEP, "the kinds and bosses (%d) stay under STATE_STEP" % (kinds.size() + FieldArt.BOSS_ART))
	# Room: copies of a typical kind's four strips (the median kind by texels) added until another page is needed.
	var by_size: Array[int] = []
	for k in kinds.size():
		by_size.append(k)
	var kind_texels := func(k: int) -> int:
		var t: int = msizes[k].x * msizes[k].y
		for x in 3:
			var j: int = monsters.size() + 3 * k + x
			t += msizes[j].x * msizes[j].y
		return t
	by_size.sort_custom(func(x: int, y: int) -> bool: return kind_texels.call(x) < kind_texels.call(y))
	var mid: int = by_size[by_size.size() / 2]
	var more: int = 0
	var grown_sizes: Array[Vector2i] = msizes.duplicate()
	var grown_frames: Array[int] = mframes.duplicate()
	while more < 500:
		for j in [mid, monsters.size() + 3 * mid, monsters.size() + 3 * mid + 1, monsters.size() + 3 * mid + 2]:
			grown_sizes.append(msizes[j])
			grown_frames.append(mframes[j])
		var grown: Dictionary = RealmBatch.paged_layout(grown_sizes, grown_frames, RealmBatch.PAGE_SIDE, page.y)
		if int(grown["pages"]) > int(paged["pages"]) or (grown["size"] as Vector2i).y > page.y:
			break
		more += 1
	var area: int = int(paged["pages"]) * page.x * page.y
	print("ATLAS monsters strips=%d pages=%d page=%dx%d page_limit=%d filled=%d%% more_kinds_before_a_new_page=%d (typical kind %d texels) kinds_and_bosses=%d of %d" % [msizes.size(), int(paged["pages"]), page.x, page.y, RealmBatch.PAGE_SIDE, int(paged["used"]) * 100 / area, more, kind_texels.call(mid), kinds.size() + FieldArt.BOSS_ART, RealmBatch.STATE_STEP])
	# The heroes' atlas (HeroBatch): one texture, its strips' places in a texture, not in the shader's table.
	var all: Array[Dictionary] = HeroBatch.pictures()
	var sizes: Array[Vector2i] = HeroBatch.sizes_of(all)
	var lay: Dictionary = RealmBatch.layout(sizes)
	var size: Vector2i = lay["size"]
	var at: Array[Vector2i] = []
	at.assign(lay["at"])
	var texels: int = 0
	var inside: bool = true
	var bounds := Rect2i(Vector2i.ZERO, size)
	for i in sizes.size():
		texels += sizes[i].x * sizes[i].y
		inside = inside and (sizes[i] == Vector2i.ZERO or bounds.encloses(Rect2i(at[i], sizes[i])))
	_check(bool(lay["fits"]) and size.x <= RealmBatch.ATLAS_SIDE_MAX and size.y <= RealmBatch.ATLAS_SIDE_MAX, "the heroes' real atlas is %d x %d px (%d strips), over %d px a side: page it or cut the art" % [size.x, size.y, sizes.size(), RealmBatch.ATLAS_SIDE_MAX])
	_check(inside, "every real hero strip lies inside the atlas")
	print("ATLAS heroes strips=%d size=%dx%d limit=%d filled=%d%% room_left=%d%%" % [sizes.size(), size.x, size.y, RealmBatch.ATLAS_SIDE_MAX, texels * 100 / (size.x * size.y), 100 - texels * 100 / (RealmBatch.ATLAS_SIDE_MAX * RealmBatch.ATLAS_SIDE_MAX)])
	# The limit itself: 21 of the widest boss strips (5,504 x 376, a shelf each) are 7,938 px tall and fit, 22 do not.
	var heavy: Array[Vector2i] = []
	for i in 21:
		heavy.append(Vector2i(5504, 376))
	_check(bool(RealmBatch.layout(heavy)["fits"]), "21 of the widest boss strips fit: %s" % RealmBatch.layout(heavy)["size"])
	heavy.append(Vector2i(5504, 376))
	_check(not bool(RealmBatch.layout(heavy)["fits"]), "an atlas past the limit says it does not fit: %s" % RealmBatch.layout(heavy)["size"])
	_paged()


## The pages: a boss strip wider than a page wraps into rows of whole frames; more strips than a page holds open a
## second page; a frame bigger than a page does not fit.
func _paged() -> void:
	var wide: Dictionary = RealmBatch.paged_layout([Vector2i(5504, 376)] as Array[Vector2i], [8] as Array[int])
	_check(bool(wide["fits"]) and (wide["cols"] as PackedInt32Array)[0] == 4 and wide["size"] == Vector2i(4 * 688 + 2, 2 * 376 + 2), "an 8-frame strip of 5,504 px wraps into two rows of 4 frames: %s" % wide["size"])
	var many: Array[Vector2i] = []
	var frames: Array[int] = []
	for i in 30:
		many.append(Vector2i(4000, 300))
		frames.append(8)
	var two: Dictionary = RealmBatch.paged_layout(many, frames)
	var pg: PackedInt32Array = two["page"]
	_check(bool(two["fits"]) and int(two["pages"]) == 3 and pg[0] == 0 and pg[29] == 2, "30 strips of 4,000 x 300 take three 4,096 px pages: %d" % int(two["pages"]))
	var huge: Dictionary = RealmBatch.paged_layout([Vector2i(5000, 10)] as Array[Vector2i], [1] as Array[int])
	_check(not bool(huge["fits"]), "a single frame wider than a page does not fit")
	var gaps: Dictionary = RealmBatch.paged_layout([Vector2i(30, 20), Vector2i.ZERO, Vector2i(30, 20)] as Array[Vector2i], [1, 1, 1] as Array[int])
	_check(gaps["size"] == Vector2i(64, 22) and int(gaps["pages"]) == 1, "a missing strip takes no room on a page: %s" % gaps["size"])


## The atlas is shelves: 42 strips of 8 frames of 150 x 93 fit in one texture, every rect inside it, none overlapping.
func _atlas() -> void:
	_real_atlas()
	var sizes: Array[Vector2i] = []
	for i in 42:
		sizes.append(Vector2i(8 * 150, 93))
	var lay: Dictionary = RealmBatch.layout(sizes)
	var size: Vector2i = lay["size"]
	var at: Array[Vector2i] = []
	at.assign(lay["at"])
	_check(at.size() == 42, "a place for every strip")
	_check(bool(lay["fits"]) and size.x <= RealmBatch.ATLAS_SIDE_MAX and size.y <= RealmBatch.ATLAS_SIDE_MAX, "42 strips of 8 x 150 x 93 fit the texture limit: %s" % size)
	var bounds := Rect2i(Vector2i.ZERO, size)
	var ok_inside: bool = true
	var overlaps: int = 0
	for i in at.size():
		var r := Rect2i(at[i], sizes[i])
		if not bounds.encloses(r):
			ok_inside = false
		for j in range(i + 1, at.size()):
			if r.intersects(Rect2i(at[j], sizes[j])):
				overlaps += 1
	_check(ok_inside, "every strip lies inside the atlas")
	_check(overlaps == 0, "no two strips overlap, got %d" % overlaps)
	# A strip wider than the limit gets a shelf of its own and the atlas does not fit; stills pack side by side as before.
	var odd_sizes: Array[Vector2i] = [Vector2i(30, 20), Vector2i(5000, 10), Vector2i(30, 20)]
	var odd: Dictionary = RealmBatch.layout(odd_sizes, 4096)
	var odd_at: Array[Vector2i] = []
	odd_at.assign(odd["at"])
	_check(odd_at[1].y > odd_at[0].y and odd_at[2].y == odd_at[0].y, "a strip wider than the limit stands on its own shelf")
	_check(not bool(odd["fits"]) and bool(RealmBatch.layout(odd_sizes, 5002)["fits"]), "an atlas with a strip wider than the limit does not fit")
	var gaps: Array[Vector2i] = [Vector2i(30, 20), Vector2i.ZERO, Vector2i(30, 20)]
	_check(RealmBatch.layout(gaps)["size"] == Vector2i(64, 22), "a missing strip takes no room: %s" % RealmBatch.layout(gaps)["size"])
	var still_sizes: Array[Vector2i] = [Vector2i(20, 24), Vector2i(26, 28)]
	var stills: Dictionary = RealmBatch.layout(still_sizes)
	var still_size: Vector2i = stills["size"]
	_check(still_size == Vector2i(20 + 26 + 4, 30), "stills sit in one shelf, 1 px apart: %s" % still_size)
	# A batch of all 42 builds with the monsters' settings and keeps each strip's frame count.
	var img := Image.create(8 * 150, 93, false, Image.FORMAT_RGBA8)
	var entries: Array[Dictionary] = []
	for i in 42:
		entries.append({"tex": ImageTexture.create_from_image(img), "anim": 8, "fps": 12.0, "scale": 0.4667, "art": "walk"})
	var holder := Node.new()
	var b := RealmBatch.new(holder, entries, 1, false)
	# Two vec4 arrays of MAX_FRAMES (the bars' and shadows' tables), the veils and a few scalars: a uniform block is
	# promised only 16 KB. The figures' own table is a texture.
	_check(RealmBatch.MAX_FRAMES * 16 * 2 + RealmBatch.VEILS * 16 + 256 <= 16384, "the bars' uniforms fit a 16 KB block")
	_check(b.strip_info(41).x == 8.0 and b.strip_rect(41).z == 150.0 and b.strip_rect(41).w == 93.0, "the last of 42 strips keeps 8 frames of 150 x 93")
	_check(float(b.material.get_shader_parameter("bob_stills")) == 0.0, "the monsters' batch does not bob stills")
	holder.free()


func _anim() -> void:
	var A := FieldAnim
	_check(A.state_of(true, 0.05, 9.0, true) == A.HIT, "a fresh hit is the hit state")
	_check(A.state_of(true, 9.0, 0.1, true) == A.ATTACK, "a fresh attack is the attack state")
	_check(A.state_of(true, 9.0, 9.0, true) == A.WALK and A.state_of(true, 9.0, 9.0, false) == A.IDLE, "walk or idle")
	_check(A.state_of(false, 0.0, 0.0, true) == A.DIE, "death wins")
	_check(A.tint(A.HIT, false, 0.0, Color.WHITE).r > 1.0, "a hit with no strip flashes white")
	_check(A.tint(A.HIT, true, 0.0, Color.WHITE) == Color.WHITE, "a hit with a strip does not flash")
	_check(A.tint(A.DIE, false, 9.0, Color(0.5, 0.5, 0.5, 0.4)).a < 0.5, "a death fades to the dead colour")
	_check(A.tilt(A.DIE, false, 9.0, false) > 0.5 and A.tilt(A.DIE, false, 9.0, true) < -0.5, "a death tilts, mirrored with the flip")
	_check(A.tilt(A.DIE, true, 9.0, false) == 0.0 and A.tilt(A.WALK, false, 9.0, false) == 0.0, "no tilt with a strip or alive")
	_check(A.frame_at(0.0, 0.3, 3) == 0 and A.frame_at(0.2, 0.3, 3) == 2 and A.frame_at(5.0, 0.3, 3) == 2, "frames run then hold")
	_check(A.strip_for({"atk": null}, A.ATTACK) == null and A.strip_for({}, A.DIE) == null, "a missing strip falls back")
	# The hero layer draws with the fallbacks: a hit hero flashes, a dead one fades and tilts.
	var layer := RealmLayer.new()
	layer.is_ground = false
	var with_strips: Dictionary = FieldArt.hero_entry(1, 1)
	var now: float = Time.get_ticks_msec() / 1000.0
	layer.hero_entry = with_strips
	layer.hit_at = now
	layer._draw_hero()
	_check(layer.last_state == A.HIT and layer.last_tint == Color.WHITE, "a hit hero with a hit strip draws it, no flash")
	var bare: Dictionary = with_strips.duplicate()
	for k in ["atk", "hit", "die", "atk_n", "hit_n", "die_n"]:
		bare.erase(k)
	layer.hero_entry = bare
	layer.hit_at = now
	layer._draw_hero()
	_check(layer.last_state == A.HIT and layer.last_tint.r > 1.0, "a hit hero with no strip draws with the flash")
	layer.hit_at = -100.0
	layer.hero_alive = false
	layer.died_at = -100.0
	layer._draw_hero()
	_check(layer.last_state == A.DIE and layer.last_tint.a < 0.5, "a dead hero draws faded")
	layer.free()


func _sound() -> void:
	var s := FieldSound.new()
	s.muted = true
	for _i in 100:
		s.hook("kill")
	_check(int(s.played.get("kill", 0)) == 1, "a hundred kills in one instant make one bleep")
	s.hook("bless")
	s.hook("nonsense")
	_check(int(s.played.get("bless", 0)) == 1 and not s.played.has("nonsense"), "known hooks play, unknown ones do not")
	var ev := PackedInt32Array([FieldFx.EV_SHRINE, 3, 5, 0, 0, 10, 10, 0, FieldFx.EV_DOWN, 4, 0, 0, 0, 10, 10, 0, FieldFx.EV_BANK, 9, 40, 1, 0, 0, 0, 0])
	s.from_events(ev, 3)
	_check(int(s.played.get("ally_down", 0)) == 1 and not s.played.has("down"), "an ally's fall makes the ally's bleep, not her own")
	_check(int(s.played.get("bless", 0)) == 1, "the shrine's bleep is rate limited")
	_check(not s.played.has("bank"), "another hero's bank is silent")
	# Monster attacks from the shot rows: a bolt loosed near her spits, one far off does not, a circle landing splats.
	s.listener = Vector2(100, 100)
	s.from_rows(PackedFloat32Array([FieldFx.FX_SHOT, 2000, 2000, 0, 30, 5, 0, 0]), 1)
	_check(not s.played.has("mon_shot"), "a shot far off is silent")
	s.from_rows(PackedFloat32Array([FieldFx.FX_SHOT, 150, 100, 0, 30, 5, 0, 0]), 2)
	_check(int(s.played.get("mon_shot", 0)) == 1, "a shot loosed near her spits")
	s.from_rows(PackedFloat32Array([FieldFx.FX_SHOT, 160, 100, 0, 29, 5, 0, 0]), 2)
	_check(int(s.played.get("mon_shot", 0)) == 1, "the same tick is read once")
	s.from_rows(PackedFloat32Array([FieldFx.FX_SHOT, 120, 110, 40, 1, 0, 0, 0]), 3)
	_check(int(s.played.get("mon_splat", 0)) == 1, "a circle landing near her splats")
	# The night kinds call as they come into view (RealmLink.night_seen: werewolves, ghosts, vampires drawn alive).
	_check(RealmLink.kind_info(42).get("name", "") == "werewolf" and RealmLink.kind_info(44).get("name", "") == "vampire",
		"the night kinds are the core's last three, in the order of the hooks")
	s.from_night(PackedInt32Array([0, 0, 0]))
	_check(not s.played.has("night_howl") and not s.played.has("night_moan") and not s.played.has("night_hiss"), "none in view, no call")
	s.from_night(PackedInt32Array([2, 0, 0]))
	_check(int(s.played.get("night_howl", 0)) == 1 and not s.played.has("night_moan"), "werewolves come into view: a howl")
	s.from_night(PackedInt32Array([1, 3, 0]))
	_check(int(s.played.get("night_howl", 0)) == 1 and int(s.played.get("night_moan", 0)) == 1, "still in view they do not call again; the ghosts that came do")
	s.from_night(PackedInt32Array([0, 3, 1]))
	s.from_night(PackedInt32Array([2, 3, 1]))
	_check(int(s.played.get("night_howl", 0)) == 1 and int(s.played.get("night_hiss", 0)) == 1, "a second pack soon after the first is not announced again; the vampire hisses")
	for h in FieldSound.NIGHT_HOOKS:
		_check(FieldSound.HOOKS.has(h) and Sfx.GROUPS.has(String(FieldSound.HOOKS[h][0])) and float(FieldSound.HOOKS[h][1]) >= 5.0, "%s is a sound with a long rest" % h)
	s.free()


## The feel (FieldFeel): the hit-stop's asks and ration, the runs' climbing pitch, her kill streak's marks, the
## damage numbers' crits and grouping.
func _feel() -> void:
	var f := FieldFeel.new()
	# A boss slain anywhere, an elite she is credited with, twenty of her kills, a crit that killed.
	var boss := PackedInt32Array([FieldFx.EV_KILL, -1, 3, 9, FieldFeel.BOSS_FLAG, 0, 0, 0])
	var elite := PackedInt32Array([FieldFx.EV_KILL, -1, 3, 9, FieldFx.ELITE, 0, 0, 1])
	var not_hers := PackedInt32Array([FieldFx.EV_KILL, -1, 3, 9, FieldFx.ELITE, 0, 0, 0])
	_check(is_equal_approx(FieldFeel.stop_of_events(boss), FieldFeel.STOP_BOSS_S), "a boss slain stops the field")
	_check(is_equal_approx(FieldFeel.stop_of_events(elite), FieldFeel.STOP_BIG_S), "an elite she is credited with stops it")
	_check(FieldFeel.stop_of_events(not_hers) == 0.0, "another's elite does not")
	var crowd := PackedInt32Array()
	for i in FieldFeel.CROWD_KILLS:
		crowd.append_array(PackedInt32Array([FieldFx.EV_KILL, -1, 3, 1, 0, i, 0, 1]))
	_check(is_equal_approx(FieldFeel.stop_of_events(crowd), FieldFeel.STOP_CROWD_S), "twenty of her kills in a tick stop it")
	_check(FieldFeel.stop_of_events(crowd.slice(0, FieldFx.EV_STRIDE * 3)) == 0.0, "three plain kills do not")
	_check(is_equal_approx(FieldFeel.stop_of_damage(PackedInt32Array([1, 1, 40, 12])), FieldFeel.STOP_CRIT_S), "her crit that killed stops it")
	_check(FieldFeel.stop_of_damage(PackedInt32Array([1, 1, 40, 8, 1, 1, 40, 4])) == 0.0, "a crit that did not kill, or a plain kill, does not")
	# The ration: one stop, none inside the gap, and a horde asking every tick for ten seconds stops the field for
	# no more than the budget plus its refill.
	_check(f.ask_stop(10.0, FieldFeel.STOP_BIG_S) and f.stopped(10.03) and not f.stopped(10.08), "a stop holds for its length")
	_check(not f.ask_stop(10.1, FieldFeel.STOP_BIG_S), "none again inside the gap")
	_check(f.ask_stop(10.02, FieldFeel.STOP_BOSS_S) and f.stopped(10.15), "a longer stop asked during one stretches it")
	var g := FieldFeel.new()
	var held: float = 0.0
	var t: float = 0.0
	while t < 10.0:
		if g.ask_stop(t, FieldFeel.STOP_CRIT_S):
			held += FieldFeel.STOP_CRIT_S
		t += 0.05
	_check(held <= FieldFeel.STOP_BUDGET_S + 10.0 * FieldFeel.STOP_SHARE + 0.001, "a horde never freezes the field: %.2f s of 10" % held)
	_check(g.stops >= 3 and g.refused > 50, "it still stops now and then (%d granted, %d refused)" % [g.stops, g.refused])
	# Runs: each quick play a step higher, a pause starts low again, the top holds.
	_check(f.run_step("kill_tick", 1.0, 0.5) == 0 and f.run_step("kill_tick", 1.3, 0.5) == 1 and f.run_step("kill_tick", 1.6, 0.5) == 2, "a quick run climbs")
	_check(f.run_step("kill_tick", 2.5, 0.5) == 0, "a pause starts it again")
	_check(FieldFeel.pitch_of(0) == 1.0 and FieldFeel.pitch_of(1) > 1.0 and is_equal_approx(FieldFeel.pitch_of(99), 4.0), "the root, a step up, two octaves at the top")
	var s := FieldSound.new()
	s.muted = true
	s.hook("melee")
	var p0: float = float(s.pitched["melee"])
	s._last["melee"] = -1000.0
	s.hook("melee")
	_check(float(s.pitched["melee"]) > p0, "a second blow soon after is heard higher")
	_check(FieldSound.RUNS.has("pickup") and FieldSound.HOOKS.has("pickup") and Sfx.GROUPS.has("pickup"), "coin picked up is a run")
	for h in ["kill_tick", "streak", "found_magic", "found_epic", "found_prismatic"]:
		_check(FieldSound.HOOKS.has(h) and Sfx.GROUPS.has(String(FieldSound.HOOKS[h][0])), "%s is a sound" % h)
	# Her kill streak: credited kills only, marks crossed once, a pause ends it.
	var mine := PackedInt32Array()
	for i in 30:
		mine.append_array(PackedInt32Array([FieldFx.EV_KILL, -1, 3, 1, 0, i, 0, 1 if i < 26 else 0]))
	_check(FieldFeel.mine_of(mine) == 26, "her credited kills are counted, another's not")
	_check(f.add_kills(24, 1.0) == 0 and f.add_kills(2, 1.5) == 25 and f.add_kills(10, 2.0) == 0, "25 is a mark, crossed once")
	_check(f.add_kills(70, 3.0) == 100, "a big tick crossing two marks says the higher")
	_check(f.add_kills(30, 9.0) == 25 and f.streak == 30, "a pause starts a new streak")
	s.from_events(mine, 5)
	_check(s.streak_mark == 25 and int(s.played.get("streak", 0)) == 1, "the sound marks her streak's 25")
	s.free()
	# Damage numbers: plain ones in a cell are summed, crits, kills and the big ones stand alone.
	var rows := PackedInt32Array([100, 100, 5, 0, 104, 102, 7, 0, 300, 100, 9, 0, 101, 101, 30, 8, 102, 99, 11, 4, 103, 100, 4, 1])
	var grouped: Array[PackedInt32Array] = FieldFx.group_damage(rows)
	_check(grouped.size() == 5 and grouped[0][2] == 12, "two plain numbers in a cell become one of 12, the rest stand: %s" % str(grouped))
	var fx := FieldFx.new()
	fx.damage(rows)
	var crit_word: String = ""
	for it in fx._items:
		if float(it["b"]) > 0.0:
			crit_word = String(it["c"])
	_check(crit_word == "30!", "her crit is marked: %s" % crit_word)
	var before: int = fx._items.size()
	fx.damage(PackedInt32Array([101, 103, 6, 0]))
	_check(fx._items.size() == before and String(fx._items[0]["c"]) == "18", "a plain number landing on a fresh one adds to it")
	var flood := PackedInt32Array()
	for i in 200:
		flood.append_array(PackedInt32Array([i * 40, 2000, 3, 0]))
	fx.damage(flood)
	_check(fx._items.size() <= FieldFx.DMG_LIVE_MAX + 6, "a horde's numbers are capped: %d" % fx._items.size())
	fx.damage(PackedInt32Array([5000, 5000, 99, 8]))
	_check(String(fx._items[fx._items.size() - 1]["c"]) == "99!", "a crit shows past the cap")
	fx.free()


## The bestiary (Bestiary): the gateway's word, her field's credited kills on top, every kind of the table listed
## with a picture and its pages opening at 1, 10, 100 and 1000.
func _bestiary() -> void:
	Bestiary.take(7, [[0, 9], [5, 99], [3, 1000]])
	_check(Bestiary.kills(0) == 9 and Bestiary.kills(1) == 0 and Bestiary.hero == 7, "the gateway's word is taken")
	var ev := PackedInt32Array([FieldFx.EV_KILL, -1, 0, 1, 0, 0, 0, 1, FieldFx.EV_KILL, -1, 5, 1, 0, 0, 0, 1, FieldFx.EV_KILL, -1, 1, 1, 0, 0, 0, 0, FieldFx.EV_SHRINE, 3, 0, 0, 0, 0, 0, 1])
	_check(Bestiary.count_events(ev) == 2, "her credited kills are counted, another's and other events not")
	_check(Bestiary.kills(0) == 10 and Bestiary.kills(5) == 100 and Bestiary.kills(1) == 0, "on top of the gateway's word")
	_check(Array(Bestiary.slain()) == [0, 3, 5] and Bestiary.total() == 1110, "the slain kinds in the table's order")
	_check(Bestiary.pages(1, 0).is_empty() and Bestiary.pages(1, 1).size() == 1, "nothing known before the first kill, its home after")
	_check(Bestiary.pages(0, 10).size() == 2 and Bestiary.pages(5, 100).size() == 3 and Bestiary.pages(3, 1000).size() == 4, "pages open at 10, 100 and 1000")
	_check(Bestiary.next_page(0) == 1 and Bestiary.next_page(10) == 100 and Bestiary.next_page(5000) == 0, "the next page")
	var every_kind_ok: bool = true
	for k in RealmLink.kind_count():
		var all: Array = Bestiary.pages(k, Bestiary.PAGE_LORE)
		var pic: Array = Bestiary.picture(k)
		if all.size() != 4 or (all[1][1] as Array).is_empty() or pic[0] == null or (pic[1] as Rect2).size.x < 2.0 or Bestiary.lore_of(k).is_empty():
			every_kind_ok = false
	_check(every_kind_ok, "every kind of the table has a picture, its ways and an old word")
	var own: int = 0
	for k in RealmLink.kind_count():
		if Bestiary.LORE.has(String(RealmLink.kind_info(k)["name"])):
			own += 1
	_check(own == RealmLink.kind_count() or own >= 45, "every kind of today's table has its own old word (%d)" % own)
	_check(bool(RealmLink.kind_info(RealmLink.kind_count() - 1).get("night", false)) or RealmLink.kind_count() > 45, "the night kinds say so")
	_check(BestiaryPanel._short(999) == "999" and BestiaryPanel._short(1234) == "1.2K" and BestiaryPanel._short(34567) == "34K", "counts fit a cell")
	Bestiary.take(8, [])
	_check(Bestiary.slain().is_empty() and Bestiary.session.is_empty(), "another hero's word replaces it all")


func _music() -> void:
	var m := Music.new()
	m.silent = true
	m._ready()
	var missing: PackedStringArray = []
	for f in Music.files():
		if m._streams.get(f) == null:
			missing.append(f)
	_check(missing.is_empty(), "every listed music file loads, missing: %s" % ", ".join(missing))
	if missing.is_empty():
		_check((m._streams["hh_field"] as AudioStreamOggVorbis).loop and not (m._streams["hh_death"] as AudioStreamOggVorbis).loop, "the tracks loop, the death sting plays once")
	_check(m.switch_to("town") and m.current == "town", "a known track is taken")
	_check(not m.switch_to("town") and int(m.asked.get("town", 0)) == 1, "asking for the playing track changes nothing")
	_check(not m.switch_to("nonsense") and m.current == "town", "an unknown track is refused")
	m.switch_to("field")
	m.switch_to("boss")
	m.switch_to("field")
	_check(m._tracks[m._live] == "field" and m._tracks[1 - m._live] == "boss", "a track asked for again while it fades out comes back on its own player")
	m.switch_to("boss")
	for _i in 40:
		m._process(0.1)
	_check(is_equal_approx(m._gain[m._live], 1.0) and is_zero_approx(m._gain[1 - m._live]) and m._tracks[m._live] == "boss", "a crossfade ends on the new track alone")
	_check(not m._players[0].playing and not m._players[1].playing, "silent: nothing plays")
	_check(m.play_sting("death") and not m.play_sting("nonsense") and int(m.asked.get("death", 0)) == 1, "the death sting is known, an unknown one is refused")
	m.free()


## The bfxr sounds of the monsters' attacks (tools/sfx/bfxr_sfx.mjs): every volley stage has its own, they share a
## voice cap so a horde leaves room for her, they fade with distance, and her crits crunch.
func _horde_sound() -> void:
	_check(FieldSound.SPELL_HOOKS[FieldVolleys.BOMB] == "bomb_toss" and FieldSound.SPELL_HOOKS[FieldVolleys.WISP] == "wisp_fly"
		and FieldSound.SPELL_HOOKS[FieldVolleys.FLINE] == "ground_fire", "a bomb lobbed, a wisp flying and a fire line each have their own sound")
	for g in Sfx.HORDE:
		_check(Sfx.GROUPS.has(g), "the horde group %s is a sound" % g)
	for old in ["arrow_loose_1", "bomb_boom_1", "fire_roar_1", "level_up"]:
		_check(not Sfx.files().has(old), "%s was replaced by its bfxr sound" % old)
	var x := Sfx.new()
	x.silent = true
	x._ready()
	var groups: Array[String] = Sfx.HORDE
	for i in 60:
		x.request(groups[i % groups.size()], 0.0, 2000.0)
	_check(x.horde_busy(2000.0) <= Sfx.HORDE_VOICES, "sixty monster attacks at once take at most %d voices, got %d" % [Sfx.HORDE_VOICES, x.horde_busy(2000.0)])
	_check(x.request("hit", 0.0, 2000.0) and x.request("crit_hit", 0.0, 2000.0), "her own blow and crit still sound under a horde")
	x.free()
	_check(FieldSound.attack_gain(0.0) == 0.0 and is_equal_approx(FieldSound.attack_gain(FieldSound.ATTACK_PX), FieldSound.ATTACK_FAR_DB)
		and FieldSound.attack_gain(100.0) > FieldSound.attack_gain(300.0), "a far attack is quieter than a near one")
	var s := FieldSound.new()
	s.muted = true
	s.from_damage(PackedInt32Array([10, 10, 5, 0, 12, 10, 7, 4]))
	_check(int(s.played.get("crit_hit", 0)) == 0, "plain blows and kills do not crunch")
	s.from_damage(PackedInt32Array([10, 10, 5, 0, 12, 10, 40, 8, 14, 10, 44, 12]))
	_check(int(s.played.get("crit_hit", 0)) == 1, "her crits in a frame crunch once")
	s.free()


func _sfx() -> void:
	var x := Sfx.new()
	x._ready()
	var missing: PackedStringArray = []
	for f in Sfx.files():
		if x._streams.get(f) == null:
			missing.append(f)
	_check(missing.is_empty(), "every listed sound loads, missing: %s" % ", ".join(missing))
	_check(Sfx.files().size() >= 27, "the sound list has the whole pass")
	for night_sound in ["wolf_howl_1", "wolf_howl_2", "ghost_moan_1", "ghost_moan_2", "vampire_hiss_1", "vampire_hiss_2"]:
		_check(Sfx.files().has(night_sound), "%s is listed" % night_sound)
	var ok: int = 0
	for i in 1000:
		var group: String = Sfx.GROUPS.keys()[i % Sfx.GROUPS.size()]
		if x.request(group, 0.0, 1000.0):
			ok += 1
	_check(x.busy() <= Sfx.VOICES, "no more voices than the cap, got %d" % x.busy())
	# These players are outside the tree, so no voice is ever busy here: what holds the flood back is each group's
	# plays per window (the voice cap is the check above, the horde's shared cap is _horde_sound's).
	var window_cap: int = 0
	for g in Sfx.GROUPS:
		window_cap += int(Sfx.GROUPS[g][1])
	_check(ok <= window_cap and ok < 1000, "1000 requests in one frame start few, got %d of at most %d" % [ok, window_cap])
	var kills: int = 0
	for i in 500:
		if x.request("mon_small", 0.0, 1000.0):
			kills += 1
	_check(kills == 0, "a flood of one sound inside its window starts none more")
	_check(not x.request("no_such_sound"), "an unknown sound is refused")
	for p in x._voices:
		p.stop()
	x.free()


func _fx() -> void:
	var fx := FieldFx.new()
	fx.my_id = 3
	var rows := PackedFloat32Array([
		FieldFx.FX_SWING, 100, 100, 0.5, 110, 72, 1, 0,
		FieldFx.FX_RING, 100, 100, 96, -1, 4, 0, 0,
		FieldFx.FX_BOLT, 100, 100, 300, 120, 2, 60, 0,
		FieldFx.FX_ZONE, 200, 200, 90, 1, 100, 5, 0,
		FieldFx.FX_STATUS, 100, 100, 3, 0, 0, 0, 1])
	fx.ingest(rows)
	_check(fx._items.size() == 3, "a swing, a ring and a bolt are transient effects, a zone and a status are state: %d" % fx._items.size())
	var ev := PackedInt32Array([
		FieldFx.EV_KILL, -1, 4, 2, 1, 50, 50, 0,
		FieldFx.EV_SHRINE, 3, 7, 0, 0, 60, 60, 0,
		FieldFx.EV_SHRINE, 8, 7, 0, 0, 60, 60, 0,
		FieldFx.EV_DOWN, 8, 0, 0, 0, 70, 70, 0])
	fx.events(ev)
	# An elite's burst and its soul rising (FieldFlourish), a shrine blessing me (words and a ring), another (a ring,
	# no words), another's down (words).
	_check(fx._items.size() == 3 + 2 + 2 + 1 + 1, "events add bursts and words: %d" % fx._items.size())
	_check(fx._items.any(func(it: Dictionary) -> bool: return int(it["k"]) == FieldFlourish.IT_SOUL), "an elite's soul rises")
	var before_common: int = fx._items.size()
	fx.events(PackedInt32Array([FieldFx.EV_KILL, -1, 4, 2, 0, 50, 50, 0]))
	_check(fx._items.size() == before_common + 1, "a common monster's death is a burst alone, no soul")
	# Her bank at waystone 1 (FieldLife): her coin flies home to it, one coin a FieldLife.COIN_PER, at least COIN_MIN.
	var sites := PackedFloat32Array()
	for k in 15:
		sites.append_array([100.0 * k, 50.0 * k])
	fx.sites = sites
	var before_bank: int = fx._items.size()
	fx.events(PackedInt32Array([FieldFx.EV_BANK, 3, 200, 1, 0, 10, 10, 0]))
	var coins: Array[Dictionary] = fx._items.filter(func(it: Dictionary) -> bool: return int(it["k"]) == FieldLife.IT_COIN_HOME)
	_check(coins.size() == 200 / FieldLife.COIN_PER and fx._items.size() == before_bank + 2 + coins.size(), "a bank of 200 sends 5 coins home: %d" % coins.size())
	_check(coins.all(func(it: Dictionary) -> bool: return float(it["a"]) == 300.0 and float(it["b"]) == 150.0), "each coin flies to the stone she banked at")
	fx.events(PackedInt32Array([FieldFx.EV_BANK, 3, 10, 7, 0, 10, 10, 0, FieldFx.EV_BANK, 4, 900, 1, 0, 10, 10, 0]))
	_check(fx._items.filter(func(it: Dictionary) -> bool: return int(it["k"]) == FieldLife.IT_COIN_HOME).size() == coins.size(), "no coins fly at the gate, nor for another hero")
	for i in 2000:
		fx._add({"k": 20, "x": 0.0, "y": 0.0, "a": 3, "b": 0.0, "c": "ffffff", "t": 0.0, "life": 1.0})
	_check(fx._items.size() <= FieldFx.MAX_ITEMS, "effects are capped at %d" % FieldFx.MAX_ITEMS)
	fx.free()


## Monster attacks (FieldCasts): what a spell's row says, the colour of each caster, the test card, the sound of a
## stage as it begins, the light list, and the marks a pool and an eruption leave on the floor.
## The bands (rules 4, the bands): their pictures, the missiles' rows, card, shapes and sounds.
func _volleys() -> void:
	var kinds: Array[Dictionary] = FieldArt.monster_entries()
	for band in ["skeleton archer", "brigand", "bog reaver", "goblin sapper", "lantern monk", "ash colossus", "bone wraith", "plague doctor"]:
		var k: int = FieldCasts.kind_named(band)
		_check(k >= 45, "%s is a band kind: %d" % [band, k])
		if k < 0:
			continue
		var e: Dictionary = kinds[k]
		_check(e.get("art", "") == "walk" and int(e.get("anim", 0)) == 8, "%s walks on its own 8-frame strip" % band)
		_check(int(e.get("atk_n", 0)) == 8 and int(e.get("hit_n", 0)) == 4 and int(e.get("die_n", 0)) == 8, "%s has its attack, hit and death strips" % band)
		_check(FieldCasts.KIND_TINT.has(band), "%s has its missiles' colour" % band)
	var last: int = RealmLink.kind_count() - 1
	var r: PackedFloat32Array = FieldCasts.row(FieldVolleys.FLAME, last, Vector2(1, 2), Vector2(3, 4), 5.0, 9.0)
	_check(FieldCasts.stage_of(r, 0) == FieldVolleys.FLAME and FieldCasts.kind_of(r, 0) == last, "the last stage and the last kind are read back")
	var info: Dictionary = RealmLink.spell_info(9)
	_check(info.get("name", "") == "fire" and is_equal_approx(float(info.get("fire_gap_px", 0)), FieldVolleys.FIRE_GAP_PX)
		and is_equal_approx(float(info.get("fire_step_ticks", 0)), FieldVolleys.FIRE_STEP_TICKS) and is_equal_approx(float(info.get("fire_tail_ticks", 0)), FieldVolleys.FIRE_TAIL_TICKS),
		"the fire line's numbers are the core's: %s" % info)
	for s in range(4, 10):
		_check(is_equal_approx(FieldCasts.spell_px(s), float(RealmLink.spell_info(s).get("px", -1))), "spell %d's radius is the core's" % s)
	var from := Vector2(0, 0)
	var to := Vector2(300, 0)
	_check(FieldVolleys.fire_points(from, to) == 11 and FieldVolleys.fire_point(from, to, 1).is_equal_approx(Vector2(26, 0)), "a 300 px fire line bursts at 11 points, the first 26 px out")
	_check(FieldVolleys.arc_at(from, to, 0.0, FieldVolleys.AXE_RISE).is_equal_approx(from) and FieldVolleys.arc_at(from, to, 1.0, FieldVolleys.AXE_RISE).is_equal_approx(to)
		and FieldVolleys.arc_at(from, to, 0.5, FieldVolleys.AXE_RISE).y < -FieldVolleys.AXE_RISE, "a throw leaves the hand, lands on its mark and is highest half way")
	var card: PackedFloat32Array = FieldVolleys.card(Vector2(1000, 1000))
	var stages: Dictionary = {}
	var real: bool = card.size() % FieldFx.STRIDE == 0
	for o in range(0, card.size(), FieldFx.STRIDE):
		stages[FieldCasts.stage_of(card, o)] = true
		real = real and FieldCasts.kind_of(card, o) >= 45 and card[o + 4] > 0.0 and card[o + 4] <= card[o + 5]
	_check(real and stages.size() == 12, "the card shows all twelve stages of the bands' missiles: %s" % str(stages.keys()))
	var figs: PackedFloat32Array = FieldVolleys.band_card(Vector2(500, 500))
	_check(figs.size() == FieldVolleys.BAND_CARD.size() * RealmBatch.STRIDE, "every band stands on its card")
	# Each missile sounds as its stage begins, near her.
	var snd := FieldSound.new()
	snd.muted = true
	snd.listener = Vector2(100, 100)
	snd.from_rows(PackedFloat32Array(), 10)
	var each := PackedFloat32Array()
	for stage in [FieldVolleys.DRAW, FieldVolleys.ARROW, FieldVolleys.THUD, FieldVolleys.AXE, FieldVolleys.STUCK, FieldVolleys.FUSE, FieldVolleys.BOOM, FieldVolleys.CALL, FieldVolleys.FLAME]:
		each.append_array(FieldCasts.row(stage, last, Vector2(110, 100), Vector2(300, 100), 8.0, 8.0))
	snd.from_rows(each, 11)
	var heard: bool = true
	for hook in ["bow_draw", "arrow_loose", "arrow_thud", "axe_throw", "axe_land", "bomb_fuse", "bomb_boom", "wisp_call", "fire_roar"]:
		heard = heard and int(snd.played.get(hook, 0)) == 1
	_check(heard, "a draw, a loosed arrow, a thud, an axe thrown and landing, a fuse, a burst, a call and fire each have their sound: %s" % str(snd.played))
	snd.free()
	_shards()


## Wrapped text never leaves one word alone on a paragraph's last line (the builder's "XP"), and never pulls a
## word across a line break.
func _wrap() -> void:
	var note: String = GameNames.RACE_NOTES[0]
	var lines: PackedStringArray = UiKit.fit_lines(note, 12, 220.0)
	_check(lines.size() == 1 or lines[lines.size() - 1].contains(" "), "the human note's last line is not one word: %s" % str(lines))
	_check(" ".join(lines) == note, "no word lost or added: %s" % str(lines))
	var two: PackedStringArray = UiKit.fit_lines("FIRST LINE HERE\nALONE", 12, 400.0)
	_check(two.size() == 2 and two[1] == "ALONE", "a one-word paragraph keeps its own line: %s" % str(two))


## Bone shards and poison bolts (FieldShards): the core's numbers, the card's stages, the wraith's splinters, sounds.
func _shards() -> void:
	var info: Dictionary = RealmLink.spell_info(FieldShards.S_SHARDS)
	_check(info.get("name", "") == "shards" and int(info.get("shards", 0)) == FieldShards.SHARDS
		and is_equal_approx(float(info.get("shard_spread_deg", 0)), FieldShards.SHARD_SPREAD_DEG)
		and is_equal_approx(float(info.get("poison_bite_every", 0)), FieldShards.POISON_BITE_EVERY), "the shards' and the poison's numbers are the core's: %s" % info)
	_check(RealmLink.spell_info(FieldShards.S_POISON).get("name", "") == "poison", "spell 11 is the poison bolt")
	for s in [FieldShards.S_SHARDS, FieldShards.S_POISON]:
		_check(is_equal_approx(FieldCasts.spell_px(s), float(RealmLink.spell_info(s).get("px", -1))), "spell %d's radius is the core's" % s)
	var ways: Array[Vector2] = FieldShards.fan(Vector2.ZERO, Vector2(100, 0), 3)
	_check(ways.size() == 3 and ways[0].is_equal_approx(Vector2.RIGHT) and ways[1].y > 0.0 and ways[2].y < 0.0
		and is_equal_approx(rad_to_deg(ways[1].angle()), FieldShards.SHARD_SPREAD_DEG), "the fan: the middle way, then one either side")
	var wraith: int = FieldCasts.kind_named("bone wraith")
	_check(FieldShards.owns_spark(wraith) and not FieldShards.owns_spark(FieldCasts.kind_named("plague doctor")), "a wraith's shard breaks into splinters")
	var card: PackedFloat32Array = FieldShards.card(Vector2(1000, 1000))
	var stages: Dictionary = {}
	var real: bool = card.size() % FieldFx.STRIDE == 0
	for o in range(0, card.size(), FieldFx.STRIDE):
		stages[FieldCasts.stage_of(card, o)] = true
		real = real and FieldCasts.kind_of(card, o) >= 51 and card[o + 4] > 0.0 and card[o + 4] <= card[o + 5]
	_check(real and stages.size() == 6, "the card shows the five stages and the spark: %s" % str(stages.keys()))
	_check(FieldShards.band_card(Vector2(500, 500)).size() == FieldShards.BAND_CARD.size() * RealmBatch.STRIDE, "both kinds stand on their card")
	var snd := FieldSound.new()
	snd.muted = true
	snd.listener = Vector2(100, 100)
	snd.from_rows(PackedFloat32Array(), 10)
	var each := PackedFloat32Array()
	for stage in [FieldShards.RAISE, FieldShards.SHARD, FieldShards.PAIM, FieldShards.PBOLT, FieldShards.VENOM]:
		each.append_array(FieldCasts.row(stage, wraith, Vector2(110, 100), Vector2(300, 100), 8.0, 8.0))
	snd.from_rows(each, 11)
	var heard: bool = true
	for hook in ["shard_raise", "shard_fling", "poison_aim", "poison_spit", "poison_hiss"]:
		heard = heard and int(snd.played.get(hook, 0)) == 1 and Sfx.GROUPS.has(String(FieldSound.HOOKS[hook][0]))
	_check(heard, "a raise, a fling, an aim, a loosed poison bolt and the venom taking each have their sound: %s" % str(snd.played))
	snd.free()


func _casts() -> void:
	var pilgrim: int = FieldCasts.kind_named("bloated pilgrim")
	_check(pilgrim >= 0 and FieldCasts.kind_named("no such kind") == -1, "a kind is found by its name")
	var from := Vector2(10, 20)
	var land := Vector2(110, 20)
	var r: PackedFloat32Array = FieldCasts.row(FieldCasts.GLOB, pilgrim, from, land, 18.0, 24.0)
	_check(r.size() == FieldFx.STRIDE and int(r[0]) == FieldFx.FX_SPELL, "a spell is one effect row")
	_check(FieldCasts.stage_of(r, 0) == FieldCasts.GLOB and FieldCasts.kind_of(r, 0) == pilgrim, "its stage and its caster's kind are read back")
	_check(is_equal_approx(FieldCasts.progress(r, 0, 0.0), 0.25) and FieldCasts.progress(r, 0, 1.0) > 0.25 and FieldCasts.progress(r, 0, 99.0) == 1.0,
		"progress: 6 of 24 ticks, on between two rows, never past the end")
	_check(FieldCasts.glob_at(from, land, 0.0).is_equal_approx(from) and FieldCasts.glob_at(from, land, 1.0).is_equal_approx(land), "a glob leaves the mouth and lands on its mark")
	_check(FieldCasts.glob_at(from, land, 0.5).y < from.y - FieldCasts.GLOB_RISE, "and is highest half way")
	_check(FieldCasts.spell_px(FieldCasts.ACID) == float(RealmLink.spell_info(1)["px"]) and FieldCasts.spell_px(FieldCasts.SIGIL) > FieldCasts.spell_px(FieldCasts.ACID)
		and FieldCasts.spell_px(FieldCasts.DART) > 0.0, "the strikes' radii are the core's")
	var casters: int = 0
	var tints: Dictionary = {}
	for k in RealmLink.kind_count():
		var info: Dictionary = RealmLink.kind_info(k)
		if int(info.get("cast", 0)) != 0:
			casters += 1
			_check(FieldCasts.KIND_TINT.has(String(info["name"])), "%s casts and has its colour" % info["name"])
			tints[FieldCasts.tint(k, FieldCasts.GLOB)] = true
	_check(casters >= 12 and tints.size() == casters, "every caster's colour is its own: %d casters, %d colours" % [casters, tints.size()])
	_check(FieldCasts.tint(-1, FieldCasts.RUNE) == FieldCasts.SPELL_TINT[FieldCasts.SIGIL], "an unknown caster gets its spell's colour")
	var card: PackedFloat32Array = FieldCasts.card(Vector2(1000, 1000))
	var stages: Dictionary = {}
	var sound: bool = card.size() % FieldFx.STRIDE == 0
	var old_shots: int = 0
	for o in range(0, card.size(), FieldFx.STRIDE):
		if int(card[o]) == FieldFx.FX_SPELL:
			stages[FieldCasts.stage_of(card, o)] = true
			sound = sound and FieldCasts.kind_of(card, o) >= 0 and FieldCasts.kind_of(card, o) < RealmLink.kind_count() and card[o + 4] > 0.0 and card[o + 4] <= card[o + 5]
		elif int(card[o]) == FieldFx.FX_SHOT:
			old_shots += 1
	_check(sound and stages.size() == 7 and old_shots == 5, "the card shows all seven stages with real kinds, and the spit, lob and burst: %s" % str(stages.keys()))
	# The sound of a stage as it begins, once, near her; a stage first seen a tick late still sounds.
	var s := FieldSound.new()
	s.muted = true
	s.listener = Vector2(100, 100)
	s.from_rows(PackedFloat32Array(), 10)
	var glob: PackedFloat32Array = FieldCasts.row(FieldCasts.GLOB, pilgrim, Vector2(150, 100), Vector2(100, 100), 24.0, 24.0)
	s.from_rows(glob, 11)
	_check(int(s.played.get("acid_spit", 0)) == 1, "acid spat near her is heard")
	glob[4] = 23.0
	s.from_rows(glob, 12)
	_check(int(s.played.get("acid_spit", 0)) == 1, "once: the next tick's row is the same glob")
	s.from_rows(FieldCasts.row(FieldCasts.RUNE, pilgrim, Vector2(120, 100), Vector2(300, 100), 29.0, 30.0), 14)
	_check(int(s.played.get("rune_hum", 0)) == 1, "a rune laid while a frame was slow (first seen a tick old) still hums")
	s.from_rows(FieldCasts.row(FieldCasts.BLAST, pilgrim, Vector2(4000, 4000), Vector2.ZERO, 8.0, 8.0), 15)
	_check(not s.played.has("rune_blast"), "an eruption far off is silent")
	var each: PackedFloat32Array = FieldCasts.row(FieldCasts.POOL, pilgrim, Vector2(100, 100), Vector2.ZERO, 80.0, 80.0)
	each.append_array(FieldCasts.row(FieldCasts.AIM, pilgrim, Vector2(110, 100), Vector2(300, 100), 16.0, 16.0))
	each.append_array(FieldCasts.row(FieldCasts.BOLT, pilgrim, Vector2(120, 100), Vector2(11, 0), 23.0, 23.0))
	each.append_array(FieldCasts.row(FieldCasts.BLAST, pilgrim, Vector2(130, 100), Vector2.ZERO, 8.0, 8.0))
	each.append_array(FieldCasts.row(FieldCasts.SPARK, pilgrim, Vector2(130, 100), Vector2.ZERO, 5.0, 5.0))
	s.from_rows(each, 16)
	var heard: bool = true
	for hook in ["acid_land", "bolt_charge", "bolt_fire", "rune_blast"]:
		heard = heard and int(s.played.get(hook, 0)) == 1
	_check(heard, "acid landing, an aim, a bolt loosed and an eruption each have their sound: %s" % str(s.played))
	for hook in FieldSound.SPELL_HOOKS:
		_check(hook == "" or (FieldSound.HOOKS.has(hook) and Sfx.GROUPS.has(String(FieldSound.HOOKS[hook][0]))), "the hook %s plays a sound that is there" % hook)
	s.free()
	# The light: dots listed while FieldFx draws are painted once and gone; never more than the cap.
	var g := FieldGlow.new()
	g.add(Vector2(5, 5), 10.0, Color(1, 0.5, 0.2, 0.5))
	g.add(Vector2(5, 5), 0.0, Color(1, 1, 1, 1))
	g.add(Vector2(5, 5), 10.0, Color(1, 1, 1, 0))
	_check(g.dots.size() == FieldGlow.DOT, "a light of no size or no strength is not listed")
	for i in FieldGlow.MAX_DOTS * 2:
		g.add(Vector2(i, 0), 4.0, Color(1, 1, 1, 0.5))
	_check(g.dots.size() == FieldGlow.MAX_DOTS * FieldGlow.DOT, "lights are capped at %d a frame" % FieldGlow.MAX_DOTS)
	var dot: Image = FieldGlow.dot_texture().get_image()
	_check(dot.get_pixel(FieldGlow.TEX / 2, FieldGlow.TEX / 2).a > 0.85 and dot.get_pixel(0, 0).a == 0.0 and dot.get_pixel(FieldGlow.TEX / 2, 1).a < 0.02, "the light's dot is bright in the middle and nothing at its rim")
	g.free()
	var under := FieldFx.new()
	under.under_figures = true
	under.glow(Vector2.ZERO, 5.0, Color.WHITE)
	_check(under._glow == null, "the effects under the figures have no light of their own")
	under.free()
	# What spells leave on the floor: acid where a pool begins, ash where a rune erupts, each once.
	var sp := FieldSplats.new()
	sp.follow(Vector2(8192, 8192))
	var marks: PackedFloat32Array = FieldCasts.row(FieldCasts.POOL, pilgrim, Vector2(8300, 8300), Vector2.ZERO, 80.0, 80.0)
	marks.append_array(FieldCasts.row(FieldCasts.POOL, pilgrim, Vector2(8400, 8300), Vector2.ZERO, 30.0, 80.0))
	marks.append_array(FieldCasts.row(FieldCasts.RUNE, pilgrim, Vector2(8500, 8300), Vector2.ZERO, 30.0, 30.0))
	sp.spells(PackedFloat32Array(), 20)
	sp.spells(marks, 21)
	_check(sp.stamped == 1 + 4, "a pool that has just landed marks the floor; an old one and a rune still charging do not: %d" % sp.stamped)
	sp.spells(marks, 21)
	marks[4] = 79.0
	sp.spells(marks, 22)
	_check(sp.stamped == 1 + 4, "each spell once")
	sp.spells(FieldCasts.row(FieldCasts.BLAST, pilgrim, Vector2(8500, 8300), Vector2.ZERO, 8.0, 8.0), 23)
	_check(sp.stamped == 1 + 4 + 1 + 6, "an eruption scorches it: %d" % sp.stamped)
	sp.enabled = false
	sp.spells(FieldCasts.row(FieldCasts.BLAST, pilgrim, Vector2(8600, 8300), Vector2.ZERO, 8.0, 8.0), 24)
	_check(sp.stamped == 1 + 4 + 1 + 6, "switched off, none")
	sp.free()


## The heroes' own attacks (FieldArms): the skills with a look of their own are the core's by name, each row is
## shown for its own time, a drop bursts once where it lands and a tick after its last row, and the test card
## shows every look.
func _arms() -> void:
	var bolts: Array[int] = [FieldArms.S_VOLLEY, FieldArms.S_PIN]
	for id in FieldArms.SKILL_NAMES:
		var info: Dictionary = RealmLink.skill_info(int(id))
		_check(String(info.get("name", "")) == String(FieldArms.SKILL_NAMES[id]), "skill %d is %s in the core" % [int(id), String(FieldArms.SKILL_NAMES[id])])
		# The bridge sends a volley as bolts and a pulse or a strike as a ring; a look is made for the row it comes as.
		var act: String = String(info.get("act", ""))
		_check((act == "volley") == bolts.has(int(id)), "%s comes as %s" % [String(FieldArms.SKILL_NAMES[id]), "bolts" if bolts.has(int(id)) else "a ring"])
		_check(bolts.has(int(id)) != FieldArms.RING_SKILLS.has(int(id)), "and has the one look")
		_check(not ["dash", "zone", "drop"].has(act), "it is no skill the bridge sends no ring or bolt for")
	_check(FieldArms.RING_SKILLS.size() + bolts.size() == FieldArms.SKILL_NAMES.size(), "every skill with a look is a ring or bolts")
	var names: Array[String] = ["NOVICE", "KNIGHT", "MAGE", "ARCHER", "PRIEST", "PALADIN"]
	var ids: Array[int] = [FieldArms.NOVICE, FieldArms.KNIGHT, FieldArms.MAGE, FieldArms.ARCHER, FieldArms.PRIEST, FieldArms.PALADIN]
	for k in names.size():
		_check(String(RealmLink.class_name(ids[k])).to_upper() == names[k], "class %d is the %s in the core" % [ids[k], names[k]])
	# Each row its own time on screen: a fireball outlasts an arrow, a cleave a dirk, a skill's ring the plain one.
	var fire := PackedFloat32Array([FieldFx.FX_BOLT, 0, 0, 90, 0, FieldArms.MAGE, 40, 0])
	var arrow := PackedFloat32Array([FieldFx.FX_BOLT, 0, 0, 90, 0, FieldArms.ARCHER, 0, 0])
	var volley := PackedFloat32Array([FieldFx.FX_BOLT, 0, 0, 90, 0, FieldArms.ARCHER, 0, FieldArms.S_VOLLEY + 1])
	var pin := PackedFloat32Array([FieldFx.FX_BOLT, 0, 0, 90, 0, FieldArms.ARCHER, 0, FieldArms.S_PIN + 1])
	_check(FieldFx.life_of(fire, 0) == FieldArms.FIREBALL_LIFE_S and FieldFx.life_of(arrow, 0) == FieldArms.ARROW_LIFE_S, "a fireball and an arrow each last their own time")
	_check(FieldFx.life_of(volley, 0) == FieldArms.VOLLEY_LIFE_S and FieldFx.life_of(pin, 0) == FieldArms.PIN_LIFE_S, "and a volley's arrow and a pin's bolt theirs")
	_check(FieldArms.FIREBALL_LIFE_S > FieldArms.ARROW_LIFE_S and FieldArms.CLEAVE_LIFE_S > FieldArms.DIRK_LIFE_S, "the heavy blows are the slow ones")
	var dirk := PackedFloat32Array([FieldFx.FX_SWING, 0, 0, 0, 90, 48, FieldArms.NOVICE, 0])
	var cleave := PackedFloat32Array([FieldFx.FX_SWING, 0, 0, 0, 110, 72, FieldArms.KNIGHT, 0])
	_check(FieldFx.life_of(dirk, 0) == FieldArms.DIRK_LIFE_S and FieldFx.life_of(cleave, 0) == FieldArms.CLEAVE_LIFE_S, "a dirk's slash and a cleave too")
	var holy := PackedFloat32Array([FieldFx.FX_RING, 0, 0, 50, -1, FieldArms.PRIEST, 0, 0])
	var nova := PackedFloat32Array([FieldFx.FX_RING, 0, 0, 50, FieldArms.S_NOVA, FieldArms.MAGE, 0, 0])
	var plain := PackedFloat32Array([FieldFx.FX_RING, 0, 0, 50, 1, FieldArms.KNIGHT, 0, 0])
	var pickup := PackedFloat32Array([FieldFx.FX_RING, 0, 0, 20, -2, 0, 0, 0])
	_check(FieldFx.life_of(holy, 0) == FieldArms.HOLY_LIFE_S and FieldFx.life_of(nova, 0) == FieldArms.SKILL_RING_LIFE_S, "the holy ring and a skill's ring last their own time")
	_check(FieldFx.life_of(plain, 0) == FieldFx.LIFE_S and FieldFx.life_of(pickup, 0) == FieldFx.LIFE_S, "a ring with no look of its own keeps the plain time")
	_check(FieldFx.life_of(PackedFloat32Array([FieldFx.FX_DASH, 0, 0, 9, 9, 0, 0, 0]), 0) == FieldFx.LIFE_S, "and so does a dash")
	# Which rings FieldArms draws itself (the rest fall to FieldFx's plain ring).
	for sk in [-1] + FieldArms.RING_SKILLS:
		_check(FieldArms.ring_life(int(sk)) > 0.0, "ring %d has a look of its own" % int(sk))
	for sk in [-2, -3, -4, 0, 1, 2, FieldArms.S_VOLLEY, FieldArms.S_PIN]:
		_check(FieldArms.ring_life(int(sk)) == 0.0, "ring %d has none" % int(sk))
	_check(FieldArms.drop_tint(FieldArms.MAGE) == FieldArms.FIRE and FieldArms.drop_tint(FieldArms.PALADIN) == FieldArms.GOLD, "a meteor's circle is fire and a smite's gold")
	# A drop bursts once, a tick after the row that says one tick is left.
	var fx := FieldFx.new()
	var far := PackedFloat32Array([FieldFx.FX_DROP, 300, 300, 60, 9, FieldArms.MAGE, 0, 0])
	fx.ingest(far)
	_check(fx._items.is_empty(), "a drop still falling is state, no burst yet")
	var last := PackedFloat32Array([FieldFx.FX_DROP, 300, 300, 60, 1, FieldArms.MAGE, 0, 0])
	var before: float = Time.get_ticks_usec() / 1000000.0
	fx.ingest(last)
	_check(fx._items.size() == 1 and int(fx._items[0]["k"]) == FieldFx.IT_IMPACT, "on its last tick its burst is added")
	if fx._items.size() == 1:
		var it: Dictionary = fx._items[0]
		_check(float(it["t"]) >= before + FieldFx.TICK_S and float(it["life"]) == FieldArms.IMPACT_LIFE_S, "it begins a tick on, when the strike lands")
		_check(float(it["a"]) == 60.0 and int(float(it["c"])) == FieldArms.MAGE, "with the drop's radius and its hero's class")
	fx.ingest(PackedFloat32Array())
	_check(fx._items.size() == 1, "and only once")
	fx.ingest(volley)
	_check(fx._items.size() == 2 and int(float(fx._items[1].get("e", 0.0))) == FieldArms.S_VOLLEY + 1, "a bolt keeps the skill it came of")
	fx.free()
	# The card: over one round every look is shown, each tick both drops, and every number is finite.
	var mid := Vector2(8192, 8192)
	var seen: Dictionary = {}
	var drops: int = 0
	var impacts: int = 0
	var finite: bool = true
	for tick in range(100, 100 + FieldArms.CARD_EVERY * FieldArms.CARD_DROP_TICKS):
		var rows: PackedFloat32Array = FieldArms.card(mid, tick)
		if rows.size() % FieldFx.STRIDE != 0:
			finite = false
			break
		for i in rows.size() / FieldFx.STRIDE:
			var o: int = i * FieldFx.STRIDE
			for c in FieldFx.STRIDE:
				finite = finite and is_finite(rows[o + c])
			match int(rows[o]):
				FieldFx.FX_SWING:
					seen["swing %d" % int(rows[o + 6])] = true
				FieldFx.FX_RING:
					seen["ring %d" % int(rows[o + 4])] = true
				FieldFx.FX_BOLT:
					seen["bolt %d %d" % [int(rows[o + 5]), int(rows[o + 7]) - 1]] = true
				FieldFx.FX_DROP:
					drops += 1
					seen["drop %d" % int(rows[o + 5])] = true
					if rows[o + 4] <= 1.0:
						impacts += 1
					finite = finite and rows[o + 4] >= 1.0 and rows[o + 4] <= float(FieldArms.CARD_DROP_TICKS)
	_check(finite, "the card's rows are whole and finite")
	_check(drops == 2 * FieldArms.CARD_EVERY * FieldArms.CARD_DROP_TICKS and impacts == 2 * FieldArms.CARD_EVERY,
		"both drops every tick, each landing once a count: %d %d" % [drops, impacts])
	var want: Array[String] = ["swing %d" % FieldArms.NOVICE, "swing %d" % FieldArms.KNIGHT,
		"bolt %d -1" % FieldArms.MAGE, "bolt %d -1" % FieldArms.ARCHER,
		"bolt %d %d" % [FieldArms.ARCHER, FieldArms.S_VOLLEY], "bolt %d %d" % [FieldArms.ARCHER, FieldArms.S_PIN],
		"ring -1", "drop %d" % FieldArms.MAGE, "drop %d" % FieldArms.PALADIN]
	for sk in FieldArms.RING_SKILLS:
		want.append("ring %d" % int(sk))
	for key in want:
		_check(seen.has(key), "the card shows %s" % key)
	_check(seen.size() == want.size(), "and nothing the test does not know: %d of %d" % [seen.size(), want.size()])


## The floor stains (FieldSplats) without a renderer: what each kind leaves, where a stamp goes in the texture that
## wraps, which strips are wiped as the square follows the camera, and the cap on a frame's stamps. What is in the
## texture itself is tests/splat_bench.gd --check (it needs a renderer).
func _splats() -> void:
	var names: Array[String] = []
	for k in RealmLink.kind_count():
		names.append(String(RealmLink.kind_info(k).get("name", "")))
	for n in FieldSplats.ICHOR_KINDS + FieldSplats.ASH_KINDS:
		_check(names.has(n), "the stains' table names a real kind: %s" % n)
	_check(FieldSplats.type_of("plague rat") == FieldSplats.BLOOD and FieldSplats.type_of("noose spider") == FieldSplats.ICHOR
		and FieldSplats.type_of("cinderling") == FieldSplats.ASH and FieldSplats.type_of("a kind not written yet") == FieldSplats.BLOOD, "blood, ichor or ash by the kind; blood when unnamed")
	_check(FieldSplats.size_of(18) < FieldSplats.size_of(140) and FieldSplats.size_of(1) == FieldSplats.SIZE_MIN and FieldSplats.size_of(100000) == FieldSplats.SIZE_MAX, "a bigger monster leaves a wider pool, within its bounds")
	_check(FieldSplats.FADE_MINUTES > 3.0 and FieldSplats.FADE_MINUTES < 15.0, "the deepest pool is gone in minutes (%.1f)" % FieldSplats.FADE_MINUTES)
	var sheet: Image = FieldSplats.shape_sheet()
	var mid: int = FieldSplats.SHAPE_PX / 2
	var full: bool = true
	for sh in FieldSplats.SHAPES:
		full = full and sheet.get_pixel(sh * FieldSplats.SHAPE_PX + mid, mid).a > 0.99 and sheet.get_pixel(sh * FieldSplats.SHAPE_PX, 0).a == 0.0
	_check(sheet.get_size() == Vector2i(FieldSplats.SHAPES * FieldSplats.SHAPE_PX, FieldSplats.SHAPE_PX) and full and sheet.get_data() == FieldSplats.shape_sheet().get_data(), "the stamp shapes: always the same sheet, each full in the middle and clear at its corner")
	var span: float = FieldSplats.SPAN_PX
	var tex: float = float(FieldSplats.TEX)
	var step: float = FieldSplats.STEP_PX
	_check(FieldSplats.centre_for(Vector2(8200, 8050)) == Vector2(8192, 7936) and FieldSplats.holds(Vector2(8192, 8192), Vector2(8192 + span / 2.0 - 1.0, 8192)) and not FieldSplats.holds(Vector2(8192, 8192), Vector2(8192 + span / 2.0, 8192)), "the square snaps to its step and holds half its span each way")
	_check(FieldSplats.texel_of(Vector2(10, 6)) == Vector2(5, 3) and FieldSplats.texel_of(Vector2(span + 10, span * 3.0 + 6)) == Vector2(5, 3), "a spot's texel wraps with the span")
	# One step right from (8192, 8192): the columns just past the old far edge, 128 texels of them, whole height.
	var right: Array[Rect2] = FieldSplats.strips_between(Vector2(8192, 8192), Vector2(8192 + step, 8192))
	var first: float = fposmod((8192.0 + span / 2.0) / FieldSplats.PX_PER_TEXEL, tex)
	_check(right.size() == 1 and right[0] == Rect2(first, 0, step / FieldSplats.PX_PER_TEXEL, tex), "moving on wipes the columns that come in: %s" % str(right))
	var left: Array[Rect2] = FieldSplats.strips_between(Vector2(8192 + step, 8192), Vector2(8192, 8192))
	_check(left.size() == 1 and left[0] == Rect2(fposmod((8192.0 - span / 2.0) / FieldSplats.PX_PER_TEXEL, tex), 0, step / FieldSplats.PX_PER_TEXEL, tex), "moving back wipes the columns on the near side: %s" % str(left))
	# Every texel of a strip is one that was outside the old square and is inside the new one, whichever way it wraps.
	var moves: Array[Vector2] = [Vector2(step, 0), Vector2(-step * 3.0, step), Vector2(step * 5.0, -step * 7.0), Vector2(0, step * 2.0)]
	var from: Vector2 = Vector2(7936, 3072)
	var area_ok: bool = true
	for mv in moves:
		var area: float = 0.0
		for r in FieldSplats.strips_between(from, from + mv):
			area += r.get_area()
			area_ok = area_ok and r.position.x >= 0.0 and r.position.y >= 0.0 and r.end.x <= tex and r.end.y <= tex
		# Columns and rows overlap in a corner when it moves both ways: their sum counts it twice.
		var dx: float = absf(mv.x) / FieldSplats.PX_PER_TEXEL
		var dy: float = absf(mv.y) / FieldSplats.PX_PER_TEXEL
		area_ok = area_ok and is_equal_approx(area, (dx + dy) * tex)
		from += mv
	_check(area_ok, "the wiped strips are as wide as the move, inside the texture")
	_check(FieldSplats.strips_between(Vector2(0, 0), Vector2(span, 0)) == [Rect2(0, 0, tex, tex)], "a jump of the whole span wipes everything")
	var s := FieldSplats.new()
	s.kill(Vector2(8192, 8192), 0, 0)
	_check(s.stamped == 0 and s.pending() == 0, "no stain before the square has a place")
	s.follow(Vector2(8200, 8200))
	_check(s.centre == Vector2(8192, 8192), "the square follows the camera")
	# The texture's seams cross the square (it is one span wide): these spots are well away from them.
	s.kill(Vector2(8700, 8600), 0, 0)
	_check(s.pending() == 4 and s.stamped == 4, "a kill is a pool and three drops: %d" % s.pending())
	s.kill(Vector2(8700, 8600), 0, FieldSplats.CHAMPION)
	_check(s.pending() == 4 + 10, "a champion's is a pool and nine drops: %d" % s.pending())
	s.kill(Vector2(8192 + span, 8192), 0, 0)
	_check(s.pending() == 14 and s.stamped == 14, "a death outside the square leaves nothing")
	# A pool across the texture's edge is stamped on both sides of it.
	s.splat(Vector2(span * 2.0 + 1.0, 8600), FieldSplats.ASH, 10.0, 0)
	_check(s.stamped == 15 and s.pending() == 16, "a stamp across the edge has its copy on the far side: %d" % (s.pending() - 14))
	for i in 400:
		s.kill(Vector2(8500 + i, 8600), 3, 0)
	_check(s.pending() == FieldSplats.MAX_QUADS and s.dropped > 0, "a frame's stamps are capped (%d waiting, %d deaths left none)" % [s.pending(), s.dropped])
	s.enabled = false
	s.wipe_all()
	s.kill(Vector2(8700, 8600), 0, 0)
	_check(s.pending() == 0, "switched off, nothing is stamped")
	s.free()
	var ev := PackedInt32Array([FieldFx.EV_KILL, -1, 4, 2, 1, 8200, 8200, 0, FieldFx.EV_DOWN, 8, 0, 0, 0, 8200, 8200, 0])
	var s2 := FieldSplats.new()
	s2.follow(Vector2(8192, 8192))
	s2.kills(ev)
	_check(s2.stamped == 1 + 6, "the kills among the events leave stains (an elite: a pool and six drops): %d" % s2.stamped)
	s2.free()
	var soil := FieldGround.new()
	soil.set_field(0, 16384.0)
	var tex2 := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	soil.set_splats(tex2, Vector2(512, 256), span)
	var m := soil.material as ShaderMaterial
	_check(m != null and bool(m.get_shader_parameter("has_splats")) and m.get_shader_parameter("splat_centre") == Vector2(512, 256), "the ground reads the stains' texture and where its square is")
	soil.set_splats(null, Vector2(512, 256), span)
	_check(m != null and not bool(m.get_shader_parameter("has_splats")), "and none when they are off")
	soil.free()


## THE BESET LANTERN's words and lines (rules 6.4): every field has Brother Moth's three, the HUD's line by state
## and distance, the banner's long words broken clear of the corner map.
## FieldLife: the crows (where they sit, the same on every client and never on rock or quiet ground; scattered
## by her and back after their time away), her breath, the coins' count, an echo's fading.
func _life() -> void:
	var open := PackedByteArray()
	open.resize(512 * 512 * 3)
	open.fill(90)
	var view := Rect2(4000, 4000, 2000, 2000)
	var a: Array = FieldLife.flocks(1, view, open)
	_check(not a.is_empty() and str(a) == str(FieldLife.flocks(1, view, open)), "flocks sit on open ground, the same each time: %d" % a.size())
	_check(FieldLife.flocks(2, view, open).is_empty(), "THE MOON MARSH has no crows")
	_check(FieldLife.flocks(1, view, PackedByteArray()).is_empty(), "no terrain yet: no crows")
	var rock := open.duplicate()
	for i in range(0, rock.size(), 3):
		rock[i] = 26
		rock[i + 1] = 24
		rock[i + 2] = 30
	_check(FieldLife.flocks(1, view, rock).is_empty(), "no crow sits on rock")
	var f: Array = a[0]
	var gone: Dictionary = {}
	FieldLife.scare(a, (f[0] as Vector2) + Vector2(FieldLife.CROW_SCARE_PX * 2.0, 0), gone, 100.0)
	_check(gone.is_empty(), "a flock she is far from stays")
	FieldLife.scare(a, (f[0] as Vector2) + Vector2(FieldLife.CROW_SCARE_PX * 0.5, 0), gone, 100.0)
	_check(float(gone.get(f[2], -1.0)) == 100.0, "a flock she comes near takes flight")
	FieldLife.scare(a, Vector2(-9999, -9999), gone, 100.0 + FieldLife.CROW_GONE_S + 1.0)
	_check(not gone.has(f[2]), "it comes back after its time away")
	var lo: float = 9.0
	var hi: float = 0.0
	for i in 64:
		var b: float = FieldLife.breath(i * FieldLife.BREATH_S / 64.0, 0.0)
		lo = minf(lo, b)
		hi = maxf(hi, b)
	_check(lo >= 1.0 and hi <= 1.0 + FieldLife.BREATH_K + 0.0001 and hi - lo > FieldLife.BREATH_K * 0.9, "her breath stretches her a little and back: %f..%f" % [lo, hi])
	_check(FieldLife.coin_items(Vector2.ZERO, Vector2.ONE, 5, 0.0).size() == FieldLife.COIN_MIN and FieldLife.coin_items(Vector2.ZERO, Vector2.ONE, 99999, 0.0).size() == FieldLife.COIN_MAX, "a few coins at least, never a flood")
	var shown: int = 0
	for i in 100:
		var e: float = FieldLife.echo_alpha(i * 0.1, 0.0)
		shown += int(e > 0.01)
		_check(e >= 0.0 and e <= 0.7, "an echo is pale")
	_check(shown > 30 and shown < 90, "an echo comes and goes: shown %d of 100" % shown)


## Round 5 (28 Dec 2026): the brooks' noise (the shader computes the same hash: values pinned from an independent
## 32-bit reckoning), where a brook is and which way it runs; the shared clock's day and weather; the wild life's
## places (frogs on the banks, none in the snow or at the edge) and its fright.
func _round5() -> void:
	_check(int(roundf(FieldBrook.hash01(3, -5, 11) * 65535.0)) == 45796 and int(roundf(FieldBrook.hash01(-1234, 987, 41) * 65535.0)) == 26081 and FieldBrook.hash01(0, 0, 0) == 0.0, "the brook hash is the shader's 32-bit one")
	_check(not FieldBrook.on(5) and FieldBrook.probe(5, Vector2(5000, 5000)).x == INF, "THE WORLD'S EDGE has no brooks")
	# Walk a long line: it crosses brooks, each in the water for a stretch no wider than the widest brook.
	var wet: int = 0
	var run: int = 0
	var widest: int = 0
	var bank: Vector2 = Vector2.INF
	for i in 6000:
		var p := Vector2(2000.0 + i, 6100.0)
		var pr: Vector3 = FieldBrook.probe(0, p)
		if pr.x < pr.y:
			wet += 1
			run += 1
			widest = maxi(widest, run)
			_check(pr.y >= FieldBrook.WIDTH_MIN and pr.y <= FieldBrook.WIDTH_MAX, "a brook's width is in its bounds")
		else:
			run = 0
			if pr.x < pr.y + 6.0 and bank == Vector2.INF:
				bank = p
	_check(wet > 0 and wet < 3000, "a long walk crosses brooks: %d px wet of 6000" % wet)
	_check(widest <= int(FieldBrook.WIDTH_MAX * 2.0 * 3.0), "no brook is a lake: %d px across" % widest)
	var fl: Vector2 = FieldBrook.flow(0, bank)
	_check(bank != Vector2.INF and absf(fl.length() - 1.0) < 0.001, "the water by a bank runs one way")
	# The clock.
	FieldSky.set_dev(-1.0, -1.0)
	_check(FieldSky.dark(0.5) == 0.0 and FieldSky.dark(0.0) == 1.0 and FieldSky.dark(0.99) == 1.0, "dark at midnight, light at noon")
	_check(FieldSky.part(0.5) == FieldSky.DAY and FieldSky.part(0.02) == FieldSky.NIGHT and FieldSky.part(0.15) == FieldSky.DAWN and FieldSky.part(0.79) == FieldSky.DUSK, "the parts of the day")
	_check(FieldSky.warm(0.15) > 0.9 and FieldSky.warm(0.79) > 0.9 and FieldSky.warm(0.5) == 0.0, "dawn and dusk glow, noon does not")
	var night_share: float = 0.0
	for i in 1000:
		night_share += float(FieldSky.dark(i / 1000.0) > 0.5)
	_check(night_share > 250.0 and night_share < 450.0, "night is about a third of the day: %d of 1000" % int(night_share))
	FieldSky.set_dev(120.0, 21.0)
	_check(FieldSky.part(FieldSky.day_at(FieldSky.now_s())) == FieldSky.NIGHT, "--hour=21 is night")
	FieldSky.set_dev(FieldSky.DAY_S, -1.0)
	var t0: float = 1766000000.0
	var seen: Dictionary = {}
	for f in 6:
		for k in 200:
			var t: float = t0 + k * 37.0
			var a: PackedFloat32Array = FieldSky.weather(f, t)
			_check(a.size() == 5 and str(a) == str(FieldSky.weather(f, t)), "the weather is the same for everyone")
			var b: PackedFloat32Array = FieldSky.weather(f, t + 1.0)
			for i in 5:
				_check(absf(a[i] - b[i]) < 0.05, "the weather never jumps")
			seen[FieldSky.kind_of(f, floori(t / FieldSky.WEATHER_S))] = true
	_check(seen.size() == FieldSky.KINDS.size(), "every weather comes somewhere: %d kinds" % seen.size())
	_check(FieldSky.ODDS[3][FieldSky.RAIN] == 0 and FieldSky.weather_name(5, 0.0) != "SNOW", "no rain in the snow; ash, not snow, at the edge")
	FieldSky.force_weather("storm")
	_check(FieldSky.weather(0, t0)[4] == 1.0, "--weather=storm holds a storm")
	FieldSky.force_weather("")
	_check(FieldSky.forced == -1, "and lets go")
	# The wild: frogs on the banks of the road's brooks, none where there are none.
	var open := PackedByteArray()
	open.resize(512 * 512 * 3)
	open.fill(90)
	var wild := FieldWild.new()
	wild.ground_rgb = open
	var frogs: int = 0
	var rabbits: int = 0
	var frog_at := Vector2.INF
	for f in [0, 3, 5]:
		wild.field = f
		wild._cells.clear()
		for cy in range(80, 120):
			for cx in range(30, 130):
				for a: Array in wild._cell(cx, cy):
					var p := Vector2(a[1], a[2])
					if int(a[0]) == FieldWild.FROG:
						_check(f == 0, "frogs only where frogs live: field %d" % f)
						frogs += 1
						var pr: Vector3 = FieldBrook.probe(0, p)
						if pr.x != INF and frog_at == Vector2.INF:
							frog_at = p
					elif int(a[0]) == FieldWild.RABBIT:
						rabbits += int(f == 0)
					elif int(a[0]) == FieldWild.PADS:
						_check(f != 3, "no lily pads in the snow")
	_check(frogs > 5 and rabbits > 5, "the road has frogs and rabbits: %d, %d" % [frogs, rabbits])
	# A monster beside a frog frightens it; it is gone a while, then back.
	wild.field = 0
	wild.view = Rect2(frog_at - Vector2(240, 135), Vector2(480, 270))
	wild.hero = frog_at + Vector2(5000, 0)
	wild.mons = PackedFloat32Array([0, 0, 0, frog_at.x + 20.0, 0, 0, 0, frog_at.y, 0, 0, 0, 0, 0, 0, 0, 0])
	wild._build_threats(100.0)
	_check(not wild._fright(1, FieldWild.FROG, frog_at, 100.0, Vector2.UP).is_empty(), "a monster at a frog's side frightens it")
	wild.mons = PackedFloat32Array()
	wild._build_threats(200.0)
	_check(wild._fright(1, FieldWild.FROG, frog_at, 100.0 + FieldWild.GONE_S[FieldWild.FROG] + 1.0, Vector2.UP).is_empty(), "and it comes back")
	wild.free()


## THE DESCENT (FieldDescent): every turn has its banner and sound, the HUD's line in a field and in each phase.
func _descent() -> void:
	for st in [FieldDescent.FLOOR, FieldDescent.CLEARED, FieldDescent.WON, FieldDescent.LOST, FieldDescent.CANDLE, FieldDescent.WITHER]:
		var b: PackedStringArray = FieldDescent.banner(st, 3)
		_check(not b[0].is_empty() and not b[1].is_empty() and FieldSound.HOOKS.has(FieldDescent.sound(st)), "the descent's turn %d has words and a sound that plays" % st)
	_check(FieldDescent.banner(FieldDescent.FLOOR, 10)[0].contains("Archlich"), "floor 10 is the Archlich's: %s" % FieldDescent.banner(FieldDescent.FLOOR, 10)[0])
	var compass := PackedStringArray(["E", "SE", "S", "SW", "W", "NW", "N", "NE"])
	var field := PackedFloat32Array([0, 1000, 1000])
	_check(FieldDescent.hud_line(field, Vector2(1010, 1000), compass, 8.0).contains("GO DOWN"), "at the stair: the key to go down")
	_check(FieldDescent.hud_line(field, Vector2(1400, 1000), compass, 8.0).contains("50 YARDS W"), "near it: the way to it: %s" % FieldDescent.hud_line(field, Vector2(1400, 1000), compass, 8.0))
	_check(FieldDescent.hud_line(field, Vector2(5000, 1000), compass, 8.0) == "", "far off: nothing")
	var v := PackedFloat32Array([1, 2, FieldDescent.PH_FIGHT, 30, 440, 1, 0, 1, 2, 0, 0, 0, 0, 0, 0, 0, 0, 300, 23])
	_check(FieldDescent.hud_line(v, Vector2.ZERO, compass, 8.0).contains("THE WARDEN IN 0:30"), "a floor's fight counts down to its warden")
	v[2] = FieldDescent.PH_WARDEN
	_check(FieldDescent.hud_line(v, Vector2.ZERO, compass, 8.0).contains("WITHERS IN 0:30"), "a warden's wither is counted down")
	v[2] = FieldDescent.PH_REST
	_check(FieldDescent.hud_line(v, Vector2(0, 300), compass, 8.0).contains("CLIMB OUT WITH 440"), "at the way up: the key and the hoard")
	_check(FieldDescent.hud_line(v, Vector2(0, 0), compass, 8.0).contains("DOWN TO FLOOR 3"), "resting: deeper or up")


func _lantern() -> void:
	for f in GameNames.FIELDS.size():
		for st in [FieldLantern.MOTH, FieldLantern.HELD, FieldLantern.LOST]:
			var b: PackedStringArray = FieldLantern.banner(st, f)
			_check(not b[0].is_empty() and b[1].begins_with("BROTHER MOTH: "), "Brother Moth speaks in field %d at turn %d" % [f, st])
	_check(FieldLantern.banner(FieldLantern.WAVE, 0)[0].is_empty(), "a plain wave has no banner")
	var compass := PackedStringArray(["EAST", "SOUTH-EAST", "SOUTH", "SOUTH-WEST", "WEST", "NORTH-WEST", "NORTH", "NORTH-EAST"])
	var lit := PackedFloat32Array([1000, 1000, 2, 65, 6000, 8000, 2, 0, 0, 0, 0])
	_check(FieldLantern.hud_line(lit, Vector2(1100, 1000), compass, 8.0) == "THE LANTERN 75%  WAVE 2 / 3  1:05  KEEP THEM OFF THE FLAME", "lit and near: health, wave, time")
	_check(FieldLantern.hud_line(lit, Vector2(1000 + FieldLantern.NEAR_PX + 10.0, 1000), compass, 8.0).is_empty(), "lit and far: no line")
	var set_down := PackedFloat32Array([1000, 1000, 1, 120, 0, 0, 0, 0, 0, 0, 0])
	_check(FieldLantern.hud_line(set_down, Vector2(1000, 1800), compass, 8.0) == "A PILGRIM'S LANTERN IS BESET 100 YARDS NORTH: GO TO IT", "set down: which way and how far")
	_check(FieldLantern.hud_line(PackedFloat32Array(), Vector2.ZERO, compass, 8.0).is_empty(), "no lantern, no line")
	var hud := FieldHud.new()
	var room: float = FieldHud.W - 2.0 * FieldHud.BANNER_CLEAR_PX
	var rows: PackedStringArray = hud._banner_lines(FieldLantern.banner(FieldLantern.HELD, 4)[1], room)
	var fits: bool = rows.size() >= 2
	for r in rows:
		fits = fits and hud._width(r) <= room
	_check(fits and " ".join(rows) == FieldLantern.banner(FieldLantern.HELD, 4)[1], "Brother Moth's long words break into rows clear of the map, none lost")
	hud.free()


func _hud() -> void:
	var hud := FieldHud.new()
	_check(FieldHud.clock(20 * 125) == "2:05", "the clock reads minutes and seconds")
	_check(FieldHud.TIDE_EVERY_TICKS == 36000 and FieldHud.TIDE_LEN_TICKS == 6000, "a tide every 30 minutes for 5")
	_check(RealmLink.potion_name(0) == "HEALING DRAUGHT", "names come from the core's tables")
	_check(String(RealmLink.skill_info(1)["name"]) == "PROVOKE" and RealmLink.class_name(5) == "PALADIN", "skill and class names")
	# 28 Dec polish: a NOVICE below level 10 is named and drawn as the class she chose; one level on the HUD.
	_check(FieldHud.who_text({"class": 0, "job": -1}, 1) == "KNIGHT" and FieldHud.who_text({"class": 0, "job": -1}, -1) == "NOVICE", "a novice is named by the class she chose")
	_check(FieldHud.who_text({"class": 2, "job": -1}, 1) == "MAGE", "past level 10 the rules' class is named")
	_check(FieldHud.lock_lines(2, 0, 6) == PackedStringArray(["HALBERDIER", "LEVEL 10"]) and FieldHud.lock_lines(2, 0, 1) == PackedStringArray(["KNIGHT AT", "LEVEL 10"]), "a novice's third box says when her class opens")
	_check(FieldHud.lock_lines(2, 1, 1) == PackedStringArray(["OPENS AT", "LEVEL 40"]), "a knight's third box opens at 40")
	_check(RealmClient.look_class(0, 3) == 3 and RealmClient.look_class(0, -1) == 0 and RealmClient.look_class(4, 3) == 4, "she is drawn in the look she chose while a novice")
	_check(FieldHud.SKILL_SHORT.has("SECOND WIND"), "SECOND WIND has a short name for its box")
	_check(RealmClient.class_line(0, 1, 9, 10).contains("AS A KNIGHT") and RealmClient.class_line(0, 1, 8, 9).is_empty() and RealmClient.class_line(1, 1, 9, 10).is_empty() and RealmClient.class_line(0, -1, 9, 10).is_empty(), "a novice reaching 10 is told her class comes with the next field")
	_check(FieldHud.downed_line(2).begins_with("An ally") and FieldHud.downed_line(0).begins_with("No one"), "struck down alone, she is not told an ally can raise her")
	var zones := PackedFloat32Array([1000.0, 1000.0, 200.0, 0.0, 5000.0, 5000.0, 150.0, -1.0])
	_check(RealmClient.ring_place(zones, Vector2(1100, 1000)) == RealmClient.PLACE_SAFE, "inside a quiet zone is safe")
	_check(RealmClient.ring_place(zones, Vector2(1000 + 200 + FieldWorld.NEUTRAL_PX - 1.0, 1000)) == RealmClient.PLACE_RING, "just inside the ring's outer edge is the ring")
	_check(RealmClient.ring_place(zones, Vector2(1000 + 200 + FieldWorld.NEUTRAL_PX + 1.0, 1000)) == RealmClient.PLACE_OPEN, "past the ring is the open field")
	_check(RealmClient.ring_place(zones, Vector2(5000, 5100)) == RealmClient.PLACE_SAFE and RealmClient.ring_place(PackedFloat32Array(), Vector2(5000, 5100)) == RealmClient.PLACE_OPEN, "every zone counts; no zones, open field")
	hud.free()
	# The way in and the fall.
	_check(FieldScreens.LORE.size() == GameNames.FIELDS.size(), "a line of lore for every field")
	_check(FieldScreens.wrap("AB CD EF", 5) == PackedStringArray(["AB CD", "EF"]), "lore wraps at spaces")
	_check(FieldScreens.tip(0.0, "F", "M").contains("HOLD F") and FieldScreens.tip(24.0, "F", "M") == "PRESS M FOR THE FIELD MAP.", "tips name her keys")
	_check(FieldScreens.fall_alpha(1.0) == 1.0 and FieldScreens.fall_alpha(7.5) == 0.5 and FieldScreens.fall_alpha(9.0) == 0.0 and FieldScreens.fall_alpha(-1.0) == 0.0, "the fall shows, then fades")
	_grave()
	_tales()
	# Gathering nodes: the prompt within reach, her work, a spent node's words, nothing out of reach (eleven numbers
	# a node: the last five a fishing spot's line and reel).
	var nodes := PackedFloat32Array([100, 100, 0, 0, 0.5, 3, 0, 0, 0, 0, 0, 300, 100, 1, 0, 0, -1, 0, 0, 0, 0, 0,
		500, 100, 2, 1, 0, -1, 0, 0, 0, 0, 0])
	_check(FieldNodes.STRIDE == 11, "eleven numbers a node")
	var p: Dictionary = FieldNodes.prompt(nodes, 2, Vector2(110, 100), "F", 3)
	_check(String(p.get("line", "")) == "PRESS AND HOLD F  MINE THE EMBER VEIN" and is_equal_approx(float(p["work"]), 0.5), "a vein's prompt and her work: %s" % p)
	p = FieldNodes.prompt(nodes, 2, Vector2(300, 120), "F", 3)
	_check(String(p.get("line", "")) == "PRESS AND HOLD F  GATHER BOG IRON" and float(p["work"]) < 0.0, "a seam is named by its field: %s" % p)
	p = FieldNodes.prompt(nodes, 2, Vector2(500, 100), "F", 3)
	_check(String(p.get("line", "")) == "THE NIGHTSHADE IS PICKED  IT GROWS BACK", "a spent node's words: %s" % p)
	_check(FieldNodes.prompt(nodes, 2, Vector2(200, 100), "F", 3).is_empty(), "no prompt out of reach")
	_check(FieldNodes.prompt(nodes, 2, Vector2(100, 100), "F", 4)["work"] < 0.0, "another hero's work is not hers")
	# A fishing spot (rules 6, fishing): cast, wait, the bite to strike, the reel with its gauge.
	var spot := PackedFloat32Array([100, 100, 3, 0, 0, -1, 0, 0, 0, 0, 0])
	_check(String(FieldNodes.prompt(spot, 0, Vector2(100, 100), "F", 3)["line"]) == "PRESS F  CAST YOUR LINE", "a free spot asks for a cast")
	spot[5] = 3
	spot[6] = FieldNodes.LINE_WAIT
	_check(String(FieldNodes.prompt(spot, 0, Vector2(100, 100), "F", 3)["line"]).begins_with("WAIT FOR THE BITE"), "her line waits")
	spot[6] = FieldNodes.LINE_BITTEN
	p = FieldNodes.prompt(spot, 0, Vector2(100, 100), "F", 3)
	_check(String(p["line"]) == "A BITE!  PRESS F NOW" and bool(p["bite"]), "the bite: strike now: %s" % p)
	_check(String(FieldNodes.prompt(spot, 0, Vector2(100, 100), "F", 4)["line"]) == "PRESS F  CAST YOUR LINE", "another's bite is not hers")
	spot[6] = FieldNodes.LINE_REEL
	spot[7] = 0.4
	spot[8] = 0.45
	spot[9] = 0.1
	spot[10] = 0.6
	p = FieldNodes.prompt(spot, 0, Vector2(100, 100), "F", 3)
	_check(p.has("reel") and (p["reel"] as PackedFloat32Array).size() == 4 and is_equal_approx(float(p["work"]), 0.6), "the reel's gauge and its catch bar: %s" % p)
	# The reel's numbers come from the core through the bridge: a steady hand lands what it plays.
	var reel: PackedInt64Array = RealmLink.reel_new(77, 10, 5)
	var n: int = 0
	while reel[9] == int(LifeNames.tables()["reel_going"]) and n < int(LifeNames.tables()["reel_max_steps"]):
		reel = RealmLink.reel_step(reel, RealmLink.reel_hand(reel))
		n += 1
	_check(reel[9] == int(LifeNames.tables()["reel_landed"]) and n > 40, "a steady hand lands the bridge's reel in %d steps" % n)
	_check(RealmLink.reel_step(PackedInt64Array([1, 2]), true).is_empty(), "numbers that are not a reel step to nothing")
	_check(IdleWatch.clock(299.2) == "5:00" and IdleWatch.clock(61.0) == "1:01", "the idle warning counts down in minutes")


## The gravestone (rules 7): her own from the hero view, what the fall's screen and the HUD say of it, the corner
## map's mark held at its edge, the settings' FLEE (and QUIT GAME in a field) asking twice, the gate's question
## while a stone stands, the field map's countdown.
func _grave() -> void:
	_check(FieldGrave.mine({}, 0).is_empty() and FieldGrave.mine({"grave_left": 0, "grave_field": 0}, 0).is_empty(), "no stone stands until one is raised")
	var view := {"grave_left": 20 * 845, "grave_field": 2, "grave_x": 4440.0, "grave_y": 3560.0, "grave_coin": 312, "grave_xp": 1240, "grave_hold": 10}
	var g: Dictionary = FieldGrave.mine(view, 2)
	_check(g["at"] == Vector2(4440, 3560) and is_equal_approx(float(g["secs"]), 845.0) and bool(g["here"]) and int(g["coin"]) == 312 and int(g["xp"]) == 1240, "her stone is read from the hero view: %s" % g)
	_check(not bool(FieldGrave.mine(view, 0)["here"]), "a stone in another field is not here")
	_check(FieldGrave.STANDS_S == 900.0 and FieldGrave.TAKE_PX == 40.0 and FieldGrave.HOLD_TICKS == 20.0, "fifteen minutes, 40 px, a second's hold (the core's GRAVE_TICKS, GRAVE_PX, GRAVE_HOLD)")
	_check(FieldGrave.clock(845.0) == "14:05" and FieldGrave.clock(59.2) == "1:00" and FieldGrave.clock(-3.0) == "0:00", "the countdown reads minutes and seconds")
	var woke := Vector2(4000, 4000)
	_check(FieldGrave.bearing(woke, g["at"]) == "39 YARDS NORTH-EAST" and FieldGrave.bearing(woke, g["at"], true) == "39 NE", "which way her stone lies: %s" % FieldGrave.bearing(woke, g["at"]))
	_check(FieldGrave.bearing(woke, Vector2(4000, 4300)) == "19 YARDS SOUTH" and FieldGrave.bearing(woke, Vector2(3000, 4000), true) == "63 W", "south is down the field, west to its left")
	_check(FieldGrave.holds(312, 1240) == "312 COIN, 1,240 XP AND YOUR BAG" and FieldGrave.holds(0, 0) == "YOUR BAG" and FieldGrave.holds(0, 7) == "7 XP AND YOUR BAG", "what a stone holds, in words")
	# The fall's screen: what she dropped, where it lies, how long she has, where she wakes.
	var fl: PackedStringArray = FieldScreens.fall_lines(312, 1240, 3, FieldGrave.fall_lines(g, woke, "F"))
	_check(fl.size() == 5 and fl[1] == "YOU DROPPED 312 COIN, 1,240 XP AND YOUR BAG" and fl[2] == "IT LIES AT YOUR GRAVESTONE, 39 YARDS NORTH-EAST OF HERE"
		and fl[3] == "HOLD F THERE WITHIN 14:05, OR IT IS GONE" and fl[4] == "YOU WAKE AT YOUR WAYSTONE", "the fall says what was dropped, where the grave is and for how long: %s" % fl)
	var away: PackedStringArray = FieldGrave.fall_lines(FieldGrave.mine(view, 0), woke, "F")
	_check(away[0] == "IT LIES AT YOUR GRAVESTONE IN THE MOON MARSH", "a stone in another field is named by its field: %s" % away)
	var bare: PackedStringArray = FieldScreens.fall_lines(0, 0, 7)
	_check(bare.size() == 3 and bare[1] == "YOU DROPPED YOUR BAG" and bare[2] == "YOU WAKE AT THE GATE", "an empty haul, no waystone: %s" % bare)
	var hud := FieldHud.new()
	for line in fl:
		_check(hud._width(line) <= FieldHud.W - 16.0, "a fall line fits the screen: %s" % line)
	hud.free()
	# Beside it: the prompt, then her hold as work done; out of reach, or in another field, nothing.
	var p: Dictionary = FieldGrave.prompt(g, Vector2(4440, 3590), "F")
	_check(String(p.get("line", "")) == "TAKING BACK WHAT YOU LEFT HERE" and is_equal_approx(float(p["work"]), 0.5), "her hold at her stone shows as work: %s" % p)
	view["grave_hold"] = 0
	p = FieldGrave.prompt(FieldGrave.mine(view, 2), Vector2(4440, 3590), "F")
	_check(String(p.get("line", "")) == "HOLD F  TAKE BACK ALL YOU LEFT HERE" and float(p["work"]) < 0.0, "beside her stone the HUD says what holding does: %s" % p)
	_check(FieldGrave.prompt(FieldGrave.mine(view, 2), Vector2(4440, 3601), "F").is_empty() and FieldGrave.prompt(FieldGrave.mine(view, 0), Vector2(4440, 3590), "F").is_empty(), "no prompt from 41 px or in another field")
	# The corner map: the stone's mark stays inside the window when the stone is far.
	_check(FieldMini.held(FieldMini.RECT.get_center() + Vector2(3, -4)) == FieldMini.RECT.get_center() + Vector2(3, -4), "a near stone is marked where it is")
	var far: Vector2 = FieldMini.held(FieldMini.RECT.get_center() + Vector2(400, -200))
	_check(FieldMini.RECT.grow(-4.0).has_point(far) and far.x > FieldMini.RECT.get_center().x + 20.0 and far.y < FieldMini.RECT.get_center().y, "a far stone's mark is held at the window's edge, on its side: %s" % far)
	# Her gravestone taken back or lost, as the HUD tells it.
	_check(RealmClient.grave_said(RealmClient.GRAVE_TAKEN, 312, 1240) == "YOU TOOK BACK 312 COIN, 1,240 XP AND YOUR BAG", "taking it back is told")
	_check(RealmClient.grave_said(RealmClient.GRAVE_LOST, 40, 0) == "YOUR GRAVESTONE CRUMBLED. LOST FOR GOOD: 40 COIN AND YOUR BAG", "a lost stone is told")
	# FLEE in the settings (one panel in town and field): in a field it says what it costs and asks twice; moving
	# off it or pressing anything else takes the question back.
	var sp := SettingsPanel.new()
	sp.opened()
	var tab0: int = SettingsPanel.last_tab
	var probe := FleeProbe.new()
	sp.field = probe
	_check(sp.asks_twice("flee") and sp.asks_twice("quit") and not sp.asks_twice("resume") and not sp.asks_twice("heroes"), "in a field FLEE and QUIT GAME ask twice")
	sp.press_body("flee")
	_check(sp.armed == "flee" and probe.fled == 0, "the first press on FLEE only arms it")
	sp.on_hover("resume", Vector2.ZERO)
	_check(sp.armed.is_empty(), "moving off FLEE takes the question back")
	sp.press_body("flee")
	sp.press_body("tab:%d" % SettingsPanel.TAB_SOUND)
	_check(sp.armed.is_empty() and sp.tab == SettingsPanel.TAB_SOUND and probe.fled == 0, "so does pressing anything else")
	sp.press_body("flee")
	sp.on_hover("flee", Vector2.ZERO)
	sp.press_body("flee")
	_check(probe.fled == 1 and sp.armed.is_empty(), "the second press flees")
	_check(sp.flee_label() == "FLEE: DIE HERE, DROP ALL" and sp.cost_of("flee") == PackedStringArray(["FLEEING IS DYING WHERE YOU STAND: ALL YOU CARRY STAYS AT YOUR GRAVESTONE HERE.",
		"TAKE IT BACK WITHIN 15 MINUTES, OR IT IS GONE.   THE GATE AND A WAYSTONE KEEP IT ALL."]), "FLEE says what it costs in a field: %s" % sp.cost_of("flee"))
	sp.hover_id = ""
	_check(sp.cost_lines().is_empty() and sp.cost_of("resume").is_empty(), "no button picked: the line over the buttons is the grey one")
	sp.pick("flee")
	_check(sp.cost_lines() == sp.cost_of("flee"), "picked by the pointer or the keys, FLEE's cost is over the buttons")
	# Quitting from a field is fleeing (a lost connection): QUIT GAME says so and asks twice there.
	sp.press_body("quit")
	_check(sp.armed == "quit" and sp.cost_lines() == sp.cost_of("quit") and sp.cost_of("quit")[0] == "QUITTING HERE IS FLEEING: YOU DIE WHERE YOU STAND, AND ALL YOU CARRY STAYS AT YOUR GRAVESTONE."
		and sp.cost_of("quit")[1] == sp.cost_of("flee")[1], "the first press on QUIT GAME in a field only arms it, and says it is fleeing: %s" % sp.cost_of("quit"))
	sp.on_hover("", Vector2.ZERO)
	_check(sp.armed.is_empty(), "moving off QUIT GAME takes the question back")
	# Every word fits: the labels their buttons, the lines the panel (PanelBase.paint insets its body by 14 px a side).
	var room: float = sp.frame_rect.size.x - 28.0
	var fits: bool = UiKit.text_width("PRESS AGAIN TO FLEE", 12) <= SettingsPanel.FLEE_W - 12.0 and UiKit.text_width("PRESS AGAIN: QUIT", 14) <= SettingsPanel.QUIT_W - 12.0
	for stones: bool in [true, false]:
		sp.stones = stones
		fits = fits and UiKit.text_width(sp.flee_label(), 12) <= SettingsPanel.FLEE_W - 12.0
		for id: String in ["flee", "quit"]:
			for line in sp.cost_of(id):
				fits = fits and UiKit.text_width(line, 11) <= room
	_check(fits and UiKit.text_width(sp.grey_line(), 11) <= room, "FLEE's and QUIT GAME's words fit their buttons and the panel")
	sp.stones = false
	_check(sp.flee_label() == "FLEE: LOSE THIS RUN'S HAUL" and sp.cost_of("flee") == PackedStringArray(["NOTHING IS BANKED WHEN YOU FLEE: WHAT THIS RUN BROUGHT IS LOST.   YOUR BAG IS NOT TOUCHED."])
		and sp.cost_of("quit").size() == 1, "and in a vault, where no stone is raised: %s" % sp.cost_of("flee"))
	# Outside a field FLEE is grey and QUIT GAME quits at once: neither asks, neither costs.
	sp.field = null
	sp.stones = true
	_check(not sp.asks_twice("flee") and not sp.asks_twice("quit") and sp.cost_of("flee").is_empty() and sp.cost_of("quit").is_empty(), "outside a field nothing asks twice")
	sp.press_body("flee")
	_check(sp.armed.is_empty() and probe.fled == 1, "a grey FLEE does nothing")
	SettingsPanel.last_tab = tab0
	probe.free()
	sp.free()
	# The gate's question: the gate keeps what she carries, but a stone of hers in this field stays behind on its clock.
	_check(FieldHud.gate_lines(false, true, {}, "F") == PackedStringArray(["LEAVE THE FIELD BY THE GATE?", "PRESS F TO LEAVE, KEEPING ALL YOU CARRY"]), "no stone: the gate asks in two lines")
	var gl: PackedStringArray = FieldHud.gate_lines(false, true, g, "F")
	_check(gl.size() == 3 and gl[1] == "PRESS F TO LEAVE, KEEPING ALL YOU CARRY" and gl[2] == "YOUR GRAVESTONE STAYS HERE: 14:05 LEFT", "her stone in this field: the gate says it stays, and for how long: %s" % gl)
	_check(FieldHud.gate_lines(false, true, FieldGrave.mine(view, 0), "F").size() == 2, "a stone in another field is not this gate's to tell")
	_check(FieldHud.gate_lines(true, true, g, "F") == PackedStringArray(["THE GATE IS OPEN", "WALK SOUTH THROUGH IT", "YOUR GRAVESTONE STAYS HERE: 14:05 LEFT"]), "after her yes the stone's line stays")
	_check(FieldHud.gate_lines(false, false, g, "F")[1] == "YOU HAVE ONLY JUST COME THROUGH: STEP AWAY FIRST", "too soon is still said first")
	var ghud := FieldHud.new()
	for ready: bool in [true, false]:
		for line in FieldHud.gate_lines(false, ready, g, "F"):
			_check(ghud._width(line) <= FieldHud.W - 30.0, "a line of the gate's question fits the screen: %s" % line)
	ghud.free()
	# The field map zooms and slides, and cuts its marks at its square's edge: her stone's countdown stays inside.
	var gmap := FieldMap.new()
	gmap.grave = g
	var cw: float = FieldMap._width(FieldGrave.clock(845.0))
	var corner: Vector2 = gmap.at(Vector2.ZERO)
	_check(gmap.shows_grave() and gmap.clock_at(Vector2(200, 100), cw) == Vector2(206, 95), "her stone's countdown stands right of its mark, a little over it")
	_check(is_equal_approx(gmap.clock_at(Vector2(corner.x + FieldMap.SIDE - 8.0, 100), cw).x + cw, corner.x + FieldMap.SIDE - 14.0), "left of it where the square's edge would cut it")
	_check(gmap.clock_at(Vector2(200, corner.y + 1.0), cw).y == corner.y and gmap.clock_at(Vector2(200, corner.y + FieldMap.SIDE), cw).y == corner.y + FieldMap.SIDE - FieldMap.KEY_PITCH, "and never over the square's top or bottom")
	gmap.grave = FieldGrave.mine(view, 0)
	_check(not gmap.shows_grave(), "a stone in another field is not on this field's map")
	gmap.free()
	# The gateway's word of her stone (WorldWire K_GRAVE), as the shell's panels say it.
	var b := StreamPeerBuffer.new()
	b.big_endian = false
	b.put_u8(WorldWire.K_GRAVE)
	b.put_u64(77)
	b.put_u8(WorldWire.GRAVE_FELL)
	b.put_u8(1)
	b.put_u16(4100)
	b.put_u16(7950)
	b.put_u32(871)
	b.put_u64(300)
	b.put_u64(120)
	b.put_u64(5000)
	b.put_u16(12)
	b.put_u16(4)
	b.seek(0)
	var d: Dictionary = {}
	WorldWire.decode_body(b, d)
	_check(int(d["k"]) == WorldWire.K_GRAVE and int(d["hero"]) == 77 and int(d["why"]) == WorldWire.GRAVE_FELL and int(d["field"]) == 1 and int(d["x"]) == 4100 and int(d["y"]) == 7950
		and int(d["left"]) == 871 and int(d["coin"]) == 300 and int(d["xp"]) == 120 and int(d["bag_coin"]) == 5000 and int(d["items"]) == 12 and int(d["stacks"]) == 4 and b.get_position() == b.get_size(),
		"the gateway's gravestone message is read whole: %s" % d)
	var words: PackedStringArray = Shell.grave_words(d, 871, "F")
	_check(words == PackedStringArray(["YOUR GRAVESTONE STANDS IN THE HANGED WOOD", "IT HOLDS 5,300 COIN, 120 XP AND YOUR BAG", "HOLD F AT IT WITHIN 14:31, OR IT IS GONE"]), "the return panel's three lines: %s" % words)
	var ask: Array = WorldWire.grave(77)
	_check(int(ask[0]) == WorldWire.T_WORLD and (ask[1] as PackedByteArray).size() == 9 and (ask[1] as PackedByteArray)[0] == WorldWire.Q_GRAVE, "asking for her gravestone is sub-request 9 and her hero")


func _input() -> void:
	_check(RealmClient._dir_code(0, 0) == 0 and RealmClient._dir_code(1, 0) == 1 and RealmClient._dir_code(0, 1) == 3, "direction codes")
	_check(RealmClient._dir_code(-1, -1) == 6 and RealmClient._dir_code(1, -1) == 8, "diagonal direction codes")
	# The BLOOD MARK's rite (rules section 14): its key holds interact and the mark, and the module sends the core's
	# IN_INTERACT (0x80) and IN_MARK (0x4000) in the one input word; plain interact sends no mark.
	var rite: int = RealmClient.held_buttons(func(a: String) -> bool: return a == "mark")
	_check(rite == RealmClient.BTN_INTERACT | RealmClient.BTN_MARK, "the rite's key holds interact and the mark: %d" % rite)
	var word: int = RealmLink.input_word(0, rite)
	_check(word & 0x4000 != 0 and word & 0x80 != 0, "the input word carries IN_MARK and interact: %x" % word)
	var bank: int = RealmLink.input_word(0, RealmClient.held_buttons(func(a: String) -> bool: return a == "interact"))
	_check(bank & 0x80 != 0 and bank & 0x4000 == 0, "plain interact sends no mark: %x" % bank)
	# Emotes in the field (13 Dec 2026): the buttons' bits 8 to 11 name one; the word carries IN_EMOTE (0x8000) and its
	# number in byte 1's bits 0 to 2 (the card pick's until the deck left).
	var dance: int = RealmLink.input_word(3, 4 << RealmClient.BTN_EMOTE_SHIFT)
	_check(dance & 0x8000 != 0 and (dance >> 8) & 7 == 3 and dance & 0x0F == 3, "DANCE is bit 15 and 3 in those bits, walking on: %x" % dance)
	_check(RealmLink.input_word(0, 0) & 0x8700 == 0, "no emote, no emote bits")
	var emoter := RealmClient.new()
	_check(emoter.emote("weep") and emoter._emote_latch == 8 and not emoter.emote("sing"), "the field's emote keys latch WEEP as 8; no such emote does nothing")
	emoter.free()
	_check(RealmClient.EMOTE_KEYS.size() == TownEmotes.NAMES.size(), "a key for every emote")
	_check(ShellSettings.key("mark") == KEY_G and ShellSettings.key("interact") == KEY_F, "the rite has its own rebindable key")
	_check(ShellSettings.key("map") == KEY_M, "the field map has its own rebindable key")
	var fm := FieldMap.new()
	_check(not fm.visible and fm.at(Vector2.ZERO) == Vector2(122, 17) and fm.at(Vector2(16384, 16384)).is_equal_approx(Vector2(358, 253)), "the field map fits the field in its square")
	# The map's zoom and slide (12 Dec 2026): the wheel closes on the point under it, a drag slides, never past the edge.
	fm.hero_at = Vector2(6000, 12000)
	fm.zoom_by(-1)
	_check(is_equal_approx(fm.zoom, 2.0) and fm.follows and fm.at(fm.hero_at).is_equal_approx(Vector2(240, 135)), "one step in, the map closes on her: %s" % fm.at(fm.hero_at))
	fm.zoom_by(-1, Vector2(300, 60))
	var under: Vector2 = fm.field_at(Vector2(300, 60))
	fm.zoom_by(-1, Vector2(300, 60))
	_check(is_equal_approx(fm.zoom, 8.0) and not fm.follows and fm.field_at(Vector2(300, 60)).distance_to(under) < 1.0, "the wheel keeps the point under the pointer: %s %s" % [under, fm.field_at(Vector2(300, 60))])
	fm.zoom_by(-1)
	_check(is_equal_approx(fm.zoom, 8.0), "the map's closest zoom is 8")
	var c0: Vector2 = fm.centre
	fm.pan_px(Vector2(-10, 0))
	_check(is_equal_approx(fm.centre.x, c0.x - 10.0 / (FieldMap.SIDE * 8.0) * FieldMap.FIELD_PX) and is_equal_approx(fm.centre.y, c0.y), "a drag slides the map")
	fm.pan_px(Vector2(-100000, 100000))
	_check(fm.centre.is_equal_approx(Vector2(1024, 16384 - 1024)), "the map never slides past the field's edge: %s" % fm.centre)
	fm.reset_view()
	_check(is_equal_approx(fm.zoom, 1.0) and fm.follows and fm.at(Vector2.ZERO) == Vector2(122, 17), "a right click shows the whole field again")
	fm.pan_px(Vector2(40, 40))
	_check(fm.at(Vector2.ZERO) == Vector2(122, 17), "the whole field does not slide")
	fm.free()
	# The field's zooms: the wheel and + - step through them, two further out than the 1 2 3 keys go.
	_check(ShellSettings.ZOOMS.size() == ShellSettings.ZOOM_NAMES.size() and ShellSettings.ZOOMS.max() > RealmClient.KEY_ZOOMS.max(), "there is a zoom further out than the keys'")
	_check(ShellSettings.zoom_step(4, 1) == 6 and ShellSettings.zoom_step(8, 1) == 8 and ShellSettings.zoom_step(1, -1) == 1 and ShellSettings.zoom_step(2, -1) == 1, "zoom steps stay inside the list")
	_check(ShellSettings.nearest_zoom(5) == 4 and ShellSettings.nearest_zoom(32) == 8 and ShellSettings.nearest_zoom(0) == 1, "a saved zoom is one of the list")
	# The gate's guard (the double load of 12 Dec 2026): a step south at the gate needs her yes.
	_check(RealmClient.gate_move(3, true, false) == 0 and RealmClient.gate_move(2, true, false) == 1 and RealmClient.gate_move(4, true, false) == 5, "a step south at the gate is held back (she still slides east and west)")
	_check(RealmClient.gate_move(7, true, false) == 7 and RealmClient.gate_move(1, true, false) == 1 and RealmClient.gate_move(3, false, false) == 3 and RealmClient.gate_move(3, true, true) == 3, "north, east, away from the gate and after her yes nothing is held back")
	_check(RealmClient.GATE_GUARD_PX >= 48.0 * 2.0, "the ring is wider than the core's 48 px gate")
	var rc := RealmClient.new()
	_check(rc._gate_guard(3, 0.0) == 0 and not rc._gate_asking, "before she appears no step south goes out")
	rc._world_info = {"sites": PackedFloat32Array([8192, 16288, 8000, 8000])}
	rc._info = {"alive": true}
	rc._hero_ready = true
	rc._hero_to = Vector2(8192, 16288 - 90)
	_check(rc._gate_guard(3, 10.0) == 0 and rc._gate_asking, "she appears inside the ring holding south: held back, and asked")
	_check(not rc.confirm_leave(), "her yes is not taken where she appeared (she has not stepped away)")
	_check(rc._gate_guard(3, 30.0) == 0, "however long she waits there")
	rc._hero_to = Vector2(8192, 16288 - 200)
	_check(rc._gate_guard(3, 10.5) == 3 and not rc._gate_asking, "outside the ring she walks south freely")
	_check(not rc.can_leave(11.0) and rc.can_leave(12.5), "her yes waits out the cooldown")
	rc._hero_to = Vector2(8192, 16288 - 60)
	_check(rc._gate_guard(3, 13.0) == 0 and rc._gate_asking and rc.can_leave(13.0), "back at the gate she is asked again")
	rc._gate_yes_until = 13.0 + RealmClient.GATE_YES_S
	_check(rc._gate_guard(3, 14.0) == 3 and not rc._gate_asking, "after her yes the step south goes through")
	_check(rc._gate_guard(3, 13.5 + RealmClient.GATE_YES_S) == 0, "a yes she does not use runs out")
	rc._gate_yes_until = 100.0
	rc._hero_to = Vector2(8192, 16288 - 200)
	rc._gate_guard(7, 20.0)
	rc._hero_to = Vector2(8192, 16288 - 60)
	_check(rc._gate_guard(3, 21.0) == 0, "walking away takes her yes back")
	# Beside her own gravestone (rules 7) the interact key is the stone's: the gate takes no yes until it is taken back.
	rc._t0_us = Time.get_ticks_usec() - 60 * 1000000
	rc._gate_yes_until = -1.0
	rc._hud.hero_at = rc._hero_to
	rc._world_info["field"] = 0
	rc._info = {"alive": true, "grave_left": 6000, "grave_field": 0, "grave_x": rc._hero_to.x + 30.0, "grave_y": rc._hero_to.y}
	_check(rc.can_leave(rc._now()) and rc.by_grave() and not rc.confirm_leave() and rc._gate_yes_until < 0.0, "beside her own gravestone the gate takes no yes")
	rc._info["grave_x"] = rc._hero_to.x + 300.0
	_check(not rc.by_grave() and rc.confirm_leave() and rc._gate_yes_until > 60.0, "away from her stone her yes is taken")
	rc._info["grave_x"] = rc._hero_to.x + 30.0
	rc._info["grave_field"] = 3
	_check(not rc.by_grave(), "a stone in another field is never beside her")
	# Never in the tree, so its own nodes are not its children yet: freed by hand.
	for n: Node in [rc._world, rc._camera, rc._soil, rc._ground, rc._sites, rc._map, rc._mini, rc._props, rc._fx_under, rc._fx_over, rc._hero, rc._hud, rc._tale, rc._air, rc._sound, rc._settings_layer, rc._splats]:
		n.free()
	rc.free()
	# The portraits (12 Dec 2026, "the characters seem unaligned"): one scale, centred in the box, feet on its bottom edge.
	var at := Vector2(300, 200)
	var feet: Dictionary = {}
	var mids: Dictionary = {}
	var tallest: float = 0.0
	for hc in range(1, FieldArt.CLASSES.size()):
		for hr in FieldArt.RACES.size():
			var pic: Array = UiArt.hero_picture(hc, hr)
			var dst: Rect2 = UiArt.hero_rect(pic[1], at, 100.0)
			feet[dst.end.y] = true
			mids[roundf(dst.get_center().x)] = true
			tallest = maxf(tallest, maxf(dst.size.x, dst.size.y))
			_check(absf(dst.size.y - (pic[1] as Rect2).size.y * 100.0 / UiArt.hero_span()) <= 0.5, "hero %d/%d is drawn at the heroes' one scale" % [hc, hr])
			# Another look of her stands in the same place: the part is her race and class's, not the look's.
			var other: Array = UiArt.hero_picture(hc, hr, RealmLooks.varied(hr, hc, 5))
			_check(other[1] == pic[1] and other[0] != pic[0] and (other[0] as Texture2D).get_size() == (pic[0] as Texture2D).get_size(), "hero %d/%d in another look stands where she stood" % [hc, hr])
	_check(feet.size() == 1 and feet.has(250.0), "every hero's feet stand on the box's bottom edge: %s" % str(feet.keys()))
	_check(mids.size() <= 2 and absf(float(mids.keys()[0]) - 300.0) <= 1.0, "every hero is centred in her box: %s" % str(mids.keys()))
	_check(tallest <= 100.5 and tallest >= 99.0, "the tallest hero fills her box and none is cut (%s)" % tallest)
	# One settings panel everywhere: the same buttons, grey where they mean nothing.
	var sp := SettingsPanel.new()
	_check(sp.where() == "title" and not sp.applies("flee") and not sp.applies("heroes") and not sp.applies("logout") and sp.applies("quit") and sp.applies("resume"), "at the title only RESUME and QUIT count")
	sp.field = Node.new()
	_check(sp.where() == "field" and sp.applies("flee") and not sp.applies("heroes") and not sp.applies("logout"), "in the field FLEE counts and the town's buttons are grey")
	_check(not sp.grey_line().is_empty() and SettingsPanel.TABS == (["GAME", "SOUND", "KEYS", "DISPLAY"] as Array[String]), "four tabs and a line that says why")
	sp.field.free()
	sp.free()
	var sites := PackedFloat32Array([0, 0, 500, 500, 100, 100, 900, 900])
	_check(RealmClient.stone_near(sites, Vector2(130, 120)) == 0 and RealmClient.stone_near(sites, Vector2(300, 300)) == -1, "a waystone is near within 48 px")
	var hud := FieldHud.new()
	hud.hero = {"marked": true}
	_check(hud.marked(), "the HUD reads the mark from the hero view")
	hud.free()


## Story encounters: the core's words for every tale, her own picked from the world's floats, and the line told for
## each turn (the twist's line when only the twist has that outcome).
func _tales() -> void:
	var n: int = RealmLink.tale_count()
	_check(n >= 8, "at least eight tales (%d)" % n)
	for k in n:
		var w: Dictionary = FieldTale.words(k)
		_check(not String(w["name"]).is_empty() and (w["lines"] as PackedStringArray).size() == 3 and not String(w["take"]).is_empty(), "tale %d is written whole" % k)
	_check(FieldTale.words(n).is_empty(), "no tale past the last")
	var tales := PackedFloat32Array([100, 200, 0, FieldTale.MET, 3, 40, 900, 900, 2, FieldTale.WAITS, 7, 60])
	var t: Dictionary = FieldTale.mine(tales, 3)
	_check(int(t["kind"]) == 0 and int(t["state"]) == FieldTale.MET and t["at"] == Vector2(100, 200), "her own tale: %s" % t)
	_check(FieldTale.mine(tales, 5).is_empty() and int(FieldTale.mine(tales, 7)["kind"]) == 2, "another's tale is not hers")
	var pilgrim: Dictionary = FieldTale.words(0)
	_check(FieldTale.told_line(0, FieldTale.TOOK, FieldTale.OUT_CHEST) == String((pilgrim["took"] as PackedStringArray)[0]), "the plain end's line")
	_check(FieldTale.told_line(0, FieldTale.TOOK, FieldTale.OUT_AMBUSH) == String((pilgrim["took"] as PackedStringArray)[1]), "the twist's line")
	_check(FieldTale.told_line(0, FieldTale.FADED, 0).contains("gone") and FieldTale.told_line(0, FieldTale.STOOD, FieldTale.OUT_CHEST).contains("paid"), "a fade and a trial are told")
	var card := FieldTale.new()
	var ev := PackedInt32Array([FieldTale.EV_TALE, 3, 0, FieldTale.TOOK, FieldTale.OUT_CHEST, 100, 200, 0])
	_check(card.on_event(ev, 0) == "chest_open", "a chest sounds like a chest")
	card.free()


## The stable: every mount and pet has its row and its pictures, a rider sits at the saddle, a pet trails her and
## FieldBeasts follows the bridge's rows.
func _stable() -> void:
	var mounts: Array = BeastArt.mounts()
	var pets: Array = BeastArt.pets()
	_check(mounts.size() >= 6 and pets.size() >= 8, "the stable has its mounts (%d) and pets (%d)" % [mounts.size(), pets.size()])
	var rarities: Dictionary = {}
	var last_speed: int = 0
	for r: Dictionary in mounts:
		rarities[int(r["rarity"])] = true
		_check(int(r["speed"]) > last_speed, "a rarer mount is faster (%s)" % String(r["name"]))
		last_speed = int(r["speed"])
		var e: Dictionary = BeastArt.mount_entry(int(r["id"]))
		_check(not e.is_empty() and (e["saddle"] as Array).size() == int(e["n"]), "%s has its walk and a saddle a frame" % String(r["name"]))
		_check(BeastArt.beast_row(int(r["beast"])) == r and not BeastArt.way(r).is_empty(), "%s is found by its number" % String(r["name"]))
		for race in BeastArt.RIDER_HIP.size():
			var v: Vector2 = BeastArt.lift(int(r["id"]), race)
			_check(v.y > -2.0 and v.y < 20.0, "a rider of race %d sits on %s (%.1f px up)" % [race, String(r["name"]), v.y])
	_check(rarities.size() == 6, "mounts from common to prismatic")
	for r: Dictionary in pets:
		var e: Dictionary = BeastArt.pet_entry(int(r["id"]))
		_check(not e.is_empty() and e["idle"] != null and int(r["speed"]) == 0, "%s has its walk and idle and no speed" % String(r["name"]))
		_check(BeastArt.beast_row(int(r["beast"])) == r, "%s is found by its number" % String(r["name"]))
	_check(BeastArt.lifts().size() == mounts.size() * BeastArt.RIDER_HIP.size() * 2, "a lift for every mount and race")
	_check(BeastArt.mount_entry(0).is_empty() and BeastArt.pet_entry(99).is_empty(), "no mount 0, no pet 99")
	var spot: Vector2 = BeastArt.pet_spot(Vector2(100, 100), false)
	_check(spot.x < 100.0, "a pet walks behind her")
	var f: Array = BeastArt.pet_follow(Vector2(150, 100), spot, 0.1, false)
	_check((f[0] as Vector2).distance_to(spot) < Vector2(150, 100).distance_to(spot) and bool(f[1]) and bool(f[2]), "a pet trots after her")
	_check(BeastArt.pet_follow(Vector2(900, 100), spot, 0.1, false)[0] == spot, "a pet left far behind is at her heel again")
	var fb := FieldBeasts.new()
	fb.me = 7
	fb.me_at = Vector2(40, 40)
	fb.fill(PackedFloat32Array([7, 0, 0, 2, 1, 0, 1, 1, 9, 300, 300, 0, 3, 1, 0, 1]), 0.1)
	_check(fb.pets.size() == 2 and (fb.pets[7][0] as Vector2).distance_to(BeastArt.pet_spot(Vector2(40, 40), false)) < 1.0, "every hero's pet follows her, her own at her drawn place")
	fb.fill(PackedFloat32Array([7, 0, 0, 2, 0, 0, 1, 1]), 0.1)
	_check(fb.pets.is_empty(), "a pet put away is gone")
	fb.free()


# ---- omens (rules 6): the curse shrines' reach and the HUD's rows of the Blood Moon and a curse
func _omens() -> void:
	var c := PackedFloat32Array([100, 100, FieldCurses.READY, 0, -1, 400, 100, FieldCurses.ASLEEP, 300, -1])
	_check(FieldCurses.ready_near(c, Vector2(120, 110)) == 0, "a resting curse shrine within reach is offered")
	_check(FieldCurses.ready_near(c, Vector2(100, 100 + FieldCurses.TOUCH_PX + 1.0)) == -1, "out of its reach it is not")
	_check(FieldCurses.ready_near(c, Vector2(400, 100)) == -1, "a sleeping shrine is never offered")
	_check(FieldCurses.hud_rows(0.0, 0.0).is_empty(), "no omen, no HUD row")
	var rows: Array = FieldCurses.hud_rows(170.0, 61.0)
	_check(rows.size() == 2 and String(rows[0][0]) == "BLOOD MOON  2:50" and String(rows[1][0]) == "CURSED  1:01", "the moon's banner then her curse's countdown (%s)" % str(rows))
	_check(is_equal_approx(float(rows[1][2]), 61.0 / FieldCurses.CURSE_S), "the curse's bar is the time left")
	_check(Shell.feat_line({"fkind": WorldWire.FEAT_BLOOD_MOON, "field": 0, "heroes": 0, "name": ""}) == Shell.MOON_LINE, "the Blood Moon's realm line")


## The nature sounds (FieldNature, round 6): which loop plays when, the brook found at her side, the calls' rates by
## the hour and the weather, the frogs' croaks taken from what FieldWild draws, and every file there.
func _nature() -> void:
	var clear: PackedFloat32Array = PackedFloat32Array(FieldSky.KINDS[FieldSky.CLEAR])
	var rain: PackedFloat32Array = PackedFloat32Array(FieldSky.KINDS[FieldSky.RAIN])
	var storm: PackedFloat32Array = PackedFloat32Array(FieldSky.KINDS[FieldSky.STORM])
	var gale: PackedFloat32Array = PackedFloat32Array(FieldSky.KINDS[FieldSky.WIND])
	var noon: Dictionary = FieldNature.mix(0, 0.5, clear, INF, false)
	_check(float(noon["rain_light"]) == 0.0 and float(noon["rain_heavy"]) == 0.0 and float(noon["night"]) == 0.0 and float(noon["brook"]) == 0.0, "a clear noon far from water: no rain, crickets or brook")
	_check(float(noon["wind"]) == 0.0, "a clear day's breath of air is the bed's, not a wind")
	var wet: Dictionary = FieldNature.mix(0, 0.5, rain, INF, false)
	_check(float(wet["rain_light"]) > 0.8 and float(wet["rain_heavy"]) == 0.0, "rain is the light rain")
	var st: Dictionary = FieldNature.mix(0, 0.5, storm, INF, false)
	_check(float(st["rain_heavy"]) > 0.9 and float(st["rain_light"]) < 0.1 and float(st["wind"]) > 0.6, "a storm is the downpour and wind")
	_check(float(FieldNature.mix(0, 0.5, gale, INF, false)["wind"]) == 1.0, "the windy weather blows at full")
	_check(float(FieldNature.mix(0, 0.0, clear, INF, false)["night"]) == 1.0, "crickets at midnight on the road")
	_check(float(FieldNature.mix(3, 0.0, clear, INF, false)["night"]) == 0.0 and float(FieldNature.mix(5, 0.0, clear, INF, false)["night"]) == 0.0, "no crickets in the snow or the ash")
	_check(float(FieldNature.mix(0, 0.0, rain, INF, false)["night"]) < 0.2, "rain hushes the crickets")
	_check(float(FieldNature.mix(0, 0.5, clear, 40.0, false)["brook"]) == 1.0 and float(FieldNature.mix(5, 0.5, clear, 40.0, false)["brook"]) == 0.0, "a brook near her sounds, none at the edge")
	_check(is_equal_approx(float(FieldNature.mix(0, 0.5, rain, 40.0, true)["rain_light"]), float(wet["rain_light"]) * FieldNature.FIGHT_DUCK), "a fight ducks the nature")
	# The calls.
	_check(FieldNature.bird_rate(0, 0.5, clear) > 0.1 and FieldNature.bird_rate(0, 0.0, clear) == 0.0, "birds by day, none at night")
	_check(FieldNature.bird_rate(0, 0.15, clear) > FieldNature.bird_rate(0, 0.5, clear), "the dawn chorus is busier than noon")
	_check(FieldNature.bird_rate(0, 0.5, rain) < FieldNature.bird_rate(0, 0.5, clear) * 0.3, "rain hushes the birds")
	_check(FieldNature.bird_rate(5, 0.5, clear) == 0.0, "no songbirds at the world's edge")
	_check(FieldNature.owl_rate(1, 0.0, clear) > 0.0 and FieldNature.owl_rate(1, 0.5, clear) == 0.0, "owls at night only")
	_check(FieldNature.frog_odds(0.0, clear) > FieldNature.frog_odds(0.5, clear) and FieldNature.frog_odds(0.5, rain) == 1.0, "frogs call more at night and all in rain")
	# The brook: from a point beside a brook on the road, the nearest point found is on its middle line, near her.
	var bank := Vector2.INF
	for y in range(0, 60000, 37):
		var q := Vector2(9000.0, float(y))
		var pr: Vector3 = FieldBrook.probe(0, q)
		if pr.x != INF and pr.x > 60.0 and pr.x < 120.0:
			bank = q
			break
	_check(bank != Vector2.INF, "a point 60..120 px off a brook on the road")
	if bank != Vector2.INF:
		var mid: Vector2 = FieldNature.nearest_brook(0, bank)
		_check(mid.x != INF and FieldBrook.probe(0, mid).x < 12.0, "the brook found is in the water (%.1f px off its line)" % FieldBrook.probe(0, mid).x)
		_check(mid.distance_to(bank) < 140.0, "and near her: %.0f px" % mid.distance_to(bank))
	_check(FieldNature.nearest_brook(5, Vector2(9000, 9000)).x == INF, "no brook at the world's edge")
	# FieldWild's croaks: one that began between two frames is heard once, and taken once.
	var wild := FieldWild.new()
	wild._drawn_at = 10.0
	_check(wild._crossed(0.01, 0.0, 10.02) and not wild._crossed(0.05, 0.0, 10.02), "a croak that began since the last frame, not one before")
	wild.croaks.append(Vector2(1, 2))
	var heard: Array = wild.take_sounds()
	_check((heard[0] as PackedVector2Array).size() == 1 and wild.croaks.is_empty(), "the croaks are handed over and forgotten")
	wild.free()
	# The files, and a call and a frame with sound off (no voice taken, nothing breaks).
	for n: String in FieldNature.LOOPS:
		_check(ResourceLoader.exists(FieldNature.DIR + n + ".ogg"), "the %s loop is there" % n)
	for c: String in FieldNature.CALLS:
		for f: String in FieldNature.CALLS[c][0]:
			_check(ResourceLoader.exists(FieldNature.DIR + f + ".ogg"), "the call %s is there" % f)
	var nat := FieldNature.new()
	root.add_child(nat)
	nat.muted = true
	nat.step(0.1, 0, 0.0, storm, bank if bank != Vector2.INF else Vector2.ZERO, PackedVector2Array([Vector2(5, 5)]), PackedVector2Array(), false)
	_check(nat.gains.size() == FieldNature.LOOPS.size() and float(nat.gains["rain_heavy"]) > 0.0, "a frame moves the loops toward the weather")
	nat.call_at("owl", Vector2.ZERO)
	_check(int(nat.played.get("owl", 0)) == 1, "a call is counted even with sound off")
	nat.queue_free()
	# The brooks on the maps (FieldMap.brook_mask, paint_brooks): some cells on the road, each near a brook's line,
	# none at the world's edge, and walls left as they are.
	var mask: PackedByteArray = FieldMap.brook_mask(0)
	var marked: int = 0
	var far: int = 0
	var cell_px: float = FieldMap.FIELD_PX / float(FieldMap.BROOK_GRID)
	for i in mask.size():
		if mask[i] == 1:
			marked += 1
			if marked % 25 == 0:
				var c := (Vector2(float(i % FieldMap.BROOK_GRID), float(i / FieldMap.BROOK_GRID)) + Vector2(0.5, 0.5)) * cell_px
				if FieldBrook.probe(0, c).x > cell_px * 1.5:
					far += 1
	_check(marked > 200 and marked < mask.size() / 8, "the road's brooks mark %d map cells" % marked)
	_check(far == 0, "every brook cell sampled is beside a brook's line (%d far)" % far)
	_check(FieldMap.brook_mask(5).count(1) == 0, "no brooks on the world's edge's map")
	var rgb := PackedByteArray()
	rgb.resize(512 * 512 * 3)
	for i in range(0, rgb.size(), 3):
		rgb[i] = 26 if i < 512 * 3 * 2 else 90
		rgb[i + 1] = 24 if i < 512 * 3 * 2 else 90
		rgb[i + 2] = 30 if i < 512 * 3 * 2 else 90
	var all := PackedByteArray()
	all.resize(mask.size())
	all.fill(1)
	var painted: PackedByteArray = FieldMap.paint_brooks(rgb, all, 0)
	_check(painted[0] == 26 and painted[2] == 30 and painted[512 * 3 * 10] != 90, "brooks are painted on ground, not on walls")
	_check(rgb[512 * 3 * 10] == 90, "the terrain as it came is untouched")
	# The corner map's deer (FieldWild.deer_near): none before the terrain, a few on open ground within the radius,
	# new cells worked out only within the budget.
	var wd := FieldWild.new()
	wd.field = 0
	_check(wd.deer_near(Vector2(8000, 8000), 1500.0, 9999).is_empty(), "no deer before the terrain came")
	var open_rgb := PackedByteArray()
	open_rgb.resize(512 * 512 * 3)
	open_rgb.fill(90)
	wd.ground_rgb = open_rgb
	wd._cells_field = 0
	var none_yet: PackedVector2Array = wd.deer_near(Vector2(8000, 8000), 1500.0, 0)
	var dn: PackedVector2Array = wd.deer_near(Vector2(8000, 8000), 1500.0, 99999)
	_check(none_yet.is_empty() and dn.size() > 3, "deer come as their cells are worked out (%d)" % dn.size())
	var inside_r: bool = true
	for d in dn:
		inside_r = inside_r and d.distance_to(Vector2(8000, 8000)) <= 1500.0
	_check(inside_r, "every deer dot is within the radius")
	wd.free()
	# Plated words keep under the HUD's top row (FieldFx.plate_drop): a plate above the limit moves down to it.
	_check(FieldFx.plate_drop(100.0, 80.0) == 0.0 and is_equal_approx(FieldFx.plate_drop(60.0, 80.0), 20.0), "a plated word under the top row stays, one above it moves down to it")
