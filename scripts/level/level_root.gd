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
var _checkpoints: Array[Checkpoint] = []
var _reset_timer: Timer
var _arm_timer: Timer
var _clocks_started := false


func _ready() -> void:
	add_to_group("levels")
	if config == null:
		config = SectionConfig.new()
	_collect_sections(self)
	_collect_checkpoints()
	for child: Node in get_children():
		if child is LevelAudio:
			(child as LevelAudio).bind_level(self)
	if not _checkpoints.is_empty():
		finale_index = _checkpoints.size() - 1
	flow = LevelFlow.new(finale_index)
	# Пока выбор стартового чекпоинта не подключён (DIA-15), уровень играется с первого.
	flow.start(0)
	_reset_timer = Timer.new()
	_reset_timer.name = "ResetTimer"
	_reset_timer.one_shot = true
	_reset_timer.timeout.connect(_on_reset_timer_timeout)
	add_child(_reset_timer)
	_arm_timer = Timer.new()
	_arm_timer.name = "ArmTimer"
	_arm_timer.one_shot = true
	_arm_timer.timeout.connect(_on_arm_timer_timeout)
	add_child(_arm_timer)
	multiplayer.peer_connected.connect(_on_peer_connected)


func bind_diamond(diamond: Diamond) -> void:
	if _diamond == diamond:
		return
	if is_instance_valid(_diamond):
		if _diamond.destroyed.is_connected(_on_diamond_destroyed):
			_diamond.destroyed.disconnect(_on_diamond_destroyed)
		if _diamond.coop_joined.is_connected(_on_carriers_changed):
			_diamond.coop_joined.disconnect(_on_carriers_changed)
		if _diamond.coop_left.is_connected(_on_carriers_changed):
			_diamond.coop_left.disconnect(_on_carriers_changed)
	_diamond = diamond
	if _diamond:
		_diamond.destroyed.connect(_on_diamond_destroyed)
		_diamond.coop_joined.connect(_on_carriers_changed)
		_diamond.coop_left.connect(_on_carriers_changed)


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


## Отчёт носильщика: своё тело вошло в зону чекпоинта (game-flow.md §3, T-24).
@rpc("any_peer", "call_remote", "reliable")
func request_report_checkpoint(index: int) -> void:
	_host_report_checkpoint(multiplayer.get_remote_sender_id(), index)


## Проверка отчёта на хосте: отправитель — носильщик, чекпоинт следующий, позиция в допуске.
## true — чекпоинт засчитан и разослан.
func _host_report_checkpoint(sender_id: int, index: int) -> bool:
	if not multiplayer.is_server() or _diamond == null:
		return false
	if not _diamond.is_carried_by(sender_id):
		return false
	if not flow.can_reach(index):
		return false
	var checkpoint := checkpoint_at(index)
	if checkpoint == null:
		return false
	var player := _player_by_id(sender_id)
	if player != null and not checkpoint.is_within(player.global_position):
		return false
	_diamond.restore_full()
	_apply_checkpoint_reached.rpc(index)
	return true


func checkpoint_at(index: int) -> Checkpoint:
	if index >= 0 and index < _checkpoints.size():
		return _checkpoints[index]
	return null


func checkpoints() -> Array[Checkpoint]:
	return _checkpoints.duplicate()


## Начать уровень с чекпоинта: снимает тревогу одним переходом (К52) и рассылает событие,
## по которому каждая машина пересоздаёт секции и ставит всех на точки чекпоинта.
func start_level(index: int) -> bool:
	if not flow.start(index):
		return false
	if multiplayer.is_server():
		_apply_level_started.rpc(index)
	return true


## Часы секций включаются, когда уровень стал играбельным (DIA-14): до этого секции
## выключены вместе с уровнем, а время по системным часам уже шло бы.
func _process(_delta: float) -> void:
	if _clocks_started or not flow.is_active():
		return
	_start_clocks()


func _start_clocks() -> void:
	_clocks_started = true
	for section: SectionRoot in _sections:
		section.reset_clock()
	_arm_sections_after_delay()


func _pause_clocks() -> void:
	for section: SectionRoot in _sections:
		section.pause_clock()


func _resume_clocks() -> void:
	for section: SectionRoot in _sections:
		section.resume_clock()


