class_name HudFormatter
extends RefCounted
## Правила текста HUD: какой ключ локализации и какие аргументы показать (DIA-52).
##
## Чистая логика: без узлов, без tr()/TranslationServer, без Input. Поэтому юнит-тесты
## проверяют ключи и числа и не зависят от языка. Аргументы-ключи — StringName:
## их переведёт вид (Hud) через tr().
## Числа и цвета — в HudConfig (T-37), не в константах кода.

var _config: HudConfig
var _local_id: int


static func from_config(source: HudConfig, local_id: int) -> HudFormatter:
	var formatter := HudFormatter.new()
	formatter._config = source if source != null else HudConfig.new()
	formatter._local_id = local_id
	return formatter


func config() -> HudConfig:
	return _config


## Свой peer id становится известен только после подключения: до этого у клиента он 1,
## и все тексты ленты говорили бы «ты». HUD обновляет id по событию подключения.
func set_local_id(peer_id: int) -> void:
	_local_id = peer_id


# --- Кто (для текстов ленты) ---------------------------------------------------

## Ключ роли по peer id: «ты», «хост» или «второй игрок».
func who(peer_id: int) -> StringName:
	if peer_id == _local_id:
		return &"ui.role.you"
	return &"ui.role.host" if peer_id == 1 else &"ui.role.player_2"


# --- Подсказка выносливости ----------------------------------------------------

func stamina_hint(carrying: bool, ratio: float, min_ratio_to_pick_up: float, coop: bool = false) -> HudMessage:
	if coop:
		return HudMessage.of(&"hud.stamina.coop", [], HudMessage.Channel.HINT)
	if carrying:
		if ratio < _config.low_stamina_ratio:
			return HudMessage.of(&"hud.stamina.low", [], HudMessage.Channel.HINT)
		return HudMessage.of(&"hud.stamina.carrying", [], HudMessage.Channel.HINT)
	if ratio < min_ratio_to_pick_up:
		return HudMessage.of(&"hud.stamina.below_threshold",
			[roundi(min_ratio_to_pick_up * 100.0)], HudMessage.Channel.HINT)
	return HudMessage.of(&"hud.stamina.resting", [], HudMessage.Channel.HINT)


# --- Подсказка действия (DIA-58) ----------------------------------------------

## Подсказка о действии, которое сейчас идёт у игрока; null — показывать нечего.
## Мгновенное «взять» (0 с) подсказки не получает: укладка и прицел — длинные действия.
func action_hint(action_id: StringName, active: bool) -> HudMessage:
	if not active:
		return null
	if action_id == &"put_down":
		return HudMessage.of(&"hud.action.putting_down", [], HudMessage.Channel.HINT)
	if action_id == &"throw":
		return HudMessage.of(&"hud.action.aiming", [], HudMessage.Channel.HINT)
	return null


# --- Прочность -----------------------------------------------------------------

func durability(current: float, maximum: float) -> HudMessage:
	return HudMessage.of(&"hud.durability",
		[_percent(current, maximum)], HudMessage.Channel.DURABILITY)


# --- События ленты -------------------------------------------------------------

func picked_up(who_id: int) -> HudMessage:
	return HudMessage.of(&"hud.event.picked_up", [who(who_id)])


func put_down(who_id: int) -> HudMessage:
	return HudMessage.of(&"hud.event.put_down", [who(who_id)])


func thrown(who_id: int) -> HudMessage:
	return HudMessage.of(&"hud.event.thrown", [who(who_id)])


func caught(who_id: int) -> HudMessage:
	return HudMessage.of(&"hud.event.caught", [who(who_id)])


func destroyed() -> HudMessage:
	return HudMessage.of(&"hud.event.destroyed")


func damaged(amount: float, maximum: float) -> HudMessage:
	return HudMessage.of(&"hud.event.damaged", [maxi(1, _percent(amount, maximum))])


## Чекпоинт достигнут (DIA-12): номер для игрока — с единицы.
func checkpoint(number: int) -> HudMessage:
	return HudMessage.of(&"hud.event.checkpoint", [number])


func passed(from_id: int, to_id: int) -> HudMessage:
	if to_id == _local_id:
		return HudMessage.of(&"hud.event.passed_to_me", [who(from_id)])
	if from_id == _local_id:
		return HudMessage.of(&"hud.event.passed_by_me")
	return HudMessage.of(&"hud.event.passed_other", [who(from_id), who(to_id)])


func _percent(value: float, maximum: float) -> int:
	if maximum <= 0.0:
		return 0
	return roundi(value / maximum * 100.0)
