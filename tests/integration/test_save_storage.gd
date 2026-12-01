extends GdUnitTestSuite
## Слой хранения прогресса (DIA-69): контракт, файл пользователя, повтор записи и сигналы.

const PATH := "user://test_save_storage.json"
const TMP := PATH + ".tmp"
const ROUTE_IDS := ["start", "steps", "vault"]


class StubLevel extends Node:
	signal checkpoint_reached(index: int, checkpoint_id: String)
	signal finale_reached


var store: ProgressStore
var storage: FakeSaveStorage
var level: StubLevel
var failures: Array[int] = []


func before_test() -> void:
	_remove(PATH)
	_remove(TMP)
	failures = []
	storage = auto_free(FakeSaveStorage.new()) as FakeSaveStorage
	store = auto_free(ProgressStore.new()) as ProgressStore
	add_child(store)
	store.bind_storage(storage)
	level = auto_free(StubLevel.new()) as StubLevel
	add_child(level)
	store.setup(PATH, _route(), level)
	store.save_failed.connect(func(error: int) -> void: failures.append(error))


func after_test() -> void:
	_remove(PATH)
	_remove(TMP)


func test_file_storage_roundtrip() -> void:
	var file_storage: FileSaveStorage = auto_free(FileSaveStorage.new())
	var missing := file_storage.read_text(PATH)
	assert_bool(missing.missing).override_failure_message("нет файла — это не ошибка").is_true()
	assert_bool(file_storage.write_atomic(PATH, "hello").ok).is_true()
	var read := file_storage.read_text(PATH)
	assert_bool(read.ok).is_true()
	assert_str(read.text).is_equal("hello")


func test_write_retries_then_succeeds() -> void:
	storage.failures_left = 2
	level.checkpoint_reached.emit(1, "steps")
	assert_int(storage.writes).override_failure_message("две неудачи и третья попытка") \
		.is_equal(3)
	assert_array(failures).override_failure_message("повтор спас запись").is_empty()
	assert_bool(store.is_dirty()).is_false()
	var written := storage.files.get(PATH, "") as String
	assert_bool(SaveFormat.parse(written).is_ok()).is_true()


func test_write_failure_reports_and_keeps_dirty() -> void:
	storage.failures_left = 3
	assert_bool(store.save()).is_false()
	assert_int(storage.writes).override_failure_message("три попытки за один вызов").is_equal(3)
	assert_array(failures).contains([ERR_FILE_CANT_WRITE])
	assert_bool(store.is_dirty()).override_failure_message("изменение ждёт следующего события").is_true()


func test_next_event_retries_after_recovery() -> void:
	storage.failures_left = 3
	store.save()
	var before := failures.size()
	storage.failures_left = 0
	level.checkpoint_reached.emit(1, "steps")
	assert_int(failures.size()).override_failure_message("после восстановления ошибок нет") \
		.is_equal(before)
	assert_bool(store.is_dirty()).is_false()


func test_read_error_is_reported_and_starts_fresh() -> void:
	var load_failures: Array[int] = []
	store.load_failed.connect(func(error: int) -> void: load_failures.append(error))
	storage.read_failure = ERR_FILE_CANT_READ
	store.setup(PATH, _route(), level)
	assert_array(load_failures).contains([ERR_FILE_CANT_READ])
	assert_str(store.record.farthest_checkpoint).is_equal("start")
	storage.read_failure = OK


func _route() -> CheckpointRoute:
	return CheckpointRoute.new(PackedStringArray(ROUTE_IDS))


func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
