extends GdUnitTestSuite
## Правила уровня (DIA-12): линейная цепочка чекпоинтов, тревога, финал. Без узлов и сети.

const FINALE := 2

var flow: LevelFlow

## Таблицы «состояние × операция» (coverage-analysis, Фаза 1): каждая операция проверяется
## из всех четырёх состояний, ожидаемый результат задан явно, а не выводится из кода.
const START_CASES: Array = [
	# [состояние до, индекс, допустимо, состояние после, current после]
	[LevelFlow.State.IDLE, 0, true, LevelFlow.State.ACTIVE, 0],
	[LevelFlow.State.IDLE, 2, true, LevelFlow.State.ACTIVE, 2],
	[LevelFlow.State.ACTIVE, 1, true, LevelFlow.State.ACTIVE, 1],
	[LevelFlow.State.ALARM, 0, true, LevelFlow.State.ACTIVE, 0],
	[LevelFlow.State.FINISHED, 0, false, LevelFlow.State.FINISHED, 0],
	[LevelFlow.State.IDLE, -1, false, LevelFlow.State.IDLE, 0],
	[LevelFlow.State.ACTIVE, -1, false, LevelFlow.State.ACTIVE, 0],
	[LevelFlow.State.ALARM, -1, false, LevelFlow.State.ALARM, 0],
]

const BEGIN_ALARM_CASES: Array = [
	# [состояние до, допустимо, состояние после]
	[LevelFlow.State.IDLE, false, LevelFlow.State.IDLE],
	[LevelFlow.State.ACTIVE, true, LevelFlow.State.ALARM],
	[LevelFlow.State.ALARM, false, LevelFlow.State.ALARM],
	[LevelFlow.State.FINISHED, false, LevelFlow.State.FINISHED],
]

const FINISH_ALARM_CASES: Array = [
	[LevelFlow.State.IDLE, false, LevelFlow.State.IDLE],
	[LevelFlow.State.ACTIVE, false, LevelFlow.State.ACTIVE],
	[LevelFlow.State.ALARM, true, LevelFlow.State.ACTIVE],
	[LevelFlow.State.FINISHED, false, LevelFlow.State.FINISHED],
]

const REACH_CASES: Array = [
	# [состояние до, индекс, допустимо, состояние после, current после]; current до = 0
	[LevelFlow.State.IDLE, 1, false, LevelFlow.State.IDLE, 0],
	[LevelFlow.State.ACTIVE, 0, false, LevelFlow.State.ACTIVE, 0],
	[LevelFlow.State.ACTIVE, 1, true, LevelFlow.State.ACTIVE, 1],
	[LevelFlow.State.ACTIVE, 2, false, LevelFlow.State.ACTIVE, 0],
	[LevelFlow.State.ACTIVE, 3, false, LevelFlow.State.ACTIVE, 0],
	[LevelFlow.State.ALARM, 1, false, LevelFlow.State.ALARM, 0],
	[LevelFlow.State.FINISHED, 1, false, LevelFlow.State.FINISHED, 0],
]


func before_test() -> void:
	flow = LevelFlow.new(FINALE)


func test_starts_idle() -> void:
	assert_int(flow.state).is_equal(LevelFlow.State.IDLE)
	assert_int(flow.current).is_equal(0)
	assert_int(flow.finale_index).is_equal(FINALE)


func test_start_activates_level() -> void:
	assert_bool(flow.start(0)).is_true()
	assert_bool(flow.is_active()).is_true()
	assert_int(flow.current).is_equal(0)


func test_start_negative_index_is_rejected() -> void:
	assert_bool(flow.start(-1)).is_false()
	assert_int(flow.state).is_equal(LevelFlow.State.IDLE)


func test_only_next_checkpoint_can_be_reached() -> void:
	flow.start(0)
	assert_bool(flow.can_reach(1)).is_true()
	assert_bool(flow.can_reach(2)).is_false()
	assert_bool(flow.reach(2)).override_failure_message("пропустить чекпоинт нельзя").is_false()
	assert_int(flow.current).is_equal(0)


