extends GdUnitTestSuite
## Снимок канала презентации действий и его правила (DIA-98, plan.md, «Контракты» →
## «Канал: что именно реплицируется», «Правила канала»; журнал T-59).
##
## Тесты написаны по плану до кода: классы ActionPresentation и ActionPresentationRules
## лежат в scripts/player/. Пока их нет, тест красный по понятной причине — «нет файла слоя
## логики», а не «сломан разбор проекта»: скрипты читаются по строке (FileAccess + load),
## preload несуществующего файла не используется (как в test_action_state.gd, DIA-58).
##
## Проверяется контракт, а не реализация: канон id (normalize_id), «следующее состояние или
## null» (next) и поля снимка (of/idle/is_same). Ни узлов, ни сети, ни Input здесь нет —
## правила намеренно их не знают (plan.md, «Правила намеренно не знают реестра»).

const PRESENTATION_PATH := "res://scripts/player/action_presentation.gd"
const RULES_PATH := "res://scripts/player/action_presentation_rules.gd"

var presentation_script: GDScript
var rules_script: GDScript


func before_test() -> void:
	presentation_script = _load_script(PRESENTATION_PATH)
	assert_object(presentation_script) \
		.override_failure_message("нет %s: снимок канала презентации действий (plan.md, «Канал», T-59)" % PRESENTATION_PATH) \
		.is_not_null()
	rules_script = _load_script(RULES_PATH)
	assert_object(rules_script) \
		.override_failure_message("нет %s: правила канала презентации действий (plan.md, «Правила канала», T-59)" % RULES_PATH) \
		.is_not_null()


func test_normalize_id() -> void:
	if not _require_rules_method(&"normalize_id"):
		return
	assert_str(String(rules_script.call(&"normalize_id", &" Put_Down "))) \
		.override_failure_message("« Put_Down » приводится к канону: обрезка пробелов и нижний регистр (plan.md, «Правила канала»)") \
		.is_equal("put_down")
	assert_str(String(rules_script.call(&"normalize_id", &"THROW"))) \
		.override_failure_message("верхний регистр приводится к нижнему") \
		.is_equal("throw")
	assert_str(String(rules_script.call(&"normalize_id", StringName("\tput_down\n")))) \
		.override_failure_message("табуляция и перевод строки тоже обрезаются: String.strip_edges") \
		.is_equal("put_down")
	assert_str(String(rules_script.call(&"normalize_id", &""))) \
		.override_failure_message("пустой id остаётся пустым") \
		.is_equal("")
	assert_str(String(rules_script.call(&"normalize_id", &"   "))) \
		.override_failure_message("id из одних пробелов — пустой id, а не «пробел»: иначе опечатка в данных тихо искала бы запись « »") \
		.is_equal("")
	assert_str(String(rules_script.call(&"normalize_id", &"put_down"))) \
		.override_failure_message("канонический id не меняется: канон один на отправку, приём и поиск в реестре") \
		.is_equal("put_down")


func test_next_returns_null_on_repeat() -> void:
	if not _require_presentation_method(&"idle") or not _require_rules_method(&"next"):
		return
	var idle := _idle()
	if idle == null:
		return
	var active: Variant = rules_script.call(&"next", idle, &"put_down", true)
	assert_object(active) \
		.override_failure_message("из покоя пара (put_down, true) даёт активный снимок (plan.md, «Правила канала»)") \
		.is_not_null()
	if active == null:
		return
	assert_str(String(_action_id(active))).is_equal("put_down")
	assert_bool(_is_active(active)).is_true()
	assert_bool(rules_script.call(&"next", active, &"put_down", true) == null) \
		.override_failure_message("та же пара «id + active» → null: повтор и задвоенный пакет не перезапускают клип") \
		.is_true()
	# Канон применяется до сравнения: « Put_Down » — та же самая пара, а не новое действие.
	assert_bool(rules_script.call(&"next", active, &" Put_Down ", true) == null) \
		.override_failure_message("« Put_Down » — повтор пары (put_down, true), а не новое состояние: id нормализуется перед сравнением") \
		.is_true()
	assert_bool(_is_active(active)) \
		.override_failure_message("next не меняет текущий снимок: он возвращает новое состояние или null") \
		.is_true()


func test_next_toggles_active() -> void:
	if not _require_presentation_method(&"idle") or not _require_rules_method(&"next"):
		return
	var active: Variant = rules_script.call(&"next", _idle(), &"put_down", true)
	if active == null:
		assert_object(active) \
			.override_failure_message("из покоя пара (put_down, true) даёт активный снимок") \
			.is_not_null()
		return
	var inactive: Variant = rules_script.call(&"next", active, &"put_down", false)
	assert_object(inactive) \
		.override_failure_message("смена только active — новое состояние канала, а не повтор пары") \
		.is_not_null()
	if inactive == null:
		return
	assert_bool(_is_active(inactive)) \
		.override_failure_message("(put_down, false) гасит действие") \
		.is_false()
	assert_str(String(_action_id(inactive))) \
		.override_failure_message("id конца действия сохраняется: наблюдатель находит запись и гасит именно её позу по exit_seconds") \
		.is_equal("put_down")
	assert_bool(rules_script.call(&"next", inactive, &"put_down", false) == null) \
		.override_failure_message("повтор (put_down, false) → null: канал сообщает только о смене") \
		.is_true()
	assert_bool(rules_script.call(&"next", _idle(), &"", true) == null) \
		.override_failure_message("пустой id при active = true → null: канал не показывает «ничего активно»") \
		.is_true()
	assert_bool(rules_script.call(&"next", _idle(), &"", false) == null) \
		.override_failure_message("пустой id при active = false → null: гасить нечего") \
		.is_true()
	assert_bool(rules_script.call(&"next", active, &"   ", false) == null) \
		.override_failure_message("id из одних пробелов нормализуется в пустой → null") \
		.is_true()


