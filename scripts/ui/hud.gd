class_name Hud
extends Control
## HUD: прочность алмаза, выносливость локального игрока и лента событий.
##
## Вид (DIA-52): подписки на события, виджеты, затемнение и перевод ключей (tr).
## Состояние переноса приходит событием status_changed(CarryStatus) от владельца состояния
## (DIA-56), тайминг затемнения — событием reset_scheduled(delay) секции. HUD не читает
## потроха Player/PlayerCarry/SectionConfig: только сигналы и снимок status().
## Что показать решает HudFormatter, числа и цвета — HudConfig. Main подключает алмаз
## (bind_diamond), источник статуса (bind_status_source) и секцию (bind_section).
## Прочность алмаза показывает HudDurabilityScale: значок и шкала (DIA-71).

@export var config: HudConfig

@onready var durability_scale: HudDurabilityScale = %DurabilityScale
@onready var stamina_panel: Control = %StaminaPanel
@onready var stamina_bar: ProgressBar = %StaminaBar
@onready var stamina_hint: Label = %StaminaHint
@onready var event_label: Label = %EventLabel
@onready var action_hint: Label = %ActionHint
@onready var reset_fade: ColorRect = %ResetFade
@onready var balance_panel: Control = %BalancePanel
@onready var balance_bar: ProgressBar = %BalanceBar

var _event_tween: Tween
var _fade_tween: Tween
var _formatter: HudFormatter
var _status_source: Node
var _actions_source: Node
var _level_source: Node
var _progress_source: Node
var _last_status: CarryStatus
var _coop := false


func _ready() -> void:
	if config == null:
		config = HudConfig.new()
	_formatter = HudFormatter.from_config(config, multiplayer.get_unique_id())
	durability_scale.setup(config)
	# До подключения свой id у клиента равен 1 (офлайн) — обновляем, когда он станет известен.
	multiplayer.connected_to_server.connect(_refresh_local_id)
	multiplayer.peer_connected.connect(_on_peer_connected_local_id)
	stamina_panel.hide()
	balance_panel.hide()
	event_label.text = ""
	action_hint.text = ""
	action_hint.hide()
	reset_fade.modulate.a = 0.0
	reset_fade.hide()


## Свой peer id для текстов ленты: у клиента он появляется только после подключения.
func _refresh_local_id() -> void:
	_formatter.set_local_id(multiplayer.get_unique_id())


func _on_peer_connected_local_id(_peer_id: int) -> void:
	_refresh_local_id()


func bind_diamond(diamond: Diamond) -> void:
	diamond.durability_changed.connect(_on_durability_changed)
	diamond.picked_up.connect(func(id: int) -> void: _show_event(_formatter.picked_up(id)))
	diamond.put_down.connect(func(id: int) -> void: _show_event(_formatter.put_down(id)))
	diamond.passed.connect(_on_passed)
	diamond.thrown.connect(func(id: int) -> void: _show_event(_formatter.thrown(id)))
	diamond.caught.connect(func(id: int, _thrower: int) -> void: _show_event(_formatter.caught(id)))
	diamond.damaged.connect(_on_damaged)
	diamond.destroyed.connect(func() -> void: _show_event(_formatter.destroyed()))
	# Равновесие при несении вдвоём (DIA-50): шкала и её цвет/видимость.
	diamond.coop_joined.connect(func(_peer_id: int) -> void: _on_coop_joined())
	diamond.coop_left.connect(func(_peer_id: int) -> void: _on_coop_left())
	diamond.balance_changed.connect(_on_balance_changed)
	diamond.balance_stage_changed.connect(_on_balance_stage_changed)
	diamond.balance_lost.connect(func(_lean: Vector2) -> void: _on_coop_left())
	_on_durability_changed(diamond.durability_value, diamond.max_durability())


## Подписка на источник статуса переноса (DIA-56, контракт T-31): сигнал
## status_changed(status: CarryStatus) и метод status() -> CarryStatus для начального снимка.
## Источник — компонент с этим контрактом (сейчас PlayerCarry), а не весь Player.
func bind_status_source(source: Node) -> void:
	if _status_source != null and _status_source.is_connected(&"status_changed", _on_status_changed):
		_status_source.disconnect(&"status_changed", _on_status_changed)
	_status_source = source
	source.connect(&"status_changed", _on_status_changed)
	_on_status_changed(source.call(&"status") as CarryStatus)


## Подписка на источник действий персонажа (DIA-58, контракт снимка T-31): сигнал
## action_changed(snapshot: ActionSnapshot) и метод snapshot() для начального состояния.
## Подключён только к своему персонажу (Main): подсказка — локальному игроку.
func bind_actions(source: Node) -> void:
	if _actions_source != null and is_instance_valid(_actions_source) \
			and _actions_source.is_connected(&"action_changed", _on_action_changed):
		_actions_source.disconnect(&"action_changed", _on_action_changed)
	_actions_source = source
	if source == null:
		_on_action_changed(null)
		return
	source.connect(&"action_changed", _on_action_changed)
	_on_action_changed(source.call(&"snapshot") as ActionSnapshot)


