extends GdUnitTestSuite
## Вход в сессию по сети (DIA-11, game-flow.md §5): допуск второго, отказ по версии и «мест нет».
## Авторизация идёт до peer_connected, поэтому отклонённый не получает событий подключения (К5).

const PORT_JOIN := 24711
const PORT_VERSION := 24712
const PORT_FULL := 24713

var _pair: NetPair
var _extra_networks: Array[Node] = []


func before_test() -> void:
	_pair = NetPair.make(self)


func after_test() -> void:
	for network: Node in _extra_networks:
		if is_instance_valid(network):
			network.close()
	_extra_networks.clear()
	_pair.close_all()


func test_second_player_joins() -> void:
	var joined: Array[bool] = []
	var host_peers: Array[int] = []
	_pair.client_network.joined.connect(func() -> void: joined.append(true))
	_pair.host_network.peer_joined.connect(func(id: int) -> void: host_peers.append(id))
	assert_int(_pair.host_network.host(PORT_JOIN)).is_equal(OK)
	assert_int(_pair.client_network.join("127.0.0.1", PORT_JOIN)).is_equal(OK)
	var ok := await NetPair.wait_until(self, func() -> bool:
		return not joined.is_empty() and not host_peers.is_empty())
	assert_bool(ok).override_failure_message("второй игрок должен пройти авторизацию и войти").is_true()
	assert_int(_pair.host_network.multiplayer.get_peers().size()).is_equal(1)


func test_other_version_is_refused() -> void:
	var reasons: Array[int] = []
	_pair.client_network.session_ended.connect(func(reason: int) -> void: reasons.append(reason))
	var host_peers: Array[int] = []
	_pair.host_network.peer_joined.connect(func(id: int) -> void: host_peers.append(id))
	assert_int(_pair.host_network.host(PORT_VERSION)).is_equal(OK)
	assert_int(_pair.client_network.join("127.0.0.1", PORT_VERSION,
			Network.PROTOCOL_VERSION + 1)).is_equal(OK)
	var ok := await NetPair.wait_until(self, func() -> bool: return not reasons.is_empty())
	assert_bool(ok).override_failure_message("клиент должен получить отказ").is_true()
	assert_int(reasons[0]).override_failure_message("отказ должен быть про версию") \
		.is_equal(Network.EndReason.REFUSED_VERSION)
	assert_array(host_peers).override_failure_message("отклонённый не должен стать пиром").is_empty()
	assert_int(_pair.host_network.multiplayer.get_peers().size()).is_equal(0)


func test_third_player_is_refused_as_full() -> void:
	var third := NetPair.add_player(self, "NetPairThird")
	_extra_networks.append(third)
	var joined: Array[bool] = []
	_pair.client_network.joined.connect(func() -> void: joined.append(true))
	assert_int(_pair.host_network.host(PORT_FULL)).is_equal(OK)
	assert_int(_pair.client_network.join("127.0.0.1", PORT_FULL)).is_equal(OK)
	var joined_ok := await NetPair.wait_until(self, func() -> bool: return not joined.is_empty())
	assert_bool(joined_ok).override_failure_message("подготовка: второй игрок вошёл").is_true()

	var reasons: Array[int] = []
	third.session_ended.connect(func(reason: int) -> void: reasons.append(reason))
	assert_int(third.join("127.0.0.1", PORT_FULL)).is_equal(OK)
	var refused := await NetPair.wait_until(self, func() -> bool: return not reasons.is_empty())
	assert_bool(refused).override_failure_message("третий должен получить отказ").is_true()
	assert_int(reasons[0]).override_failure_message("отказ «мест нет», а не «связь потеряна»") \
		.is_equal(Network.EndReason.REFUSED_FULL)
	assert_int(_pair.host_network.multiplayer.get_peers().size()).is_equal(1)
