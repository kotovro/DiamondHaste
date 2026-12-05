extends GdUnitTestSuite
## Машина действий ActionState (DIA-58, plan.md, «Методы логики ActionState»).
##
## Тест пишется до реализации: классы ActionConfig/ActionState/ActionSnapshot ещё не
## созданы, поэтому оба скрипта загружаются по пути и проверяются на существование —
## красный по понятной причине, без ошибок разбора всего проекта.
##
## Контракт из плана: start/update/cancel/is_busy/current/progress/snapshot, сигналы
## started/finished/cancelled и enum CancelReason {MOVE, JUMP, LOCKED, LOST_ITEM, RESET}.
## Длительности берутся из ActionConfig (в тесте — собственные числа, чтобы машина не
## могла опираться на константы 0,45/0,0 из карточки).

const ACTION_CONFIG_PATH := "res://scripts/player/action_config.gd"
const ACTION_STATE_PATH := "res://scripts/player/action_state.gd"

## Длительности в тестовом конфиге: «положить» заметно отличается от 0,45 из данных,
## «взять» — ноль по решению 01 = C.
const TEST_PUT_DOWN_SECONDS := 0.4
const TEST_PICK_UP_SECONDS := 0.0


func test_starts_idle_with_empty_snapshot() -> void:
	var state := _make_state()
	if state == null:
		return
	assert_bool(bool(state.call(&"is_busy"))) \
		.override_failure_message("новая машина не занята").is_false()
	var snapshot := _snapshot(state)
	if snapshot == null:
		return
	assert_bool(bool(snapshot.get("active"))) \
		.override_failure_message("в снимке покоя действие не активно").is_false()
	assert_float(float(snapshot.get("progress"))) \
		.override_failure_message("в покое прогресс 0").is_equal_approx(0.0, 0.0001)
	assert_int(int(snapshot.get("cancel_reason"))) \
		.override_failure_message("причина отмены в покое — -1 (plan.md, «Снимок»)").is_equal(-1)


func test_start_free_and_reject_when_busy() -> void:
	var state := _make_state()
	if state == null:
		return
	var signals := _watch(state)
	if signals == null:
		return
	assert_bool(bool(state.call(&"start", &"put_down"))) \
		.override_failure_message("свободная машина принимает известное действие").is_true()
	assert_bool(bool(state.call(&"is_busy"))).is_true()
	assert_str(String(state.call(&"current"))).is_equal("put_down")
	assert_int(signals.count("started")).is_equal(1)
	assert_array(signals.args("started")).is_equal([&"put_down"])
	assert_bool(bool(state.call(&"start", &"pick_up"))) \
		.override_failure_message("К2: занятая машина не стартует второе действие").is_false()
	assert_int(signals.count("started")) \
		.override_failure_message("второй started не испускается").is_equal(1)
	assert_str(String(state.call(&"current"))).override_failure_message("текущее действие не сменилось").is_equal("put_down")


func test_unknown_action_is_rejected() -> void:
	var state := _make_state()
	if state == null:
		return
	var signals := _watch(state)
	if signals == null:
		return
	assert_bool(bool(state.call(&"start", &"dance"))) \
		.override_failure_message("start() с неизвестным id — false (plan.md)").is_false()
	assert_bool(bool(state.call(&"is_busy"))).is_false()
	assert_int(signals.count("started")).is_equal(0)


func test_update_finishes_after_config_duration_once() -> void:
	var state := _make_state()
	if state == null:
		return
	var signals := _watch(state)
	if signals == null:
		return
	assert_bool(bool(state.call(&"start", &"put_down"))).is_true()
	state.call(&"update", TEST_PUT_DOWN_SECONDS / 2.0)
	assert_bool(bool(state.call(&"is_busy"))).override_failure_message("половина длительности — ещё идёт").is_true()
	assert_int(signals.count("finished")).is_equal(0)
	state.call(&"update", TEST_PUT_DOWN_SECONDS * 0.6)
	assert_bool(bool(state.call(&"is_busy"))).override_failure_message("длительность из конфига истекла").is_false()
	assert_int(signals.count("finished")).override_failure_message("finished ровно один раз").is_equal(1)
	assert_array(signals.args("finished")).is_equal([&"put_down"])
	state.call(&"update", 100.0)
	assert_int(signals.count("finished")).override_failure_message("после завершения update не повторяет finished").is_equal(1)


func test_zero_pick_up_finishes_in_same_frame() -> void:
	var state := _make_state()
	if state == null:
		return
	var signals := _watch(state)
	if signals == null:
		return
	assert_bool(bool(state.call(&"start", &"pick_up"))).is_true()
	state.call(&"update", 0.0)
	assert_bool(bool(state.call(&"is_busy"))) \
		.override_failure_message("pick_up_seconds = 0: действие завершается в том же кадре").is_false()
	assert_int(signals.count("finished")).is_equal(1)
	assert_array(signals.args("finished")).is_equal([&"pick_up"])


