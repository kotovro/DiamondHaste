extends Control
## Оверлеи сессии: справка, подтверждение выхода, экран итога, знак «напарник не подключён».
## Только вид: состояния приходят из Session.apply_state(), нажатия уходят сигналами.

signal help_closed
signal quit_confirmed
signal quit_cancelled
signal menu_pressed

@onready var help_panel: Control = %HelpPanel
@onready var confirm_panel: Control = %ConfirmPanel
@onready var result_panel: Control = %ResultPanel
@onready var partner_label: Label = %PartnerSign
@onready var help_back: Button = %HelpBack
@onready var confirm_yes: Button = %ConfirmYes
@onready var confirm_no: Button = %ConfirmNo
@onready var result_menu: Button = %ResultMenu


func _ready() -> void:
	help_back.pressed.connect(func() -> void: help_closed.emit())
	confirm_yes.pressed.connect(func() -> void: quit_confirmed.emit())
	confirm_no.pressed.connect(func() -> void: quit_cancelled.emit())
	result_menu.pressed.connect(func() -> void: menu_pressed.emit())
	_show_only_none()


## Показать то, что соответствует состоянию сессии и подсостоянию напарника.
func apply_state(state: int, partner: int) -> void:
	help_panel.visible = state == SessionFlow.State.HELP
	result_panel.visible = state == SessionFlow.State.RESULT
	var in_level := state == SessionFlow.State.IN_GAME or state == SessionFlow.State.START_WAIT
	partner_label.visible = in_level and partner == Session.PartnerState.NONE
	if not in_level:
		confirm_panel.visible = false


func show_quit_confirm() -> void:
	confirm_panel.visible = true
	confirm_no.grab_focus()


func hide_quit_confirm() -> void:
	confirm_panel.visible = false


## Сообщение в меню — по ключу локализации: перевод на границе вида (T-39).
func show_notice(key: StringName, args: Array = []) -> void:
	var menu := get_tree().get_first_node_in_group("main_menu")
	if menu == null or not menu.has_method("show_error"):
		return
	var text := tr(key)
	if not args.is_empty():
		text = text % args
	menu.show_error(text)


func _show_only_none() -> void:
	help_panel.visible = false
	confirm_panel.visible = false
	result_panel.visible = false
	partner_label.visible = false
