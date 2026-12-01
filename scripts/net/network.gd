extends Node
## Создание сетевого подключения, допуск в сессию и её конец (T-27, game-flow.md §5).
##
## Единственное место, где выбирается транспорт. Сейчас ENet; для релиза здесь же
## подключается SteamMultiplayerPeer (GodotSteam), остальной код при этом не меняется:
## геймплей работает только через высокоуровневый API (multiplayer, RPC,
## MultiplayerSynchronizer, MultiplayerSpawner) и сигналы этого модуля.
##
## Авторизация (SceneMultiplayer): хост проверяет версию протокола, места и «игра не
## закончена» правилами JoinRules **до** того, как пир станет подключённым. Поэтому
## отклонённый не получает ни спавнов, ни полного состояния (К5). Отклонённого закрывает
## он сам по ответу хоста: хост не зовёт complete_auth и не рвёт связь сразу, иначе ответ
## может не дойти и третий увидит немой разрыв.

signal hosted
signal joined
signal connection_failed
signal server_disconnected
signal peer_joined(id: int)
signal peer_left(id: int)
## Сессия закончилась: причина — из EndReason; UI показывает её и перезагружает Main.
signal session_ended(reason: int)

const DEFAULT_PORT := 24680
## Игра на двоих: хост + один клиент.
const MAX_CLIENTS := 1
## Игроков в сессии вместе с хостом (MAX_CLIENTS + хост).
const MAX_PLAYERS := 2
## Версия протокола: расхождение версий — отказ в подключении (game-flow.md §5).
const PROTOCOL_VERSION := 1
## Сколько хост ждёт авторизации молчащего клиента, с (значение по умолчанию в 4.5).
const AUTH_TIMEOUT := 3.0
## Пауза между «хост уходит» и закрытием пира: ответ должен успеть уйти.
const SESSION_END_GRACE := 0.25

## Почему закончилась сессия: меню показывает сообщение по причине, затем сбрасывает её.
enum EndReason {
	NONE,
	LEFT,
	HOST_ENDED,
	CONNECTION_LOST,
	CONNECT_FAILED,
	REFUSED_FULL,
	REFUSED_VERSION,
	REFUSED_FINISHED,
}

## Причина конца прошлой сессии; читается один раз через take_end_reason().
var last_end_reason: EndReason = EndReason.NONE

## Открыта ли сессия для подключения: хост закрывает её на финале (REFUSED_FINISHED).
var session_open := true

## Клиент уже отправил запрос на авторизацию (повторно не шлём).
var _auth_sent := false
## Версия протокола, которую заявил клиент (для тестов отказа по версии).
var _join_protocol := PROTOCOL_VERSION
## Признак «хост сам закончил сессию»: иначе обрыв связи — CONNECTION_LOST.
var _host_ended := false
var _end_timer: Timer


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	_scene_api().peer_authenticating.connect(_on_peer_authenticating)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	multiplayer.peer_authentication_failed.connect(_on_peer_authentication_failed)


