class_name NetPair
extends RefCounted
## Два (и больше) пира в одном процессе для сетевых тестов (latency.md §4).
##
## `SceneTree.set_multiplayer(api, root_path)` отдаёт свой SceneMultiplayer только поддереву
## корня, поэтому под каждым корнем лежит **свой** экземпляр `scripts/net/network.gd` с именем
## `Network`: пути RPC считаются от root_path и у пиров совпадают. Автозагрузка `/root/Network`
## живёт вне корней и в этих тестах не участвует.

const NETWORK_SCRIPT := preload("res://scripts/net/network.gd")


## Хост и первый клиент. Корни добавляются в `suite`, поэтому тест владеет их временем жизни.
static func make(suite: Node) -> NetPair:
	var pair := NetPair.new()
	pair.host_root = add_root(suite, "NetPairHost")
	pair.client_root = add_root(suite, "NetPairClient")
	pair.host_network = attach_network(pair.host_root)
	pair.client_network = attach_network(pair.client_root)
	return pair


## Ещё один участник (например третий, которому должно прийти «заполнено»).
static func add_player(suite: Node, root_name: String) -> Node:
	return attach_network(add_root(suite, root_name))


## Корень со своим SceneMultiplayer. create_server/create_client вызываются позже,
## через Network этого корня.
static func add_root(suite: Node, root_name: String) -> Node:
	var root := Node.new()
	root.name = root_name
	suite.add_child(root)
	var api := SceneMultiplayer.new()
	suite.get_tree().set_multiplayer(api, root.get_path())
	return root


## Экземпляр Network с именем Network — строго после set_multiplayer корня.
static func attach_network(root: Node) -> Node:
	var network := NETWORK_SCRIPT.new()
	network.name = "Network"
	root.add_child(network)
	return network


## Дождаться кадров процесса: сеть и авторизация идут не мгновенно.
static func wait_frames(node: Node, count: int) -> void:
	for i in count:
		await node.get_tree().process_frame


## Ждать условия не дольше timeout_frames кадров. true — дождались.
static func wait_until(node: Node, predicate: Callable, timeout_frames: int = 300) -> bool:
	for i in timeout_frames:
		if bool(predicate.call()):
			return true
		await node.get_tree().process_frame
	return bool(predicate.call())


var host_root: Node
var client_root: Node
var host_network: Node
var client_network: Node


## Закрыть оба соединения и убрать корни из дерева — вызывать в after_test.
func close_all() -> void:
	_release(host_network)
	_release(client_network)
	for root: Node in [client_root, host_root]:
		if is_instance_valid(root):
			root.get_tree().set_multiplayer(null, root.get_path())
			root.queue_free()


func _release(network: Node) -> void:
	if is_instance_valid(network) and network.has_method("close"):
		network.close()
