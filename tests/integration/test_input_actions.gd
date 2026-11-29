extends GdUnitTestSuite
## Действия ввода (DIA-50, часть 5): level_balance (R) есть и у него клавиша R;
## существующие действия на месте.

const REQUIRED_ACTIONS: Array[String] = [
	"move_forward", "move_back", "move_left", "move_right",
	"jump", "interact", "pass_diamond", "throw_diamond", "level_balance",
]


func test_required_actions_present() -> void:
	for action: String in REQUIRED_ACTIONS:
		assert_bool(InputMap.has_action(action)) \
			.override_failure_message("нет действия %s" % action).is_true()


func test_level_balance_has_r_key() -> void:
	var events := InputMap.action_get_events("level_balance")
	var has_r := false
	for event: InputEvent in events:
		if event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_R:
			has_r = true
	assert_bool(has_r).override_failure_message("у level_balance нет клавиши R").is_true()
