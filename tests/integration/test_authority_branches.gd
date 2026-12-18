extends GdUnitTestSuite
## Роль машины в ветках потребителей Authority: с FakeAuthority(false) хост-ветка
## не выполняется, с FakeAuthority(true) поведение прежнее.

const DIAMOND_DURABILITY := preload("res://data/diamond_durability.tres")
const DIAMOND_SCENE := preload("res://scenes/props/diamond.tscn")
const LASER_SCENE := preload("res://scenes/props/laser_beam.tscn")


func test_durability_component_client_ignores_host_actions() -> void:
	var component := _component(false)
	var logs := SignalLog.watch(component)
	assert_float(component.apply_impact(6.0)).is_equal(0.0)
	component.destroy()
	component.restore()
	assert_float(component.current()).is_equal(component.maximum())
	assert_int(logs.count("damaged")).is_equal(0)
	assert_int(logs.count("durability_changed")).is_equal(0)
	assert_int(logs.count("destroyed")).is_equal(0)
	assert_int(logs.count("restored")).is_equal(0)


func test_durability_component_host_applies_actions() -> void:
	var component := _component(true)
	var logs := SignalLog.watch(component)
	var damage := component.apply_impact(6.0)
	assert_float(damage).is_greater(0.0)
	assert_float(component.current()).is_equal_approx(component.maximum() - damage, 0.01)
	component.destroy()
	assert_bool(component.is_broken()).is_true()
	component.restore()
	assert_float(component.current()).is_equal(component.maximum())
	assert_int(logs.count("damaged")).is_equal(1)
	assert_int(logs.count("destroyed")).is_equal(1)
	assert_int(logs.count("restored")).is_equal(1)


func test_laser_beam_client_does_not_report_touch() -> void:
	var beam := _beam(false)
	var logs := SignalLog.watch(beam)
	var point := (beam.get_beam_segment() as PackedVector3Array)[0]
	beam._host_trip(Obstacle.Target.PLAYER, 1, point)
	beam.request_report_player_touch(point)
	assert_bool(beam.is_tripped()).is_false()
	assert_int(logs.count("tripped")).is_equal(0)


func test_laser_beam_host_trips() -> void:
	var beam := _beam(true)
	var logs := SignalLog.watch(beam)
	var point := (beam.get_beam_segment() as PackedVector3Array)[0]
	beam._host_trip(Obstacle.Target.PLAYER, 1, point)
	assert_bool(beam.is_tripped()).is_true()
	assert_int(logs.count("tripped")).is_equal(1)


func test_diamond_client_ignores_host_actions() -> void:
	var diamond := _diamond(false)
	assert_bool(diamond.is_host()).is_false()
	assert_bool(diamond.freeze).override_failure_message(
		"у клиента свободный алмаз заморожен").is_true()
	var component := diamond.durability_component
	component.destroy()  # компонент без подмены в offline-дереве — хост, ломает состояние
	assert_bool(component.is_broken()).is_true()
	diamond.restore_full()
	assert_bool(component.is_broken()).override_failure_message(
		"клиент не восстанавливает прочность сам").is_true()


func test_diamond_host_restores_durability() -> void:
	var diamond := _diamond(true)
	assert_bool(diamond.is_host()).is_true()
	assert_bool(diamond.freeze).override_failure_message(
		"у хоста свободный алмаз не заморожен").is_false()
	var component := diamond.durability_component
	component.destroy()
	assert_bool(component.is_broken()).is_true()
	diamond.restore_full()
	assert_float(component.current()).override_failure_message(
		"хост восстанавливает прочность").is_equal(component.maximum())


func test_level_root_client_does_not_start_alarm_or_report() -> void:
	var level := _level(false)
	var diamond := _diamond(true)
	diamond.carrier_id = 1
	level.bind_diamond(diamond)
	var logs := SignalLog.watch(level)
	level.report_caught(SectionReset.Cause.PLAYER_CAUGHT, 1)
	assert_bool(level.is_alarm()).is_false()
	assert_int(logs.count("alarm_started")).is_equal(0)
	assert_bool(level._host_report_checkpoint(1, 0)).is_false()


func test_level_root_host_starts_alarm() -> void:
	var level := _level(true)
	var logs := SignalLog.watch(level)
	level.report_caught(SectionReset.Cause.PLAYER_CAUGHT, 1)
	assert_bool(level.is_alarm()).is_true()
	assert_int(logs.count("alarm_started")).is_equal(1)


func _fake(hosting: bool) -> FakeAuthority:
	var authority := FakeAuthority.new()
	authority.hosting = hosting
	return authority


func _component(hosting: bool) -> DurabilityComponent:
	var component := auto_free(DurabilityComponent.new()) as DurabilityComponent
	component.config = DIAMOND_DURABILITY
	component.bind_authority(_fake(hosting))
	add_child(component)
	return component


func _beam(hosting: bool) -> LaserBeam:
	var beam := auto_free(LASER_SCENE.instantiate()) as LaserBeam
	beam.bind_authority(_fake(hosting))
	add_child(beam)
	return beam


func _diamond(hosting: bool) -> Diamond:
	var diamond := auto_free(DIAMOND_SCENE.instantiate()) as Diamond
	diamond.bind_authority(_fake(hosting))
	add_child(diamond)
	return diamond


func _level(hosting: bool) -> LevelRoot:
	var level := auto_free(LevelRoot.new()) as LevelRoot
	level.name = "Level"
	level.config = SectionConfig.new()
	level.bind_authority(_fake(hosting))
	add_child(level)
	return level
