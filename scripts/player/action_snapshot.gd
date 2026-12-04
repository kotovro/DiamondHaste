class_name ActionSnapshot
extends RefCounted
## Снимок состояния действий персонажа (DIA-58, T-47, контракт T-31).
##
## Готовый payload для наблюдателей (HUD, поза, позже звук): источник (сейчас
## `PlayerActions`) испускает снимок сигналом `action_changed`, а подписчики берут данные
## отсюда и не читают внутренности машины `ActionState`.

## Идентификатор действия (`&"pick_up"`, `&"put_down"`); пустой — действия нет.
var action_id: StringName = &""
## Идёт ли действие сейчас.
var active := false
## Прогресс действия, 0…1.
var progress := 0.0
## Причина последней отмены (`ActionState.CancelReason`) или -1, если отмены не было.
var cancel_reason := -1


static func of(snapshot_action_id: StringName, snapshot_active: bool,
		snapshot_progress: float) -> ActionSnapshot:
	var snapshot := ActionSnapshot.new()
	snapshot.action_id = snapshot_action_id
	snapshot.active = snapshot_active
	snapshot.progress = clampf(snapshot_progress, 0.0, 1.0)
	return snapshot
