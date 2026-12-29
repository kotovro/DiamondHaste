extends GdUnitTestSuite
## Подсказка HUD о действии (DIA-58, plan.md, «Интеграционные тесты»; decision-04 = C).
##
## HUD читает снимок ActionSnapshot по контракту T-31: сигнал action_changed(snapshot) и
## метод snapshot(). Поэтому источник здесь — поддельный узел с этим контрактом, а вид —
## настоящий Hud из scenes/main.tscn (со своей сценой и уникальными именами узлов).
##
## Проверяется наблюдаемое для игрока: текст «кладёшь…» появляется по снимку и исчезает по
## завершении/отмене, а при мгновенном «взять» (0 с) не мелькает. Имя узла подсказки не
## проверяется: ищется видимая метка с переводом ключа (подсказка может быть новой или
## переиспользовать существующую).

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const HUD_SCRIPT_PATH := "res://scripts/ui/hud.gd"
const ACTION_STATE_PATH := "res://scripts/player/action_state.gd"
const ACTION_SNAPSHOT_PATH := "res://scripts/player/action_snapshot.gd"
const PUT_DOWN_KEY := &"hud.action.putting_down"
## DIA-60: подсказка прицела — свой ключ (план, «Связь с HUD»): «Прицел: отпусти F — бросок».
const AIM_KEY := &"hud.action.aiming"
## Ключ «взять» в плане необязателен: если его нет, HUD не должен показывать и его.
const PICK_UP_KEY := &"hud.action.picking_up"

var main: Node
var hud: Control
var source: ActionSource
var snapshot_script: GDScript


## Источник снимка по контракту T-31 (утиный): сигнал и метод.
class ActionSource:
	extends Node

	signal action_changed(snapshot: RefCounted)

	var last: RefCounted

	func snapshot() -> RefCounted:
		return last

	func push(snapshot: RefCounted) -> void:
		last = snapshot
		action_changed.emit(snapshot)


func before_test() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func after_test() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func test_hint_appears_on_put_down_and_disappears_on_finish() -> void:
	if not _bind():
		return
	var hint := TranslationServer.translate(PUT_DOWN_KEY)
	assert_str(hint) \
		.override_failure_message("ключ hud.action.putting_down должен быть в locale/ru.po (plan.md, «Файлы»)") \
		.is_not_equal(String(PUT_DOWN_KEY))
	assert_bool(_hint_visible(hint)) \
		.override_failure_message("до действия подсказки нет").is_false()
	source.push(_snapshot(&"put_down", true, 0.0))
	await get_tree().process_frame
	assert_bool(_hint_visible(hint)) \
		.override_failure_message("подсказка «кладёшь…» появляется по снимку активного действия").is_true()
	source.push(_snapshot(&"put_down", false, 1.0))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(_hint_visible(hint)) \
		.override_failure_message("по завершении подсказка исчезает").is_false()


func test_hint_disappears_on_cancel() -> void:
	if not _bind():
		return
	var hint := TranslationServer.translate(PUT_DOWN_KEY)
	source.push(_snapshot(&"put_down", true, 0.2))
	await get_tree().process_frame
	assert_bool(_hint_visible(hint)) \
		.override_failure_message("во время действия подсказка видна").is_true()
	var cancelled := _snapshot(&"put_down", false, 0.5)
	if cancelled == null:
		return
	var reason := _cancel_reason("MOVE")
	if reason >= 0:
		cancelled.set(&"cancel_reason", reason)
	source.push(cancelled)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(_hint_visible(hint)) \
		.override_failure_message("по отмене подсказка исчезает").is_false()


func test_pick_up_does_not_flash_hint() -> void:
	if not _bind():
		return
	var put_down_hint := TranslationServer.translate(PUT_DOWN_KEY)
	var pick_up_hint := TranslationServer.translate(PICK_UP_KEY)
	source.push(_snapshot(&"pick_up", true, 0.0))
	await get_tree().process_frame
	assert_bool(_hint_visible(put_down_hint)) \
		.override_failure_message("при мгновенном «взять» подсказка укладки не мелькает").is_false()
	assert_bool(_hint_visible(pick_up_hint)) \
		.override_failure_message("при «взять» 0 с HUD не показывает отдельную подсказку").is_false()
	source.push(_snapshot(&"pick_up", false, 1.0))
	await get_tree().process_frame
	assert_bool(_hint_visible(put_down_hint)).is_false()
	assert_bool(_hint_visible(pick_up_hint)).is_false()


## DIA-60: прицел — удерживаемое действие, и подсказка должна объяснять, что отпускание F
## и есть бросок (план, «Связь с HUD»). Подсказка читает тот же снимок, что и укладка.
func test_aim_hint_appears_on_snapshot_and_disappears_on_throw() -> void:
	if not _bind():
		return
	var aim_hint := TranslationServer.translate(AIM_KEY)
	assert_str(aim_hint) \
		.override_failure_message("ключ hud.action.aiming должен быть в locale/ru.po (plan.md, «Файлы»)") \
		.is_not_equal(String(AIM_KEY))
	var put_down_hint := TranslationServer.translate(PUT_DOWN_KEY)
	assert_bool(_hint_visible(aim_hint)) \
		.override_failure_message("до прицела подсказки нет").is_false()
	source.push(_snapshot(&"throw", true, 0.0))
	await get_tree().process_frame
	assert_bool(_hint_visible(aim_hint)) \
		.override_failure_message("К1: подсказка прицела появляется по снимку активного действия «throw»") \
		.is_true()
	assert_bool(_hint_visible(put_down_hint)) \
		.override_failure_message("во время прицела подсказка укладки не показывается") \
		.is_false()
	# Отпускание F: действие завершилось, бросок — снимок неактивен.
	source.push(_snapshot(&"throw", false, 1.0))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(_hint_visible(aim_hint)) \
		.override_failure_message("К3: после броска подсказка прицела исчезает") \
		.is_false()
	for i in 5:
		await get_tree().process_frame
		assert_bool(_hint_visible(aim_hint)) \
			.override_failure_message("после броска подсказка не мелькает (кадр %d)" % i) \
			.is_false()


