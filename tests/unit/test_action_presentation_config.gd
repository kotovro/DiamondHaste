extends GdUnitTestSuite
## Контент data/action_presentation_config.tres — реестр презентации действий (DIA-98,
## plan.md, «Реестр анимаций — данные, а не код»; журнал T-60).
##
## Заменяет test_action_pose_config.gd (DIA-83): числа позы-заглушки переехали из
## data/action_pose_config.tres в записи реестра теми же значениями, поэтому старый
## контент-тест удалён, а его проверки (0,12/0,2; присед 0,14 м; наклон 6°; сгиб спины 14°;
## прицел: спина 10°, руки 15°) живут здесь — это перенос без изменения поведения, а не
## ослабление. Отдельной таблицы поз (ActionPoseConfig) больше нет: две параллельные
## таблицы чисел — долг, а не задел.
##
## Путь не preload-ится: до реализации файла нет, а preload сломал бы разбор всего проекта.
## Тест читает .tres по строке и падает с понятным сообщением, пока реестра нет (DIA-58).

const CONFIG_PATH := "res://data/action_presentation_config.tres"
const CONFIG_SCRIPT_PATH := "res://scripts/player/action_presentation_config.gd"
const RECORD_SCRIPT_PATH := "res://scripts/player/action_presentation_record.gd"
const RULES_SCRIPT_PATH := "res://scripts/player/action_presentation_rules.gd"
const ACTION_STATE_PATH := "res://scripts/player/action_state.gd"

## Прежние числа DIA-83 (data/action_pose_config.tres): тайминги входа/выхода, с.
const DIA83_ENTER_SECONDS := 0.12
const DIA83_EXIT_SECONDS := 0.2
## Прежние числа DIA-83: присед и наклон позы-заглушки «положить», м и градусы.
const DIA83_CROUCH_DEPTH := 0.14
const DIA83_LEAN_DEGREES := 6.0
## Прежний сгиб спины «положить» (14°) делится между двумя костями — по 7°.
const DIA83_SPINE_BEND_DEGREES := 14.0
const DIA83_SPINE_PER_BONE_DEGREES := 7.0
## Прежний сгиб спины прицела (10°) с минусом и делением на две кости — по −5°.
const DIA83_AIM_SPINE_BEND_DEGREES := 10.0
const DIA83_AIM_SPINE_PER_BONE_DEGREES := -5.0
## Прежний подъём рук вперёд в прицеле — по 15° на каждую руку.
const DIA83_AIM_ARM_LIFT_DEGREES := 15.0

var config: Resource


func before_test() -> void:
	assert_bool(FileAccess.file_exists(CONFIG_PATH)) \
		.override_failure_message("нет %s: реестр презентации действий создаёт программист (plan.md, «Файлы», T-60)" % CONFIG_PATH) \
		.is_true()
	if not FileAccess.file_exists(CONFIG_PATH):
		config = null
		return
	config = load(ResourceUID.path_to_uid(CONFIG_PATH)) as Resource
	assert_object(config) \
		.override_failure_message("%s — ресурс ActionPresentationConfig" % CONFIG_PATH) \
		.is_not_null()


# --- Состав реестра -------------------------------------------------------------


