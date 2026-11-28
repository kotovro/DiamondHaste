extends GdUnitTestSuite
## Правила уровня (DIA-12): линейная цепочка чекпоинтов, тревога, финал. Без узлов и сети.

const FINALE := 2

var flow: LevelFlow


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
