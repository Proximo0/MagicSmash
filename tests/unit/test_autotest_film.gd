extends TestCase
## AutotestFilm: the rules of the autotest's --timeline, --draw= and --quit-after-end= flags (game/debug/autotest_film.gd).


func _boss(w: World, type: int) -> void:
	var e := World.Enemy.new()
	e.type = type
	w.boss = e


func test_good_draw_specs_parse() -> void:
	assert_eq(AutotestFilm.windows_error("10-25"), "")
	assert_eq(AutotestFilm.parse_windows("10-25"), [[10.0, 25.0]])
	assert_eq(AutotestFilm.windows_error("10-25,300.5-360"), "")
	assert_eq(AutotestFilm.parse_windows("10-25,300.5-360"), [[10.0, 25.0], [300.5, 360.0]])
	assert_eq(AutotestFilm.windows_error("none"), "")
	assert_eq(AutotestFilm.parse_windows("none"), [])
	assert_eq(AutotestFilm.windows_error("7-7"), "", "an empty-length window is allowed: the first is not above the second")
	assert_eq(AutotestFilm.parse_windows("0.0125-3.5"), [[0.0125, 3.5]])


func test_bad_draw_specs_are_refused() -> void:
	for bad: String in ["", "5", "5-", "-5", "a-b", "10-5", "1-2-3", "10-25,", " 10-25", "10-25 ", ",10-25", "1e3-2e3", "+1-2",
			"1.-2", ".5-2", "1..5-2", "none,1-2", "None", "1-2,,3-4", "10 -25"]:
		assert_true(not AutotestFilm.windows_error(bad).is_empty(), "'%s' must have a reason" % bad)
		assert_eq(AutotestFilm.parse_windows(bad), [], "'%s' plays as none" % bad)


func test_drawn_inside_edges_outside_and_over() -> void:
	var win: Array = [[10.0, 25.0], [300.5, 360.0]]
	assert_true(AutotestFilm.drawn(win, 10.0, false), "the first edge is inside")
	assert_true(AutotestFilm.drawn(win, 25.0, false), "the last edge is inside")
	assert_true(AutotestFilm.drawn(win, 17.0, false))
	assert_true(AutotestFilm.drawn(win, 330.0, false), "the second window")
	assert_false(AutotestFilm.drawn(win, 9.9999, false), "just before")
	assert_false(AutotestFilm.drawn(win, 25.0001, false), "just after")
	assert_false(AutotestFilm.drawn(win, 100.0, false), "between")
	assert_false(AutotestFilm.drawn([], 100.0, false), "none: nothing drawn")
	assert_true(AutotestFilm.drawn([], 100.0, true), "the run is over: always drawn")
	assert_true(AutotestFilm.drawn(win, 100.0, true))


func test_after_end_parse() -> void:
	assert_eq(AutotestFilm.parse_after_end("8"), 8.0)
	assert_eq(AutotestFilm.parse_after_end("0"), 0.0)
	assert_eq(AutotestFilm.parse_after_end("2.5"), 2.5)
	assert_eq(AutotestFilm.parse_after_end("-1"), -1.0)
	assert_eq(AutotestFilm.parse_after_end("x"), -1.0)
	assert_eq(AutotestFilm.parse_after_end(""), -1.0)
	assert_eq(AutotestFilm.parse_after_end("1e1"), -1.0)
	assert_eq(AutotestFilm.parse_after_end(" 3"), -1.0)


func test_quit_due() -> void:
	assert_false(AutotestFilm.quit_due(8.0, false, 20.0), "the run is not over")
	assert_false(AutotestFilm.quit_due(8.0, true, 7.99), "before S")
	assert_true(AutotestFilm.quit_due(8.0, true, 8.0), "at S")
	assert_true(AutotestFilm.quit_due(8.0, true, 9.0), "after S")
	assert_true(AutotestFilm.quit_due(0.0, true, 0.0), "S = 0 quits the frame the run is over")
	assert_false(AutotestFilm.quit_due(-1.0, true, 99.0), "a negative after_end is the flag not given")
	assert_false(AutotestFilm.quit_due(-1.0, false, 0.0))


func test_tl_next_at() -> void:
	assert_eq(AutotestFilm.tl_next_at(0.0), AutotestFilm.TL_EVERY_S)
	assert_eq(AutotestFilm.tl_next_at(AutotestFilm.TL_EVERY_S - 0.01), AutotestFilm.TL_EVERY_S)
	assert_eq(AutotestFilm.tl_next_at(AutotestFilm.TL_EVERY_S), 2.0 * AutotestFilm.TL_EVERY_S, "above, never equal")
	assert_eq(AutotestFilm.tl_next_at(12.3), 15.0)
	assert_eq(AutotestFilm.tl_next_at(AutotestFilm.TL_EVERY_S * 7.0 + 0.001), AutotestFilm.TL_EVERY_S * 8.0)


