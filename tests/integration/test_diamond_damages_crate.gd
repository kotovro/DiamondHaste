extends GdUnitTestSuite
## «Кто бьёт по ящику» (DIA-13, T-32): алмаз повреждает тело с прочностью, которого касается.
## Логика вынесена в Diamond._damage_bodies — тестируется без физики (contact_monitor и
## get_colliding_bodies проверяются в двухоконной проверке).

const DIAMOND_SCENE := preload("res://scenes/props/diamond.tscn")
const CRATE_SCENE := preload("res://scenes/props/training_crate.tscn")


func test_damages_body_with_durability_component() -> void:
	var diamond: Diamond = auto_free(DIAMOND_SCENE.instantiate()) as Diamond
	add_child(diamond)
	var crate: TrainingCrate = auto_free(CRATE_SCENE.instantiate()) as TrainingCrate
	add_child(crate)
	var component := DurabilityComponent.of(crate)
	var start := component.maximum()

	diamond._damage_bodies(10.0, [crate])
	assert_float(component.current()).is_less(start)


func test_ignores_body_without_component() -> void:
	var diamond: Diamond = auto_free(DIAMOND_SCENE.instantiate()) as Diamond
	add_child(diamond)
	var floor: StaticBody3D = auto_free(TestWorld.make_floor(10.0)) as StaticBody3D
	add_child(floor)

	diamond._damage_bodies(10.0, [floor])
	assert_float(diamond.durability_value).override_failure_message("пол без прочности не трогает алмаз") \
		.is_equal(diamond.max_durability())
