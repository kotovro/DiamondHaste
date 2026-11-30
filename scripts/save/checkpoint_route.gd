class_name CheckpointRoute
extends RefCounted
## Порядок чекпоинтов уровня (DIA-7, docs/tech/saves.md §2): первый ID — хранилище,
## последний — финал. Сравнение прогресса — только по позиции в маршруте, не по строкам.

var _ids: PackedStringArray


func _init(ids: PackedStringArray = PackedStringArray()) -> void:
	_ids = ids


func ids() -> PackedStringArray:
	return _ids


func size() -> int:
	return _ids.size()


func index_of(id: String) -> int:
	return _ids.find(id)


## Чей чекпоинт дальше. Неизвестный ID считается хранилищем (первым).
func farther(a: String, b: String) -> String:
	var ia := index_of(a)
	var ib := index_of(b)
	if ia < 0:
		ia = 0
	if ib < 0:
		ib = 0
	return a if ia >= ib else b


## От хранилища до id включительно.
func range_to(id: String) -> PackedStringArray:
	var index := index_of(id)
	if index < 0:
		return PackedStringArray()
	return _ids.slice(0, index + 1)


func is_finale(id: String) -> bool:
	return not _ids.is_empty() and id == _ids[_ids.size() - 1]
