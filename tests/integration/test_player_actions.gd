extends GdUnitTestSuite
## Действия персонажа целиком (DIA-58, plan.md, «Интеграционные тесты»): клавиши E/Q/F идут
## через настоящую сцену персонажа, машину действий и существующие запросы Diamond.request_*.
## Локальный пир — хост (id 1); персонаж «2» стоит рядом как напарник. Без сети.
##
## К1 — E у лежащего алмаза берёт мгновенно; К2 — пока идёт «положить», второе E и Q не
## стартуют; К3 — «положить» завершается через 0,45 с и алмаз ложится перед персонажем;
## К4 — движение/прыжок/тревога срывают действие, эффекта нет; К5 — передача и бросок
## работают как раньше.
##
## Машина ещё не реализована: узел Actions и ActionConfig загружаются по пути, и тест
## падает по понятной причине («нет узла/конфига»), не ломая разбор проекта.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const DIAMOND_SCENE := preload("res://scenes/props/diamond.tscn")
const ACTION_STATE_PATH := "res://scripts/player/action_state.gd"
const ACTION_CONFIG_PATH := "res://data/action_config.tres"

var host_player: Player
var partner: Player
var diamond: Diamond
var diamond_signals: SignalLog
var action_signals: SignalLog


func before_test() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	add_child(auto_free(TestWorld.make_floor(60.0)))
	host_player = _spawn_player(1, Vector3(0.0, 0.0, 0.0))
	partner = _spawn_player(2, Vector3(1.5, 0.0, 0.0))
	diamond = auto_free(DIAMOND_SCENE.instantiate()) as Diamond
	diamond.position = Vector3(0.0, 0.25, -0.75)
	add_child(diamond)
	host_player.carry.bind_diamond(diamond)
	partner.carry.bind_diamond(diamond)
	diamond_signals = SignalLog.watch(diamond)
	var actions := host_player.get_node_or_null("Actions")
	action_signals = SignalLog.watch(actions) if actions != null else null
	await TestWorld.physics_frames(self, 10)


func after_test() -> void:
	Input.action_release("throw_diamond")
	for action: String in ["move_forward", "move_back", "move_left", "move_right", "jump"]:
		Input.action_release(action)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func test_pick_up_is_instant() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	_push_action("interact")
	await TestWorld.physics_frames(self, 2)
	assert_int(diamond.carrier_id) \
		.override_failure_message("К1: E у лежащего алмаза берёт его в том же кадре, без ожидания").is_equal(1)
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("после мгновенного «взять» машина снова свободна").is_false()
	assert_int(diamond_signals.count("picked_up")).is_equal(1)
	assert_int(diamond_signals.count("put_down")).is_equal(0)


func test_put_down_takes_config_time_and_places_in_front() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	if not host_player.carry.is_carrying():
		return
	_push_action("interact")
	var snapshot := _snapshot(actions)
	if snapshot == null:
		return
	assert_bool(bool(snapshot.get("active"))) \
		.override_failure_message("К3: второе E с алмазом начинает «положить»").is_true()
	assert_str(String(snapshot.get("action_id"))).is_equal("put_down")
	var seconds := _put_down_seconds()
	assert_float(seconds).override_failure_message("длительность из data/action_config.tres").is_greater(0.0)
	if seconds <= 0.0:
		return
	var frames := ceili(seconds * float(Engine.physics_ticks_per_second))
	await TestWorld.physics_frames(self, maxi(1, frames - 4))
	assert_int(diamond.carrier_id) \
		.override_failure_message("до конца укладки алмаз ещё в руках").is_equal(1)
	assert_int(diamond_signals.count("put_down")).is_equal(0)
	await TestWorld.physics_frames(self, 8)
	assert_int(diamond.carrier_id) \
		.override_failure_message("К3: через 0,45 с алмаз на полу").is_equal(0)
	assert_int(diamond_signals.count("put_down")).is_equal(1)
	var drop := host_player.get_drop_position()
	var to_drop := Vector2(diamond.global_position.x - drop.x, diamond.global_position.z - drop.z).length()
	assert_float(to_drop) \
		.override_failure_message("К3: алмаз лёг в точку сброса перед персонажем").is_less(0.1)
	var from_player := Vector2(diamond.global_position.x - host_player.global_position.x,
		diamond.global_position.z - host_player.global_position.z).length()
	assert_float(from_player) \
		.override_failure_message("К3: алмаз не под ногами персонажа").is_greater(0.1)


