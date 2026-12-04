extends GdUnitTestSuite
## Контент-тест локализации (DIA-17, техрешение T-39; plan.md DIA-5, «DIA-10» и «Тесты»).
##
## Контракт:
## - в настройках проекта есть локаль ru: `locale/ru.po` в translations и fallback = "ru";
## - каждый ключ `tr("…")` / `TranslationServer.translate("…")` из `scripts/**/*.gd` есть
##   в `locale/ru.po` с непустым msgstr (translate — тот же поиск, доступный в static);
## - каждый текст-ключ сцены (`ui.*` / `hud.*` в свойствах text, title, placeholder_text,
##   tooltip_text) есть в `locale/ru.po`;
## - в строках для игрока нет кириллицы: в скриптах — в строковых литералах, в сценах — в
##   свойствах text, title, placeholder_text, tooltip_text. Комментарии, отладочный вывод
##   (print/push_warning/…), сообщения assert и подписи инспектора (@export_group)
##   исключены: игрок их не видит.
##
## Исходный язык игры — ru, поэтому кириллица живёт только в `locale/ru.po`, а текст для
## игрока задаётся ключом (TEAM.md, «Чего не делать никогда»; plan.md, «DIA-10»).
## Тест не зависит от конкретного списка ключей: проверяются инварианты, а не набор.
## Разбор .po: msgid/msgstr с продолжениями; у plural-записи (msgid_plural, msgstr[0])
## перевод берётся из msgstr[0]; контекст (msgctxt) код игры не использует.

const PO_PATH := "res://locale/ru.po"
const SCRIPTS_ROOT := "res://scripts"
const SCENES_ROOT := "res://scenes"
const TRANSLATIONS_SETTING := "internationalization/locale/translations"
const FALLBACK_SETTING := "internationalization/locale/fallback"
const EXPECTED_FALLBACK := "ru"
## Вид HUD — единственное место, где ключ приходит из HudMessage (его ключи проверяет
## tests/unit/test_hud_formatter.gd и тест StringName-ключей ниже).
const HUD_VIEW_PATH := "res://scripts/ui/hud.gd"
const HUD_VIEW_DYNAMIC_ARGS := ["message.key", "arg"]
## Второй вид на границе перевода: Session отдаёт ключ и аргументы уведомления,
## оверлей сессии переводит их в тексте меню (DIA-11).
const OVERLAY_VIEW_PATH := "res://scripts/ui/session_overlay.gd"
const OVERLAY_VIEW_DYNAMIC_ARGS := ["key"]

## Ключи фичи DIA-58: подсказка действия в HUD (plan.md, «Файлы»; decision-04 = C).
## Список явный, потому что до реализации hud.gd ключ ещё не упоминает, и общий
## инвариантный тест ниже его не увидит.
const ACTION_HINT_KEYS := ["hud.action.putting_down"]

## Свойства сцены, которые видит игрок. Имена узлов и служебные свойства не проверяются.
const PLAYER_TEXT_PROPERTIES := ["text", "title", "placeholder_text", "tooltip_text"]
## Значения этих свойств сцены — ключи .po, а не готовый текст.
const SCENE_KEY_PREFIXES := ["ui.", "hud."]
## Отладочный вывод: сообщения для разработчика, не для игрока (plan.md, «DIA-10»).
const DEBUG_CALLS := ["print", "print_rich", "print_debug", "push_warning", "push_error", "assert"]
## Строки аннотаций — подписи инспектора редактора, игрок их не видит.
const EDITOR_ONLY_CALLS := ["export_group", "export_subgroup", "export_category", "export_placeholder"]


func test_project_settings_use_ru_locale() -> void:
	var translations := _translation_paths()
	assert_array(translations) \
		.override_failure_message("в project.godot %s должен содержать %s (T-39), сейчас: %s" % [TRANSLATIONS_SETTING, PO_PATH, str(translations)]) \
		.contains([PO_PATH])
	var fallback: Variant = ProjectSettings.get_setting(FALLBACK_SETTING)
	assert_str(str(fallback)) \
		.override_failure_message("в project.godot %s = \"%s\" (по умолчанию \"en\"), сейчас: %s" % [FALLBACK_SETTING, EXPECTED_FALLBACK, str(fallback)]) \
		.is_equal(EXPECTED_FALLBACK)


