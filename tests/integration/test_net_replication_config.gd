extends GdUnitTestSuite
## Сетевой контракт сцен без соединения (DIA-50, часть 5): реплицируемые поля крена и
## скорости, узел CoopCarry на алмазе.

const DIAMOND_SCENE := preload("res://scenes/props/diamond.tscn")
const PLAYER_SCENE := preload("res://scenes/player/player.tscn")


func test_diamond_has_coop_carry_node() -> void:
	var diamond := auto_free(DIAMOND_SCENE.instantiate()) as Diamond
	add_child(diamond)
	assert_object(diamond.get_node_or_null("CoopCarry")) \
		.override_failure_message("у алмаза нет узла CoopCarry").is_not_null()


func test_diamond_replicates_net_balance() -> void:
	var diamond := auto_free(DIAMOND_SCENE.instantiate()) as Diamond
	add_child(diamond)
	var sync := _synchronizer(diamond)
	assert_object(sync).is_not_null()
	assert_bool(_has_property(sync, "net_balance")) \
		.override_failure_message("в синхронизаторе алмаза нет net_balance; свойства: %s" % str(_property_list(sync))).is_true()
	assert_bool(_has_property(sync, "net_transform")).is_true()


func test_player_replicates_velocity() -> void:
	var player := auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = "1"
	add_child(player)
	var sync := _synchronizer(player)
	assert_object(sync).is_not_null()
	assert_bool(_has_property(sync, "velocity")) \
		.override_failure_message("в синхронизаторе персонажа нет velocity").is_true()


func _synchronizer(node: Node) -> MultiplayerSynchronizer:
	for child in node.get_children():
		if child is MultiplayerSynchronizer:
			return child
	return null


func _has_property(sync: MultiplayerSynchronizer, path: String) -> bool:
	var config := sync.replication_config as SceneReplicationConfig
	if config == null:
		return false
	for property: String in config.get_properties():
		var name := property.trim_prefix(".").trim_prefix(":")
		if name == path:
			return true
	return false


func _property_list(sync: MultiplayerSynchronizer) -> Array:
	var config := sync.replication_config as SceneReplicationConfig
	if config == null:
		return []
	var result: Array = []
	for property: String in config.get_properties():
		result.append(property)
	return result