func test_reach_advances_and_finale_finishes() -> void:
	flow.start(0)
	assert_bool(flow.reach(1)).is_true()
	assert_int(flow.current).is_equal(1)
	assert_bool(flow.is_finished()).is_false()
	assert_bool(flow.reach(2)).is_true()
	assert_bool(flow.is_finished()).override_failure_message("финальный чекпоинт завершает уровень").is_true()


func test_checkpoint_is_not_accepted_in_alarm() -> void:
	flow.start(0)
	flow.begin_alarm(SectionReset.Cause.PLAYER_CAUGHT, 2)
	assert_bool(flow.reach(1)).override_failure_message("в тревоге чекпоинт не засчитывается (К15)").is_false()
	assert_int(flow.current).is_equal(0)


func test_alarm_keeps_cause_and_actor() -> void:
	flow.start(0)
	assert_bool(flow.begin_alarm(SectionReset.Cause.DIAMOND_DESTROYED, 0)).is_true()
	assert_bool(flow.is_alarm()).is_true()
	assert_int(flow.cause()).is_equal(SectionReset.Cause.DIAMOND_DESTROYED)
	assert_int(flow.actor_id()).is_equal(0)


func test_second_alarm_in_alarm_is_ignored() -> void:
	flow.start(0)
	flow.begin_alarm(SectionReset.Cause.PLAYER_CAUGHT, 2)
	assert_bool(flow.begin_alarm(SectionReset.Cause.DIAMOND_TOUCHED, 1)) \
		.override_failure_message("в тревоге новые причины отбрасываются (T-17)").is_false()
	assert_int(flow.cause()).is_equal(SectionReset.Cause.PLAYER_CAUGHT)


func test_finish_alarm_returns_to_same_checkpoint() -> void:
	flow.start(0)
	flow.reach(1)
	flow.begin_alarm(SectionReset.Cause.PLAYER_CAUGHT, 1)
	assert_bool(flow.finish_alarm()).is_true()
	assert_bool(flow.is_active()).is_true()
	assert_int(flow.current).is_equal(1)


func test_finish_alarm_without_alarm_is_rejected() -> void:
	flow.start(0)
	assert_bool(flow.finish_alarm()).is_false()


func test_start_clears_alarm() -> void:
	flow.start(0)
	flow.begin_alarm(SectionReset.Cause.PLAYER_CAUGHT, 1)
	assert_bool(flow.start(2)).override_failure_message("выбор чекпоинта снимает тревогу").is_true()
	assert_bool(flow.is_active()).is_true()
	assert_int(flow.current).is_equal(2)


func test_finished_level_ignores_start() -> void:
	flow.start(0)
	flow.reach(1)
	flow.reach(2)
	assert_bool(flow.start(0)).is_false()
	assert_bool(flow.reach(2)).is_false()
	assert_bool(flow.is_finished()).is_true()


func test_single_checkpoint_level_finishes_immediately_on_reach() -> void:
	var single := LevelFlow.new(0)
	single.start(0)
	assert_bool(single.is_last()).is_true()
	assert_bool(single.reach(1)).is_true()
	assert_bool(single.is_finished()).is_true()


func test_start_matrix() -> void:
	for row: Array in START_CASES:
		var one := _at_level(row[0])
		var allowed: bool = one.start(row[1])
		var name := "start(%d) из %s" % [row[1], _state_name(row[0])]
		assert_bool(allowed).override_failure_message("%s: допустимость" % name).is_equal(row[2])
		assert_int(one.state).override_failure_message(
			"%s: состояние" % name).is_equal(row[3])
		assert_int(one.current).override_failure_message("%s: current" % name).is_equal(row[4])


