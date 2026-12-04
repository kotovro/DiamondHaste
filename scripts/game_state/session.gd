class_name Session
extends Node
## Сессия: меню → подключение → игра → итог (T-22, T-26; game-flow.md §1–2).
##
## Единственный владелец логики подключения: Main только связывает узлы (bind_*),
## спрашивает состояние и перезагружает сцену, когда сессия закончилась.
## Состояния и переходы — в SessionFlow, здесь только адаптер: сигналы меню и Network
## превращаются в события, а состояние — в видимость экранов и включение уровня.

signal state_changed(state: int, previous: int)
signal partner_changed(state: int)
signal session_started(start_id: String)
## Хосту нужно создать персонажа пира; Main делает это через MultiplayerSpawner.
signal player_spawn_requested(id: int)
signal player_remove_requested(id: int)
## Текст для меню — ключ локализации и аргументы, перевод на границе вида.
signal notice_requested(key: StringName, args: Array)
## Сессия закончилась: Main перезагружает Main (ARCHITECTURE.md, «Связи»).
signal return_to_menu_requested
## Хост показал экран выбора стартового чекпоинта (DIA-15, saves.md §5): оверлей у обоих.
signal start_options_changed(options: PackedStringArray, selected: String,
		host_farthest: String, partner_farthest: String, current: String)
## Экран выбора закрыт: сессия стартовала.
signal start_choice_closed

## Подсостояние напарника у хоста (game-flow.md §2).
enum PartnerState { NONE, CHOOSING, PRESENT }

@export var config: SessionConfig

var flow := SessionFlow.new()
var partner: PartnerState = PartnerState.NONE

## Зависимости приходят из Main — глобальное имя Network знает только он.
var network: Node
var level: Node
var menu: Control
var overlay: Control
## Прогресс (DIA-7) и маршрут чекпоинтов — для экрана выбора старта (DIA-15).
var progress: Node
var route: CheckpointRoute

## Второй игрок ждёт выбора: его дальний чекпоинт, финал и peer id.
var _partner_farthest := ""
var _partner_finished := false
var _joining_peer := 0
var _options := PackedStringArray()
var _selected := ""


func bind_progress(store: Node) -> void:
	progress = store


func bind_route(checkpoint_route: CheckpointRoute) -> void:
	route = checkpoint_route


## Точка сборки передаёт сюда автозагрузку Network (или свой экземпляр в тестах).
func bind_network(node: Node) -> void:
	if network != null:
		_disconnect_network()
	network = node
	network.hosted.connect(_on_hosted)
	network.joined.connect(_on_joined)
	network.connection_failed.connect(_on_connection_failed)
	network.session_ended.connect(_on_session_ended)
	network.peer_joined.connect(_on_peer_joined)
	network.peer_left.connect(_on_peer_left)


func bind_level(node: Node) -> void:
	level = node
	if level != null and level.has_signal(&"finale_reached"):
		level.connect(&"finale_reached", _on_level_finale)
	_apply_level_state()


func bind_ui(menu_node: Control, overlay_node: Control) -> void:
	menu = menu_node
	overlay = overlay_node
	if menu != null:
		menu.host_requested.connect(host)
		menu.join_requested.connect(join)
		menu.help_requested.connect(open_help)
	if overlay != null:
		overlay.help_closed.connect(close_help)
		overlay.quit_confirmed.connect(quit_confirmed)
		overlay.quit_cancelled.connect(quit_cancelled)
		overlay.menu_pressed.connect(_on_menu_pressed)
	_apply_screens()


## Создать игру. Ошибка транспорта возвращается в меню сообщением.
## Экрана выбора слота пока нет: «продолжить» — старт с текущего чекпоинта (DIA-15).
func host(port: int) -> void:
	flow.handle(SessionFlow.Event.HOST_PRESSED)
	flow.handle(SessionFlow.Event.SLOT_CHOSEN, "")
	var err: Error = network.host(port) if network != null else ERR_UNCONFIGURED
	if err != OK:
		_notice(&"ui.menu.error.host", [error_string(err)])
		flow.handle(SessionFlow.Event.HOST_FAILED, error_string(err))
		flow.handle(SessionFlow.Event.BACK)
		_after_transition()
		return
	_apply_screens()


## Подключиться к хосту по адресу.
func join(address: String, port: int) -> void:
	flow.handle(SessionFlow.Event.JOIN_PRESSED)
	var err: Error = network.join(address, port) if network != null else ERR_UNCONFIGURED
	if err != OK:
		_notice(&"ui.menu.error.join", [error_string(err)])
		flow.handle(SessionFlow.Event.BACK)
		_after_transition()
		return
	_apply_screens()


## Выход в меню из игры: у хоста с напарником — сначала подтверждение (Д3).
func request_quit_to_menu() -> void:
	if flow.needs_quit_confirm(is_host(), partner == PartnerState.PRESENT):
		if overlay != null:
			overlay.show_quit_confirm()
		return
	quit_confirmed()


