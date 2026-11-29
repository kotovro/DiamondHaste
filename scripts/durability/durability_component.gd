class_name DurabilityComponent
extends Node
## Прочность объекта (T-32; docs/tech/components.md §3): узел-адаптер над логикой Durability.
##
## Владеет запасом прочности и стадиями, сообщает о событиях сигналами: удар (`damaged`),
## смена шкалы (`changed`), смена стадии (`stage_changed`), разрушение (`destroyed`),
## восстановление (`restored`), догон (`full_state_applied`). Ничего не знает о том, кто
## и зачем бьёт: объект (алмаз, ящик) переводит физику в `apply_impact`.
##
## Решает хост. Сетевые RPC (`_apply_durability`, `_apply_full_state`) добавляются вместе
## с переносом алмаза на компонент (DIA-13, следующий шаг): сейчас компонент работает
## локально и покрыт контрактным тестом.

signal damaged(amount: float, current: float, maximum: float)
signal changed(current: float, maximum: float)
signal stage_changed(stage: int)
signal destroyed
signal restored
## Подключившийся получил текущую прочность (T-34).
signal full_state_applied

@export var config: DurabilityConfig

var rules: Durability


func _ready() -> void:
	if config == null:
		config = DurabilityConfig.new()
	rules = Durability.from_config(config)
	rules.changed.connect(_on_rules_changed)
	rules.stage_changed.connect(func(stage: int) -> void: stage_changed.emit(stage))
	rules.broken.connect(_on_rules_broken)


func current() -> float:
	return rules.current


func maximum() -> float:
	return rules.maximum


func ratio() -> float:
	return rules.ratio()


func stage() -> Durability.Stage:
	return rules.stage()


func is_broken() -> bool:
	return rules.is_broken()


## Хост: удар со сменой скорости impact_speed. Возвращает фактически нанесённый урон.
## Урон за удар считается логикой; здесь только вызов и сигнал.
func apply_impact(impact_speed: float) -> float:
	var damage := rules.apply_impact(impact_speed)
	if damage > 0.0:
		damaged.emit(damage, rules.current, rules.maximum)
	return damage


## Хост: мгновенное разрушение (алмаз упал за пределы уровня, ящик сгорел).
func destroy() -> void:
	rules.destroy()


## Хост: восстановить прочность до максимума (чекпоинт, T-24).
func restore() -> void:
	var was_broken := rules.is_broken()
	rules.reset()
	if was_broken:
		restored.emit()


func _on_rules_changed(current: float, maximum: float) -> void:
	changed.emit(current, maximum)


func _on_rules_broken() -> void:
	destroyed.emit()
