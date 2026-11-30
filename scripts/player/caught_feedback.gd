class_name CaughtFeedback
extends Node
## Компонент персонажа: «поимка» — задевший луч персонаж замирает в нелепой позе и мигает,
## чтобы оба игрока видели, кто виноват (К9). Работает на каждом пире по сигналам уровня.
## Уровень подключает точка сборки (Main) через bind_level().
##
## Числа — заглушки-константы: визуальный стиль не выбран (DESIGN.md, вопрос 7).

## Наклон модели в позе поимки, рад. Наклоняется player.pose — нереплицируемый узел
## (Body:rotation реплицирует синхронизатор), поэтому поза задаётся только событием.
const TILT := deg_to_rad(28.0)
## Цвет мигания задевшего персонажа.
const BLINK_COLOR := Color(1.0, 0.9, 0.2)
## Второй оттенок мигания (тусклее), чтобы видно было мерцание.
const BLINK_LOW := Color(1.0, 0.6, 0.2)
## Частота мигания, Гц.
const BLINK_HZ := 5.0

var _level: Node
var _showing := false
var _blink: Tween
var _pose_rotation_z := 0.0
var _blink_material: StandardMaterial3D

@onready var player: Player = get_parent() as Player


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
	player.pose.rotation.z = _pose_rotation_z + TILT
	# Мигание: весь персонаж (все его меши) перекрывается общим мигающим материалом.
	_blink_material = StandardMaterial3D.new()
	_blink_material.albedo_color = BLINK_COLOR
	for mesh: MeshInstance3D in _meshes():
		mesh.material_override = _blink_material
	var half_period := 0.5 / BLINK_HZ
	_blink = create_tween().set_loops()
	_blink.tween_property(_blink_material, "albedo_color", BLINK_LOW, half_period)
	_blink.tween_property(_blink_material, "albedo_color", BLINK_COLOR, half_period)


func _on_section_reset(_section_id: String) -> void:
	if not _showing:
		return
	_showing = false
	if _blink:
		_blink.kill()
		_blink = null
	player.pose.rotation.z = _pose_rotation_z
	for mesh: MeshInstance3D in _meshes():
		if mesh.material_override == _blink_material:
			mesh.material_override = null


func _meshes() -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	for c in player.pose.find_children("*", "MeshInstance3D", true, false):
		result.append(c as MeshInstance3D)
	return result
