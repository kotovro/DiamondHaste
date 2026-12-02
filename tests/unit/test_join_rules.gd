extends GdUnitTestSuite
## Правила допуска в сессию (DIA-11, T-27): версия, места, законченная игра.

## Матрица «версия × игроки × сессия открыта» (coverage-analysis, Фаза 1): все комбинации
## с ожидаемым отказом. Порядок проверок задан явно: версия → финал → места.
const CHECK_CASES: Array = [
	# [protocol, peers, session_open, ожидаемый отказ]
	[Network.PROTOCOL_VERSION, 0, true, JoinRules.Refusal.NONE],
	[Network.PROTOCOL_VERSION, 1, true, JoinRules.Refusal.NONE],
	[Network.PROTOCOL_VERSION, Network.MAX_PLAYERS, true, JoinRules.Refusal.FULL],
	[Network.PROTOCOL_VERSION, Network.MAX_PLAYERS + 1, true, JoinRules.Refusal.FULL],
	[Network.PROTOCOL_VERSION, 0, false, JoinRules.Refusal.FINISHED],
	[Network.PROTOCOL_VERSION, 1, false, JoinRules.Refusal.FINISHED],
	[Network.PROTOCOL_VERSION, Network.MAX_PLAYERS, false, JoinRules.Refusal.FINISHED],
	# Старая сборка: отказ про версию в любой фазе и при любом числе игроков.
	[Network.PROTOCOL_VERSION - 1, 0, true, JoinRules.Refusal.VERSION],
	[Network.PROTOCOL_VERSION - 1, 1, true, JoinRules.Refusal.VERSION],
	[Network.PROTOCOL_VERSION - 1, Network.MAX_PLAYERS, false, JoinRules.Refusal.VERSION],
	[0, Network.MAX_PLAYERS, true, JoinRules.Refusal.VERSION],
	# Новая сборка тоже несовместима: протокол сравнивается на равенство.
	[Network.PROTOCOL_VERSION + 1, 1, true, JoinRules.Refusal.VERSION],
]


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


func test_check_matrix() -> void:
	for row: Array in CHECK_CASES:
		var protocol: int = row[0]
		var peers: int = row[1]
		var session_open: bool = row[2]
		var expected: int = row[3]
		assert_int(JoinRules.check(protocol, peers, session_open)).override_failure_message(
			"protocol=%d, peers=%d, open=%s" % [protocol, peers, session_open]) \
			.is_equal(expected)


func test_any_refusal_has_a_localization_key_except_none() -> void:
	for refusal: int in JoinRules.Refusal.values():
		var key := String(JoinRules.refusal_key(refusal))
		if refusal == JoinRules.Refusal.NONE:
			assert_str(key).override_failure_message("NONE — не отказ, ключа нет").is_equal("")
		else:
			assert_bool(key.begins_with("ui.join.refused_")).override_failure_message(
				"отказ %d должен иметь ключ ui.join.refused_*" % refusal).is_true()
