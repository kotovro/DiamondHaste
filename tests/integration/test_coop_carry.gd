extends GdUnitTestSuite
## Совместное несение (DIA-50): подхват вторым и состояние пары доезжают до пиров.

const DIAMOND_SCENE := preload("res://scenes/props/diamond.tscn")
const PLAYER_SCENE := preload("res://scenes/player/player.tscn")

var diamond: Diamond
var player: Player


func before_test() -> void:
	diamond = auto_free(DIAMOND_SCENE.instantiate()) as Diamond
	add_child(diamond)
	player = auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = "1"
	add_child(player)
	player.carry.bind_diamond(diamond)
	player.global_position = diamond.global_position + Vector3(1.0, 0.0, 0.0)
	# Несёт «второй» игрок; локальный пир в тесте — 1, он и подхватывает.
	diamond.rules.state = CarryRules.State.CARRIED
	diamond.rules.carrier_id = 2
	diamond.carrier_id = 2


func test_local_player_joins_carry() -> void:
	var events := SignalLog.watch(diamond)
	diamond.request_join_carry()
	assert_int(diamond.second_carrier_id).override_failure_message("второй носильщик — 1").is_equal(1)
	assert_array(events.args("coop_joined")).contains([1])
	assert_bool(player.carry.is_carrying()).override_failure_message("локальный игрок тоже несёт").is_true()
	assert_bool(diamond.is_carried_by(1)).is_true()


func test_join_is_rejected_when_pair_is_full() -> void:
	diamond.request_join_carry()
	var events := SignalLog.watch(diamond)
	diamond.request_join_carry()
	assert_int(events.count("coop_joined")).override_failure_message("третий в пару не влезает").is_equal(0)


func test_full_state_brings_second_carrier() -> void:
	diamond._apply_full_state(2, diamond.max_durability(), 1)
	assert_int(diamond.second_carrier_id).override_failure_message("подключившийся видит пару").is_equal(1)
	assert_bool(diamond.is_carried_by(1)).is_true()
	assert_bool(diamond.is_carried_by(2)).is_true()

func test_second_carrier_leaves_and_first_keeps_carrying() -> void:
	diamond.request_join_carry()
	var events := SignalLog.watch(diamond)
	diamond.request_leave_coop()
	assert_int(diamond.second_carrier_id).override_failure_message("пара снята").is_equal(0)
	assert_int(diamond.carrier_id).override_failure_message("первый продолжает нести один").is_equal(2)
	assert_array(events.args("coop_left")).contains([1])
	assert_bool(player.carry.is_carrying()).override_failure_message("локальный игрок больше не несёт").is_false()