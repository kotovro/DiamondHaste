class_name PlayerAnimator
extends Node
## Компонент персонажа: проигрывает CC0-анимации (Quaternius UAL) на скелете персонажа (DIA-58,
## аниматор-заглушка). Риг пере-ригнут под UAL по именам костей, но rest-позы (roll) разные —
## поэтому каждый ключ вращения домножается на поправку target_rest^-1 * source_rest
## (классический ретаргет поворотов). Работает на каждой машине: состояние — по
## реплицированной скорости.

const ANIM_LIBRARY := preload("res://assets/models/animations/ual_standard.glb")
const CARRY_CONFIG := preload("res://data/carry_pose_config.tres")
## Поза-заглушка действий (DIA-58) и прицела (DIA-60): числа в данных (DIA-83), без правок
## кода. Заменяется настоящей анимацией без правок логики действий.
const POSE_CONFIG := preload("res://data/action_pose_config.tres")
const LOCOMOTION_CLIPS: Array[String] = ["Idle", "Walk", "Jog_Fwd", "Jump"]
## Разница rest-поз кости меньше этого угла — считаем риги совпадающими, трек не добавляем.
const REST_EPSILON_DEG := 0.5
## Кости, которым добавляется поза несения (DIA-65).
const CARRY_BONES: Array[String] = [
	"DEF-upper_arm.L", "DEF-upper_arm.R",
	"DEF-forearm.L", "DEF-forearm.R",
	"DEF-hand.L", "DEF-hand.R",
	"DEF-spine.002", "DEF-spine.003",
]
const MOVE_SPEED := 0.2
const AIR_SPEED := 0.5

@export var carry_config: CarryPoseConfig
@export var pose_config: ActionPoseConfig

@onready var player: Player = get_parent() as Player
@onready var _player: AnimationPlayer = $"../AnimationPlayer"

var _skeleton: Skeleton3D
var _current := ""
var _carry_weight := 0.0
var _pair_weight := 0.0
var _action_weight := 0.0
var _action_target := 0.0
var _aim_weight := 0.0
var _aim_target := 0.0
var _bones := {}


func _ready() -> void:
	_skeleton = _find_skeleton(player)
	if _skeleton == null:
		return
	if carry_config == null:
		carry_config = CARRY_CONFIG
	if pose_config == null:
		pose_config = POSE_CONFIG
	_resolve_bones()
	# Поза накладывается после AnimationPlayer: его приоритет по умолчанию 0.
	process_priority = 100
	_load_clips(LOCOMOTION_CLIPS)
	# Действия (DIA-58): поза читает тот же снимок, что HUD, — без правок машины.
	var actions := player.get_node_or_null("Actions")
	if actions != null:
		actions.connect(&"action_changed", _on_action_changed)
		_on_action_changed(actions.call(&"snapshot") as ActionSnapshot)


func _physics_process(_delta: float) -> void:
	if _player == null:
		return
	var state := _movement_state()
	if state != _current:
		_current = state
		_player.play(state, 0.15)


## Слой позы несения (DIA-65): вес входа/выхода и режим SOLO/PAIR, поверх анимации ног.
## Слой действия (DIA-58) добавляется поверх и возвращается по finished/cancelled.
## Слой прицела (DIA-60): у владельца — из снимка действий, у напарника — из признака
## `player.is_aiming()`, который ставит событие прицела (T-56).
func _process(delta: float) -> void:
	if _skeleton == null or player == null or player.carry == null:
		return
	# У напарника своей машины действий нет: его признак прицела приходит событием.
	if not player.is_multiplayer_authority():
		_aim_target = 1.0 if player.is_aiming() else 0.0
	var carrying := player.carry.is_carrying()
	var coop := carrying and player.carry.is_coop()
	_carry_weight = CarryPoseRules.approach(_carry_weight, 1.0 if carrying else 0.0, delta,
		carry_config.enter_seconds, carry_config.exit_seconds)
	_pair_weight = CarryPoseRules.approach(_pair_weight, 1.0 if coop else 0.0, delta,
		carry_config.enter_seconds, carry_config.exit_seconds)
	_action_weight = CarryPoseRules.approach(_action_weight, _action_target, delta,
		pose_config.action_enter_seconds, pose_config.action_exit_seconds)
	_aim_weight = CarryPoseRules.approach(_aim_weight, _aim_target, delta,
		pose_config.aim_enter_seconds, pose_config.aim_exit_seconds)
	_apply_action_crouch()
	if _carry_weight > 0.001:
		_apply_carry_pose()
	if _action_weight > 0.001:
		_apply_action_pose()
	if _aim_weight > 0.001:
		_apply_aim_pose()