func test_registry_is_valid() -> void:
	if not _require_config():
		return
	var config_script := config.get_script() as Script
	assert_object(config_script) \
		.override_failure_message("%s — ресурс ActionPresentationConfig (%s), а не другой тип" % [CONFIG_PATH, CONFIG_SCRIPT_PATH]) \
		.is_not_null()
	if config_script == null:
		return
	assert_str(String(config_script.resource_path)) \
		.override_failure_message("%s — ресурс ActionPresentationConfig (%s), а не другой тип" % [CONFIG_PATH, CONFIG_SCRIPT_PATH]) \
		.is_equal(CONFIG_SCRIPT_PATH)
	assert_bool(_has_property(config, "records")) \
		.override_failure_message("у ActionPresentationConfig нет поля records: Array[ActionPresentationRecord] (plan.md, «Реестр»)") \
		.is_true()
	var records := _records()
	assert_int(records.size()) \
		.override_failure_message("реестр не пуст: он единственный источник «как показывать действие» (П3)") \
		.is_greater(0)
	var kinds := _kind_values()
	var seen := {}
	for index in records.size():
		var record: Variant = records[index]
		assert_object(record) \
			.override_failure_message("запись реестра %d — ресурс ActionPresentationRecord" % index) \
			.is_not_null()
		if record == null:
			continue
		var action_id := StringName(record.get(&"action_id"))
		assert_bool(String(action_id).is_empty()) \
			.override_failure_message("у записи %d пустой action_id: по нему ищут презентацию, пустой id канал отвергает" % index) \
			.is_false()
		assert_str(String(_normalize(action_id))) \
			.override_failure_message("id записи %d «%s» не канонический: normalize_id(id) == id, иначе поиск по « Put_Down » тихо не найдёт запись (plan.md, «Требования к реестру»)" % [index, action_id]) \
			.is_equal(String(action_id))
		assert_bool(seen.has(action_id)) \
			.override_failure_message("id «%s» встречается дважды: записи-дубли запрещены — две позы одного действия не определить" % action_id) \
			.is_false()
		seen[action_id] = true
		if not kinds.is_empty():
			var kind := int(record.get(&"kind"))
			assert_bool(kinds.values().has(kind)) \
				.override_failure_message("у записи «%s» kind = %d вне ActionPresentationRecord.Kind {ONE_SHOT, HOLD}" % [action_id, kind]) \
				.is_true()
		for field: String in ["enter_seconds", "exit_seconds"]:
			var seconds := float(record.get(field))
			assert_bool(seconds >= 0.0 or is_equal_approx(seconds, -1.0)) \
				.override_failure_message("у записи «%s» %s = %s: допустимо ≥ 0 либо ровно −1 («взять по умолчанию из конфига»)" % [action_id, field, str(seconds)]) \
				.is_true()
		assert_float(float(record.get(&"crouch_depth"))) \
			.override_failure_message("у записи «%s» crouch_depth ≥ 0 (присед вниз, м)" % action_id) \
			.is_greater_equal(0.0)
		assert_bool(is_finite(float(record.get(&"lean_degrees")))) \
			.override_failure_message("у записи «%s» lean_degrees конечное число (градусы наклона)" % action_id) \
			.is_true()
	assert_bool(config.has_method(&"ids")) \
		.override_failure_message("у ActionPresentationConfig нет ids() -> Array[StringName]: нужен контент-тесту и отладке (plan.md, «Реестр»)") \
		.is_true()
	if config.has_method(&"ids"):
		var ids: Variant = config.call(&"ids")
		assert_bool(ids is Array) \
			.override_failure_message("ActionPresentationConfig.ids() -> Array[StringName]") \
			.is_true()
		if ids is Array:
			assert_int((ids as Array).size()) \
				.override_failure_message("ids() перечисляет ровно записи реестра, без дублей") \
				.is_equal(records.size())
			for index in (ids as Array).size():
				assert_bool(seen.has(StringName((ids as Array)[index]))) \
					.override_failure_message("ids()[%d] = «%s» — не action_id ни одной записи" % [index, str((ids as Array)[index])]) \
					.is_true()


