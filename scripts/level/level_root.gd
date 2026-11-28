class_name LevelRoot
extends Node3D
## Уровень: текущий чекпоинт, тревога, сброс и финал (T-23, T-24; game-flow.md §3).
##
## Владелец общего состояния уровня на всех пирах. Все причины сброса со всех секций
## (поимка, касание лучом, разрушение алмаза) сходятся в report_caught; хост рассылает
## тревогу, держит паузу config.reset_delay и рассылает сброс. Правила — LevelFlow
## (чистая логика), внутри него — SectionReset: «одно срабатывание — один сброс» (T-17).
##
## Секции находит по группе sections в порядке дерева; секция сообщает о срабатывании
## препятствия сама, но решение и рассылку делает уровень. Подписчики (HUD, CaughtFeedback,
## SectionAudio) слушают события уровня, а не секции.

## Началась тревога: cause — SectionReset.Cause, actor_id — peer id виновника или 0.
signal alarm_started(cause: int, actor_id: int)
## Хост запланировал сброс через delay секунд: тайминг презентации (DIA-56).
signal reset_scheduled(delay: float)
## Сброс выполнен: свои персонажи на точках, секции взведены.
signal section_reset(section_id: String)
## Чекпоинт засчитан (DIA-12, узел Checkpoint).
signal checkpoint_reached(index: int, checkpoint_id: String)
## Финальный чекпоинт: уровень пройден.
signal finale_reached()
## Уровень начался с чекпоинта.
signal level_started(checkpoint_id: String)
## Подключившийся догнал состояние: длящиеся реакции показывают его «с середины» (T-34).
signal full_state_applied()

@export var config: SectionConfig
## Индекс финального чекпоинта: достижение завершает уровень.
@export var finale_index: int = 0

var flow := LevelFlow.new()

var _diamond: Diamond
var _sections: Array[SectionRoot] = []
var _reset_timer: Timer


func _ready() -> void:
	add_to_group("levels")
	if config == null:
		config = SectionConfig.new()
	flow = LevelFlow.new(finale_index)
	# Пока выбор стартового чекпоинта не подключён (DIA-15), уровень играется с первого.
	flow.start(0)
	_reset_timer = Timer.new()
	_reset_timer.name = "ResetTimer"
	_reset_timer.one_shot = true
	_reset_timer.timeout.connect(_on_reset_timer_timeout)
	add_child(_reset_timer)
	_collect_sections(self)
	multiplayer.peer_connected.connect(_on_peer_connected)


func bind_diamond(diamond: Diamond) -> void:
	if _diamond == diamond:
		return
	if is_instance_valid(_diamond) and _diamond.destroyed.is_connected(_on_diamond_destroyed):
		_diamond.destroyed.disconnect(_on_diamond_destroyed)
	_diamond = diamond
	if _diamond:
		_diamond.destroyed.connect(_on_diamond_destroyed)


func sections() -> Array[SectionRoot]:
	return _sections.duplicate()


func is_alarm() -> bool:
	return flow.is_alarm()


func current_index() -> int:
	return flow.current


func is_finished() -> bool:
	return flow.is_finished()


## Единственный вход для всех причин сброса. Только хост; во время тревоги — ничего (T-17).
func report_caught(cause: SectionReset.Cause, actor_id: int) -> void:
	if not multiplayer.is_server() or flow.is_alarm() or flow.is_finished():
		return
	_apply_alarm_started.rpc(cause, actor_id)
	_reset_timer.start(config.reset_delay)


## Начать уровень с чекпоинта: снимает тревогу одним переходом (К52).
func start_level(index: int) -> bool:
	if not flow.start(index):
		return false
	_set_sections_armed(true)
	level_started.emit(_checkpoint_id(index))
	return true


# --- События (хост → все пиры) -------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _apply_alarm_started(cause: int, actor_id: int) -> void:
	if not flow.begin_alarm(cause as SectionReset.Cause, actor_id):
		return
	_set_sections_armed(false)
	for player: Player in _local_players():
		player.set_controls_locked(config.lock_controls_during_alarm)
	reset_scheduled.emit(config.reset_delay)
	alarm_started.emit(cause, actor_id)


@rpc("authority", "call_local", "reliable")
func _apply_section_reset(index: int) -> void:
	flow.finish_alarm()
	for player: Player in _local_players():
		player.respawn()
		player.set_controls_locked(false)
	_set_sections_armed(true)
	section_reset.emit(_checkpoint_id(index))


@rpc("authority", "call_local", "reliable")
func _apply_checkpoint_reached(index: int) -> void:
	if not flow.reach(index):
		return
	checkpoint_reached.emit(index, _checkpoint_id(index))
	if flow.is_finished():
		finale_reached.emit()


## Подключившийся пир получает состояние уровня разом (T-34, замечание ревью №4).
@rpc("authority", "call_remote", "reliable")
func _apply_full_state(state: Dictionary) -> void:
	var index: int = int(state.get("index", 0))
	var alarm: bool = bool(state.get("alarm", false))
	if not flow.is_active() and not flow.is_finished():
		flow.start(index)
	if alarm and flow.begin_alarm(int(state.get("cause", 0)) as SectionReset.Cause,
			int(state.get("actor_id", 0))):
		_set_sections_armed(false)
		for player: Player in _local_players():
			player.set_controls_locked(config.lock_controls_during_alarm)
		reset_scheduled.emit(float(state.get("alarm_remaining", config.reset_delay)))
		alarm_started.emit(int(state.get("cause", 0)), int(state.get("actor_id", 0)))
	full_state_applied.emit()


# --- Причины (только хост) -----------------------------------------------------

func _on_diamond_destroyed() -> void:
	if multiplayer.is_server():
		report_caught(SectionReset.Cause.DIAMOND_DESTROYED, 0)


func _on_reset_timer_timeout() -> void:
	if not multiplayer.is_server():
		return
	if is_instance_valid(_diamond):
		_diamond.reset_to_start()
	_apply_section_reset.rpc(flow.current)


func _on_peer_connected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	var state := {
		"index": flow.current,
		"alarm": flow.is_alarm(),
		"cause": flow.cause(),
		"actor_id": flow.actor_id(),
		"alarm_remaining": _reset_timer.time_left if flow.is_alarm() else 0.0,
	}
	_apply_full_state.rpc_id(peer_id, state)


# --- Внутреннее ----------------------------------------------------------------

## Секции уровня в порядке дерева: их _ready уже выполнен (дети раньше родителя).
func _collect_sections(node: Node) -> void:
	for child: Node in node.get_children():
		if child is SectionRoot:
			var section := child as SectionRoot
			_sections.append(section)
			section.bind_level(self)
		else:
			_collect_sections(child)


func _set_sections_armed(armed: bool) -> void:
	for section: SectionRoot in _sections:
		if is_instance_valid(section):
			section.set_obstacles_armed(armed)


func _checkpoint_id(index: int) -> String:
	if index >= 0 and index < _sections.size():
		return _sections[index].section_id
	return ""


## Персонажи, которыми управляет эта машина.
func _local_players() -> Array[Player]:
	var result: Array[Player] = []
	for node: Node in get_tree().get_nodes_in_group("players"):
		if node is Player and is_instance_valid(node) and not node.is_queued_for_deletion() \
				and node.is_multiplayer_authority():
			result.append(node as Player)
	return result
