extends GdUnitTestSuite
## Контракт компонента прочности (DIA-13, T-31): одна и та же логика для алмаза и ящика.
## Сейчас реализация одна — DurabilityComponent; тест проверяет то, что обязаны уметь все.

const DIAMOND_CONFIG := preload("res://data/diamond_durability.tres")
const CRATE_CONFIG := preload("res://data/training_crate_durability.tres")

var component: DurabilityComponent


func before_test() -> void:
	component = auto_free(DurabilityComponent.new()) as DurabilityComponent
	component.config = DIAMOND_CONFIG
	add_child(component)


func test_starts_full_and_intact() -> void:
	assert_float(component.current()).is_equal(component.maximum())
	assert_int(component.stage()).is_equal(Durability.Stage.INTACT)
	assert_bool(component.is_broken()).is_false()


func test_impact_reports_damage_and_changes_scale() -> void:
	var logs := SignalLog.watch(component)
	var damage := component.apply_impact(6.0)
	assert_float(damage).override_failure_message("удар выше порога наносит урон").is_greater(0.0)
	assert_float(component.current()).is_equal_approx(component.maximum() - damage, 0.01)
	assert_int(logs.count("damaged")).is_equal(1)
	assert_int(logs.count("durability_changed")).is_equal(1)


func test_weak_impact_is_silent() -> void:
	var logs := SignalLog.watch(component)
	assert_float(component.apply_impact(1.0)).is_equal(0.0)
	assert_int(logs.count("damaged")).override_failure_message("слабый удар — ни урона, ни событий").is_equal(0)
	assert_int(logs.count("durability_changed")).is_equal(0)


func test_stage_changes_are_events_not_polls() -> void:
	var logs := SignalLog.watch(component)
	# Ставим 70 через догон, затем удар через границу: стадия меняется ровно один раз, событием.
	component.apply_full_state(component.maximum() * 0.70)
	component.apply_impact(component.config.min_impact_speed + 0.5)
	assert_int(component.stage()).is_equal(Durability.Stage.DAMAGED)
	assert_int(logs.count("stage_changed")).override_failure_message("стадия приходит событием").is_equal(1)


func test_destroy_emits_once() -> void:
	var logs := SignalLog.watch(component)
	component.destroy()
	assert_bool(component.is_broken()).is_true()
	assert_int(component.stage()).is_equal(Durability.Stage.BROKEN)
	assert_int(logs.count("destroyed")).is_equal(1)
	component.destroy()
	assert_int(logs.count("destroyed")).override_failure_message("повторное разрушение молчит").is_equal(1)


func test_restore_after_destroy_emits_restored() -> void:
	component.destroy()
	var logs := SignalLog.watch(component)
	component.restore()
	assert_float(component.current()).is_equal(component.maximum())
	assert_int(component.stage()).is_equal(Durability.Stage.INTACT)
	assert_int(logs.count("restored")).override_failure_message("восстановление — событие").is_equal(1)


func test_restore_of_intact_is_silent() -> void:
	var logs := SignalLog.watch(component)
	component.restore()
	assert_int(logs.count("restored")).override_failure_message("целому восстанавливать нечего").is_equal(0)


func test_config_numbers_are_used() -> void:
	var crate := auto_free(DurabilityComponent.new()) as DurabilityComponent
	crate.config = CRATE_CONFIG
	add_child(crate)
	assert_float(crate.maximum()).override_failure_message("у ящика свой запас прочности").is_equal(CRATE_CONFIG.max_durability)
	assert_bool(crate.maximum() != component.maximum()).is_true()


func test_of_returns_child_component() -> void:
	var host := auto_free(Node3D.new()) as Node3D
	var child := auto_free(DurabilityComponent.new()) as DurabilityComponent
	child.config = DIAMOND_CONFIG
	host.add_child(child)
	add_child(host)
	assert_object(DurabilityComponent.of(host)).is_same(child)


func test_stage_changed_carries_previous() -> void:
	var logs := SignalLog.watch(component)
	component.apply_impact(component.config.min_impact_speed + 6.0)  # INTACT -> DAMAGED
	assert_int(logs.count("stage_changed")).is_equal(1)
	assert_array(logs.args("stage_changed")) \
		.is_equal([Durability.Stage.DAMAGED, Durability.Stage.INTACT])


func test_component_signal_order_on_breaking_damage() -> void:
	var order: Array[String] = []
	component.durability_changed.connect(func(_current: float, _maximum: float) -> void:
		order.append("durability_changed"))
	component.stage_changed.connect(func(_stage: int, _previous: int) -> void:
		order.append("stage_changed"))
	component.damaged.connect(func(_amount: float, _current: float, _maximum: float) -> void:
		order.append("damaged"))
	component.destroyed.connect(func() -> void:
		order.append("destroyed"))
	component.apply_impact(component.config.min_impact_speed + 100.0)
	assert_array(order).override_failure_message(
		"порядок сигналов компонента при разрушающем ударе") \
		.is_equal(["durability_changed", "stage_changed", "damaged", "destroyed"])


func test_component_hits_single_path_once() -> void:
	var logs := SignalLog.watch(component)
	var damage := component.apply_impact(component.config.min_impact_speed + 6.0)
	assert_float(damage).is_greater(0.0)
	assert_float(component.current()).is_equal_approx(component.maximum() - damage, 0.01)
	assert_int(logs.count("durability_changed")).is_equal(1)
	assert_int(logs.count("damaged")).is_equal(1)
	assert_int(logs.count("stage_changed")).is_equal(1)
	assert_array(logs.args("damaged")).is_equal(
		[damage, component.current(), component.maximum()])
