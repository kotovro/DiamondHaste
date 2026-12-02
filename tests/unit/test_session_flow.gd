extends GdUnitTestSuite
## Машина состояний сессии (DIA-11): переходы game-flow.md §2 без узлов и сети.

var flow: SessionFlow

## Таблица всех допустимых пар «состояние × событие» (coverage-analysis, Фаза 1).
## Формат: [состояние до, событие, состояние после]. Пар, которых здесь нет, машина обязана
## отвергать: `handle()` вернёт false и состояние останется прежним.
## QUIT_GAME стоит в меню: событие принимается, но состояние не меняется — оно уже меню.
const TRANSITIONS: Array = [
	[SessionFlow.State.MAIN_MENU, SessionFlow.Event.HOST_PRESSED, SessionFlow.State.SLOT_SELECT],
	[SessionFlow.State.MAIN_MENU, SessionFlow.Event.JOIN_PRESSED, SessionFlow.State.CONNECTING],
	[SessionFlow.State.MAIN_MENU, SessionFlow.Event.HELP_PRESSED, SessionFlow.State.HELP],
	[SessionFlow.State.MAIN_MENU, SessionFlow.Event.QUIT_GAME, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.HELP, SessionFlow.Event.BACK, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.SLOT_SELECT, SessionFlow.Event.BACK, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.CONNECTING, SessionFlow.Event.BACK, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.SLOT_SELECT, SessionFlow.Event.SLOT_CHOSEN, SessionFlow.State.STARTING],
	[SessionFlow.State.STARTING, SessionFlow.Event.HOSTED, SessionFlow.State.IN_GAME],
	[SessionFlow.State.STARTING, SessionFlow.Event.HOST_FAILED, SessionFlow.State.SLOT_SELECT],
	[SessionFlow.State.CONNECTING, SessionFlow.Event.JOINED, SessionFlow.State.START_WAIT],
	[SessionFlow.State.CONNECTING, SessionFlow.Event.CONNECT_FAILED, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.START_WAIT, SessionFlow.Event.SESSION_STARTED, SessionFlow.State.IN_GAME],
	[SessionFlow.State.IN_GAME, SessionFlow.Event.FINALE, SessionFlow.State.RESULT],
	[SessionFlow.State.RESULT, SessionFlow.Event.MENU_PRESSED, SessionFlow.State.MAIN_MENU],
	# Выход в меню доступен из любого состояния, кроме самого меню (К1).
	[SessionFlow.State.HELP, SessionFlow.Event.QUIT_TO_MENU, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.SLOT_SELECT, SessionFlow.Event.QUIT_TO_MENU, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.STARTING, SessionFlow.Event.QUIT_TO_MENU, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.CONNECTING, SessionFlow.Event.QUIT_TO_MENU, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.START_WAIT, SessionFlow.Event.QUIT_TO_MENU, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.IN_GAME, SessionFlow.Event.QUIT_TO_MENU, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.RESULT, SessionFlow.Event.QUIT_TO_MENU, SessionFlow.State.MAIN_MENU],
	# Конец хоста и потеря связи: в меню из любой фазы, кроме меню и экрана итога (К62).
	[SessionFlow.State.HELP, SessionFlow.Event.HOST_ENDED, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.SLOT_SELECT, SessionFlow.Event.HOST_ENDED, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.STARTING, SessionFlow.Event.HOST_ENDED, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.CONNECTING, SessionFlow.Event.HOST_ENDED, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.START_WAIT, SessionFlow.Event.HOST_ENDED, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.IN_GAME, SessionFlow.Event.HOST_ENDED, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.HELP, SessionFlow.Event.CONNECTION_LOST, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.SLOT_SELECT, SessionFlow.Event.CONNECTION_LOST, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.STARTING, SessionFlow.Event.CONNECTION_LOST, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.CONNECTING, SessionFlow.Event.CONNECTION_LOST, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.START_WAIT, SessionFlow.Event.CONNECTION_LOST, SessionFlow.State.MAIN_MENU],
	[SessionFlow.State.IN_GAME, SessionFlow.Event.CONNECTION_LOST, SessionFlow.State.MAIN_MENU],
]

## События, которые несут данные (start_id, текст отказа); остальные payload не трогают.
const DATA_EVENTS := {
	SessionFlow.Event.SLOT_CHOSEN: SessionFlow.State.SLOT_SELECT,
	SessionFlow.Event.SESSION_STARTED: SessionFlow.State.START_WAIT,
	SessionFlow.Event.HOST_FAILED: SessionFlow.State.STARTING,
	SessionFlow.Event.CONNECT_FAILED: SessionFlow.State.CONNECTING,
}


func before_test() -> void:
	flow = SessionFlow.new()


func test_starts_in_main_menu() -> void:
	assert_int(flow.state).is_equal(SessionFlow.State.MAIN_MENU)


