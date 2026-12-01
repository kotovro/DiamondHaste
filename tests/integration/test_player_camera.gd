extends GdUnitTestSuite
## Компонент вида от третьего лица (DIA-57): камера — отдельный компонент персонажа,
## Player ничего не знает про мышь и наклон, только делегирует базис вида.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")


func before_test() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func test_player_has_camera_component_with_rules() -> void:
	var player := _spawn_player(1)
	assert_object(player.view).override_failure_message("у Player нет компонента Camera").is_not_null()
	assert_object(player.view.rules).override_failure_message("CameraRules не созданы").is_not_null()


func test_owner_camera_is_current() -> void:
	var player := _spawn_player(1)
	assert_bool(player.view.is_active()).override_failure_message("у владельца вид включён").is_true()
	assert_bool(player.view.camera.current).override_failure_message("камера владельца текущая").is_true()


func test_foreign_player_camera_is_off() -> void:
	# Локальный пир в тесте — 1, значит у персонажа «2» вид выключен.
	var player := _spawn_player(2)
	assert_bool(player.view.is_active()).override_failure_message("у чужого персонажа вид выключен").is_false()
	assert_bool(player.view.camera.current).is_false()


func test_start_pitch_comes_from_config() -> void:
	var player := _spawn_player(1)
	assert_float(player.view.pitch()).is_equal_approx(player.view.rules.start_pitch(), 0.0001)


func test_look_rotates_view_and_clamps_pitch() -> void:
	var player := _spawn_player(1)
	player.view.look(Vector2(100.0, 0.0))
	assert_float(player.view.yaw()).is_equal_approx(-0.3, 0.0001)
	player.view.look(Vector2(0.0, -10000.0))
	assert_float(player.view.pitch()).is_equal_approx(player.view.rules.pitch_max(), 0.0001)


func test_view_basis_follows_yaw() -> void:
	var player := _spawn_player(1)
	var before := player.view_basis()
	player.view.look(Vector2(-300.0, 0.0))
	assert_bool(player.view_basis().is_equal_approx(before)) \
		.override_failure_message("поворот мыши должен менять базис вида").is_false()


func test_camera_follows_player_position() -> void:
	# Регресс: Pivot под родителем не-Node3D становится top-level, и камера «активна»,
	# но стоит в начале координат. Камера обязана ехать за персонажем.
	var player := _spawn_player(1)
	player.global_position = Vector3(5.0, 0.0, -3.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var camera_position := player.view.camera.global_position
	assert_bool(camera_position.distance_to(player.global_position) < 6.0) \
		.override_failure_message("камера должна быть рядом с персонажем, а не в начале координат") \
		.is_true()
	assert_float(camera_position.z).override_failure_message("камера стоит за спиной") \
		.is_greater(player.global_position.z)


func _spawn_player(id: int) -> Player:
	var player := auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = str(id)
	add_child(player)
	return player
