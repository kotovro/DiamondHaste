extends GdUnitTestSuite
## DurabilityLook (DIA-13, T-32): красит меш по стадии прочности.

const CRATE_SCENE := preload("res://scenes/props/training_crate.tscn")


func test_material_follows_stage() -> void:
	var crate: TrainingCrate = auto_free(CRATE_SCENE.instantiate())
	add_child(crate)
	var mesh: MeshInstance3D = crate.get_node("Mesh") as MeshInstance3D
	var component := DurabilityComponent.of(crate)
	var look: DurabilityLook = crate.get_node("DurabilityLook") as DurabilityLook

	var intact := (mesh.material_override as StandardMaterial3D).albedo_color
	assert_bool(intact.is_equal_approx(look.config.color_for(Durability.Stage.INTACT))).is_true()

	component.apply_impact(component.config.min_impact_speed + 3.75)  # −30 ед.: 60→30, DAMAGED
	var damaged := (mesh.material_override as StandardMaterial3D).albedo_color
	assert_bool(damaged.is_equal_approx(look.config.color_for(Durability.Stage.DAMAGED))).is_true()


func test_broken_uses_broken_color() -> void:
	var crate: TrainingCrate = auto_free(CRATE_SCENE.instantiate())
	add_child(crate)
	var mesh: MeshInstance3D = crate.get_node("Mesh") as MeshInstance3D
	var component := DurabilityComponent.of(crate)
	var look: DurabilityLook = crate.get_node("DurabilityLook") as DurabilityLook

	component.destroy()
	var broken := (mesh.material_override as StandardMaterial3D).albedo_color
	assert_bool(broken.is_equal_approx(look.config.color_for(Durability.Stage.BROKEN))).is_true()
