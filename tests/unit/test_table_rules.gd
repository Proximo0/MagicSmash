extends TestCase
## TableRules (game/logic/table_rules.gd): the table between runs. Who may press what on the results screen, how long
## the first page waits for a seat still choosing her KEEP, the roads, what the title opens when the table is held,
## where the waiting wizards stand in the Sanctum, and the join key (every fixed row width of the snapshot).



func _press(button: int, lead: bool, seated: bool, page: int, guest: bool = false, waiting: bool = false) -> int:
	return TableRules.results_press(button, lead, seated, page, guest, waiting)


## The first page turns for the leader's press and for any seat's own; nothing else turns it.
func test_page_zero_turns_for_any_seat_or_the_leader() -> void:
	assert_eq(_press(TableRules.B_CONFIRM, true, true, 0), TableRules.PAGE, "player 1")
	assert_eq(_press(TableRules.B_CONFIRM, false, true, 0), TableRules.PAGE, "another seat")
	assert_eq(_press(TableRules.B_CONFIRM, true, false, 0), TableRules.PAGE, "the keyboard nobody sits at is the leader's")
	assert_eq(_press(TableRules.B_CONFIRM, false, true, 0, true), TableRules.PAGE, "a guest turns her own page")
	for b: int in [TableRules.B_BACK, TableRules.B_UP, TableRules.B_DOWN, TableRules.B_CARDS, TableRules.B_NONE]:
		assert_eq(_press(b, true, true, 0), TableRules.NONE, "no other press on the first page (%d)" % b)


func test_an_unseated_pad_does_nothing_on_the_results() -> void:
	for page: int in [0, 1]:
		for b: int in [TableRules.B_CONFIRM, TableRules.B_BACK, TableRules.B_UP, TableRules.B_DOWN, TableRules.B_CARDS]:
			assert_eq(_press(b, false, false, page), TableRules.NONE)
			assert_eq(_press(b, false, false, page, true), TableRules.NONE, "on a guest's machine too")
			assert_eq(_press(b, false, false, page, false, true), TableRules.NONE, "while a turn waits")


## On the roads only the leader moves and chooses; another seat's confirm is told who chooses.
func test_only_the_leader_moves_and_chooses_a_road() -> void:
	assert_eq(_press(TableRules.B_CONFIRM, true, true, 1), TableRules.CHOOSE)
	assert_eq(_press(TableRules.B_CONFIRM, true, false, 1), TableRules.CHOOSE, "the keyboard")
	assert_eq(_press(TableRules.B_UP, true, true, 1), TableRules.MOVE_UP)
	assert_eq(_press(TableRules.B_DOWN, true, true, 1), TableRules.MOVE_DOWN)
	assert_eq(_press(TableRules.B_CONFIRM, false, true, 1), TableRules.NOT_LEADER)
	assert_eq(_press(TableRules.B_UP, false, true, 1), TableRules.NONE)
	assert_eq(_press(TableRules.B_DOWN, false, true, 1), TableRules.NONE)
	assert_eq(_press(TableRules.B_BACK, false, true, 1), TableRules.NONE, "another seat cannot take the page back")


func test_the_leader_goes_back_to_the_first_page() -> void:
	assert_eq(_press(TableRules.B_BACK, true, true, 1), TableRules.PAGE_BACK)
	assert_eq(_press(TableRules.B_BACK, true, false, 1), TableRules.PAGE_BACK)


## A turn of the first page waits only while another seat still chooses her KEEP, and never longer than WAIT.
func test_a_turn_waits_only_for_a_keep_and_never_longer_than_wait() -> void:
	assert_false(TableRules.must_wait(0), "nobody is choosing: at once")
	assert_true(TableRules.must_wait(1))
	assert_true(TableRules.must_wait(3))
	assert_true(TableRules.turn_due(2.5, 2.5, 0), "the last seat marked her box: at once")
	assert_false(TableRules.turn_due(2.5, 2.5 + TableRules.WAIT - 0.01, 2))
	assert_true(TableRules.turn_due(2.5, 2.5 + TableRules.WAIT, 2), "WAIT s at most")
	assert_true(TableRules.WAIT > 0.0 and TableRules.WAIT <= 5.0)
	assert_eq(TableRules.wait_left(2.5, 2.5), int(ceilf(TableRules.WAIT)))
	assert_eq(TableRules.wait_left(2.5, 2.5 + TableRules.WAIT - 0.5), 1)
	assert_eq(TableRules.wait_left(2.5, 2.5 + TableRules.WAIT + 1.0), 0, "never below 0")


func test_a_waiting_turn_goes_now_or_stays() -> void:
	assert_eq(_press(TableRules.B_CONFIRM, true, true, 0, false, true), TableRules.PAGE_NOW)
	assert_eq(_press(TableRules.B_CONFIRM, false, true, 0, false, true), TableRules.PAGE_NOW, "any seat that may turn it")
	assert_eq(_press(TableRules.B_BACK, true, true, 0, false, true), TableRules.STAY)
	assert_eq(_press(TableRules.B_BACK, false, true, 0, false, true), TableRules.STAY)


