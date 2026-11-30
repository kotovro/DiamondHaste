class_name SaveFormat
extends RefCounted
## Формат файла прогресса (DIA-7, saves.md §3): JSON с версией и миграциями.

const CURRENT := 1


static func to_text(record: ProgressRecord) -> String:
	var data := {
		"format": CURRENT,
		"farthest_checkpoint": record.farthest_checkpoint,
		"finished": record.finished,
	}
	return JSON.stringify(data, "  ", false)


static func parse(text: String) -> SaveLoadResult:
	if text.strip_edges().is_empty():
		return SaveLoadResult.new(SaveLoadResult.Status.MISSING)
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return SaveLoadResult.new(SaveLoadResult.Status.CORRUPT)
	var data: Dictionary = json.data
	var format_value: Variant = data.get("format")
	if not (format_value is int or format_value is float):
		return SaveLoadResult.new(SaveLoadResult.Status.CORRUPT)
	var format_version := int(format_value)
	if format_version > CURRENT:
		return SaveLoadResult.new(SaveLoadResult.Status.TOO_NEW)
	if format_version < CURRENT:
		data = migrate(data)
		if data.is_empty():
			return SaveLoadResult.new(SaveLoadResult.Status.CORRUPT)
	var farthest: Variant = data.get("farthest_checkpoint")
	var finished: Variant = data.get("finished")
	if not (farthest is String) or not (finished is bool):
		return SaveLoadResult.new(SaveLoadResult.Status.CORRUPT)
	return SaveLoadResult.new(SaveLoadResult.Status.OK,
		ProgressRecord.new(String(farthest), bool(finished)))


## Цепочка миграций: по одной функции на шаг. Сейчас CURRENT == 1 — шагов нет.
static func migrate(data: Dictionary) -> Dictionary:
	return data.duplicate(true)


## Выбор между основным и временным текстом: если основной не читается, берём .tmp
## (на Windows rename мог оставить только временный файл, saves.md §3).
static func pick(main_text: String, tmp_text: String) -> SaveLoadResult:
	var main_result := parse(main_text)
	if main_result.is_ok():
		return main_result
	var tmp_result := parse(tmp_text)
	if tmp_result.is_ok():
		return tmp_result
	return main_result
