extends GdUnitTestSuite
## Формат файла прогресса (DIA-7, saves.md §3).

func test_to_text_roundtrip() -> void:
	var record := ProgressRecord.new("steps", false)
	var text := SaveFormat.to_text(record)
	var parsed := SaveFormat.parse(text)
	assert_int(parsed.status).is_equal(SaveLoadResult.Status.OK)
	assert_str(parsed.record.farthest_checkpoint).is_equal("steps")
	assert_bool(parsed.record.finished).is_false()


func test_parse_empty_is_missing() -> void:
	assert_int(SaveFormat.parse("").status).is_equal(SaveLoadResult.Status.MISSING)
	assert_int(SaveFormat.parse("   ").status).is_equal(SaveLoadResult.Status.MISSING)


func test_parse_broken_is_corrupt() -> void:
	assert_int(SaveFormat.parse("not json").status).is_equal(SaveLoadResult.Status.CORRUPT)
	assert_int(SaveFormat.parse('{"format": "1"}').status).is_equal(SaveLoadResult.Status.CORRUPT)
	assert_int(SaveFormat.parse('{"format": 1}').status).is_equal(SaveLoadResult.Status.CORRUPT)


func test_newer_format_is_too_new() -> void:
	var result := SaveFormat.parse('{"format": 99, "farthest_checkpoint": "vault", "finished": true}')
	assert_int(result.status).is_equal(SaveLoadResult.Status.TOO_NEW)


func test_pick_prefers_main_then_tmp() -> void:
	var good := SaveFormat.to_text(ProgressRecord.new("start", false))
	assert_int(SaveFormat.pick(good, "").status).is_equal(SaveLoadResult.Status.OK)
	# Основной повреждён, временный цел — берём временный.
	var result := SaveFormat.pick("broken", good)
	assert_int(result.status).is_equal(SaveLoadResult.Status.OK)
	assert_str(result.record.farthest_checkpoint).is_equal("start")


func test_pick_both_broken_returns_corrupt() -> void:
	assert_int(SaveFormat.pick("broken", "").status).is_equal(SaveLoadResult.Status.CORRUPT)