## `cards` turns the presser's own card on the roads' page; a device without a seat has no card.
func test_a_seat_turns_only_her_own_card() -> void:
	assert_eq(_press(TableRules.B_CARDS, false, true, 1), TableRules.TURN_CARD)
	assert_eq(_press(TableRules.B_CARDS, true, true, 1), TableRules.TURN_CARD)
	assert_eq(_press(TableRules.B_CARDS, true, false, 1), TableRules.NONE, "the leader's keyboard with no seat")
	assert_eq(_press(TableRules.B_CARDS, false, true, 1, true), TableRules.TURN_CARD, "a guest's seat")


func test_a_guest_never_chooses_and_leaves_with_back() -> void:
	for b: int in [TableRules.B_CONFIRM, TableRules.B_UP, TableRules.B_DOWN]:
		assert_eq(_press(b, true, true, 1, true), TableRules.NONE, "the host chooses (%d)" % b)
	assert_eq(_press(TableRules.B_BACK, true, true, 1, true), TableRules.LEAVE_TABLE, "her own leader leaves the table")
	assert_eq(_press(TableRules.B_BACK, false, true, 1, true), TableRules.NONE, "her second seat does not")


## PLAY AGAIN is the first road: the cursor starts there and wraps both ways; each road keeps or breaks the table.
func test_play_again_is_the_first_road_and_the_cursor_wraps() -> void:
	assert_eq(TableRules.ROADS[TableRules.PLAY_AGAIN], "PLAY AGAIN")
	assert_eq(TableRules.ROADS[TableRules.SANCTUM], "THE SANCTUM")
	assert_eq(TableRules.ROADS[TableRules.TITLE], "QUIT TO TITLE")
	assert_eq(TableRules.FIRST_ROAD, TableRules.PLAY_AGAIN)
	assert_eq(TableRules.road_after(TableRules.PLAY_AGAIN, 1), TableRules.SANCTUM)
	assert_eq(TableRules.road_after(TableRules.TITLE, 1), TableRules.PLAY_AGAIN)
	assert_eq(TableRules.road_after(TableRules.PLAY_AGAIN, -1), TableRules.TITLE)
	assert_eq(TableRules.hold_for(TableRules.PLAY_AGAIN), TableRules.HOLD_AGAIN)
	assert_eq(TableRules.hold_for(TableRules.SANCTUM), TableRules.HOLD_HUB)
	assert_eq(TableRules.hold_for(TableRules.TITLE), TableRules.HOLD_NONE, "QUIT TO TITLE breaks the table up")


## The title keeps the party only when PLAY AGAIN sent it, through the Sanctum's portal while the table waits, or on
## a guest's machine while her host is away; anything else (the Sanctum's back, a quit) breaks it up as before.
func test_the_title_keeps_the_party_only_on_the_table_s_own_ways() -> void:
	assert_eq(TableRules.title_opens(TableRules.HOLD_AGAIN, false), TableRules.OPEN_BEGIN, "PLAY AGAIN: the lobby begins at once")
	assert_eq(TableRules.title_opens(TableRules.HOLD_HUB, true), TableRules.OPEN_HELD, "the portal: every seat still in")
	assert_eq(TableRules.title_opens(TableRules.HOLD_HUB, false), TableRules.OPEN_MENU, "the Sanctum's back: the table breaks up")
	assert_eq(TableRules.title_opens(TableRules.HOLD_GUEST, false), TableRules.OPEN_HELD, "a guest waits in her lobby")
	assert_eq(TableRules.title_opens(TableRules.HOLD_NONE, true), TableRules.OPEN_PORTAL, "a lone hub's portal, as before")
	assert_eq(TableRules.title_opens(TableRules.HOLD_NONE, false), TableRules.OPEN_MENU)


func _widths() -> Dictionary:
	return {"p": 85, "e": 10, "w": 20}


## The key names the version and each width by its row; any width changed, added or dropped makes another key; the
## order the widths come in does not.
func test_the_join_key_changes_with_every_width() -> void:
	var base := TableRules.join_key_of("0.9.0", _widths())
	assert_true(base.begins_with("0.9.0/"), base)
	assert_false(base.contains("|"), "the discovery packet's separator")
	assert_eq(TableRules.join_key_of("0.9.0", {"w": 20, "p": 85, "e": 10}), base, "key order")
	assert_true(TableRules.join_key_of("0.9.1", _widths()) != base, "the version")
	for k: String in _widths():
		for d: int in [-1, 1]:
			var w := _widths()
			w[k] = int(w[k]) + d
			assert_true(TableRules.join_key_of("0.9.0", w) != base, "%s %+d" % [k, d])
	var more := _widths()
	more["o"] = 8
	assert_true(TableRules.join_key_of("0.9.0", more) != base, "a new kind of row")
	var less := _widths()
	less.erase("e")
	assert_true(TableRules.join_key_of("0.9.0", less) != base, "a row gone")


