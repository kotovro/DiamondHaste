class_name SaveWriteResult
extends RefCounted
## Результат записи в хранилище прогресса (DIA-69, saves.md §3): успех или код ошибки системы.
## Верхний слой сам решает, повторять ли запись и что сказать игроку.

var ok := false
var error: Error = OK


static func success() -> SaveWriteResult:
	var result := SaveWriteResult.new()
	result.ok = true
	return result


static func failure(code: Error) -> SaveWriteResult:
	var result := SaveWriteResult.new()
	result.error = code
	return result
