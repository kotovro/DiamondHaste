class_name DurabilityConfig
extends Resource
## Настройки прочности объекта (T-32; docs/tech/components.md §3).
## Одна и та же логика для алмаза и учебного ящика, числа — в своих .tres.

## Максимальный запас прочности, единицы шкалы.
@export var max_durability := 100.0
## Удар со сменой скорости не больше порога не повреждает, м/с.
@export var min_impact_speed := 3.5
## Урон за каждый м/с сверх порога.
@export var damage_per_speed := 8.0
## Пороги стадий по доле остатка: [0] — ниже него DAMAGED, [1] — ниже него CRITICAL.
## Стадии считаются из прочности на каждой машине одинаково, событием не передаются.
@export var stage_thresholds := PackedFloat32Array([0.667, 0.333])
