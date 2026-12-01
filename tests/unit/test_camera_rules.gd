extends GdUnitTestSuite
## Правила вида от третьего лица (DIA-57): чистая математика, без узлов и Input.

var rules: CameraRules


func before_test() -> void:
	rules = CameraRules.from_config(CameraConfig.new())


func test_defaults_come_from_config() -> void:
	assert_float(rules.sensitivity()).is_equal_approx(0.003, 0.000001)
	assert_float(rules.pitch_min()).is_equal_approx(deg_to_rad(-70.0), 0.0001)
	assert_float(rules.pitch_max()).is_equal_approx(deg_to_rad(25.0), 0.0001)
	assert_float(rules.start_pitch()).is_equal_approx(deg_to_rad(-15.0), 0.0001)


func test_look_moves_yaw_by_sensitivity() -> void:
	var next := rules.look(Vector2.ZERO, Vector2(100.0, 0.0))
	assert_float(next.x).is_equal_approx(-0.3, 0.0001)


func test_look_accumulates_yaw() -> void:
	var first := rules.look(Vector2.ZERO, Vector2(10.0, 0.0))
	var second := rules.look(first, Vector2(10.0, 0.0))
	assert_float(second.x).is_equal_approx(-0.06, 0.0001)


func test_look_wraps_yaw_into_minus_pi_pi() -> void:
	# Сдвиг на PI/2 от почти-границы переполняет PI и должен вернуться в диапазон.
	var next := rules.look(Vector2(PI - 0.001, 0.0), Vector2(-100.0, 0.0))
	assert_bool(next.x >= -PI).override_failure_message("yaw ниже -PI: %f" % next.x).is_true()
	assert_bool(next.x <= PI).override_failure_message("yaw выше PI: %f" % next.x).is_true()


func test_look_clamps_pitch_looking_up() -> void:
	var next := rules.look(Vector2.ZERO, Vector2(0.0, -1000.0))
	assert_float(next.y).is_equal_approx(rules.pitch_max(), 0.0001)


func test_look_clamps_pitch_looking_down() -> void:
	var next := rules.look(Vector2.ZERO, Vector2(0.0, 1000.0))
	assert_float(next.y).is_equal_approx(rules.pitch_min(), 0.0001)


func test_zero_sensitivity_keeps_view() -> void:
	var still := CameraRules.new(0.0, -70.0, 25.0, -15.0)
	var next := still.look(Vector2(0.5, 0.2), Vector2(1000.0, -1000.0))
	assert_float(next.x).is_equal_approx(0.5, 0.0001)
	assert_float(next.y).is_equal_approx(0.2, 0.0001)


func test_reversed_limits_are_normalized() -> void:
	var config := CameraConfig.new()
	config.pitch_min_deg = 25.0
	config.pitch_max_deg = -70.0
	var reversed := CameraRules.from_config(config)
	assert_float(reversed.pitch_min()).is_equal_approx(deg_to_rad(-70.0), 0.0001)
	assert_float(reversed.pitch_max()).is_equal_approx(deg_to_rad(25.0), 0.0001)


func test_start_pitch_is_clamped_to_limits() -> void:
	var config := CameraConfig.new()
	config.start_pitch_deg = -120.0
	var clamped := CameraRules.from_config(config)
	assert_float(clamped.start_pitch()).is_equal_approx(clamped.pitch_min(), 0.0001)
