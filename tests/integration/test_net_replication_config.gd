extends GdUnitTestSuite
## Сетевой контракт сцен без соединения (DIA-50, часть 5): реплицируемые поля крена и
## скорости, узел CoopCarry на алмазе.
## DIA-60 (decision-03 = B, T-56): признак прицела — событие, а не поле синхронизатора;
## здесь сторожится и обратное — что `aiming` в репликатор не попал.
## DIA-98 (T-59, T-61): событие стало общим каналом презентации действий
## `Player._apply_action_presentation(action_id, active)` и заменило `_apply_aim`; поэтому
## режим RPC проверяется у нового метода, `_apply_aim` у Player больше нет, а в
## SceneReplicationConfig не должно быть ни `aiming`, ни `presentation` (T-07: дискретное —
## событием, синхронизатор — только положение). Остальные проверки репликатора не меняются.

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


## DIA-60, T-56 и DIA-98, T-59/T-61: признак презентации — дискретное событие
## (RPC Player._apply_action_presentation), а не непрерывное поле. Если `aiming` или
## `presentation` попадут в синхронизатор, поза «поедет» непрерывным полем — это другая
## архитектура, и тест обязан это поймать (T-07).
func test_player_replication_has_no_action_presentation_field() -> void:
	var player := auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = "1"
	add_child(player)
	var sync := _synchronizer(player)
	assert_object(sync).is_not_null()
	assert_bool(_has_property(sync, "aiming")) \
		.override_failure_message("в SceneReplicationConfig персонажа появилось поле aiming: признак прицела — событие, а не синхронизатор (T-56/T-61). Свойства: %s" \
			% str(_property_list(sync))) \
		.is_false()
	assert_bool(_has_property(sync, "presentation")) \
		.override_failure_message("в SceneReplicationConfig персонажа появилось поле presentation: презентация действий — событие, а не синхронизатор (T-59, T-07). Свойства: %s" \
			% str(_property_list(sync))) \
		.is_false()
	# Состав репликатора в остальном не изменился: позиция, поворот корпуса и скорость.
	assert_bool(_has_property(sync, "position")) \
		.override_failure_message("`:position` из SceneReplicationConfig пропала. Свойства: %s" \
			% str(_property_list(sync))).is_true()
	assert_bool(_has_property(sync, "Body:rotation")) \
		.override_failure_message("`Body:rotation` пропал: напарник видит поворот корпуса в прицеле только через него. Свойства: %s" \
			% str(_property_list(sync))).is_true()
	assert_bool(_has_property(sync, "velocity")).is_true()


## DIA-98, T-59/T-61: общий канал презентации объявлен `authority` + `call_local` +
## `reliable`. Конфигурация @rpc в Godot 4.7 читается у Script: Node.get_node_rpc_config()
## здесь пуст, а Script.get_rpc_config() отдаёт таблицу
## `метод -> {rpc_mode, call_local, transfer_mode}` (образец — тест DIA-60).
## Проверка переехала сюда из test_player_aim.gd вместе со сменой контракта: режимы RPC
## сторожятся в одном месте.
func test_action_presentation_rpc_mode_is_authority_reliable() -> void:
	var player := auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = "1"
	add_child(player)
	var rpc_name := &"_apply_action_presentation"
	assert_bool(player.has_method(rpc_name)) \
		.override_failure_message("у Player нет _apply_action_presentation(action_id, active): общий канал презентации действий (plan.md, «RPC», T-59)")\
		.is_true()
	assert_bool(player.has_method(&"_apply_aim")) \
		.override_failure_message("у Player остался _apply_aim(aiming): T-56 заменён общим каналом T-61 (decision-01 = A), второго RPC нет") \
		.is_false()
	if not player.has_method(rpc_name):
		# Причина уже названа выше; режим RPC у несуществующего метода не проверить.
		return
	var script := player.get_script() as Script
	assert_object(script).is_not_null()
	if script == null:
		return
	assert_bool(script.has_method(&"get_rpc_config")) \
		.override_failure_message("у Script нет get_rpc_config(): сверься со справочником классов Godot 4.7") \
		.is_true()
	if not script.has_method(&"get_rpc_config"):
		return
	var config: Variant = script.call(&"get_rpc_config")
	assert_bool(config is Dictionary) \
		.override_failure_message("Script.get_rpc_config() -> Dictionary (Godot 4.7)") \
		.is_true()
	if not (config is Dictionary):
		return
	var entry: Variant = (config as Dictionary).get(rpc_name, null)
	assert_bool(entry is Dictionary) \
		.override_failure_message("у Player._apply_action_presentation нет @rpc-конфигурации: метод не объявлен через @rpc (plan.md, «RPC»)") \
		.is_true()
	if not (entry is Dictionary):
		return
	var rpc_config: Dictionary = entry
	assert_int(int(rpc_config.get("rpc_mode", -1))) \
		.override_failure_message("режим RPC — authority: отправитель обязан быть владельцем узла Player, подделать чужую позу нельзя (T-04)") \
		.is_equal(MultiplayerAPI.RPC_MODE_AUTHORITY)
	assert_bool(bool(rpc_config.get("call_local", false))) \
		.override_failure_message("call_local: событие выполняется и у себя (тело игнорирует вызов у владельца — ранний выход)") \
		.is_true()
	assert_int(int(rpc_config.get("transfer_mode", -1))) \
		.override_failure_message("доставка reliable: событие презентации не теряется и не переупорядочивается") \
		.is_equal(MultiplayerPeer.TRANSFER_MODE_RELIABLE)
	assert_bool((config as Dictionary).has(&"_apply_aim")) \
		.override_failure_message("в rpc-конфигурации Player остался _apply_aim: канал презентации один (T-61)") \
		.is_false()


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
