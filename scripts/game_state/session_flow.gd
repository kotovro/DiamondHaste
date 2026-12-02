class_name SessionFlow
extends RefCounted
## Машина состояний сессии (T-22, T-26; docs/tech/game-flow.md §2).
##
## Чистая логика: без узлов, сети, Input и сцен. Узел Session переводит сигналы экранов
## и Network в события этого класса и рассылает наружу state_changed.
## Экран выбора чекпоинта у хоста — не состояние сессии, а оверлей (game-flow.md §2).

enum State {
	MAIN_MENU,
	HELP,
	SLOT_SELECT,
	STARTING,
	CONNECTING,
	START_WAIT,
	IN_GAME,
	RESULT,
}

enum Event {
	HOST_PRESSED,
	JOIN_PRESSED,
	HELP_PRESSED,
	BACK,
	SLOT_CHOSEN,
	HOSTED,
	HOST_FAILED,
	JOINED,
	SESSION_STARTED,
	CONNECT_FAILED,
	QUIT_TO_MENU,
	HOST_ENDED,
	CONNECTION_LOST,
	FINALE,
	MENU_PRESSED,
	QUIT_GAME,
}

var state: State = State.MAIN_MENU

## Состояние, из которого пришли: для state_changed(state, previous).
var previous_state: State = State.MAIN_MENU

## Данные последнего принятого события: start_id для SLOT_CHOSEN/SESSION_STARTED,
## текст отказа для HOST_FAILED/CONNECT_FAILED. Пусто, если событие без данных.
var payload: String = ""


## Применить событие. false — событие в этом состоянии недопустимо, состояние не менялось.
func handle(event: Event, data: String = "") -> bool:
	match event:
		Event.HOST_PRESSED:
			if not _is(State.MAIN_MENU):
				return false
			_move(State.SLOT_SELECT)
		Event.JOIN_PRESSED:
			if not _is(State.MAIN_MENU):
				return false
			_move(State.CONNECTING)
		Event.HELP_PRESSED:
			if not _is(State.MAIN_MENU):
				return false
			_move(State.HELP)
		Event.BACK:
			if not _is(State.HELP) and not _is(State.SLOT_SELECT) and not _is(State.CONNECTING):
				return false
			_move(State.MAIN_MENU)
		Event.SLOT_CHOSEN:
			if not _is(State.SLOT_SELECT):
				return false
			payload = data
			_move(State.STARTING)
		Event.HOSTED:
			if not _is(State.STARTING):
				return false
			_move(State.IN_GAME)
		Event.HOST_FAILED:
			if not _is(State.STARTING):
				return false
			payload = data
			_move(State.SLOT_SELECT)
		Event.JOINED:
			if not _is(State.CONNECTING):
				return false
			_move(State.START_WAIT)
		Event.SESSION_STARTED:
			if not _is(State.START_WAIT):
				return false
			payload = data
			_move(State.IN_GAME)
		Event.CONNECT_FAILED:
			# Возвращаемся в меню: там видно сообщение и можно попробовать снова (DIA-68).
			if not _is(State.CONNECTING):
				return false
			payload = data
			_move(State.MAIN_MENU)
		Event.QUIT_TO_MENU:
			if not can_quit_to_menu():
				return false
			_move(State.MAIN_MENU)
		Event.HOST_ENDED, Event.CONNECTION_LOST:
			# RESULT не меняется: экран итога переживает потерю связи (карточка, К62).
			if _is(State.MAIN_MENU) or _is(State.RESULT):
				return false
			_move(State.MAIN_MENU)
		Event.FINALE:
			if not _is(State.IN_GAME):
				return false
			_move(State.RESULT)
		Event.MENU_PRESSED:
			if not _is(State.RESULT):
				return false
			_move(State.MAIN_MENU)
		Event.QUIT_GAME:
			if not _is(State.MAIN_MENU):
				return false
		_:
			return false
	return true


## Выход в меню доступен из любого состояния, кроме самого меню (К1).
func can_quit_to_menu() -> bool:
	return state != State.MAIN_MENU


## Подтверждение выхода нужно только хосту в игре или на экране выбора с напарником (Д3).
func needs_quit_confirm(is_host: bool, partner_present: bool) -> bool:
	return is_host and partner_present \
		and (state == State.IN_GAME or state == State.START_WAIT)


## Состояния, в которых уровень включён и мир идёт (game-flow.md §1).
## На экране итога мир тоже жив: камера свободна, управление персонажем заблокировано (DIA-68).
func is_level_enabled() -> bool:
	return state == State.IN_GAME or state == State.START_WAIT or state == State.RESULT


func _is(expected: State) -> bool:
	return state == expected


func _move(next: State) -> void:
	previous_state = state
	state = next