## Подтверждённый выход: хост рассылает конец сессии, затем Main перезагружается.
func quit_confirmed() -> void:
	var online: bool = network != null and bool(network.is_online())
	if online and is_host():
		network.end_session()
	elif online:
		network.close()
	_handle_end(SessionFlow.Event.QUIT_TO_MENU)


func quit_cancelled() -> void:
	if overlay != null:
		overlay.hide_quit_confirm()


func open_help() -> void:
	if flow.handle(SessionFlow.Event.HELP_PRESSED):
		_after_transition()


func close_help() -> void:
	if flow.handle(SessionFlow.Event.BACK):
		_after_transition()


func is_host() -> bool:
	return network != null and bool(network.is_server())


func state() -> int:
	return flow.state


func needs_quit_confirm() -> bool:
	return flow.needs_quit_confirm(is_host(), partner == PartnerState.PRESENT)


## Командная строка (--host/--join/--port) — забота сессии, а не Main: один раз за запуск.
static var _command_line_handled := false


func apply_command_line() -> void:
	if _command_line_handled:
		return
	_command_line_handled = true
	var args := OS.get_cmdline_user_args()
	var port: int = Network.DEFAULT_PORT
	var port_index := args.find("--port")
	if port_index != -1 and port_index + 1 < args.size():
		port = args[port_index + 1].to_int()
	if args.has("--host"):
		host(port)
	elif args.has("--join"):
		var address := "127.0.0.1"
		var join_index := args.find("--join")
		if join_index + 1 < args.size() and not args[join_index + 1].begins_with("--"):
			address = args[join_index + 1]
		join(address, port)


func _on_hosted() -> void:
	if not flow.handle(SessionFlow.Event.HOSTED):
		return
	_after_transition()
	player_spawn_requested.emit(1)


func _on_joined() -> void:
	if not flow.handle(SessionFlow.Event.JOINED):
		return
	_after_transition()
	# Просим вход, передав свой прогресс (DIA-15, 7.2 B). Без живого клиента
	# (офлайн-тесты) unique_id равен 1 — RPC не шлём.
	if network != null and network.is_online() and multiplayer.get_unique_id() != 1:
		request_join.rpc_id(1, _my_farthest(), _my_finished())


func _on_connection_failed() -> void:
	flow.handle(SessionFlow.Event.CONNECT_FAILED, "connection_failed")
	# Меню снова видно: в нём и показываем причину (DIA-68).
	_notice(&"ui.menu.error.connection_failed")
	if menu != null and menu.has_method("set_busy"):
		menu.set_busy(false)
	_apply_screens()


func _on_session_ended(reason: int) -> void:
	_notice_end_reason(reason)
	match reason:
		Network.EndReason.HOST_ENDED, Network.EndReason.CONNECTION_LOST:
			_handle_end(SessionFlow.Event.CONNECTION_LOST)
		_:
			flow.handle(SessionFlow.Event.CONNECT_FAILED, "ended")
	_apply_screens()


func _on_peer_joined(id: int) -> void:
	if not is_host():
		return
	partner = PartnerState.CHOOSING
	partner_changed.emit(partner)
	_apply_screens()


func _on_peer_left(id: int) -> void:
	partner = PartnerState.NONE
	partner_changed.emit(partner)
	player_remove_requested.emit(id)
	_apply_screens()


## Финал уровня (T-24, DIA-11): экран итога, мир остаётся живым — камера свободна,
## движение и действия заблокированы (DIA-68). Сигнал приходит на обеих машинах:
## `LevelRoot._apply_checkpoint_reached` — call_local.
func _on_level_finale() -> void:
	if not flow.handle(SessionFlow.Event.FINALE):
		return
	if level != null and level.has_method("set_local_controls_locked"):
		level.set_local_controls_locked(true)
	# Игра закончена: новых игроков не пускаем (REFUSED_FINISHED), иначе поверх итога
	# открылся бы экран выбора чекпоинта (DIA-68).
	if is_host() and network != null and network.has_method("close_join"):
		network.close_join()
	_after_transition()


## Второй игрок просит вход и присылает свой прогресс. Хост показывает экран выбора старта
## (DIA-15, 7.2 B): диапазон — от хранилища до дальнего из двух.
@rpc("any_peer", "call_remote", "reliable")
func request_join(farthest_id: String, finished: bool) -> void:
	if not is_host() or partner != PartnerState.CHOOSING:
		return
	_joining_peer = multiplayer.get_remote_sender_id()
	_partner_farthest = farthest_id
	_partner_finished = finished
	_apply_start_options.rpc(_start_options(), _current_id())


## Хост двигает выбор (DIA-15, 7.1 A): допустим только доступный старт.
func choose_start(id: String) -> void:
	if not is_host():
		return
	if not ProgressRules.is_valid_start(id, _my_farthest(), _partner_farthest, route):
		return
	_apply_start_options.rpc(_options, id)


