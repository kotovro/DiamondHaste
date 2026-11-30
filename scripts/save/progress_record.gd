class_name ProgressRecord
extends RefCounted
## Данные прогресса игрока (DIA-7, saves.md §3): самый дальний чекпоинт и финал достигнут.

var farthest_checkpoint: String
var finished: bool


func _init(p_farthest: String = "", p_finished: bool = false) -> void:
	farthest_checkpoint = p_farthest
	finished = p_finished


## Новая запись — на первом чекпоинте маршрута.
static func fresh(route: CheckpointRoute) -> ProgressRecord:
	var first := ""
	if route != null and route.size() > 0:
		first = route.ids()[0]
	return ProgressRecord.new(first, false)
