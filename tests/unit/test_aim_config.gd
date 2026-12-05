extends GdUnitTestSuite
## Содержимое data/aim_config.tres и связь чисел прицела с алмазом и видом (DIA-60).
##
## Контент-тест в духе tests/integration/test_camera_config.gd: проверяются связи чисел,
## а не заглушки карточки, — подбор длины, ширины и времени на H3 не должен красить тесты.
## Связи, которые ломать нельзя:
##   * линия успевает кончиться по длине, а не всегда по времени (К1);
##   * пределы направления броска на хосте покрывают пределы наклона вида (К2, К3, К5):
##     законный бросок хост не подрезает, линия и полёт не расходятся;
##   * AimConfig назначен узлу Aim сцены персонажа (К1).
##
## AimConfig ещё не реализован, поэтому ресурс читается как Resource, а поля — по именам:
## тест красный по понятной причине и не ломает разбор проекта.

const AIM_CONFIG_PATH := "res://data/aim_config.tres"
const DIAMOND_CONFIG_PATH := "res://data/diamond_config.tres"
const CAMERA_CONFIG_PATH := "res://data/camera_config.tres"
const PLAYER_SCENE_PATH := "res://scenes/player/player.tscn"

var config: Resource
var diamond: Resource
var camera: Resource


func before_test() -> void:
	config = _load_config(AIM_CONFIG_PATH)
	diamond = _load_config(DIAMOND_CONFIG_PATH)
	camera = _load_config(CAMERA_CONFIG_PATH)


# --- Поля конфига --------------------------------------------------------------


func test_aim_config_has_all_five_fields() -> void:
	if config == null:
		return
	for field: String in ["line_length", "points", "width", "alpha", "prediction_seconds"]:
		assert_bool(_has_property(config, field)) \
			.override_failure_message("в %s нет поля %s (plan.md, «Поля конфига AimConfig»)" % [AIM_CONFIG_PATH, field]) \
			.is_true()


func test_line_numbers_are_positive() -> void:
	if config == null:
		return
	for field: String in ["line_length", "width", "prediction_seconds"]:
		if not _require_field(config, field):
			continue
		assert_float(_float_field(config, field)) \
			.override_failure_message("поле %s > 0: линия и предсказание существуют (plan.md, «Поля конфига AimConfig»)" % field) \
			.is_greater(0.0)


func test_points_at_least_two() -> void:
	if config == null:
		return
	if not _require_field(config, "points"):
		return
	assert_int(_int_field(config, "points")) \
		.override_failure_message("точек линии >= 2: дуга, а не точка (plan.md, «Поля конфига AimConfig»)") \
		.is_greater_equal(2)


func test_alpha_is_transparent_but_visible() -> void:
	if config == null:
		return
	if not _require_field(config, "alpha"):
		return
	var alpha := _float_field(config, "alpha")
	assert_float(alpha) \
		.override_failure_message("карточка: линия полупрозрачная — alpha строго больше 0") \
		.is_greater(0.0)
	assert_float(alpha) \
		.override_failure_message("карточка: линия полупрозрачная — alpha строго меньше 1") \
		.is_less(1.0)


func test_line_length_fits_in_prediction_time() -> void:
	if config == null or diamond == null:
		return
	if not _require_field(config, "line_length"):
		return
	if not _require_field(config, "prediction_seconds"):
		return
	if not _require_field(diamond, "throw_speed"):
		return
	var line_length := _float_field(config, "line_length")
	var prediction_seconds := _float_field(config, "prediction_seconds")
	var throw_speed := _float_field(diamond, "throw_speed")
	var reach := throw_speed * prediction_seconds
	assert_float(line_length) \
		.override_failure_message("К1: line_length %.2f м не длиннее throw_speed * prediction_seconds = %.2f м — линия кончается по длине, а не всегда по времени" \
			% [line_length, reach]) \
		.is_less_equal(reach)


# --- Связь с пределом наклона вида ---------------------------------------------


