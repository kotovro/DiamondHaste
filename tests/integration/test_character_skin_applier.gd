extends GdUnitTestSuite
## Наложение скина на меши (CharacterSkinApplier): копии материалов у экземпляра,
## повторное применение не размножает материалы, чужие слоты не трогаются.


func _mesh_root(slot: StringName, base_color: Color) -> MeshInstance3D:
	var root := Node3D.new()
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.resource_name = slot
	material.albedo_color = base_color
	box.surface_set_material(0, material)
	mesh.mesh = box
	root.add_child(mesh)
	add_child(root)
	auto_free(root)
	return mesh


func _skin(slot: StringName, color: Color) -> CharacterSkin:
	var skin := CharacterSkin.new()
	skin.id = &"test"
	skin.colors = {slot: color}
	return skin


func _applier(mesh: MeshInstance3D) -> CharacterSkinApplier:
	var applier := CharacterSkinApplier.new()
	applier.model = mesh.get_parent() as Node3D
	add_child(applier)
	auto_free(applier)
	return applier


func test_apply_sets_surface_color_without_touching_the_shared_material() -> void:
	var mesh := _mesh_root(&"Mask", Color(0.2, 0.2, 0.2))
	var applier := _applier(mesh)
	applier.apply(_skin(&"Mask", Color(0.1, 0.3, 0.7)))
	var override := mesh.get_surface_override_material(0) as StandardMaterial3D
	assert_object(override).override_failure_message("у экземпляра своя копия материала").is_not_null()
	assert_bool(override.albedo_color.is_equal_approx(Color(0.1, 0.3, 0.7))) \
		.override_failure_message("цвет слота применён").is_true()
	var shared := mesh.mesh.surface_get_material(0) as StandardMaterial3D
	assert_bool(shared.albedo_color.is_equal_approx(Color(0.2, 0.2, 0.2))) \
		.override_failure_message("общий материал .glb не перекрашен").is_true()


func test_second_apply_reuses_the_same_material_copy() -> void:
	var mesh := _mesh_root(&"Accent", Color(0.5, 0.5, 0.5))
	var applier := _applier(mesh)
	applier.apply(_skin(&"Accent", Color(0.85, 0.45, 0.1)))
	var first := mesh.get_surface_override_material(0) as StandardMaterial3D
	applier.apply(_skin(&"Accent", Color(0.16, 0.42, 0.85)))
	var second := mesh.get_surface_override_material(0) as StandardMaterial3D
	assert_object(second).is_same(first)
	assert_bool(second.albedo_color.is_equal_approx(Color(0.16, 0.42, 0.85))) \
		.override_failure_message("смена скина перекрашивает ту же копию").is_true()


func test_slot_missing_in_skin_keeps_material_color() -> void:
	var mesh := _mesh_root(&"Boots", Color(0.04, 0.04, 0.05))
	var applier := _applier(mesh)
	applier.apply(_skin(&"Accent", Color.ORANGE))
	var override := mesh.get_surface_override_material(0) as StandardMaterial3D
	assert_bool(override.albedo_color.is_equal_approx(Color(0.04, 0.04, 0.05))) \
		.override_failure_message("слот не задан в скине — цвет из .glb").is_true()


func test_slot_of_reports_glb_material_name() -> void:
	var mesh := _mesh_root(&"Mask", Color.WHITE)
	var applier := _applier(mesh)
	assert_str(String(applier.slot_of(mesh, 0))).is_equal("Mask")
	assert_str(String(applier.slot_of(mesh, 5))).is_equal("")


func test_clear_removes_overrides() -> void:
	var mesh := _mesh_root(&"Mask", Color(0.2, 0.2, 0.2))
	var applier := _applier(mesh)
	applier.apply(_skin(&"Mask", Color.RED))
	assert_object(mesh.get_surface_override_material(0)).is_not_null()
	applier.clear()
	assert_object(mesh.get_surface_override_material(0)).is_null()
	assert_object(applier.current()).is_null()


func test_overrides_live_only_while_the_node_is_in_the_tree() -> void:
	var mesh := _mesh_root(&"Mask", Color(0.2, 0.2, 0.2))
	var applier := _applier(mesh)
	var skin := _skin(&"Mask", Color.BLUE)
	applier.apply(skin)
	assert_object(mesh.get_surface_override_material(0)).is_not_null()

	remove_child(applier)
	assert_object(mesh.get_surface_override_material(0)) \
		.override_failure_message("вне дерева копии материалов снимаются") \
		.is_null()

	add_child(applier)
	var restored := mesh.get_surface_override_material(0) as StandardMaterial3D
	assert_object(restored) \
		.override_failure_message("вернулись в дерево — скин применён снова") \
		.is_not_null()
	assert_bool(restored.albedo_color.is_equal_approx(Color.BLUE)).is_true()


func test_flash_is_emission_and_keeps_skin_color() -> void:
	var mesh := _mesh_root(&"Accent", Color(0.85, 0.45, 0.1))
	var applier := _applier(mesh)
	applier.apply(_skin(&"Accent", Color(0.85, 0.45, 0.1)))
	var skin_color := Color(0.85, 0.45, 0.1)

	applier.set_flash(Color(1.0, 0.9, 0.2), 0.55)
	var flashed := mesh.get_surface_override_material(0) as StandardMaterial3D
	assert_bool(flashed.emission_enabled).override_failure_message("вспышка — свечение").is_true()
	assert_float(flashed.emission_energy_multiplier).is_equal_approx(0.55, 0.001)
	assert_bool(flashed.albedo_color.is_equal_approx(skin_color)) \
		.override_failure_message("цвет скина не подменяется (модель не «желтеет»)") \
		.is_true()

	applier.clear_flash()
	assert_bool(flashed.emission_enabled) \
		.override_failure_message("после поимки свечение снято") \
		.is_false()


func test_current_reports_applied_skin() -> void:
	var mesh := _mesh_root(&"Mask", Color.WHITE)
	var applier := _applier(mesh)
	var skin := _skin(&"Mask", Color.BLUE)
	applier.apply(skin)
	assert_object(applier.current()).is_same(skin)
	assert_str(String(applier.skin_id())).is_equal("test")
