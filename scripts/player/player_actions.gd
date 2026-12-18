class_name PlayerActions
extends Node
## Компонент персонажа: действия (DIA-58, T-47) — тонкий адаптер вокруг машины `ActionState`.
##
## Переводит мир Godot в вызовы логики: нажатия движения/прыжка, блок управления тревогой
## (T-20) и потерю алмаза — в отмену, а время — в тик машины. Стартуют действия снаружи
## (`PlayerCarry` по E: «взять»/«положить»), потому ввод действий остаётся в одном месте.
## Машина работает только у владельца персонажа: у напарника своя, его действие локально.
##
## Наблюдатели (поза `PlayerAnimator`, подсказка `Hud`) подписываются на снимок
## `ActionSnapshot` по контракту T-31: сигнал `action_changed(snapshot)` и метод `snapshot()`.

## Действие стартовало (DIA-98, T-59): точная пара «id + старт» для общего канала
## презентации. Испускается до `action_changed`: тот несёт снимок «что сейчас», и по нему
## переход A→B потерял бы «конец A». Единственный подписчик — `Player`.
signal action_started(action_id: StringName)
## Состояние действия изменилось (старт, завершение, отмена).
signal action_changed(snapshot: ActionSnapshot)
## Действие доиграло до конца — точка для эффекта в конце (сейчас мапит `PlayerCarry`).
signal action_finished(action_id: StringName)
## Действие сорвано — эффекта нет, хост не уведомлён.
signal action_cancelled(action_id: StringName, reason: int)

const MOVE_ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right",
]

## Правила и длительности действий; правятся в `data/action_config.tres` (T-49).
@export var config: ActionConfig:
	set(value):
		config = value
		if _state != null:
			_rebuild_state()

var _state: ActionState
var _carry: Node
var _carrying := false
var _started_carrying := false

@onready var player: Player = get_parent()


func _ready() -> void:
	if config == null:
		config = ActionConfig.new()
	_rebuild_state()
	# Потеря алмаза (сигнал компонента переноса) — правило отмены, без опроса состояния.
	_carry = get_parent().get_node_or_null("Carry")
	if _carry != null:
		_carry.connect(&"carrying_changed", _on_carrying_changed)
	# У не-владельца нет ни ввода, ни локальной машины действий.
	set_physics_process(is_multiplayer_authority())


## Начать действие: false — машина занята (К2) или действие неизвестно.
func start(action_id: StringName) -> bool:
	return _state.start(action_id) if _state != null else false


func is_busy() -> bool:
	return _state != null and _state.is_busy()


func current() -> StringName:
	return _state.current() if _state != null else &""


func progress() -> float:
	return _state.progress() if _state != null else 0.0


## Отпустить удерживаемое действие (прицел броска, DIA-60): доигрывает как `finished`,
## эффект — как у обычного завершения. false — удерживаемого действия нет.
func release() -> bool:
	return _state.release() if _state != null else false


## Снимок для наблюдателей (контракт T-31, как `CarryStatus` в DIA-56).
func snapshot() -> ActionSnapshot:
	if _state == null:
		return ActionSnapshot.of(&"", false, 0.0)
	return _state.snapshot()


func _physics_process(delta: float) -> void:
	if _state == null or not _state.is_busy():
		return
	var reason := _cancel_reason()
	if reason >= 0:
		_state.cancel(reason)
		return
	# Страховка от потерянного отпускания (DIA-60, decision-02 = A): окно потеряло фокус,
	# событие не дошло — удержание пропало, прицел снимается БЕЗ броска. Единственный опрос
	# ввода в фиче: источник истины — событие отпускания, это только страховка (T-08).
	if _state.is_held() and not Input.is_action_pressed(&"throw_diamond"):
		# Отдельной причины в контракте CancelReason DIA-58 нет: это сброс без эффекта.
		_state.cancel(ActionState.CancelReason.RESET)
		return
	_state.update(delta)


## Первое сработавшее правило отмены или -1, если действие продолжается.
## Правила берутся по текущему действию: у прицела броска свои два флага (DIA-60),
## у остальных — прежние (DIA-58, решение 02 = B).
func _cancel_reason() -> int:
	if config == null:
		return -1
	var aiming := _state != null and _state.current() == ActionState.DURATIONS_KEY_THROW
	var cancel_on_move := config.aim_cancel_on_move if aiming else config.cancel_on_move
	var cancel_on_jump := config.aim_cancel_on_jump if aiming else config.cancel_on_jump
	if cancel_on_move and _movement_pressed():
		return ActionState.CancelReason.MOVE
	if cancel_on_jump and Input.is_action_pressed(&"jump"):
		return ActionState.CancelReason.JUMP
	if config.cancel_on_controls_locked and player != null and player.is_controls_locked():
		return ActionState.CancelReason.LOCKED
	if config.cancel_on_lost_item and _started_carrying and not _carrying:
		return ActionState.CancelReason.LOST_ITEM
	return -1


func _movement_pressed() -> bool:
	for action: StringName in MOVE_ACTIONS:
		if Input.is_action_pressed(action):
			return true
	return false


func _on_carrying_changed(carrying: bool) -> void:
	_carrying = carrying


func _on_state_started(action_id: StringName) -> void:
	_started_carrying = _carrying
	# Порядок фиксирован (DIA-98, plan.md, «Сигналы»): канал узнаёт о старте раньше, чем
	# наблюдатели получат снимок «что сейчас», иначе смена A→B потеряла бы «конец A».
	action_started.emit(action_id)
	action_changed.emit(_state.snapshot())


func _on_state_finished(action_id: StringName) -> void:
	_started_carrying = false
	action_finished.emit(action_id)
	action_changed.emit(_state.snapshot())


func _on_state_cancelled(action_id: StringName, reason: int) -> void:
	_started_carrying = false
	action_cancelled.emit(action_id, reason)
	action_changed.emit(_state.snapshot())


## Пересобрать машину под новый конфиг (числа и правила правятся в данных, T-49).
func _rebuild_state() -> void:
	if _state != null:
		if _state.started.is_connected(_on_state_started):
			_state.started.disconnect(_on_state_started)
		if _state.finished.is_connected(_on_state_finished):
			_state.finished.disconnect(_on_state_finished)
		if _state.cancelled.is_connected(_on_state_cancelled):
			_state.cancelled.disconnect(_on_state_cancelled)
	_state = ActionState.new(config)
	_state.started.connect(_on_state_started)
	_state.finished.connect(_on_state_finished)
	_state.cancelled.connect(_on_state_cancelled)
