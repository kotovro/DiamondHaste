extends GdUnitTestSuite
## Композиция модификаторов движения (DIA-55): множители перемножаются, запреты — И.

class FakeModifier extends Node:
	var speed := 1.0
	var jump := true
	var interact := true

	func speed_multiplier() -> float:
		return speed

	func can_jump() -> bool:
		return jump

	func can_interact_with_objects() -> bool:
		return interact


func _modifier(speed: float, jump: bool, interact: bool) -> FakeModifier:
	var modifier := auto_free(FakeModifier.new()) as FakeModifier
	modifier.speed = speed
	modifier.jump = jump
	modifier.interact = interact
	add_child(modifier)
	return modifier


func test_no_providers_means_neutral() -> void:
	var none: Array[Node] = []
	assert_float(MovementModifiers.speed_multiplier(none)).is_equal(1.0)
	assert_bool(MovementModifiers.can_jump(none)).is_true()
	assert_bool(MovementModifiers.can_interact_with_objects(none)).is_true()


func test_speed_multipliers_multiply() -> void:
	var providers: Array[Node] = [_modifier(0.5, true, true), _modifier(0.8, true, true)]
	assert_float(MovementModifiers.speed_multiplier(providers)).is_equal_approx(0.4, 0.0001)


func test_any_veto_blocks_jump() -> void:
	var providers: Array[Node] = [_modifier(1.0, true, true), _modifier(1.0, false, true)]
	assert_bool(MovementModifiers.can_jump(providers)).is_false()
	assert_bool(MovementModifiers.can_interact_with_objects(providers)).is_true()


func test_any_veto_blocks_interaction() -> void:
	var providers: Array[Node] = [_modifier(1.0, true, false)]
	assert_bool(MovementModifiers.can_interact_with_objects(providers)).is_false()


func test_freed_provider_is_skipped() -> void:
	var doomed := FakeModifier.new()
	add_child(doomed)
	var providers: Array[Node] = [doomed]
	doomed.free()
	assert_float(MovementModifiers.speed_multiplier(providers)).is_equal(1.0)
