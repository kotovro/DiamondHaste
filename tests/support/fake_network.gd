class_name FakeNetwork
extends Node
## Подмена Network для тестов узла Session: те же сигналы и методы, без транспорта.
## Так проверяется логика сессии без реальных пиров и без сцены Main.

signal hosted
signal joined
signal connection_failed
signal server_disconnected
signal peer_joined(id: int)
signal peer_left(id: int)
signal session_ended(reason: int)

var hosting := false
var online := false
var session_open := true
var host_error: Error = OK
var join_error: Error = OK
var end_session_called := false
var closed := false
var peers: Array[int] = []


## Успешный старт хоста: сигнал hosted приходит синхронно, как в настоящем Network.
func host(port: int) -> Error:
	if host_error != OK:
		return host_error
	hosting = true
	online = true
	hosted.emit()
	return OK


func join(address: String, port: int) -> Error:
	if join_error != OK:
		return join_error
	online = true
	return OK


func is_online() -> bool:
	return online


func is_server() -> bool:
	return hosting


func end_session() -> void:
	end_session_called = true
	online = false


func close() -> void:
	closed = true
	online = false


## Хост закрыл вход на финале (DIA-68).
func close_join() -> void:
	session_open = false


## Сымитировать успешное подключение клиента (сигнал joined приходит позже, не в join()).
func simulate_joined() -> void:
	joined.emit()


## Сымитировать подключение второго игрока (у хоста).
func simulate_peer_joined(id: int) -> void:
	peers.append(id)
	peer_joined.emit(id)


func simulate_peer_left(id: int) -> void:
	peers.erase(id)
	peer_left.emit(id)


func simulate_session_ended(reason: int) -> void:
	session_ended.emit(reason)
