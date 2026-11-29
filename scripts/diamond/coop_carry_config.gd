class_name CoopCarryConfig
extends Resource
## Числа совместного несения с равновесием (DIA-50, T-42…T-45). Заглушки: подбирает владелец.

## Насколько крен набирается от разницы скоростей носильщиков, 1/с.
@export var lean_gain := 1.0
## Самовыравнивание крена, 1/с.
@export var lean_decay := 0.6
## Порог падения: дальше алмаз выскальзывает.
@export var fall_threshold := 1.0
## Порог стадии «вот-вот» (CRITICAL) — доля от fall_threshold.
@export var critical_ratio := 0.6
## Импульс выравнивания к нулю, единицы крена.
@export var level_impulse := 0.45
## Кулдаун выравнивания на игрока, с.
@export var level_cooldown := 0.8
## Горизонтальная скорость вылета при падении, м/с.
@export var fall_speed := 2.5
## Сглаживание реплики крена на клиенте, 1/с (часть 5).
@export var balance_smoothing := 12.0
## Наклон модели алмаза на пороге падения, градусы (часть 5).
@export var max_tilt_degrees := 25.0
