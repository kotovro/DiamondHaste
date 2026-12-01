extends GdUnitTestSuite
## Машина состояний сессии (DIA-11): переходы game-flow.md §2 без узлов и сети.

var flow: SessionFlow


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


func _go_to_game_as_host() -> void:
	flow.handle(SessionFlow.Event.HOST_PRESSED)
	flow.handle(SessionFlow.Event.SLOT_CHOSEN, "cp_1")
	flow.handle(SessionFlow.Event.HOSTED)