## Снимок действия изменился: «положить» наклоняет позу, «прицел» — свою (DIA-60).
## Признак прицела у владельца идёт отсюда, у напарника — из player.is_aiming().
func _on_action_changed(snapshot: ActionSnapshot) -> void:
	if snapshot == null:
		return
	_action_target = 1.0 if snapshot.active and snapshot.action_id == &"put_down" else 0.0
	if player.is_multiplayer_authority():
		_aim_target = 1.0 if snapshot.active and snapshot.action_id == &"throw" else 0.0


## Присед и наклон всей модели (Body/Pose, не Body): поворот тела реплицируется (план, «Риски»).
## Аниматор пишет ТОЛЬКО свои оси: наклон по X и присед по Y (DIA-80, field-leak в AGENTS.md).
## `.z` поворота — не его: там живёт наклон позы поимки, который `CaughtFeedback` ставит один
## раз по событию тревоги (К9); `rotation.y` и `position.x/z` аниматор тоже не трогает. При
## весе 0 в ноль возвращаются только свои оси — чужой наклон остаётся на всё время тревоги.
func _apply_action_crouch() -> void:
	var weight := clampf(_action_weight, 0.0, 1.0)
	var pose_rotation := player.pose.rotation
	pose_rotation.x = deg_to_rad(pose_config.lean_degrees) * weight
	player.pose.rotation = pose_rotation
	var pose_position := player.pose.position
	pose_position.y = -pose_config.crouch_depth * weight
	player.pose.position = pose_position


func _apply_action_pose() -> void:
	var weight := clampf(_action_weight, 0.0, 1.0)
	_pose_spine_weighted("DEF-spine.002", pose_config.spine_bend_degrees * 0.5, 0.0, weight)
	_pose_spine_weighted("DEF-spine.003", pose_config.spine_bend_degrees * 0.5, 0.0, weight)


## Поза прицела (DIA-60): добавка к текущей позе, а не замена — несение остаётся, руки
## поднимаются, корпус наклоняется вперёд (отрицательный наклон — вперёд, см. _pose_spine).
func _apply_aim_pose() -> void:
	var weight := clampf(_aim_weight, 0.0, 1.0)
	_add_bone_rotation("DEF-spine.002", Vector3.RIGHT,
		-pose_config.aim_spine_bend_degrees * 0.5, weight)
	_add_bone_rotation("DEF-spine.003", Vector3.RIGHT,
		-pose_config.aim_spine_bend_degrees * 0.5, weight)
	_add_bone_rotation("DEF-upper_arm.L", Vector3.LEFT, pose_config.aim_arm_lift_degrees, weight)
	_add_bone_rotation("DEF-upper_arm.R", Vector3.LEFT, pose_config.aim_arm_lift_degrees, weight)


## Добавить поворот к текущей позе кости (поверх анимации и слоя несения): вес — доля добавки.
func _add_bone_rotation(bone: String, world_axis: Vector3, degrees: float, weight: float) -> void:
	var index := bone_index(bone)
	if index < 0 or absf(degrees) < 0.001:
		return
	var clamped := clampf(weight, 0.0, 1.0)
	if clamped <= 0.001:
		return
	var offset := _quat(index, world_axis, degrees)
	var current := _skeleton.get_bone_pose_rotation(index)
	var target := (current * offset).normalized()
	_skeleton.set_bone_pose_rotation(index, current.slerp(target, clamped))


func _apply_carry_pose() -> void:
	var solo := _carry_weight * (1.0 - _pair_weight)
	var pair := _carry_weight * _pair_weight
	if solo + pair <= 0.001:
		return
	var lift := carry_config.solo_arm_lift * solo + carry_config.pair_arm_lift * pair
	var inward := carry_config.solo_arm_inward * solo + carry_config.pair_arm_inward * pair
	var bend := carry_config.solo_elbow_bend * solo + carry_config.pair_elbow_bend * pair
	var lean := carry_config.solo_spine_lean_back * solo \
		- carry_config.pair_spine_lean_forward * pair
	var roll := 0.0
	if pair > 0.001:
		roll = CarryPoseRules.pair_roll(player.carry.balance().x,
			carry_config.pair_lean_gain, carry_config.pair_lean_max) * pair
	# Руки фиксируем на грузе: это не добавка к ходьбе, а своя поза — иначе кисти
	# качаются вместе с Walk и уезжают с алмаза (DIA-65).
	_pose_upper_arm("DEF-upper_arm.L", lift, inward)
	_pose_upper_arm("DEF-upper_arm.R", lift, -inward)
	_pose_forearm("DEF-forearm.L", bend)
	_pose_forearm("DEF-forearm.R", bend)
	# Корпус: наклон и крен делим между двумя костями спины.
	_pose_spine("DEF-spine.002", lean * 0.5, roll * 0.5)
	_pose_spine("DEF-spine.003", lean * 0.5, roll * 0.5)


func _pose_upper_arm(bone: String, lift_deg: float, inward_deg: float) -> void:
	var index := bone_index(bone)
	if index < 0:
		return
	var offset := _quat(index, Vector3.LEFT, lift_deg) \
		* _quat(index, Vector3.BACK, inward_deg)
	_blend_bone(index, offset, _carry_weight)


