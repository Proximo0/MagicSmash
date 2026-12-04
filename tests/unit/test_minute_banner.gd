extends TestCase
## The run minute's banner (ArenaFateView.minute_banner and minute_words, Bestiary.new_kinds_between): the minute's
## omen in place of "MINUTE N", the foes that first come since the last minute banner, standing after the words, and
## the next boss when he is near. A boss's minute keeps its act card.


## Plays nothing while a test arena lives (test_reading_fx's way); _free_arena gives the sounds back.
var _sounds := {}


func _arena() -> Arena:
	if _sounds.is_empty():
		_sounds = Sfx._streams
		Sfx._streams = {}
	var a := Arena.new()
	a.fx = Fx.new()
	a.fx.calm = true
	a.hud = Node2D.new()
	a.time = 10.0
	var w := PackedFloat32Array()
	w.resize(World.W_FLOATS)
	w[World.W_READING] = -1
	a.vw = w
	return a


func _free_arena(a: Arena) -> void:
	for prop: Dictionary in a.get_property_list():
		var v: Variant = a.get(prop["name"])
		if is_instance_valid(v) and v is Node and v != a and (v as Node).get_parent() == null:
			(v as Node).free()
	a.free()
	if not _sounds.is_empty():
		Sfx._streams = _sounds
		_sounds = {}


## The kinds' names, as the banner writes them.
func _names(kinds: Array) -> String:
	var out: PackedStringArray = []
	for t: int in kinds:
		out.append(EnemyView.NAMES[t])
	return ", ".join(out)


## The banner's line under the omen, its parts joined.
func _line(b: Dictionary) -> String:
	var out: PackedStringArray = []
	for part: Array in b.get("line", []):
		out.append(String(part[0]))
	return " | ".join(out)


## Minute `w` starts (World.EV_WAVE: 1 on a boss's minute).
func _tick(a: Arena, w: int, boss: bool = false) -> void:
	ArenaEvents._handle_events(a, [[World.EV_WAVE, 0, 0, w, 1 if boss else 0]])


func test_the_horde_names_its_new_kinds_by_minute() -> void:
	assert_eq(_names(Bestiary.new_kinds_between(1, 2)), "SKELETON, BLOAT")
	assert_eq(_names(Bestiary.new_kinds_between(2, 3)), "ORC BRUTE, RESTLESS COFFIN")
	assert_eq(_names(Bestiary.new_kinds_between(3, 4)), "DARK MAGE, TOMB GUARD")
	assert_eq(_names(Bestiary.new_kinds_between(4, 5)), "WRAITH")
	assert_eq(_names(Bestiary.new_kinds_between(5, 7)), "CURSED TOME, CINDERLING, THE CENSOR", "act II's own kinds come in")
	assert_eq(_names(Bestiary.new_kinds_between(7, 8)), "BONE PRIEST, ASH HOUND")
	assert_eq(_names(Bestiary.new_kinds_between(8, 9)), "", "nothing new at 8:00")
	assert_eq(_names(Bestiary.new_kinds_between(10, 12)), "GARGOYLE, COMET SHARD")
	assert_eq(_names(Bestiary.new_kinds_between(12, 13)), "TEN OF SWORDS")
	assert_eq(_names(Bestiary.new_kinds_between(13, 15)), "")
	assert_eq(_names(Bestiary.new_kinds_between(1, 2, 0.0)), "SKELETON", "job K's kinds held back (Tuning.new_kinds 0)")


func test_a_minute_banner_says_its_omen_not_its_number() -> void:
	var a := _arena()
	_tick(a, 3)
	assert_eq(a.banner.text, Lore.minute_line(2), "the omen is the title")
	assert_eq(a.banner.text, "SOMETHING SCRATCHES IN THE WALLS")
	assert_eq(_names(a.banner.foes), "ORC BRUTE, RESTLESS COFFIN", "the new foes stand in it")
	assert_eq(_line(a.banner), "NEW FOES: ORC BRUTE, RESTLESS COFFIN")
	assert_eq(a.banner.color, ArenaFateView.ACT_INK[0], "in act I's colour")
	assert_eq(a.banner.t, ArenaFateView.MINUTE_SECS)
	for w in range(2, 16):
		if w == 6 or w == 11:
			continue
		var b := ArenaFateView.minute_words(w, Bosses.SCHEDULE, "")
		assert_false(String(b.text).contains("MINUTE"), "minute %d says something else" % w)
		assert_false(String(b.text).is_empty(), "minute %d has its omen" % w)
	_free_arena(a)