func test_locale_file_has_entries() -> void:
	assert_bool(FileAccess.file_exists(PO_PATH)) \
		.override_failure_message("нет %s: файл локализации создаёт программист (T-39)" % PO_PATH) \
		.is_true()
	var entries := _read_po()
	assert_array(entries.keys()) \
		.override_failure_message("%s пуст: в нём нет ни одной пары msgid/msgstr" % PO_PATH) \
		.is_not_empty()


func test_action_hint_keys_are_translated() -> void:
	var translations := _read_po()
	var missing: Array = []
	var empty: Array = []
	for key: String in ACTION_HINT_KEYS:
		if not translations.has(key):
			missing.append(key)
			continue
		if str(translations[key]).strip_edges().is_empty():
			empty.append(key)
	assert_array(missing) \
		.override_failure_message("ключи подсказки действия из plan.md DIA-58 отсутствуют в %s:\n%s" % [PO_PATH, _lines(missing)]) \
		.is_empty()
	assert_array(empty) \
		.override_failure_message("у ключей подсказки действия пустой msgstr в %s:\n%s" % [PO_PATH, _lines(empty)]) \
		.is_empty()


func test_all_tr_keys_are_translated() -> void:
	var translations := _read_po()
	var keys: Array = []
	var dynamic: Array = []
	for path: String in _sorted(TestWorld.list_files(SCRIPTS_ROOT, ".gd")):
		var calls := _tr_calls(path, FileAccess.get_file_as_string(path))
		var found_keys: Array = calls["keys"]
		var found_dynamic: Array = calls["dynamic"]
		keys.append_array(found_keys)
		dynamic.append_array(found_dynamic)
	var missing: Array = []
	var empty: Array = []
	for key: String in _unique_sorted(keys):
		if not translations.has(key):
			missing.append(key)
			continue
		var translated: String = translations[key]
		if translated.strip_edges().is_empty():
			empty.append(key)
	assert_array(dynamic) \
		.override_failure_message("аргумент tr() должен быть статической строкой, иначе контент-тест не может проверить ключ по %s:\n%s" % [PO_PATH, _lines(dynamic)]) \
		.is_empty()
	assert_array(missing) \
		.override_failure_message("ключи tr() из scripts/ отсутствуют в %s:\n%s" % [PO_PATH, _lines(missing)]) \
		.is_empty()
	assert_array(empty) \
		.override_failure_message("у ключей tr() из scripts/ пустой msgstr в %s:\n%s" % [PO_PATH, _lines(empty)]) \
		.is_empty()


func test_stringname_keys_are_translated() -> void:
	var translations := _read_po()
	var regex := RegEx.new()
	regex.compile("&\"((?:ui|hud)\\.[a-z0-9_.]+)\"")
	var keys: Array = []
	for path: String in _sorted(TestWorld.list_files(SCRIPTS_ROOT, ".gd")):
		for found: RegExMatch in regex.search_all(FileAccess.get_file_as_string(path)):
			keys.append(found.get_string(1))
	var missing: Array = []
	var empty: Array = []
	for key: String in _unique_sorted(keys):
		if not translations.has(key):
			missing.append(key)
			continue
		if str(translations[key]).strip_edges().is_empty():
			empty.append(key)
	assert_array(missing) \
		.override_failure_message("ключи StringName (&\"ui.*\"/&\"hud.*\") из scripts/ отсутствуют в %s:\n%s" % [PO_PATH, _lines(missing)]) \
		.is_empty()
	assert_array(empty) \
		.override_failure_message("у ключей StringName пустой msgstr в %s:\n%s" % [PO_PATH, _lines(empty)]) \
		.is_empty()

