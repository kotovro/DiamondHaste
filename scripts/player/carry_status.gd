class_name CarryStatus
extends RefCounted
## Снимок состояния переноса алмаза и выносливости (DIA-56).
##
## Готовый payload для подписчиков (UI, звук, подсказки, телеметрия): владелец состояния
## (PlayerCarry) собирает снимок и испускает его сигналом, а подписчики берут данные
## отсюда и не читают внутренности компонента (ARCHITECTURE.md, «Событийный трекинг»).

var carrying := false
var stamina_current := 0.0
var stamina_max := 0.0
var stamina_ratio := 0.0
## Порог, с которого можно поднять алмаз, в долях максимума.
var stamina_min_ratio := 0.0


static func of(status_carrying: bool, current: float, maximum: float,
		min_to_pick_up: float) -> CarryStatus:
	var status := CarryStatus.new()
	status.carrying = status_carrying
	status.stamina_current = current
	status.stamina_max = maximum
	status.stamina_ratio = current / maximum if maximum > 0.0 else 0.0
	status.stamina_min_ratio = min_to_pick_up / maximum if maximum > 0.0 else 0.0
	return status
