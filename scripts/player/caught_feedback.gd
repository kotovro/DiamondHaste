class_name CaughtFeedback
extends Node
## Компонент персонажа: «поимка» — задевший луч персонаж замирает в нелепой позе и мигает,
## чтобы оба игрока видели, кто виноват (К9). Работает на каждом пире по сигналам уровня.
## Уровень подключает точка сборки (Main) через bind_level().
##
## Наклон, цвета и частота — в CaughtFeedbackConfig (.tres): подбираются на плейтесте (H3, К9).

@export var config: CaughtFeedbackConfig

var _level: Node
var _showing := false
var _blink: Tween
var _pose_rotation_z := 0.0

## Пик свечения «поимки»: скин под ним остаётся виден (это пульс, не перекраска).
const BLINK_GLOW_ENERGY := 0.25

@onready var player: Player = get_parent() as Player


func _ready() -> void:
	if config == null:
		config = CaughtFeedbackConfig.new()


func bind_level(level: Node) -> void:
	if _level == level:
		return
	if is_instance_valid(_level):
		if _level.is_connected(&"alarm_started", _on_alarm_started):
			_level.disconnect(&"alarm_started", _on_alarm_started)
		if _level.is_connected(&"section_reset", _on_section_reset):
			_level.disconnect(&"section_reset", _on_section_reset)
	_level = level
	if _level:
		_level.connect(&"alarm_started", _on_alarm_started)
		_level.connect(&"section_reset", _on_section_reset)


func is_showing() -> bool:
	return _showing


func _on_alarm_started(cause: int, actor_id: int) -> void:
	if cause != SectionReset.Cause.PLAYER_CAUGHT or actor_id != player.get_multiplayer_authority():
		return
	if _showing:
		return
	_showing = true
	_pose_rotation_z = player.pose.rotation.z
	player.pose.rotation.z = _pose_rotation_z + deg_to_rad(config.tilt_degrees)
	# Мигание — свечением поверх скина: скин остаётся узнаваемым (маска, полосы, перчатки),
	# а не закрашивается одним материалом.
	var half_period := 0.5 / maxf(config.blink_hz, 0.01)
	_apply_blink(0.0)
	# Пульс: от обычного вида к свечению и обратно, чтобы скин половину времени был чистым.
	_blink = create_tween().set_loops()
	_blink.tween_method(_apply_blink, 0.0, BLINK_GLOW_ENERGY, half_period)
	_blink.tween_method(_apply_blink, BLINK_GLOW_ENERGY, 0.0, half_period)


func _on_section_reset(_section_id: String) -> void:
	if not _showing:
		return
	_showing = false
	if _blink:
		_blink.kill()
		_blink = null
	player.pose.rotation.z = _pose_rotation_z
	if player.skin_applier != null:
		player.skin_applier.clear_flash()


## Вспышка «пойман»: свечение поверх скина, цвета модели не меняются.
func _apply_blink(energy: float) -> void:
	if player.skin_applier != null:
		player.skin_applier.set_flash(config.blink_color, energy)


func _meshes() -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	for c in player.pose.find_children("*", "MeshInstance3D", true, false):
		result.append(c as MeshInstance3D)
	return result
