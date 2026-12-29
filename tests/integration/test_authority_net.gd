extends GdUnitTestSuite
## Authority читает multiplayer того узла, где живёт: в одном процессе два корня NetPair
## со своими SceneMultiplayer дают хост и клиента одновременно.

const PORT := 24721

var _pair: NetPair


func before_test() -> void:
	_pair = NetPair.make(self)


func after_test() -> void:
	_pair.close_all()


func test_two_roots_have_different_roles() -> void:
	var joined: Array[bool] = []
	_pair.client_network.joined.connect(func() -> void: joined.append(true))
	assert_int(_pair.host_network.host(PORT)).is_equal(OK)
	assert_int(_pair.client_network.join("127.0.0.1", PORT)).is_equal(OK)
	var ok := await NetPair.wait_until(self, func() -> bool: return not joined.is_empty())
	assert_bool(ok).override_failure_message("подготовка: клиент подключился").is_true()
	var authority := Authority.new()
	assert_bool(authority.is_host(_pair.host_root)).override_failure_message(
		"хост — хост").is_true()
	assert_bool(authority.is_host(_pair.client_root)).override_failure_message(
		"клиент — не хост").is_false()
