class_name CoopCarry
extends Node
## Узел-адаптер модели совместного несения (DIA-50, часть 5).
##
## Ребёнок Diamond. На хосте шагает модель BalanceCarry по реплицированным скоростям
## пары и пишет Diamond.net_balance; на клиенте сглаживает реплику. Непрерывные сигналы
## крена (balance_changed / balance_stage_changed) и дискретные (balance_lost, leveled) —
## внутренние: Diamond переиспускает их своим подписчикам (как DurabilityComponent).
##
## Модель — сменная стратегия за контрактом test_coop_carry_contract.gd (утиный вызов
## через call(&"метод")); BalanceCarry сейчас, RigidCarry — позже.

enum Stage { CALM, CRITICAL }

signal balance_changed(lean: Vector2, ratio: float, stage: int)
signal balance_stage_changed(stage: int, previous: int)
signal balance_lost(lean: Vector2)
signal leveled(peer_id: int)

@export var config: CoopCarryConfig

var model: RefCounted

var _diamond: Diamond
var _active := false
var _local_balance := Vector2.ZERO
var _stage := Stage.CALM


func _ready() -> void:
	if config == null:
		config = CoopCarryConfig.new()
	model = _make_model(config)


## Фабрика стратегии: новая модель (RigidCarry) готова, когда добавлена сюда и контрактный
## тест зелёный.
func _make_model(source: CoopCarryConfig) -> RefCounted:
	return BalanceCarry.new(source)


func bind_diamond(diamond: Diamond) -> void:
	_diamond = diamond


func is_active() -> bool:
	return _active


func balance() -> Vector2:
	return _local_balance


func magnitude() -> float:
	return _local_balance.length()


func stage() -> int:
	return _stage


## Доля порога падения (0…1): HUD-шкала и наклон модели считают её одинаково на всех пирах.
func balance_ratio() -> float:
	if config.fall_threshold <= 0.0:
		return 0.0
	return clampf(magnitude() / config.fall_threshold, 0.0, 1.0)


## Угол наклона модели алмаза по текущему крену, градусы.
func tilt_degrees() -> float:
	return balance_ratio() * config.max_tilt_degrees


## Новая пара: крен 0, кулдауны сняты. Все пиры, по событию.
func start_pair(_first_id: int, _second_id: int) -> void:
	_active = true
	model.call(&"reset")
	_local_balance = Vector2.ZERO
	_stage = Stage.CALM
	_emit_balance()


## Пара снята: крен 0. Все пиры, по событию.
func end_pair(_remaining_id: int = 0) -> void:
	_active = false
	model.call(&"reset")
	_local_balance = Vector2.ZERO
	_stage = Stage.CALM


## «Выровнять» на хосте: принял ли импульс (кулдаун, крен). Решение события — за Diamond.
func request_level(peer_id: int) -> bool:
	if _diamond == null or not _diamond.is_host():
		return false
	var accepted := model.call(&"request_level", peer_id) as bool
	if accepted:
		# Синхронизировать снимок и реплику сразу, не дожидаясь следующего тика.
		_local_balance = model.call(&"lean") as Vector2
		_diamond.net_balance = _local_balance
	return accepted


## Событие «выровнять» доехало до этого пира: звук/вспышка.
func on_leveled(peer_id: int) -> void:
	leveled.emit(peer_id)


## Событие потери равновесия доехало до этого пира: зафиксировать выпавший крен.
func on_balance_lost(lean: Vector2) -> void:
	balance_lost.emit(lean)


## Шаг модели (каждый физический кадр у Diamond): хост — модель, клиент — сглаживание.
func tick(delta: float) -> void:
	if _diamond == null or not _active:
		return
	if _diamond.is_host():
		_tick_host(delta)
	else:
		_tick_client(delta)
	_emit_balance()


func _tick_host(delta: float) -> void:
	var motion := _make_motion()
	if motion == null:
		return
	model.call(&"update", delta, motion)
	_local_balance = model.call(&"lean") as Vector2
	_diamond.net_balance = _local_balance
	if model.call(&"is_fallen") as bool:
		_diamond.host_balance_lost(_local_balance)


func _tick_client(delta: float) -> void:
	var target: Vector2 = _diamond.net_balance
	var weight := clampf(delta * config.balance_smoothing, 0.0, 1.0)
	_local_balance = _local_balance.lerp(target, weight)


func _make_motion() -> CoopCarryMotion:
	var first := _find_player(_diamond.carrier_id)
	var second := _find_player(_diamond.second_carrier_id)
	if first == null or second == null:
		return null
	return CoopCarryMotion.of(first.velocity, second.velocity)


func _find_player(peer_id: int) -> Player:
	for node in get_tree().get_nodes_in_group("players"):
		if node is Player and node.get_multiplayer_authority() == peer_id:
			return node
	return null


func _emit_balance() -> void:
	var ratio := balance_ratio()
	var new_stage := Stage.CRITICAL \
		if magnitude() >= config.fall_threshold * config.critical_ratio else Stage.CALM
	if new_stage != _stage:
		var previous := _stage
		_stage = new_stage
		balance_stage_changed.emit(_stage, previous)
	balance_changed.emit(_local_balance, ratio, _stage)
