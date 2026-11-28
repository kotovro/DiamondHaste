class_name Checkpoint
extends Node3D
## Чекпоинт секции (T-24; game-flow.md §3).
##
## Зона ловит **тело носильщика** (несомый алмаз без коллизий, T-06), поэтому судит машина
## игрока: она без задержки видит своё тело и знает, что алмаз у неё. Решение принимает хост
## по отчёту LevelRoot.request_report_checkpoint: отправитель — носильщик, чекпоинт следующий,
## позиция в пределах zone_radius + report_tolerance (T-36).
##
## Точки: SpawnHost/SpawnClient — куда встают персонажи после сброса, DiamondPoint — куда
## возвращается алмаз при старте с этого чекпоинта.

## Своё тело вошло в зону (сигнал испускается на машине этого игрока).
signal player_entered(player: Player)

@export var config: CheckpointConfig
## Финальный чекпоинт: его достижение завершает уровень.
@export var is_finale := false

@onready var zone: Area3D = $Zone
@onready var shape: CollisionShape3D = $Zone/Shape
@onready var spawn_host: Marker3D = $SpawnHost
@onready var spawn_client: Marker3D = $SpawnClient
@onready var diamond_point: Marker3D = $DiamondPoint


func _ready() -> void:
	add_to_group("checkpoints")
	if config == null:
		config = CheckpointConfig.new()
	var sphere := shape.shape as SphereShape3D
	if sphere != null:
		sphere = sphere.duplicate() as SphereShape3D
		sphere.radius = config.zone_radius
		shape.shape = sphere
	zone.body_entered.connect(_on_body_entered)


## Точка появления персонажа: хост — SpawnHost, второй игрок — SpawnClient.
func spawn_point(peer_id: int) -> Transform3D:
	return spawn_host.global_transform if peer_id == 1 else spawn_client.global_transform


func center() -> Vector3:
	return global_position


## Внутри ли точка зоны (для проверки допуска хостом, T-36).
func is_within(position: Vector3) -> bool:
	return position.distance_to(center()) <= config.zone_radius + config.report_tolerance


func _on_body_entered(body: Node3D) -> void:
	if body is Player and is_instance_valid(body):
		player_entered.emit(body as Player)