func test_begin_alarm_matrix() -> void:
	for row: Array in BEGIN_ALARM_CASES:
		var one := _at_level(row[0])
		var allowed := one.begin_alarm(SectionReset.Cause.DIAMOND_DESTROYED, 1)
		var name := "begin_alarm из %s" % _state_name(row[0])
		assert_bool(allowed).override_failure_message("%s: допустимость" % name).is_equal(row[1])
		assert_int(one.state).override_failure_message("%s: состояние" % name).is_equal(row[2])
		if allowed:
			assert_int(one.cause()).override_failure_message("%s: причина" % name) \
				.is_equal(SectionReset.Cause.DIAMOND_DESTROYED)
			assert_int(one.actor_id()).override_failure_message("%s: виновник" % name).is_equal(1)


func test_finish_alarm_matrix() -> void:
	for row: Array in FINISH_ALARM_CASES:
		var one := _at_level(row[0])
		var allowed := one.finish_alarm()
		var name := "finish_alarm из %s" % _state_name(row[0])
		assert_bool(allowed).override_failure_message("%s: допустимость" % name).is_equal(row[1])
		assert_int(one.state).override_failure_message("%s: состояние" % name).is_equal(row[2])


func test_reach_matrix() -> void:
	for row: Array in REACH_CASES:
		var one := _at_level(row[0])
		var allowed := one.reach(row[1])
		var name := "reach(%d) из %s" % [row[1], _state_name(row[0])]
		assert_bool(allowed).override_failure_message("%s: допустимость" % name).is_equal(row[2])
		assert_int(one.state).override_failure_message("%s: состояние" % name).is_equal(row[3])
		assert_int(one.current).override_failure_message("%s: current" % name).is_equal(row[4])


func test_can_reach_agrees_with_reach() -> void:
	var one := LevelFlow.new(FINALE)
	one.start(0)
	for index: int in [-1, 0, 1, 2, 3]:
		assert_bool(one.can_reach(index)).override_failure_message(
			"can_reach(%d) — только следующий чекпоинт" % index).is_equal(index == 1)


func test_start_after_alarm_creates_fresh_reset() -> void:
	flow.start(0)
	flow.begin_alarm(SectionReset.Cause.DIAMOND_TOUCHED, 2)
	assert_bool(flow.start(1)).is_true()
	assert_bool(flow.reset.is_alarm()).override_failure_message(
		"старт с чекпоинта снимает тревогу сброса").is_false()
	assert_int(flow.reset.actor_id).override_failure_message(
		"виновник прошлой тревоги не переезжает в новый сброс").is_equal(0)
	assert_int(flow.actor_id()).is_equal(0)


func test_alarm_does_not_advance_checkpoint() -> void:
	flow.start(0)
	flow.begin_alarm(SectionReset.Cause.PLAYER_CAUGHT, 1)
	flow.finish_alarm()
	assert_int(flow.current).override_failure_message(
		"тревога возвращает в тот же чекпоинт").is_equal(0)
	assert_int(flow.cause()).is_equal(SectionReset.Cause.PLAYER_CAUGHT)


func test_finished_level_rejects_every_operation() -> void:
	flow.start(0)
	flow.reach(1)
	flow.reach(2)
	assert_bool(flow.is_finished()).is_true()
	assert_bool(flow.start(0)).override_failure_message("финал не откатывается старт-ом").is_false()
	assert_bool(flow.begin_alarm(SectionReset.Cause.PLAYER_CAUGHT, 1)).is_false()
	assert_bool(flow.finish_alarm()).is_false()
	assert_bool(flow.reach(3)).is_false()
	assert_int(flow.current).is_equal(2)


## Объект в нужном состоянии: current = 0, сброс в ACTIVE (как после обычного старта).
func _at_level(state: int) -> LevelFlow:
	var one := LevelFlow.new(FINALE)
	one.current = 0
	one.state = state
	return one


func _state_name(value: int) -> String:
	return str(LevelFlow.State.find_key(value))
