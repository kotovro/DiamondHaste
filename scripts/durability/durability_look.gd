class_name DurabilityLook
extends Node
## Вид стадий прочности (DIA-13, T-32): красит меш объекта по стадии (Compatibility, без
## декалей). Рядом с DurabilityComponent; слушает stage_changed и full_state_applied.

@export var config: DurabilityLookConfig
## Путь к мешу от владельца; пусто — первый MeshInstance3D среди детей владельца.
@export_node_path("MeshInstance3D") var mesh_path: NodePath

var _component: DurabilityComponent
var _mesh: MeshInstance3D

@onready var _owner: Node = get_parent()


func _ready() -> void:
	if config == null:
		config = DurabilityLookConfig.new()
	_component = DurabilityComponent.of(_owner)
	_mesh = _resolve_mesh()
	if _component != null:
		_component.stage_changed.connect(_on_stage_changed)
		_component.full_state_applied.connect(_apply_current)
	_apply_current()


func _resolve_mesh() -> MeshInstance3D:
	if not mesh_path.is_empty():
		return _owner.get_node_or_null(mesh_path) as MeshInstance3D
	for child in _owner.get_children():
		if child is MeshInstance3D:
			return child
	return null


func _on_stage_changed(stage: int, _previous: int) -> void:
	_apply_stage(stage)


func _apply_current() -> void:
	if _component != null:
		_apply_stage(_component.stage())


func _apply_stage(stage: int) -> void:
	if _mesh == null:
		return
	var material := _mesh.material_override as StandardMaterial3D
	if material == null:
		material = StandardMaterial3D.new()
		_mesh.material_override = material
	material.albedo_color = config.color_for(stage)