func test_all_scene_text_keys_are_translated() -> void:
	var translations := _read_po()
	var keys: Array = []
	for path: String in _sorted(TestWorld.list_files(SCENES_ROOT, ".tscn")):
		for entry: Dictionary in _scene_text_entries(path):
			var value: String = entry["value"]
			if _is_scene_key(value):
				keys.append(value)
	var missing: Array = []
	var empty: Array = []
	for key: String in _unique_sorted(keys):
		if not translations.has(key):
			missing.append(key)
			continue
		var translated: String = translations[key]
		if translated.strip_edges().is_empty():
			empty.append(key)
	assert_array(missing) \
		.override_failure_message("ключи сцен (свойства text, title, placeholder_text, tooltip_text) отсутствуют в %s:\n%s" % [PO_PATH, _lines(missing)]) \
		.is_empty()
	assert_array(empty) \
		.override_failure_message("у ключей сцен пустой msgstr в %s:\n%s" % [PO_PATH, _lines(empty)]) \
		.is_empty()


func test_scripts_have_no_cyrillic_player_strings() -> void:
	var violations: Array = []
	for path: String in _sorted(TestWorld.list_files(SCRIPTS_ROOT, ".gd")):
		for literal: Dictionary in _literals_in(path, FileAccess.get_file_as_string(path)):
			var content: String = literal["content"]
			if not _has_cyrillic(content):
				continue
			var calls: Array = literal["calls"]
			if _is_debug_literal(calls):
				continue
			violations.append("%s:%d: %s" % [path, int(literal["line"]), _preview(content)])
	violations.sort()
	assert_array(violations) \
		.override_failure_message("в scripts/ кириллица в строке для игрока: текст задаётся ключом и tr(), кириллица — только в %s. Комментарии и отладочный вывод не считаются:\n%s" % [PO_PATH, _lines(violations)]) \
		.is_empty()


func test_scenes_have_no_cyrillic_player_text() -> void:
	var violations: Array = []
	for path: String in _sorted(TestWorld.list_files(SCENES_ROOT, ".tscn")):
		for entry: Dictionary in _scene_text_entries(path):
			var value: String = entry["value"]
			if not _has_cyrillic(value):
				continue
			violations.append("%s:%d: %s = %s" % [path, int(entry["line"]), str(entry["property"]), _preview(value)])
	violations.sort()
	assert_array(violations) \
		.override_failure_message("в scenes/ кириллица в тексте для игрока (проверяются свойства text, title, placeholder_text, tooltip_text, а не имена узлов): текст задаётся ключом, кириллица — только в %s:\n%s" % [PO_PATH, _lines(violations)]) \
		.is_empty()


# --- Помощники -----------------------------------------------------------------


## Пути переводов из настроек проекта (то же, что вкладка «Локализация» редактора).
func _translation_paths() -> Array:
	var result: Array = []
	var translations: PackedStringArray = ProjectSettings.get_setting(TRANSLATIONS_SETTING, PackedStringArray())
	for path: String in translations:
		result.append(path)
	return result


## Разбор locale/ru.po: {msgid: msgstr}. Заголовок (пустой msgid) пропускается.
## У plural-записи (msgid_plural + msgstr[0]) перевод берётся из msgstr[0]: ключ tr()
## в такой записи тоже переведён.
func _read_po() -> Dictionary:
	var entries := {}
	if not FileAccess.file_exists(PO_PATH):
		return entries
	var text := FileAccess.get_file_as_string(PO_PATH)
	var msgid := ""
	var msgstr := ""
	var plural_msgstr := ""
	var has_msgid := false
	var field := ""
	for raw_line: String in text.split("\n"):
		var line := raw_line.strip_edges()
		if line.is_empty():
			_store_po_entry(entries, msgid, msgstr, plural_msgstr, has_msgid)
			msgid = ""
			msgstr = ""
			plural_msgstr = ""
			has_msgid = false
			field = ""
			continue
		if line.begins_with("#"):
			continue
		if line.begins_with("msgctxt "):
			field = "msgctxt"
			continue
		if line.begins_with("msgid_plural "):
			field = "msgid_plural"
			continue
		if line.begins_with("msgstr[0]"):
			var space := line.find(" ")
			if space != -1:
				plural_msgstr = _po_unquote(line.substr(space + 1))
			field = "msgstr_plural"
			continue
		if line.begins_with("msgstr["):
			field = "msgstr_plural"
			continue
		if line.begins_with("msgid "):
			msgid = _po_unquote(line.substr(6))
			has_msgid = true
			field = "msgid"
			continue
		if line.begins_with("msgstr "):
			msgstr = _po_unquote(line.substr(7))
			field = "msgstr"
			continue
		if line.begins_with("\""):
			var chunk := _po_unquote(line)
			match field:
				"msgid":
					msgid += chunk
				"msgstr":
					msgstr += chunk
			continue
	_store_po_entry(entries, msgid, msgstr, plural_msgstr, has_msgid)
	return entries


