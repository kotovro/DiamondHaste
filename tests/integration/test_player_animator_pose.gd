extends GdUnitTestSuite
## Аниматор-заглушка действий (DIA-58, plan.md, «Интеграционные тесты»).
##
## Внимание: PlayerAnimator уже существует и с DIA-65 сам накладывает позу несения на
## скелет. Поэтому тест проверяет ДОБАВКУ от действия: во время «положить» поза отличается
## от позы несения без действия, по finished/cancelled возвращается, неизвестное действие
## позу не меняет, Body.rotation не трогается (поворот тела реплицируется).
##
## Анимация замораживается (speed_scale = 0), чтобы сравнение поз не ловило движение клипа:
## позу тогда пишут только слои PlayerAnimator. Узел Actions и конфиг ещё не реализованы —
## тест падает по понятной причине и не ломает разбор проекта.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const DIAMOND_SCENE := preload("res://scenes/props/diamond.tscn")
const ACTION_CONFIG_PATH := "res://data/action_config.tres"

## Порог «поза изменилась», рад: движение клипа и дрейф позы ≈ 0,001.
const POSE_EPSILON := 0.01

var player: Player
var diamond: Diamond


func before_test() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	add_child(auto_free(TestWorld.make_floor(40.0)))
	player = auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = "1"
	add_child(player)
	diamond = auto_free(DIAMOND_SCENE.instantiate()) as Diamond
	diamond.position = Vector3(0.0, 0.25, -0.75)
	add_child(diamond)
	player.carry.bind_diamond(diamond)
	var animation := player.get_node("AnimationPlayer") as AnimationPlayer
	animation.speed_scale = 0.0
	await TestWorld.physics_frames(self, 30)


func after_test() -> void:
	for action: String in ["move_forward", "move_back", "move_left", "move_right", "jump"]:
		Input.action_release(action)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func test_pose_leans_on_put_down_and_returns_on_cancel() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var neutral := _fingerprint()
	await _start_carry()
	if not player.carry.is_carrying():
		return
	var carrying := _fingerprint()
	assert_float(_pose_delta(neutral, carrying)) \
		.override_failure_message("опора: поза несения DIA-65 отличается от покоя").is_greater(POSE_EPSILON)
	assert_bool(bool(actions.call(&"start", &"put_down"))) \
		.override_failure_message("«положить» стартует").is_true()
	await TestWorld.physics_frames(self, 12)
	var during := _fingerprint()
	assert_float(_pose_delta(carrying, during)) \
		.override_failure_message("во время «положить» поза наклоняется относительно несения").is_greater(POSE_EPSILON)
	var body_rotation := player.body.rotation
	player.set_controls_locked(true)
	await TestWorld.physics_frames(self, 30)
	player.set_controls_locked(false)
	var after_cancel := _fingerprint()
	assert_float(_pose_delta(carrying, after_cancel)) \
		.override_failure_message("cancelled возвращает позу несения").is_less(POSE_EPSILON)
	assert_bool(player.body.rotation.is_equal_approx(body_rotation)) \
		.override_failure_message("PlayerAnimator не трогает Body.rotation (план, «Риски»)").is_true()


func test_pose_returns_on_finished() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var neutral := _fingerprint()
	await _start_carry()
	if not player.carry.is_carrying():
		return
	assert_bool(bool(actions.call(&"start", &"put_down"))).is_true()
	await TestWorld.physics_frames(self, _frames_for_put_down() + 40)
	assert_int(diamond.carrier_id) \
		.override_failure_message("опора: finished применил «положить», алмаз на полу").is_equal(0)
	await TestWorld.physics_frames(self, 20)
	var after_finish := _fingerprint()
	assert_float(_pose_delta(neutral, after_finish)) \
		.override_failure_message("finished убирает позу действия и несения").is_less(POSE_EPSILON)


func test_unknown_action_does_not_change_pose() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _start_carry()
	if not player.carry.is_carrying():
		return
	var before := _fingerprint()
	assert_bool(bool(actions.call(&"start", &"dance"))) \
		.override_failure_message("неизвестное действие не стартует (plan.md)").is_false()
	await TestWorld.physics_frames(self, 12)
	var after := _fingerprint()
	assert_float(_pose_delta(before, after)) \
		.override_failure_message("при неизвестном действии поза не меняется").is_less(POSE_EPSILON)
	assert_bool(bool(actions.call(&"is_busy"))).is_false()


func test_body_rotation_is_not_touched_by_action() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _start_carry()
	if not player.carry.is_carrying():
		return
	var body_rotation := player.body.rotation
	assert_bool(bool(actions.call(&"start", &"put_down"))).is_true()
	await TestWorld.physics_frames(self, 12)
	assert_bool(player.body.rotation.is_equal_approx(body_rotation)) \
		.override_failure_message("поза идёт в Body/Pose, а поворот тела не меняется").is_true()
	player.set_controls_locked(true)
	await TestWorld.physics_frames(self, 20)
	player.set_controls_locked(false)
	assert_bool(player.body.rotation.is_equal_approx(body_rotation)) \
		.override_failure_message("отмена тоже не трогает Body.rotation").is_true()


# --- Помощники -----------------------------------------------------------------


func _require_actions() -> Node:
	var actions := player.get_node_or_null("Actions")
	assert_object(actions) \
		.override_failure_message("в scenes/player/player.tscn нет узла Actions (PlayerActions): план DIA-58, «Файлы»") \
		.is_not_null()
	return actions


## Взять алмаз без машины действий (pick_up остаётся мгновенным, решение 01 = C) и дать
## позе несения DIA-65 набрать вес.
func _start_carry() -> void:
	player.carry.pick_up()
	await TestWorld.physics_frames(self, 40)


## Отпечаток позы: Body/Pose и повороты всех костей скелета.
func _fingerprint() -> Array:
	var values: Array = [player.pose.transform]
	var skeleton := _find_skeleton(player)
	if skeleton == null:
		return values
	for index in skeleton.get_bone_count():
		values.append(skeleton.get_bone_pose_rotation(index))
	return values


## Максимальное отличие двух отпечатков: угол поворота (рад) и смещение Body/Pose.
func _pose_delta(first: Array, second: Array) -> float:
	var result := 0.0
	var first_pose := first[0] as Transform3D
	var second_pose := second[0] as Transform3D
	result = maxf(result, first_pose.origin.distance_to(second_pose.origin))
	result = maxf(result, first_pose.basis.get_rotation_quaternion()
		.angle_to(second_pose.basis.get_rotation_quaternion()))
	for index in range(1, mini(first.size(), second.size())):
		result = maxf(result, (first[index] as Quaternion).angle_to(second[index] as Quaternion))
	return result


func _find_skeleton(node: Node) -> Skeleton3D:
	for child: Node in node.find_children("*", "Skeleton3D", true, false):
		return child as Skeleton3D
	return null


func _put_down_seconds() -> float:
	if not FileAccess.file_exists(ACTION_CONFIG_PATH):
		return 0.0
	var config := load(ACTION_CONFIG_PATH) as Resource
	if config == null:
		return 0.0
	return float(config.get(&"put_down_seconds"))


func _frames_for_put_down() -> int:
	return maxi(1, ceili(_put_down_seconds() * float(Engine.physics_ticks_per_second)))
