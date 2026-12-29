extends GdUnitTestSuite
## Содержимое data/camera_config.tres и scenes/player/player.tscn (DIA-1).
## Проверяются связи чисел (near < минимум пружины, минимум < длина пружины сцены),
## а не конкретные заглушки: подбор на H3 не должен красить тесты.

const CONFIG_PATH := "res://data/camera_config.tres"
const PLAYER_SCENE := preload("uid://dcmb4jjjgtljl")
## Слой players (ARCHITECTURE.md): его не должно быть в маске пружины (decision-02 B).
const PLAYER_LAYER := 2

var config: CameraConfig


func before_test() -> void:
	config = load(ResourceUID.path_to_uid(CONFIG_PATH)) as CameraConfig


func test_config_is_camera_config() -> void:
	assert_object(config) \
		.override_failure_message("%s — ресурс CameraConfig" % CONFIG_PATH) \
		.is_not_null()


func test_config_is_assigned_to_player_camera() -> void:
	var player := _scene_player()
	var view := player.get_node("Camera") as PlayerCamera
	assert_object(view).override_failure_message("в player.tscn есть компонент Camera").is_not_null()
	assert_object(view.config) \
		.override_failure_message("у Camera в player.tscn назначен конфиг камеры") \
		.is_not_null()
	assert_str(view.config.resource_path) \
		.override_failure_message("конфиг камеры персонажа — %s" % CONFIG_PATH) \
		.is_equal(CONFIG_PATH)
	player.free()


func test_all_fix_numbers_are_in_the_config() -> void:
	assert_float(config.hide_self_distance) \
		.override_failure_message("порог своей модели (decision-01 A) > 0: правило включено") \
		.is_greater(0.0)
	assert_float(config.hide_partner_distance) \
		.override_failure_message("порог напарника (decision-02 B) > 0") \
		.is_greater(0.0)
	assert_float(config.min_spring_length) \
		.override_failure_message("минимальная длина пружины > 0") \
		.is_greater(0.0)
	assert_float(config.shoulder_offset) \
		.override_failure_message("плечо > 0: камера смещена вбок от оси пружины") \
		.is_greater(0.0)
	assert_float(config.spring_radius) \
		.override_failure_message("радиус сферы пружины > 0") \
		.is_greater(0.0)
	assert_float(config.near_plane) \
		.override_failure_message("near камеры > 0") \
		.is_greater(0.0)


func test_near_is_closer_than_min_spring_length() -> void:
	assert_float(config.near_plane) \
		.override_failure_message("К4: near %.3f м меньше минимума пружины %.2f м — ближняя плоскость не срезает то, что перед камерой" \
			% [config.near_plane, config.min_spring_length]) \
		.is_less(config.min_spring_length)


func test_min_spring_length_is_shorter_than_scene_spring_length() -> void:
	var spring_length := _scene_spring_length()
	assert_float(spring_length) \
		.override_failure_message("длина пружины в сцене положительна") \
		.is_greater(0.0)
	assert_float(config.min_spring_length) \
		.override_failure_message("минимум %.2f м меньше длины пружины сцены %.2f м — пружине есть куда сжиматься" \
			% [config.min_spring_length, spring_length]) \
		.is_less(spring_length)


func test_spring_mask_is_world_only() -> void:
	var player := _scene_player()
	var spring := player.get_node("Camera/Pivot/SpringArm3D") as SpringArm3D
	assert_int(spring.collision_mask) \
		.override_failure_message("К2/decision-02 B: маска пружины — только world (1), без players") \
		.is_equal(1)
	assert_int(spring.collision_mask & PLAYER_LAYER) \
		.override_failure_message("слой players (2) не должен попадать в маску пружины") \
		.is_equal(0)
	player.free()


func test_spring_radius_is_positive() -> void:
	assert_float(config.spring_radius) \
		.override_failure_message("радиус сферы пружины из конфига > 0") \
		.is_greater(0.0)


func _scene_player() -> Player:
	return PLAYER_SCENE.instantiate() as Player


func _scene_spring_length() -> float:
	var player := _scene_player()
	var spring := player.get_node("Camera/Pivot/SpringArm3D") as SpringArm3D
	var length := spring.spring_length
	player.free()
	return length
