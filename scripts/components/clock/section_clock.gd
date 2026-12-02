class_name SectionClock
extends RefCounted
## Общие часы секции (DIA-14, components.md §4). Время — параметр, а не кадр: логика
## детерминирована и тестируется без физики. Движут часы только события уровня:
## старт уровня, тревога (пауза), сброс секции (с нуля), полное состояние при подключении.

var _elapsed := 0.0
var _started_usec := 0
var _running := false


## Запустить с нуля (старт уровня или сброс секции).
func start(now_usec: int) -> void:
	_elapsed = 0.0
	_started_usec = now_usec
	_running = true


## Замереть на текущем времени (тревога).
func pause(now_usec: int) -> void:
	if not _running:
		return
	_elapsed = elapsed(now_usec)
	_running = false


## Продолжить с накопленного времени.
func resume(now_usec: int) -> void:
	if _running:
		return
	_started_usec = now_usec
	_running = true


## Время секции на момент now_usec, с.
func elapsed(now_usec: int) -> float:
	if not _running:
		return _elapsed
	return _elapsed + float(now_usec - _started_usec) / 1_000_000.0


## Текущее время по системным часам — обёртка для узлов.
func elapsed_now() -> float:
	return elapsed(Time.get_ticks_usec())


## Поставить время (догон подключившегося); дальше часы идут от него.
func set_elapsed(seconds: float, now_usec: int) -> void:
	_elapsed = maxf(seconds, 0.0)
	_started_usec = now_usec


func is_running() -> bool:
	return _running
