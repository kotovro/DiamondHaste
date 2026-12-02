extends GdUnitTestSuite
## Меню подключения (coverage-analysis §6): занятость кнопок, ошибка, адрес и порт.
## Проверяется сцена целиком: раскладка `%`-узлов и проводка сигналов, а не только скрипт.

const MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")


func before_test() -> void:
	# Меню входит в группу main_menu: чужие экземпляры не должны переживать тест.
	for node: Node in get_tree().get_nodes_in_group("main_menu"):
		node.remove_from_group("main_menu")


func test_defaults_are_ready_to_host_and_join() -> void:
	var menu := _spawn()
	assert_str(_edit(menu, "AddressEdit").text).override_failure_message(
		"адрес по умолчанию — петля").is_equal("127.0.0.1")
	assert_str(_edit(menu, "PortEdit").text).override_failure_message(
		"порт по умолчанию подставлен").is_equal(str(Network.DEFAULT_PORT))
	assert_bool(_button(menu, "HostButton").disabled).is_false()
	assert_bool(_button(menu, "JoinButton").disabled).is_false()


func test_host_button_reports_port_and_blocks_both_buttons() -> void:
	var menu := _spawn()
	var signals := SignalLog.watch(menu)
	_edit(menu, "PortEdit").text = "25000"
	_button(menu, "HostButton").pressed.emit()
	assert_int(signals.count("host_requested")).is_equal(1)
	assert_int(signals.args("host_requested")[0]).is_equal(25000)
	assert_bool(_button(menu, "HostButton").disabled).is_true()
	assert_bool(_button(menu, "JoinButton").disabled).override_failure_message(
		"пока идёт запуск, вторую кнопку не нажать").is_true()
	assert_str(_label(menu, "StatusLabel").text).is_equal(tr("ui.menu.starting"))


func test_join_button_reports_trimmed_address_and_port() -> void:
	var menu := _spawn()
	var signals := SignalLog.watch(menu)
	_edit(menu, "AddressEdit").text = " 10.0.0.5 "
	_edit(menu, "PortEdit").text = "27015"
	_button(menu, "JoinButton").pressed.emit()
	assert_array(signals.args("join_requested")).is_equal(["10.0.0.5", 27015])
	assert_str(_label(menu, "StatusLabel").text).is_equal(tr("ui.menu.connecting") % "10.0.0.5")


func test_empty_address_falls_back_to_loopback() -> void:
	var menu := _spawn()
	var signals := SignalLog.watch(menu)
	_edit(menu, "AddressEdit").text = "   "
	_button(menu, "JoinButton").pressed.emit()
	assert_array(signals.args("join_requested")).is_equal(["127.0.0.1", Network.DEFAULT_PORT])


func test_invalid_port_falls_back_to_default() -> void:
	for text: String in ["0", "abc", "70000", "-5"]:
		var menu := _spawn()
		var signals := SignalLog.watch(menu)
		_edit(menu, "PortEdit").text = text
		_button(menu, "HostButton").pressed.emit()
		assert_int(signals.args("host_requested")[0]).override_failure_message(
			"порт «%s» заменяется на стандартный" % text).is_equal(Network.DEFAULT_PORT)


func test_show_error_reenables_buttons_and_sets_message() -> void:
	var menu := _spawn()
	menu.call("set_busy", true, "ждём")
	menu.call("show_error", "порт занят")
	assert_bool(_button(menu, "HostButton").disabled).is_false()
	assert_bool(_button(menu, "JoinButton").disabled).is_false()
	assert_str(_label(menu, "StatusLabel").text).is_equal("порт занят")


func test_help_button_requests_help() -> void:
	var menu := _spawn()
	var signals := SignalLog.watch(menu)
	_button(menu, "HelpButton").pressed.emit()
	assert_int(signals.count("help_requested")).is_equal(1)


func _spawn() -> Control:
	var menu := auto_free(MENU_SCENE.instantiate()) as Control
	add_child(menu)
	return menu


func _button(menu: Control, node_name: String) -> Button:
	return menu.get_node("%" + node_name) as Button


func _edit(menu: Control, node_name: String) -> LineEdit:
	return menu.get_node("%" + node_name) as LineEdit


func _label(menu: Control, node_name: String) -> Label:
	return menu.get_node("%" + node_name) as Label
