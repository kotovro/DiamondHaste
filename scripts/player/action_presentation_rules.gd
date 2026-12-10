class_name ActionPresentationRules
extends RefCounted
## Правила канала презентации действий (DIA-98, T-59): канон id и «следующее состояние или
## null». Без узлов, сети, `Input` и реестра — класс решает только, менять ли снимок.
##
## Канон один на отправку, приём и поиск в реестре: обрезка пробелов и нижний регистр.
## Иначе `&"Put_Down"` из другой сборки не нашёл бы запись, а опечатка в данных тихо ломала
## бы позу. Фильтр «есть запись / нет записи» сюда намеренно не входит: его делает
## наблюдатель с конфигом, поэтому неизвестный id проходит молча (П4).


## Идентификатор действия приводится к канону: обрезка пробелов и нижний регистр.
## Пустой id и id из одних пробелов дают пустой id, а не «пробел»: иначе опечатка в данных
## искала бы запись « ».
static func normalize_id(raw: StringName) -> StringName:
	return StringName(String(raw).strip_edges().to_lower())


## Следующее состояние канала или `null`, если менять нечего:
##  - id нормализуется; пустой id при любой активности → `null` (показывать нечего);
##  - та же пара «id + active», что уже в снимке → `null` (повтор не перезапускает клип);
##  - иначе — новый `ActionPresentation`; другой id при `active = true` заменяет текущий,
##    потому что канал однозначный: двух одновременных действий в машине не бывает.
static func next(current: ActionPresentation, action_id: StringName,
		active: bool) -> ActionPresentation:
	var normalized := normalize_id(action_id)
	if normalized.is_empty():
		return null
	if current != null and current.is_same(normalized, active):
		return null
	return ActionPresentation.of(normalized, active)