func test_other_actions_are_blocked_while_putting_down() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	if not host_player.carry.is_carrying():
		return
	_push_action("interact")
	var started_changes := action_signals.count("action_changed")
	var snapshot := _snapshot(actions)
	if snapshot == null:
		return
	assert_bool(bool(snapshot.get("active"))) \
		.override_failure_message("«положить» началось").is_true()
	_push_action("interact")
	_push_action("pass_diamond")
	await TestWorld.physics_frames(self, 2)
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("К2: во время укладки машина занята").is_true()
	assert_int(action_signals.count("action_changed")) \
		.override_failure_message("К2: второе E не стартует новое действие").is_equal(started_changes)
	assert_int(diamond.carrier_id).override_failure_message("К2: Q во время укладки не передаёт алмаз").is_equal(1)
	assert_int(diamond_signals.count("passed")).is_equal(0)
	assert_int(diamond_signals.count("put_down")).is_equal(0)
	await TestWorld.physics_frames(self, _frames_for_put_down() + 8)
	assert_int(diamond_signals.count("put_down")) \
		.override_failure_message("нажатия не копятся в очередь: эффект один").is_equal(1)
	assert_int(diamond_signals.count("passed")).is_equal(0)


func test_move_cancels_put_down() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	if not host_player.carry.is_carrying():
		return
	_push_action("interact")
	assert_bool(bool(actions.call(&"is_busy"))).is_true()
	Input.action_press("move_forward")
	await TestWorld.physics_frames(self, 2)
	Input.action_release("move_forward")
	_assert_cancelled(actions, "MOVE")
	assert_int(diamond.carrier_id) \
		.override_failure_message("К4: алмаз остался в руках").is_equal(1)
	assert_int(diamond_signals.count("put_down")) \
		.override_failure_message("К4: отмена — хост не получил запрос, эффекта нет").is_equal(0)
	await TestWorld.physics_frames(self, _frames_for_put_down() + 8)
	assert_int(diamond.carrier_id) \
		.override_failure_message("К4: действие не доигрывается после отмены").is_equal(1)
	assert_int(diamond_signals.count("put_down")).is_equal(0)


func test_jump_cancels_put_down() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	if not host_player.carry.is_carrying():
		return
	_push_action("interact")
	assert_bool(bool(actions.call(&"is_busy"))).is_true()
	Input.action_press("jump")
	await TestWorld.physics_frames(self, 2)
	Input.action_release("jump")
	_assert_cancelled(actions, "JUMP")
	assert_int(diamond.carrier_id) \
		.override_failure_message("К4: после прыжка алмаз в руках").is_equal(1)
	assert_int(diamond_signals.count("put_down")).is_equal(0)


func test_controls_lock_cancels_put_down() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	if not host_player.carry.is_carrying():
		return
	_push_action("interact")
	assert_bool(bool(actions.call(&"is_busy"))).is_true()
	host_player.set_controls_locked(true)
	await TestWorld.physics_frames(self, 2)
	host_player.set_controls_locked(false)
	_assert_cancelled(actions, "LOCKED")
	assert_int(diamond.carrier_id) \
		.override_failure_message("тревога срывает укладку, алмаз остаётся в руках").is_equal(1)
	assert_int(diamond_signals.count("put_down")).is_equal(0)


func test_pass_unchanged() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	if not host_player.carry.is_carrying():
		return
	_push_action("pass_diamond")
	await TestWorld.physics_frames(self, 2)
	assert_int(diamond.carrier_id) \
		.override_failure_message("К5: Q передаёт алмаз напарнику рядом").is_equal(2)
	assert_array(diamond_signals.args("passed")).is_equal([1, 2])
	assert_bool(host_player.carry.is_carrying()).is_false()
	assert_bool(partner.carry.is_carrying()).is_true()


## DIA-60: F стал удержанием — нажатие начинает прицел, бросок случается по отпусканию.
## Проверка не ослаблена: по-прежнему ровно одно `Diamond.thrown` и алмаз покидает руки,
## но теперь после press + release, а не после одного нажатия.
func test_throw_unchanged() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	if not host_player.carry.is_carrying():
		return
	Input.action_press("throw_diamond")
	_push_action("throw_diamond")
	await TestWorld.physics_frames(self, 2)
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("DIA-60/К3: нажатие F больше не бросает — оно только начинает прицел") \
		.is_equal(0)
	assert_int(diamond.carrier_id) \
		.override_failure_message("DIA-60: нажатие F не отнимает алмаз у персонажа") \
		.is_equal(1)
	Input.action_release("throw_diamond")
	_push_release("throw_diamond")
	await TestWorld.physics_frames(self, 2)
	assert_array(diamond_signals.args("thrown")) \
		.override_failure_message("К5/DIA-60: отпускание F бросает алмаз (раньше бросало нажатие)") \
		.is_equal([1])
	assert_int(diamond.carrier_id).is_equal(0)


