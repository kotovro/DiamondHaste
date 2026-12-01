extends GdUnitTestSuite
## Порядок чекпоинтов (DIA-7, saves.md §2).

var route: CheckpointRoute


func before_test() -> void:
	route = CheckpointRoute.new(PackedStringArray(["start", "steps", "vault"]))


func test_index_of_returns_position_or_minus_one() -> void:
	assert_int(route.index_of("start")).is_equal(0)
	assert_int(route.index_of("steps")).is_equal(1)
	assert_int(route.index_of("vault")).is_equal(2)
	assert_int(route.index_of("unknown")).is_equal(-1)


func test_farther_by_route_order() -> void:
	assert_str(route.farther("start", "steps")).is_equal("steps")
	assert_str(route.farther("vault", "steps")).is_equal("vault")
	assert_str(route.farther("steps", "steps")).is_equal("steps")
	# Неизвестный считается хранилищем (первым).
	assert_str(route.farther("unknown", "steps")).is_equal("steps")


func test_range_to_from_store_inclusive() -> void:
	assert_bool(route.range_to("steps") == PackedStringArray(["start", "steps"])).is_true()
	assert_bool(route.range_to("vault") == PackedStringArray(["start", "steps", "vault"])).is_true()
	assert_bool(route.range_to("unknown").is_empty()).is_true()


func test_finale_is_last_id() -> void:
	assert_bool(route.is_finale("vault")).is_true()
	assert_bool(route.is_finale("steps")).is_false()
	assert_bool(CheckpointRoute.new().is_finale("vault")).is_false()
