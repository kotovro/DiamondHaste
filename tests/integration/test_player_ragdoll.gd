extends GdUnitTestSuite
## Регдолл персонажа (coverage-analysis §6, DIA-64/66): поимка роняет тело, сброс секции
## поднимает, чужая тревога не трогает. Уровень заменён сигнальным двойником.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")


## Уровень-двойник: только сигналы, на которые подписывается PlayerRagdoll.
class FakeLevel:
	extends Node

	signal alarm_started(cause: int, actor_id: int)
	signal section_reset(section_id: String)


func before_test() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func test_ready_builds_the_ragdoll_and_stands_still() -> void:
	var player := _spawn_player()
	assert_object(player.ragdoll).is_not_null()
	assert_object(player.find_child("DropInRagdoll", true, false)).override_failure_message(
		"регдолл создаётся на скелете при готовности").is_not_null()
	assert_bool(player.ragdoll.is_limp()).is_false()


func test_caught_player_goes_limp_and_its_body_is_locked() -> void:
	var level := _spawn_level()
	var player := _spawn_player()
	player.ragdoll.bind_level(level)
	level.alarm_started.emit(
		SectionReset.Cause.PLAYER_CAUGHT, player.get_multiplayer_authority())
	assert_bool(player.ragdoll.is_limp()).override_failure_message(
		"пойманный обмякает").is_true()
	assert_bool(player.motion.is_body_enabled()).override_failure_message(
		"гравитация не утаскивает корень с камерой (DIA-66)").is_false()
	assert_bool(_shape(player).disabled).override_failure_message(
		"коллизия выключена на время регдолла").is_true()


func test_section_reset_gets_up_and_restores_the_body() -> void:
	var level := _spawn_level()
	var player := _spawn_player()
	player.ragdoll.bind_level(level)
	level.alarm_started.emit(
		SectionReset.Cause.PLAYER_CAUGHT, player.get_multiplayer_authority())
	level.section_reset.emit("cp_0")
	assert_bool(player.ragdoll.is_limp()).override_failure_message(
		"после сброса встаём").is_false()
	assert_bool(player.motion.is_body_enabled()).is_true()
	assert_bool(_shape(player).disabled).is_false()


func test_alarm_of_another_player_or_cause_is_ignored() -> void:
	var level := _spawn_level()
	var player := _spawn_player()
	player.ragdoll.bind_level(level)
	level.alarm_started.emit(SectionReset.Cause.DIAMOND_TOUCHED, player.get_multiplayer_authority())
	assert_bool(player.ragdoll.is_limp()).override_failure_message(
		"алмаз, а не игрок").is_false()
	level.alarm_started.emit(SectionReset.Cause.PLAYER_CAUGHT, player.get_multiplayer_authority() + 1)
	assert_bool(player.ragdoll.is_limp()).override_failure_message(
		"задет другой игрок").is_false()
	assert_bool(player.motion.is_body_enabled()).is_true()


func test_rebinding_moves_the_subscription_to_the_new_level() -> void:
	var old_level := _spawn_level()
	var new_level := _spawn_level()
	var player := _spawn_player()
	player.ragdoll.bind_level(old_level)
	player.ragdoll.bind_level(new_level)
	old_level.alarm_started.emit(
		SectionReset.Cause.PLAYER_CAUGHT, player.get_multiplayer_authority())
	assert_bool(player.ragdoll.is_limp()).override_failure_message(
		"старый уровень больше не роняет").is_false()
	new_level.alarm_started.emit(
		SectionReset.Cause.PLAYER_CAUGHT, player.get_multiplayer_authority())
	assert_bool(player.ragdoll.is_limp()).is_true()


func _spawn_player() -> Player:
	var player := auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = "RagdollTest"
	add_child(player)
	return player


func _spawn_level() -> FakeLevel:
	var level := auto_free(FakeLevel.new()) as FakeLevel
	add_child(level)
	return level


func _shape(player: Player) -> CollisionShape3D:
	return player.get_node("CollisionShape3D") as CollisionShape3D
