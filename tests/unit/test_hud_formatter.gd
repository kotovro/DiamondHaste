extends GdUnitTestSuite
## Форматтер HUD (DIA-52): ключ+аргументы без tr()/локали; каждый ключ есть в locale/ru.po.

const LOW := 0.1
const HIGH := 0.8
const MIN_PICK_UP := 0.3

var formatter: HudFormatter


func before_test() -> void:
	formatter = HudFormatter.from_config(HudConfig.new(), 2)


func test_who_returns_role_key() -> void:
	assert_str(String(formatter.who(2))).is_equal("ui.role.you")
	assert_str(String(formatter.who(1))).is_equal("ui.role.host")
	assert_str(String(formatter.who(3))).is_equal("ui.role.player_2")


func test_who_follows_local_id_change_after_connect() -> void:
	# До подключения у клиента id равен 1 (офлайн), после — свой; тексты ленты должны
	# перестать говорить «ты» о хосте.
	assert_str(String(formatter.who(1))).is_equal("ui.role.host")
	formatter.set_local_id(777)
	assert_str(String(formatter.who(777))).is_equal("ui.role.you")
	assert_str(String(formatter.who(1))).override_failure_message("хост больше не «ты»").is_equal("ui.role.host")


func test_stamina_hint_keys_and_args() -> void:
	assert_str(String(formatter.stamina_hint(true, LOW, MIN_PICK_UP).key)).is_equal("hud.stamina.low")
	assert_str(String(formatter.stamina_hint(true, HIGH, MIN_PICK_UP).key)).is_equal("hud.stamina.carrying")
	var below := formatter.stamina_hint(false, LOW, MIN_PICK_UP)
	assert_str(String(below.key)).is_equal("hud.stamina.below_threshold")
	assert_int(int(below.args[0])).is_equal(30)
	assert_str(String(formatter.stamina_hint(false, HIGH, MIN_PICK_UP).key)).is_equal("hud.stamina.resting")


func test_stamina_hint_coop_overrides_carrying() -> void:
	assert_str(String(formatter.stamina_hint(true, HIGH, MIN_PICK_UP, true).key)).is_equal("hud.stamina.coop")
	assert_str(String(formatter.stamina_hint(false, LOW, MIN_PICK_UP, true).key)).is_equal("hud.stamina.coop")


func test_durability_message_has_percent() -> void:
	var message := formatter.durability(50.0, 100.0)
	assert_str(String(message.key)).is_equal("hud.durability")
	assert_int(int(message.args[0])).is_equal(50)


func test_damaged_message_min_one_percent() -> void:
	var message := formatter.damaged(0.1, 100.0)
	assert_str(String(message.key)).is_equal("hud.event.damaged")
	assert_int(int(message.args[0])).is_equal(1)


func test_picked_up_message_uses_who_key() -> void:
	var message := formatter.picked_up(1)
	assert_str(String(message.key)).is_equal("hud.event.picked_up")
	assert_str(String(message.args[0])).is_equal("ui.role.host")


func test_passed_messages_depend_on_local_player() -> void:
	assert_str(String(formatter.passed(1, 2).key)).is_equal("hud.event.passed_to_me")
	assert_str(String(formatter.passed(2, 1).key)).is_equal("hud.event.passed_by_me")
	var other := formatter.passed(1, 3)
	assert_str(String(other.key)).is_equal("hud.event.passed_other")
	assert_str(String(other.args[0])).is_equal("ui.role.host")
	assert_str(String(other.args[1])).is_equal("ui.role.player_2")


func test_every_key_used_by_formatter_has_translation() -> void:
	var keys: Array[StringName] = [&"ui.role.you", &"ui.role.host", &"ui.role.player_2",
		&"hud.stamina.low", &"hud.stamina.carrying", &"hud.stamina.below_threshold",
		&"hud.stamina.resting", &"hud.stamina.coop", &"hud.durability", &"hud.event.picked_up",
		&"hud.event.put_down", &"hud.event.thrown", &"hud.event.caught", &"hud.event.destroyed",
		&"hud.event.damaged", &"hud.event.passed_to_me", &"hud.event.passed_by_me",
		&"hud.event.passed_other"]
	for key in keys:
		assert_str(TranslationServer.translate(String(key))) \
			.override_failure_message("ключа %s нет в locale/ru.po" % key).is_not_equal(String(key))
