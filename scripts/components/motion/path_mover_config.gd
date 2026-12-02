class_name PathMoverConfig
extends Resource
## Настройки движения по пути (DIA-14, components.md §4): скорость хода и пауза на концах.
## Длина и направление — `travel` у узла PathMover, их ставит левел-дизайнер.

## Скорость, м/с.
@export var speed: float = 1.0
## Пауза на концах пути, с.
@export var dwell: float = 0.5
