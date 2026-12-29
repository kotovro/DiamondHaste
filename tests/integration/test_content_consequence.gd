extends GdUnitTestSuite
## Контент (DIA-10, замечание №5): в сценах не используется Obstacle.Consequence.NONE.
## NONE — «только тревога препятствия», но взводить такое препятствие снова некому:
## оно снимается с взвода до сброса от другой причины, и луч мигает бесконечно.

const CONTENT_SCENES: Array[String] = [
	"res://scenes/level/test_level.tscn",
	"res://scenes/sections/test_content.tscn",
]


func test_no_obstacle_uses_none_consequence() -> void:
	for scene_path: String in CONTENT_SCENES:
		var packed := load(ResourceUID.path_to_uid(scene_path)) as PackedScene
		assert_bool(packed != null).override_failure_message("сцена грузится: %s" % scene_path).is_true()
		if packed == null:
			continue
		var content := packed.instantiate()
		var beams := _laser_beams(content)
		assert_int(beams.size()).override_failure_message("в %s есть препятствия" % scene_path).is_greater(0)
		for beam: LaserBeam in beams:
			assert_int(beam.get_consequence()).override_failure_message(
				"%s: препятствие с Consequence.NONE — взводить снова некому" % scene_path
			).is_not_equal(Obstacle.Consequence.NONE)
		content.free()


func _laser_beams(root: Node) -> Array[LaserBeam]:
	var result: Array[LaserBeam] = []
	for node: Node in root.find_children("*", "", true, false):
		if node is LaserBeam:
			result.append(node as LaserBeam)
	return result
