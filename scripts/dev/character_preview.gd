class_name CharacterPreview
extends Node3D
## Dev-превью персонажа: пол, свет, камера, медленное вращение и Idle-анимация из CC0-пака
## Quaternius UAL (риг совпадает с нашим, поэтому треки просто переадресуются на наш скелет).
## Не игровой контент — инструмент для итерации по ассету.

const CHARACTER := preload("res://assets/models/character_thief.glb")
const ANIM_LIBRARY := preload("res://assets/models/animations/ual_standard.glb")
const SKIN_CATALOG := preload("res://data/skins/catalog.tres")
## Какой скин показывать в превью: 1 — хост (оранжевый), 2 — клиент (синий).
@export var preview_peer: int = 2

@onready var character: Node3D


func _ready() -> void:
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(6.0, 6.0)
	floor.mesh = plane
	floor.rotation_degrees.x = -90.0
	add_child(floor)

	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, 0.2, 6.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position.y = -0.1
	add_child(floor_body)

	character = CHARACTER.instantiate()
	character.position = Vector3.ZERO
	add_child(character)

	var applier := CharacterSkinApplier.new()
	applier.model = character
	add_child(applier)
	applier.apply(SKIN_CATALOG.for_peer(preview_peer))

	_apply_animation("Idle")

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	add_child(sun)

	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(1.9, 1.7, 2.6)
	cam.look_at(Vector3(0.0, 0.8, 0.0))
	cam.current = true

	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.12, 0.13, 0.16)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.62, 0.62, 0.66)
	environment.ambient_light_energy = 1.0
	env.environment = environment
	add_child(env)


## Взять клип из UAL-библиотеки и навесить на наш скелет. Имена костей совпадают,
## поэтому достаточно переадресовать треки на наш Skeleton3D (без BoneMap/ретаргета).
func _apply_animation(animation_name: String) -> void:
	var skeleton := _find_skeleton(character)
	if skeleton == null:
		return
	var lib_root: Node = ANIM_LIBRARY.instantiate()
	var source: AnimationPlayer = null
	for c in lib_root.find_children("*", "AnimationPlayer", true, false):
		source = c as AnimationPlayer
		break
	if source == null:
		lib_root.free()
		return
	var clip: Animation = source.get_animation(animation_name).duplicate()
	var relative: NodePath = character.get_path_to(skeleton)
	for i in clip.get_track_count():
		var track: NodePath = clip.track_get_path(i)
		var subname: String = track.get_subname(0)
		if subname != "":
			clip.track_set_path(i, NodePath("%s:%s" % [str(relative), subname]))
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	character.add_child(player)
	var library := AnimationLibrary.new()
	library.add_animation(animation_name, clip)
	player.add_animation_library("", library)
	player.play(animation_name)
	lib_root.free()


func _find_skeleton(node: Node) -> Skeleton3D:
	for c in node.find_children("*", "Skeleton3D", true, false):
		return c as Skeleton3D
	return null


func _process(delta: float) -> void:
	if character != null:
		character.rotate_y(delta * 0.7)
