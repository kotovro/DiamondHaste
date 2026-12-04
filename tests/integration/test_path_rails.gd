extends GdUnitTestSuite
## Направляющие подвижного объекта (coverage-analysis §6, DIA-14): две полосы вдоль `travel`,
## длину берут у соседнего PathMover, на геймплей не влияют — проверяем только вид.

func test_rails_take_travel_from_the_mover_and_are_built() -> void:
	var root := _root_with_mover(Vector3(4.0, 0.0, 0.0))
	var rails := _rails()
	rails.thickness = 0.06
	rails.color = Color(0.2, 0.8, 1.0, 0.5)
	rails.gauge = 0.5
	root.add_child(rails)
	assert_float(rails.travel.x).override_failure_message(
		"длину держит PathMover, а не второй экземпляр числа").is_equal_approx(4.0, 0.001)
	var rails_meshes := _mesh_children(rails)
	assert_int(rails_meshes.size()).is_equal(2)
	for mesh: MeshInstance3D in rails_meshes:
		var size := (mesh.mesh as BoxMesh).size
		assert_float(size.x).is_equal_approx(4.0, 0.001)
		assert_float(size.y).is_equal_approx(0.06, 0.001)
		assert_float(size.z).is_equal_approx(0.06, 0.001)
		assert_object(mesh.material_override).is_not_null()


func test_rails_are_offset_to_both_sides_of_the_path() -> void:
	var root := _root_with_mover(Vector3(4.0, 0.0, 0.0))
	var rails := _rails()
	rails.gauge = 0.5
	rails.color = Color(0.2, 0.8, 1.0, 0.5)
	root.add_child(rails)
	var rails_meshes := _mesh_children(rails)
	var first := rails_meshes[0] as MeshInstance3D
	var second := rails_meshes[1] as MeshInstance3D
	assert_float(first.position.x).override_failure_message(
		"полоса идёт от исходной точки до конца хода").is_equal_approx(2.0, 0.001)
	assert_float(first.position.z).is_equal_approx(-0.5, 0.001)
	assert_float(second.position.z).is_equal_approx(0.5, 0.001)
	assert_float(first.position.y).override_failure_message(
		"полосы чуть над полом, чтобы не тонули").is_equal_approx(0.02, 0.001)
	var material := first.material_override as StandardMaterial3D
	assert_float(material.albedo_color.a).override_failure_message(
		"цвет и прозрачность берутся из @export").is_equal_approx(0.5, 0.001)


func test_vertical_travel_still_builds_two_rails() -> void:
	var root := _root_with_mover(Vector3(0.0, 3.0, 0.0))
	var rails := _rails()
	root.add_child(rails)
	var rails_meshes := _mesh_children(rails)
	assert_int(rails_meshes.size()).override_failure_message(
		"при ходе вверх «вправо» тоже находится").is_equal(2)
	assert_float((rails_meshes[0].mesh as BoxMesh).size.x).is_equal_approx(3.0, 0.001)


func test_zero_travel_builds_nothing() -> void:
	var root := Node3D.new()
	add_child(root)
	auto_free(root)
	var rails := _rails()
	rails.travel = Vector3.ZERO
	root.add_child(rails)
	assert_array(_mesh_children(rails)).override_failure_message(
		"без хода направляющих нет").is_empty()


func _root_with_mover(travel: Vector3) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	auto_free(root)
	var mover := PathMover.new()
	mover.name = "PathMover"
	mover.travel = travel
	root.add_child(mover)
	return root


## Направляющие без родителя: свойства задаются до add_child, потому что меши строит _ready.
func _rails() -> PathRails:
	var rails := PathRails.new()
	rails.travel = Vector3(1.0, 0.0, 0.0)  # намеренно другое: _ready обязан взять у мувера
	rails.thickness = 0.03
	rails.gauge = 0.35
	auto_free(rails)
	return rails


func _mesh_children(rails: PathRails) -> Array:
	var out: Array = []
	for child: Node in rails.get_children():
		if child is MeshInstance3D:
			out.append(child)
	return out
