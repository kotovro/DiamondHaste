extends GdUnitTestSuite
## Слой позы несения на персонаже (DIA-65): кости находятся, поза меняет их повороты.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")


func before_test() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func test_animator_has_carry_config_and_bones() -> void:
	var player := _spawn_player(1)
	var animator := player.get_node("Animator") as PlayerAnimator
	assert_object(animator.carry_config).override_failure_message(
		"конфиг позы подключён").is_not_null()
	assert_int(animator.bone_index("DEF-upper_arm.L")).is_greater_equal(0)
	assert_int(animator.bone_index("DEF-upper_arm.R")).is_greater_equal(0)
	assert_int(animator.bone_index("DEF-forearm.L")).is_greater_equal(0)
	assert_int(animator.bone_index("DEF-forearm.R")).is_greater_equal(0)
	assert_int(animator.bone_index("DEF-spine.003")).is_greater_equal(0)


func test_animator_loads_cc0_walk_clip_for_carrying() -> void:
	var player := _spawn_player(1)
	var anim := player.get_node("AnimationPlayer") as AnimationPlayer
	assert_bool(anim.has_animation("Walk")).override_failure_message(
		"с грузом идём Walk, а не бежим").is_true()


func test_solo_pose_rotates_arms_and_spine() -> void:
	var player := _spawn_player(1)
	var animator := player.get_node("Animator") as PlayerAnimator
	var skeleton := _find_skeleton(player)
	var arm := animator.bone_index("DEF-upper_arm.L")
	var before := skeleton.get_bone_pose_rotation(arm)
	animator._carry_weight = 1.0
	animator._pair_weight = 0.0
	animator._apply_carry_pose()
	var after := skeleton.get_bone_pose_rotation(arm)
	assert_bool(before.is_equal_approx(after)).override_failure_message(
		"поза поворачивает плечо").is_false()


func test_pair_pose_uses_lean_and_arms() -> void:
	var player := _spawn_player(1)
	var animator := player.get_node("Animator") as PlayerAnimator
	var skeleton := _find_skeleton(player)
	var spine := animator.bone_index("DEF-spine.003")
	var before := skeleton.get_bone_pose_rotation(spine)
	animator._carry_weight = 1.0
	animator._pair_weight = 1.0
	animator._apply_carry_pose()
	var after := skeleton.get_bone_pose_rotation(spine)
	assert_bool(before.is_equal_approx(after)).override_failure_message(
		"парная поза наклоняет корпус").is_false()


func _spawn_player(id: int) -> Player:
	var player := auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = str(id)
	add_child(player)
	return player


func _find_skeleton(node: Node) -> Skeleton3D:
	for c in node.find_children("*", "Skeleton3D", true, false):
		return c as Skeleton3D
	return null
