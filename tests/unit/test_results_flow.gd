extends TestCase
## The table between runs on the results screen (job U2: Arena._results_input, ArenaResultsView's roads, TableRules,
## Net.hold): the first press turns the page, the leader's one confirm on the second takes the road under the cursor
## (PLAY AGAIN first), a seat that is not the leader never takes one, each seat turns her own card, a turn waits for
## an unmarked KEEP box no longer than TableRules.WAIT, a LAN guest leaves with back; and the lines fit their room.

var _roster_was: Array = []
var _peer_was := 1
var _devices_was: Array[int] = []
var _heroes_was: Dictionary = {}
var _profile_was: Profile = null


## An arena at its game over, 3 s in, with seats `slots` on `devices` (slot order) of this machine and the KEEP
## entries `keep` (Profile.last_keep).
func _setup(slots: Array, keep: Dictionary = {}, devices: Array = [G.DEV_KBM, 0, 1, 2]) -> Arena:
	_roster_was = Net.roster.duplicate(true)
	_peer_was = Net.my_peer
	_devices_was = G.local_devices.duplicate()
	_heroes_was = Net.seat_heroes.duplicate()
	_profile_was = Save.profile
	var p := Profile.new()
	p.heroes = [Hero.new(), Hero.new(), Hero.new(), Hero.new()]
	p.unlocks["satchel"] = 2
	p.last_keep = keep
	Save.profile = p
	Net.my_peer = 1
	Net.roster = []
	Net.hold = TableRules.HOLD_NONE
	G.local_devices = []
	for s: int in slots:
		Net.roster.append({"slot": s, "peer": 1, "device": devices[s], "ai": false, "away": false})
		G.local_devices.append(devices[s])
	var a := Arena.new()
	a.time = 10.0
	a.game_over = true
	a.game_over_t = 3.0
	a.results = Results.new(slots)
	for s: int in slots:
		a.vp[s] = {"slot": s, "score": 100, "alive": true, "cls": 0}
	return a


func _done(a: Arena) -> void:
	Net.roster = _roster_was
	Net.my_peer = _peer_was
	Net.hold = TableRules.HOLD_NONE
	Net.host_where = -1
	Net.in_game = false
	Net.seat_heroes = _heroes_was
	G.local_devices = _devices_was
	Save.profile = _profile_was
	for i: int in range(Sfx._fades.size()): # the presses' sounds: none left playing at exit
		if Sfx._fades[i] != null:
			(Sfx._fades[i] as Tween).kill()
			Sfx._fades[i] = null
	for pl: AudioStreamPlayer in Sfx._players:
		pl.stop()
	for prop: Dictionary in a.get_property_list():
		var v: Variant = a.get(prop["name"])
		if v is Node and is_instance_valid(v) and v != a and (v as Node).get_parent() == null:
			(v as Node).free()
	a.free()


func _key(code: Key, echo: bool = false) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	e.echo = echo
	return e


