class_name AimRules
extends RefCounted
## Логика прицела и траектории броска (DIA-60, T-53): направление из вида, предсказание
## полёта, обрезка по попаданию и вершины ленты. Состояние не хранит — только `static`.
##
## Без узлов, физики, `Input` и `ProjectSettings`: числа полёта приходят аргументами
## (`throw_speed`, `throw_lift`, гравитация, затухание, шаг). Решение, которое можно принять
## без сцены, живёт здесь и покрыто `tests/unit/test_aim_rules.gd`.

## Ниже этой длины вектор считается вырожденным; это направление, а не расстояние.
const MIN_DIRECTION_LENGTH := 0.0001
## Допуск «попадание в вершину»: точка попадания из физики не обязана быть бит в бит.
const VERTEX_EPSILON := 0.0001


## Куда полетит алмаз (DIA-60, решение 04): азимут — от модели (`LookDirection`),
## высота — наклон вида плюс постоянная поправка. Поправка обязательна: без неё ось броска
## совпадает с осью взгляда, дуга на экране схлопывается в точку и прицела не видно
## (замеры — 37 px при наклоне −15°). Вырожденный или нечисловой вход заменяется
## `Vector3.FORWARD`; результат всегда единичный.
static func throw_direction(flat_forward: Vector3, pitch: float, offset_deg: float,
		min_deg: float, max_deg: float) -> Vector3:
	var flat := _unit_horizontal(flat_forward)
	var elevation := 0.0
	if is_finite(pitch):
		elevation = clampf(pitch + deg_to_rad(offset_deg), deg_to_rad(min_deg),
				deg_to_rad(max_deg))
	return (flat * cos(elevation) + Vector3.UP * sin(elevation)).normalized()


## Баллистика полёта теми же числами, что у тела алмаза (К2): полушаговый Эйлер с шагом
## физики («v += g * step; v *= 1 − damp * step; p += v * step»), затухание как у
## RigidBody3D, гравитация проекта. Возвращает точки и времена до первого из пределов:
## длины `max_length` / времени `max_seconds`; точек не больше `point_count`.
static func predict(start: Vector3, direction: Vector3, speed: float, lift: float,
		gravity: float, linear_damp: float, step: float,
		max_length: float, max_seconds: float, point_count: int) -> ThrowPath:
	var count := maxi(point_count, 1)
	if count == 1 or max_seconds <= 0.0:
		return ThrowPath.of(PackedVector3Array([start]), PackedFloat32Array([0.0]),
				ThrowPath.CutReason.TIME)
	if max_length <= 0.0:
		return ThrowPath.of(PackedVector3Array([start]), PackedFloat32Array([0.0]),
				ThrowPath.CutReason.LENGTH)

	var velocity := direction.normalized() * speed + Vector3.UP * lift
	var gravity_acceleration := Vector3(0.0, -gravity, 0.0)
	var physics_step := maxf(step, 0.0)
	var sample_time := max_seconds / float(count - 1)
	var points := PackedVector3Array([start])
	var times := PackedFloat32Array([0.0])
	var position := start
	var elapsed := 0.0
	var cut_reason := ThrowPath.CutReason.TIME

	for index in range(1, count):
		var target_time := sample_time * float(index)
		# Полушаговый Эйлер дробим так, чтобы подшаг не был длиннее шага физики.
		var remaining := target_time - elapsed
		while remaining > 0.0:
			var sub_step := minf(remaining, physics_step) if physics_step > 0.0 else remaining
			if sub_step <= 0.0:
				break
			velocity += gravity_acceleration * sub_step
			velocity *= maxf(0.0, 1.0 - linear_damp * sub_step)
			position += velocity * sub_step
			remaining -= sub_step
		elapsed = target_time

		if position.distance_to(start) > max_length:
			# Обрезаем по пределу длины, а не по последней «перелетевшей» точке: линия
			# кончается ровно на line_length, и её конец совпадает с границей броска.
			var previous := points[points.size() - 1]
			var previous_time := times[times.size() - 1]
			var offset := previous - start
			var segment := position - previous
			var fraction := 1.0
			var segment_length_sq := segment.length_squared()
			if segment_length_sq > 0.0:
				var half_b := offset.dot(segment)
				var discriminant := half_b * half_b
				discriminant -= segment_length_sq * (offset.length_squared() - max_length * max_length)
				if discriminant >= 0.0:
					fraction = clampf((-half_b + sqrt(discriminant)) / segment_length_sq, 0.0, 1.0)
			points.append(previous + segment * fraction)
			times.append(lerpf(previous_time, target_time, fraction))
			cut_reason = ThrowPath.CutReason.LENGTH
			break

		points.append(position)
		times.append(target_time)

	return ThrowPath.of(points, times, cut_reason)