func _store_po_entry(entries: Dictionary, msgid: String, msgstr: String, plural_msgstr: String, has_msgid: bool) -> void:
	if not has_msgid or msgid.is_empty():
		return
	var value := msgstr
	if value.strip_edges().is_empty() and not plural_msgstr.strip_edges().is_empty():
		value = plural_msgstr
	entries[msgid] = value


## Снять кавычки PO-строки и раскрыть escape-последовательности.
func _po_unquote(line: String) -> String:
	var value := line.strip_edges()
	if value.begins_with("\""):
		value = value.substr(1)
	if value.ends_with("\""):
		value = value.substr(0, value.length() - 1)
	return _unescape(value)


func _unescape(text: String) -> String:
	var result := ""
	var i := 0
	while i < text.length():
		var c := text[i]
		if c == "\\" and i + 1 < text.length():
			var next := text[i + 1]
			match next:
				"n":
					result += "\n"
				"t":
					result += "\t"
				"r":
					result += "\r"
				"\"":
					result += "\""
				"'":
					result += "'"
				"\\":
					result += "\\"
				_:
					result += next
			i += 2
			continue
		result += c
		i += 1
	return result


func _sorted(files: PackedStringArray) -> Array:
	var result: Array = []
	for path: String in files:
		result.append(path)
	result.sort()
	return result


func _unique_sorted(values: Array) -> Array:
	var seen := {}
	var result: Array = []
	for value: Variant in values:
		var text := str(value)
		if seen.has(text):
			continue
		seen[text] = true
		result.append(text)
	result.sort()
	return result


func _lines(items: Array) -> String:
	var lines: Array = []
	for item: Variant in items:
		lines.append("- %s" % str(item))
	return "\n".join(PackedStringArray(lines))


## Короткая однострочная версия строки для сообщения о провале.
func _preview(text: String) -> String:
	var one_line := text.replace("\n", "\\n").replace("\r", "\\r").replace("\t", " ")
	if one_line.length() > 80:
		return one_line.substr(0, 80) + "…"
	return one_line


## Вызовы tr() и TranslationServer.translate() в скрипте (последний — тот же поиск ключа,
## что tr(), но доступен в static-функциях): {keys: Array[String], dynamic: Array [«файл:строка»]}.
## Ключ собирается из литерала и конкатенации литералов: tr("ui." + "menu.title").
## Динамический аргумент (tr(имя_переменной), tr("a" + b)) ключом не считается:
## его нельзя проверить по .po, поэтому это отдельное нарушение.
func _tr_calls(path: String, text: String) -> Dictionary:
	var keys: Array = []
	var dynamic: Array = []
	var i := 0
	var size := text.length()
	while i < size:
		var c := text[i]
		if c == "#":
			while i < size and text[i] != "\n":
				i += 1
			continue
		if c == "\"" or c == "'":
			var literal := _literal_at(text, i)
			i = int(literal["next_index"])
			continue
		if _is_word_start(c):
			var start := i
			while i < size and _is_word_char(text[i]):
				i += 1
			var word := text.substr(start, i - start)
			var is_lookup := word == "tr" or (word == "translate" and _is_translation_server_call(text, start))
			if is_lookup:
				var after := _skip_space(text, i)
				if after < size and text[after] == "(":
					var argument := _tr_argument(text, after + 1)
					if bool(argument["dynamic"]):
						var expression := _first_argument_text(text, after + 1)
						var allowed := (path == HUD_VIEW_PATH \
								and HUD_VIEW_DYNAMIC_ARGS.has(expression)) \
							or (path == OVERLAY_VIEW_PATH \
								and OVERLAY_VIEW_DYNAMIC_ARGS.has(expression))
						if not allowed:
							dynamic.append("%s:%d" % [path, _line_of(text, start)])
					else:
						keys.append(str(argument["key"]))
					i = after + 1
			continue
		i += 1
	return {"keys": keys, "dynamic": dynamic}