func test_progress_is_fraction_of_duration() -> void:
	var state := _make_state()
	if state == null:
		return
	assert_bool(bool(state.call(&"start", &"put_down"))).is_true()
	assert_float(float(state.call(&"progress"))) \
		.override_failure_message("в начале действия прогресс 0").is_equal_approx(0.0, 0.0001)
	state.call(&"update", TEST_PUT_DOWN_SECONDS * 0.25)
	assert_float(float(state.call(&"progress"))) \
		.override_failure_message("четверть длительности — прогресс 0,25").is_equal_approx(0.25, 0.0001)
	state.call(&"update", TEST_PUT_DOWN_SECONDS * 0.25)
	assert_float(float(state.call(&"progress"))) \
		.override_failure_message("половина длительности — прогресс 0,5").is_equal_approx(0.5, 0.0001)
	var snapshot := _snapshot(state)
	if snapshot == null:
		return
	assert_float(float(snapshot.get("progress"))) \
		.override_failure_message("снимок несёт тот же прогресс").is_equal_approx(0.5, 0.0001)
	assert_bool(float(snapshot.get("progress")) >= 0.0 and float(snapshot.get("progress")) <= 1.0) \
		.override_failure_message("progress() в диапазоне 0…1").is_true()


func test_cancel_emits_reason_and_snapshot_keeps_it() -> void:
	var reasons := _cancel_reasons()
	if reasons.is_empty():
		return
	for reason_name: String in ["MOVE", "JUMP", "LOCKED", "LOST_ITEM"]:
		var reason := _reason(reasons, reason_name)
		var state := _make_state()
		if state == null:
			return
		var signals := _watch(state)
		if signals == null:
			return
		assert_bool(bool(state.call(&"start", &"put_down"))) \
			.override_failure_message("старт перед отменой %s" % reason_name).is_true()
		assert_bool(bool(state.call(&"cancel", reason))) \
			.override_failure_message("cancel(%s) при активном действии — true" % reason_name).is_true()
		assert_int(signals.count("cancelled")).is_equal(1)
		assert_array(signals.args("cancelled")).override_failure_message("cancelled(id, reason)") \
			.is_equal([&"put_down", reason])
		assert_int(signals.count("finished")) \
			.override_failure_message("отмена не испускает finished").is_equal(0)
		assert_bool(bool(state.call(&"is_busy"))).is_false()
		var snapshot := _snapshot(state)
		if snapshot == null:
			continue
		assert_bool(bool(snapshot.get("active"))).is_false()
		assert_int(int(snapshot.get("cancel_reason"))) \
			.override_failure_message("в снимке причина отмены %s" % reason_name).is_equal(reason)


func test_cancel_and_reset_when_idle_return_false() -> void:
	var reasons := _cancel_reasons()
	if reasons.is_empty():
		return
	var reason := _reason(reasons, "MOVE")
	var state := _make_state()
	if state == null:
		return
	var signals := _watch(state)
	if signals == null:
		return
	assert_bool(bool(state.call(&"cancel", reason))) \
		.override_failure_message("отменять нечего — cancel() false (plan.md, «Тесты»)").is_false()
	assert_int(signals.count("cancelled")).is_equal(0)
	assert_bool(state.has_method(&"reset")) \
		.override_failure_message("у ActionState есть reset() (plan.md, «Тесты»)").is_true()
	if not state.has_method(&"reset"):
		return
	assert_bool(bool(state.call(&"reset"))) \
		.override_failure_message("reset() при простое — false").is_false()
	assert_int(signals.count("cancelled")).is_equal(0)


func test_can_start_again_after_cancel() -> void:
	var reasons := _cancel_reasons()
	if reasons.is_empty():
		return
	var reason := _reason(reasons, "MOVE")
	var state := _make_state()
	if state == null:
		return
	var signals := _watch(state)
	if signals == null:
		return
	assert_bool(bool(state.call(&"start", &"put_down"))).is_true()
	assert_bool(bool(state.call(&"cancel", reason))).is_true()
	assert_bool(bool(state.call(&"start", &"put_down"))) \
		.override_failure_message("после отмены действие можно начать снова").is_true()
	assert_bool(bool(state.call(&"is_busy"))).is_true()
	assert_int(signals.count("started")).is_equal(2)


func test_snapshot_of_active_action() -> void:
	var state := _make_state()
	if state == null:
		return
	assert_bool(bool(state.call(&"start", &"put_down"))).is_true()
	var snapshot := _snapshot(state)
	if snapshot == null:
		return
	assert_bool(bool(snapshot.get("active"))) \
		.override_failure_message("во время действия снимок активен").is_true()
	assert_str(String(snapshot.get("action_id"))).is_equal("put_down")
	assert_float(float(snapshot.get("progress"))).is_equal_approx(0.0, 0.0001)


