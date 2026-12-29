class_name Authority
extends RefCounted
## Роль этой машины в сети: хост она или клиент.
## Важно: node.multiplayer — API именно того поддерева, где живёт узел
## (в NetPair на каждый корень ставится свой SceneMultiplayer).

## Хост ли та сеть, в которой живёт node.
func is_host(node: Node) -> bool:
	return node.multiplayer.is_server()
