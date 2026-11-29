extends GdUnitTestSuite
## Чекпоинт (DIA-12, T-24): хост засчитывает только отчёт носильщика о следующем чекпоинте,
## восстанавливает прочность и рассылает событие.

const CHECKPOINT_SCENE := preload("res://scenes/level/checkpoint.tscn")
const DIAMOND_SCENE := preload("res://scenes/props/diamond.tscn")
const PLAYER_SCENE := preload("res://scenes/player/player.tscn")

var level: LevelRoot
var diamond: Diamond
var reached: Array = []


func before_test() -> void:
	level = auto_free(LevelRoot.new()) as LevelRoot
	level.name = "Level"
	level.config = SectionConfig.new()
	for i in 2:
		var section := SectionRoot.new()
		section.name = "S%d" % i
		section.section_id = "s%d" % i
		var checkpoint := CHECKPOINT_SCENE.instantiate() as Checkpoint
		checkpoint.position = Vector3(i * 20.0, 0.0, 0.0)
		section.add_child(checkpoint)
		level.add_child(section)
	add_child(level)
	diamond = auto_free(DIAMOND_SCENE.instantiate()) as Diamond
	add_child(diamond)
	level.bind_diamond(diamond)
	level.checkpoint_reached.connect(func(index: int, id: String) -> void: reached.append([index, id]))


func test_route_and_finale_come_from_checkpoints() -> void:
	assert_int(level.checkpoints().size()).override_failure_message("два чекпоинта в двух секциях").is_equal(2)
	assert_int(level.flow.finale_index).override_failure_message("финал — последний чекпоинт").is_equal(1)


func test_host_accepts_carrier_report_and_restores_durability() -> void:
	diamond.carrier_id = 1
	diamond.durability.current = 40.0
	diamond.durability_value = 40.0
	assert_bool(level._host_report_checkpoint(1, 1)).override_failure_message("носильщик — можно").is_true()
	assert_int(level.flow.current).is_equal(1)
	assert_float(diamond.durability_value).override_failure_message("прочность восстановлена (К28)") \
		.is_equal_approx(diamond.max_durability(), 0.01)
	assert_array(reached).override_failure_message("событие чекпоинта для подписчиков") \
		.contains([[1, "s1"]])


func test_host_accepts_report_without_player_node() -> void:
	diamond.carrier_id = 1
	assert_bool(level._host_report_checkpoint(1, 1)).is_true()


func test_non_carrier_report_is_rejected() -> void:
	diamond.carrier_id = 1
	assert_bool(level._host_report_checkpoint(2, 1)).override_failure_message("чужой отчёт не верят").is_false()
	assert_int(level.flow.current).is_equal(0)


func test_second_carrier_report_is_accepted() -> void:
	diamond.carrier_id = 2
	diamond.second_carrier_id = 1
	assert_bool(level._host_report_checkpoint(1, 1)) \
		.override_failure_message("второй носильщик — тоже носильщик (T-45)").is_true()
	assert_int(level.flow.current).is_equal(1)


func test_non_carrier_report_rejected_in_pair() -> void:
	diamond.carrier_id = 1
	diamond.second_carrier_id = 2
	assert_bool(level._host_report_checkpoint(3, 1)).override_failure_message("третий в паре — не носильщик").is_false()
	assert_int(level.flow.current).is_equal(0)


func test_join_in_zone_counts_checkpoint() -> void:
	var player := _spawn_player(1)
	player.global_position = level.checkpoint_at(1).center()
	diamond.carrier_id = 2
	diamond.second_carrier_id = 1
	diamond.coop_joined.emit(1)
	assert_int(level.flow.current).override_failure_message("подхват в зоне засчитывает чекпоинт (T-45)").is_equal(1)


func test_skipped_checkpoint_is_rejected() -> void:
	diamond.carrier_id = 1
	assert_bool(level._host_report_checkpoint(1, 2)).override_failure_message("пропустить нельзя (К14)").is_false()
	assert_int(level.flow.current).is_equal(0)


func test_report_in_alarm_is_rejected() -> void:
	diamond.carrier_id = 1
	level._apply_alarm_started(SectionReset.Cause.PLAYER_CAUGHT, 1)
	assert_bool(level._host_report_checkpoint(1, 1)) \
		.override_failure_message("в тревоге чекпоинт не засчитывается (К15)").is_false()
	assert_int(level.flow.current).is_equal(0)


func test_final_checkpoint_finishes_level() -> void:
	diamond.carrier_id = 1
	level._host_report_checkpoint(1, 1)
	assert_bool(level.flow.reach(2)).is_false()
	assert_bool(level._host_report_checkpoint(1, 1)).override_failure_message("повтор не засчитывается").is_false()


func test_zone_tolerance_is_taken_from_config() -> void:
	var checkpoint := level.checkpoint_at(1)
	assert_object(checkpoint).is_not_null()
	assert_bool(checkpoint.is_within(checkpoint.center())).is_true()
	assert_bool(checkpoint.is_within(checkpoint.center() + Vector3(0.0, 0.0, 100.0))) \
		.override_failure_message("далеко за допуском — не верим (T-36)").is_false()


func test_reset_places_player_and_diamond_at_current_checkpoint() -> void:
	var player := _spawn_player(1)
	var checkpoint := level.checkpoint_at(0)
	# Алмаз «потерян» далеко от чекпоинта: неважно, несли его или положили.
	diamond.global_position = Vector3(50.0, 0.0, -50.0)
	level._apply_section_reset(0)
	assert_bool(level.is_alarm()).is_false()
	assert_vector(player.global_position).override_failure_message("игрок — на точке чекпоинта") \
		.is_equal_approx(checkpoint.spawn_host.global_position, Vector3.ONE * 0.05)
	assert_vector(diamond.global_position).override_failure_message("алмаз — в DiamondPoint чекпоинта") \
		.is_equal_approx(checkpoint.diamond_point.global_position, Vector3.ONE * 0.05)


func test_start_level_puts_everyone_on_chosen_checkpoint() -> void:
	var player := _spawn_player(1)
	var second := level.checkpoint_at(1)
	assert_bool(level.start_level(1)).override_failure_message("старт с чекпоинта разрешён").is_true()
	await get_tree().physics_frame
	assert_int(level.flow.current).is_equal(1)
	assert_vector(player.global_position).override_failure_message("игрок — на втором чекпоинте") \
		.is_equal_approx(second.spawn_host.global_position, Vector3.ONE * 0.05)
	assert_vector(diamond.global_position).override_failure_message("алмаз — на втором чекпоинте") \
		.is_equal_approx(second.diamond_point.global_position, Vector3.ONE * 0.05)


func _spawn_player(id: int) -> Player:
	var player := auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = str(id)
	add_child(player)
	return player
