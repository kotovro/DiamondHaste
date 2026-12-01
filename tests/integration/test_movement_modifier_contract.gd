extends GdUnitTestSuite
## Контракт поставщика модификаторов движения (DIA-55; T-31).
## Список реализаций: PlayerCarry у сцены персонажа. Новая реализация — добавить сюда.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")


func test_player_carry_is_registered_as_movement_modifier() -> void:
	var player := _spawn_player(1)
	assert_bool(player.carry.is_in_group("movement_modifiers")).is_true()


func test_player_carry_has_modifier_contract_methods() -> void:
	var provider := _spawn_player(1).carry
	for method: String in ["speed_multiplier", "can_jump", "can_interact_with_objects"]:
		assert_bool(provider.has_method(method)) \
			.override_failure_message("PlayerCarry: нет метода %s" % method).is_true()


func test_player_carry_is_neutral_without_diamond() -> void:
	var provider := _spawn_player(1).carry
	assert_float(provider.speed_multiplier()).is_equal(1.0)
	assert_bool(provider.can_jump()).is_true()
	assert_bool(provider.can_interact_with_objects()).is_true()


func _spawn_player(id: int) -> Player:
	var player := auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = str(id)
	add_child(player)
	return player