## cancel_on_move = false: правило живёт в PlayerActions (plan.md, «Порядок ввода и отмены»,
## п. 3), поэтому проверяется здесь, на сцене, а не в юнит-тесте машины. Конфиг читается
## из данных и подменяется копией до старта: числа и правила — в .tres (T-37, T-49).
func test_cancel_on_move_disabled_does_not_cancel() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var data_config := _load_data_config()
	if data_config == null:
		return
	var custom := data_config.duplicate() as Resource
	custom.set(&"cancel_on_move", false)
	actions.set(&"config", custom)
	assert_object(actions.get(&"config")) \
		.override_failure_message("у узла Actions есть поле config с правилами (plan.md, «Файлы»)") \
		.is_same(custom)
	await _pick_up()
	if not host_player.carry.is_carrying():
		return
	_push_action("interact")
	assert_bool(bool(actions.call(&"is_busy"))).is_true()
	Input.action_press("move_forward")
	await TestWorld.physics_frames(self, 3)
	Input.action_release("move_forward")
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("cancel_on_move = false: движение не срывает действие").is_true()
	assert_int(action_signals.count("action_cancelled")).is_equal(0)
	await TestWorld.physics_frames(self, _frames_for_put_down() + 8)
	assert_int(diamond.carrier_id) \
		.override_failure_message("без отмены «положить» доходит до конца").is_equal(0)
	assert_int(diamond_signals.count("put_down")).is_equal(1)


# --- Помощники -----------------------------------------------------------------


func _spawn_player(peer_id: int, position: Vector3) -> Player:
	var player := auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = str(peer_id)
	player.position = position
	add_child(player)
	return player


func _require_actions() -> Node:
	var actions := host_player.get_node_or_null("Actions")
	assert_object(actions) \
		.override_failure_message("в scenes/player/player.tscn нет узла Actions (PlayerActions): план DIA-58, «Файлы»") \
		.is_not_null()
	return actions


func _push_action(action_name: String) -> void:
	var event := InputEventAction.new()
	event.action = action_name
	event.pressed = true
	get_viewport().push_input(event)


## Отпускание клавиши: с DIA-60 бросок случается по отпусканию F.
func _push_release(action_name: String) -> void:
	var event := InputEventAction.new()
	event.action = action_name
	event.pressed = false
	get_viewport().push_input(event)


func _pick_up() -> void:
	_push_action("interact")
	await TestWorld.physics_frames(self, 2)
	assert_int(diamond.carrier_id) \
		.override_failure_message("подготовка: E взял лежащий алмаз").is_equal(1)


func _snapshot(actions: Node) -> RefCounted:
	var snapshot: Variant = actions.call(&"snapshot")
	assert_object(snapshot) \
		.override_failure_message("PlayerActions.snapshot() -> ActionSnapshot (T-31)").is_not_null()
	return snapshot as RefCounted


func _assert_cancelled(actions: Node, reason_name: String) -> void:
	var reason := _cancel_reason(reason_name)
	if reason < 0:
		return
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("действие сорвано по %s" % reason_name).is_false()
	var snapshot := _snapshot(actions)
	if snapshot == null:
		return
	assert_bool(bool(snapshot.get("active"))).is_false()
	assert_int(int(snapshot.get("cancel_reason"))) \
		.override_failure_message("в снимке причина %s" % reason_name).is_equal(reason)
	assert_int(action_signals.count("action_cancelled")).is_equal(1)
	assert_array(action_signals.args("action_cancelled")).is_equal([&"put_down", reason])
	assert_int(action_signals.count("action_finished")) \
		.override_failure_message("отмена не испускает action_finished").is_equal(0)


func _cancel_reason(name: String) -> int:
	var state_script := _load_script(ACTION_STATE_PATH)
	if state_script == null:
		assert_bool(false) \
			.override_failure_message("нет %s: enum CancelReason" % ACTION_STATE_PATH).is_true()
		return -1
	var constants: Dictionary = state_script.get_script_constant_map()
	var reasons: Variant = constants.get("CancelReason", null)
	if not (reasons is Dictionary):
		assert_bool(false) \
			.override_failure_message("у ActionState нет enum CancelReason (plan.md)").is_true()
		return -1
	var reason: Variant = (reasons as Dictionary).get(name, null)
	assert_bool(reason != null) \
		.override_failure_message("в CancelReason нет %s" % name).is_true()
	return int(reason) if reason != null else -1


func _load_data_config() -> Resource:
	assert_bool(FileAccess.file_exists(ACTION_CONFIG_PATH)) \
		.override_failure_message("нет %s" % ACTION_CONFIG_PATH).is_true()
	if not FileAccess.file_exists(ACTION_CONFIG_PATH):
		return null
	var config := load(ACTION_CONFIG_PATH) as Resource
	assert_object(config).is_not_null()
	return config


func _put_down_seconds() -> float:
	var config := _load_data_config()
	if config == null:
		return 0.0
	return float(config.get(&"put_down_seconds"))


func _frames_for_put_down() -> int:
	return maxi(1, ceili(_put_down_seconds() * float(Engine.physics_ticks_per_second)))


func _load_script(path: String) -> GDScript:
	if not FileAccess.file_exists(path):
		return null
	return load(path) as GDScript