## Подписка на события уровня (DIA-12): reset_scheduled(delay) — тайминг презентации,
## section_reset — конец сброса. Числа затемнения — в HudConfig, не в конфиге уровня.
func bind_level(source: Node) -> void:
	if _level_source != null:
		if _level_source.is_connected(&"reset_scheduled", _on_reset_scheduled):
			_level_source.disconnect(&"reset_scheduled", _on_reset_scheduled)
		if _level_source.is_connected(&"section_reset", _on_section_reset):
			_level_source.disconnect(&"section_reset", _on_section_reset)
	_level_source = source
	source.connect(&"reset_scheduled", _on_reset_scheduled)
	source.connect(&"section_reset", _on_section_reset)


## Знак «чекпоинт достигнут» (DIA-7): подписан на ProgressStore.checkpoint_recorded, а не на
## checkpoint_reached — «знак появился» значит «запись сделана или не нужна» (К27).
func bind_progress(store: Node) -> void:
	if _progress_source != null and is_instance_valid(_progress_source):
		if _progress_source.is_connected(&"checkpoint_recorded", _on_checkpoint_recorded):
			_progress_source.disconnect(&"checkpoint_recorded", _on_checkpoint_recorded)
	_progress_source = store
	if store != null:
		store.connect(&"checkpoint_recorded", _on_checkpoint_recorded)


## Служебное сообщение в ленту событий (например, ошибка сохранения, DIA-69).
func show_event(key: StringName) -> void:
	_show_event(HudMessage.of(key))


func _on_durability_changed(current: float, maximum: float) -> void:
	durability_scale.show_value(current, maximum)


func _on_damaged(amount: float, current: float, maximum: float) -> void:
	if current > 0.0:
		_show_event(_formatter.damaged(amount, maximum))


func _on_passed(from_id: int, to_id: int) -> void:
	_show_event(_formatter.passed(from_id, to_id))


## Состояние переноса из снимка: никаких чтений stamina/config компонента.
func _on_status_changed(status: CarryStatus) -> void:
	_last_status = status
	stamina_panel.visible = status.carrying or status.stamina_ratio < 1.0
	stamina_bar.value = status.stamina_ratio * 100.0
	stamina_bar.modulate = config.low_color if status.stamina_ratio < config.low_stamina_ratio \
		else config.normal_color
	_refresh_stamina_hint()


## Состояние действия из снимка: «кладёшь…» — только пока укладка идёт; отмена и
## завершение убирают подсказку, мгновенное «взять» её не показывает (DIA-58, К3).
func _on_action_changed(snapshot: ActionSnapshot) -> void:
	if snapshot == null:
		_show_action_hint(null)
		return
	_show_action_hint(_formatter.action_hint(snapshot.action_id, snapshot.active))


func _show_action_hint(message: HudMessage) -> void:
	if message == null:
		action_hint.text = ""
		action_hint.hide()
		return
	action_hint.text = _text(message)
	action_hint.show()


## Подсказка выносливости зависит от того, несём ли вдвоём (DIA-50).
func _refresh_stamina_hint() -> void:
	if _last_status == null:
		return
	stamina_hint.text = _text(_formatter.stamina_hint(
		_last_status.carrying, _last_status.stamina_ratio, _last_status.stamina_min_ratio, _coop))


func _on_coop_joined() -> void:
	_coop = true
	balance_panel.show()
	_refresh_stamina_hint()


func _on_coop_left() -> void:
	_coop = false
	balance_panel.hide()
	_refresh_stamina_hint()


func _on_balance_changed(_lean: Vector2, ratio: float, _stage: int) -> void:
	balance_bar.value = ratio * 100.0


func _on_balance_stage_changed(stage: int, _previous: int) -> void:
	balance_bar.modulate = config.balance_critical_color if stage == CoopCarry.Stage.CRITICAL \
		else config.normal_color


## Хост запланировал сброс: затемнение начинается так, чтобы закончиться к сбросу.
func _on_reset_scheduled(delay: float) -> void:
	var fade_seconds := config.fade_seconds
	var wait := maxf(0.0, delay - fade_seconds)
	_start_fade()
	reset_fade.show()
	_fade_tween.tween_interval(wait)
	_fade_tween.tween_property(reset_fade, "modulate:a", 1.0, fade_seconds)


func _on_section_reset(_section_id: String) -> void:
	_start_fade()
	_fade_tween.tween_property(reset_fade, "modulate:a", 0.0, config.fade_seconds)
	_fade_tween.tween_callback(reset_fade.hide)


## Чекпоинт записан: знак в ленте событий (DIA-7, DIA-12). record_changed на знак не влияет.
func _on_checkpoint_recorded(index: int, _checkpoint_id: String, _record_changed: bool) -> void:
	_show_event(_formatter.checkpoint(index + 1))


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
	for arg: Variant in message.args:
		translated.append(tr(arg) if arg is StringName else arg)
	return text % translated
