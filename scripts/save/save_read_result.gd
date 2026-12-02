class_name SaveReadResult
extends RefCounted
## Результат чтения хранилища прогресса (DIA-69, saves.md §3): успех, «файла нет» или ошибка
## системы. Верхний слой различает эти случаи: «нет файла» — нормальный старт, ошибка — сигнал.

var ok := false
var missing := false
var text := ""
var error: Error = OK


static func success(value: String) -> SaveReadResult:
	var result := SaveReadResult.new()
	result.ok = true
	result.text = value
	return result


static func absent() -> SaveReadResult:
	var result := SaveReadResult.new()
	result.missing = true
	return result


static func failure(code: Error) -> SaveReadResult:
	var result := SaveReadResult.new()
	result.error = code
	return result