func _pose_forearm(bone: String, bend_deg: float) -> void:
	var index := bone_index(bone)
	if index < 0:
		return
	_blend_bone(index, _quat(index, Vector3.RIGHT, bend_deg), _carry_weight)


func _pose_spine(bone: String, lean_deg: float, roll_deg: float) -> void:
	_pose_spine_weighted(bone, lean_deg, roll_deg, _carry_weight)


func _pose_spine_weighted(bone: String, lean_deg: float, roll_deg: float,
		weight: float) -> void:
	var index := bone_index(bone)
	if index < 0:
		return
	var offset := _quat(index, Vector3.RIGHT, lean_deg) \
		* _quat(index, Vector3.BACK, roll_deg)
	_blend_bone(index, offset, weight)


## Поворот вокруг мировой оси в системе кости.
func _quat(index: int, world_axis: Vector3, degrees: float) -> Quaternion:
	var axis := _local_axis(index, world_axis)
	if axis == Vector3.ZERO or absf(degrees) < 0.001:
		return Quaternion.IDENTITY
	return Quaternion(axis, deg_to_rad(degrees))


## Зафиксировать кость в позе: rest * offset, с весом входа/выхода (0 — анимация как есть).
func _blend_bone(index: int, offset: Quaternion, weight: float) -> void:
	var clamped := clampf(weight, 0.0, 1.0)
	if clamped <= 0.001:
		return
	var rest := _skeleton.get_bone_rest(index).basis.get_rotation_quaternion()
	var target := (rest * offset).normalized()
	var current := _skeleton.get_bone_pose_rotation(index)
	_skeleton.set_bone_pose_rotation(index, current.slerp(target, clamped))


## Ось в системе кости: rest-базис переводит мировую ось в локальную.
func _local_axis(index: int, world_axis: Vector3) -> Vector3:
	var rest := _skeleton.get_bone_global_rest(index)
	var local := rest.basis.inverse() * world_axis
	return local.normalized() if local.length_squared() > 0.0001 else Vector3.ZERO


func _resolve_bones() -> void:
	_bones.clear()
	for bone: String in CARRY_BONES:
		var index := _skeleton.find_bone(bone)
		if index < 0:
			index = _skeleton.find_bone(bone.replace(".", "_"))
		_bones[bone] = index


## Индекс кости по имени (для тестов и отладки); -1 — кости нет.
func bone_index(bone: String) -> int:
	return int(_bones.get(bone, -1))


## Проиграть конкретный клип (позы переноса/броска — сюда, когда появятся).
func play_pose(clip: String) -> void:
	if _player != null and _player.has_animation(clip):
		_player.play(clip, 0.1)


## Воздух — по вертикальной скорости: работает и у напарника, у которого
## move_and_slide не вызывается (is_on_floor всегда false). С грузом идём шагом
## (CC0 Walk), а не бежим Jog_Fwd — так персонаж читается как несущий (DIA-65).
func _movement_state() -> String:
	if absf(player.velocity.y) > AIR_SPEED:
		return "Jump"
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	if speed <= MOVE_SPEED:
		return "Idle"
	if player.carry != null and player.carry.is_carrying():
		return "Walk"
	return "Jog_Fwd"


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
		var animated: Dictionary = {}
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
			if type == Animation.TYPE_ROTATION_3D:
				animated[subname] = true
				if corrections.has(subname):
					var corr: Quaternion = corrections[subname]
					for k in clip.track_get_key_count(i):
						var q: Quaternion = clip.track_get_key_value(i, k)
						clip.track_set_key_value(i, k, corr * q)
		for j in range(remove.size() - 1, -1, -1):
			clip.remove_track(remove[j])
		# Кость, которую клип не анимирует, стоит в своей rest-позе. Если rest-позы
		# источника и цели разные, тело перекашивается на разницу — так персонаж «ложился»
		# на 90° (у UAL корневая кость развёрнута, а клип её не трогает). Дописываем
		# поправку отдельным треком: поза кости становится как в источнике.
		for bone_name: String in corrections:
			if animated.has(bone_name):
				continue
			var corr: Quaternion = corrections[bone_name]
			if rad_to_deg(corr.get_angle()) < REST_EPSILON_DEG:
				continue
			var index := clip.add_track(Animation.TYPE_ROTATION_3D)
			clip.track_set_path(index, NodePath("%s:%s" % [str(relative), bone_name]))
			clip.track_insert_key(index, 0.0, corr)
		library.add_animation(clip_name, clip)
	_player.add_animation_library("", library)
	lib_root.free()


## Поправка поворота на кость: разница мировых rest-поз источника и цели.
## Меньше REST_EPSILON_DEG считаем совпадением (риг и анимации подогнаны).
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
