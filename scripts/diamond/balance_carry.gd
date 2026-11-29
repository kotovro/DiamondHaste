class_name BalanceCarry
extends RefCounted
## Модель совместного несения B — с равновесием (DIA-50, T-42…T-45).
##
## Крен — горизонтальный вектор: разница скоростей носильщиков раскачивает алмаз,
## самовыравнивание тянет к нулю, действие «выровнять» даёт импульс. Крен перешёл порог —
## алмаз выскальзывает (падение решает хост по `is_fallen()`).
##
## Чистая логика: без узлов, Input и сети. Контракт проверяет
## tests/integration/test_coop_carry_contract.gd — его обязана проходить любая модель
## совместного несения (T-31).

enum Stage { CALM, CRITICAL }

var _config: CoopCarryConfig
var _lean := Vector2.ZERO
var _cooldowns: Dictionary = {}


func _init(config: CoopCarryConfig) -> void:
	_config = config if config != null else CoopCarryConfig.new()


func config() -> CoopCarryConfig:
	return _config


## Новая пара, сброс или чекпоинт: крена нет, кулдауны сняты.
func reset() -> void:
	_lean = Vector2.ZERO
	_cooldowns.clear()


## Шаг модели; только хост. delta — секунды, motion — что делают носильщики.
func update(delta: float, motion: CoopCarryMotion) -> void:
	if delta <= 0.0 or motion == null:
		return
	var difference := Vector2(motion.velocity_a.x - motion.velocity_b.x,
		motion.velocity_a.z - motion.velocity_b.z)
	_lean += difference * _config.lean_gain * delta
	_lean -= _lean * _config.lean_decay * delta
	_tick_cooldowns(delta)


## Импульс выравнивания от носильщика. true — принят (не кулдаун и есть что выравнивать).
func request_level(peer_id: int) -> bool:
	if peer_id == 0 or float(_cooldowns.get(peer_id, 0.0)) > 0.0:
		return false
	if magnitude() <= 0.0001:
		return false
	var direction := _lean.normalized()
	var next := _lean - direction * _config.level_impulse
	# Импульс не переворачивает крен через ноль: гасит до нуля, а не в другую сторону.
	if next.dot(direction) < 0.0:
		next = Vector2.ZERO
	_lean = next
	_cooldowns[peer_id] = _config.level_cooldown
	return true


func lean() -> Vector2:
	return _lean


func magnitude() -> float:
	return _lean.length()


func is_fallen() -> bool:
	return magnitude() >= _config.fall_threshold


## Стадия — производная от крена, как стадии прочности: событием не передаётся.
func stage() -> Stage:
	return Stage.CRITICAL if magnitude() >= _config.fall_threshold * _config.critical_ratio \
		else Stage.CALM


## Горизонтальное направление, куда выскальзывает алмаз при падении.
func fall_direction() -> Vector3:
	if magnitude() <= 0.0001:
		return Vector3.ZERO
	var direction := _lean.normalized()
	return Vector3(direction.x, 0.0, direction.y)


func _tick_cooldowns(delta: float) -> void:
	for peer_id: int in _cooldowns.keys():
		var left := float(_cooldowns[peer_id]) - delta
		if left <= 0.0:
			_cooldowns.erase(peer_id)
		else:
			_cooldowns[peer_id] = left
