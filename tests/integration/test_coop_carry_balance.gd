extends GdUnitTestSuite
## DIA-50, часть 5: узел CoopCarry — крен по разнице скоростей пары, «выровнять»,
## падение со снятием пары и скорость вдвоём.

const DIAMOND_SCENE := preload("res://scenes/props/diamond.tscn")
const PLAYER_SCENE := preload("res://scenes/player/player.tscn")

var diamond: Diamond
var player: Player
var partner: Player
var coop: CoopCarry


func before_test() -> void:
	diamond = auto_free(DIAMOND_SCENE.instantiate()) as Diamond
	add_child(diamond)
	player = auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = "1"
	add_child(player)
	player.carry.bind_diamond(diamond)
	partner = auto_free(PLAYER_SCENE.instantiate()) as Player
	partner.name = "2"
	add_child(partner)
	player.global_position = diamond.global_position + Vector3(1.0, 0.0, 0.0)
	coop = diamond.coop_carry
	# Пара: несёт «второй» (2), локальный пир 1 подхватывает.
	diamond.rules.state = CarryRules.State.CARRIED
	diamond.rules.carrier_id = 2
	diamond.carrier_id = 2
	diamond.request_join_carry()


func test_pair_is_active_and_both_carry() -> void:
	assert_bool(coop.is_active()).override_failure_message("пара должна быть активна").is_true()
	assert_bool(diamond.is_coop()).is_true()
	assert_bool(player.carry.is_coop()).is_true()


func test_balance_grows_from_velocity_difference_and_stage_critical() -> void:
	# Разница 0.5 м/с: крен растёт до ~0.83 (критический), но порога падения (1.0) не достигает.
	player.velocity = Vector3(0.25, 0.0, 0.0)
	partner.velocity = Vector3(-0.25, 0.0, 0.0)
	for i in 300:
		coop.tick(1.0 / 60.0)
	assert_float(coop.magnitude()).override_failure_message("разные скорости раскачивают").is_greater(0.6)
	assert_int(coop.stage()).override_failure_message("сильный крен — CRITICAL").is_equal(CoopCarry.Stage.CRITICAL)
	assert_bool(coop.is_active()).is_true()


func test_level_reduces_balance_and_emits_leveled() -> void:
	player.velocity = Vector3(0.25, 0.0, 0.0)
	partner.velocity = Vector3(-0.25, 0.0, 0.0)
	for i in 120:
		coop.tick(1.0 / 60.0)
	var before := coop.magnitude()
	var events := SignalLog.watch(diamond)
	diamond.request_level()
	assert_array(events.args("leveled")).contains([1])
	assert_float(coop.magnitude()).override_failure_message("«выровнять» гасит крен").is_less(before)


func test_fall_drops_diamond_and_emits_balance_lost() -> void:
	player.velocity = Vector3(3.0, 0.0, 0.0)
	partner.velocity = Vector3(-3.0, 0.0, 0.0)
	var events := SignalLog.watch(diamond)
	for i in 200:
		coop.tick(1.0 / 60.0)
	assert_int(diamond.carrier_id).override_failure_message("после падения никто не несёт").is_equal(0)
	assert_int(diamond.second_carrier_id).is_equal(0)
	assert_bool(coop.is_active()).is_false()
	assert_array(events.args("balance_lost")).is_not_empty()


func test_pair_speed_multiplier_is_coop() -> void:
	assert_float(player.carry.speed_multiplier()).is_equal(player.carry.config.coop_speed_multiplier)
