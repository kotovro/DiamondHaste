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
## Машина реализована (DIA-58): узел Actions есть в scenes/player/player.tscn, числа и
## правила — в data/action_config.tres. Поэтому тест проверяет поведение действий, а не
## факт их наличия; отсутствие узла или конфига остаётся отдельной понятной ошибкой.
##
## DIA-82: «взять» проверяется через машину при ненулевой pick_up_seconds — так число в
## конфиге действительно управляет длительностью, а не игнорируется прямым pick_up().
## DIA-84: отмена по LOST_ITEM проверяется на сцене, через правило PlayerActions.

const PLAYER_SCENE := preload("uid://dcmb4jjjgtljl")
const DIAMOND_SCENE := preload("uid://3gl05g0yqhqf")
const ACTION_STATE_PATH := "res://scripts/player/action_state.gd"
const ACTION_CONFIG_PATH := "res://data/action_config.tres"

## Длительность «взять» в тесте DIA-82: заметно больше кадра, чтобы эффект не мог
## примениться в том же кадре, что и старт действия.
const SLOW_PICK_UP_SECONDS := 0.2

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


## DIA-82: «взять» идёт через машину действий, а не мимо неё прямым pick_up(). Только тогда
## обещание decision-01 («вернуть вес взятию одной правкой pick_up_seconds в конфиге»)
## выполняется, а RPC уходит по завершении действия. Длительность подменяется копией
## data/action_config.tres до старта — числа и правила живут в .tres (T-37, T-49).
func test_pick_up_goes_through_action_state() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var data_config := _load_data_config()
	if data_config == null:
		return
	var custom := data_config.duplicate() as Resource
	custom.set(&"pick_up_seconds", SLOW_PICK_UP_SECONDS)
	actions.set(&"config", custom)
	_push_action("interact")
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("DIA-82: E у лежащего алмаза стартует действие «взять» в машине, а не зовёт pick_up() напрямую") \
		.is_true()
	assert_int(diamond.carrier_id) \
		.override_failure_message("DIA-82: пока длится «взять», алмаз ещё на полу — эффект применяется по завершении") \
		.is_equal(0)
	await TestWorld.physics_frames(self, _frames_for_slow_pick_up() + 8)
	assert_int(diamond.carrier_id) \
		.override_failure_message("DIA-82: по завершении «взять» алмаз у персонажа") \
		.is_equal(1)
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("после завершения «взять» машина снова свободна").is_false()
	assert_int(diamond_signals.count("picked_up")) \
		.override_failure_message("эффект «взять» применён ровно один раз").is_equal(1)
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
	var finished_before := action_signals.count("action_finished")
	Input.action_press("move_forward")
	await TestWorld.physics_frames(self, 2)
	Input.action_release("move_forward")
	_assert_cancelled(actions, "MOVE", finished_before)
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
	var finished_before := action_signals.count("action_finished")
	Input.action_press("jump")
	await TestWorld.physics_frames(self, 2)
	Input.action_release("jump")
	_assert_cancelled(actions, "JUMP", finished_before)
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
	var finished_before := action_signals.count("action_finished")
	host_player.set_controls_locked(true)
	await TestWorld.physics_frames(self, 2)
	host_player.set_controls_locked(false)
	_assert_cancelled(actions, "LOCKED", finished_before)
	assert_int(diamond.carrier_id) \
		.override_failure_message("тревога срывает укладку, алмаз остаётся в руках").is_equal(1)
	assert_int(diamond_signals.count("put_down")).is_equal(0)


## DIA-84: потеря алмаза во время укладки — правило `PlayerActions._cancel_reason`, а не
## прямой cancel(LOST_ITEM). Юнит-тест машины проверял только сам cancel, поэтому путь
## «событие алмаза → _carrying → причина в снимке» не был покрыт (plan.md, «Тесты»:
## отмена по каждому правилу, включая LOST_ITEM). Тест зелёный и до правок: он закрывает
## дыру в покрытии, а не ждёт нового кода.
func test_lost_item_cancels_put_down() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	if not host_player.carry.is_carrying():
		return
	_push_action("interact")
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("подготовка: второе E с алмазом начало «положить»").is_true()
	var finished_before := action_signals.count("action_finished")
	# Алмаз пропал: сеттер carrier_id испускает carrier_changed, PlayerCarry обновляет своё
	# состояние, и правило cancel_on_lost_item срабатывает на ближайшем кадре физики.
	diamond.carrier_id = 0
	assert_bool(host_player.carry.is_carrying()) \
		.override_failure_message("подготовка: персонаж больше не несёт алмаз").is_false()
	await TestWorld.physics_frames(self, 3)
	_assert_cancelled(actions, "LOST_ITEM", finished_before)
	assert_int(diamond_signals.count("put_down")) \
		.override_failure_message("DIA-84: отмена — эффекта нет, укладки на пол не было").is_equal(0)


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


