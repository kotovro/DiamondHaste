extends GdUnitTestSuite
## Содержимое скинов: каталог `data/skins/*.tres`, модель и сцена персонажа сходятся.
## Тест держит контракт «слот = имя материала в .glb»: переименовали слот в Blender —
## здесь падение, а не молча некрашеный персонаж.


const CATALOG_PATH := "res://data/skins/catalog.tres"
const MODEL_PATH := "res://assets/models/character_thief.glb"
const PLAYER_SCENE := preload("uid://dcmb4jjjgtljl")

var catalog: SkinCatalog


func before_test() -> void:
	catalog = load(ResourceUID.path_to_uid(CATALOG_PATH)) as SkinCatalog


func test_catalog_is_skin_catalog() -> void:
	assert_object(catalog) \
		.override_failure_message("%s — ресурс SkinCatalog" % CATALOG_PATH) \
		.is_not_null()


func test_catalog_has_complete_host_and_client_skins() -> void:
	assert_bool(catalog.is_complete()) \
		.override_failure_message("у скинов хоста и клиента заданы Mask и Accent") \
		.is_true()
	assert_str(String(catalog.for_peer(1).id)).is_equal("host")
	assert_str(String(catalog.for_peer(2).id)).is_equal("client")


func test_players_are_told_apart_by_accent_color() -> void:
	var host := catalog.for_peer(1).color_for(&"Accent")
	var client := catalog.for_peer(2).color_for(&"Accent")
	var delta := host - client
	var distance := Vector3(delta.r, delta.g, delta.b).length()
	assert_float(distance) \
		.override_failure_message("цвет-слот игроков различается в кадре (REFERENCES.md, §4)") \
		.is_greater(0.3)


func test_model_materials_are_the_skin_slots() -> void:
	var slots := _model_slots()
	assert_bool(slots.has(&"Mask")) \
		.override_failure_message("в модели есть слот Mask: %s" % [slots]) \
		.is_true()
	assert_bool(slots.has(&"Accent")) \
		.override_failure_message("в модели есть слот Accent: %s" % [slots]) \
		.is_true()
	for skin: CharacterSkin in catalog.all():
		for slot_name: String in skin.slots():
			var slot := StringName(slot_name)
			if slot == &"Mask" or slot == &"Accent":
				continue
			assert_bool(slots.has(slot)) \
				.override_failure_message("слот %s из скина %s есть в модели" % [slot, skin.id]) \
				.is_true()


func test_player_scene_applies_skin_to_the_model() -> void:
	var player := PLAYER_SCENE.instantiate()
	auto_free(player)
	var applier := player.get_node_or_null("Body/Pose/Skin") as CharacterSkinApplier
	assert_object(applier) \
		.override_failure_message("в player.tscn узел Body/Pose/Skin — CharacterSkinApplier") \
		.is_not_null()
	assert_int(applier.meshes().size()) \
		.override_failure_message("аппликатор видит меши модели") \
		.is_greater(0)


func _model_slots() -> Array[StringName]:
	var result: Array[StringName] = []
	var model: Node = (load(ResourceUID.path_to_uid(MODEL_PATH)) as PackedScene).instantiate()
	if model == null:
		return result
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		if mesh == null:
			continue
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface)
			if material != null and not material.resource_name.is_empty():
				result.append(StringName(material.resource_name))
	model.free()
	return result
