extends GdUnitTestSuite
## Ресурсы проекта адресуются UID Godot, а не `res://`-путями (ARCHITECTURE.md, «Ресурсы и UID»).
## Контракт держит: UID в заголовках сцен/ресурсов, UID у каждого `ext_resource`, UID-файлы
## скриптов и отсутствие загрузки по пути в `load()`/`preload()`.


const RESOURCE_ROOTS: Array[String] = [
	"res://scenes",
	"res://data",
	"res://assets/materials",
]
const ROOT_RESOURCES: Array[String] = ["res://default_bus_layout.tres"]
const CODE_ROOTS: Array[String] = ["res://scripts", "res://tests"]
const UID_PATTERN := "uid://[a-z0-9]+"
const EXT_RESOURCE_UID_PATTERN := "\\buid=\"(uid://[a-z0-9]+)\""
const EXT_RESOURCE_PATH_PATTERN := "\\bpath=\"(res://[^\"]+)\""
const DIRECT_LOAD_PATTERN := "(?:preload|load)\\(\"res://"


func test_text_resources_have_uid_in_header() -> void:
	var uid_re := RegEx.new()
	uid_re.compile(UID_PATTERN)
	for path: String in _resource_files():
		var header := FileAccess.get_file_as_string(path).get_slice("\n", 0)
		assert_bool(uid_re.search(header) != null) \
			.override_failure_message(
				"нет uid в заголовке %s: ресурс не адресуется по UID" % path
			).is_true()


func test_ext_resources_reference_by_uid() -> void:
	var uid_re := RegEx.new()
	uid_re.compile(EXT_RESOURCE_UID_PATTERN)
	var path_re := RegEx.new()
	path_re.compile(EXT_RESOURCE_PATH_PATTERN)
	for path: String in _resource_files():
		for line: String in FileAccess.get_file_as_string(path).split("\n"):
			if not line.begins_with("[ext_resource "):
				continue
			var uid_match := uid_re.search(line)
			var path_match := path_re.search(line)
			assert_bool(path_match != null) \
				.override_failure_message("%s: ext_resource без path — не проверить цель" % path) \
				.is_true()
			assert_bool(uid_match != null) \
				.override_failure_message("%s: ext_resource без uid: %s" % [path, line]) \
				.is_true()
			if path_match == null or uid_match == null:
				continue
			var target := path_match.get_string(1)
			var uid := uid_match.get_string(1)
			assert_str(ResourceUID.path_to_uid(target)) \
				.override_failure_message(
					"%s: uid %s не совпадает с UID цели %s" % [path, uid, target]
				).is_equal(uid)


func test_scripts_have_uid_sidecar() -> void:
	for path: String in _code_files():
		var uid_path := path + ".uid"
		assert_bool(FileAccess.file_exists(uid_path)) \
			.override_failure_message("нет %s рядом со скриптом" % uid_path) \
			.is_true()
		if not FileAccess.file_exists(uid_path):
			continue
		var uid := FileAccess.get_file_as_string(uid_path).strip_edges()
		assert_bool(uid.begins_with("uid://")) \
			.override_failure_message("%s не содержит uid://" % uid_path) \
			.is_true()
		assert_str(ResourceUID.path_to_uid(path)) \
			.override_failure_message("UID %s не зарегистрирован для %s" % [uid, path]) \
			.is_equal(uid)


func test_code_does_not_load_by_path() -> void:
	var direct_re := RegEx.new()
	direct_re.compile(DIRECT_LOAD_PATTERN)
	for path: String in _code_files():
		var source := FileAccess.get_file_as_string(path)
		assert_bool(direct_re.search(source) == null) \
			.override_failure_message(
				"%s: load()/preload() по res://-пути; нужен uid://" % path
			).is_true()


func test_project_settings_point_by_uid() -> void:
	var main_scene := str(ProjectSettings.get_setting("application/run/main_scene"))
	assert_bool(main_scene.begins_with("uid://")) \
		.override_failure_message(
			"application/run/main_scene = %s, нужен uid://" % main_scene
		).is_true()
	var network := str(ProjectSettings.get_setting("autoload/Network"))
	assert_bool(network.begins_with("*uid://")) \
		.override_failure_message("autoload/Network = %s, нужен *uid://" % network) \
		.is_true()


func _resource_files() -> PackedStringArray:
	var result: PackedStringArray = []
	for root: String in RESOURCE_ROOTS:
		result.append_array(TestWorld.list_files(root, ".tscn"))
		result.append_array(TestWorld.list_files(root, ".tres"))
	for resource: String in ROOT_RESOURCES:
		result.append(resource)
	return result


func _code_files() -> PackedStringArray:
	var result: PackedStringArray = []
	for root: String in CODE_ROOTS:
		result.append_array(TestWorld.list_files(root, ".gd"))
	return result
