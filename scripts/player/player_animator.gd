class_name PlayerAnimator
extends Node
## Компонент персонажа: проигрывает CC0-анимации (Quaternius UAL) на скелете персонажа (DIA-58,
## аниматор-заглушка). Риг пере-ригнут под UAL по именам костей, но rest-позы (roll) разные —
## поэтому каждый ключ вращения домножается на поправку target_rest^-1 * source_rest
## (классический ретаргет поворотов). Работает на каждой машине: локомоушен — по
## реплицированной скорости, презентация действий — по общему каналу `Player.presentation()`.
##
## Ветки «владелец/напарник» здесь нет (DIA-98, П6): снимок канала одинаков на всех машинах —
## у владельца его ставит локальная публикация, у остальных RPC. Как показывать действие,
## решают данные: запись реестра `data/action_presentation_config.tres` (клип или поза).
## Новая анимация — запись плюс клип, код аниматора не меняется (П3). Неизвестный id молчит
## (П4): записи нет — цель веса 0, никакой позы и никакой ошибки.
##
## Аниматор пишет ТОЛЬКО свои оси: повороты костей и `Body/Pose` по X (наклон) и Y (присед).
## `rotation.y`, `rotation.z` и `position.x/z` его не касаются — `.z` держит `CaughtFeedback`
## (DIA-80), `Body.rotation` реплицируется.

const ANIM_LIBRARY := preload("res://assets/models/animations/ual_standard.glb")
const CARRY_CONFIG := preload("res://data/carry_pose_config.tres")
## Реестр презентации действий (DIA-98, T-60) — единственный источник «как показывать
## действие». Запасной путь на случай, если сцена не назначила свой (тест подменяет копией).
const PRESENTATION_CONFIG := preload("res://data/action_presentation_config.tres")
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
@export var presentation_config: ActionPresentationConfig

@onready var player: Player = get_parent() as Player
@onready var _player: AnimationPlayer = $"../AnimationPlayer"

var _skeleton: Skeleton3D
var _current := ""
var _carry_weight := 0.0
var _pair_weight := 0.0
## Вес слоя действия и его цель; вес входит/выходит по таймингам записи.
var _presentation_weight := 0.0
var _presentation_target := 0.0
## Запись, которую показываем (или чью позу гасим): запомнена, чтобы выход шёл по её
## `exit_seconds` даже после события `active = false`.
var _record: ActionPresentationRecord = null
## id, к которому относится `_record`: по нему видно, что снимок сменился на другое действие.
var _record_id: StringName = &""
## Клип записи, который сейчас играет; пусто — показываем позой (или локомоушеном).
var _playing_clip := ""
var _bones := {}


func _ready() -> void:
	_skeleton = _find_skeleton(player)
	if _skeleton == null:
		return
	if carry_config == null:
		carry_config = CARRY_CONFIG
	if presentation_config == null:
		presentation_config = PRESENTATION_CONFIG
	_resolve_bones()
	# Поза накладывается после AnimationPlayer: его приоритет по умолчанию 0.
	process_priority = 100
	# Библиотека — из локомоушена и клипов реестра: клип записи играть есть чем (П3).
	_load_clips(_clip_names())
	# Один вход презентации на всех машинах: снимок канала и сигнал его смены (T-59).
	player.presentation_changed.connect(_on_presentation_changed)
	_on_presentation_changed(player.presentation())


func _physics_process(_delta: float) -> void:
	if _player == null:
		return
	# Клип записи показывается вместо локомоушена: иначе AnimationPlayer перебил бы его
	# следующим клипом шага и действие исчезло бы на середине (plan.md, «Как читает аниматор»).
	if not _playing_clip.is_empty():
		return
	var state := _movement_state()
	if state != _current:
		_current = state
		_player.play(state, 0.15)


## Слои поверх анимации ног: поза несения (DIA-65) и поза/клип действия (DIA-98).
func _process(delta: float) -> void:
	if _skeleton == null or player == null or player.carry == null:
		return
	_presentation_target = _presentation_wanted()
	var carrying := player.carry.is_carrying()
	var coop := carrying and player.carry.is_coop()
	_carry_weight = CarryPoseRules.approach(_carry_weight, 1.0 if carrying else 0.0, delta,
		carry_config.enter_seconds, carry_config.exit_seconds)
	_pair_weight = CarryPoseRules.approach(_pair_weight, 1.0 if coop else 0.0, delta,
		carry_config.enter_seconds, carry_config.exit_seconds)
	_presentation_weight = CarryPoseRules.approach(_presentation_weight, _presentation_target, delta,
		_enter_seconds(), _exit_seconds())
	_update_presentation_clip()
	_apply_presentation_crouch()
	if _carry_weight > 0.001:
		_apply_carry_pose()
	if _presentation_weight > 0.001 and _playing_clip.is_empty():
		_apply_presentation_pose()


## Снимок канала сменился: взять запись по id. Нет записи (неизвестный id, «взять») —
## цель веса 0 и молчание: фильтр «есть запись / нет записи» живёт здесь, а не в канале (П4).
func _on_presentation_changed(presentation: ActionPresentation) -> void:
	if presentation == null:
		return
	var record: ActionPresentationRecord = null
	if presentation_config != null:
		record = presentation_config.record(presentation.action_id)
	if presentation.active and record != null:
		_record = record
		_record_id = presentation.action_id
		_presentation_target = 1.0
		return
	if record != null:
		# Конец действия: гасим позу той же записи по её exit_seconds (decision-02 = A:
		# поза живёт ровно столько, сколько действие, и не изображает того, чего не было).
		_record = record
		_record_id = presentation.action_id
	_presentation_target = 0.0


