extends GdUnitTestSuite
## Скин персонажа и каталог скинов (два цвет-слота): чистая логика, без узлов и сцены.


func _make_skin(skin_id: StringName, mask: Color, accent: Color) -> CharacterSkin:
	var skin := CharacterSkin.new()
	skin.id = skin_id
	skin.colors = {&"Mask": mask, &"Accent": accent}
	return skin


func _catalog(host: CharacterSkin, client: CharacterSkin) -> SkinCatalog:
	var catalog := SkinCatalog.new()
	catalog.host = host
	catalog.client = client
	return catalog


func test_color_for_returns_slot_color() -> void:
	var skin := _make_skin(&"host", Color(0.1, 0.3, 0.7), Color(0.85, 0.45, 0.1))
	assert_bool(skin.color_for(&"Accent").is_equal_approx(Color(0.85, 0.45, 0.1))) \
		.override_failure_message("Accent берётся из скина").is_true()


func test_color_for_falls_back_for_missing_slot() -> void:
	var skin := _make_skin(&"host", Color.BLUE, Color.ORANGE)
	var fallback := Color(0.4, 0.4, 0.4)
	assert_bool(skin.color_for(&"Boots", fallback).is_equal_approx(fallback)) \
		.override_failure_message("слота нет — материал остаётся как в .glb").is_true()
	assert_bool(skin.has_color(&"Boots")).is_false()


func test_skin_is_complete_only_with_required_slots() -> void:
	var full := _make_skin(&"host", Color.BLUE, Color.ORANGE)
	assert_bool(full.is_complete()).is_true()
	var partial := CharacterSkin.new()
	partial.colors = {&"Mask": Color.BLUE}
	assert_bool(partial.is_complete()) \
		.override_failure_message("Mask и Accent обязательны: тест содержимого").is_false()


func test_title_uses_display_name_then_id() -> void:
	var skin := _make_skin(&"host", Color.BLUE, Color.ORANGE)
	assert_str(skin.title()).is_equal("host")
	skin.display_name = "Хост"
	assert_str(skin.title()).is_equal("Хост")


func test_slots_are_sorted_names() -> void:
	var skin := _make_skin(&"host", Color.BLUE, Color.ORANGE)
	var slots := skin.slots()
	assert_int(slots.size()).is_equal(2)
	assert_bool(slots.has("Mask")).override_failure_message("слот Mask на месте: %s" % [slots]).is_true()
	assert_bool(slots.has("Accent")).override_failure_message("слот Accent на месте: %s" % [slots]).is_true()
	assert_str(slots[0]).override_failure_message("слоты по алфавиту: %s" % [slots]).is_equal("Accent")
	assert_str(slots[1]).override_failure_message("слоты по алфавиту: %s" % [slots]).is_equal("Mask")


func test_catalog_gives_host_and_client_skins() -> void:
	var host := _make_skin(&"host", Color.BLUE, Color.ORANGE)
	var client := _make_skin(&"client", Color.BLUE, Color.CYAN)
	var catalog := _catalog(host, client)
	assert_object(catalog.for_peer(1)).is_same(host)
	assert_object(catalog.for_peer(2)).is_same(client)
	assert_object(catalog.for_peer(42)) \
		.override_failure_message("неизвестный peer получает клиентский скин, а не пустоту") \
		.is_same(client)


func test_catalog_falls_back_when_one_side_is_empty() -> void:
	var host := _make_skin(&"host", Color.BLUE, Color.ORANGE)
	var catalog := _catalog(host, null)
	assert_object(catalog.for_peer(2)).is_same(host)


func test_empty_catalog_returns_null() -> void:
	var catalog := SkinCatalog.new()
	assert_object(catalog.for_peer(1)).is_null()
	assert_bool(catalog.is_complete()).is_false()


func test_catalog_by_id_and_all() -> void:
	var host := _make_skin(&"host", Color.BLUE, Color.ORANGE)
	var client := _make_skin(&"client", Color.BLUE, Color.CYAN)
	var catalog := _catalog(host, client)
	assert_object(catalog.by_id(&"client")).is_same(client)
	assert_object(catalog.by_id(&"nope")).is_null()
	assert_int(catalog.all().size()).is_equal(2)
	assert_bool(catalog.is_complete()).is_true()
