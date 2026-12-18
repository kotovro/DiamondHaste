class_name DurabilityComponent
extends Node
## Прочность объекта (T-32; docs/tech/components.md §3): узел-адаптер над логикой Durability.
##
## Владеет запасом прочности и стадиями, сообщает о событиях сигналами: удар (`damaged`),
## смена шкалы (`durability_changed`), смена стадии (`stage_changed`), разрушение
## (`destroyed`), восстановление (`restored`), догон (`full_state_applied`). Ничего не знает
## о том, кто и зачем бьёт: объект (алмаз, ящик) переводит физику в `apply_impact`.

signal damaged(amount: float, current: float, maximum: float)
signal durability_changed(current: float, maximum: float)
## Смена стадии: новая и предыдущая (previous — для звука/вида).
signal stage_changed(stage: int, previous: int)
signal destroyed
signal restored
## Подключившийся получил текущую прочность (T-34).
signal full_state_applied

@export var config: DurabilityConfig

var rules: Durability
var _authority: Authority = Authority.new()


func bind_authority(value: Authority) -> void:
	_authority = value


func _ready() -> void:
	if config == null:
		config = DurabilityConfig.new()
	rules = Durability.from_config(config)
	rules.changed.connect(_on_rules_changed)
	rules.stage_changed.connect(func(stage: int, previous: int) -> void:
		stage_changed.emit(stage, previous))
	rules.broken.connect(_on_rules_broken)


## Первый компонент прочности среди детей узла (или null): «кто бьёт по ящику» (T-32).
static func of(node: Node) -> DurabilityComponent:
	for child in node.get_children():
		if child is DurabilityComponent:
			return child
	return null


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
## Урон считает логика, рассылку делает событие: значение прочности везде одинаково.
func apply_impact(impact_speed: float) -> float:
	if not _authority.is_host(self):
		return 0.0
	var damage := minf(rules.damage_for_impact(impact_speed), rules.current)
	if damage <= 0.0:
		return 0.0
	_apply_durability.rpc(rules.current - damage, damage)
	return damage


## Хост: мгновенное разрушение (алмаз упал за пределы уровня, ящик разбит).
func destroy() -> void:
	if not _authority.is_host(self):
		return
	_apply_destroy.rpc()


## Хост: восстановить прочность до максимума (чекпоинт, T-24).
func restore() -> void:
	if not _authority.is_host(self):
		return
	_apply_restore.rpc()


## Значение прочности пришло из полного состояния (подключение).
func apply_full_state(current: float) -> void:
	set_current_remote(current)


@rpc("authority", "call_local", "reliable")
func _apply_durability(new_current: float, damage: float) -> void:
	var before := rules.stage()
	var was_broken := rules.is_broken()
	rules.current = new_current
	rules.changed.emit(rules.current, rules.maximum)
	if rules.stage() != before:
		rules.stage_changed.emit(rules.stage(), before)
	if damage > 0.0:
		damaged.emit(damage, rules.current, rules.maximum)
	if not was_broken and rules.is_broken():
		rules.broken.emit()


@rpc("authority", "call_local", "reliable")
func _apply_destroy() -> void:
	rules.destroy()


@rpc("authority", "call_local", "reliable")
func _apply_restore() -> void:
	var was_broken := rules.is_broken()
	rules.reset()
	if was_broken:
		restored.emit()


## Тихо выставить прочность (полное состояние): без сигнала «удар», только шкала.
func set_current_remote(value: float) -> void:
	rules.current = clampf(value, 0.0, rules.maximum)
	durability_changed.emit(rules.current, rules.maximum)


func _on_rules_changed(current: float, maximum: float) -> void:
	durability_changed.emit(current, maximum)


func _on_rules_broken() -> void:
	destroyed.emit()
