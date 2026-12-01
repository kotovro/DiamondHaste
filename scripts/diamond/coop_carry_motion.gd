class_name CoopCarryMotion
extends RefCounted
## Вход модели крена за кадр: что делают носильщики. Чистые данные, без узлов и сети:
## модель не знает, откуда взялись скорости.
##
## Скорости — горизонтальные, в мировых осях, м/с.

var velocity_a := Vector3.ZERO
var velocity_b := Vector3.ZERO


static func of(velocity_a_: Vector3, velocity_b_: Vector3) -> CoopCarryMotion:
	var motion := CoopCarryMotion.new()
	motion.velocity_a = Vector3(velocity_a_.x, 0.0, velocity_a_.z)
	motion.velocity_b = Vector3(velocity_b_.x, 0.0, velocity_b_.z)
	return motion
