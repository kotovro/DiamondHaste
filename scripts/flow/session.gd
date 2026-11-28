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
	# Спросить хоста о входе. Полноценный экран выбора чекпоинта — DIA-15 (game-flow.md §2).
	# Без живого клиента (офлайн-тесты) unique_id равен 1 — RPC не шлём.
	if network != null and network.is_online() and multiplayer.get_unique_id() != 1:
		request_join.rpc_id(1, "", false)


func _on_connection_failed() -> void:
	flow.handle(SessionFlow.Event.CONNECT_FAILED, "connection_failed")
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


## Второй игрок просит вход: пока сразу пускаем в игру со стартом с текущего чекпоинта
## (выбор чекпоинта — DIA-15). Хост помечает напарника и спавнит его персонажа (T-27).
@rpc("any_peer", "call_remote", "reliable")
func request_join(farthest_id: String, finished: bool) -> void:
	if not is_host() or partner != PartnerState.CHOOSING:
		return
	var peer := multiplayer.get_remote_sender_id()
	_apply_session_started.rpc("")
	# Спавн второго игрока — после выбора (T-27); выбор придёт в DIA-15, пока старт сразу.
	player_spawn_requested.emit(peer)


@rpc("authority", "call_local", "reliable")
func _apply_session_started(start_id: String) -> void:
	if is_host():
		partner = PartnerState.PRESENT
		partner_changed.emit(partner)
		_apply_screens()
	else:
		if flow.handle(SessionFlow.Event.SESSION_STARTED, start_id):
			_after_transition()
	session_started.emit(start_id)


func _on_menu_pressed() -> void:
	if flow.handle(SessionFlow.Event.MENU_PRESSED):
		_after_transition()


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
