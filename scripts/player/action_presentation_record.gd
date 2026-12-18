class_name ActionPresentationRecord
extends Resource
## Одна запись реестра презентации действий (DIA-98, T-60): как показывать действие.
##
## Если `clip` непустой, `PlayerAnimator` играет клип из собранной библиотеки; если пуст —
## накладывает позу-заглушку из `pose` и `crouch_depth`/`lean_degrees`. Поэтому новая
## анимация действия — запись в `.tres` плюс клип, код не меняется (П3).
##
## Поля приоритета нет: канал однозначный — `ActionState` держит одно действие, а другой id
## при `active = true` заменяет текущий. Приоритет решается самим фактом «что сейчас активно»,
## и мёртвое поле не заводится (урок DIA-83).

## Чем кончается показ: у `ONE_SHOT` — действием (машина завершит его сама),
## у `HOLD` — только событием `active = false` (прицел живёт, пока держат).
enum Kind { ONE_SHOT, HOLD }

## Идентификатор действия в каноне `ActionPresentationRules.normalize_id()`.
@export var action_id: StringName = &""
## Имя клипа в библиотеке AnimationPlayer. Пусто — показываем позой из pose (заглушка).
@export var clip: String = ""
## Вид действия: `ONE_SHOT` или `HOLD`.
@export var kind: int = Kind.ONE_SHOT
## Секунды входа в позу; < 0 — взять `default_enter_seconds` из конфига.
@export var enter_seconds: float = -1.0
## Секунды выхода из позы; < 0 — взять `default_exit_seconds` из конфига.
@export var exit_seconds: float = -1.0
## Присед всей модели, м (позиция Body/Pose по Y).
@export var crouch_depth: float = 0.0
## Наклон всей модели вперёд, градусы (поворот Body/Pose по X).
@export var lean_degrees: float = 0.0
## Добавки поворота костей (поза-заглушка); при непустом `clip` игнорируются.
@export var pose: Array[ActionPoseOffset] = []
