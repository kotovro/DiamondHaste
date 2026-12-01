class_name PlayerRagdoll
extends Node
## Компонент персонажа: регдолл-заглушка на Drop-In Ragdoll (DIA-64).
## «Пойман» (луч, позже западня) — персонаж обмякает (go_limp); сброс секции — встаёт
## (get_up). Заглушка: позже заменить на более «живую» реакцию (подсечка, падение на бок),
## не меняя точки подключения.

var _level: Node
var _ragdoll: DropInRagdoll
var _skeleton: Skeleton3D
var _shape: CollisionShape3D

@onready var player: Player = get_parent() as Player


func _ready() -> void:
	_skeleton = _find_skeleton(player)
	if _skeleton == null:
		return
	_ragdoll = DropInRagdoll.new()
	_ragdoll.name = "DropInRagdoll"
	_skeleton.add_child(_ragdoll)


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


func is_limp() -> bool:
	return _ragdoll != null and _ragdoll.is_limp()


func _on_alarm_started(cause: int, actor_id: int) -> void:
	if cause != SectionReset.Cause.PLAYER_CAUGHT or actor_id != player.get_multiplayer_authority():
		return
	if _ragdoll == null:
		return
	if _shape == null:
		_shape = player.get_node_or_null("CollisionShape3D") as CollisionShape3D
	# Без коллизии гравитация утащила бы корень под пол вместе с камерой (DIA-66).
	player.motion.set_body_enabled(false)
	if _shape != null:
		_shape.disabled = true
	_ragdoll.go_limp(player.velocity)


func _on_section_reset(_section_id: String) -> void:
	if _ragdoll != null and _ragdoll.is_limp():
		_ragdoll.get_up(0.3)
	if _shape != null:
		_shape.disabled = false
	player.motion.set_body_enabled(true)


func _find_skeleton(node: Node) -> Skeleton3D:
	for c in node.find_children("*", "Skeleton3D", true, false):
		return c as Skeleton3D
	return null