func test_the_boss_minute_keeps_the_act_card() -> void:
	var a := _arena()
	_tick(a, 6, true)
	assert_eq(a.banner.act, Lore.act_heading(1), "ACT II's card holds the screen")
	assert_eq(a.banner.text, Lore.act_name(1))
	_tick(a, 11, true)
	assert_eq(a.banner.text, Lore.act_name(2), "and ACT III's")
	_free_arena(a)


func test_the_minute_after_a_boss_names_what_came_with_him() -> void:
	var b := ArenaFateView.minute_words(7, Bosses.SCHEDULE, "")
	assert_eq(_names(b.foes), "CURSED TOME, CINDERLING, THE CENSOR", "the boss's minute had no banner of its own")
	assert_eq(_names(ArenaFateView.minute_words(12, Bosses.SCHEDULE, "").foes), "GARGOYLE, COMET SHARD")


func test_a_near_boss_is_told() -> void:
	var five := ArenaFateView.minute_words(5, Bosses.SCHEDULE, "")
	assert_eq(_line(five), "NEW FOE: WRAITH | THE BONE CHANDELIER COMES AT 5:00", "the minute before him")
	assert_eq(five.line[1][1], ArenaDrawBoss.ARRIVALS[Bestiary.CHANDELIER][2], "in his colour")
	assert_eq(_line(ArenaFateView.minute_words(4, Bosses.SCHEDULE, "")), "NEW FOES: DARK MAGE, TOMB GUARD",
		"two minutes out the new foes have the line")
	assert_eq(_line(ArenaFateView.minute_words(9, Bosses.SCHEDULE, "")), "THE GHOST WRITER COMES AT 10:00",
		"with no new foe, two minutes out")
	assert_eq(_line(ArenaFateView.minute_words(10, Bosses.SCHEDULE, "")), "THE GHOST WRITER COMES AT 10:00")
	assert_eq(_line(ArenaFateView.minute_words(14, Bosses.SCHEDULE, "")), "THE ARCHLICH COMES AT 15:00")
	assert_eq(_line(ArenaFateView.minute_words(15, Bosses.SCHEDULE, "")), "THE ARCHLICH COMES AT 15:00")
	assert_eq(_line(ArenaFateView.minute_words(8, Bosses.SCHEDULE, "")), "NEW FOES: BONE PRIEST, ASH HOUND")


func test_ten_of_swords_blades_are_not_new_at_thirteen() -> void:
	assert_eq(_names(ArenaFateView.minute_words(13, Bosses.SCHEDULE, "").foes), "TEN OF SWORDS")
	assert_eq(_names(ArenaFateView.minute_words(13, Bosses.SCHEDULE, "r_swords_10").foes), "",
		"under TEN OF SWORDS they came at 1:00, with their own banner")


func test_the_minute_banner_waits_for_a_banner_up() -> void:
	var a := _arena()
	ArenaFateView._banner(a, "RESPITE", "THE HORDE REGROUPS", Color.GREEN, 3.0)
	_tick(a, 3)
	assert_eq(a.banner.text, "RESPITE", "never cut short")
	assert_eq(a._banner_queue.size(), 1)
	assert_eq(String(a._banner_queue[0].text), "SOMETHING SCRATCHES IN THE WALLS", "the omen comes next")
	_free_arena(a)


## Every minute's omen, its line and its foes fit the band with a margin each side, so nothing runs off the screen.
func test_every_omen_fits_the_band() -> void:
	for w in range(2, 16):
		if w == 6 or w == 11:
			continue
		var b := ArenaFateView.minute_words(w, Bosses.SCHEDULE, "")
		var width := ArenaFateView.omen_width(b)
		assert_true(width > 0.0, "minute %d draws something" % w)
		assert_true(width <= 480.0 - 2.0 * ArenaFateView.OMEN_MARGIN, "minute %d fits: %.0f px" % [w, width])
		if not (b.foes as Array).is_empty():
			assert_true(width > float(PixelFont.text_width(b.text, ArenaFateView.MINUTE_SCALE)), "the foes take room")