func host(port: int = DEFAULT_PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	# MAX_CLIENTS + 1: третий должен дойти до ответа «заполнено», а не до немого отказа.
	var err := peer.create_server(port, MAX_CLIENTS + 1)
	if err != OK:
		push_warning("[Network] Не удалось создать сервер на порту %d: %s" % [port, error_string(err)])
		return err
	multiplayer.multiplayer_peer = peer
	session_open = true
	_host_ended = false
	_scene_api().auth_callback = _on_auth_callback
	_scene_api().auth_timeout = AUTH_TIMEOUT
	print("[Network] Хост запущен, порт %d" % port)
	hosted.emit()
	return OK


func join(address: String, port: int = DEFAULT_PORT,
		protocol: int = PROTOCOL_VERSION) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		push_warning("[Network] Не удалось подключиться к %s:%d: %s" % [address, port, error_string(err)])
		return err
	multiplayer.multiplayer_peer = peer
	_host_ended = false
	_auth_sent = false
	_join_protocol = protocol
	_scene_api().auth_callback = _on_auth_callback
	_scene_api().auth_timeout = AUTH_TIMEOUT
	print("[Network] Подключение к %s:%d..." % [address, port])
	return OK


## Хост на финале закрывает вход (DIA-68): новые пиры получают REFUSED_FINISHED,
## уже подключённые остаются до конца сессии.
func close_join() -> void:
	session_open = false


func close() -> void:
	if _end_timer != null and is_instance_valid(_end_timer):
		_end_timer.queue_free()
		_end_timer = null
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


## Хост уходит сам: рассылаем _apply_host_ended и через паузу закрываем соединение.
## Клиент по этому событию узнаёт HOST_ENDED, а не CONNECTION_LOST.
func end_session() -> void:
	_host_ended = true
	session_open = false
	if multiplayer.is_server() and multiplayer.get_peers().size() > 0:
		_apply_host_ended.rpc()
	_end_timer = Timer.new()
	_end_timer.one_shot = true
	_end_timer.wait_time = SESSION_END_GRACE
	_end_timer.timeout.connect(_finish_end_session)
	add_child(_end_timer)
	_end_timer.start()


func is_online() -> bool:
	return not multiplayer.multiplayer_peer is OfflineMultiplayerPeer \
		and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Где мы в сессии: хост или клиент. В тестах подменяется фейком с тем же методом.
func is_server() -> bool:
	return multiplayer.is_server()


## Причина конца сессии — читается и сбрасывается: меню показывает её один раз (game-flow.md §5).
func take_end_reason() -> EndReason:
	var reason := last_end_reason
	last_end_reason = EndReason.NONE
	return reason


## MultiplayerAPI этого узла как SceneMultiplayer: авторизация — его API, а Node.multiplayer
## типизирован базовым MultiplayerAPI, где этих методов и свойств нет.
func _scene_api() -> SceneMultiplayer:
	return multiplayer as SceneMultiplayer


## Авторизация: на хосте — проверка запроса, на клиенте — ответ хоста (game-flow.md §5).
func _on_auth_callback(id: int, data: PackedByteArray) -> void:
	var message: Dictionary = _parse_message(data)
	if multiplayer.is_server():
		_server_accept_or_refuse(id, message)
	else:
		_client_finish_or_abort(id, message)


func _server_accept_or_refuse(id: int, message: Dictionary) -> void:
	var protocol: int = int(message.get("protocol", 0))
	var refusal: JoinRules.Refusal = JoinRules.check(
			protocol, multiplayer.get_peers().size() + 1, session_open)
	var answer := {"ok": refusal == JoinRules.Refusal.NONE, "refusal": refusal}
	# Ответ уходит всегда, даже «да»: клиент по нему решает, продолжать или закрыться.
	var err: Error = _scene_api().send_auth(id, JSON.stringify(answer).to_utf8_buffer())
	if err != OK:
		push_warning("[Network] Не удалось отправить ответ авторизации пиру %d: %s"
				% [id, error_string(err)])
		return
	if refusal == JoinRules.Refusal.NONE:
		print("[Network] Пир %d допущен" % id)
		_scene_api().complete_auth(id)
	else:
		print("[Network] Пир %d отклонён: %s" % [id, JoinRules.Refusal.keys()[refusal]])


func _client_finish_or_abort(id: int, message: Dictionary) -> void:
	if bool(message.get("ok", false)):
		var err: Error = _scene_api().complete_auth(id)
		if err != OK:
			push_warning("[Network] Не удалось завершить авторизацию: %s" % error_string(err))
		return
	var refusal: int = int(message.get("refusal", JoinRules.Refusal.FULL))
	last_end_reason = _end_reason_for_refusal(refusal)
	print("[Network] Хост отказал в подключении: %d" % last_end_reason)
	close()
	connection_failed.emit()
	session_ended.emit(last_end_reason)


func _end_reason_for_refusal(refusal: int) -> EndReason:
	match refusal:
		JoinRules.Refusal.FULL:
			return EndReason.REFUSED_FULL
		JoinRules.Refusal.VERSION:
			return EndReason.REFUSED_VERSION
		JoinRules.Refusal.FINISHED:
			return EndReason.REFUSED_FINISHED
		_:
			return EndReason.CONNECT_FAILED


func _auth_payload(protocol: int) -> PackedByteArray:
	return JSON.stringify({"protocol": protocol}).to_utf8_buffer()


func _parse_message(data: PackedByteArray) -> Dictionary:
	var parsed: Variant = JSON.parse_string(data.get_string_from_utf8())
	return parsed if parsed is Dictionary else {}


func _finish_end_session() -> void:
	close()
	session_ended.emit(EndReason.LEFT)


@rpc("authority", "call_remote", "reliable")
func _apply_host_ended() -> void:
	if multiplayer.is_server():
		return
	_host_ended = true
	last_end_reason = EndReason.HOST_ENDED
	close()
	session_ended.emit(EndReason.HOST_ENDED)


func _on_peer_connected(id: int) -> void:
	print("[Network] Пир подключился: %d" % id)
	peer_joined.emit(id)


## Пир в состоянии авторизации. Клиент здесь и отправляет запрос хосту: транспорт уже
## CONNECTED, а send_auth требует именно этого и адресуется пиру из pending_peers (сервер — id 1).
func _on_peer_authenticating(id: int) -> void:
	if multiplayer.is_server() or _auth_sent:
		return
	_auth_sent = true
	var err: Error = _scene_api().send_auth(id, _auth_payload(_join_protocol))
	if err != OK:
		push_warning("[Network] Не удалось отправить запрос авторизации: %s" % error_string(err))


func _on_peer_disconnected(id: int) -> void:
	print("[Network] Пир отключился: %d" % id)
	if multiplayer.is_server() and not _host_ended:
		last_end_reason = EndReason.LEFT
	peer_left.emit(id)


func _on_connected_to_server() -> void:
	print("[Network] Подключено, мой id: %d" % multiplayer.get_unique_id())
	joined.emit()


func _on_connection_failed() -> void:
	print("[Network] Подключение не удалось")
	if last_end_reason == EndReason.NONE:
		last_end_reason = EndReason.CONNECT_FAILED
	close()
	connection_failed.emit()
	session_ended.emit(last_end_reason)


func _on_server_disconnected() -> void:
	print("[Network] Сервер закрыл соединение")
	if _host_ended:
		return
	last_end_reason = EndReason.CONNECTION_LOST
	close()
	server_disconnected.emit()
	session_ended.emit(last_end_reason)


func _on_peer_authentication_failed(id: int) -> void:
	print("[Network] Пир %d не прошёл авторизацию" % id)
