extends GdUnitTestSuite
## Поза персонажа под анимацией: после ретаргета UAL тело стоит, а не лежит на боку.
##
## Так уже ломалось дважды: 2026-11-30 (другой roll костей у ручного рига, коммит b21be8e) и
## 2026-12-05 (новый меш на том же скелете: у UAL корневая кость развёрнута на -90°, а клип
## её не анимирует — без поправки rest-поз тело падало). Тест держит сам результат «стоит».

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
## Сколько физических кадров дать аниматору, чтобы клип Idle встал.
const WARMUP_FRAMES := 20


func test_animated_character_stands_upright() -> void:
	var player := PLAYER_SCENE.instantiate()
	auto_free(player)
	player.name = "1"
	add_child(player)
	for i in WARMUP_FRAMES:
		await get_tree().physics_frame

	var skeleton := _skeleton(player)
	assert_object(skeleton).override_failure_message("у персонажа есть Skeleton3D").is_not_null()
	# Позы костей — в системе скелета: персонаж в тесте падает (пола нет), и мировая
	# позиция таза уходит вниз, а нас интересует именно ориентация тела.
	var head := _bone_pose(skeleton, "DEF-head")
	var hips := _bone_pose(skeleton, "DEF-hips")
	var rise := head.y - hips.y
	assert_float(rise) \
		.override_failure_message("голова выше бёдер: персонаж стоит, а не лежит (%s)" % [rise]) \
		.is_greater(0.3)
	assert_float(hips.y) \
		.override_failure_message("таз на высоте скелета, а не на полу (%s)" % [hips.y]) \
		.is_greater(0.4)


func _skeleton(node: Node) -> Skeleton3D:
	for child: Node in node.find_children("*", "Skeleton3D", true, false):
		return child as Skeleton3D
	return null


func _bone_pose(skeleton: Skeleton3D, bone: String) -> Vector3:
	var index := skeleton.find_bone(bone)
	if index < 0:
		return Vector3.ZERO
	return skeleton.get_bone_global_pose(index).origin
