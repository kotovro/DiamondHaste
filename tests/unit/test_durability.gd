extends GdUnitTestSuite

var durability: Durability
var signals: SignalLog


func before_test() -> void:
	durability = Durability.new(100.0, 3.5, 8.0)
	signals = SignalLog.watch(durability)


func test_starts_full() -> void:
	assert_float(durability.current).is_equal(100.0)
	assert_bool(durability.is_broken()).is_false()
	assert_float(durability.ratio()).is_equal_approx(1.0, 0.0001)


func test_weak_impact_deals_no_damage() -> void:
	assert_float(durability.apply_impact(3.5)).override_failure_message("удар ровно на пороге").is_equal(0.0)
	assert_float(durability.apply_impact(1.0)).is_equal(0.0)
	assert_float(durability.current).is_equal(100.0)
	assert_int(signals.count("changed")).is_equal(0)


func test_damage_grows_with_speed_above_threshold() -> void:
	var damage := durability.apply_impact(6.0)
	assert_float(damage).is_equal_approx((6.0 - 3.5) * 8.0, 0.0001)
	assert_float(durability.current).is_equal_approx(80.0, 0.0001)
	assert_int(signals.count("changed")).is_equal(1)
	assert_array(signals.args("changed")).is_equal([80.0, 100.0])


func test_damage_is_clamped_and_breaks_once() -> void:
	var damage := durability.apply_impact(100.0)
	assert_float(damage).override_failure_message("урон не больше остатка").is_equal_approx(100.0, 0.001)
	assert_float(durability.current).is_equal(0.0)
	assert_bool(durability.is_broken()).is_true()
	assert_int(signals.count("broken")).is_equal(1)


func test_no_damage_after_broken() -> void:
	durability.apply_impact(100.0)
	assert_float(durability.apply_impact(50.0)).is_equal(0.0)
	assert_int(signals.count("broken")).is_equal(1)


func test_destroy_breaks_immediately() -> void:
	durability.destroy()
	assert_bool(durability.is_broken()).is_true()
	durability.destroy()
	assert_int(signals.count("broken")).override_failure_message("повторное разрушение не испускает сигнал").is_equal(1)


func test_reset_restores_full_durability() -> void:
	durability.apply_impact(10.0)
	durability.reset()
	assert_float(durability.current).is_equal(100.0)
	assert_bool(durability.is_broken()).is_false()


func test_from_config_uses_config_values() -> void:
	var config := DurabilityConfig.new()
	config.max_durability = 40.0
	config.min_impact_speed = 1.0
	config.damage_per_speed = 2.0
	var d := Durability.from_config(config)
	assert_float(d.maximum).is_equal(40.0)
	assert_float(d.apply_impact(4.0)).is_equal_approx(6.0, 0.0001)

# --- Стадии (T-32, DIA-13) -------------------------------------------------------

func test_starts_intact() -> void:
	assert_int(durability.stage()).override_failure_message("полная прочность — INTACT").is_equal(Durability.Stage.INTACT)


func test_stage_changes_when_ratio_crosses_threshold() -> void:
	durability.apply_damage(durability.maximum * 0.5)
	assert_int(durability.stage()).is_equal(Durability.Stage.DAMAGED)
	durability.apply_damage(durability.maximum * 0.3)
	assert_int(durability.stage()).is_equal(Durability.Stage.CRITICAL)


func test_damage_emits_stage_once_per_transition() -> void:
	var logs := SignalLog.watch(durability)
	durability.apply_impact(durability.min_impact_speed + 6.0)  # 48% урона: INTACT → DAMAGED
	assert_int(logs.count("stage_changed")).override_failure_message("одна смена стадии").is_equal(1)
	assert_int(int(logs.args("stage_changed")[0])).is_equal(Durability.Stage.DAMAGED)
	durability.apply_impact(durability.min_impact_speed + 1.0)  # внутри той же стадии
	assert_int(logs.count("stage_changed")).override_failure_message("внутри стадии молчит").is_equal(1)


func test_break_goes_straight_to_broken_stage() -> void:
	var logs := SignalLog.watch(durability)
	durability.apply_impact(durability.min_impact_speed + 100.0)
	assert_int(durability.stage()).is_equal(Durability.Stage.BROKEN)
	assert_bool(durability.is_broken()).is_true()
	assert_int(logs.count("stage_changed")).is_equal(1)
	assert_int(int(logs.args("stage_changed")[0])).is_equal(Durability.Stage.BROKEN)


func test_reset_returns_to_intact_stage() -> void:
	durability.apply_damage(durability.maximum * 0.9)
	var logs := SignalLog.watch(durability)
	durability.reset()
	assert_int(durability.stage()).is_equal(Durability.Stage.INTACT)
	assert_int(logs.count("stage_changed")).override_failure_message("сброс сообщает о стадии").is_equal(1)


func test_custom_thresholds_from_config() -> void:
	var config := DurabilityConfig.new()
	config.max_durability = 50.0
	config.stage_thresholds = PackedFloat32Array([0.9, 0.5])
	var custom := Durability.from_config(config)
	assert_float(custom.maximum).is_equal(50.0)
	custom.apply_damage(10.0)  # 40 из 50: 0.8 — ниже 0.9 → DAMAGED
	assert_int(custom.stage()).is_equal(Durability.Stage.DAMAGED)
	custom.apply_damage(20.0)  # 20 из 50: 0.4 — ниже 0.5 → CRITICAL
	assert_int(custom.stage()).is_equal(Durability.Stage.CRITICAL)


