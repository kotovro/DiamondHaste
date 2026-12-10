class_name ActionPoseOffset
extends Resource
## Добавка поворота одной кости — единица позы-заглушки в данных (DIA-98, T-60).
##
## Заменяет константы `PlayerAnimator` из DIA-83: числа позы живут в реестре
## `data/action_presentation_config.tres`, а не в коде (ARCHITECTURE.md, «Данные»).
## Ось мировая, как `Vector3.RIGHT`/`LEFT` в прежнем коде: аниматор сам переводит её в
## систему кости. Других полей нет намеренно — реестр умеет задавать только те оси, которые
## аниматор вправе писать (DIA-80), иначе данные могли бы занять чужую ось.

## Имя кости скелета с префиксом рига, например `DEF-spine.002`.
@export var bone: StringName = &""
## Мировая ось поворота: `RIGHT` — сгиб вперёд, `LEFT` — подъём руки (как в DIA-83).
@export var axis: Vector3 = Vector3.RIGHT
## Угол добавки в градусах; знак задаёт направление вокруг axis.
@export var degrees: float = 0.0