func _pad(device: int, button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = button
	e.pressed = true
	return e


func _click(at: Vector2) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = at
	return e


func _entry(hero: int) -> Dictionary:
	return {"hero": hero, "list": [[Loot.index_of("focus"), Loot.RARE]], "pick": 0}


## Any seat's confirm turns the first page (after 2 s of the game over, as ever); a pad with no seat, a held key's
## repeat and a press in the first 2 s do not.
func test_the_first_press_turns_the_page() -> void:
	var a := _setup([0, 1])
	a.game_over_t = 1.5
	a._results_input(_key(KEY_SPACE))
	assert_eq(a.results_page, 0, "not in the first 2 s")
	a.game_over_t = 3.0
	a._results_input(_key(KEY_SPACE, true))
	assert_eq(a.results_page, 0, "a held key's repeat")
	a._results_input(_pad(5, JOY_BUTTON_A))
	assert_eq(a.results_page, 0, "a pad with no seat")
	a._results_input(_pad(0, JOY_BUTTON_A))
	assert_eq(a.results_page, ArenaResultsView.DMG_PAGE, "seat 2's pad turns it")
	assert_eq(a.road, TableRules.PLAY_AGAIN, "the cursor starts on PLAY AGAIN")
	_done(a)


## The leader's one confirm on the second page plays again: the table is held for the lobby's START (Net.hold).
func test_one_press_plays_again() -> void:
	var a := _setup([0, 1])
	a.results_page = ArenaResultsView.DMG_PAGE
	a._results_input(_key(KEY_SPACE))
	assert_eq(Net.hold, TableRules.HOLD_AGAIN)
	_done(a)


## The leader's down then confirm takes THE SANCTUM (the table held for the portal); up from PLAY AGAIN wraps to QUIT
## TO TITLE, which breaks the table up (Net.shutdown); back turns to the first page again.
func test_the_leader_moves_and_takes_the_sanctum() -> void:
	var a := _setup([0, 1])
	a.results_page = ArenaResultsView.DMG_PAGE
	a._results_input(_key(KEY_S))
	assert_eq(a.road, TableRules.SANCTUM)
	a._results_input(_key(KEY_ENTER))
	assert_eq(Net.hold, TableRules.HOLD_HUB)
	_done(a)
	var b := _setup([0])
	b.results_page = ArenaResultsView.DMG_PAGE
	b._results_input(_key(KEY_W))
	assert_eq(b.road, TableRules.TITLE, "up wraps round")
	Net.hold = TableRules.HOLD_HUB
	b._results_input(_key(KEY_SPACE))
	assert_eq(Net.hold, TableRules.HOLD_NONE, "QUIT TO TITLE breaks the table up")
	_done(b)
	var c := _setup([0])
	c.results_page = ArenaResultsView.DMG_PAGE
	c._results_input(_key(KEY_ESCAPE))
	assert_eq(c.results_page, 0, "back to the KEEP boxes' page")
	_done(c)


## A seat that is not the leader moves no cursor and takes no road: her confirm shows who chooses. When player 1 is
## a pad, that pad leads (the keyboard always may).
func test_only_the_leader_takes_a_road() -> void:
	var a := _setup([0, 1])
	a.results_page = ArenaResultsView.DMG_PAGE
	a._results_input(_pad(0, JOY_BUTTON_DPAD_DOWN))
	assert_eq(a.road, TableRules.PLAY_AGAIN, "seat 2's down")
	a._results_input(_pad(0, JOY_BUTTON_A))
	assert_eq(Net.hold, TableRules.HOLD_NONE, "seat 2's confirm")
	assert_near(a.road_note_t, a.time, 0.001, "the note says who chooses")
	_done(a)
	var b := _setup([0, 1], {}, [3, 0])
	b.results_page = ArenaResultsView.DMG_PAGE
	b._results_input(_pad(0, JOY_BUTTON_A))
	assert_eq(Net.hold, TableRules.HOLD_NONE, "seat 2 does not lead")
	b._results_input(_pad(3, JOY_BUTTON_DPAD_DOWN))
	assert_eq(b.road, TableRules.SANCTUM, "player 1's pad leads")
	b._results_input(_pad(3, JOY_BUTTON_A))
	assert_eq(Net.hold, TableRules.HOLD_HUB)
	_done(b)


## On the second page each seat's own `cards` turns her own card to her reading and back; nobody else's.
func test_each_seat_turns_her_own_card() -> void:
	var a := _setup([0, 1, 2])
	a.results_page = ArenaResultsView.DMG_PAGE
	a._results_input(_key(KEY_E))
	assert_eq(a.turned.keys(), [0], "the keyboard's E turns P1's")
	a._results_input(_pad(1, JOY_BUTTON_LEFT_SHOULDER))
	assert_true(a.turned.has(2), "seat 3's bumper turns hers")
	assert_false(a.turned.has(1))
	a._results_input(_key(KEY_E))
	assert_false(a.turned.has(0), "and back")
	a._results_input(_pad(6, JOY_BUTTON_LEFT_SHOULDER))
	assert_eq(a.turned.keys(), [2], "a pad with no seat")
	var click := ArenaResultsView.damage_card_rect(a, 0).get_center()
	a._results_input(_click(click))
	assert_true(a.turned.has(0), "a click on the mouse seat's card")
	_done(a)


## A first-page turn waits while another seat's KEEP box is not marked KEPT: at most TableRules.WAIT, at once when she
## marks it, at once on a second press, and back stays on the page.
func test_a_turn_waits_for_an_unmarked_box() -> void:
	var a := _setup([0, 1], {1: _entry(1)})
	a.game_over_t = 3.0
	a._results_input(_key(KEY_SPACE))
	assert_eq(a.results_page, 0, "seat 2 still chooses")
	assert_near(a.turn_wait, 3.0, 0.001)
	a.game_over_t = 3.0 + TableRules.WAIT - 0.1
	a._results_tick()
	assert_eq(a.results_page, 0)
	a.game_over_t = 3.0 + TableRules.WAIT
	a._results_tick()
	assert_eq(a.results_page, ArenaResultsView.DMG_PAGE, "never longer than WAIT")
	assert_eq(a.turn_wait, -1.0)
	_done(a)
	var b := _setup([0, 1], {1: _entry(1)})
	b._results_input(_key(KEY_SPACE))
	b._results_input(_pad(0, JOY_BUTTON_A)) # seat 2 marks hers KEPT
	assert_eq(b.results_page, 0, "her confirm was her box's")
	b._results_tick()
	assert_eq(b.results_page, ArenaResultsView.DMG_PAGE, "at once once she has chosen")
	_done(b)
	var c := _setup([0, 1], {1: _entry(1)})
	c._results_input(_key(KEY_SPACE))
	c._results_input(_key(KEY_ESCAPE))
	c._results_tick()
	assert_eq(c.turn_wait, -1.0, "back stays")
	assert_eq(c.results_page, 0)
	c._results_input(_key(KEY_SPACE))
	c._results_input(_key(KEY_SPACE))
	assert_eq(c.results_page, ArenaResultsView.DMG_PAGE, "a second press goes now")
	_done(c)
	var d := _setup([0, 1], {0: _entry(0)})
	d._results_input(_key(KEY_SPACE)) # her confirm marks her own box first (CL § 46)
	d._results_input(_key(KEY_SPACE))
	assert_eq(d.results_page, ArenaResultsView.DMG_PAGE, "her own box is no wait")
	_done(d)


## A LAN guest's machine never chooses: her confirm and arrows do nothing on the second page, her `cards` still turns
## her card, her back leaves the table (Net.shutdown clears what the table held).
func test_a_guest_leaves_with_back() -> void:
	var a := _setup([0])
	a.is_host = false
	a.results_page = ArenaResultsView.DMG_PAGE
	Net.hold = TableRules.HOLD_GUEST
	a._results_input(_key(KEY_SPACE))
	a._results_input(_key(KEY_S))
	assert_eq(Net.hold, TableRules.HOLD_GUEST, "no road")
	assert_eq(a.road, TableRules.PLAY_AGAIN)
	a._results_input(_key(KEY_E))
	assert_true(a.turned.has(0))
	a._results_input(_key(KEY_ESCAPE))
	assert_eq(Net.hold, TableRules.HOLD_NONE, "she left the table")
	_done(a)


## A tap on the second page: a road's row takes it, the title above the cards takes the page back, a guest's line of
## presses at the foot leaves.
func test_taps_on_the_roads() -> void:
	var a := _setup([0, 1])
	a.results_page = ArenaResultsView.DMG_PAGE
	for i: int in range(TableRules.ROADS.size()):
		assert_eq(ArenaResultsView.roads_tap(a, ArenaResultsView.road_rect(i).get_center()), [TableRules.CHOOSE, i])
	assert_eq(ArenaResultsView.roads_tap(a, Vector2(240, 30)), [TableRules.PAGE_BACK, -1])
	assert_eq(ArenaResultsView.roads_tap(a, Vector2(10, 200))[0], TableRules.NONE)
	for i: int in range(TableRules.ROADS.size()):
		for j: int in range(i + 1, TableRules.ROADS.size()):
			assert_false(ArenaResultsView.road_rect(i).intersects(ArenaResultsView.road_rect(j)), "the rows do not overlap")
	a._results_input(_click(ArenaResultsView.road_rect(TableRules.SANCTUM).get_center()))
	assert_eq(Net.hold, TableRules.HOLD_HUB, "a tap on THE SANCTUM")
	a.is_host = false
	assert_eq(ArenaResultsView.roads_tap(a, Vector2(240, ArenaResultsView.DEED_PROMPT_Y + 2))[0], TableRules.LEAVE_TABLE)
	assert_eq(ArenaResultsView.roads_tap(a, ArenaResultsView.road_rect(0).get_center())[0], TableRules.NONE)
	_done(a)


## The second page's lines fit the screen in every family's pictures and on touch; the roads stand clear of the cards,
## of a card turned to her reading and of the class rows the first page had no room for, which give up damage rows
## (the smallest shares) to keep it.
func test_the_second_page_fits() -> void:
	for f: int in [Glyphs.KEYBOARD, Glyphs.KEYBOARD2, Glyphs.XBOX, Glyphs.PLAYSTATION, Glyphs.SWITCH]:
		for hint: Array in [ArenaResultsView.ROAD_HINT, ArenaResultsView.GUEST_HINT,
				[&"confirm", "DAMAGE NOW   ", TableRules.TURN_WAITS % 3]]:
			assert_true(Glyphs.hint_width(hint, f) <= TableRules.LINE_ROOM, "%s in family %d" % [hint, f])
	for words: String in [ArenaResultsView.ROADS_TOUCH, ArenaResultsView.GUEST_TOUCH, "TAP: NOW   " + TableRules.TURN_WAITS % 3]:
		assert_true(PixelFont.text_width(words) <= TableRules.LINE_ROOM, words)
	var roads_top := ArenaResultsView.ROAD_Y - 2 - ArenaResultsView.ROAD_CLEAR
	var cards_foot := ArenaResultsView.DMG_Y - 4 + maxi(ArenaResultsView.damage_card_h(Results.DAMAGE_ROWS),
		ArenaResultsView.READING_H)
	assert_true(cards_foot <= roads_top, "the tallest card ends over the roads")
	var last_road := ArenaResultsView.road_rect(TableRules.ROADS.size() - 1)
	assert_true(last_road.end.y + 2 <= ArenaResultsView.DEED_PROMPT_Y - 1, "the line of presses' pictures under the roads")
	var plain := ["P1 A HERO REACHES CLASS LEVEL 3", Color.WHITE, 0, -1]
	var lead := ["P2 A HERO REACHES CLASS LEVEL 5", Color.WHITE, 1, -1]
	var second := ["SECOND: WORDS", Color.WHITE, 1, 0]
	for rows: Array in [[plain], [plain, plain, plain, plain], [lead, second], [lead, second, lead, second],
			[plain, lead, second, plain]]:
		var most := ArenaResultsView.damage_rows_shown(Results.DAMAGE_ROWS, rows)
		assert_true(most >= 1)
		var bottom := ArenaResultsView.damage_class_y(most) + ArenaResultsView.class_lines_size(rows).y
		assert_true(bottom <= roads_top, "%d class rows end at %d, over the roads at %d" % [rows.size(), bottom, roads_top])
	assert_eq(ArenaResultsView.damage_rows_shown(Results.DAMAGE_ROWS, []), Results.DAMAGE_ROWS, "no class rows: all")


## Net holds the table: PLAY AGAIN and THE SANCTUM keep it (offline nothing is sent), QUIT TO TITLE does not; a client
## never holds it itself; shutdown and a run's start clear it; a guest told to wait learns where her host is.
func test_net_holds_the_table() -> void:
	var a := _setup([0, 1])
	Net.hold_table(TableRules.PLAY_AGAIN)
	assert_eq(Net.hold, TableRules.HOLD_AGAIN)
	Net.hold_table(TableRules.SANCTUM)
	assert_eq(Net.hold, TableRules.HOLD_HUB)
	Net.hold_table(TableRules.TITLE)
	assert_eq(Net.hold, TableRules.HOLD_NONE)
	Net._wait_at_table(TableRules.SANCTUM)
	assert_eq(Net.hold, TableRules.HOLD_NONE, "only a client waits at her host's table")
	Net.mode = Net.Mode.CLIENT
	Net.hold_table(TableRules.PLAY_AGAIN)
	assert_eq(Net.hold, TableRules.HOLD_NONE, "a guest takes no road")
	Net._wait_at_table(TableRules.SANCTUM)
	assert_eq(Net.hold, TableRules.HOLD_GUEST)
	assert_eq(Net.host_where, TableRules.SANCTUM)
	Net._wait_at_table(TableRules.IN_LOBBY)
	assert_eq(Net.host_where, TableRules.IN_LOBBY, "her host is back at its lobby")
	Net.mode = Net.Mode.OFFLINE
	Net.in_game = true
	Net.end_to_lobby()
	assert_false(Net.in_game, "the run is over: heroes and joins are taken again")
	Net.hold = TableRules.HOLD_HUB
	Net.host_where = TableRules.SANCTUM
	Net.shutdown()
	assert_eq(Net.hold, TableRules.HOLD_NONE)
	assert_eq(Net.host_where, -1)
	_done(a)


## Once the run is booked (its class XP in the profile), the results tell Net the run is over: the host takes heroes
## and joins again (Net.end_to_lobby) and the seats re-read their heroes; not before.
func test_the_results_tell_net_once_the_run_is_booked() -> void:
	var a := _setup([0])
	Net.in_game = true
	a._results_tick()
	assert_true(Net.in_game, "not before the run is booked")
	a.run_booked = true
	a._results_tick()
	assert_false(Net.in_game, "once booked")
	_done(a)
