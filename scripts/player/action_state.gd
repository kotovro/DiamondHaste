class_name ActionState
extends RefCounted
## Машина действий персонажа (DIA-58, T-47): какое действие идёт, сколько ему осталось
## и почему оно сорвалось.
##
## Без узлов, сети и `Input`: класс не знает ни про алмаз, ни про ввод. Длительности и
## правила отмены приходят из `ActionConfig` таблицей `{ &"pick_up": секунды, &"put_down":
## секунды }`, собранной в `_init`. Ввод и мир переводит в вызовы этой машины компонент
## `PlayerActions`; наблюдатели получают типизированный снимок `ActionSnapshot` (T-31).
## Действие может кончаться не временем, а событием: удерживаемое (`&"throw"`, DIA-60)
## завершает `release()`, а таймер его не трогает.

## Действие стартовало (после проверки таблицы и блокировки).
signal started(action_id: StringName)
## Действие доиграло до конца; испускается ровно один раз на запуск.
signal finished(action_id: StringName)
## Действие сорвано; эффекта нет. `cancelled` не испускает `finished`.
signal cancelled(action_id: StringName, reason: int)

## Почему действие сорвано.
enum CancelReason { MOVE, JUMP, LOCKED, LOST_ITEM, RESET }

## Таблица длительностей действий: `StringName -> float`, секунды.
const DURATIONS_KEY_PICK_UP := &"pick_up"
const DURATIONS_KEY_PUT_DOWN := &"put_down"
## Прицел броска (DIA-60): кончается отпусканием, а не временем; длительность в таблице
## нулевая, но старт не завершает его в том же кадре.
const DURATIONS_KEY_THROW := &"throw"
## Действия, которые завершает событие, а не таймер.
const HELD_ACTIONS: Array[StringName] = [DURATIONS_KEY_THROW]

var _config: ActionConfig
var _durations: Dictionary = {}
var _current: StringName = &""
var _duration := 0.0
var _elapsed := 0.0
var _cancel_reason := -1


func _init(source: ActionConfig = null) -> void:
	_config = source if source != null else ActionConfig.new()
	_durations = {
		DURATIONS_KEY_PICK_UP: maxf(0.0, _config.pick_up_seconds),
		DURATIONS_KEY_PUT_DOWN: maxf(0.0, _config.put_down_seconds),
		DURATIONS_KEY_THROW: 0.0,
	}


## Начать действие. false — уже занято (К2) или идентификатор неизвестен.
func start(action_id: StringName) -> bool:
	if not _durations.has(action_id):
		return false
	if is_busy():
		if _config == null or _config.block_other_actions:
			return false
		cancel(CancelReason.RESET)
	_current = action_id
	_duration = float(_durations[action_id])
	_elapsed = 0.0
	_cancel_reason = -1
	started.emit(action_id)
	if _duration <= 0.0 and not is_held():
		_finish()
	return true


## Тик действия: копит время и по истечении длительности испускает `finished`.
## Удерживаемое действие время копит, но не завершается: его кончает `release()`.
func update(delta: float) -> void:
	if not is_busy():
		return
	_elapsed += maxf(delta, 0.0)
	if is_held():
		return
	if _elapsed >= _duration:
		_finish()


## Отпустить удерживаемое действие: оно доигрывает как `finished` (эффект — как у обычного
## завершения). false — текущее действие не удерживается (например «положить»).
func release() -> bool:
	if not is_busy() or not is_held():
		return false
	_finish()
	return true


## Идёт ли действие, которое кончается событием, а не таймером.
func is_held() -> bool:
	return HELD_ACTIONS.has(_current)


## Сорвать действие по причине отмены. false — отменять нечего.
func cancel(reason: int) -> bool:
	if not is_busy():
		return false
	var action_id := _current
	_cancel_reason = reason
	_clear()
	cancelled.emit(action_id, reason)
	return true


## Сбросить действие (смена состояния мира): то же, что `cancel` с причиной RESET.
func reset() -> bool:
	return cancel(CancelReason.RESET)


func is_busy() -> bool:
	return not _current.is_empty()


func current() -> StringName:
	return _current


## Прогресс текущего действия 0…1; в покое — 0.
func progress() -> float:
	if not is_busy() or _duration <= 0.0:
		return 0.0
	return clampf(_elapsed / _duration, 0.0, 1.0)


## Снимок для наблюдателей: действие, активность, прогресс и причина последней отмены.
func snapshot() -> ActionSnapshot:
	var snapshot := ActionSnapshot.of(_current, is_busy(), progress())
	snapshot.cancel_reason = _cancel_reason
	return snapshot


## Завершение: очистить до сигнала, чтобы подписчик мог сразу начать следующее действие.
func _finish() -> void:
	var action_id := _current
	_clear()
	finished.emit(action_id)


func _clear() -> void:
	_current = &""
	_duration = 0.0
	_elapsed = 0.0
