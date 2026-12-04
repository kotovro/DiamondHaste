extends GdUnitTestSuite
## Оверлеи сессии (coverage-analysis §6): что видно в каждом состоянии, кнопки выхода,
## экран выбора старта и сообщение в меню. Вид не решает — только показывает.

const OVERLAY_SCENE := preload("res://scenes/ui/session_overlay.tscn")
const MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")


func before_test() -> void:
	for node: Node in get_tree().get_nodes_in_group("main_menu"):
		node.remove_from_group("main_menu")


func test_nothing_is_shown_on_ready() -> void:
	var overlay := _spawn_overlay()
	for node_name: String in ["HelpPanel", "ConfirmPanel", "ResultPanel", "StartChoice", "PartnerSign"]:
		assert_bool(_control(overlay, node_name).visible).override_failure_message(
			"%s скрыт до первого состояния" % node_name).is_false()


func test_help_state_shows_only_help() -> void:
	var overlay := _spawn_overlay()
	overlay.call("apply_state", SessionFlow.State.HELP, 0)
	assert_bool(_control(overlay, "HelpPanel").visible).is_true()
	assert_bool(_control(overlay, "ResultPanel").visible).is_false()
	assert_bool(_control(overlay, "PartnerSign").visible).is_false()


func test_result_state_shows_result_and_hides_start_choice() -> void:
	var overlay := _spawn_overlay()
	overlay.call("show_start_choice", PackedStringArray(["cp_0"]), "cp_0", "cp_0", "", "cp_0", true)
	assert_bool(_control(overlay, "StartChoice").visible).is_true()
	overlay.call("apply_state", SessionFlow.State.RESULT, Session.PartnerState.NONE)
	assert_bool(_control(overlay, "ResultPanel").visible).is_true()
	assert_bool(_control(overlay, "StartChoice").visible).override_failure_message(
		"итог и выбор старта не показываются вместе (DIA-68)").is_false()


func test_partner_sign_only_for_host_in_level_without_partner() -> void:
	var overlay := _spawn_overlay()
	overlay.call("apply_state", SessionFlow.State.IN_GAME, Session.PartnerState.NONE, true)
	assert_bool(_control(overlay, "PartnerSign").visible).override_failure_message(
		"хост в игре без напарника видит приглашение").is_true()
	assert_bool(_label(overlay, "PartnerSign").text.is_empty()).override_failure_message(
		"в приглашении есть адрес").is_false()
	overlay.call("apply_state", SessionFlow.State.IN_GAME, Session.PartnerState.NONE, false)
	assert_bool(_control(overlay, "PartnerSign").visible).override_failure_message(
		"клиенту чужой адрес не показываем").is_false()
	overlay.call("apply_state", SessionFlow.State.IN_GAME, Session.PartnerState.PRESENT, true)
	assert_bool(_control(overlay, "PartnerSign").visible).is_false()
	overlay.call("apply_state", SessionFlow.State.HELP, Session.PartnerState.NONE, true)
	assert_bool(_control(overlay, "PartnerSign").visible).override_failure_message(
		"вне уровня знак не нужен").is_false()


func test_leaving_the_level_hides_quit_confirm() -> void:
	var overlay := _spawn_overlay()
	overlay.call("show_quit_confirm")
	assert_bool(_control(overlay, "ConfirmPanel").visible).is_true()
	overlay.call("apply_state", SessionFlow.State.MAIN_MENU, Session.PartnerState.NONE)
	assert_bool(_control(overlay, "ConfirmPanel").visible).is_false()
	overlay.call("show_quit_confirm")
	overlay.call("hide_quit_confirm")
	assert_bool(_control(overlay, "ConfirmPanel").visible).is_false()


func test_quit_confirm_buttons_emit_answers() -> void:
	var overlay := _spawn_overlay()
	var signals := SignalLog.watch(overlay)
	_button(overlay, "ConfirmYes").pressed.emit()
	_button(overlay, "ConfirmNo").pressed.emit()
	assert_int(signals.count("quit_confirmed")).is_equal(1)
	assert_int(signals.count("quit_cancelled")).is_equal(1)


func test_start_choice_lists_options_with_marks_for_host() -> void:
	var overlay := _spawn_overlay()
	overlay.call("show_start_choice", PackedStringArray(["cp_0", "cp_1"]), "cp_1",
		"cp_1", "", "cp_0", true)
	var options := _options(overlay)
	assert_int(options.get_child_count()).is_equal(2)
	var first := options.get_child(0) as Button
	var second := options.get_child(1) as Button
	assert_str(first.text).is_equal("1. cp_0 — %s" % tr("ui.start.mark.current"))
	assert_str(second.text).is_equal("2. cp_1 — %s, %s" % [
		tr("ui.start.mark.host"), tr("ui.start.mark.selected")])
	assert_bool(first.disabled).is_false()
	assert_bool(_button(overlay, "Confirm").disabled).is_false()


func test_start_choice_is_read_only_for_client() -> void:
	var overlay := _spawn_overlay()
	overlay.call("show_start_choice", PackedStringArray(["cp_0", "cp_1"]), "cp_0",
		"cp_0", "cp_1", "cp_0", false)
	var options := _options(overlay)
	assert_bool((options.get_child(0) as Button).disabled).override_failure_message(
		"указатель двигает только хост").is_true()
	assert_bool(_button(overlay, "Confirm").disabled).is_true()


func test_start_option_emits_selected_id() -> void:
	var overlay := _spawn_overlay()
	var signals := SignalLog.watch(overlay)
	overlay.call("show_start_choice", PackedStringArray(["cp_0", "cp_1"]), "cp_0",
		"cp_0", "", "cp_0", true)
	(_options(overlay).get_child(1) as Button).pressed.emit()
	assert_array(signals.args("start_selected")).is_equal(["cp_1"])


func test_notice_goes_to_the_menu_status_line() -> void:
	var menu := auto_free(MENU_SCENE.instantiate()) as Control
	add_child(menu)
	var overlay := _spawn_overlay()
	overlay.call("show_notice", &"ui.join.refused_full", [])
	assert_str(_label(menu, "StatusLabel").text).override_failure_message(
		"отказ виден в меню (К5)").is_equal(tr("ui.join.refused_full"))


func _spawn_overlay() -> Control:
	var overlay := auto_free(OVERLAY_SCENE.instantiate()) as Control
	add_child(overlay)
	return overlay


func _control(overlay: Control, node_name: String) -> Control:
	return overlay.get_node("%" + node_name) as Control


func _button(overlay: Control, node_name: String) -> Button:
	return overlay.get_node("%" + node_name) as Button


func _label(menu: Control, node_name: String) -> Label:
	return menu.get_node("%" + node_name) as Label


func _options(overlay: Control) -> VBoxContainer:
	return overlay.get_node("%Options") as VBoxContainer