func test_host_path_reaches_game() -> void:
	assert_bool(flow.handle(SessionFlow.Event.HOST_PRESSED)).is_true()
	assert_int(flow.state).is_equal(SessionFlow.State.SLOT_SELECT)
	assert_bool(flow.handle(SessionFlow.Event.SLOT_CHOSEN, "cp_1")).is_true()
	assert_str(flow.payload).is_equal("cp_1")
	assert_int(flow.state).is_equal(SessionFlow.State.STARTING)
	assert_bool(flow.handle(SessionFlow.Event.HOSTED)).is_true()
	assert_int(flow.state).is_equal(SessionFlow.State.IN_GAME)


func test_join_path_reaches_game() -> void:
	assert_bool(flow.handle(SessionFlow.Event.JOIN_PRESSED)).is_true()
	assert_int(flow.state).is_equal(SessionFlow.State.CONNECTING)
	assert_bool(flow.handle(SessionFlow.Event.JOINED)).is_true()
	assert_int(flow.state).is_equal(SessionFlow.State.START_WAIT)
	assert_bool(flow.handle(SessionFlow.Event.SESSION_STARTED, "cp_2")).is_true()
	assert_int(flow.state).is_equal(SessionFlow.State.IN_GAME)
	assert_str(flow.payload).is_equal("cp_2")


func test_help_goes_back_to_menu() -> void:
	assert_bool(flow.handle(SessionFlow.Event.HELP_PRESSED)).is_true()
	assert_int(flow.state).is_equal(SessionFlow.State.HELP)
	assert_bool(flow.handle(SessionFlow.Event.BACK)).is_true()
	assert_int(flow.state).is_equal(SessionFlow.State.MAIN_MENU)


func test_host_failure_returns_to_slot_select() -> void:
	flow.handle(SessionFlow.Event.HOST_PRESSED)
	flow.handle(SessionFlow.Event.SLOT_CHOSEN, "cp_1")
	assert_bool(flow.handle(SessionFlow.Event.HOST_FAILED, "порт занят")).is_true()
	assert_int(flow.state).is_equal(SessionFlow.State.SLOT_SELECT)
	assert_str(flow.payload).is_equal("порт занят")


func test_connect_failure_returns_to_menu_with_message() -> void:
	flow.handle(SessionFlow.Event.JOIN_PRESSED)
	assert_bool(flow.handle(SessionFlow.Event.CONNECT_FAILED, "нет связи")).is_true()
	assert_int(flow.state).override_failure_message("ошибка подключения видна в меню") \
		.is_equal(SessionFlow.State.MAIN_MENU)
	assert_str(flow.payload).is_equal("нет связи")


func test_finale_reaches_result_and_menu_returns() -> void:
	_go_to_game_as_host()
	assert_bool(flow.handle(SessionFlow.Event.FINALE)).is_true()
	assert_int(flow.state).is_equal(SessionFlow.State.RESULT)
	assert_bool(flow.handle(SessionFlow.Event.MENU_PRESSED)).is_true()
	assert_int(flow.state).is_equal(SessionFlow.State.MAIN_MENU)


func test_result_ignores_host_ended_and_connection_lost() -> void:
	_go_to_game_as_host()
	flow.handle(SessionFlow.Event.FINALE)
	assert_bool(flow.handle(SessionFlow.Event.HOST_ENDED)) \
		.override_failure_message("экран итога не меняется от потери связи").is_false()
	assert_bool(flow.handle(SessionFlow.Event.CONNECTION_LOST)).is_false()
	assert_int(flow.state).is_equal(SessionFlow.State.RESULT)


func test_every_state_can_quit_to_menu_except_menu() -> void:
	var states: Array[int] = [
		SessionFlow.State.HELP,
		SessionFlow.State.SLOT_SELECT,
		SessionFlow.State.STARTING,
		SessionFlow.State.CONNECTING,
		SessionFlow.State.START_WAIT,
		SessionFlow.State.IN_GAME,
		SessionFlow.State.RESULT,
	]
	for state: int in states:
		flow.state = state
		assert_bool(flow.can_quit_to_menu()).override_failure_message("выход из %d" % state).is_true()
		assert_bool(flow.handle(SessionFlow.Event.QUIT_TO_MENU)) \
			.override_failure_message("QUIT_TO_MENU из %d" % state).is_true()
		assert_int(flow.state).is_equal(SessionFlow.State.MAIN_MENU)
	flow.state = SessionFlow.State.MAIN_MENU
	assert_bool(flow.can_quit_to_menu()).is_false()
	assert_bool(flow.handle(SessionFlow.Event.QUIT_TO_MENU)).is_false()


func test_invalid_event_keeps_state() -> void:
	assert_bool(flow.handle(SessionFlow.Event.HOSTED)).is_false()
	assert_int(flow.state).is_equal(SessionFlow.State.MAIN_MENU)
	flow.handle(SessionFlow.Event.HOST_PRESSED)
	assert_bool(flow.handle(SessionFlow.Event.JOINED)).is_false()
	assert_int(flow.state).is_equal(SessionFlow.State.SLOT_SELECT)


