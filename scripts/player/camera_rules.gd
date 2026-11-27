class_name CameraRules
extends RefCounted
## Правила вида от третьего лица (DIA-57): чувствительность мыши и пределы наклона.
##
## Чистая математика без узлов, Input и физики: узел PlayerCamera только применяет
## результат к своим узлам. Тряска, наклон и зум в будущем — здесь же, тестами.

var _sensitivity: float
var _pitch_min: float
var _pitch_max: float
var _start_pitch: float


static func from_config(config: CameraConfig) -> CameraRules:
	var source: CameraConfig = config if config != null else CameraConfig.new()
	return CameraRules.new(source.mouse_sensitivity, source.pitch_min_deg,
			source.pitch_max_deg, source.start_pitch_deg)


func _init(sensitivity: float, pitch_min_deg: float, pitch_max_deg: float,
		start_pitch_deg: float) -> void:
	_sensitivity = maxf(sensitivity, 0.0)
	# Порядок пределов не важен: берём нижний и верхний, даже если в конфиге наоборот.
	_pitch_min = deg_to_rad(minf(pitch_min_deg, pitch_max_deg))
	_pitch_max = deg_to_rad(maxf(pitch_min_deg, pitch_max_deg))
	_start_pitch = clampf(deg_to_rad(start_pitch_deg), _pitch_min, _pitch_max)


## Новые (yaw, pitch) по смещению мыши в пикселях.
## Yaw накапливается и держится в [-PI, PI], pitch ограничен пределами конфига.
func look(current: Vector2, relative: Vector2) -> Vector2:
	return Vector2(
			wrapf(current.x - relative.x * _sensitivity, -PI, PI),
			clampf(current.y - relative.y * _sensitivity, _pitch_min, _pitch_max))


func sensitivity() -> float:
	return _sensitivity


func pitch_min() -> float:
	return _pitch_min


func pitch_max() -> float:
	return _pitch_max


func start_pitch() -> float:
	return _start_pitch
