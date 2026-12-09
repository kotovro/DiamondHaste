class_name ActionPoseConfig
extends Resource
## Поза-заглушка действий (DIA-58) и прицела (DIA-60): тайминги переходов, глубина приседа
## и углы наклона в градусах. Правится в data/action_pose_config.tres, без правок кода.
## Заменяется настоящей анимацией подписчиком снимка, логика действий не меняется.

@export_group("Переходы действия")
## Сколько секунд входить в позу действия («положить»), с.
@export var action_enter_seconds: float = 0.12
## Сколько секунд выходить из позы действия, с.
@export var action_exit_seconds: float = 0.2

@export_group("Переходы прицела")
## Сколько секунд входить в позу прицела броска, с.
@export var aim_enter_seconds: float = 0.12
## Сколько секунд выходить из позы прицела, с.
@export var aim_exit_seconds: float = 0.2

@export_group("Поза действия")
## Глубина приседа, м (позиция Body/Pose по Y).
@export var crouch_depth: float = 0.14
## Наклон всей модели вперёд, градусы (поворот Body/Pose по X).
@export var lean_degrees: float = 6.0
## Сгиб корпуса вперёд, градусы: делится между двумя костями спины.
@export var spine_bend_degrees: float = 14.0

@export_group("Поза прицела")
## Сгиб корпуса вперёд, градусы: делится между двумя костями спины.
@export var aim_spine_bend_degrees: float = 10.0
## Подъём рук вперёд поверх позы несения, градусы.
@export var aim_arm_lift_degrees: float = 15.0