func test_quit_confirm_only_for_host_with_partner_in_game() -> void:
	_go_to_game_as_host()
	assert_bool(flow.needs_quit_confirm(true, true)).is_true()
	assert_bool(flow.needs_quit_confirm(true, false)).is_false()
	assert_bool(flow.needs_quit_confirm(false, true)).is_false()
	flow.state = SessionFlow.State.START_WAIT
	assert_bool(flow.needs_quit_confirm(true, true)).is_true()
	flow.state = SessionFlow.State.MAIN_MENU
	assert_bool(flow.needs_quit_confirm(true, true)).is_false()


func test_level_enabled_in_game_start_wait_and_result() -> void:
	assert_bool(flow.is_level_enabled()).is_false()
	flow.state = SessionFlow.State.START_WAIT
	assert_bool(flow.is_level_enabled()).is_true()
	flow.state = SessionFlow.State.IN_GAME
	assert_bool(flow.is_level_enabled()).is_true()
	flow.state = SessionFlow.State.RESULT
	assert_bool(flow.is_level_enabled()).override_failure_message(
		"на итоге мир жив: камера свободна, управление заблокировано").is_true()
	flow.state = SessionFlow.State.MAIN_MENU
	assert_bool(flow.is_level_enabled()).is_false()


func test_transition_table_has_no_duplicate_pairs() -> void:
	var seen := {}
	for row: Array in TRANSITIONS:
		var state: int = row[0]
		var event: int = row[1]
		var key := _key(state, event)
		assert_bool(seen.has(key)).override_failure_message(
			"дубль строки %s" % _pair_name(state, event)).is_false()
		seen[key] = true
	assert_int(seen.size()).override_failure_message(
		"таблица без повторов описывает все допустимые переходы").is_equal(TRANSITIONS.size())


func test_every_state_event_pair_matches_table() -> void:
	var expected := {}
	for row: Array in TRANSITIONS:
		expected[_key(row[0], row[1])] = row[2]
	var pairs := 0
	for state: int in SessionFlow.State.values():
		for event: int in SessionFlow.Event.values():
			var one := SessionFlow.new()
			one.state = state
			var allowed := one.handle(event)
			var name := _pair_name(state, event)
			var key := _key(state, event)
			if expected.has(key):
				var next: int = expected[key]
				assert_bool(allowed).override_failure_message(
					"%s: переход должен быть разрешён" % name).is_true()
				assert_int(one.state).override_failure_message(
					"%s: ожидалось %s" % [name, _state_name(next)]).is_equal(next)
			else:
				assert_bool(allowed).override_failure_message(
					"%s: переход должен быть отвергнут" % name).is_false()
				assert_int(one.state).override_failure_message(
					"%s: при отказе состояние не меняется" % name).is_equal(state)
			pairs += 1
	assert_int(pairs).override_failure_message("проверены все 8 состояний × 16 событий").is_equal(128)


func test_previous_state_updates_only_on_accepted_event() -> void:
	flow.handle(SessionFlow.Event.HOST_PRESSED)
	flow.handle(SessionFlow.Event.SLOT_CHOSEN, "cp_1")
	assert_int(flow.previous_state).is_equal(SessionFlow.State.SLOT_SELECT)
	assert_bool(flow.handle(SessionFlow.Event.FINALE)).override_failure_message(
		"из STARTING финала нет").is_false()
	assert_int(flow.previous_state).override_failure_message(
		"отвергнутое событие не двигает previous_state").is_equal(SessionFlow.State.SLOT_SELECT)


func test_payload_is_written_only_by_data_events() -> void:
	for event: int in SessionFlow.Event.values():
		var one := SessionFlow.new()
		one.payload = "старое"
		var name := _event_name(event)
		if DATA_EVENTS.has(event):
			one.state = DATA_EVENTS[event]
			assert_bool(one.handle(event, "новое")).override_failure_message(
				"%s принимает данные" % name).is_true()
			assert_str(one.payload).override_failure_message(
				"%s записывает данные в payload" % name).is_equal("новое")
		else:
			one.handle(event, "новое")
			assert_str(one.payload).override_failure_message(
				"%s не трогает payload" % name).is_equal("старое")


func _key(state: int, event: int) -> String:
	return "%d:%d" % [state, event]


func _pair_name(state: int, event: int) -> String:
	return "%s + %s" % [_state_name(state), _event_name(event)]


func _state_name(value: int) -> String:
	return str(SessionFlow.State.find_key(value))


func _event_name(value: int) -> String:
	return str(SessionFlow.Event.find_key(value))


func _go_to_game_as_host() -> void:
	flow.handle(SessionFlow.Event.HOST_PRESSED)
	flow.handle(SessionFlow.Event.SLOT_CHOSEN, "cp_1")
	flow.handle(SessionFlow.Event.HOSTED)