## Обрезать предсказание по первому попаданию: точку попадания даёт физика узла.
## Попадание за последней точкой — не попадание, путь не меняется.
static func truncate(path: ThrowPath, hit_point: Vector3) -> ThrowPath:
	if path == null or path.is_empty():
		return path
	var source_points := path.points
	var source_times := path.times
	for index in range(source_points.size() - 1):
		var from_point := source_points[index]
		var to_point := source_points[index + 1]
		var segment := to_point - from_point
		var segment_length_sq := segment.length_squared()
		if segment_length_sq <= 0.0:
			continue
		var ratio := (hit_point - from_point).dot(segment) / segment_length_sq
		if ratio < 0.0 or ratio > 1.0:
			continue
		if ratio <= VERTEX_EPSILON:
			# Попадание в начало сегмента: точка попадания — уже существующая вершина.
			return ThrowPath.of(source_points.slice(0, index + 1),
					source_times.slice(0, index + 1), ThrowPath.CutReason.HIT)
		if ratio >= 1.0 - VERTEX_EPSILON:
			if index + 1 >= source_points.size() - 1:
				# Попадание ровно в последнюю точку: обрезать нечего, но причина — попадание.
				return ThrowPath.of(source_points, source_times, ThrowPath.CutReason.HIT)
			continue
		var truncated_points := source_points.slice(0, index + 1)
		var truncated_times := source_times.slice(0, index + 1)
		truncated_points.append(hit_point)
		truncated_times.append(lerpf(source_times[index], source_times[index + 1], ratio))
		return ThrowPath.of(truncated_points, truncated_times, ThrowPath.CutReason.HIT)
	return path


## Вершины ленты для PRIMITIVE_TRIANGLE_STRIP: по две на точку, ширина `width`, лента
## развёрнута к глазу `eye`. Вырожденный случай (взгляд вдоль линии) даёт запасную нормаль.
static func ribbon(points: PackedVector3Array, eye: Vector3, width: float) -> PackedVector3Array:
	var vertices := PackedVector3Array()
	if points.is_empty():
		return vertices
	var half_width := maxf(width, 0.0) * 0.5
	var last_index := points.size() - 1
	for index in points.size():
		var tangent := _tangent(points, index, last_index)
		var view := eye - points[index]
		var normal := tangent.cross(view)
		if normal.length_squared() < MIN_DIRECTION_LENGTH * MIN_DIRECTION_LENGTH:
			normal = tangent.cross(Vector3.UP)
		if normal.length_squared() < MIN_DIRECTION_LENGTH * MIN_DIRECTION_LENGTH:
			normal = tangent.cross(Vector3.RIGHT)
		if normal.length_squared() < MIN_DIRECTION_LENGTH * MIN_DIRECTION_LENGTH:
			normal = Vector3.RIGHT
		normal = normal.normalized() * half_width
		vertices.append(points[index] + normal)
		vertices.append(points[index] - normal)
	return vertices


## Направление сегмента в точке `index`: соседние точки, у концов — один сосед.
static func _tangent(points: PackedVector3Array, index: int, last_index: int) -> Vector3:
	var tangent: Vector3
	if last_index == 0:
		tangent = Vector3.FORWARD
	elif index == 0:
		tangent = points[1] - points[0]
	elif index == last_index:
		tangent = points[index] - points[index - 1]
	else:
		tangent = points[index + 1] - points[index - 1]
	if tangent.length_squared() < MIN_DIRECTION_LENGTH * MIN_DIRECTION_LENGTH:
		return Vector3.FORWARD
	return tangent.normalized()


## Горизонтальное запасное направление; вырожденное или нечисловое — Vector3.FORWARD.
static func _unit_horizontal(fallback: Vector3) -> Vector3:
	if not fallback.is_finite():
		return Vector3.FORWARD
	var horizontal := Vector3(fallback.x, 0.0, fallback.z)
	if horizontal.length_squared() < MIN_DIRECTION_LENGTH * MIN_DIRECTION_LENGTH:
		return Vector3.FORWARD
	return horizontal.normalized()