## Вызов вида TranslationServer.translate(…): имя слова «translate» стоит после точки,
## а перед точкой — TranslationServer. Нужно, потому что static-функция не может звать tr().
func _is_translation_server_call(text: String, word_start: int) -> bool:
	var i := word_start - 1
	if i < 0:
		return false
	while i >= 0 and (text[i] == " " or text[i] == "\t" or text[i] == "\r" or text[i] == "\n"):
		i -= 1
	if i < 0 or text[i] != ".":
		return false
	i -= 1
	while i >= 0 and (text[i] == " " or text[i] == "\t" or text[i] == "\r" or text[i] == "\n"):
		i -= 1
	var end := i + 1
	while i >= 0 and _is_word_char(text[i]):
		i -= 1
	return text.substr(i + 1, end - i - 1) == "TranslationServer"


## Первый аргумент tr(): {key: String, dynamic: bool}. Литерал и конкатенация литералов
## дают статический ключ; всё остальное — динамический.
func _tr_argument(text: String, start: int) -> Dictionary:
	var size := text.length()
	var i := _skip_space(text, start)
	if i < size and (text[i] == "&" or text[i] == "^"):
		i = _skip_space(text, i + 1)
	if i >= size or (text[i] != "\"" and text[i] != "'"):
		return {"key": "", "dynamic": true}
	var key := ""
	while i < size:
		if text[i] != "\"" and text[i] != "'":
			return {"key": key, "dynamic": true}
		var literal := _literal_at(text, i)
		key += str(literal["content"])
		i = _skip_space(text, int(literal["next_index"]))
		if i < size and text[i] == "+":
			i = _skip_space(text, i + 1)
			continue
		break
	if i < size and text[i] != "," and text[i] != ")":
		return {"key": key, "dynamic": true}
	return {"key": key, "dynamic": false}
## Текст первого аргумента вызова: до запятой или закрывающей скобки верхнего уровня.
func _first_argument_text(text: String, start: int) -> String:
	var size := text.length()
	var depth := 0
	var i := start
	while i < size:
		var c := text[i]
		if c == "\"" or c == "'":
			var literal := _literal_at(text, i)
			i = int(literal["next_index"])
			continue
		if c == "(" or c == "[" or c == "{":
			depth += 1
			i += 1
			continue
		if c == ")" or c == "]" or c == "}":
			if depth == 0:
				return text.substr(start, i - start).strip_edges()
			depth -= 1
			i += 1
			continue
		if c == "," and depth == 0:
			return text.substr(start, i - start).strip_edges()
		i += 1
	return text.substr(start).strip_edges()


## Строковые литералы скрипта: [{path, line, content, calls}]. Комментарии пропускаются,
## calls — имена объемлющих вызовов (для отладочного вывода и подписей инспектора).
func _literals_in(path: String, text: String) -> Array:
	var literals: Array = []
	var stack: Array = []
	var last_word := ""
	var i := 0
	var line := 1
	var size := text.length()
	while i < size:
		var c := text[i]
		if c == "\n":
			line += 1
			i += 1
		elif c == "#":
			while i < size and text[i] != "\n":
				i += 1
		elif c == "\"" or c == "'":
			var literal := _literal_at(text, i)
			var content := str(literal["content"])
			var next_index := int(literal["next_index"])
			literals.append({"path": path, "line": line, "content": content, "calls": stack.duplicate()})
			line += text.substr(i, next_index - i).count("\n")
			i = next_index
			last_word = ""
		elif c == "(":
			stack.append(last_word)
			last_word = ""
			i += 1
		elif c == ")":
			if not stack.is_empty():
				stack.pop_back()
			last_word = ""
			i += 1
		elif c == " " or c == "\t" or c == "\r":
			i += 1
		elif _is_word_char(c):
			var start := i
			while i < size and _is_word_char(text[i]):
				i += 1
			last_word = text.substr(start, i - start)
		else:
			last_word = ""
			i += 1
	return literals


