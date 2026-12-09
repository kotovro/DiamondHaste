extends GdUnitTestSuite
## Контент data/action_pose_config.tres (DIA-83, замечание 5 ревью DIA-58).
##
## Числа позы-заглушки действий были константами PlayerAnimator (ACTION_* — поза «положить»
## из DIA-58, AIM_* — поза прицела из DIA-60), хотя такие же числа позы несения живут в
## data/carry_pose_config.tres. Конфиг переезжает в данные, а значения остаются прежними:
## тест фиксирует перенос без изменения поведения (ARCHITECTURE.md, «Данные»).
##
## Путь не preload-ится: до реализации файла нет, а preload сломал бы разбор всего проекта.
## Поэтому тест читает .tres по строке и падает с понятным сообщением, пока конфига нет.

const CONFIG_PATH := "res://data/action_pose_config.tres"

## Прежние константы PlayerAnimator: вход/выход позы действия и прицела, с.
const EXPECTED_ACTION_ENTER_SECONDS := 0.12
const EXPECTED_ACTION_EXIT_SECONDS := 0.2
const EXPECTED_AIM_ENTER_SECONDS := 0.12
const EXPECTED_AIM_EXIT_SECONDS := 0.2
## Прежние константы PlayerAnimator: глубина приседа, м, и углы наклона, градусы.
const EXPECTED_CROUCH_DEPTH := 0.14
const EXPECTED_LEAN_DEGREES := 6.0
const EXPECTED_SPINE_BEND_DEGREES := 14.0
const EXPECTED_AIM_SPINE_BEND_DEGREES := 10.0
const EXPECTED_AIM_ARM_LIFT_DEGREES := 15.0

var config: Resource


func before_test() -> void:
	assert_bool(FileAccess.file_exists(CONFIG_PATH)) \
		.override_failure_message("нет %s: конфиг позы действий создаёт программист (DIA-83, замечание 5 ревью DIA-58)" % CONFIG_PATH) \
		.is_true()
	if not FileAccess.file_exists(CONFIG_PATH):
		config = null
		return
	config = load(CONFIG_PATH) as Resource
	assert_object(config) \
		.override_failure_message("%s — ресурс ActionPoseConfig" % CONFIG_PATH).is_not_null()


func test_action_and_aim_timings_moved_from_constants() -> void:
	if config == null:
		return
	var expected := {
		"action_enter_seconds": EXPECTED_ACTION_ENTER_SECONDS,
		"action_exit_seconds": EXPECTED_ACTION_EXIT_SECONDS,
		"aim_enter_seconds": EXPECTED_AIM_ENTER_SECONDS,
		"aim_exit_seconds": EXPECTED_AIM_EXIT_SECONDS,
	}
	for field: String in expected:
		assert_float(_number(field)) \
			.override_failure_message("DIA-83: %s = %s с — прежнее число из констант PlayerAnimator, поведение не меняется" % [field, str(expected[field])]) \
			.is_equal_approx(float(expected[field]), 0.0001)


func test_crouch_and_lean_numbers_unchanged() -> void:
	if config == null:
		return
	assert_float(_number("crouch_depth")) \
		.override_failure_message("DIA-83: crouch_depth = 0,14 м — прежняя ACTION_CROUCH_DEPTH, присед не изменился") \
		.is_equal_approx(EXPECTED_CROUCH_DEPTH, 0.0001)
	assert_float(_number("lean_degrees")) \
		.override_failure_message("DIA-83: lean_degrees = 6° — прежний ACTION_LEAN_DEGREES, наклон не изменился") \
		.is_equal_approx(EXPECTED_LEAN_DEGREES, 0.0001)


func test_spine_and_arm_angles_unchanged() -> void:
	if config == null:
		return
	assert_float(_number("spine_bend_degrees")) \
		.override_failure_message("DIA-83: spine_bend_degrees = 14° — прежний ACTION_SPINE_BEND_DEGREES") \
		.is_equal_approx(EXPECTED_SPINE_BEND_DEGREES, 0.0001)
	assert_float(_number("aim_spine_bend_degrees")) \
		.override_failure_message("DIA-83: aim_spine_bend_degrees = 10° — прежний AIM_SPINE_BEND_DEGREES") \
		.is_equal_approx(EXPECTED_AIM_SPINE_BEND_DEGREES, 0.0001)
	assert_float(_number("aim_arm_lift_degrees")) \
		.override_failure_message("DIA-83: aim_arm_lift_degrees = 15° — прежний AIM_ARM_LIFT_DEGREES") \
		.is_equal_approx(EXPECTED_AIM_ARM_LIFT_DEGREES, 0.0001)


## Число из конфига; отсутствующее поле — понятное падение, а не «0,0 сошлось с 0,0».
func _number(field: String) -> float:
	var names := _property_names(config)
	if not names.has(field):
		assert_bool(false) \
			.override_failure_message("в %s нет поля %s: числа позы действий переезжают из констант PlayerAnimator в конфиг (DIA-83)" % [CONFIG_PATH, field]) \
			.is_true()
		return 0.0
	return float(config.get(field))


func _property_names(resource: Resource) -> Dictionary:
	var names := {}
	for info: Dictionary in resource.get_property_list():
		names[String(info.get("name", ""))] = true
	return names
