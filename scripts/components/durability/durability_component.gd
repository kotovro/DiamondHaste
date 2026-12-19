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

var _rules: Durability
var _authority: Authority = Authority.new()


func bind_authority(value: Authority) -> void:
	_authority = value


func _ready() -> void:
	if config == null:
		config = DurabilityConfig.new()
	_rules = Durability.from_config(config)
	_rules.changed.connect(_on_rules_changed)
	_rules.stage_changed.connect(func(stage: int, previous: int) -> void:
		stage_changed.emit(stage, previous))
	_rules.damaged.connect(func(amount: float, current: float, maximum: float) -> void:
		damaged.emit(amount, current, maximum))
	_rules.broken.connect(_on_rules_broken)


## Первый компонент прочности среди детей узла (или null): «кто бьёт по ящику» (T-32).
static func of(node: Node) -> DurabilityComponent:
	for child in node.get_children():
		if child is DurabilityComponent:
			return child
	return null


func current() -> float:
	return _rules.current


func maximum() -> float:
	return _rules.maximum


func ratio() -> float:
	return _rules.ratio()


func stage() -> Durability.Stage:
	return _rules.stage()


func is_broken() -> bool:
	return _rules.is_broken()


## Хост: удар со сменой скорости impact_speed. Возвращает фактически нанесённый урон.
## Урон считает логика, состояние меняет только RPC через _rules.apply_damage().
func apply_impact(impact_speed: float) -> float:
	if not _authority.is_host(self):
		return 0.0
	var damage := minf(_rules.damage_for_impact(impact_speed), _rules.current)
	if not is_finite(damage) or damage <= 0.0:
		return 0.0
	_apply_durability.rpc(damage)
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
func _apply_durability(damage: float) -> void:
	_rules.apply_damage(damage)


@rpc("authority", "call_local", "reliable")
func _apply_destroy() -> void:
	_rules.destroy()


@rpc("authority", "call_local", "reliable")
func _apply_restore() -> void:
	var was_broken := _rules.is_broken()
	_rules.reset()
	if was_broken:
		restored.emit()


## Тихо выставить прочность (полное состояние): без сигнала «удар», только шкала.
func set_current_remote(value: float) -> void:
	_rules.set_current(value)


func _on_rules_changed(current: float, maximum: float) -> void:
	durability_changed.emit(current, maximum)


func _on_rules_broken() -> void:
	destroyed.emit()
