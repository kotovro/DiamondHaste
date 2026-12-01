class_name MovementConfig
extends Resource
## Настройки движения персонажа. Правятся в data/movement_config.tres.
## Чувствительность мыши и наклон вида — в CameraConfig (components.md §6, §8).

@export var walk_speed := 5.0
@export var acceleration := 30.0
@export var jump_velocity := 4.8
## Скорость поворота модели к направлению движения.
@export var turn_speed := 12.0