## Цель веса слоя действия: 1 — активная запись показывается, 0 — гаснет. В регдолле цель 0:
## поза не воюет с физикой падения (plan.md, «Как читает аниматор», п. 5).
func _presentation_wanted() -> float:
	if _record == null or _record_id.is_empty():
		return 0.0
	if player.ragdoll != null and player.ragdoll.is_limp():
		return 0.0
	var presentation := player.presentation()
	if presentation == null or not presentation.active:
		return 0.0
	return 1.0 if presentation.action_id == _record_id else 0.0


## Тайминг входа: число записи или умолчание реестра.
func _enter_seconds() -> float:
	if _record != null and _record.enter_seconds >= 0.0:
		return _record.enter_seconds
	return presentation_config.default_enter_seconds if presentation_config != null else 0.0


## Тайминг выхода: число записи или умолчание реестра.
func _exit_seconds() -> float:
	if _record != null and _record.exit_seconds >= 0.0:
		return _record.exit_seconds
	return presentation_config.default_exit_seconds if presentation_config != null else 0.0


## Клип записи: играем, пока действие активно; локомоушен возвращается, когда вес погас.
func _update_presentation_clip() -> void:
	var wants_clip := _record != null and _presentation_target > 0.5 \
		and not _record.clip.is_empty()
	if wants_clip:
		_play_record_clip(_record)
		return
	if _playing_clip.is_empty():
		return
	# Запись без клипа (A→B поверх клипа) снимает клип сразу: двухслотового кроссфейда нет
	# (plan.md, «Риски»). Конец действия держит последний кадр, пока поза гаснет по exit_seconds.
	if _presentation_target > 0.5 or _presentation_weight <= 0.001:
		_stop_record_clip()


func _play_record_clip(record: ActionPresentationRecord) -> void:
	if _player == null or not _player.has_animation(record.clip):
		return
	if _playing_clip == record.clip:
		return
	_playing_clip = record.clip
	_current = ""
	var animation := _player.get_animation(record.clip)
	if animation != null:
		# HOLD (прицел) живёт, пока держат; ONE_SHOT играет один раз и держит последний кадр.
		# Клипы библиотеки — копии (_load_clips), поэтому режим не общий с локомоушеном.
		var loop := record.kind == ActionPresentationRecord.Kind.HOLD
		animation.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	_player.play(record.clip, 0.1)


func _stop_record_clip() -> void:
	_playing_clip = ""
	# Сброс состояния, чтобы следующий _physics_process вернул клип локомоушена.
	_current = ""
	if _player != null:
		_player.stop()


## Присед и наклон всей модели (Body/Pose, не Body): поворот тела реплицируется (план, «Риски»).
## Аниматор пишет ТОЛЬКО свои оси: наклон по X и присед по Y (DIA-80, field-leak в AGENTS.md).
## `.z` поворота — не его: там живёт наклон позы поимки, который `CaughtFeedback` ставит один
## раз по событию тревоги (К9); `rotation.y` и `position.x/z` аниматор тоже не трогает. При
## весе 0 в ноль возвращаются только свои оси — чужой наклон остаётся на всё время тревоги.
func _apply_presentation_crouch() -> void:
	var weight := clampf(_presentation_weight, 0.0, 1.0)
	var lean := 0.0
	var crouch := 0.0
	# Клип записи несёт позу сам: присед и наклон — только для позы-заглушки (plan.md,
	# «Реестр»: при непустом clip поля позы игнорируются).
	if _record != null and _record.clip.is_empty():
		lean = _record.lean_degrees
		crouch = _record.crouch_depth
	var pose_rotation := player.pose.rotation
	pose_rotation.x = deg_to_rad(lean) * weight
	player.pose.rotation = pose_rotation
	var pose_position := player.pose.position
	pose_position.y = -crouch * weight
	player.pose.position = pose_position


## Поза-заглушка записи: добавки поворота костей поверх несения и анимации.
func _apply_presentation_pose() -> void:
	if _record == null:
		return
	var weight := clampf(_presentation_weight, 0.0, 1.0)
	for offset: ActionPoseOffset in _record.pose:
		if offset == null:
			continue
		_add_bone_rotation(String(offset.bone), offset.axis, offset.degrees, weight)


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


## Индекс кости по имени (для тестов и отладки); -1 — кости нет. Кость из данных реестра
## может быть вне позы несения, поэтому ищем по имени при первом обращении и запоминаем:
## поза действия не должна зависеть от списка костей несения.
func bone_index(bone: String) -> int:
	if _bones.has(bone):
		return int(_bones[bone])
	var index := -1
	if _skeleton != null:
		index = _skeleton.find_bone(bone)
		if index < 0:
			index = _skeleton.find_bone(bone.replace(".", "_"))
	_bones[bone] = index
	return index


## Проиграть конкретный клип (ручной показ позы/анимации — не канал презентации).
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


## Клипы библиотеки: локомоушен плюс клипы всех записей реестра (ретаргет тот же).
func _clip_names() -> Array[String]:
	var names: Array[String] = []
	for clip: String in LOCOMOTION_CLIPS:
		names.append(clip)
	if presentation_config == null:
		return names
	for record: ActionPresentationRecord in presentation_config.records:
		if record == null or record.clip.is_empty() or names.has(record.clip):
			continue
		names.append(record.clip)
	return names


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
		# Клип из реестра может отсутствовать в ual_standard.glb (опечатка в данных или
		# новая запись без ассета): без проверки duplicate() у null даёт SCRIPT ERROR посреди
		# сборки библиотеки, и персонаж остаётся вообще без анимации. Неизвестный клип
		# пропускаем — он просто не играется, как и обещает README модуля.
		var animation := source.get_animation(clip_name)
		if animation == null:
			continue
		var clip: Animation = animation.duplicate()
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
