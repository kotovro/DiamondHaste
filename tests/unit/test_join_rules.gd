extends GdUnitTestSuite
## Правила допуска в сессию (DIA-11, T-27): версия, места, законченная игра.


func test_second_player_is_allowed() -> void:
	assert_int(JoinRules.check(Network.PROTOCOL_VERSION, 1, true)).is_equal(JoinRules.Refusal.NONE)


func test_third_player_is_refused_as_full() -> void:
	assert_int(JoinRules.check(Network.PROTOCOL_VERSION, 2, true)).is_equal(JoinRules.Refusal.FULL)


func test_other_version_is_refused() -> void:
	var older := Network.PROTOCOL_VERSION - 1
	assert_int(JoinRules.check(older, 1, true)).is_equal(JoinRules.Refusal.VERSION)


func test_finished_session_is_refused() -> void:
	assert_int(JoinRules.check(Network.PROTOCOL_VERSION, 1, false)).is_equal(JoinRules.Refusal.FINISHED)


func test_version_is_checked_first() -> void:
	# Старую сборку не пускаем даже в полную законченную игру: отказ должен быть про версию.
	var older := Network.PROTOCOL_VERSION - 1
	assert_int(JoinRules.check(older, 2, false)).is_equal(JoinRules.Refusal.VERSION)


func test_refusal_keys_are_localization_keys() -> void:
	assert_str(String(JoinRules.refusal_key(JoinRules.Refusal.FULL))).is_equal("ui.join.refused_full")
	assert_str(String(JoinRules.refusal_key(JoinRules.Refusal.VERSION))).is_equal("ui.join.refused_version")
	assert_str(String(JoinRules.refusal_key(JoinRules.Refusal.FINISHED))).is_equal("ui.join.refused_finished")
	assert_str(String(JoinRules.refusal_key(JoinRules.Refusal.NONE))).is_equal("")


func test_end_reason_is_taken_once() -> void:
	Network.last_end_reason = Network.EndReason.HOST_ENDED
	assert_int(Network.take_end_reason()).is_equal(Network.EndReason.HOST_ENDED)
	assert_int(Network.take_end_reason()).is_equal(Network.EndReason.NONE)
