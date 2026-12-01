class_name SessionConfig
extends Resource
## Настройки сессии. Правятся в data/session_config.tres (game-flow.md §5).

## Сколько ждать ответа хоста при подключении, с (К4).
@export var connect_timeout := 10.0
## Сколько висит уведомление о напарнике, с.
@export var notice_seconds := 3.0
## Спрашивать ли подтверждение выхода у хоста, когда напарник в игре (Д3).
@export var quit_confirm_for_host := true