## Хост подтверждает выбор: старт сессии с выбранного чекпоинта (7.3 A — запись сразу).
func confirm_start() -> void:
	if not is_host() or _selected.is_empty():
		return
	_apply_session_started.rpc(_selected)
	if _joining_peer != 0:
		player_spawn_requested.emit(_joining_peer)
		_joining_peer = 0


@rpc("authority", "call_local", "reliable")
func _apply_start_options(options: PackedStringArray, selected: String) -> void:
	_options = options
	_selected = selected
	start_options_changed.emit(options, selected, _my_farthest(), _partner_farthest, _current_id())


func _start_options() -> PackedStringArray:
	if route == null:
		return PackedStringArray()
	return ProgressRules.start_options(_my_farthest(), _partner_farthest, route)


func _my_farthest() -> String:
	if progress != null and progress.record != null:
		return progress.record.farthest_checkpoint
	return ""


func _my_finished() -> bool:
	if progress != null and progress.record != null:
		return progress.record.finished
	return false


## ID текущего чекпоинта уровня (для отметки «текущий»).
func _current_id() -> String:
	if level == null or not level.has_method("sections"):
		return ""
	var sections: Array = level.sections()
	var index: int = level.current_index()
	if index >= 0 and index < sections.size():
		return sections[index].section_id
	return ""


## Хост: начать уровень с выбранного чекпоинта, если он не текущий (К51/К52).
func _start_level_from(id: String) -> void:
	var ids := _section_ids()
	var index := ids.find(id)
	if index >= 0 and index != level.current_index():
		level.start_level(index)


func _section_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	if level == null or not level.has_method("sections"):
		return ids
	for section: SectionRoot in level.sections():
		ids.append(section.section_id)
	return ids


@rpc("authority", "call_local", "reliable")
func _apply_session_started(start_id: String) -> void:
	if is_host():
		partner = PartnerState.PRESENT
		partner_changed.emit(partner)
		_apply_screens()
	else:
		if flow.handle(SessionFlow.Event.SESSION_STARTED, start_id):
			_after_transition()
	start_choice_closed.emit()
	if is_host() and not start_id.is_empty():
		_start_level_from(start_id)
	session_started.emit(start_id)


func _on_menu_pressed() -> void:
	if not flow.handle(SessionFlow.Event.MENU_PRESSED):
		return
	# Итог — конец сессии: закрываем сеть и перезагружаем сцену, как при выходе в меню.
	var online: bool = network != null and bool(network.is_online())
	if online and is_host():
		network.end_session()
	elif online:
		network.close()
	_after_transition()
	return_to_menu_requested.emit()


func _handle_end(event: SessionFlow.Event) -> void:
	if not flow.handle(event):
		return
	_after_transition()
	return_to_menu_requested.emit()


func _after_transition() -> void:
	state_changed.emit(flow.state, flow.previous_state)
	_apply_screens()
	_apply_level_state()


## Экраны по состоянию: меню — только в MAIN_MENU и HELP, оверлеи — по своим состояниям.
func _apply_screens() -> void:
	if menu != null:
		menu.visible = flow.state == SessionFlow.State.MAIN_MENU or flow.state == SessionFlow.State.HELP
		if flow.state == SessionFlow.State.MAIN_MENU and menu.has_method("set_busy"):
			menu.set_busy(false)
	if overlay != null:
		overlay.apply_state(flow.state, partner, is_host())


## Уровень выключен вне игры: пока игрок в меню, мир не идёт (game-flow.md §1).
func _apply_level_state() -> void:
	if level == null:
		return
	level.process_mode = Node.PROCESS_MODE_INHERIT if flow.is_level_enabled() \
		else Node.PROCESS_MODE_DISABLED


func _notice(key: StringName, args: Array = []) -> void:
	notice_requested.emit(key, args)


func _notice_end_reason(reason: int) -> void:
	match reason:
		Network.EndReason.REFUSED_FULL:
			_notice(&"ui.join.refused_full")
		Network.EndReason.REFUSED_VERSION:
			_notice(&"ui.join.refused_version")
		Network.EndReason.REFUSED_FINISHED:
			_notice(&"ui.join.refused_finished")
		Network.EndReason.CONNECTION_LOST:
			_notice(&"ui.menu.error.connection_lost")
		Network.EndReason.HOST_ENDED:
			_notice(&"ui.menu.error.host_left")
		_:
			pass


func _disconnect_network() -> void:
	if network.hosted.is_connected(_on_hosted):
		network.hosted.disconnect(_on_hosted)
	if network.joined.is_connected(_on_joined):
		network.joined.disconnect(_on_joined)
	if network.connection_failed.is_connected(_on_connection_failed):
		network.connection_failed.disconnect(_on_connection_failed)
	if network.session_ended.is_connected(_on_session_ended):
		network.session_ended.disconnect(_on_session_ended)
	if network.peer_joined.is_connected(_on_peer_joined):
		network.peer_joined.disconnect(_on_peer_joined)
	if network.peer_left.is_connected(_on_peer_left):
		network.peer_left.disconnect(_on_peer_left)
