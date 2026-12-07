extends TestCase
## ArchTurnView: the Archlich's turn on screen, from the snapshot flag.


func test_only_the_archlich_with_the_flag_shows_a_turn() -> void:
	var arch := {"type": World.LICH, "final": true, "status": World.STATUS_TURN}
	var plain := {"type": World.LICH, "final": false, "status": World.STATUS_TURN}
	var calm := {"type": World.LICH, "final": true, "status": 0}
	assert_true(ArchTurnView.turning([arch]), "the Archlich with the flag turns")
	assert_false(ArchTurnView.turning([plain]), "the plain Lich does not show it")
	assert_false(ArchTurnView.turning([calm]), "no flag, no turn")
	assert_false(ArchTurnView.turning([]), "no foes")


func test_the_pulse_is_slow_and_the_body_stays_faded() -> void:
	for i in 100:
		var al := ArchTurnView.body_alpha(float(i) * 0.1)
		assert_true(al >= ArchTurnView.BODY_BASE - ArchTurnView.BODY_SWING - 0.001 and al < 1.0, "alpha in range")
	assert_true(ArchTurnView.PULSE_HZ <= 1.0, "well under 3 flashes a second")
	assert_eq(ArchTurnView.fill(Color.RED, Color.WHITE, 1.0, false), Color.RED, "outside a turn the fill is its own")


func test_ring_and_notches() -> void:
	assert_eq(ArchTurnView.ring_points(Vector2.ZERO, 0.0).size(), ArchTurnView.RING_RUNES, "ring size")
	var xs := ArchTurnView.notch_xs(100.0, 300.0)
	assert_near(xs[0], 325.0, 0.001, "notch at 75 percent")
	assert_near(xs[1], 205.0, 0.001, "notch at 35 percent")
