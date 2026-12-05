class_name CameraClipRules
extends RefCounted
## Правила гашения модели камеры (DIA-1): чистая математика без узлов, сцены и физики.
##
## Узел PlayerCamera измеряет мир и передаёт сюда числа: длину пружины после клампа,
## просвет от камеры до поверхности капсулы тела и порог из CameraConfig. Здесь же
## решается «ближе порога — не рисовать», поэтому правила тестируются без сцены.

## Длина пружины после клампа: hit в [min_length, max_length]; min<0 → 0; min>max → min.
static func effective_length(hit_length: float, min_length: float, max_length: float) -> float:
	var minimum := maxf(min_length, 0.0)
	if minimum > max_length:
		return minimum
	return clampf(hit_length, minimum, max_length)


## Просвет от точки до поверхности капсулы: max(0, расстояние до отрезка - радиус).
## 0 — точка внутри тела; капсула = отрезок + радиус, поэтому сферические торцы учтены.
static func clearance(point: Vector3, body_start: Vector3, body_end: Vector3,
		body_radius: float) -> float:
	return maxf(_segment_distance(point, body_start, body_end) - maxf(body_radius, 0.0), 0.0)


## Правило гашения: distance < 0 — выключено; иначе clearance <= distance.
static func should_hide(clearance_to_body: float, distance_to_body: float) -> bool:
	if distance_to_body < 0.0:
		return false
	return clearance_to_body <= distance_to_body


## Расстояние от точки до отрезка: ближайшая точка, включая концы (торцы капсулы).
static func _segment_distance(point: Vector3, start: Vector3, end: Vector3) -> float:
	var segment := end - start
	var length_squared := segment.length_squared()
	if length_squared <= 0.0:
		return point.distance_to(start)
	var t := clampf((point - start).dot(segment) / length_squared, 0.0, 1.0)
	return point.distance_to(start + segment * t)
