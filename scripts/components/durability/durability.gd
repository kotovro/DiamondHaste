class_name Durability
extends RefCounted
## Запас прочности объекта: удары уменьшают его, на нуле объект разрушен.
## Чистая логика: исполняется на хосте, покрыта tests/unit/test_durability.gd.
##
## Стадии (T-32) — производная от доли остатка: их считает каждая машина одинаково,
## событием передаётся только смена стадии, а не сама шкала.

signal changed(current: float, maximum: float)
## Смена стадии: новая и предыдущая (previous — для звука/вида, «из какой в какую»).
signal stage_changed(stage: int, previous: int)
## Нанесён урон: фактически снято, остаток и максимум (до broken при разрушении).
signal damaged(amount: float, current: float, maximum: float)
signal broken

enum Stage { INTACT, DAMAGED, CRITICAL, BROKEN }

var maximum: float
## Текущий запас только для чтения: меняется методами Durability.
var current: float:
	get:
		return _current

var _current: float
## Удары со сменой скорости не больше порога не повреждают, м/с.
var min_impact_speed: float
## Урон за каждый м/с сверх порога.
var damage_per_speed: float
## Пороги стадий по доле остатка: [0] — ниже DAMAGED, [1] — ниже CRITICAL.
var stage_thresholds: PackedFloat32Array


func _init(p_maximum: float = 100.0, p_min_impact_speed: float = 3.5,
		p_damage_per_speed: float = 8.0,
		p_stage_thresholds: PackedFloat32Array = PackedFloat32Array([0.667, 0.333])) -> void:
	maximum = p_maximum
	_current = p_maximum
	min_impact_speed = p_min_impact_speed
	damage_per_speed = p_damage_per_speed
	stage_thresholds = p_stage_thresholds


static func from_durability_config(config: DurabilityConfig) -> Durability:
	return from_config(config)


static func from_config(config: DurabilityConfig) -> Durability:
	var source := config if config != null else DurabilityConfig.new()
	return Durability.new(source.max_durability, source.min_impact_speed,
			source.damage_per_speed, source.stage_thresholds)


func is_broken() -> bool:
	return _current <= 0.0


func ratio() -> float:
	return _current / maximum if maximum > 0.0 else 0.0


## Стадия по доле остатка. Граница входит в старшую стадию (ratio >= порог — ещё INTACT).
func stage() -> Stage:
	return stage_for(ratio(), stage_thresholds)


## Стадия по доле остатка и порогам (чистая функция, T-32). BROKEN — только при ratio <= 0.
static func stage_for(ratio_value: float, thresholds: PackedFloat32Array) -> Stage:
	if ratio_value <= 0.0:
		return Stage.BROKEN
	var damaged_below := thresholds[0] if thresholds.size() > 0 else 0.667
	var critical_below := thresholds[1] if thresholds.size() > 1 else 0.333
	if ratio_value < critical_below:
		return Stage.CRITICAL
	if ratio_value < damaged_below:
		return Stage.DAMAGED
	return Stage.INTACT


func damage_for_impact(impact_speed: float) -> float:
	if impact_speed <= min_impact_speed:
		return 0.0
	return (impact_speed - min_impact_speed) * damage_per_speed


## Единственный путь урона: меняет запас, возвращает фактически нанесённый урон.
## Нечисловой, отрицательный или нулевой урон ничего не делает и молчит.
func apply_damage(amount: float) -> float:
	if not is_finite(amount) or amount <= 0.0 or is_broken():
		return 0.0
	var damage := minf(amount, _current)
	if damage <= 0.0:
		return 0.0
	var before := stage()
	_current -= damage
	changed.emit(_current, maximum)
	_emit_stage(before)
	damaged.emit(damage, _current, maximum)
	if is_broken():
		broken.emit()
	return damage


## Применить удар; считает урон и делегирует в apply_damage(), возвращает нанесённый урон.
func apply_impact(impact_speed: float) -> float:
	return apply_damage(damage_for_impact(impact_speed))


## Мгновенное разрушение (например, алмаз упал за пределы уровня).
func destroy() -> void:
	if is_broken():
		return
	var before := stage()
	_current = 0.0
	changed.emit(_current, maximum)
	_emit_stage(before)
	broken.emit()


func reset() -> void:
	if is_equal_approx(_current, maximum):
		return
	var before := stage()
	_current = maximum
	changed.emit(_current, maximum)
	_emit_stage(before)


## Синоним reset() для чекпоинта/сброса (T-32).
func restore() -> void:
	reset()


## Выставить запас из полного состояния: только changed, без урона и смены стадии.
func set_current(value: float) -> void:
	_current = clampf(value, 0.0, maximum)
	changed.emit(_current, maximum)


func _emit_stage(before: Stage) -> void:
	var after := stage()
	if after != before:
		stage_changed.emit(after, before)
