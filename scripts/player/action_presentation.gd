class_name ActionPresentation
extends RefCounted
## Что сейчас показывается у персонажа — payload общего канала презентации действий
## (DIA-98, T-59; контракт T-31, как `CarryStatus` и `ActionSnapshot`).
##
## Только для чтения: снимок создаёт `Player`, подписчики его не меняют. По сети идёт ровно
## эта пара — «какое действие показывать» и «активно ли оно»: прогресс, причина отмены,
## направление и линия прицела репликации не требуют (plan.md, «Канал: что именно
## реплицируется»).
##
## Канал не знает реестра `ActionPresentationConfig`: «есть запись / нет записи» решает
## наблюдатель, поэтому неизвестный id из другой сборки проходит молча (П4), а сборки
## разных версий не расходятся в трактовке состояния.

## Канонический идентификатор действия (`&"put_down"`); пустой — показывать нечего.
var action_id: StringName = &""
## Активно ли действие: true — показ включается, false — гаснет по `exit_seconds`.
var active := false


## Снимок пары «id + активность»; id канонизирует канал до вызова (plan.md, «Правила канала»).
static func of(presentation_action_id: StringName, presentation_active: bool) -> ActionPresentation:
	var presentation := ActionPresentation.new()
	presentation.action_id = presentation_action_id
	presentation.active = presentation_active
	return presentation


## Пустой снимок «ничего не показываем» — начальное состояние подписчика: канал сообщает
## только о смене, задним числом презентация не играет.
static func idle() -> ActionPresentation:
	return ActionPresentation.new()


## Та же ли это пара. По нему `ActionPresentationRules.next()` ловит повтор события, чтобы
## задвоенный пакет не перезапускал клип.
func is_same(presentation_action_id: StringName, presentation_active: bool) -> bool:
	return action_id == presentation_action_id and active == presentation_active
