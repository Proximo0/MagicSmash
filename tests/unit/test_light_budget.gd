extends TestCase
## LightBudget (game/arena/light_budget.gd): the cap on overlapping additive light.


func test_within_the_knee_nothing_changes() -> void:
	assert_eq(LightBudget.share(0.0, 8.0, 0.3), 1.0)
	assert_eq(LightBudget.share(8.0, 8.0, 0.3), 1.0)
	assert_eq(LightBudget.share(5.0, 0.0, 0.3), 1.0, "a knee of 0 is no budget")


func test_beyond_the_knee_the_sum_holds_and_the_floor_stays() -> void:
	assert_eq(LightBudget.share(16.0, 8.0, 0.3), 0.5)
	assert_eq(LightBudget.share(32.0, 8.0, 0.3), 0.3, "never below the floor")
	assert_eq(LightBudget.share(1000.0, 8.0, 0.3), 0.3)
	# Between the knee and the floor's reach the lit total (count x share) is the knee's.
	assert_true(absf(12.0 * LightBudget.share(12.0, 8.0, 0.3) - 8.0) < 0.0001)


func test_share_never_grows_with_the_count() -> void:
	var last := 1.0
	for n in range(0, 200, 3):
		var s := LightBudget.share(float(n), 10.0, 0.25)
		assert_true(s <= last + 0.000001, "share falls as things pile up (n=%d)" % n)
		assert_true(s >= 0.25 and s <= 1.0)
		last = s


func test_busy_is_zero_at_rest_and_one_at_the_floor() -> void:
	assert_eq(LightBudget.busy(1.0, 0.3), 0.0)
	assert_eq(LightBudget.busy(0.3, 0.3), 1.0)
	assert_true(absf(LightBudget.busy(0.65, 0.3) - 0.5) < 0.0001)
	assert_eq(LightBudget.busy(0.5, 1.0), 0.0, "a floor of 1 means no budget")


func test_mix_runs_from_calm_to_busy() -> void:
	assert_eq(LightBudget.mix(0.0, 0.6, 0.3), 0.6)
	assert_eq(LightBudget.mix(1.0, 0.6, 0.3), 0.3)
	assert_true(absf(LightBudget.mix(0.5, 0.6, 0.3) - 0.45) < 0.0001)
	assert_eq(LightBudget.mix(2.0, 0.6, 0.3), 0.3, "past busy 1 it stays at the busy value")
