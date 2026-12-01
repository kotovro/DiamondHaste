extends GdUnitTestSuite
## Часы секции (DIA-14): время — параметр; пауза и догон без кадров и физики.


func test_not_running_by_default() -> void:
	var clock := SectionClock.new()
	assert_float(clock.elapsed(1_000_000)).is_equal(0.0)
	assert_float(clock.elapsed_now()).is_equal(0.0)
	assert_bool(clock.is_running()).is_false()


func test_start_and_elapsed() -> void:
	var clock := SectionClock.new()
	clock.start(0)
	assert_float(clock.elapsed(1_000_000)).is_equal_approx(1.0, 0.0001)
	assert_bool(clock.is_running()).is_true()


func test_pause_freezes_time() -> void:
	var clock := SectionClock.new()
	clock.start(0)
	clock.pause(1_000_000)
	assert_float(clock.elapsed(2_000_000)).is_equal_approx(1.0, 0.0001)
	assert_bool(clock.is_running()).is_false()


func test_resume_continues_from_paused() -> void:
	var clock := SectionClock.new()
	clock.start(0)
	clock.pause(1_000_000)
	clock.resume(2_000_000)
	assert_float(clock.elapsed(3_000_000)).is_equal_approx(2.0, 0.0001)


func test_set_elapsed_continues_from_value() -> void:
	var clock := SectionClock.new()
	clock.start(0)
	clock.set_elapsed(5.0, 10_000_000)
	assert_float(clock.elapsed(11_000_000)).is_equal_approx(6.0, 0.0001)


func test_set_elapsed_never_negative() -> void:
	var clock := SectionClock.new()
	clock.start(0)
	clock.set_elapsed(-2.0, 0)
	assert_float(clock.elapsed(0)).is_equal(0.0)


func test_reset_starts_from_zero() -> void:
	var clock := SectionClock.new()
	clock.start(0)
	clock.set_elapsed(9.0, 5_000_000)
	clock.start(5_000_000)
	assert_float(clock.elapsed(5_000_000)).is_equal(0.0)