## DIA-60, К6: прицел снимается потерей алмаза или блоком управления — подсказка уходит
## по отмене, а не остаётся висеть.
func test_aim_hint_disappears_on_cancel() -> void:
	if not _bind():
		return
	var aim_hint := TranslationServer.translate(AIM_KEY)
	assert_str(aim_hint) \
		.override_failure_message("ключ hud.action.aiming должен быть в locale/ru.po (plan.md, «Файлы»)") \
		.is_not_equal(String(AIM_KEY))
	source.push(_snapshot(&"throw", true, 0.3))
	await get_tree().process_frame
	assert_bool(_hint_visible(aim_hint)) \
		.override_failure_message("во время прицела подсказка видна").is_true()
	var cancelled := _snapshot(&"throw", false, 0.3)
	if cancelled == null:
		return
	var reason := _cancel_reason("LOST_ITEM")
	if reason >= 0:
		cancelled.set(&"cancel_reason", reason)
	source.push(cancelled)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(_hint_visible(aim_hint)) \
		.override_failure_message("К6: по отмене прицела подсказка исчезает") \
		.is_false()


# --- Помощники -----------------------------------------------------------------


func _bind() -> bool:
	var hud_script := _load_script(HUD_SCRIPT_PATH)
	assert_object(hud_script) \
		.override_failure_message("нет %s" % HUD_SCRIPT_PATH).is_not_null()
	if hud_script == null:
		return false
	assert_bool(_script_has_method(hud_script, &"bind_actions")) \
		.override_failure_message("у Hud нет bind_actions(source): контракт снимка T-31 (plan.md)").is_true()
	if not _script_has_method(hud_script, &"bind_actions"):
		return false
	var script := _load_script(ACTION_SNAPSHOT_PATH)
	assert_object(script) \
		.override_failure_message("нет %s: ActionSnapshot — снимок действия для подсказки HUD (plan.md, «Снимок»)" % ACTION_SNAPSHOT_PATH) \
		.is_not_null()
	if script == null:
		return false
	assert_bool(script.has_method(&"of")) \
		.override_failure_message("ActionSnapshot.of(action_id, active, progress) (plan.md)").is_true()
	if not script.has_method(&"of"):
		return false
	snapshot_script = script
	var packed: PackedScene = load(ResourceUID.path_to_uid(MAIN_SCENE_PATH)) as PackedScene
	assert_object(packed).override_failure_message("нет %s" % MAIN_SCENE_PATH).is_not_null()
	if packed == null:
		return false
	main = auto_free(packed.instantiate()) as Node
	add_child(main)
	hud = main.get_node("UI/HUD") as Control
	assert_object(hud).override_failure_message("в scenes/main.tscn нет узла UI/HUD").is_not_null()
	if hud == null:
		return false
	source = auto_free(ActionSource.new()) as ActionSource
	source.name = "ActionSource"
	add_child(source)
	var initial := _snapshot(&"", false, 0.0)
	if initial == null:
		return false
	source.last = initial
	hud.call(&"bind_actions", source)
	hud.show()
	# HUD обрабатывает начальный snapshot() синхронно в bind_actions; отдельный кадр не нужен.
	return true


func _snapshot(action_id: StringName, active: bool, progress: float) -> RefCounted:
	if snapshot_script == null:
		assert_bool(false) \
			.override_failure_message("ActionSnapshot не загружен — снимок не создать").is_true()
		return null
	var snapshot: Variant = snapshot_script.call(&"of", action_id, active, progress)
	assert_object(snapshot).override_failure_message("ActionSnapshot.of вернул null").is_not_null()
	return snapshot as RefCounted


## Видимая метка с точным текстом подсказки. Имя узла не важно: вид мог переиспользовать
## существующую метку или создать новую.
func _hint_visible(text: String) -> bool:
	if hud == null:
		return false
	for node: Node in hud.find_children("*", "", true, false):
		var label_text := _label_text(node)
		if label_text != text:
			continue
		if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():
			continue
		return true
	return false


func _label_text(node: Node) -> String:
	if node is Label:
		return (node as Label).text
	if node is RichTextLabel:
		return (node as RichTextLabel).text
	return ""


func _cancel_reason(name: String) -> int:
	var state_script := _load_script(ACTION_STATE_PATH)
	if state_script == null:
		return -1
	var constants: Dictionary = state_script.get_script_constant_map()
	var reasons: Variant = constants.get("CancelReason", null)
	if not (reasons is Dictionary):
		return -1
	var reason: Variant = (reasons as Dictionary).get(name, null)
	return int(reason) if reason != null else -1


func _load_script(path: String) -> GDScript:
	if not FileAccess.file_exists(path):
		return null
	return load(ResourceUID.path_to_uid(path)) as GDScript


## Есть ли у скрипта метод (в том числе instance-метод): в Godot 4.7
## Script.has_method() истинен только для static/встроенных, поэтому смотрим список методов.
func _script_has_method(script: Script, method: StringName) -> bool:
	for entry: Dictionary in script.get_script_method_list():
		if StringName(entry.get("name", "")) == method:
			return true
	return false
