class_name ProgressStore
extends Node
## Хранилище прогресса (DIA-7, DIA-69; saves.md §3–4): читает через SaveStorage, пишет по
## событиям уровня. Каждая машина пишет свой файл сама; по сети прогресс не передаётся.
## Знак «чекпоинт достигнут» подписан на checkpoint_recorded — он испускается ПОСЛЕ записи (К27).
##
## Нижний слой (SaveStorage) возвращает результат: файл сейчас, Steam Cloud позже, память в
## тестах. Верхний слой одинаково обрабатывает отказ — повторяет запись и сообщает сигналом,
## игра при этом не останавливается.

## Событие уровня превратилось в проверку записи (знак в HUD слушает его, не checkpoint_reached).
signal checkpoint_recorded(index: int, checkpoint_id: String, record_changed: bool)
## Финал достигнут и записан.
signal finished_recorded
## Запись не удалась после всех попыток: игра идёт дальше, повтор — на следующем событии.
signal save_failed(error: int)
## Чтение не удалось (это не «файла нет», а ошибка системы): начали с чистого прогресса.
signal load_failed(error: int)

## Сколько раз пробуем записать за один вызов: часть отказов (файл занят, таймаут) временная.
const MAX_WRITE_ATTEMPTS := 3

@export var path: String = "user://progress.json"

var record: ProgressRecord
var route: CheckpointRoute
## Хранилище подменяется в тестах и позже (Steam Cloud); по умолчанию — файл пользователя.
var storage: SaveStorage = FileSaveStorage.new()

var _level: Node
var _dirty := false
var _last_error: Error = OK


## Точка сборки: путь (с учётом --profile), маршрут из секций уровня и сам уровень.
func setup(p_path: String, p_route: CheckpointRoute, level: Node) -> void:
	path = p_path
	route = p_route
	_load()
	bind_level(level)


## Подменить хранилище (тесты, позже Steam Cloud). До setup — чтобы прочиталось нужное.
func bind_storage(p_storage: SaveStorage) -> void:
	storage = p_storage


## Есть ли незаписанное изменение (последняя запись не удалась).
func is_dirty() -> bool:
	return _dirty


func bind_level(level: Node) -> void:
	if _level == level:
		return
	if is_instance_valid(_level):
		if _level.is_connected(&"checkpoint_reached", _on_checkpoint_reached):
			_level.disconnect(&"checkpoint_reached", _on_checkpoint_reached)
		if _level.is_connected(&"finale_reached", _on_finale_reached):
			_level.disconnect(&"finale_reached", _on_finale_reached)
	_level = level
	if _level:
		_level.connect(&"checkpoint_reached", _on_checkpoint_reached)
		_level.connect(&"finale_reached", _on_finale_reached)


## Записать прогресс. true — запись удалась; при отказе сигнал save_failed и dirty-флаг.
func save() -> bool:
	if record == null or storage == null:
		return false
	var text := SaveFormat.to_text(record)
	for _attempt: int in MAX_WRITE_ATTEMPTS:
		var result := storage.write_atomic(path, text)
		if result.ok:
			_dirty = false
			return true
		_last_error = result.error
	_dirty = true
	save_failed.emit(_last_error)
	return false


## Засчитать старт сессии с чекпоинта (7.3 A): сразу при старте, до первого чекпоинта.
func record_start(id: String) -> void:
	if record == null or route == null or id.is_empty():
		return
	if ProgressRules.record_reached(record, id, route):
		save()


func _load() -> void:
	var main_result := storage.read_text(path)
	var tmp_result := storage.read_text(path + ".tmp")
	_report_read_error(main_result, tmp_result)
	var result := SaveFormat.pick(main_result.text, tmp_result.text)
	if result.is_ok():
		record = result.record
		if not SaveFormat.parse(main_result.text).is_ok():
			save()  # взяли .tmp — дописываем как основной
	else:
		record = ProgressRecord.fresh(route)


func _report_read_error(main_result: SaveReadResult, tmp_result: SaveReadResult) -> void:
	if not main_result.ok and not main_result.missing:
		load_failed.emit(main_result.error)
	elif not tmp_result.ok and not tmp_result.missing:
		load_failed.emit(tmp_result.error)


func _on_checkpoint_reached(index: int, id: String) -> void:
	if record == null:
		return
	var changed := ProgressRules.record_reached(record, id, route)
	if changed:
		save()
	checkpoint_recorded.emit(index, id, changed)


func _on_finale_reached() -> void:
	if record == null:
		return
	ProgressRules.mark_finished(record, route)
	save()
	finished_recorded.emit()
