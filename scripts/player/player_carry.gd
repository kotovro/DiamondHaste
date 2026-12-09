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
##
## Ввод действий (E/Q/F) остаётся здесь: «взять» и «положить» стартуют одним маршрутом
## `_start_action` (DIA-58, К2, DIA-82), а эффект применяют существующие
## `Diamond.request_pick_up`/`request_put_down`. Длительность «взять» — `pick_up_seconds`:
## по решению 01 = C там 0, поэтому машина завершает действие в том же кадре (К1), а вернуть
## вес взятию — одна правка числа в конфиге. Пока действие идёт, другие не стартуют.
##
## F с DIA-60 — удержание: нажатие начинает прицел (`&"throw"`, удерживаемое действие),
## отпускание — бросок по направлению вида. Отпускание обрабатывается до гейта занятости,
## иначе оно съедалось бы правилом «пока действие идёт, ввод не принимается».

## Персонаж взял алмаз или перестал его нести.
signal carrying_changed(carrying: bool)
## Снимок состояния переноса и выносливости изменился (DIA-56, контракт источника статуса).
signal status_changed(status: CarryStatus)

@export var config: CarryConfig

var stamina: Stamina

var _diamond: Diamond
var _carrying := false
var _actions: Node

@onready var player: Player = get_parent()


func _ready() -> void:
	# Поставщик контракта модификаторов движения (MovementModifiers, DIA-55).
	add_to_group("movement_modifiers")
	if config == null:
		config = CarryConfig.new()
	stamina = Stamina.from_config(config)
	stamina.depleted.connect(_on_stamina_depleted)
	stamina.changed.connect(_on_stamina_changed)
	# Машина действий живёт рядом: по её завершении применяется эффект (DIA-58).
	_actions = get_parent().get_node_or_null("Actions")
	if _actions != null:
		_actions.connect(&"action_finished", _on_action_finished)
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


## Бросок — туда, куда смотрит вид, включая наклон (Д3, DIA-60).
func throw_diamond() -> void:
	if _carrying:
		_diamond.request_throw.rpc_id(1, player.aim_direction())


# --- Внутреннее ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if is_multiplayer_authority():
		# Вдвоём выносливость не тратится (DESIGN.md, coop-carry.md §5): остаётся только одиночное несение.
		stamina.tick(delta, _carrying and not is_coop())


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or player.is_controls_locked():
		return
	# Правая кнопка мыши — заморозить прицел на месте (решение владельца 2026-12-05): направление
	# броска и разворот корпуса замирают, камеру можно вести и смотреть на дугу со стороны.
	# Обрабатывается до гейта занятости, как и отпускание F: пока прицел идёт, машина занята.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed and _is_aiming():
			player.set_aim_lock(true)
		elif not event.pressed:
			player.set_aim_lock(false)
		return
	# Отпускание F — до гейта занятости (DIA-60, план «Прицел: ввод, порядок кадра», п. 1):
	# иначе правило «пока действие идёт, ввод не принимается» съело бы сам бросок.
	# Отпускание без прицела ничего не делает и чужих действий не рвёт.
	if event.is_action_released("throw_diamond"):
		_release_aim()
		return
	# Пока действие идёт, другие не стартуют и не копятся в очередь (К2).
	if _action_busy():
		return
	if event.is_action_pressed("interact"):
		if _carrying:
			_start_action(&"put_down")
		elif _diamond != null and _diamond.carrier_id != 0:
			join_carry()
		else:
			# «Взять» стартует тем же маршрутом, что и «положить» (DIA-82): длительность —
			# число `pick_up_seconds` в данных. При 0 с машина завершает действие в этом же
			# кадре и эффект приходит по `finished`, поэтому К1 («алмаз в руках в тот же
			# кадр») сохраняется; ненулевое число возвращает взятию вес.
			_start_action(&"pick_up")
	elif event.is_action_pressed("pass_diamond"):
		pass_diamond()
	elif event.is_action_pressed("throw_diamond"):
		_start_aim()
	elif event.is_action_pressed("level_balance"):
		if is_coop():
			_diamond.request_level.rpc_id(1)


## Действие идёт: ввод действий заблокирован (К2).
func _action_busy() -> bool:
	return _actions != null and bool(_actions.call(&"is_busy"))


## Нажатие F: прицел начинается, только если алмаз в руках и несём не вдвоём (К6, К7,
## DIA-50). Иначе F ничего не делает — ни действия, ни очереди.
func _start_aim() -> void:
	if not _carrying or is_coop():
		return
	_start_action(ActionState.DURATIONS_KEY_THROW)


## Отпускание F: отпускает только идущий прицел; чужое действие не трогает (К7).
func _release_aim() -> void:
	if _is_aiming():
		_actions.call(&"release")


## Идёт ли прицел броска: только тогда правая кнопка мыши его морозит.
func _is_aiming() -> bool:
	return _actions != null and StringName(_actions.call(&"current")) == ActionState.DURATIONS_KEY_THROW


## Старт действия через машину: эффект применит _apply_action по её завершении (DIA-58).
## Единственный маршрут для всех действий, включая «взять» (DIA-82): длительность берётся из
## конфига, и при 0 с машина завершает действие в том же кадре — эффект приходит по `finished`.
func _start_action(action_id: StringName) -> void:
	if _actions == null:
		_apply_action(action_id)
		return
	# busy/неизвестное действие — false, эффекта нет; без очереди и без повтора (К2).
	_actions.call(&"start", action_id)


## Маппинг «идентификатор действия → эффект» в одном месте (plan.md, «Порядок отмены», п. 4).
func _apply_action(action_id: StringName) -> void:
	match action_id:
		&"pick_up":
			pick_up()
		&"put_down":
			put_down()
		ActionState.DURATIONS_KEY_THROW:
			throw_diamond()


## Действие доиграло: применяем его эффект существующими запросами к хосту.
func _on_action_finished(action_id: StringName) -> void:
	_apply_action(action_id)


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
