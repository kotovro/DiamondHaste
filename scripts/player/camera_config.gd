class_name CameraConfig
extends Resource
## Настройки вида от третьего лица (компонент PlayerCamera, DIA-57).
## Правятся в data/camera_config.tres, без правок кода.

## Поворот на единицу смещения мыши, радиан на пиксель.
@export var mouse_sensitivity := 0.003
## Нижний предел наклона (взгляд вверх), градусы.
@export var pitch_min_deg := -70.0
## Верхний предел наклона (взгляд вниз), градусы.
@export var pitch_max_deg := 25.0
## Наклон при появлении персонажа, градусы.
@export var start_pitch_deg := -15.0