func test_tl_key_changes_on_boss_slain_fate_phase_and_won() -> void:
	var w := World.new([0, 1], 7)
	var base: String = AutotestFilm.tl_key(w)
	_boss(w, Bestiary.CHANDELIER)
	var with_boss: String = AutotestFilm.tl_key(w)
	assert_true(with_boss != base, "a boss arrives")
	_boss(w, Bestiary.GHOSTWRITER)
	assert_true(AutotestFilm.tl_key(w) != with_boss, "another boss")
	w.boss = null
	assert_eq(AutotestFilm.tl_key(w), base, "the boss is gone")
	w.liches_slain = 1
	var slain: String = AutotestFilm.tl_key(w)
	assert_true(slain != base, "a boss slain")
	w.record.fates.append(0)
	var fated: String = AutotestFilm.tl_key(w)
	assert_true(fated != slain, "a fate landed")
	w.phase = World.PH_FIGHT
	var fight: String = AutotestFilm.tl_key(w)
	assert_true(fight != fated, "the phase turns")
	w.won = true
	var won: String = AutotestFilm.tl_key(w)
	assert_true(won != fight, "the win")
	w.phase = World.PH_GAMEOVER
	assert_true(AutotestFilm.tl_key(w) != won, "the game over")


func test_tl_key_ignores_foes_levels_and_the_clock() -> void:
	var w := World.new([0, 1], 7)
	var base: String = AutotestFilm.tl_key(w)
	w.time = 123.4
	w.wave_time = 99.0
	w.party_level = 9
	w.wave = 4
	w.lull_left = 7.0
	w.enemies.append(World.Enemy.new())
	w.players[0].hp = 1
	assert_eq(AutotestFilm.tl_key(w), base)


func test_slowed() -> void:
	assert_false(AutotestFilm.slowed(AutotestFilm.FRAME_S))
	assert_true(AutotestFilm.slowed(0.08 * AutotestFilm.FRAME_S))
	assert_false(AutotestFilm.slowed(AutotestFilm.FRAME_S * AutotestFilm.SLOW_BELOW), "the line is not itself slowed")
	assert_true(AutotestFilm.slowed(AutotestFilm.FRAME_S * AutotestFilm.SLOW_BELOW * 0.99))


func test_render_on_keeps_a_few_hidden_frames() -> void:
	assert_true(AutotestFilm.render_on(true, 0))
	assert_true(AutotestFilm.render_on(true, 50), "drawn arena: always on")
	for n: int in range(1, AutotestFilm.HIDDEN_DRAWN_FRAMES + 1):
		assert_true(AutotestFilm.render_on(false, n), "hidden frame %d is still drawn" % n)
	assert_false(AutotestFilm.render_on(false, AutotestFilm.HIDDEN_DRAWN_FRAMES + 1))


func test_tl_line_as_built() -> void:
	var w := World.new([0, 1], 7)
	assert_eq(AutotestFilm.tl_line(5.5, 330, w),
		"TL t=5.5 frame=330 clock=0.0000 wave=1 wt=0.0 lvl=1 up=2/2 foes=0 boss=- slain=0 fates=0 phase=0 won=false lull=0.0")


func test_tl_line_with_a_boss_a_fate_and_a_wizard_down() -> void:
	var w := World.new([0, 1], 7)
	_boss(w, Bestiary.CHANDELIER)
	w.time = 301.2345
	w.wave_time = 298.8
	w.wave = 6
	w.party_level = 12
	w.phase = World.PH_FIGHT
	w.record.fates.append(2)
	w.players[1].down = true
	w.enemies.append(World.Enemy.new())
	w.enemies.append(World.Enemy.new())
	w.lull_left = 3.5
	assert_eq(AutotestFilm.tl_line(306.7, 18123, w),
		"TL t=306.7 frame=18123 clock=301.2345 wave=6 wt=298.8 lvl=12 up=1/2 foes=2 boss=chandelier slain=0 fates=1 phase=1 won=false lull=3.5")
	w.players[0].alive = false
	w.liches_slain = 1
	w.won = true
	assert_true(AutotestFilm.tl_line(1.0, 2, w).contains("up=0/2 foes=2 boss=chandelier slain=1 fates=1 phase=1 won=true"))


func test_the_ghostwriter_and_the_lich_have_their_keys() -> void:
	var w := World.new([0], 7)
	_boss(w, Bestiary.GHOSTWRITER)
	assert_true(AutotestFilm.tl_line(0.0, 0, w).contains("boss=ghostwriter"))
	_boss(w, Bestiary.LICH)
	assert_true(AutotestFilm.tl_line(0.0, 0, w).contains("boss=lich"))