func test_pose_offsets_are_valid() -> void:
	if not _require_config():
		return
	var records := _records()
	assert_int(records.size()) \
		.override_failure_message("реестр пуст — проверять позы не на чем") \
		.is_greater(0)
	for index in records.size():
		var record: Variant = records[index]
		if record == null:
			continue
		var action_id := StringName(record.get(&"action_id"))
		var pose: Variant = record.get(&"pose")
		assert_bool(pose is Array) \
			.override_failure_message("у записи «%s» pose — Array[ActionPoseOffset] (поза-заглушка как данные, DIA-83)" % action_id) \
			.is_true()
		if not (pose is Array):
			continue
		for offset_index in (pose as Array).size():
			var offset: Variant = (pose as Array)[offset_index]
			assert_object(offset) \
				.override_failure_message("поза записи «%s», смещение %d — ресурс ActionPoseOffset" % [action_id, offset_index]) \
				.is_not_null()
			if offset == null:
				continue
			assert_bool(String(StringName(offset.get(&"bone"))).is_empty()) \
				.override_failure_message("поза записи «%s», смещение %d: пустая bone — поворот некуда приложить" % [action_id, offset_index]) \
				.is_false()
			var axis: Variant = offset.get(&"axis")
			assert_bool(axis is Vector3) \
				.override_failure_message("поза записи «%s», смещение %d: axis — Vector3 мировой оси (как Vector3.RIGHT/LEFT)" % [action_id, offset_index]) \
				.is_true()
			if axis is Vector3:
				assert_float((axis as Vector3).length()) \
					.override_failure_message("поза записи «%s», смещение %d: ось ненулевой длины, иначе поворот теряется" % [action_id, offset_index]) \
					.is_greater(0.0001)
				assert_bool(is_finite((axis as Vector3).x) and is_finite((axis as Vector3).y) and is_finite((axis as Vector3).z)) \
					.override_failure_message("поза записи «%s», смещение %d: компоненты оси конечны" % [action_id, offset_index]) \
					.is_true()
			assert_bool(is_finite(float(offset.get(&"degrees")))) \
				.override_failure_message("поза записи «%s», смещение %d: degrees конечно" % [action_id, offset_index]) \
				.is_true()


## Согласованность двух источников истины: ActionState.HELD_ACTIONS говорит, какое действие
## кончается событием, запись реестра — какое показывает HOLD. Разъехались — прицел либо
## залипнет, либо погаснет сам (plan.md, «Риски»: расхождение двух источников «удержание»).
func test_held_actions_have_hold_records() -> void:
	if not _require_config():
		return
	var kinds := _kind_values()
	if kinds.is_empty():
		return
	var held := _held_actions()
	assert_bool(held.is_empty()) \
		.override_failure_message("у ActionState нет HELD_ACTIONS: список удерживаемых действий (DIA-60, plan.md)") \
		.is_false()
	if held.is_empty():
		return
	for action_id: StringName in held:
		var record: Variant = _lookup(action_id)
		assert_object(record) \
			.override_failure_message("удерживаемое действие «%s» должно иметь запись реестра kind = HOLD: иначе его поза не появится вовсе" % action_id) \
			.is_not_null()
		if record == null:
			continue
		assert_int(int(record.get(&"kind"))) \
			.override_failure_message("«%s» кончается событием (ActionState.HELD_ACTIONS) — запись реестра обязана быть HOLD" % action_id) \
			.is_equal(int(kinds.get("HOLD", -2)))
	var put_down: Variant = _lookup(&"put_down")
	assert_object(put_down) \
		.override_failure_message("«положить» — запись реестра: его поза видна напарнику (П1)") \
		.is_not_null()
	if put_down != null:
		assert_int(int(put_down.get(&"kind"))) \
			.override_failure_message("«положить» кончается машиной действий — запись ONE_SHOT, а не HOLD") \
			.is_equal(int(kinds.get("ONE_SHOT", -2)))