func test_threshold_boundary_counts_as_higher_stage() -> void:
	durability.apply_damage(durability.maximum - durability.maximum * 0.667)
	assert_int(durability.stage()).override_failure_message("граница входит в старшую стадию") \
		.is_equal(Durability.Stage.INTACT)


func test_from_durability_config_is_canonical() -> void:
	var config := DurabilityConfig.new()
	var d := Durability.from_durability_config(config)
	assert_float(d.maximum).is_equal(config.max_durability)


func test_stage_for_is_pure() -> void:
	var thresholds := PackedFloat32Array([0.667, 0.333])
	assert_int(Durability.stage_for(1.0, thresholds)).is_equal(Durability.Stage.INTACT)
	assert_int(Durability.stage_for(0.5, thresholds)).is_equal(Durability.Stage.DAMAGED)
	assert_int(Durability.stage_for(0.2, thresholds)).is_equal(Durability.Stage.CRITICAL)
	assert_int(Durability.stage_for(0.0, thresholds)).is_equal(Durability.Stage.BROKEN)


func test_restore_is_reset_synonym() -> void:
	durability.apply_impact(10.0)
	durability.restore()
	assert_float(durability.current).is_equal(100.0)
	assert_int(durability.stage()).is_equal(Durability.Stage.INTACT)


# --- Единый путь урона apply_damage (задача B) ------------------------------------

func test_apply_damage_rejects_invalid_amounts_silently() -> void:
	var zero := durability.apply_damage(0.0)
	var negative := durability.apply_damage(-5.0)
	var nan := durability.apply_damage(NAN)
	var infinite := durability.apply_damage(INF)
	assert_float(zero).is_equal(0.0)
	assert_float(negative).is_equal(0.0)
	assert_float(nan).is_equal(0.0)
	assert_float(infinite).is_equal(0.0)
	assert_float(durability.current).is_equal(100.0)
	for signal_name: String in ["changed", "stage_changed", "damaged", "broken"]:
		assert_int(signals.count(signal_name)).override_failure_message(
			"некорректный урон не испускает %s" % signal_name).is_equal(0)


func test_apply_damage_emits_once_with_args() -> void:
	var damage := durability.apply_damage(10.0)
	assert_float(damage).is_equal(10.0)
	assert_float(durability.current).is_equal(90.0)
	assert_int(signals.count("changed")).is_equal(1)
	assert_array(signals.args("changed")).is_equal([90.0, 100.0])
	assert_int(signals.count("damaged")).is_equal(1)
	assert_array(signals.args("damaged")).is_equal([10.0, 90.0, 100.0])
	assert_int(signals.count("stage_changed")).is_equal(0)
	assert_int(signals.count("broken")).is_equal(0)


func test_apply_damage_clamps_to_remaining_and_breaks() -> void:
	var damage := durability.apply_damage(150.0)
	assert_float(damage).override_failure_message("урон не больше остатка").is_equal(100.0)
	assert_float(durability.current).is_equal(0.0)
	assert_bool(durability.is_broken()).is_true()
	assert_int(signals.count("changed")).is_equal(1)
	assert_int(signals.count("stage_changed")).is_equal(1)
	assert_int(signals.count("damaged")).is_equal(1)
	assert_array(signals.args("damaged")).is_equal([100.0, 0.0, 100.0])
	assert_int(signals.count("broken")).is_equal(1)


func test_apply_damage_after_broken_is_silent() -> void:
	durability.apply_damage(150.0)
	signals.clear()
	assert_float(durability.apply_damage(10.0)).is_equal(0.0)
	for signal_name: String in ["changed", "stage_changed", "damaged", "broken"]:
		assert_int(signals.count(signal_name)).override_failure_message(
			"после разрушения %s молчит" % signal_name).is_equal(0)


func test_apply_damage_signal_order_on_damage_and_break() -> void:
	var order: Array[String] = []
	durability.changed.connect(func(_current: float, _maximum: float) -> void:
		order.append("changed"))
	durability.stage_changed.connect(func(_stage: int, _previous: int) -> void:
		order.append("stage_changed"))
	durability.damaged.connect(func(_amount: float, _current: float, _maximum: float) -> void:
		order.append("damaged"))
	durability.broken.connect(func() -> void:
		order.append("broken"))
	durability.apply_damage(10.0)  # внутри INTACT: changed → damaged
	assert_array(order).is_equal(["changed", "damaged"])
	order.clear()
	durability.apply_damage(90.0)  # INTACT → BROKEN: changed → stage_changed → damaged → broken
	assert_array(order).is_equal(["changed", "stage_changed", "damaged", "broken"])


func test_apply_impact_is_apply_damage_of_impact_damage() -> void:
	var by_impact := Durability.new(100.0, 3.5, 8.0)
	var by_damage := Durability.new(100.0, 3.5, 8.0)
	var speed := 6.5
	var impact_result := by_impact.apply_impact(speed)
	var damage_result := by_damage.apply_damage(by_damage.damage_for_impact(speed))
	assert_float(impact_result).is_equal(damage_result)
	assert_float(by_impact.current).is_equal(by_damage.current)
	assert_float(impact_result).is_greater(0.0)


func test_current_is_read_only() -> void:
	durability.apply_damage(10.0)
	durability.current = 1.0
	assert_float(durability.current).override_failure_message(
		"внешняя запись current не меняет запас").is_equal(90.0)


func test_set_current_emits_only_changed() -> void:
	durability.set_current(40.0)
	assert_float(durability.current).is_equal(40.0)
	assert_int(signals.count("changed")).is_equal(1)
	assert_int(signals.count("stage_changed")).is_equal(0)
	assert_int(signals.count("damaged")).is_equal(0)
	assert_int(signals.count("broken")).is_equal(0)