func _clocks() -> Dictionary:
	var result := {}
	for section: SectionRoot in _sections:
		result[section.section_id] = section.clock.elapsed_now()
	return result


func _apply_clocks(data: Dictionary) -> void:
	var now := Time.get_ticks_usec()
	for section: SectionRoot in _sections:
		if data.has(section.section_id):
			section.clock.set_elapsed(float(data[section.section_id]), now)


# --- События (хост → все пиры) -------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _apply_level_started(index: int) -> void:
	if not flow.start(index):
		return
	for section: SectionRoot in _sections:
		section.recreate_content()
	var checkpoint := checkpoint_at(index)
	if checkpoint != null:
		for player: Player in _local_players():
			player.respawn_at(checkpoint.spawn_point(player.get_multiplayer_authority()))
		if multiplayer.is_server() and is_instance_valid(_diamond):
			_diamond.place_at(checkpoint.diamond_point.global_transform)
	_start_clocks()
	level_started.emit(_checkpoint_id(index))

@rpc("authority", "call_local", "reliable")
func _apply_alarm_started(cause: int, actor_id: int) -> void:
	if not flow.begin_alarm(cause as SectionReset.Cause, actor_id):
		return
	_set_sections_armed(false)
	_arm_timer.stop()
	for player: Player in _local_players():
		player.set_controls_locked(config.lock_controls_during_alarm)
	_pause_clocks()
	reset_scheduled.emit(config.reset_delay)
	alarm_started.emit(cause, actor_id)


@rpc("authority", "call_local", "reliable")
func _apply_section_reset(index: int) -> void:
	flow.finish_alarm()
	var checkpoint := checkpoint_at(index)
	# Алмаз возвращается к текущему чекпоинту, а не к началу уровня (T-24): неважно,
	# несли его, положили на пол или бросили — секция начинается с чекпоинта.
	if multiplayer.is_server() and is_instance_valid(_diamond):
		if checkpoint != null:
			_diamond.place_at(checkpoint.diamond_point.global_transform)
		else:
			_diamond.reset_to_start()
	var section := _section_at(index)
	if section != null:
		section.recreate_content()
	_resume_clocks()
	if section != null:
		section.reset_clock()
	for player: Player in _local_players():
		var peer_id := player.get_multiplayer_authority()
		if checkpoint != null:
			player.respawn_at(checkpoint.spawn_point(peer_id))
		else:
			player.respawn()
		player.set_controls_locked(false)
	_arm_sections_after_delay()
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
		_arm_timer.stop()
		for player: Player in _local_players():
			player.set_controls_locked(config.lock_controls_during_alarm)
		reset_scheduled.emit(float(state.get("alarm_remaining", config.reset_delay)))
		alarm_started.emit(int(state.get("cause", 0)), int(state.get("actor_id", 0)))
	_clocks_started = true
	if state.has("clocks"):
		_apply_clocks(state["clocks"])
	if alarm:
		_pause_clocks()
	else:
		_resume_clocks()
	full_state_applied.emit()


# --- Причины (только хост) -----------------------------------------------------

func _on_diamond_destroyed() -> void:
	if multiplayer.is_server():
		report_caught(SectionReset.Cause.DIAMOND_DESTROYED, 0)


func _on_reset_timer_timeout() -> void:
	if not multiplayer.is_server():
		return
	# Возврат к чекпоинту делает _apply_section_reset (алмаз, игроки, Content) — здесь только запуск.
	_apply_section_reset.rpc(flow.current)


## Взвести препятствия не мгновенно, а через config.arm_delay (DIA-14): после сброса
## подвижный луч возвращается в начало пути, и без паузы игрок получал бы новый сброс
## ещё на точке появления. Уровням без подвижных объектов пауза не нужна.
func _arm_sections_after_delay() -> void:
	if not _has_moving_obstacles():
		_set_sections_armed(true)
		return
	_set_sections_armed(false)
	_arm_timer.start(config.arm_delay)


func _has_moving_obstacles() -> bool:
	for section: SectionRoot in _sections:
		for node: Node in section.find_children("*", "", true, false):
			if node.is_in_group("path_movers"):
				return true
	return false


func _on_arm_timer_timeout() -> void:
	_set_sections_armed(true)


