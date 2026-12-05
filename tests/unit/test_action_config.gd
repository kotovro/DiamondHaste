extends GdUnitTestSuite
## Контент data/action_config.tres (DIA-58, plan.md, «Поля конфига ActionConfig»).
##
## Числа — из карточки и плана: «положить» 0,45 с, «взять» 0,0 с (решение 01 = C),
## все правила отмены включены (решение 02 = B), множитель скорости 1,0 (H2: движение
## и так срывает действие). Тест читает готовый .tres, а не значения по умолчанию класса:
## числа правятся в данных, без правок кода (T-37, T-49).

const CONFIG_PATH := "res://data/action_config.tres"
const EXPECTED_PUT_DOWN_SECONDS := 0.45
const EXPECTED_PICK_UP_SECONDS := 0.0
const EXPECTED_MOVE_SPEED_MULTIPLIER := 1.0

var config: Resource


func before_test() -> void:
	assert_bool(FileAccess.file_exists(CONFIG_PATH)) \
		.override_failure_message("нет %s: конфиг действий создаёт программист (plan.md, «Файлы»)" % CONFIG_PATH) \
		.is_true()
	if not FileAccess.file_exists(CONFIG_PATH):
		config = null
		return
	config = load(CONFIG_PATH) as Resource
	assert_object(config) \
		.override_failure_message("%s — ресурс ActionConfig" % CONFIG_PATH).is_not_null()


func test_put_down_seconds_from_card() -> void:
	if config == null:
		return
	assert_float(float(config.get(&"put_down_seconds"))) \
		.override_failure_message("карточка, Д1: «положить» занимает 0,45 с").is_equal_approx(EXPECTED_PUT_DOWN_SECONDS, 0.0001)


func test_pick_up_seconds_is_zero() -> void:
	if config == null:
		return
	assert_float(float(config.get(&"pick_up_seconds"))) \
		.override_failure_message("решение 01 = C: «взять» без длительности, поле 0,0 с").is_equal_approx(EXPECTED_PICK_UP_SECONDS, 0.0001)


func test_all_cancel_rules_are_enabled() -> void:
	if config == null:
		return
	var rules: Array[String] = [
		"cancel_on_move", "cancel_on_jump", "cancel_on_controls_locked", "cancel_on_lost_item",
	]
	for rule: String in rules:
		assert_bool(bool(config.get(rule))) \
			.override_failure_message("решение 02 = B и T-20: %s включено" % rule).is_true()


func test_other_actions_are_blocked() -> void:
	if config == null:
		return
	assert_bool(bool(config.get(&"block_other_actions"))) \
		.override_failure_message("К2: пока действие идёт, другие не стартуют").is_true()


func test_move_speed_multiplier_does_not_slow_player() -> void:
	if config == null:
		return
	assert_float(float(config.get(&"move_speed_multiplier"))) \
		.override_failure_message("H2: множитель 1,0 — движение во время действия не замедляем").is_equal_approx(EXPECTED_MOVE_SPEED_MULTIPLIER, 0.0001)


# --- Прицел (DIA-60, plan.md, «Правила отмены прицела в ActionConfig») ----------


func test_aim_cancel_fields_exist_in_resource_properties() -> void:
	if config == null:
		return
	var names := _property_names(config)
	for field: String in ["aim_cancel_on_move", "aim_cancel_on_jump"]:
		assert_bool(names.has(field)) \
			.override_failure_message("в data/action_config.tres нет поля %s: правила отмены прицела добавлены фичей DIA-60 (plan.md, «Правила отмены прицела в ActionConfig»)" % field) \
			.is_true()


func test_aim_cancel_rules_are_off_per_decision_02_a() -> void:
	if config == null:
		return
	var names := _property_names(config)
	for field: String in ["aim_cancel_on_move", "aim_cancel_on_jump"]:
		assert_bool(names.has(field)) \
			.override_failure_message("в data/action_config.tres нет поля %s: правила отмены прицела добавлены фичей DIA-60 (plan.md, «Правила отмены прицела в ActionConfig»)" % field) \
			.is_true()
		if not names.has(field):
			continue
		assert_bool(bool(config.get(field))) \
			.override_failure_message("decision-02 = A: %s = false — движение и прыжок прицел не срывают" % field) \
			.is_false()


func test_previous_numbers_and_flags_unchanged() -> void:
	if config == null:
		return
	assert_float(float(config.get(&"put_down_seconds"))) \
		.override_failure_message("прежнее число «положить» не изменилось: 0,45 с").is_equal_approx(EXPECTED_PUT_DOWN_SECONDS, 0.0001)
	assert_float(float(config.get(&"pick_up_seconds"))) \
		.override_failure_message("прежнее число «взять» не изменилось: 0,0 с").is_equal_approx(EXPECTED_PICK_UP_SECONDS, 0.0001)
	for rule: String in [
		"cancel_on_move", "cancel_on_jump", "cancel_on_controls_locked", "cancel_on_lost_item",
	]:
		assert_bool(bool(config.get(rule))) \
			.override_failure_message("прежнее правило %s осталось включённым (DIA-58)" % rule).is_true()
	assert_bool(bool(config.get(&"block_other_actions"))) \
		.override_failure_message("прежний флаг block_other_actions не изменился").is_true()
	assert_float(float(config.get(&"move_speed_multiplier"))) \
		.override_failure_message("прежний множитель скорости не изменился").is_equal_approx(EXPECTED_MOVE_SPEED_MULTIPLIER, 0.0001)


func _property_names(resource: Resource) -> Dictionary:
	var names := {}
	for info: Dictionary in resource.get_property_list():
		names[String(info.get("name", ""))] = true
	return names
