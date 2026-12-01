class_name MovementRules
extends RefCounted
## Чистые правила движения персонажа: целевая скорость, разгон, поворот, прыжок (DIA-55).
##
## Без узлов, Input и физики: только числа из MovementConfig. Задача узла-адаптера —
## прочитать ввод и физику и вызвать эти методы (ARCHITECTURE.md, «Три слоя»).

var _config: MovementConfig


static func from_config(source: MovementConfig) -> MovementRules:
	var rules := MovementRules.new()
	rules._config = source if source != null else MovementConfig.new()
	return rules


func config() -> MovementConfig:
	return _config


## Целевая горизонтальная скорость: направление (берётся проекция XZ) × walk_speed ×
## множитель скорости. Нулевое направление даёт нулевую скорость.
func target_velocity(direction: Vector3, speed_multiplier: float) -> Vector3:
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.000001:
		return Vector3.ZERO
	return flat.normalized() * _config.walk_speed * maxf(speed_multiplier, 0.0)


## Разгон к целевой скорости по XZ за delta; вертикальная составляющая не меняется.
func approach_velocity(current: Vector3, target: Vector3, delta: float) -> Vector3:
	var step := _config.acceleration * maxf(delta, 0.0)
	return Vector3(
		move_toward(current.x, target.x, step),
		current.y,
		move_toward(current.z, target.z, step))


## Поворот модели к направлению движения; нулевое направление оставляет угол как был.
func turn_yaw(current_yaw: float, direction: Vector3, delta: float) -> float:
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.000001:
		return current_yaw
	var wanted := atan2(-flat.x, -flat.z)
	return lerp_angle(current_yaw, wanted, _config.turn_speed * maxf(delta, 0.0))


func jump_velocity() -> float:
	return _config.jump_velocity
