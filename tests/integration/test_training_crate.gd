extends GdUnitTestSuite
## Учебный ящик (DIA-13, T-32): структура, разрушение прячет меш и снимает коллизию,
## восстановление возвращает целым.

const CRATE_SCENE := preload("res://scenes/props/training_crate.tscn")
const CRATE_CONFIG := preload("res://data/training_crate_durability.tres")

var crate: TrainingCrate


func before_test() -> void:
	crate = auto_free(CRATE_SCENE.instantiate()) as TrainingCrate
	add_child(crate)


func test_is_static_body_on_world_layer() -> void:
	assert_int(crate.collision_layer).is_equal(1)
	assert_int(crate.collision_mask).is_equal(4)


func test_has_durability_component_with_crate_config() -> void:
	var component := DurabilityComponent.of(crate)
	assert_bool(component != null).is_true()
	assert_float(component.maximum()).is_equal(CRATE_CONFIG.max_durability)


func test_has_look_and_mesh() -> void:
	var mesh: MeshInstance3D = crate.get_node_or_null("Mesh") as MeshInstance3D
	assert_bool(mesh != null).is_true()
	var look: DurabilityLook = crate.get_node_or_null("DurabilityLook") as DurabilityLook
	assert_bool(look != null).is_true()


func test_destroy_hides_mesh_and_disables_collision() -> void:
	var component := DurabilityComponent.of(crate)
	var mesh: MeshInstance3D = crate.get_node("Mesh") as MeshInstance3D
	component.destroy()
	assert_bool(mesh.visible).is_false()
	assert_int(crate.collision_layer).is_equal(0)


func test_restore_shows_mesh_and_restores_collision() -> void:
	var component := DurabilityComponent.of(crate)
	var mesh: MeshInstance3D = crate.get_node("Mesh") as MeshInstance3D
	component.destroy()
	component.restore()
	assert_bool(mesh.visible).is_true()
	assert_int(crate.collision_layer).is_equal(1)
