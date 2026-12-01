extends GdUnitTestSuite
## Правила прогресса (DIA-7, saves.md §4).

var route: CheckpointRoute


func before_test() -> void:
	route = CheckpointRoute.new(PackedStringArray(["start", "steps", "vault"]))


func test_record_reached_grows_only_forward() -> void:
	var record := ProgressRecord.new("start", false)
	assert_bool(ProgressRules.record_reached(record, "steps", route)).is_true()
	assert_str(record.farthest_checkpoint).is_equal("steps")
	assert_bool(ProgressRules.record_reached(record, "start", route)).is_false()
	assert_str(record.farthest_checkpoint).is_equal("steps")
	assert_bool(ProgressRules.record_reached(record, "steps", route)).is_false()


func test_record_reached_never_records_finale() -> void:
	var record := ProgressRecord.new("steps", false)
	assert_bool(ProgressRules.record_reached(record, "vault", route)).is_false()
	assert_str(record.farthest_checkpoint).is_equal("steps")


func test_mark_finished_raises_to_last_checkpoint() -> void:
	var record := ProgressRecord.new("start", false)
	ProgressRules.mark_finished(record, route)
	assert_bool(record.finished).is_true()
	assert_str(record.farthest_checkpoint).override_failure_message("финал пишет последний чекпоинт перед собой") \
		.is_equal("steps")


func test_restart_resets_to_first() -> void:
	var fresh := ProgressRules.restart(route)
	assert_str(fresh.farthest_checkpoint).is_equal("start")
	assert_bool(fresh.finished).is_false()


func test_start_options_up_to_farther() -> void:
	assert_bool(ProgressRules.start_options("start", "steps", route) \
		== PackedStringArray(["start", "steps"])).is_true()
	assert_bool(ProgressRules.start_options("steps", "start", route) \
		== PackedStringArray(["start", "steps"])).is_true()
	assert_bool(ProgressRules.start_options("vault", "start", route) \
		== PackedStringArray(["start", "steps", "vault"])).is_true()


func test_is_valid_start() -> void:
	assert_bool(ProgressRules.is_valid_start("steps", "start", "steps", route)).is_true()
	assert_bool(ProgressRules.is_valid_start("vault", "start", "steps", route)).is_false()


func test_compare() -> void:
	assert_int(ProgressRules.compare("steps", "start", route)).is_equal(1)
	assert_int(ProgressRules.compare("start", "steps", route)).is_equal(-1)
	assert_int(ProgressRules.compare("steps", "steps", route)).is_equal(0)


func test_skips_sections_between_record_and_start() -> void:
	var record := ProgressRecord.new("start", false)
	assert_bool(ProgressRules.skips_sections("vault", record, route) \
		== PackedStringArray(["steps"])).is_true()
	var at_steps := ProgressRecord.new("steps", false)
	assert_bool(ProgressRules.skips_sections("steps", at_steps, route).is_empty()).is_true()
