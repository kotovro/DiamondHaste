extends GdUnitTestSuite
## Аниматор-заглушка действий (DIA-58, plan.md, «Интеграционные тесты»).
##
## Внимание: PlayerAnimator уже существует и с DIA-65 сам накладывает позу несения на
## скелет. Поэтому тест проверяет ДОБАВКУ от действия: во время «положить» поза отличается
## от позы несения без действия, по finished/cancelled возвращается, неизвестное действие
## позу не меняет, Body.rotation не трогается (поворот тела реплицируется).
##
## Анимация замораживается (speed_scale = 0), чтобы сравнение поз не ловило движение клипа:
## позу тогда пишут только слои PlayerAnimator. Узел Actions и конфиг data/action_config.tres
## реализованы (DIA-58): отсутствие любого из них — отдельная понятная ошибка теста.
##
## DIA-98 (T-59…T-61): аниматор больше не читает локальный снимок действий и не зовёт
## is_aiming() — у него один вход, снимок общего канала Player.presentation(). Поэтому поза
## прицела и поза укладки у напарника проверяются событием канала
## `_apply_action_presentation(&"id", true/false)`: `_apply_aim` (T-56) заменён общим каналом
## по решению владельца decision-01 = A. Ожидания прежних кейсов не ослаблены.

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
	Input.action_release("throw_diamond")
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


# --- Поза прицела (DIA-60, plan.md, «Поза прицела — заглушка») -------------------


## Прицел (удержание F) добавляет свою позу поверх несения: она отличается и от несения,
## и от укладки, а по отпусканию уходит вместе с броском (алмаза в руках больше нет).
func test_aim_pose_differs_from_put_down_and_returns_on_release() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var neutral := _fingerprint()
	await _start_carry()
	if not player.carry.is_carrying():
		return
	var carrying := _fingerprint()
	# Вторая точка сравнения: поза укладки. Прицел и укладка — разные действия.
	assert_bool(bool(actions.call(&"start", &"put_down"))) \
		.override_failure_message("подготовка: «положить» стартует") \
		.is_true()
	await TestWorld.physics_frames(self, 12)
	var putting_down := _fingerprint()
	player.set_controls_locked(true)
	await TestWorld.physics_frames(self, 30)
	player.set_controls_locked(false)
	await TestWorld.physics_frames(self, 20)
	# Прицел.
	_press_throw()
	await TestWorld.physics_frames(self, 40)
	assert_str(String(actions.call(&"current"))) \
		.override_failure_message("подготовка: прицел идёт (удержание F с алмазом)") \
		.is_equal("throw")
	var aiming := _fingerprint()
	assert_float(_pose_delta(carrying, aiming)) \
		.override_failure_message("К1/поза: прицел меняет позу относительно несения") \
		.is_greater(POSE_EPSILON)
	assert_float(_pose_delta(putting_down, aiming)) \
		.override_failure_message("поза прицела отличается от позы укладки") \
		.is_greater(POSE_EPSILON)
	# Отпускание: бросок уносит алмаз, поза возвращается к покою.
	_release_throw()
	await TestWorld.physics_frames(self, 60)
	assert_int(diamond.carrier_id) \
		.override_failure_message("К3: отпускание F бросило алмаз — рук он больше не занимает") \
		.is_equal(0)
	var after_release := _fingerprint()
	assert_float(_pose_delta(neutral, after_release)) \
		.override_failure_message("отпускание убирает позу прицела") \
		.is_less(POSE_EPSILON)


## Отмена прицела (тревога секции, потеря алмаза) возвращает позу без броска (К6).
func test_aim_pose_returns_on_cancel() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _start_carry()
	if not player.carry.is_carrying():
		return
	var carrying := _fingerprint()
	_press_throw()
	await TestWorld.physics_frames(self, 40)
	assert_str(String(actions.call(&"current"))) \
		.override_failure_message("подготовка: прицел идёт") \
		.is_equal("throw")
	var aiming := _fingerprint()
	assert_float(_pose_delta(carrying, aiming)) \
		.override_failure_message("подготовка: поза прицела включилась") \
		.is_greater(POSE_EPSILON)
	player.set_controls_locked(true)
	await TestWorld.physics_frames(self, 30)
	player.set_controls_locked(false)
	await TestWorld.physics_frames(self, 20)
	assert_int(diamond.carrier_id) \
		.override_failure_message("К6: отмена прицела — не бросок, алмаз остался в руках") \
		.is_equal(1)
	var after_cancel := _fingerprint()
	assert_float(_pose_delta(carrying, after_cancel)) \
		.override_failure_message("К6: отмена возвращает позу несения") \
		.is_less(POSE_EPSILON)


