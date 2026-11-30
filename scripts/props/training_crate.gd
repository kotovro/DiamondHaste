class_name TrainingCrate
extends StaticBody3D
## Учебный ящик (DIA-13, T-32): разрушается ударами алмаза, стадии видны цветом (DurabilityLook).
## Разрушен — прячет меш и снимает коллизию (слой 0); возвращается целым пересозданием Content.

## Слой мира, на котором ящик стоит и об который бьётся алмаз.
const WORLD_LAYER := 1

@onready var durability: DurabilityComponent = $Durability
@onready var _look: DurabilityLook = $DurabilityLook
@onready var _mesh: MeshInstance3D = $Mesh


func _ready() -> void:
	durability.destroyed.connect(_on_destroyed)
	durability.restored.connect(_on_restored)


func _on_destroyed() -> void:
	_mesh.visible = false
	collision_layer = 0


func _on_restored() -> void:
	_mesh.visible = true
	collision_layer = WORLD_LAYER
