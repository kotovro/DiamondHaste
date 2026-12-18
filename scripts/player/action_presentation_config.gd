class_name ActionPresentationConfig
extends Resource
## Реестр презентации действий (DIA-98, T-60): как показывать действие.
##
## Единственный источник истины по презентации (H2 2026-12-10): клипы, тайминги и числа
## поз правятся в `data/action_presentation_config.tres`, без правок кода
## (ARCHITECTURE.md, «Данные»). Отдельной таблицы поз (`ActionPoseConfig`, DIA-83) больше
## нет: числа переехали в записи теми же значениями, двух параллельных источников не осталось.
##
## Поиск идёт по канону `ActionPresentationRules.normalize_id()` — тому же, что применяют
## отправка и приём канала: иначе `&"Put_Down"` из другой сборки не нашёл бы запись, а
## опечатка в данных тихо ломала бы позу. Отсутствие записи — штатное «нечего показывать»
## (мгновенное «взять», неизвестный id из другой версии, П4), а не ошибка.

## Секунды входа в позу по умолчанию; запись может переопределить их полем `enter_seconds`.
@export var default_enter_seconds: float = 0.12
## Секунды выхода из позы по умолчанию; запись может переопределить их полем `exit_seconds`.
@export var default_exit_seconds: float = 0.2
## Записи реестра: по одной на действие, id канонические и уникальные (сторожит контент-тест).
@export var records: Array[ActionPresentationRecord] = []


## Запись для действия или `null`, если её нет: неизвестный id проходит молча (П4).
func record(action_id: StringName) -> ActionPresentationRecord:
	var normalized := ActionPresentationRules.normalize_id(action_id)
	if normalized.is_empty():
		return null
	for entry: ActionPresentationRecord in records:
		if entry != null and ActionPresentationRules.normalize_id(entry.action_id) == normalized:
			return entry
	return null


## Есть ли запись для действия; тот же канон id, что и в `record()`.
func has(action_id: StringName) -> bool:
	return record(action_id) != null


## Идентификаторы записей для контент-теста и отладки; порядок — как в реестре.
func ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for entry: ActionPresentationRecord in records:
		result.append(ActionPresentationRules.normalize_id(entry.action_id) if entry != null else &"")
	return result
