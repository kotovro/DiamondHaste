class_name PlayerCamera
extends Node3D
## Компонент персонажа: вид от третьего лица (DIA-57).
##
## Владеет поддеревом Pivot -> SpringArm3D -> Camera3D и мышью: читает движение мыши,
## применяет CameraRules и держит захват курсора. Появление и чужие персонажи — забота
## Player: компонент включается сам, если родитель — владелец персонажа (T-04).
## Новые эффекты вида (тряска, наклон, зум) — методы этого компонента, а не код в Player.

@export var config: CameraConfig

var rules: CameraRules

var _active := false

@onready var pivot: Node3D = $Pivot
@onready var spring_arm: SpringArm3D = $Pivot/SpringArm3D
@onready var camera: Camera3D = $Pivot/SpringArm3D/Camera3D
@onready var player: Player = get_parent() as Player


func _ready() -> void:
	if config == null:
		config = CameraConfig.new()
	rules = CameraRules.from_config(config)
	pivot.rotation.y = 0.0
	spring_arm.rotation.x = rules.start_pitch()
	set_active(player != null and player.is_multiplayer_authority())


## Включить вид: у владельца персонажа камера становится текущей, курсор захватывается.
## У чужого персонажа вид выключен: камера не текущая, ввод мыши не обрабатывается.
func set_active(active: bool) -> void:
	_active = active
	set_process_unhandled_input(active)
	camera.current = active
	if active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func is_active() -> bool:
	return _active


## Повернуть вид по смещению мыши в пикселях. Вызывает обработчик ввода; тесты зовут напрямую.
func look(relative: Vector2) -> void:
	var rotated := rules.look(Vector2(pivot.rotation.y, spring_arm.rotation.x), relative)
	pivot.rotation.y = rotated.x
	spring_arm.rotation.x = rotated.y


## Базис вида: движение персонажа считается относительно него (в нём есть только yaw).
func view_basis() -> Basis:
	return pivot.global_basis


func yaw() -> float:
	return pivot.rotation.y


func pitch() -> float:
	return spring_arm.rotation.x


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look((event as InputEventMouseMotion).relative)
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
