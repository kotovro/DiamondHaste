class_name CheckpointConfig
extends Resource
## Настройки чекпоинта (T-24; game-flow.md §3). Правятся в data/checkpoint_config.tres.

## Радиус зоны чекпоинта, м: считается засчитанным, когда тело носильщика внутри.
@export var zone_radius := 1.5
## Допуск по расстоянию для отчёта носильщика, м (T-36): хост не верит слепо.
@export var report_tolerance := 2.0
## Сколько висит знак «чекпоинт достигнут», с.
@export var sign_seconds := 2.0
