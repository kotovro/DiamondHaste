extends GdUnitTestSuite
## Узел Session (DIA-11): логика сессии без сцены и без транспорта — Network подменён фейком.

var session: Session
var network: FakeNetwork
var level: Node3D
var spawns: Array[int] = []
var notices: Array = []
var returned: Array[bool] = []


func before_test() -> void:
	network = auto_free(FakeNetwork.new())
	add_child(network)
	session = auto_free(Session.new())
	add_child(session)
	level = auto_free(Node3D.new())
	add_child(level)
	level.process_mode = Node.PROCESS_MODE_INHERIT
	session.player_spawn_requested.connect(func(id: int) -> void: spawns.append(id))
	session.notice_requested.connect(func(key: StringName, args: Array) -> void: notices.append(key))
	session.return_to_menu_requested.connect(func() -> void: returned.append(true))


func test_host_enters_game_and_enables_level() -> void:
	session.bind_network(network)
	session.bind_level(level)
	session.host(1234)
	assert_int(session.state()).is_equal(SessionFlow.State.IN_GAME)
	assert_int(level.process_mode).override_failure_message("уровень включается в игре").is_equal(Node.PROCESS_MODE_INHERIT)
	assert_array(spawns).override_failure_message("хост спавнит своего персонажа").contains([1])


func test_host_failure_keeps_menu_and_shows_notice() -> void:
	network.host_error = ERR_CANT_CREATE
	session.bind_network(network)
	session.host(1234)
	assert_int(session.state()).is_equal(SessionFlow.State.MAIN_MENU)
	assert_array(notices).override_failure_message("меню показывает причину отказа").contains([&"ui.menu.error.host"])


func test_join_waits_for_session_start() -> void:
	session.bind_network(network)
	session.bind_level(level)
	session.join("127.0.0.1", 1234)
	assert_int(session.state()).is_equal(SessionFlow.State.CONNECTING)
	network.simulate_joined()
	assert_int(session.state()).is_equal(SessionFlow.State.START_WAIT)
	assert_int(level.process_mode).override_failure_message("мир у клиента живой до выбора").is_equal(Node.PROCESS_MODE_INHERIT)
	session._apply_session_started("")
	assert_int(session.state()).is_equal(SessionFlow.State.IN_GAME)


func test_refusal_shows_localized_key() -> void:
	session.bind_network(network)
	session.join("127.0.0.1", 1234)
	network.simulate_session_ended(Network.EndReason.REFUSED_FULL)
	assert_int(session.state()).override_failure_message("отказ не выкидывает из CONNECTING").is_equal(SessionFlow.State.CONNECTING)
	assert_array(notices).contains([&"ui.join.refused_full"])


func test_connection_lost_returns_to_menu() -> void:
	session.bind_network(network)
	session.bind_level(level)
	session.host(1234)
	network.simulate_session_ended(Network.EndReason.CONNECTION_LOST)
	assert_int(session.state()).is_equal(SessionFlow.State.MAIN_MENU)
	assert_array(returned).override_failure_message("Main должен перезагрузить сцену").is_not_empty()


func test_help_opens_and_closes() -> void:
	session.open_help()
	assert_int(session.state()).is_equal(SessionFlow.State.HELP)
	session.close_help()
	assert_int(session.state()).is_equal(SessionFlow.State.MAIN_MENU)


func test_quit_confirm_needs_partner_for_host() -> void:
	session.bind_network(network)
	session.host(1234)
	network.simulate_peer_joined(2)
	assert_bool(session.needs_quit_confirm()) \
		.override_failure_message("напарник ещё выбирает — подтверждение не нужно").is_false()
	session._apply_session_started("")
	assert_bool(session.needs_quit_confirm()) \
		.override_failure_message("хост с напарником в игре подтверждает выход").is_true()


func test_peer_left_resets_partner_and_removes_player() -> void:
	var removed: Array[int] = []
	session.player_remove_requested.connect(func(id: int) -> void: removed.append(id))
	session.bind_network(network)
	session.host(1234)
	network.simulate_peer_joined(2)
	session._apply_session_started("")
	network.simulate_peer_left(2)
	assert_int(session.partner).is_equal(Session.PartnerState.NONE)
	assert_array(removed).contains([2])
