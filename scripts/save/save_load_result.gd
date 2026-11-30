class_name SaveLoadResult
extends RefCounted
## Результат чтения файла прогресса (DIA-7, saves.md §3): статус и запись.

enum Status { OK, MISSING, CORRUPT, TOO_NEW }

var status: Status
var record: ProgressRecord


func _init(p_status: Status = Status.MISSING, p_record: ProgressRecord = null) -> void:
	status = p_status
	record = p_record


func is_ok() -> bool:
	return status == Status.OK
