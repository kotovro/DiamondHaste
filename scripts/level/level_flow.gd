class_name LevelFlow
extends RefCounted
## Состояние уровня: IDLE → ACTIVE ⇄ ALARM → FINISHED (T-23; docs/tech/game-flow.md §3).
##
## Чистая логика без узлов, сети и физики: уровень — линейная цепочка чекпоинтов, засчитывается
## только следующий; в тревоге чекпоинт не принимается, новые причины отбрасываются (T-17).
## Причины тревоги и её виновник — те же, что у сброса секции: внутрь кладётся SectionReset,
## чтобы правило «одно срабатывание — один сброс» осталось ровно в одном месте.

enum State { IDLE, ACTIVE, ALARM, FINISHED }

var state: State = State.IDLE
## Индекс текущего (последнего засчитанного) чекпоинта.
var current: int = 0
## Индекс финального чекпоинта: достижение переводит уровень в FINISHED.
var finale_index: int = 0

var reset: SectionReset


func _init(p_finale_index: int = 0) -> void:
	finale_index = maxi(p_finale_index, 0)
	reset = SectionReset.new()


## Начать уровень с чекпоинта index: из любого состояния, кроме FINISHED; тревога снимается.
func start(index: int) -> bool:
	if state == State.FINISHED or index < 0:
		return false
	current = index
	reset = SectionReset.new()
	state = State.ACTIVE
	return true


func is_active() -> bool:
	return state == State.ACTIVE


func is_alarm() -> bool:
	return state == State.ALARM


func is_finished() -> bool:
	return state == State.FINISHED


## Тревога начинается только из ACTIVE; в ALARM новая причина отбрасывается (T-17).
func begin_alarm(cause: SectionReset.Cause, actor_id: int) -> bool:
	if state != State.ACTIVE:
		return false
	if not reset.begin(cause, actor_id):
		return false
	state = State.ALARM
	return true


## Сброс выполнен: возвращаемся в ACTIVE на том же чекпоинте.
func finish_alarm() -> bool:
	if state != State.ALARM:
		return false
	reset.finish()
	state = State.ACTIVE
	return true


## Засчитать можно только следующий по порядку чекпоинт и только в ACTIVE (A4, К15).
func can_reach(index: int) -> bool:
	return state == State.ACTIVE and index == current + 1


## Дойти до чекпоинта index. Финальный переводит уровень в FINISHED.
func reach(index: int) -> bool:
	if not can_reach(index):
		return false
	current = index
	if current >= finale_index:
		state = State.FINISHED
	return true


## Текущий чекпоинт финальный: следующего нет.
func is_last() -> bool:
	return current >= finale_index


func cause() -> SectionReset.Cause:
	return reset.cause


func actor_id() -> int:
	return reset.actor_id