## Литерал начиная с кавычки text[start]: {content, next_index}. Понимает обычные и
## тройные кавычки; raw-строки r"…" (без escape-последовательностей) — тоже.
func _literal_at(text: String, start: int) -> Dictionary:
	var quote := text[start]
	var size := text.length()
	var triple := start + 2 < size and text[start + 1] == quote and text[start + 2] == quote
	var is_raw := start > 0 and text[start - 1] == "r"
	var i := start + (3 if triple else 1)
	var content := ""
	while i < size:
		var c := text[i]
		if c == "\\" and not is_raw:
			if i + 1 < size:
				var next := text[i + 1]
				if next == "\n":
					i += 2
					continue
				match next:
					"n":
						content += "\n"
					"t":
						content += "\t"
					"r":
						content += "\r"
					"\"":
						content += "\""
					"'":
						content += "'"
					"\\":
						content += "\\"
					_:
						content += next
				i += 2
				continue
			i += 1
			continue
		if triple:
			if c == quote and i + 2 < size and text[i + 1] == quote and text[i + 2] == quote:
				i += 3
				break
			content += c
			i += 1
			continue
		if c == quote:
			i += 1
			break
		if c == "\n":
			break
		content += c
		i += 1
	return {"content": content, "next_index": i}


## Литерал в отладочном выводе или в аннотации редактора — не текст для игрока.
func _is_debug_literal(calls: Array) -> bool:
	for call: Variant in calls:
		if DEBUG_CALLS.has(call) or EDITOR_ONLY_CALLS.has(call):
			return true
	return false


## Свойства сцены, которые видит игрок: [{path, line, property, value}]. Строки-заголовки
## узлов, имена узлов и служебные свойства пропускаются.
func _scene_text_entries(path: String) -> Array:
	var entries: Array = []
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return entries
	var line_number := 0
	for raw_line: String in text.split("\n"):
		line_number += 1
		var line := raw_line.strip_edges()
		if line.is_empty() or line.begins_with("[") or line.begins_with(";"):
			continue
		var equals := line.find("=")
		if equals <= 0:
			continue
		var property := line.substr(0, equals).strip_edges()
		if not PLAYER_TEXT_PROPERTIES.has(property):
			continue
		var raw_value := line.substr(equals + 1).strip_edges()
		if raw_value.length() < 2 or not raw_value.begins_with("\"") or not raw_value.ends_with("\""):
			continue
		var value := _unescape(raw_value.substr(1, raw_value.length() - 2))
		entries.append({"path": path, "line": line_number, "property": property, "value": value})
	return entries


## Значение свойства сцены — ключ .po (ui.*/hud.*), а не готовый текст для игрока.
func _is_scene_key(value: String) -> bool:
	if value.is_empty() or value.contains(" ") or value.contains("\n") or value.contains("\t"):
		return false
	for prefix: String in SCENE_KEY_PREFIXES:
		if value.begins_with(prefix):
			return true
	return false


## Буквы кириллицы (основной русский блок и расширения Unicode).
func _has_cyrillic(text: String) -> bool:
	for index in text.length():
		var code := text.unicode_at(index)
		if code >= 0x0400 and code <= 0x052F:
			return true
		if code >= 0x2DE0 and code <= 0x2DFF:
			return true
		if code >= 0xA640 and code <= 0xA69F:
			return true
	return false


func _skip_space(text: String, start: int) -> int:
	var i := start
	var size := text.length()
	while i < size:
		var c := text[i]
		if c == " " or c == "\t" or c == "\r" or c == "\n":
			i += 1
		else:
			break
	return i


func _line_of(text: String, index: int) -> int:
	var line := 1
	var last := mini(index, text.length())
	for i in last:
		if text[i] == "\n":
			line += 1
	return line


func _is_word_start(c: String) -> bool:
	if c.length() != 1:
		return false
	var code := c.unicode_at(0)
	return c == "_" or (code >= 0x61 and code <= 0x7A) or (code >= 0x41 and code <= 0x5A)


func _is_word_char(c: String) -> bool:
	if c.length() != 1:
		return false
	var code := c.unicode_at(0)
	return _is_word_start(c) or (code >= 0x30 and code <= 0x39)
