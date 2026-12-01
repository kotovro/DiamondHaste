extends GdUnitTestSuite
## Чистые правила движения персонажа (DIA-55): без узлов, Input и физики.

var rules: MovementRules


func before_test() -> void:
	rules = MovementRules.from_config(MovementConfig.new())


func test_target_velocity_uses_walk_speed_and_multiplier() -> void:
	var target := rules.target_velocity(Vector3.RIGHT, 0.5)
	assert_float(target.x).is_equal_approx(rules.config().walk_speed * 0.5, 0.0001)
	assert_float(target.y).is_equal(0.0)
	assert_float(target.z).is_equal(0.0)


func test_target_velocity_zero_direction_is_zero() -> void:
	var target := rules.target_velocity(Vector3.ZERO, 1.0)
	assert_float(target.length()).is_equal(0.0)


func test_target_velocity_ignores_vertical_part() -> void:
	var target := rules.target_velocity(Vector3(0.0, 10.0, -1.0), 1.0)
	assert_float(target.y).is_equal(0.0)
	assert_float(target.z).is_equal_approx(-rules.config().walk_speed, 0.0001)


func test_target_velocity_normalizes_direction() -> void:
	var target := rules.target_velocity(Vector3(0.0, 0.0, -5.0), 1.0)
	assert_float(absf(target.z)).is_equal_approx(rules.config().walk_speed, 0.0001)


func test_approach_velocity_accelerates_by_acceleration_times_delta() -> void:
	var next := rules.approach_velocity(Vector3.ZERO, Vector3(100.0, 0.0, 0.0), 0.1)
	assert_float(next.x).is_equal_approx(rules.config().acceleration * 0.1, 0.0001)


func test_approach_velocity_clamps_at_target() -> void:
	var next := rules.approach_velocity(Vector3(9.9, 0.0, 0.0), Vector3(10.0, 0.0, 0.0), 1.0)
	assert_float(next.x).is_equal_approx(10.0, 0.0001)


func test_approach_velocity_keeps_vertical_speed() -> void:
	var next := rules.approach_velocity(Vector3(0.0, -3.0, 0.0), Vector3.ZERO, 0.5)
	assert_float(next.y).is_equal(-3.0)


func test_approach_velocity_zero_delta_keeps_level_speed() -> void:
	var next := rules.approach_velocity(Vector3(1.0, 0.0, 2.0), Vector3.ZERO, 0.0)
	assert_float(next.x).is_equal(1.0)
	assert_float(next.z).is_equal(2.0)


func test_turn_yaw_keeps_yaw_without_direction() -> void:
	assert_float(rules.turn_yaw(1.0, Vector3.ZERO, 1.0)).is_equal(1.0)


func test_turn_yaw_rotates_towards_direction() -> void:
	var config := MovementConfig.new()
	config.turn_speed = 1.0
	var slow_rules := MovementRules.from_config(config)
	# Движение вправо (X+) при взгляде «вперёд» (−Z): модель поворачивается вправо.
	var yaw := slow_rules.turn_yaw(0.0, Vector3.RIGHT, 1.0)
	assert_float(yaw).is_equal_approx(-PI / 2.0, 0.0001)


func test_jump_velocity_from_config() -> void:
	assert_float(rules.jump_velocity()).is_equal(MovementConfig.new().jump_velocity)


func test_from_config_null_uses_defaults() -> void:
	var fallback := MovementRules.from_config(null)
	assert_float(fallback.config().walk_speed).is_equal(MovementConfig.new().walk_speed)