## Перенос чисел DIA-83 без изменения поведения: присед 0,14 м, наклон 6°, сгиб спины 14°
## (две кости по 7°); прицел: спина 10° (две кости по −5°), руки по 15°.
func test_stub_numbers_match_dia83() -> void:
	if not _require_config():
		return
	var put_down: Variant = _lookup(&"put_down")
	assert_object(put_down) \
		.override_failure_message("в реестре нет записи put_down: поза укладки у напарника не появится (П1, DIA-98)") \
		.is_not_null()
	if put_down == null:
		return
	_assert_timing(put_down, "put_down")
	assert_float(float(put_down.get(&"crouch_depth"))) \
		.override_failure_message("DIA-83: put_down.crouch_depth = 0,14 м — прежняя ACTION_CROUCH_DEPTH, присед не изменился") \
		.is_equal_approx(DIA83_CROUCH_DEPTH, 0.0001)
	assert_float(float(put_down.get(&"lean_degrees"))) \
		.override_failure_message("DIA-83: put_down.lean_degrees = 6° — прежний ACTION_LEAN_DEGREES") \
		.is_equal_approx(DIA83_LEAN_DEGREES, 0.0001)
	assert_int((put_down.get(&"pose") as Array).size()) \
		.override_failure_message("DIA-83: сгиб спины «положить» 14° делится между двумя костями — в записи ровно два смещения") \
		.is_equal(2)
	for bone: String in ["spine.002", "spine.003"]:
		var offset: Variant = _single_offset(put_down, bone)
		if offset == null:
			continue
		assert_float(float(offset.get(&"degrees"))) \
			.override_failure_message("DIA-83: put_down, %s — 7° (14° / 2 кости, полный сгиб прежний)" % bone) \
			.is_equal_approx(DIA83_SPINE_PER_BONE_DEGREES, 0.0001)
		_assert_axis(offset, Vector3.RIGHT, "put_down, %s — мировая ось RIGHT, как прежний _pose_spine" % bone)
	assert_float(_degrees_total(put_down, ["spine.002", "spine.003"])) \
		.override_failure_message("DIA-83: сумма сгиба спины put_down — прежние 14°") \
		.is_equal_approx(DIA83_SPINE_BEND_DEGREES, 0.0001)

	var aim: Variant = _lookup(&"throw")
	assert_object(aim) \
		.override_failure_message("в реестре нет записи throw: поза прицела у напарника не появится (T-56 → T-61)") \
		.is_not_null()
	if aim == null:
		return
	_assert_timing(aim, "throw")
	assert_float(float(aim.get(&"crouch_depth"))) \
		.override_failure_message("прицел не приседает: crouch_depth = 0 — прежняя поза DIA-60") \
		.is_equal_approx(0.0, 0.0001)
	assert_float(float(aim.get(&"lean_degrees"))) \
		.override_failure_message("прицел не наклоняет всю модель: lean_degrees = 0 — прежняя поза DIA-60") \
		.is_equal_approx(0.0, 0.0001)
	assert_int((aim.get(&"pose") as Array).size()) \
		.override_failure_message("прицел: четыре смещения — две кости спины и две руки (DIA-60/DIA-83)") \
		.is_equal(4)
	for bone: String in ["spine.002", "spine.003"]:
		var offset: Variant = _single_offset(aim, bone)
		if offset == null:
			continue
		assert_float(float(offset.get(&"degrees"))) \
			.override_failure_message("DIA-83: прицел, %s — −5° (прежние −10° / 2 кости)" % bone) \
			.is_equal_approx(DIA83_AIM_SPINE_PER_BONE_DEGREES, 0.0001)
		_assert_axis(offset, Vector3.RIGHT, "прицел, %s — мировая ось RIGHT" % bone)
	for bone: String in ["upper_arm.L", "upper_arm.R"]:
		var offset: Variant = _single_offset(aim, bone)
		if offset == null:
			continue
		assert_float(float(offset.get(&"degrees"))) \
			.override_failure_message("DIA-83: прицел, %s — 15° (прежний AIM_ARM_LIFT_DEGREES на каждую руку)" % bone) \
			.is_equal_approx(DIA83_AIM_ARM_LIFT_DEGREES, 0.0001)
		_assert_axis(offset, Vector3.LEFT, "прицел, %s — мировая ось LEFT, как прежний _add_bone_rotation" % bone)
	assert_float(_degrees_total(aim, ["spine.002", "spine.003"])) \
		.override_failure_message("DIA-83: сумма сгиба спины прицела — прежние −10°") \
		.is_equal_approx(-DIA83_AIM_SPINE_BEND_DEGREES, 0.0001)


