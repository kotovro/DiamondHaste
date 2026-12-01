extends GdUnitTestSuite
## Компонент движения персонажа (DIA-55): физику обрабатывает только владелец,
## блокировка управления делегируется, модификаторы собраны с компонентов персонажа.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")


func before_test() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func test_player_has_movement_component_and_rules() -> void:
	var player := _spawn_player(1)
	assert_bool(player.motion != null).override_failure_message("у Player нет компонента Movement").is_true()
	assert_bool(player.motion.rules != null).override_failure_message("MovementRules не созданы").is_true()
	assert_float(player.motion.rules.config().walk_speed).is_equal(player.movement.walk_speed)


func test_owner_processes_movement_physics() -> void:
	var player := _spawn_player(1)
	assert_bool(player.motion.is_physics_processing()).override_failure_message("владелец должен обрабатывать физику").is_true()


func test_non_owner_does_not_process_movement() -> void:
	# Локальный пир в тесте — 1, значит у персонажа «2» обработка движения выключена.
	var player := _spawn_player(2)
	assert_bool(player.motion.is_physics_processing()).override_failure_message("не-владелец не должен обрабатывать движение").is_false()


func test_controls_lock_is_delegated_to_component() -> void:
	var player := _spawn_player(1)
	assert_bool(player.is_controls_locked()).is_false()
	player.set_controls_locked(true)
	assert_bool(player.motion.is_controls_locked()).override_failure_message("блокировка живёт в PlayerMovement").is_true()
	player.set_controls_locked(false)
	assert_bool(player.is_controls_locked()).is_false()


func test_gravity_moves_player_down_while_falling() -> void:
	add_child(auto_free(TestWorld.make_floor(20.0)))
	var player := _spawn_player(1)
	player.global_position = Vector3(0.0, 3.0, 0.0)
	await TestWorld.physics_frames(self, 5)
	assert_float(player.global_position.y) \
		.override_failure_message("гравитация должна работать у владельца").is_less(3.0)


func test_modifiers_are_collected_from_components() -> void:
	var player := _spawn_player(1)
	player.motion.refresh_modifiers()
	assert_array(player.motion.modifier_nodes()).contains([player.carry])


## DIA-66: пока регдолл падает отдельно, корень персонажа стоит — иначе без коллизии
## гравитация утащила бы его под пол вместе с камерой.
func test_disabled_body_does_not_fall() -> void:
	add_child(auto_free(TestWorld.make_floor(20.0)))
	var player := _spawn_player(1)
	player.global_position = Vector3(0.0, 3.0, 0.0)
	player.motion.set_body_enabled(false)
	await TestWorld.physics_frames(self, 5)
	assert_float(player.global_position.y).override_failure_message(
		"корень стоит, пока кости падают отдельно").is_equal(3.0)
	assert_float(player.velocity.length()).override_failure_message(
		"скорость корня нулевая").is_equal(0.0)


func test_body_enabled_again_falls() -> void:
	add_child(auto_free(TestWorld.make_floor(20.0)))
	var player := _spawn_player(1)
	player.global_position = Vector3(0.0, 3.0, 0.0)
	player.motion.set_body_enabled(false)
	await TestWorld.physics_frames(self, 3)
	assert_bool(player.motion.is_body_enabled()).is_false()
	player.motion.set_body_enabled(true)
	await TestWorld.physics_frames(self, 5)
	assert_float(player.global_position.y).override_failure_message(
		"после сброса физика снова работает").is_less(3.0)


func _spawn_player(id: int) -> Player:
	var player := auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = str(id)
	add_child(player)
	return player
