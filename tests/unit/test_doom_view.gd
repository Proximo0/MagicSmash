extends TestCase
## DoomView: THE LAST PAGE's clock text and colour, the omen's one crossing, the second ticks and the doom-loss decision.


func test_the_clock_reads_minutes_and_seconds_rounding_up() -> void:
	assert_eq(DoomView.clock_text(240.0), "4:00", "the fight's start")
	assert_eq(DoomView.clock_text(239.0), "3:59", "a second in")
	assert_eq(DoomView.clock_text(238.2), "3:59", "rounds up")
	assert_eq(DoomView.clock_text(45.0), "0:45", "at 45")
	assert_eq(DoomView.clock_text(9.0), "0:09", "at 9")
	assert_eq(DoomView.clock_text(0.0), "0:00", "the page turns")


func test_the_clock_is_bone_until_the_last_half_minute_then_red() -> void:
	assert_eq(DoomView.ink(239.0, 0.3), ArenaDrawBoss.BONE, "calm at 239")
	assert_eq(DoomView.ink(45.0, 0.3), ArenaDrawBoss.BONE, "calm at 45")
	assert_false(DoomView.urgent(45.0), "not urgent at 45")
	assert_true(DoomView.urgent(30.0), "urgent at 30")
	assert_true(DoomView.urgent(9.0), "urgent at 9")
	assert_false(DoomView.urgent(-1.0), "no doom pending is not urgent")
	assert_eq(DoomView.ink(9.0, 0.1), ArenaDrawBoss.RED, "red on the whole second at 9 (the flash has faded)")
	assert_true(DoomView.ink(9.9, 0.1).b > ArenaDrawBoss.RED.b, "flashing toward white just after the tick")
	assert_true(DoomView.ink(25.0, 0.0) != DoomView.ink(25.0, 0.1), "it pulses over time")
	var rim := ArenaFateView.ARCHLICH_INK
	assert_eq(DoomView.rim_ink(90.0, 0.2, rim), ArenaDrawBoss.BONE, "the rim is calm bone before the omen")
	assert_true(DoomView.rim_ink(45.0, 1.0, rim) != rim, "the rim breathes from the omen")
	assert_true(DoomView.rim_ink(45.0, 1.0, rim).r > 0.7 and DoomView.rim_ink(45.0, 1.0, rim).g < 0.8, "still pink at 45")
	for t: float in [0.0, 0.1, 0.2, 0.3]: # pink's and bone's blue are 0.95 and 0.75; at least 60% toward red is under 0.7
		assert_true(DoomView.rim_ink(20.0, t, rim).b < 0.7, "the rim is red, not pink or bone, at 20 (t %s)" % t)
	assert_true(DoomView.pulse(5.9, 0.0) > DoomView.pulse(5.1, 0.0), "a flash fades after its tick")
	assert_eq(DoomView.pulse(5.5, 0.0), DoomView.pulse(5.5, 3.3), "the last 10 s pulse on left, not on time")


func test_the_omen_comes_once_at_sixty() -> void:
	assert_false(DoomView.omen_due(61.0, false), "not at 61")
	assert_true(DoomView.omen_due(60.0, false), "at 60")
	assert_true(DoomView.omen_due(52.0, false), "a client that first sees 52")
	assert_false(DoomView.omen_due(59.0, true), "never twice")
	assert_false(DoomView.omen_due(-1.0, false), "not with no doom pending")


func test_a_tick_sounds_once_a_second_in_the_last_ten() -> void:
	assert_eq(DoomView.tick_second(11.02, 10.99), -1, "10.99 is still 11")
	assert_eq(DoomView.tick_second(10.02, 9.99), 10, "crossing into 10")
	assert_eq(DoomView.tick_second(9.99, 9.98), -1, "no tick between frames")
	assert_eq(DoomView.tick_second(1.01, 0.99), 1, "the last second")
	assert_eq(DoomView.tick_second(0.01, 0.0), -1, "the doom's own 0 is the banner's")
	assert_eq(DoomView.tick_second(-1.0, 9.0), -1, "a first value does not tick")
	assert_eq(DoomView.tick_second(30.0, 29.0), -1, "none above ten")
	var n := 0
	var t := 12.0
	while t > 0.0:
		if DoomView.tick_second(t, t - 1.0 / 60.0) >= 0:
			n += 1
		t -= 1.0 / 60.0
	assert_eq(n, 10, "ten ticks in the last ten seconds")
	assert_true(DoomView.tolls(3) and not DoomView.tolls(4), "the last three toll")


func test_only_the_doom_ends_a_run_as_the_last_page() -> void:
	assert_true(DoomView.fell(0.4, -1.0, true, true), "last seen 0.4 s from its end, boss standing, over")
	assert_false(DoomView.fell(0.6, -1.0, true, true), "0.6 s out is an ordinary loss")
	assert_false(DoomView.fell(5.0, -1.0, true, true), "wiped 5 s before the page is an ordinary loss")
	assert_false(DoomView.fell(120.0, -1.0, true, true), "the party died with minutes left")
	assert_false(DoomView.fell(0.4, -1.0, true, false), "she fell first: a win")
	assert_false(DoomView.fell(0.4, 0.3, true, true), "a doom still pending")
	assert_false(DoomView.fell(0.4, -1.0, false, true), "the run is not over")
	assert_false(DoomView.fell(-1.0, -1.0, true, true), "no doom was ever seen")


func test_the_minutes_keep_quiet_while_the_clock_runs() -> void:
	assert_true(DoomView.minutes_quiet(240.0), "her clock at 4:00: no minute banner over the fight")
	assert_true(DoomView.minutes_quiet(65.0), "a minute before the omen: still quiet")
	assert_true(DoomView.minutes_quiet(0.0), "the last instant before the page")
	assert_false(DoomView.minutes_quiet(-1.0), "no clock (before the Archlich, after a win, a doom tuned to 0): the minutes speak")