## Неизвестный action_id записи не имеет (П4): канал пропускает его молча, а наблюдатель не
## находит запись и ничего не показывает. У «взять» записи нет намеренно: действие мгновенное
## (0 с), показывать нечего — это штатное отсутствие, а не ошибка данных.
func test_unknown_action_has_no_record() -> void:
	if not _require_config():
		return
	assert_object(_lookup(&"dance")) \
		.override_failure_message("П4: неизвестный id «dance» не имеет записи — иначе он показал бы чужую позу") \
		.is_null()
	assert_object(_lookup(&" PICK_UP ")) \
		.override_failure_message("plan.md, «Записи-заглушки»: у pick_up записи нет намеренно — действие мгновенное, показывать нечего") \
		.is_null()
	assert_bool(bool(config.call(&"has", &"dance"))) \
		.override_failure_message("has() для неизвестного id — false") \
		.is_false()


## Поиск в реестре нормализует id: запись находится и по « Put_Down » — тем же каноном, что
## применяют отправка и приём (plan.md, «Требования к реестру»: регистр).
func test_lookup_normalizes_id() -> void:
	if not _require_config():
		return
	var record: Variant = _lookup(&" Put_Down ")
	assert_object(record) \
		.override_failure_message("config.record(&\" Put_Down \") находит запись put_down: поиск идёт по канону id") \
		.is_not_null()
	if record == null:
		return
	assert_str(String(StringName(record.get(&"action_id")))).is_equal("put_down")
	assert_bool(bool(config.call(&"has", &" THROW "))) \
		.override_failure_message("has(&\" THROW \") — true: id нормализуется и в поиске") \
		.is_true()


# --- Помощники -----------------------------------------------------------------


func _require_config() -> bool:
	# Нет конфига — причина уже названа в before_test; второй раз её не повторяем.
	return config != null


func _records() -> Array:
	var value: Variant = config.get(&"records")
	assert_bool(value is Array) \
		.override_failure_message("ActionPresentationConfig.records — Array[ActionPresentationRecord] (plan.md, «Реестр»)") \
		.is_true()
	return value if value is Array else []


## Сырой результат поиска записи (null — записи нет; это штатный случай, не ошибка).
func _lookup(action_id: StringName) -> Variant:
	assert_bool(config.has_method(&"record")) \
		.override_failure_message("у ActionPresentationConfig нет record(action_id) -> ActionPresentationRecord (plan.md, «Реестр»)") \
		.is_true()
	if not config.has_method(&"record"):
		return null
	return config.call(&"record", action_id)


func _normalize(action_id: StringName) -> StringName:
	var rules := _load_script(RULES_SCRIPT_PATH)
	assert_object(rules) \
		.override_failure_message("нет %s: канон id реестра — общий с каналом (plan.md, «Требования к реестру»)" % RULES_SCRIPT_PATH) \
		.is_not_null()
	if rules == null:
		return action_id
	return StringName(rules.call(&"normalize_id", action_id))


func _kind_values() -> Dictionary:
	var record_script := _load_script(RECORD_SCRIPT_PATH)
	assert_object(record_script) \
		.override_failure_message("нет %s: запись реестра презентации действий (plan.md, «Реестр»)" % RECORD_SCRIPT_PATH) \
		.is_not_null()
	if record_script == null:
		return {}
	var constants: Dictionary = record_script.get_script_constant_map()
	var kinds: Variant = constants.get("Kind", null)
	assert_bool(kinds is Dictionary) \
		.override_failure_message("у ActionPresentationRecord нет enum Kind {ONE_SHOT, HOLD} (plan.md, «Реестр»)") \
		.is_true()
	return kinds if kinds is Dictionary else {}


