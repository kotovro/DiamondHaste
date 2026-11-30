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
	var logs := SignalLog.watch(durability)
	durability.current = durability.maximum * 0.5
	assert_int(durability.stage()).is_equal(Durability.Stage.DAMAGED)
	durability.current = durability.maximum * 0.2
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
	durability.current = durability.maximum * 0.1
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
	custom.current = 40.0  # 0.8: ниже 0.9 → DAMAGED
	assert_int(custom.stage()).is_equal(Durability.Stage.DAMAGED)
	custom.current = 20.0  # 0.4: ниже 0.5 → CRITICAL
	assert_int(custom.stage()).is_equal(Durability.Stage.CRITICAL)


func test_threshold_boundary_counts_as_higher_stage() -> void:
	durability.current = durability.maximum * 0.667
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