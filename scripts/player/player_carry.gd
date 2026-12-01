class_name PlayerCarry
extends Node
## Компонент персонажа: перенос алмаза одним игроком и выносливость.
##
## Несёт ли персонаж алмаз, решает хост; компонент узнаёт об этом из события
## Diamond.carrier_changed и испускает своё carrying_changed. Действия (взять, положить,
## передать, бросить) уходят хосту запросами Diamond.request_*.
## Алмаз подключается извне через bind_diamond() (в игре — Main).
##
## Состояние переноса и выносливости — событийный снимок CarryStatus (DIA-56): сигнал
## status_changed(status) и метод status() для начального снимка. Подписчики (HUD, звук,
## подсказки) берут данные из payload и не читают stamina/config/components напрямую.

## Персонаж взял алмаз или перестал его нести.
signal carrying_changed(carrying: bool)
## Снимок состояния переноса и выносливости изменился (DIA-56, контракт источника статуса).
signal status_changed(status: CarryStatus)

@export var config: CarryConfig

var stamina: Stamina

var _diamond: Diamond
var _carrying := false

@onready var player: Player = get_parent()


func _ready() -> void:
	# Поставщик контракта модификаторов движения (MovementModifiers, DIA-55).
	add_to_group("movement_modifiers")
	if config == null:
		config = CarryConfig.new()
	stamina = Stamina.from_config(config)
	stamina.depleted.connect(_on_stamina_depleted)
	stamina.changed.connect(_on_stamina_changed)
	_emit_status()


## Снимок состояния переноса и выносливости для подписчиков (DIA-56).
func status() -> CarryStatus:
	return CarryStatus.of(_carrying, stamina.current, stamina.maximum, stamina.min_to_pick_up)


func bind_diamond(diamond: Diamond) -> void:
	if _diamond == diamond:
		return
	if _diamond and _diamond.carrier_changed.is_connected(_on_carrier_changed):
		_diamond.carrier_changed.disconnect(_on_carrier_changed)
	_diamond = diamond
	if _diamond:
		_diamond.carrier_changed.connect(_on_carrier_changed)
		_on_carrier_changed(_diamond.carrier_id)
	_emit_status()


func is_carrying() -> bool:
	return _carrying


func speed_multiplier() -> float:
	if is_coop():
		return config.coop_speed_multiplier
	return config.speed_multiplier if _carrying else 1.0


func can_jump() -> bool:
	return not _carrying


## С алмазом нельзя взаимодействовать с объектами уровня (DESIGN.md, «Перенос алмаза»).
func can_interact_with_objects() -> bool:
	return not _carrying


# --- Действия (запросы к хосту) ------------------------------------------------

func pick_up() -> void:
	if _diamond and not _carrying and stamina.can_pick_up():
		_diamond.request_pick_up.rpc_id(1)


## Взяться за алмаз вдвоём (DIA-50): напарник несёт, я рядом и с выносливостью.
## Отпустить алмаз в паре: второй продолжает нести один (DIA-50).
func leave_carry() -> void:
	if is_coop():
		_diamond.request_leave_coop.rpc_id(1)


## Несем вдвоём: второй носильщик есть и это я (DIA-50).
func is_coop() -> bool:
	return _diamond != null and _carrying and _diamond.second_carrier_id != 0


## Текущее равновесие пары (DIA-50) для позы и крена корпуса; вне пары — ноль.
func balance() -> Vector2:
	if not is_coop():
		return Vector2.ZERO
	return _diamond.net_balance


func join_carry() -> void:
	if _diamond == null or _carrying or not stamina.can_pick_up():
		return
	if _diamond.carrier_id == 0 or _diamond.second_carrier_id != 0:
		return
	_diamond.request_join_carry.rpc_id(1)


func put_down() -> void:
	if _carrying:
		_diamond.request_put_down.rpc_id(1)


func pass_diamond() -> void:
	if _carrying:
		_diamond.request_pass.rpc_id(1)


## Бросок — туда, куда повёрнут персонаж.
func throw_diamond() -> void:
	if _carrying:
		_diamond.request_throw.rpc_id(1, player.facing_direction())


# --- Внутреннее ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if is_multiplayer_authority():
		# Вдвоём выносливость не тратится (DESIGN.md, coop-carry.md §5): остаётся только одиночное несение.
		stamina.tick(delta, _carrying and not is_coop())


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or player.is_controls_locked():
		return
	if event.is_action_pressed("interact"):
		if _carrying:
			put_down()
		elif _diamond != null and _diamond.carrier_id != 0:
			join_carry()
		else:
			pick_up()
	elif event.is_action_pressed("pass_diamond"):
		pass_diamond()
	elif event.is_action_pressed("throw_diamond"):
		throw_diamond()
	elif event.is_action_pressed("level_balance"):
		if is_coop():
			_diamond.request_level.rpc_id(1)


func _on_carrier_changed(carrier_id: int) -> void:
	var carrying := _diamond != null and _diamond.is_carried_by(player.get_multiplayer_authority())
	if carrying != _carrying:
		_carrying = carrying
		carrying_changed.emit(carrying)
	_emit_status()


func _on_stamina_changed(_current: float, _maximum: float) -> void:
	_emit_status()


## Выносливость кончилась — персонаж кладёт алмаз на пол.
func _on_stamina_depleted() -> void:
	if is_multiplayer_authority():
		put_down()


func _emit_status() -> void:
	if stamina == null:
		return
	status_changed.emit(status())