func _held_actions() -> Array:
	var state_script := _load_script(ACTION_STATE_PATH)
	assert_object(state_script) \
		.override_failure_message("нет %s: список HELD_ACTIONS — второй источник истины об удержании (DIA-60)" % ACTION_STATE_PATH) \
		.is_not_null()
	if state_script == null:
		return []
	var constants: Dictionary = state_script.get_script_constant_map()
	var held: Variant = constants.get("HELD_ACTIONS", null)
	assert_bool(held is Array) \
		.override_failure_message("у ActionState нет HELD_ACTIONS: Array[StringName] (DIA-60)") \
		.is_true()
	return held if held is Array else []


## Тайминги записи: значение ≥ 0 берётся как есть, −1 означает «по умолчанию из конфига».
## Поведение прежнее: 0,12 с вход и 0,2 с выход (DIA-83).
func _assert_timing(record: Variant, action_id: String) -> void:
	var enter := _effective_seconds(record, "enter_seconds", "default_enter_seconds")
	assert_float(enter) \
		.override_failure_message("DIA-83: %s входит в позу за 0,12 с — прежнее число, поведение не меняется" % action_id) \
		.is_equal_approx(DIA83_ENTER_SECONDS, 0.0001)
	var exit_seconds := _effective_seconds(record, "exit_seconds", "default_exit_seconds")
	assert_float(exit_seconds) \
		.override_failure_message("DIA-83: %s выходит из позы за 0,2 с — прежнее число" % action_id) \
		.is_equal_approx(DIA83_EXIT_SECONDS, 0.0001)


func _effective_seconds(record: Variant, field: String, default_field: String) -> float:
	var seconds := float(record.get(field))
	if is_equal_approx(seconds, -1.0):
		return float(config.get(default_field))
	return seconds


## Единственное смещение для короткого имени кости (в данных кость может быть с префиксом
## рига, например DEF-spine.002): сверяем окончание имени, а не полное совпадение.
func _single_offset(record: Variant, short_bone: String) -> Variant:
	var pose: Variant = record.get(&"pose")
	assert_bool(pose is Array) \
		.override_failure_message("у записи нет поля pose: Array[ActionPoseOffset] (plan.md, «Реестр»)") \
		.is_true()
	if not (pose is Array):
		return null
	var offsets: Array = pose
	var found: Array = []
	for offset: Variant in offsets:
		if offset == null:
			continue
		if String(StringName(offset.get(&"bone"))).ends_with(short_bone):
			found.append(offset)
	assert_int(found.size()) \
		.override_failure_message("в позе ровно одно смещение для кости «%s» (найдено %d)" % [short_bone, found.size()]) \
		.is_equal(1)
	return found[0] if found.size() == 1 else null


func _assert_axis(offset: Variant, expected: Vector3, contract: String) -> void:
	var axis: Variant = offset.get(&"axis")
	if not (axis is Vector3):
		assert_bool(false) \
			.override_failure_message("%s: axis — Vector3" % contract) \
			.is_true()
		return
	assert_float((axis as Vector3).normalized().dot(expected)) \
		.override_failure_message("%s: ось совпадает с %s (dot ≈ 1)" % [contract, str(expected)]) \
		.is_greater(0.999)


func _degrees_total(record: Variant, short_bones: Array) -> float:
	var total := 0.0
	var pose: Variant = record.get(&"pose")
	if not (pose is Array):
		return total
	var offsets: Array = pose
	for offset: Variant in offsets:
		if offset == null:
			continue
		for short_bone: String in short_bones:
			if String(StringName(offset.get(&"bone"))).ends_with(short_bone):
				total += float(offset.get(&"degrees"))
	return total


func _has_property(resource: Resource, property_name: String) -> bool:
	for info: Dictionary in resource.get_property_list():
		if String(info.get("name", "")) == property_name:
			return true
	return false


func _load_script(path: String) -> GDScript:
	if not FileAccess.file_exists(path):
		return null
	return load(ResourceUID.path_to_uid(path)) as GDScript
