class_name PathRails
extends Node3D
## Видимые направляющие подвижного объекта (DIA-14, components.md §4): две тонкие
## светящиеся полосы вдоль `travel`. Только вид: на геймплей не влияет.
##
## Длину берёт у соседнего PathMover, чтобы не держать одно число в двух местах.

@export var travel := Vector3(2.0, 0.0, 0.0)
@export var color := Color(0.45, 0.95, 1.0, 0.35)
@export var thickness := 0.03
@export var gauge := 0.35


func _ready() -> void:
	var mover := get_parent().get_node_or_null("PathMover") as PathMover
	if mover != null:
		travel = mover.travel
	_build()


func _build() -> void:
	var length := travel.length()
	if length < 0.01:
		return
	var direction := travel.normalized()
	var right := direction.cross(Vector3.UP)
	if right.length() < 0.01:
		right = direction.cross(Vector3.RIGHT)
	right = right.normalized()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	var mesh := BoxMesh.new()
	mesh.size = Vector3(length, thickness, thickness)
	var rotation := Basis(Quaternion(Vector3.RIGHT, direction))
	for side: float in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		rail.name = "Rail"
		rail.mesh = mesh
		rail.material_override = material
		rail.transform = Transform3D(rotation, travel * 0.5 + right * gauge * side + Vector3.UP * 0.02)
		add_child(rail)
