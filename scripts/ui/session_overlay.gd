extends Control
## Оверлеи сессии: справка, подтверждение выхода, экран итога, знак «напарник не подключён».
## Только вид: состояния приходят из Session.apply_state(), нажатия уходят сигналами.

signal help_closed
signal quit_confirmed
signal quit_cancelled
signal menu_pressed
## Экран выбора стартового чекпоинта (DIA-15): выбран вариант и подтверждение (только хост).
signal start_selected(id: String)
signal start_confirmed

@onready var help_panel: Control = %HelpPanel
@onready var confirm_panel: Control = %ConfirmPanel
@onready var result_panel: Control = %ResultPanel
@onready var start_panel: Control = %StartChoice
@onready var start_options: VBoxContainer = %Options
@onready var start_confirm: Button = %Confirm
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
	start_confirm.pressed.connect(func() -> void: start_confirmed.emit())
	_show_only_none()


## Показать то, что соответствует состоянию сессии и подсостоянию напарника.
## Знак «напарник не подключён» — только у хоста: он приглашает, ему и адрес.
func apply_state(state: int, partner: int, is_host: bool = false) -> void:
	help_panel.visible = state == SessionFlow.State.HELP
	result_panel.visible = state == SessionFlow.State.RESULT
	if state == SessionFlow.State.RESULT:
		# Итог и выбор старта не показываются вместе (DIA-68).
		start_panel.visible = false
	var in_level := state == SessionFlow.State.IN_GAME or state == SessionFlow.State.START_WAIT
	var show_partner := in_level and is_host and partner == Session.PartnerState.NONE
	partner_label.visible = show_partner
	if show_partner:
		partner_label.text = tr("ui.session.partner_waiting") % local_address()
	if not in_level:
		confirm_panel.visible = false


## Адрес для подключения: первый локальный IPv4, иначе петля (Д23).
func local_address() -> String:
	for address in IP.get_local_addresses():
		if address.count(".") == 3 and not address.begins_with("127."):
			return address
	return "127.0.0.1"


func show_quit_confirm() -> void:
	confirm_panel.visible = true
	confirm_no.grab_focus()


func hide_quit_confirm() -> void:
	confirm_panel.visible = false


## Экран выбора стартового чекпоинта (DIA-15): список доступных стартов, отметки, выбранный.
## Указатель двигает только хост (7.1 A): у клиента кнопки неактивны.
func show_start_choice(options: PackedStringArray, selected: String, host_farthest: String,
		partner_farthest: String, current: String, is_host: bool) -> void:
	result_panel.visible = false
	start_panel.visible = true
	for child: Node in start_options.get_children():
		child.queue_free()
	for i in options.size():
		var id := options[i]
		var button := Button.new()
		button.text = _option_text(i, id, selected, host_farthest, partner_farthest, current)
		button.disabled = not is_host
		button.pressed.connect(func() -> void: start_selected.emit(id))
		start_options.add_child(button)
		if id == selected:
			button.grab_focus()
	start_confirm.disabled = not is_host


func hide_start_choice() -> void:
	start_panel.visible = false


func _option_text(index: int, id: String, selected: String, host_farthest: String,
		partner_farthest: String, current: String) -> String:
	var marks := PackedStringArray()
	if id == current:
		marks.append(tr("ui.start.mark.current"))
	if id == host_farthest:
		marks.append(tr("ui.start.mark.host"))
	if id == partner_farthest:
		marks.append(tr("ui.start.mark.partner"))
	if id == selected:
		marks.append(tr("ui.start.mark.selected"))
	var suffix := (" — " + ", ".join(marks)) if not marks.is_empty() else ""
	return "%d. %s%s" % [index + 1, id, suffix]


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
	start_panel.visible = false
	partner_label.visible = false
