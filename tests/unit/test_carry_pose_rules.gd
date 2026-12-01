extends GdUnitTestSuite
## Правила позы несения (DIA-65): режим, плавный вес перехода, ограничение крена.


func test_mode_by_state() -> void:
	assert_int(CarryPoseRules.mode(false, false)).is_equal(CarryPoseRules.Mode.NONE)
	assert_int(CarryPoseRules.mode(true, false)).is_equal(CarryPoseRules.Mode.SOLO)
	assert_int(CarryPoseRules.mode(true, true)).is_equal(CarryPoseRules.Mode.PAIR)
	assert_int(CarryPoseRules.mode(false, true)).is_equal(CarryPoseRules.Mode.NONE)


func test_approach_enters_over_enter_seconds() -> void:
	assert_float(CarryPoseRules.approach(0.0, 1.0, 0.1, 0.2, 0.4)).is_equal_approx(0.5, 0.0001)
	assert_float(CarryPoseRules.approach(0.5, 1.0, 0.1, 0.2, 0.4)).is_equal_approx(1.0, 0.0001)


func test_approach_exits_over_exit_seconds() -> void:
	assert_float(CarryPoseRules.approach(1.0, 0.0, 0.2, 0.2, 0.4)).is_equal_approx(0.5, 0.0001)


func test_approach_does_not_overshoot() -> void:
	assert_float(CarryPoseRules.approach(0.9, 1.0, 10.0, 0.2, 0.2)).is_equal(1.0)
	assert_float(CarryPoseRules.approach(0.1, 0.0, 10.0, 0.2, 0.2)).is_equal(0.0)


func test_pair_roll_is_clamped() -> void:
	assert_float(CarryPoseRules.pair_roll(100.0, 1.0, 12.0)).is_equal_approx(-12.0, 0.0001)
	assert_float(CarryPoseRules.pair_roll(-100.0, 1.0, 12.0)).is_equal_approx(12.0, 0.0001)
	assert_float(CarryPoseRules.pair_roll(0.0, 1.0, 12.0)).is_equal(0.0)