func test_next_replaces_active_id() -> void:
	if not _require_presentation_method(&"idle") or not _require_rules_method(&"next"):
		return
	var first: Variant = rules_script.call(&"next", _idle(), &"put_down", true)
	if first == null:
		assert_object(first).override_failure_message("подготовка: (put_down, true) даёт активный снимок").is_not_null()
		return
	var second: Variant = rules_script.call(&"next", first, &"throw", true)
	assert_object(second) \
		.override_failure_message("другой id при active = true заменяет текущее действие: канал однозначный (plan.md, «Риски» → test_next_replaces_active_id)") \
		.is_not_null()
	if second == null:
		return
	assert_str(String(_action_id(second))).is_equal("throw")
	assert_bool(_is_active(second)).is_true()
	assert_str(String(_action_id(first))) \
		.override_failure_message("прежний снимок не переписывается: подписчики держат те значения, которые им прислали") \
		.is_equal("put_down")


func test_idle_presentation_defaults() -> void:
	for method: StringName in [&"of", &"idle", &"is_same"]:
		if not _require_presentation_method(method):
			return
	var idle := _idle()
	if idle == null:
		return
	assert_str(String(_action_id(idle))) \
		.override_failure_message("idle(): пустой action_id — «ничего не показываем» (plan.md, «Канал»)") \
		.is_equal("")
	assert_bool(_is_active(idle)) \
		.override_failure_message("idle(): active = false") \
		.is_false()
	var pair: Variant = presentation_script.call(&"of", &"put_down", true)
	assert_object(pair) \
		.override_failure_message("of(action_id, active) -> снимок канала") \
		.is_not_null()
	if pair == null:
		return
	assert_str(String(_action_id(pair))).is_equal("put_down")
	assert_bool(_is_active(pair)).is_true()
	assert_bool(bool(pair.call(&"is_same", &"put_down", true))) \
		.override_failure_message("is_same(та же пара) — true: по нему ловится повтор события") \
		.is_true()
	assert_bool(bool(pair.call(&"is_same", &"put_down", false))) \
		.override_failure_message("is_same(другая активность) — false") \
		.is_false()
	assert_bool(bool(pair.call(&"is_same", &"throw", true))) \
		.override_failure_message("is_same(другой id) — false") \
		.is_false()
	assert_bool(bool(idle.call(&"is_same", &"", false))) \
		.override_failure_message("is_same у снимка покоя: (&\"\", false) — true") \
		.is_true()


# --- Помощники -----------------------------------------------------------------


func _idle() -> RefCounted:
	# Нет скрипта — причина уже названа в before_test; второй раз её не повторяем.
	if presentation_script == null:
		return null
	var value: Variant = presentation_script.call(&"idle")
	assert_object(value) \
		.override_failure_message("ActionPresentation.idle() -> пустой снимок (plan.md, «Канал»)") \
		.is_not_null()
	return value as RefCounted


func _action_id(snapshot: RefCounted) -> StringName:
	return StringName(snapshot.get(&"action_id"))


func _is_active(snapshot: RefCounted) -> bool:
	return bool(snapshot.get(&"active"))


func _require_presentation_method(method: StringName) -> bool:
	return _require_script_method(presentation_script, method,
		"ActionPresentation.%s(...) (plan.md, «Канал: что именно реплицируется»)" % method)


func _require_rules_method(method: StringName) -> bool:
	return _require_script_method(rules_script, method,
		"ActionPresentationRules.%s(...) (plan.md, «Правила канала»)" % method)


## Script.has_method() в Godot 4.7 истинен только для static/встроенных методов, поэтому
## смотрим список методов скрипта (как test_hud_action_hint.gd).
func _require_script_method(script: Script, method: StringName, contract: String) -> bool:
	# Нет скрипта — причина уже названа в before_test; второй раз её не повторяем.
	if script == null:
		return false
	var present := false
	for entry: Dictionary in script.get_script_method_list():
		if StringName(entry.get("name", "")) == method:
			present = true
			break
	assert_bool(present) \
		.override_failure_message("нет метода %s" % contract) \
		.is_true()
	return present


func _load_script(path: String) -> GDScript:
	if not FileAccess.file_exists(path):
		return null
	return load(ResourceUID.path_to_uid(path)) as GDScript
