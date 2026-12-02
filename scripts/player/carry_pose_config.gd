class_name CarryPoseConfig
extends Resource
## Поза несения (DIA-65): углы в градусах и тайминги переходов. Правится в
## data/carry_pose_config.tres, без правок кода.

@export_group("Переходы")
## Сколько секунд входить в позу (взял алмаз / взялись вдвоём).
@export var enter_seconds: float = 0.2
## Сколько секунд выходить из позы (положил / отпустил).
@export var exit_seconds: float = 0.2

@export_group("Одиночное несение")
## Подъём плеч вперёд, градусы (0 — руки вниз, 90 — вперёд).
@export var solo_arm_lift: float = 55.0
## Сведение рук к центру, градусы.
@export var solo_arm_inward: float = -40.0
## Сгиб локтя, градусы.
@export var solo_elbow_bend: float = 90.0
## Наклон корпуса назад (противовес грузу), градусы.
@export var solo_spine_lean_back: float = 4.0

@export_group("Парное несение (симметрично)")
## Подъём плеч вперёд, градусы.
@export var pair_arm_lift: float = 45.0
## Сведение рук к центру, градусы.
@export var pair_arm_inward: float = -40.0
## Сгиб локтя, градусы.
@export var pair_elbow_bend: float = 50.0
## Наклон корпуса вперёд к грузу, градусы.
@export var pair_spine_lean_forward: float = 4.0
## Множитель крена корпуса от равновесия (balance.x).
@export var pair_lean_gain: float = 0.6
## Предел крена корпуса, градусы.
@export var pair_lean_max: float = 12.0