# --- DIA-98, T-59: сигнал action_started для общего канала презентации --------------


## Каналу нужен точный старт, которого нет в action_changed (тот несёт снимок «что
## сейчас»): action_started испускается до action_changed, ровно один раз на старт и
## только у владельца — машина действий напарника не тикает (plan.md DIA-98, «Сигналы»).
func test_action_started_emitted_before_action_changed() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	assert_bool(actions.has_signal(&"action_started")) \
		.override_failure_message("у PlayerActions нет сигнала action_started(action_id): общий канал презентации не узнает о старте (plan.md DIA-98, «Сигналы», T-59)") \
		.is_true()
	if not actions.has_signal(&"action_started"):
		return
	var order: Array[String] = []
	actions.connect(&"action_started", func(_action_id: StringName) -> void: order.append("action_started"))
	actions.connect(&"action_changed", func(_snapshot: ActionSnapshot) -> void: order.append("action_changed"))
	var partner_actions := partner.get_node_or_null("Actions")
	var partner_signals: SignalLog = SignalLog.watch(partner_actions) if partner_actions != null else null
	await _pick_up()
	# «Взять» с DIA-82 идёт через машину и законно испускает action_started(&"pick_up"):
	# база счётчика снимается после него, иначе «ровно один старт» ловил бы чужой старт.
	order.clear()
	action_signals.clear()
	_push_action("interact")
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("подготовка: второе E с алмазом начало «положить»") \
		.is_true()
	await TestWorld.physics_frames(self, 2)
	assert_int(order.size()) \
		.override_failure_message("на старт действия — ровно два сигнала: action_started и action_changed") \
		.is_equal(2)
	if order.size() == 2:
		assert_str(order[0]) \
			.override_failure_message("порядок фиксирован: action_started до action_changed — иначе переход A→B потерял бы «конец A» (plan.md DIA-98, «Сигналы»)") \
			.is_equal("action_started")
		assert_str(order[1]) \
			.override_failure_message("после старта идёт снимок action_changed (HUD и поза читают его)") \
			.is_equal("action_changed")
	assert_int(action_signals.count("action_started")) \
		.override_failure_message("ровно один action_started на старт действия") \
		.is_equal(1)
	if partner_signals != null:
		assert_int(partner_signals.count("action_started")) \
			.override_failure_message("у напарника машина действий не тикает — action_started испускается только у владельца") \
			.is_equal(0)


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


## Отмена «положить» по причине reason_name. finished_before — сколько раз `action_finished`
## уже испущен к моменту старта отменяемого действия: отмена не должна добавить ни одного
## завершения (сравниваем с базой, а не с нулём — «взять» само завершается законно).
func _assert_cancelled(actions: Node, reason_name: String, finished_before: int) -> void:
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
		.override_failure_message("отмена %s не испускает finished у отменяемого действия (завершений с его старта не прибавилось)" % reason_name) \
		.is_equal(finished_before)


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
	var config := load(ResourceUID.path_to_uid(ACTION_CONFIG_PATH)) as Resource
	assert_object(config).is_not_null()
	return config


func _put_down_seconds() -> float:
	var config := _load_data_config()
	if config == null:
		return 0.0
	return float(config.get(&"put_down_seconds"))


func _frames_for_put_down() -> int:
	return maxi(1, ceili(_put_down_seconds() * float(Engine.physics_ticks_per_second)))


## Кадров на «взять» с подменённой длительностью SLOW_PICK_UP_SECONDS (DIA-82).
func _frames_for_slow_pick_up() -> int:
	return maxi(1, ceili(SLOW_PICK_UP_SECONDS * float(Engine.physics_ticks_per_second)))


func _load_script(path: String) -> GDScript:
	if not FileAccess.file_exists(path):
		return null
	return load(ResourceUID.path_to_uid(path)) as GDScript
