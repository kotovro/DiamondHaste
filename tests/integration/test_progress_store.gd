extends GdUnitTestSuite
## Хранилище прогресса (DIA-7, DIA-38): запись по событиям уровня, порядок «событие →
## запись → знак», повреждённый файл, подхват .tmp.

const PATH := "user://test_progress_store.json"
const TMP := PATH + ".tmp"
const ROUTE_IDS := ["start", "steps", "vault"]


class StubLevel extends Node:
	signal checkpoint_reached(index: int, checkpoint_id: String)
	signal finale_reached


var store: ProgressStore
var level: StubLevel


func before_test() -> void:
	_remove(PATH)
	_remove(TMP)
	store = auto_free(ProgressStore.new()) as ProgressStore
	add_child(store)
	level = auto_free(StubLevel.new()) as StubLevel
	add_child(level)
	store.setup(PATH, _route(), level)


func after_test() -> void:
	_remove(PATH)
	_remove(TMP)


func test_missing_file_starts_at_first_checkpoint() -> void:
	assert_bool(FileAccess.file_exists(PATH)).is_false()
	assert_str(store.record.farthest_checkpoint).is_equal("start")
	assert_bool(store.record.finished).is_false()


func test_checkpoint_writes_file_before_signal() -> void:
	var on_signal: Array = []
	store.checkpoint_recorded.connect(func(_index: int, _id: String, _changed: bool) -> void:
		on_signal.append(SaveFormat.parse(FileAccess.get_file_as_string(PATH))))
	level.checkpoint_reached.emit(1, "steps")
	assert_bool(FileAccess.file_exists(PATH)).override_failure_message("запись сделана").is_true()
	assert_int(on_signal.size()).is_equal(1)
	assert_bool(on_signal[0].is_ok()).override_failure_message("на сигнале файл уже записан (К27)").is_true()
	assert_str(on_signal[0].record.farthest_checkpoint).is_equal("steps")


func test_backward_checkpoint_keeps_record() -> void:
	level.checkpoint_reached.emit(1, "steps")
	level.checkpoint_reached.emit(0, "start")
	assert_str(store.record.farthest_checkpoint).is_equal("steps")


func test_finale_marks_finished() -> void:
	level.checkpoint_reached.emit(1, "steps")
	level.finale_reached.emit()
	assert_bool(store.record.finished).is_true()
	var parsed := SaveFormat.parse(FileAccess.get_file_as_string(PATH))
	assert_bool(parsed.record.finished).is_true()


func test_corrupt_file_starts_fresh() -> void:
	_write(PATH, "garbage")
	store.setup(PATH, _route(), level)
	assert_str(store.record.farthest_checkpoint).is_equal("start")


func test_tmp_file_is_used_when_main_corrupt() -> void:
	_write(PATH, "garbage")
	_write(TMP, SaveFormat.to_text(ProgressRecord.new("steps", false)))
	store.setup(PATH, _route(), level)
	assert_str(store.record.farthest_checkpoint).is_equal("steps")
	# .tmp дописан как основной.
	assert_bool(SaveFormat.parse(FileAccess.get_file_as_string(PATH)).is_ok()).is_true()


func _route() -> CheckpointRoute:
	return CheckpointRoute.new(PackedStringArray(ROUTE_IDS))


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
