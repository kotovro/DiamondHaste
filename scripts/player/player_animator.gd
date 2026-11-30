class_name PlayerAnimator
extends Node
## Компонент персонажа: проигрывает CC0-анимации (Quaternius UAL) на скелете персонажа (DIA-58,
## аниматор-заглушка). Риг пере-ригнут под UAL по именам костей, но rest-позы (roll) разные —
## поэтому каждый ключ вращения домножается на поправку target_rest^-1 * source_rest
## (классический ретаргет поворотов). Работает на каждой машине: состояние — по
## реплицированной скорости.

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
	var source_sk: Skeleton3D = _find_skeleton(lib_root)
	var corrections: Dictionary = _rest_corrections(source_sk, _skeleton)
	var library := AnimationLibrary.new()
	var relative := player.get_path_to(_skeleton)
	for clip_name: String in names:
		var clip: Animation = source.get_animation(clip_name).duplicate()
		var remove: Array[int] = []
		for i in clip.get_track_count():
			var type: int = clip.track_get_type(i)
			if type == Animation.TYPE_POSITION_3D or type == Animation.TYPE_SCALE_3D:
				remove.append(i)
				continue
			var track := clip.track_get_path(i)
			var subname := track.get_subname(0)
			if subname == "":
				continue
			clip.track_set_path(i, NodePath("%s:%s" % [str(relative), subname]))
			if type == Animation.TYPE_ROTATION_3D and corrections.has(subname):
				var corr: Quaternion = corrections[subname]
				for k in clip.track_get_key_count(i):
					var q: Quaternion = clip.track_get_key_value(i, k)
					clip.track_set_key_value(i, k, corr * q)
		for j in range(remove.size() - 1, -1, -1):
			clip.remove_track(remove[j])
		library.add_animation(clip_name, clip)
	_player.add_animation_library("", library)
	lib_root.free()


## Поправка поворота на кость: разница мировых rest-поз источника и цели.
func _rest_corrections(source: Skeleton3D, target: Skeleton3D) -> Dictionary:
	var out := {}
	if source == null:
		return out
	for i in target.get_bone_count():
		var name: String = target.get_bone_name(i)
		var s: int = source.find_bone(name)
		var t: int = target.find_bone(name)
		if s < 0 or t < 0:
			continue
		var s_q: Quaternion = source.get_bone_global_rest(s).basis.get_rotation_quaternion()
		var t_q: Quaternion = target.get_bone_global_rest(t).basis.get_rotation_quaternion()
		out[name] = t_q.inverse() * s_q
	return out


func _find_skeleton(node: Node) -> Skeleton3D:
	for c in node.find_children("*", "Skeleton3D", true, false):
		return c as Skeleton3D
	return null
