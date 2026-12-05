class_name ActionConfig
extends Resource
## Настройки действий персонажа (DIA-58, T-49): длительности, правила отмены и блокировки.
##
## Числа правятся в `data/action_config.tres`, без правок кода (T-37). «Взять» — 0 с
## (решение 01 = C), «положить» — 0,45 с (карточка, Д1); движение, прыжок, тревога секции
## и потеря алмаза срывают действие (решение 02 = B, T-20).

@export_group("Длительности")
## Сколько секунд идёт «взять», с. Ноль — действие завершается в том же кадре.
@export var pick_up_seconds: float = 0.0
## Сколько секунд идёт «положить», с.
@export var put_down_seconds: float = 0.45

@export_group("Отмена")
## Движение срывает действие.
@export var cancel_on_move: bool = true
## Прыжок срывает действие.
@export var cancel_on_jump: bool = true
## Блок управления на время тревоги секции срывает действие (T-20).
@export var cancel_on_controls_locked: bool = true
## Потеря алмаза срывает действие.
@export var cancel_on_lost_item: bool = true

@export_group("Отмена прицела")
## Движение срывает прицел броска (DIA-60, решение 02 = A: не срывает — false).
@export var aim_cancel_on_move: bool = false
## Прыжок срывает прицел броска (прыжок с алмазом и так запрещён; флаг страхует).
@export var aim_cancel_on_jump: bool = false

@export_group("Правила")
## Пока действие идёт, другие не стартуют (К2).
@export var block_other_actions: bool = true
## Множитель скорости во время действия; 1,0 — движение не замедляем (H2).
@export var move_speed_multiplier: float = 1.0
