class_name ProgressRules
extends RefCounted
## Правила прогресса (DIA-7, saves.md §4). Чистые статические функции над записью и
## маршрутом: запись только растёт, финал не пишется как чекпоинт, старт — от дальнего.

## Запись растёт, только если id дальше; финальный id не записывается (с финала не стартуют).
## true — запись изменилась.
static func record_reached(record: ProgressRecord, id: String, route: CheckpointRoute) -> bool:
	if record == null or route == null:
		return false
	if route.is_finale(id):
		return false
	var target := route.index_of(id)
	if target < 0:
		return false
	if target <= route.index_of(record.farthest_checkpoint):
		return false
	record.farthest_checkpoint = id
	return true


## Финал достигнут: finished = true, farthest не меньше последнего чекпоинта перед финалом.
static func mark_finished(record: ProgressRecord, route: CheckpointRoute) -> void:
	if record == null or route == null:
		return
	record.finished = true
	var last_before_finale := maxi(0, route.size() - 2)
	if route.index_of(record.farthest_checkpoint) < last_before_finale:
		record.farthest_checkpoint = route.ids()[last_before_finale]


## Единственный способ уменьшить запись (после подтверждения «начать заново»).
static func restart(route: CheckpointRoute) -> ProgressRecord:
	return ProgressRecord.fresh(route)


## Диапазон доступных стартов: от хранилища до дальнего из двух прогрессов.
static func start_options(host_farthest: String, partner_farthest: String,
		route: CheckpointRoute) -> PackedStringArray:
	return route.range_to(route.farther(host_farthest, partner_farthest))


static func is_valid_start(id: String, host_farthest: String, partner_farthest: String,
		route: CheckpointRoute) -> bool:
	return start_options(host_farthest, partner_farthest, route).has(id)


## Чей прогресс дальше: -1/0/1.
static func compare(mine: String, theirs: String, route: CheckpointRoute) -> int:
	var a := route.index_of(mine)
	var b := route.index_of(theirs)
	if a < 0:
		a = 0
	if b < 0:
		b = 0
	if a > b:
		return 1
	if a < b:
		return -1
	return 0


## Секции между рекордом и стартом, которые игрок пропустит (не включая сам старт).
static func skips_sections(start_id: String, record: ProgressRecord,
		route: CheckpointRoute) -> PackedStringArray:
	if record == null or route == null:
		return PackedStringArray()
	var from := route.index_of(record.farthest_checkpoint)
	var to := route.index_of(start_id)
	if from < 0 or to < 0 or to <= from:
		return PackedStringArray()
	return route.ids().slice(from + 1, to)