# --- Удержание броска (DIA-60, plan.md, «Машина действий: удержание») -----------


func test_throw_starts_held_and_does_not_finish_in_same_frame() -> void:
	var state := _make_state()
	if state == null:
		return
	var signals := _watch(state)
	if signals == null:
		return
	if not _require_method(state, &"is_held"):
		return
	assert_bool(bool(state.call(&"is_held"))) \
		.override_failure_message("в покое удерживаемого действия нет").is_false()
	assert_bool(bool(state.call(&"start", &"throw"))) \
		.override_failure_message("К2/К3: start(&\"throw\") начинает прицел (plan.md, «Машина действий: удержание»)") \
		.is_true()
	assert_bool(bool(state.call(&"is_held"))) \
		.override_failure_message("start(&\"throw\") — действие удерживаемое").is_true()
	assert_bool(bool(state.call(&"is_busy"))) \
		.override_failure_message("машина занята удержанием").is_true()
	assert_str(String(state.call(&"current"))).is_equal("throw")
	assert_int(signals.count("started")).is_equal(1)
	assert_array(signals.args("started")).is_equal([&"throw"])
	assert_int(signals.count("finished")) \
		.override_failure_message("нулевая длительность в таблице не завершает удерживаемое действие в том же кадре") \
		.is_equal(0)


func test_update_does_not_finish_held_action() -> void:
	var state := _make_state()
	if state == null:
		return
	var signals := _watch(state)
	if signals == null:
		return
	if not _require_method(state, &"is_held"):
		return
	assert_bool(bool(state.call(&"start", &"throw"))).is_true()
	state.call(&"update", 60.0)
	assert_bool(bool(state.call(&"is_busy"))) \
		.override_failure_message("удержание не кончается таймером — сколько ни держи").is_true()
	assert_bool(bool(state.call(&"is_held"))).is_true()
	assert_int(signals.count("finished")) \
		.override_failure_message("update() удерживаемого действия не испускает finished").is_equal(0)


func test_release_finishes_held_action_once() -> void:
	var state := _make_state()
	if state == null:
		return
	var signals := _watch(state)
	if signals == null:
		return
	if not _require_method(state, &"is_held"):
		return
	if not _require_method(state, &"release"):
		return
	assert_bool(bool(state.call(&"start", &"throw"))).is_true()
	assert_bool(bool(state.call(&"release"))) \
		.override_failure_message("К3: release() отпускает удерживаемое действие — true").is_true()
	assert_int(signals.count("finished")).is_equal(1)
	assert_array(signals.args("finished")).override_failure_message("finished(&\"throw\") — момент броска") \
		.is_equal([&"throw"])
	assert_bool(bool(state.call(&"is_busy"))).is_false()
	assert_bool(bool(state.call(&"is_held"))) \
		.override_failure_message("после отпускания удерживаемого действия нет").is_false()
	assert_bool(bool(state.call(&"release"))) \
		.override_failure_message("повторное release() без удержания — false") \
		.is_false()
	assert_int(signals.count("finished")) \
		.override_failure_message("повторное release() не испускает finished").is_equal(1)


func test_release_does_not_interrupt_put_down() -> void:
	var state := _make_state()
	if state == null:
		return
	var signals := _watch(state)
	if signals == null:
		return
	if not _require_method(state, &"release"):
		return
	assert_bool(bool(state.call(&"start", &"put_down"))).is_true()
	assert_bool(bool(state.call(&"release"))) \
		.override_failure_message("удержание не рвёт чужое действие: release() во время «положить» — false") \
		.is_false()
	assert_bool(bool(state.call(&"is_busy"))) \
		.override_failure_message("«положить» продолжается после чужого release()").is_true()
	assert_str(String(state.call(&"current"))).is_equal("put_down")
	assert_int(signals.count("finished")).is_equal(0)
	state.call(&"update", TEST_PUT_DOWN_SECONDS)
	assert_bool(bool(state.call(&"is_busy"))) \
		.override_failure_message("«положить» доиграло до конца").is_false()
	assert_int(signals.count("finished")).is_equal(1)
	assert_array(signals.args("finished")).is_equal([&"put_down"])