func _on_peer_connected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	var state := {
		"index": flow.current,
		"alarm": flow.is_alarm(),
		"cause": flow.cause(),
		"actor_id": flow.actor_id(),
		"alarm_remaining": _reset_timer.time_left if flow.is_alarm() else 0.0,
		"clocks": _clocks(),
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


## Чекпоинты в порядке секций: индекс чекпоинта = порядок прохождения.
func _collect_checkpoints() -> void:
	for section: SectionRoot in _sections:
		for node: Node in section.find_children("*", "", true, false):
			if node is Checkpoint:
				var checkpoint := node as Checkpoint
				_checkpoints.append(checkpoint)
				checkpoint.player_entered.connect(_on_checkpoint_entered.bind(checkpoint))


## Своё тело вошло в зону. Отчёт шлёт только машина носильщика (T-15; при паре — любого из
## двоих, T-45).
func _on_checkpoint_entered(player: Player, checkpoint: Checkpoint) -> void:
	if not player.is_multiplayer_authority():
		return
	var index := _checkpoints.find(checkpoint)
	if index < 0:
		return
	if _diamond == null or not _diamond.is_carried_by(player.get_multiplayer_authority()):
		return
	_do_report(player.get_multiplayer_authority(), index)


## Смена состава пары (подхват/выход), когда тело уже в зоне: чекпоинт засчитывается без
## повторного входа в зону (DIA-50, T-45).
func _on_carriers_changed(_peer_id: int) -> void:
	if _diamond == null:
		return
	for player: Player in _local_players():
		var peer := player.get_multiplayer_authority()
		if not _diamond.is_carried_by(peer):
			continue
		for checkpoint: Checkpoint in _checkpoints:
			if checkpoint.is_within(player.global_position):
				_do_report(peer, _checkpoints.find(checkpoint))


## Отправить отчёт хосту (клиент) или проверить сразу (хост).
func _do_report(peer_id: int, index: int) -> void:
	if multiplayer.is_server():
		_host_report_checkpoint(peer_id, index)
	elif multiplayer.multiplayer_peer is not OfflineMultiplayerPeer:
		request_report_checkpoint.rpc_id(1, index)


func _player_by_id(peer_id: int) -> Player:
	for node: Node in get_tree().get_nodes_in_group("players"):
		if node is Player and (node as Player).get_multiplayer_authority() == peer_id:
			return node as Player
	return null


func _set_sections_armed(armed: bool) -> void:
	for section: SectionRoot in _sections:
		if is_instance_valid(section):
			section.set_obstacles_armed(armed)


func _checkpoint_id(index: int) -> String:
	var section := _section_at(index)
	return section.section_id if section != null else ""


func _section_at(index: int) -> SectionRoot:
	if index >= 0 and index < _sections.size():
		return _sections[index]
	return null


## Поставить персонажа этой машины на точку текущего чекпоинта. Вызывает сборка, когда
## персонаж появляется: второй игрок входит уже после рассылки `_apply_level_started`,
## и без этого его ставит запасная группа `spawn_points` уровня — у первого чекпоинта
## (см. «Грабли: поворот точки появления» и план F-004). Чужого персонажа не двигает:
## точку раздаёт машина владельца, у остальных позиция приходит синхронизатором.
func place_local_player(player: Node3D) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if not player.is_multiplayer_authority():
		return false
	if not player.has_method(&"respawn_at"):
		return false
	var checkpoint := checkpoint_at(flow.current)
	if checkpoint == null:
		return false
	player.call(&"respawn_at", checkpoint.spawn_point(player.get_multiplayer_authority()))
	return true


## Заблокировать управление персонажами этой машины (итог сессии, DIA-68): мир и камера
## остаются живыми, ввод движения и действий не проходит.
func set_local_controls_locked(locked: bool) -> void:
	for player: Player in _local_players():
		player.set_controls_locked(locked)


## Персонажи, которыми управляет эта машина.
func _local_players() -> Array[Player]:
	var result: Array[Player] = []
	for node: Node in get_tree().get_nodes_in_group("players"):
		if node is Player and is_instance_valid(node) and not node.is_queued_for_deletion() \
				and node.is_multiplayer_authority():
			result.append(node as Player)
	return result
