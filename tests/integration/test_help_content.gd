extends GdUnitTestSuite
## Справка (DIA-7, DIA-39): все ключи ui.help.saves.* есть в locale/ru.po и используются
## в сцене справки (saves.md §6).

const HELP_KEYS: Array[String] = [
	"ui.help.saves.checkpoint",
	"ui.help.saves.keep",
	"ui.help.saves.start",
	"ui.help.saves.restart",
]
const SCENE_PATH := "res://scenes/ui/session_overlay.tscn"
const LOCALE_PATH := "res://locale/ru.po"


func test_help_keys_exist_in_locale() -> void:
	var text := FileAccess.get_file_as_string(LOCALE_PATH)
	assert_bool(not text.is_empty()).override_failure_message("ru.po читается").is_true()
	for key: String in HELP_KEYS:
		assert_bool(text.contains('msgid "%s"' % key)) \
			.override_failure_message("ключ %s есть в ru.po" % key).is_true()


func test_help_scene_uses_keys() -> void:
	var text := FileAccess.get_file_as_string(SCENE_PATH)
	assert_bool(not text.is_empty()).override_failure_message("сцена справки читается").is_true()
	for key: String in HELP_KEYS:
		assert_bool(text.contains(key)) \
			.override_failure_message("ключ %s используется в справке" % key).is_true()
