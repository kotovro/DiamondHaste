extends GdUnitTestSuite
## Движение по пути (DIA-14): чистая функция времени — туда-обратно с паузой на концах.


func test_period_is_there_and_back_with_dwells() -> void:
	var motion := PathMotion.new(Vector3(4.0, 0.0, 0.0), 2.0, 0.5)
	assert_float(motion.period()).is_equal_approx(5.0, 0.0001)


func test_start_is_origin() -> void:
	var motion := PathMotion.new(Vector3(4.0, 0.0, 0.0), 2.0, 0.5)
	assert_bool(motion.offset_at(0.0).is_equal_approx(Vector3.ZERO)).is_true()


func test_forward_halfway() -> void:
	var motion := PathMotion.new(Vector3(4.0, 0.0, 0.0), 2.0, 0.5)
	assert_bool(motion.offset_at(1.0).is_equal_approx(Vector3(2.0, 0.0, 0.0))).is_true()


func test_forward_end_then_dwell() -> void:
	var motion := PathMotion.new(Vector3(4.0, 0.0, 0.0), 2.0, 0.5)
	assert_bool(motion.offset_at(2.0).is_equal_approx(Vector3(4.0, 0.0, 0.0))).is_true()
	assert_bool(motion.offset_at(2.4).is_equal_approx(Vector3(4.0, 0.0, 0.0))) \
		.override_failure_message("на конце пауза").is_true()


func test_return_moves_back() -> void:
	var motion := PathMotion.new(Vector3(4.0, 0.0, 0.0), 2.0, 0.5)
	assert_bool(motion.offset_at(3.5).is_equal_approx(Vector3(2.0, 0.0, 0.0))) \
		.override_failure_message("обратный ход").is_true()


func test_return_end_and_wrap() -> void:
	var motion := PathMotion.new(Vector3(4.0, 0.0, 0.0), 2.0, 0.5)
	assert_bool(motion.offset_at(4.5).is_equal_approx(Vector3.ZERO)).is_true()
	assert_bool(motion.offset_at(5.0).is_equal_approx(Vector3.ZERO)) \
		.override_failure_message("цикл начинается заново").is_true()
	assert_bool(motion.offset_at(6.0).is_equal_approx(Vector3(2.0, 0.0, 0.0))).is_true()


func test_negative_time_is_start() -> void:
	var motion := PathMotion.new(Vector3(4.0, 0.0, 0.0), 2.0, 0.5)
	assert_bool(motion.offset_at(-3.0).is_equal_approx(Vector3.ZERO)).is_true()


func test_zero_travel_stays_at_origin() -> void:
	var motion := PathMotion.new(Vector3.ZERO, 2.0, 0.5)
	assert_float(motion.period()).is_equal_approx(1.0, 0.0001)
	assert_bool(motion.offset_at(0.7).is_equal_approx(Vector3.ZERO)).is_true()


func test_from_config_uses_speed_and_dwell() -> void:
	var config := PathMoverConfig.new()
	config.speed = 2.0
	config.dwell = 0.0
	var motion := PathMotion.from_config(config, Vector3(0.0, 0.0, -4.0))
	assert_float(motion.period()).is_equal_approx(4.0, 0.0001)
	assert_bool(motion.offset_at(1.0).is_equal_approx(Vector3(0.0, 0.0, -2.0))).is_true()


func test_from_config_null_uses_defaults() -> void:
	var motion := PathMotion.from_config(null, Vector3(1.0, 0.0, 0.0))
	assert_float(motion.speed).is_equal(1.0)
	assert_float(motion.dwell).is_equal(0.5)