## DIA-98 (T-61): поза прицела у напарника включается событием общего канала презентации,
## а не его машиной действий (машина тикает только у владельца). Тест зовёт обработчик RPC
## напрямую: сеть в сьюте не поднимается, доставку пакета проверить нечем (как в
## test_player_aim).
func test_partner_aim_pose_comes_from_aim_event() -> void:
	var partner := _spawn_player(2, Vector3(1.5, 0.0, 0.0))
	_freeze_animation(partner)
	await TestWorld.physics_frames(self, 30)
	var before := _fingerprint_of(partner)
	if not _apply_presentation(partner, &"throw", true):
		return
	await TestWorld.physics_frames(self, 40)
	var during := _fingerprint_of(partner)
	assert_float(_pose_delta(before, during)) \
		.override_failure_message("поза прицела у напарника включается признаком из события канала (&\"throw\", true)") \
		.is_greater(POSE_EPSILON)
	if not _apply_presentation(partner, &"throw", false):
		return
	await TestWorld.physics_frames(self, 40)
	var after := _fingerprint_of(partner)
	assert_float(_pose_delta(before, after)) \
		.override_failure_message("(&\"throw\", false) возвращает позу напарника") \
		.is_less(POSE_EPSILON)


## Исходный баг DIA-98: поза укладки у напарника приходит тем же событием канала и держится,
## пока действие активно, а по концу гаснет. Это не ослабление прежних кейсов: они
## проверяли позу у владельца, здесь — тот же снимок у не-владельца (П1, П6).
func test_partner_put_down_pose_comes_from_presentation_event() -> void:
	var partner := _spawn_player(2, Vector3(1.5, 0.0, 0.0))
	_freeze_animation(partner)
	await TestWorld.physics_frames(self, 30)
	var before := _fingerprint_of(partner)
	var body_rotation := partner.body.rotation
	if not _apply_presentation(partner, &"put_down", true):
		return
	await TestWorld.physics_frames(self, 12)
	var during := _fingerprint_of(partner)
	assert_float(_pose_delta(before, during)) \
		.override_failure_message("П1: поза «кладёт» у напарника включается событием канала") \
		.is_greater(POSE_EPSILON)
	await TestWorld.physics_frames(self, 10)
	var later := _fingerprint_of(partner)
	assert_float(_pose_delta(before, later)) \
		.override_failure_message("П1: поза укладки у напарника держится несколько кадров, а не один") \
		.is_greater(POSE_EPSILON)
	assert_bool(partner.body.rotation.is_equal_approx(body_rotation)) \
		.override_failure_message("поза укладки идёт в Body/Pose, а поворот тела (реплицируемый) не трогается") \
		.is_true()
	if not _apply_presentation(partner, &"put_down", false):
		return
	await TestWorld.physics_frames(self, 40)
	var after := _fingerprint_of(partner)
	assert_float(_pose_delta(before, after)) \
		.override_failure_message("(&\"put_down\", false) возвращает позу напарника") \
		.is_less(POSE_EPSILON)


# --- Помощники -----------------------------------------------------------------


## Вызвать обработчик общего канала презентации (то, что выполнит машина, приняв RPC).
func _apply_presentation(player: Player, action_id: StringName, active: bool) -> bool:
	var present := player.has_method(&"_apply_action_presentation")
	assert_bool(present) \
		.override_failure_message("у Player нет _apply_action_presentation(action_id, active): общий канал презентации действий (DIA-98, plan.md, «RPC»; заменил _apply_aim по T-61)") \
		.is_true()
	if not present:
		return false
	player.call(&"_apply_action_presentation", action_id, active)
	return true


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
	return _fingerprint_of(player)


## То же для любого персонажа (напарник в позе прицела по событию).
func _fingerprint_of(target: Player) -> Array:
	var values: Array = [target.pose.transform]
	var skeleton := _find_skeleton(target)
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


## Второй персонаж (напарник): своя машина действий, своя поза.
func _spawn_player(peer_id: int, position: Vector3) -> Player:
	var other := auto_free(PLAYER_SCENE.instantiate()) as Player
	other.name = str(peer_id)
	other.position = position
	add_child(other)
	return other


## Заморозить клип напарника: иначе сравнение поз ловит движение анимации, а не слои.
func _freeze_animation(target: Player) -> void:
	var animation := target.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if animation != null:
		animation.speed_scale = 0.0


## Прицел — удержание F (DIA-60): состояние Input для страховки удержания + событие ввода.
func _press_throw() -> void:
	Input.action_press("throw_diamond")
	var event := InputEventAction.new()
	event.action = "throw_diamond"
	event.pressed = true
	get_viewport().push_input(event)


## Отпускание F — бросок.
func _release_throw() -> void:
	Input.action_release("throw_diamond")
	var event := InputEventAction.new()
	event.action = "throw_diamond"
	event.pressed = false
	get_viewport().push_input(event)
