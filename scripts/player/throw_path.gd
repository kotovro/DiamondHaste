class_name ThrowPath
extends RefCounted
## Результат предсказания траектории броска (DIA-60, T-53): payload, как `CarryStatus`
## и `ActionSnapshot`. Считает `AimRules.predict()`, читают узел `PlayerAim` и тесты К2.
##
## Времена нужны не картинке, а проверке К2: по ним положение алмаза в полёте сравнивается
## с предсказанием в тот же момент, без подгонки «на глаз».

## Чем кончилась линия.
enum CutReason { HIT, LENGTH, TIME }

## Точки дуги в мировых координатах, [0] — точка хвата.
var points := PackedVector3Array()
## Время каждой точки от старта, с; times[0] == 0.
var times := PackedFloat32Array()
## Причина обрыва; по умолчанию — предел времени.
var cut_reason: int = CutReason.TIME


static func of(path_points: PackedVector3Array, path_times: PackedFloat32Array,
		reason: int) -> ThrowPath:
	var path := ThrowPath.new()
	path.points = path_points
	path.times = path_times
	path.cut_reason = reason
	return path


## Точка обрыва (последняя точка) или Vector3.ZERO у пустого пути.
func cut() -> Vector3:
	return points[points.size() - 1] if not points.is_empty() else Vector3.ZERO


func is_empty() -> bool:
	return points.is_empty()