func test_host_throw_limits_cover_view_pitch() -> void:
	if diamond == null or camera == null:
		return
	for field: String in ["throw_min_vertical", "throw_min_horizontal"]:
		if not _require_field(diamond, field):
			return
	if not _require_field(camera, "pitch_min_deg"):
		return
	var pitch_min_deg := _float_field(camera, "pitch_min_deg")
	var min_vertical := _float_field(diamond, "throw_min_vertical")
	var min_horizontal := _float_field(diamond, "throw_min_horizontal")
	# CameraRules: положительный pitch — вид ВВЕРХ (look(): мышь вверх → pitch_max), поэтому
	# самая нижняя законная вертикаль — sin(pitch_min_deg) = sin(-70°) = -0,94. Проверка через
	# -sin(pitch_max_deg) дала бы -0,42 и пропустила бы подрезку законного броска вниз.
	var lowest_legal_vertical := sin(deg_to_rad(pitch_min_deg))
	assert_float(min_vertical) \
		.override_failure_message("К2: законный бросок (взгляд до %.0f°) хост не подрезает: throw_min_vertical %.3f <= %.3f, иначе линия и полёт разойдутся" \
			% [pitch_min_deg, min_vertical, lowest_legal_vertical]) \
		.is_less_equal(lowest_legal_vertical)
	# Минимальная горизонталь законного вида — на самом крутом наклоне: cos(-70°) = 0,34.
	var smallest_legal_horizontal := cos(deg_to_rad(pitch_min_deg))
	assert_float(min_horizontal) \
		.override_failure_message("К2/К5: throw_min_horizontal %.3f <= минимальной горизонтали вида %.3f (cos 70°): иначе хост подрезает законный крутой бросок" \
			% [min_horizontal, smallest_legal_horizontal]) \
		.is_less_equal(smallest_legal_horizontal)


# --- Сцена персонажа -----------------------------------------------------------


func test_config_is_assigned_to_aim_node_in_player_scene() -> void:
	assert_bool(FileAccess.file_exists(PLAYER_SCENE_PATH)) \
		.override_failure_message("нет %s: узел Aim ставит программист (plan.md, «Файлы»)" % PLAYER_SCENE_PATH) \
		.is_true()
	if not FileAccess.file_exists(PLAYER_SCENE_PATH):
		return
	var scene := load(PLAYER_SCENE_PATH) as PackedScene
	assert_object(scene).override_failure_message("%s — сцена персонажа" % PLAYER_SCENE_PATH).is_not_null()
	if scene == null:
		return
	var player: Node = scene.instantiate()
	assert_object(player).is_not_null()
	if player == null:
		return
	var aim := player.get_node_or_null(^"Aim")
	assert_object(aim) \
		.override_failure_message("К1: в player.tscn нет узла Aim (PlayerAim) — линии прицела не из чего расти") \
		.is_not_null()
	if aim == null:
		player.free()
		return
	var assigned: Variant = aim.get(&"config")
	assert_object(assigned) \
		.override_failure_message("у узла Aim в player.tscn не назначен AimConfig") \
		.is_not_null()
	if assigned is Resource:
		assert_str((assigned as Resource).resource_path) \
			.override_failure_message("у узла Aim в player.tscn — именно %s" % AIM_CONFIG_PATH) \
			.is_equal(AIM_CONFIG_PATH)
	player.free()


# --- Помощники -----------------------------------------------------------------


func _load_config(path: String) -> Resource:
	assert_bool(FileAccess.file_exists(path)) \
		.override_failure_message("нет %s: конфиг создаёт программист (plan.md, «Файлы»)" % path) \
		.is_true()
	if not FileAccess.file_exists(path):
		return null
	var resource := load(path) as Resource
	assert_object(resource) \
		.override_failure_message("%s — ресурс (plan.md, «Файлы»)" % path) \
		.is_not_null()
	return resource


func _has_property(resource: Resource, field: String) -> bool:
	for info: Dictionary in resource.get_property_list():
		if StringName(info.get("name", &"")) == StringName(field):
			return true
	return false


func _require_field(resource: Resource, field: String) -> bool:
	var present := _has_property(resource, field)
	assert_bool(present) \
		.override_failure_message("в %s нет поля %s (plan.md, «Контракты»)" % [resource.resource_path, field]) \
		.is_true()
	return present


func _float_field(resource: Resource, field: String) -> float:
	if not _has_property(resource, field):
		return 0.0
	return float(resource.get(field))


func _int_field(resource: Resource, field: String) -> int:
	if not _has_property(resource, field):
		return 0
	return int(resource.get(field))
