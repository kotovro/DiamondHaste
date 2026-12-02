extends GdUnitTestSuite
## Выбор клипа аниматора (DIA-65; coverage-analysis §4.3): скорость и груз решают, какой клип
## играть. Регресс «с грузом снова бежит» ловится здесь — без сцены уровня и без кадров.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")

## [скорость по земле, вертикальная скорость, несёт, ожидаемый клип]
const CLIP_CASES: Array = [
	[0.0, 0.0, false, "Idle"],
	[0.0, 0.0, true, "Idle"],
	# Порог ходьбы MOVE_SPEED: ниже — стоим, выше — идём. Ровно на пороге значение float
	# сравнивается по `<=`, поэтому граница не проверяется: она шумит округлением.
	[0.1, 0.0, false, "Idle"],
	[0.3, 0.0, false, "Jog_Fwd"],
	[0.5, 0.0, false, "Jog_Fwd"],
	[0.5, 0.0, true, "Walk"],
	[3.0, 0.0, true, "Walk"],
	[0.5, PlayerAnimator.AIR_SPEED + 0.1, false, "Jump"],
	[0.5, PlayerAnimator.AIR_SPEED + 0.1, true, "Jump"],
	[0.5, -PlayerAnimator.AIR_SPEED - 0.1, true, "Jump"],
]


func before_test() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func test_movement_state_table() -> void:
	var player := _spawn_player()
	var animator := player.get_node("Animator") as PlayerAnimator
	for row: Array in CLIP_CASES:
		player.velocity = Vector3(row[0], row[1], 0.0)
		player.carry._carrying = row[2]
		assert_str(animator._movement_state()).override_failure_message(
			"скорость=%s, вертикальная=%s, несёт=%s" % [row[0], row[1], row[2]]) \
			.is_equal(row[3])


func test_airborne_is_jump_even_with_cargo() -> void:
	var player := _spawn_player()
	var animator := player.get_node("Animator") as PlayerAnimator
	player.carry._carrying = true
	player.velocity = Vector3(2.0, PlayerAnimator.AIR_SPEED + 0.1, 0.0)
	assert_str(animator._movement_state()).override_failure_message(
		"в воздухе клип прыжка важнее позы несения").is_equal("Jump")


func test_physics_process_plays_clip_of_state() -> void:
	var player := _spawn_player()
	var animator := player.get_node("Animator") as PlayerAnimator
	var player_anim := player.get_node("AnimationPlayer") as AnimationPlayer

	player.carry._carrying = false
	player.velocity = Vector3(0.5, 0.0, 0.0)
	animator._physics_process(0.016)
	assert_str(player_anim.current_animation).override_failure_message(
		"без груза и с движением — Jog_Fwd").is_equal("Jog_Fwd")

	player.carry._carrying = true
	animator._physics_process(0.016)
	assert_str(player_anim.current_animation).override_failure_message(
		"с грузом и с движением — Walk, а не Jog_Fwd").is_equal("Walk")

	player.velocity = Vector3.ZERO
	animator._physics_process(0.016)
	assert_str(player_anim.current_animation).override_failure_message(
		"с грузом на месте — Idle").is_equal("Idle")


func test_physics_process_keeps_clip_when_state_does_not_change() -> void:
	var player := _spawn_player()
	var animator := player.get_node("Animator") as PlayerAnimator
	var player_anim := player.get_node("AnimationPlayer") as AnimationPlayer
	player.velocity = Vector3(0.5, 0.0, 0.0)
	player.carry._carrying = true
	animator._physics_process(0.016)
	var playing := player_anim.current_animation
	animator._physics_process(0.016)
	assert_str(player_anim.current_animation).override_failure_message(
		"повторный кадр в том же состоянии не перезапускает клип").is_equal(playing)


func _spawn_player() -> Player:
	var player := auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = "AnimatorTest"
	add_child(player)
	return player