## Every array of a real snapshot that holds fixed rows is in World.row_widths() and holds whole rows of its width;
## a new kind of row, or a width snapshot() writes differently, fails here even when nobody remembers the join check.
func test_row_widths_match_a_real_snapshot() -> void:
	var w := World.new([0, 1], 7)
	var widths := World.row_widths()
	# One row of each kind the snapshot can carry, made the way the World makes them.
	assert_true(w.spawn_enemy(World.SKELETON, 0, Vector2(300, 200)) != null, "an enemy")
	w._shot(0, 0, 0, Vector2(240, 240), Vector2(100, 0), 1.0, 0)
	w.eshot(0, Vector2(250, 250), Vector2(10, 0), 3.0)
	w._drop(0, Vector2(200, 200), Vector2.ZERO)
	w.urns.append(Vector2(120, 120))
	w.nova_sealed = 5.0
	w.ot_state = WorldOvertime.OT_OFFER
	var snap := w.snapshot()
	var rows := 0
	for key: String in snap:
		var v: Variant = snap[key]
		if key == "lk" or not v is PackedFloat32Array:
			continue
		assert_true(widths.has(key), "the snapshot's %s is in World.row_widths()" % key)
		if not widths.has(key):
			continue
		var n := (v as PackedFloat32Array).size()
		assert_eq(n % int(widths[key]), 0, "%s holds whole rows of %d (%d floats)" % [key, widths[key], n])
		if n > 0:
			rows += 1
	for key: String in widths:
		assert_true(int(widths[key]) > 0, key)
	assert_eq(int(widths["p"]), World.P_FLOATS)
	assert_eq(int(widths["w"]), World.W_FLOATS)
	assert_eq((snap["w"] as PackedFloat32Array).size(), World.W_FLOATS, "the header is one row")
	assert_eq((snap["p"] as PackedFloat32Array).size(), 2 * World.P_FLOATS, "two wizards")
	for key: String in ["p", "e", "s", "es", "k", "u", "w", "f", "ot"]:
		assert_true(snap.has(key) and (snap[key] as PackedFloat32Array).size() > 0, "a row of %s was made" % key)
	assert_true(rows >= 7, "rows of %d kinds checked" % rows)


## Three spots for the seats that wait while player 1 walks: in the room, clear of her start, of the path to the
## portal, of every thing she uses and of every pot.
func test_waiting_spots_stand_clear() -> void:
	assert_eq(TableRules.WAITING_SPOTS.size(), G.MAX_PLAYERS - 1)
	var start := Sanctum.new().pos
	var portal: Vector2 = Sanctum.THINGS[Sanctum.PORTAL][1]
	for s: Vector2 in TableRules.WAITING_SPOTS:
		assert_true(Sanctum.ROOM.grow(-8).has_point(s), "%s in the room" % s)
		assert_true(s.distance_to(start) >= 40.0, "%s clear of the walker's start" % s)
		assert_true(absf(s.x - portal.x) >= 30.0, "%s clear of the walk to the portal" % s)
		for th: Array in Sanctum.THINGS:
			assert_true(s.distance_to(th[1]) >= Sanctum.REACH + 10.0, "%s clear of the %s" % [s, th[0]])
		for p: Vector2 in Sanctum.POTS:
			assert_true(s.distance_to(p) >= Sanctum.POT_R + 8.0, "%s clear of the pot at %s" % [s, p])
	for i: int in range(TableRules.WAITING_SPOTS.size()):
		for j: int in range(i + 1, TableRules.WAITING_SPOTS.size()):
			assert_true(TableRules.WAITING_SPOTS[i].distance_to(TableRules.WAITING_SPOTS[j]) >= 30.0, "two spots apart")


## The table's words fit their room at the font's width (6 px a letter, less one).
func test_the_words_fit_their_room() -> void:
	for w: String in TableRules.ROADS:
		assert_true(PixelFont.text_width(w) <= TableRules.ROAD_ROOM, "%s in %d px" % [w, TableRules.ROAD_ROOM])
	for line: String in [TableRules.GUEST_CHOOSES % 4, TableRules.HOST_IN_SANCTUM, TableRules.TABLE_WAITS, TableRules.LEAVES_TABLE % 4, TableRules.NOT_LEADER_NOTE % 4,
			TableRules.TURN_WAITS % 3]:
		assert_true(PixelFont.text_width(line) <= TableRules.LINE_ROOM, "%s in %d px" % [line, TableRules.LINE_ROOM])
