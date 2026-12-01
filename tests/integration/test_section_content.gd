extends GdUnitTestSuite
## Пересоздание содержимого секции при сбросе (DIA-12, T-25): вместо «вернуть объекты
## в исходное состояние» Content удаляется и создаётся заново из той же сцены.

const CONTENT_SCENE := preload("res://scenes/sections/test_content.tscn")

var level: LevelRoot
var section: SectionRoot


func before_test() -> void:
	level = auto_free(LevelRoot.new()) as LevelRoot
	level.name = "Level"
	var config := SectionConfig.new()
	config.reset_delay = 0.05
	level.config = config
	section = SectionRoot.new()
	section.name = "Section"
	section.section_id = "s1"
	level.add_child(section)
	add_child(level)


func test_reset_recreates_content_and_recollects_obstacles() -> void:
	section.content_scene = CONTENT_SCENE
	assert_bool(section.recreate_content()).override_failure_message("сцена содержимого задана").is_true()
	var old := section.content()
	assert_object(old).is_not_null()
	assert_str(old.name).is_equal("Content")
	assert_int(section.obstacles().size()).override_failure_message("препятствия найдены в Content").is_equal(1)

	level.report_caught(SectionReset.Cause.PLAYER_CAUGHT, 1)
	var fresh := await _wait_new_content(old)
	assert_object(fresh).override_failure_message("после сброса Content пересоздан").is_not_null()
	assert_bool(fresh != old).override_failure_message("это новый узел, а не старый").is_true()
	assert_str(fresh.name).override_failure_message("имя узла прежнее — пути RPC совпадают").is_equal("Content")
	assert_int(section.obstacles().size()).override_failure_message("препятствия собраны заново").is_equal(1)
	assert_bool(fresh.is_inside_tree()).is_true()


func test_without_content_scene_falls_back_to_arming() -> void:
	section.content_scene = null
	assert_bool(section.recreate_content()).override_failure_message("без сцены — откат").is_false()
	assert_object(section.content()).is_null()


func _wait_new_content(old: Node) -> Node:
	for i in 240:
		var current := section.content()
		if current != null and current != old:
			return current
		await get_tree().physics_frame
	return null
