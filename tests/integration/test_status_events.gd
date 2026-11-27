extends GdUnitTestSuite
## Событийный трекинг состояния (DIA-56): источник статуса испускает снимок CarryStatus,
## секция — reset_scheduled(delay). Подписчики берут данные из payload, а не из потрохов.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const DIAMOND_SCENE := preload("res://scenes/props/diamond.tscn")

var player: Player
var diamond: Diamond
var carry_signals: SignalLog


func before_test() -> void:
	add_child(auto_free(TestWorld.make_floor(40.0)))
	player = auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = "1"
	add_child(player)
	diamond = auto_free(DIAMOND_SCENE.instantiate())
	diamond.position = Vector3(0.0, 0.25, -0.75)
	add_child(diamond)
	carry_signals = SignalLog.watch(player.carry)
	player.carry.bind_diamond(diamond)


func test_status_source_contract() -> void:
	var signal_info: Dictionary = {}
	for sig: Dictionary in player.carry.get_signal_list():
		if sig.name == "status_changed":
			signal_info = sig
	assert_bool(signal_info.is_empty()) \
		.override_failure_message("PlayerCarry: нет сигнала status_changed").is_false()
	assert_int((signal_info["args"] as Array).size()) \
		.override_failure_message("status_changed(status: CarryStatus) — один аргумент").is_equal(1)
	assert_bool(player.carry.status() is CarryStatus) \
		.override_failure_message("status() должен вернуть CarryStatus").is_true()


func test_initial_snapshot_has_stamina_values() -> void:
	var snapshot := player.carry.status()
	var config := player.carry.config
	assert_bool(snapshot.carrying).is_false()
	assert_float(snapshot.stamina_ratio).is_equal_approx(1.0, 0.0001)
	assert_float(snapshot.stamina_max).is_equal_approx(config.max_stamina, 0.0001)
	assert_float(snapshot.stamina_min_ratio) \
		.is_equal_approx(config.min_stamina_to_pick_up / config.max_stamina, 0.0001)


func test_status_emitted_when_carrying_changes() -> void:
	player.carry.pick_up()
	var last := carry_signals.args("status_changed")[0] as CarryStatus
	assert_bool(last.carrying).override_failure_message("в снимке carrying=true").is_true()
	assert_float(last.stamina_ratio).is_equal_approx(1.0, 0.0001)


func test_status_emitted_when_stamina_changes() -> void:
	carry_signals.clear()
	player.carry.stamina.tick(1.0, true)
	assert_int(carry_signals.count("status_changed")).is_equal(1)
	var last := carry_signals.args("status_changed")[0] as CarryStatus
	assert_float(last.stamina_ratio).override_failure_message("снимок несёт новую выносливость").is_less(1.0)


func test_section_emits_reset_scheduled_with_delay() -> void:
	var section := auto_free(SectionRoot.new()) as SectionRoot
	section.name = "Section"
	section.config = SectionConfig.new()
	add_child(section)
	var logs := SignalLog.watch(section)
	section.report_caught(SectionReset.Cause.PLAYER_CAUGHT, 1)
	assert_int(logs.count("reset_scheduled")) \
		.override_failure_message("reset_scheduled испускается при тревоге").is_equal(1)
	assert_float(float(logs.args("reset_scheduled")[0])) \
		.is_equal_approx(section.config.reset_delay, 0.0001)
