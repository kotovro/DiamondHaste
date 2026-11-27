class_name Hud
extends Control
## HUD: прочность алмаза, выносливость локального игрока и лента событий.
##
## Вид (DIA-52): подписка на сигналы, виджеты, затемнение на тревогу и перевод ключей (tr).
## Что показать — ключ и аргументы — решает HudFormatter (чистая логика), числа и цвета —
## HudConfig. Main подключает алмаз (bind_diamond), локального игрока (bind_player) и
## секцию (bind_section).

@export var config: HudConfig

@onready var durability_label: Label = %DurabilityLabel
@onready var stamina_panel: Control = %StaminaPanel
@onready var stamina_bar: ProgressBar = %StaminaBar
@onready var stamina_hint: Label = %StaminaHint
@onready var event_label: Label = %EventLabel
@onready var reset_fade: ColorRect = %ResetFade

var _player: Player
var _event_tween: Tween
var _section: SectionRoot
var _fade_tween: Tween
var _formatter: HudFormatter


func _ready() -> void:
	if config == null:
		config = HudConfig.new()
	_formatter = HudFormatter.from_config(config, multiplayer.get_unique_id())
	stamina_panel.hide()
	event_label.text = ""
	reset_fade.modulate.a = 0.0
	reset_fade.hide()


func bind_diamond(diamond: Diamond) -> void:
	diamond.durability_changed.connect(_on_durability_changed)
	diamond.picked_up.connect(func(id: int) -> void: _show_event(_formatter.picked_up(id)))
	diamond.put_down.connect(func(id: int) -> void: _show_event(_formatter.put_down(id)))
	diamond.passed.connect(_on_passed)
	diamond.thrown.connect(func(id: int) -> void: _show_event(_formatter.thrown(id)))
	diamond.caught.connect(func(id: int, _thrower: int) -> void: _show_event(_formatter.caught(id)))
	diamond.damaged.connect(_on_damaged)
	diamond.destroyed.connect(func() -> void: _show_event(_formatter.destroyed()))
	_on_durability_changed(diamond.durability_value, diamond.max_durability())


func bind_player(player: Player) -> void:
	_player = player
	player.carry.stamina.changed.connect(_on_stamina_changed)
	player.carry.carrying_changed.connect(_on_carrying_changed)
	_refresh_stamina()


func bind_section(section: SectionRoot) -> void:
	_section = section
	section.alarm_started.connect(_on_alarm_started)
	section.section_reset.connect(_on_section_reset)


func _on_durability_changed(current: float, maximum: float) -> void:
	durability_label.text = _text(_formatter.durability(current, maximum))


func _on_passed(from_id: int, to_id: int) -> void:
	_show_event(_formatter.passed(from_id, to_id))


func _on_damaged(amount: float, current: float, maximum: float) -> void:
	if current > 0.0:
		_show_event(_formatter.damaged(amount, maximum))


func _on_stamina_changed(_current: float, _maximum: float) -> void:
	_refresh_stamina()


func _on_carrying_changed(_carrying: bool) -> void:
	_refresh_stamina()


func _refresh_stamina() -> void:
	if _player == null:
		return
	var carry := _player.carry
	var ratio := carry.stamina.ratio()
	var carrying := carry.is_carrying()
	stamina_panel.visible = carrying or ratio < 1.0
	stamina_bar.value = ratio * 100.0
	stamina_bar.modulate = config.low_color if ratio < config.low_stamina_ratio else config.normal_color
	var min_ratio := carry.config.min_stamina_to_pick_up / carry.config.max_stamina
	stamina_hint.text = _text(_formatter.stamina_hint(carrying, ratio, min_ratio))


## Затемнение начинается так, чтобы закончиться к сбросу.
func _on_alarm_started(_cause: int, _actor_id: int) -> void:
	var fade_seconds := _section.config.reset_fade_seconds
	var wait := maxf(0.0, _section.config.reset_delay - fade_seconds)
	_start_fade()
	reset_fade.show()
	_fade_tween.tween_interval(wait)
	_fade_tween.tween_property(reset_fade, "modulate:a", 1.0, fade_seconds)


func _on_section_reset(_section_id: String) -> void:
	_start_fade()
	_fade_tween.tween_property(reset_fade, "modulate:a", 0.0, _section.config.reset_fade_seconds)
	_fade_tween.tween_callback(reset_fade.hide)


func _start_fade() -> void:
	if _fade_tween:
		_fade_tween.kill()
	_fade_tween = create_tween()


func _show_event(message: HudMessage) -> void:
	event_label.text = _text(message)
	event_label.modulate.a = 1.0
	if _event_tween:
		_event_tween.kill()
	_event_tween = create_tween()
	_event_tween.tween_interval(config.event_seconds)
	_event_tween.tween_property(event_label, "modulate:a", 0.0, 0.5)


## Перевод — только на границе вида: аргументы-ключи тоже переводятся, числа — как есть.
func _text(message: HudMessage) -> String:
	var text := tr(message.key)
	if message.args.is_empty():
		return text
	var translated: Array = []
	for arg in message.args:
		translated.append(tr(arg) if arg is StringName else arg)
	return text % translated
