class_name JoinRules
extends RefCounted
## Правила допуска в сессию (T-27; game-flow.md §5). Чистая логика: без сети.
##
## Хост проверяет запрос на подключение и отвечает отказом до того, как пир станет
## подключённым, поэтому отклонённый не получает ни спавнов, ни полного состояния (К5).

## Отказ в подключении. NONE — можно входить.
enum Refusal {
	NONE,
	FULL,
	VERSION,
	FINISHED,
}


## Решение хоста: protocol — версия протокола клиента, peers — сколько игроков уже в сессии
## (без нового), session_open — сессия не закончена.
## Порядок проверок: версия → финал → мест нет: старую сборку не пускаем даже в полную игру.
static func check(protocol: int, peers: int, session_open: bool) -> Refusal:
	if protocol != Network.PROTOCOL_VERSION:
		return Refusal.VERSION
	if not session_open:
		return Refusal.FINISHED
	if peers >= Network.MAX_PLAYERS:
		return Refusal.FULL
	return Refusal.NONE


## Человекочитаемый ключ локализации для отказа (текст берёт UI через tr()).
static func refusal_key(refusal: Refusal) -> StringName:
	match refusal:
		Refusal.FULL:
			return &"ui.join.refused_full"
		Refusal.VERSION:
			return &"ui.join.refused_version"
		Refusal.FINISHED:
			return &"ui.join.refused_finished"
		_:
			return &""
