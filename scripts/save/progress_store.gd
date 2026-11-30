class_name ProgressStore
extends Node
## Хранилище прогресса (DIA-7, saves.md §3–4): читает файл, пишет по событиям уровня.
## Каждая машина пишет свой файл сама; по сети прогресс не передаётся. Знак «чекпоинт
## достигнут» подписан на checkpoint_recorded — он испускается ПОСЛЕ записи (К27).

## Событие уровня превратилось в проверку записи (знак в HUD слушает его, не checkpoint_reached).
signal checkpoint_recorded(index: int, checkpoint_id: String, record_changed: bool)
## Финал достигнут и записан.
signal finished_recorded

@export var path: String = "user://progress.json"

var record: ProgressRecord
var route: CheckpointRoute

var _file := SaveFile.new()
var _level: Node


## Точка сборки: путь (с учётом --profile), маршрут из секций уровня и сам уровень.
func setup(p_path: String, p_route: CheckpointRoute, level: Node) -> void:
	path = p_path
	route = p_route
	_load()
	bind_level(level)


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


func save() -> void:
	if record != null:
		_file.write_atomic(path, SaveFormat.to_text(record))


## Засчитать старт сессии с чекпоинта (7.3 A): сразу при старте, до первого чекпоинта.
func record_start(id: String) -> void:
	if record == null or route == null or id.is_empty():
		return
	if ProgressRules.record_reached(record, id, route):
		save()


func _load() -> void:
	var main_text := _file.read_text(path)
	var tmp_text := _file.read_text(path + ".tmp")
	var result := SaveFormat.pick(main_text, tmp_text)
	if result.is_ok():
		record = result.record
		if not SaveFormat.parse(main_text).is_ok():
			save()  # взяли .tmp — дописываем как основной
	else:
		record = ProgressRecord.fresh(route)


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