func test_cancel_of_held_action_emits_cancelled_without_finished() -> void:
	var reasons := _cancel_reasons()
	if reasons.is_empty():
		return
	var reason := _reason(reasons, "MOVE")
	var state := _make_state()
	if state == null:
		return
	var signals := _watch(state)
	if signals == null:
		return
	if not _require_method(state, &"is_held"):
		return
	if not _require_method(state, &"release"):
		return
	assert_bool(bool(state.call(&"start", &"throw"))).is_true()
	assert_bool(bool(state.call(&"cancel", reason))) \
		.override_failure_message("К6: cancel(MOVE) удерживаемого — отмена").is_true()
	assert_int(signals.count("cancelled")).is_equal(1)
	assert_array(signals.args("cancelled")).override_failure_message("cancelled(id, reason)") \
		.is_equal([&"throw", reason])
	assert_int(signals.count("finished")) \
		.override_failure_message("отмена прицела — без эффекта: finished не испускается").is_equal(0)
	assert_bool(bool(state.call(&"is_busy"))).is_false()
	assert_bool(bool(state.call(&"is_held"))).is_false()
	assert_bool(bool(state.call(&"release"))) \
		.override_failure_message("после отмены отпускать нечего — release() false") \
		.is_false()
	assert_int(signals.count("finished")).is_equal(0)


func test_start_throw_rejected_when_busy() -> void:
	var state := _make_state()
	if state == null:
		return
	var signals := _watch(state)
	if signals == null:
		return
	if not _require_method(state, &"is_held"):
		return
	assert_bool(bool(state.call(&"start", &"put_down"))).is_true()
	assert_bool(bool(state.call(&"start", &"throw"))) \
		.override_failure_message("К2: занятая машина не начинает второй прицел") \
		.is_false()
	assert_int(signals.count("started")) \
		.override_failure_message("второй started не испускается").is_equal(1)
	assert_str(String(state.call(&"current"))).is_equal("put_down")
	assert_bool(bool(state.call(&"is_held"))) \
		.override_failure_message("«положить» не становится удерживаемым").is_false()


# --- Помощники -----------------------------------------------------------------


func _make_state() -> RefCounted:
	var config_script := _load_script(ACTION_CONFIG_PATH)
	assert_object(config_script) \
		.override_failure_message("нет %s: слой «Данные» плана DIA-58 ещё не реализован" % ACTION_CONFIG_PATH) \
		.is_not_null()
	if config_script == null:
		return null
	var state_script := _load_script(ACTION_STATE_PATH)
	assert_object(state_script) \
		.override_failure_message("нет %s: слой «Логика» плана DIA-58 ещё не реализован" % ACTION_STATE_PATH) \
		.is_not_null()
	if state_script == null:
		return null
	var config: RefCounted = config_script.new() as RefCounted
	config.set(&"put_down_seconds", TEST_PUT_DOWN_SECONDS)
	config.set(&"pick_up_seconds", TEST_PICK_UP_SECONDS)
	config.set(&"block_other_actions", true)
	var state: RefCounted = state_script.new(config) as RefCounted
	assert_object(state) \
		.override_failure_message("ActionState.new(ActionConfig) (plan.md)").is_not_null()
	return state


func _watch(state: RefCounted) -> SignalLog:
	for signal_name: String in ["started", "finished", "cancelled"]:
		assert_bool(state.has_signal(signal_name)) \
			.override_failure_message("у ActionState нет сигнала %s (plan.md)" % signal_name).is_true()
		if not state.has_signal(signal_name):
			return null
	return SignalLog.watch(state)


func _snapshot(state: RefCounted) -> RefCounted:
	var snapshot: Variant = state.call(&"snapshot")
	assert_object(snapshot) \
		.override_failure_message("ActionState.snapshot() -> ActionSnapshot (plan.md)").is_not_null()
	return snapshot as RefCounted


func _cancel_reasons() -> Dictionary:
	var state_script := _load_script(ACTION_STATE_PATH)
	assert_object(state_script) \
		.override_failure_message("нет %s: enum CancelReason (plan.md)" % ACTION_STATE_PATH).is_not_null()
	if state_script == null:
		return {}
	var constants: Dictionary = state_script.get_script_constant_map()
	var reasons: Variant = constants.get("CancelReason", null)
	assert_bool(reasons is Dictionary) \
		.override_failure_message("у ActionState нет enum CancelReason (plan.md)").is_true()
	if not (reasons is Dictionary):
		return {}
	return reasons as Dictionary


func _reason(reasons: Dictionary, name: String) -> int:
	assert_bool(reasons.has(name)) \
		.override_failure_message("в CancelReason нет %s" % name).is_true()
	return int(reasons.get(name, -1))


func _require_method(object: Object, method: StringName) -> bool:
	assert_bool(object.has_method(method)) \
		.override_failure_message("у ActionState нет %s: удержание DIA-60 ещё не реализовано (plan.md, «Машина действий: удержание»)" % method) \
		.is_true()
	return object.has_method(method)


func _load_script(path: String) -> GDScript:
	if not FileAccess.file_exists(path):
		return null
	return load(path) as GDScript
