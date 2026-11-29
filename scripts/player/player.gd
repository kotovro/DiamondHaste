class_name Player
extends CharacterBody3D
## Персонаж игрока — точка сборки своих компонентов, без собственной логики.
##
## Имя узла = peer id владельца. Владелец управляет персонажем локально,
## MultiplayerSynchronizer рассылает позицию и поворот модели остальным.
## Компоненты: Movement (PlayerMovement) — движение и блокировка управления,
## Carry (PlayerCarry) — перенос алмаза, CaughtFeedback — поза поимки,
## Camera (PlayerCamera) — вид от третьего лица и мышь (DIA-57). Player только
## связывает их и отвечает на вопросы о себе: где точка хвата, куда класть алмаз,
## куда смотрит персонаж. Новое поведение — новый компонент, а не ветка здесь.

## Высота центра положенного алмаза над ступнями, м.
const DROP_HEIGHT := 0.25

const HOST_COLOR := Color(0.95, 0.55, 0.2)
const CLIENT_COLOR := Color(0.25, 0.55, 0.95)

@export var movement: MovementConfig

@onready var body: Node3D = $Body
## Визуальная поза модели: локальна на каждом пире, синхронизатор её не трогает.
@onready var pose: Node3D = $Body/Pose
@onready var body_mesh: MeshInstance3D = $Body/Pose/Mesh
@onready var hold_point: Marker3D = $Body/HoldPoint
@onready var name_label: Label3D = $NameLabel
@onready var carry: PlayerCarry = $Carry
@onready var caught_feedback: CaughtFeedback = $CaughtFeedback
@onready var motion: PlayerMovement = $Movement
@onready var view: PlayerCamera = $Camera


func _enter_tree() -> void:
	# Делается до _ready, чтобы MultiplayerSynchronizer и компоненты сразу получили владельца.
	set_multiplayer_authority(str(name).to_int())


func _ready() -> void:
	add_to_group("players")
	if movement == null:
		movement = MovementConfig.new()

	var owner_id := get_multiplayer_authority()
	var is_host_player := owner_id == 1
	name_label.text = tr("ui.role.host") if is_host_player else tr("ui.role.player_2")

	var mat := StandardMaterial3D.new()
	mat.albedo_color = HOST_COLOR if is_host_player else CLIENT_COLOR
	body_mesh.material_override = mat

	if is_multiplayer_authority():
		name_label.hide()
		_move_to_spawn()

	print("[Player] %s готов: владелец=%d, локальный id=%d" % [name, owner_id, multiplayer.get_unique_id()])


## Где держится алмаз.
func get_hold_transform() -> Transform3D:
	return hold_point.global_transform


## Куда кладётся алмаз: под точкой хвата, у ног.
func get_drop_position() -> Vector3:
	var drop := hold_point.global_position
	drop.y = global_position.y + DROP_HEIGHT
	return drop


func facing_yaw() -> float:
	return body.global_rotation.y


## Куда повёрнут персонаж (горизонтально).
func facing_direction() -> Vector3:
	var forward := -body.global_basis.z
	forward.y = 0.0
	return forward.normalized()


## Базис вида для движения (компонент Camera); у чужого персонажа — просто его поворот.
func view_basis() -> Basis:
	return view.view_basis() if view != null else body.global_basis


## Блок управления на время тревоги секции (вызывает SectionRoot у своих персонажей).
## Само состояние живёт в компоненте Movement.
func set_controls_locked(locked: bool) -> void:
	motion.set_controls_locked(locked)


func is_controls_locked() -> bool:
	return motion.is_controls_locked()


## Вернуть персонажа на точку появления. Не RPC (T-19): каждая машина переносит своего
## персонажа по событию section_reset; чужого персонажа вызов не трогает.
func respawn() -> void:
	if not is_multiplayer_authority():
		return
	velocity = Vector3.ZERO
	_move_to_spawn()


## Поставить персонажа на точку чекпоинта (T-24): точку даёт уровень, а не глобальная
## группа spawn_points. Не RPC — каждая машина ставит только своего персонажа.
func respawn_at(point: Transform3D) -> void:
	if not is_multiplayer_authority():
		return
	velocity = Vector3.ZERO
	global_transform = point


func _move_to_spawn() -> void:
	var index := 0 if get_multiplayer_authority() == 1 else 1
	var points := get_tree().get_nodes_in_group("spawn_points")
	if points.is_empty():
		return
	var point := points[mini(index, points.size() - 1)] as Node3D
	global_position = point.global_position
