extends GdUnitTestSuite
## Слой Authority: кто хост в сети узла; подмена роли для тестов.

const DIAMOND_DURABILITY := preload("res://data/diamond_durability.tres")


func test_fake_authority_returns_hosting() -> void:
	var authority := FakeAuthority.new()
	var node := auto_free(Node.new()) as Node
	assert_bool(authority.is_host(node)).is_true()
	authority.hosting = false
	assert_bool(authority.is_host(node)).is_false()


func test_real_authority_in_offline_tree_is_host() -> void:
	var node := auto_free(Node.new()) as Node
	add_child(node)
	assert_bool(Authority.new().is_host(node)).override_failure_message(
		"одиночный offline-пир — хост").is_true()


func test_bind_authority_replaces_host_role() -> void:
	var component := auto_free(DurabilityComponent.new()) as DurabilityComponent
	component.config = DIAMOND_DURABILITY
	var authority := FakeAuthority.new()
	authority.hosting = false
	component.bind_authority(authority)
	add_child(component)
	var logs := SignalLog.watch(component)
	assert_float(component.apply_impact(6.0)).override_failure_message(
		"клиент не наносит урон").is_equal(0.0)
	assert_float(component.current()).is_equal(component.maximum())
	assert_int(logs.count("damaged")).is_equal(0)
