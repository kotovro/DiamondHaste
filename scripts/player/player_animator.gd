class_name PlayerAnimator
extends Node
## Компонент персонажа: проигрывает CC0-анимации (Quaternius UAL) на скелете персонажа (DIA-58,
## аниматор-заглушка). Риг пере-ригнут под UAL, поэтому треки переадресуются по имени кости,
## без BoneMap. Выбор анимации — по реплицированной скорости: работает на каждой машине
## (и у владельца, и у напарника — скорость реплицирует синхронизатор).

const ANIM_LIBRARY := preload("res://assets/models/animations/ual_standard.glb")
const LOCOMOTION_CLIPS: Array[String] = ["Idle", "Jog_Fwd", "Jump"]
const MOVE_SPEED := 0.2
const AIR_SPEED := 0.5

@onready var player: Player = get_parent() as Player
@onready var _player: AnimationPlayer = $"../AnimationPlayer"

var _skeleton: Skeleton3D
var _current := ""


func _ready() -> void:
	_skeleton = _find_skeleton(player)
	if _skeleton == null:
		return
	_load_clips(LOCOMOTION_CLIPS)


func _physics_process(_delta: float) -> void:
	if _player == null:
		return
	var state := _movement_state()
	if state != _current:
		_current = state
		_player.play(state, 0.15)


## Проиграть конкретный клип (позы переноса/броска — сюда, когда появятся).
func play_pose(clip: String) -> void:
	if _player != null and _player.has_animation(clip):
		_player.play(clip, 0.1)


## Воздух — по вертикальной скорости: работает и у напарника, у которого
## move_and_slide не вызывается (is_on_floor всегда false).
func _movement_state() -> String:
	if absf(player.velocity.y) > AIR_SPEED:
		return "Jump"
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	return "Jog_Fwd" if speed > MOVE_SPEED else "Idle"


func _load_clips(names: Array[String]) -> void:
	var lib_root: Node = ANIM_LIBRARY.instantiate()
	var source: AnimationPlayer = null
	for c in lib_root.find_children("*", "AnimationPlayer", true, false):
		source = c as AnimationPlayer
		break
	if source == null:
		lib_root.free()
		return
	var library := AnimationLibrary.new()
	var relative := player.get_path_to(_skeleton)
	for clip_name: String in names:
		var clip: Animation = source.get_animation(clip_name).duplicate()
		for i in clip.get_track_count():
			var track := clip.track_get_path(i)
			var subname := track.get_subname(0)
			if subname != "":
				clip.track_set_path(i, NodePath("%s:%s" % [str(relative), subname]))
				# Убрать root-motion: корневая кость не должна смещать модель —
				# персонаж анимируется на месте, движением управляет CharacterBody3D.
				if subname == "root" and clip.track_get_type(i) == Animation.TYPE_POSITION_3D:
					for k in clip.track_get_key_count(i):
						clip.track_set_key_value(i, k, Vector3.ZERO)
		library.add_animation(clip_name, clip)
	_player.add_animation_library("", library)
	lib_root.free()


func _find_skeleton(node: Node) -> Skeleton3D:
	for c in node.find_children("*", "Skeleton3D", true, false):
		return c as Skeleton3D
	return null
