class_name PathMotion
extends RefCounted
## Движение по прямой туда-обратно (DIA-14, components.md §4). Чистая функция времени:
## без узлов, физики и `Time`. Положение — смещение от начала пути.

var travel: Vector3
var speed: float
var dwell: float

var _direction: Vector3
var _length: float


func _init(p_travel: Vector3 = Vector3.ZERO, p_speed: float = 1.0,
		p_dwell: float = 0.5) -> void:
	travel = p_travel
	speed = maxf(p_speed, 0.001)
	dwell = maxf(p_dwell, 0.0)
	_length = travel.length()
	_direction = travel / _length if _length > 0.0001 else Vector3.ZERO


static func from_config(config: PathMoverConfig, p_travel: Vector3) -> PathMotion:
	if config == null:
		return PathMotion.new(p_travel)
	return PathMotion.new(p_travel, config.speed, config.dwell)


## Период полного цикла: туда, пауза, обратно, пауза.
func period() -> float:
	return 2.0 * (_length / speed + dwell)


## Смещение от начала пути в момент t. t < 0 — начало; время циклично.
func offset_at(t: float) -> Vector3:
	if _length <= 0.0001:
		return Vector3.ZERO
	var period := period()
	var phase := fposmod(maxf(t, 0.0), period) if period > 0.0 else 0.0
	var one_way := _length / speed
	var distance := 0.0
	if phase < one_way:
		distance = phase * speed
	elif phase < one_way + dwell:
		distance = _length
	elif phase < 2.0 * one_way + dwell:
		distance = _length - (phase - one_way - dwell) * speed
	else:
		distance = 0.0
	return _direction * distance
