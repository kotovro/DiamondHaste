class_name Player
extends CharacterBody3D
## Персонаж игрока — точка сборки своих компонентов, без собственной логики.
##
## Имя узла = peer id владельца. Владелец управляет персонажем локально,
## MultiplayerSynchronizer рассылает позицию и поворот модели остальным.
## Компоненты: Movement (PlayerMovement) — движение и блокировка управления,
## Carry (PlayerCarry) — перенос алмаза, CaughtFeedback — поза поимки,
## Camera (PlayerCamera) — вид от третьего лица и мышь (DIA-57), Aim (PlayerAim) — линия
## прицела броска (DIA-60). Player только связывает их и отвечает на вопросы о себе: где
## точка хвата, куда класть алмаз, куда смотрит персонаж, видима ли модель и каков просвет
## до поверхности её капсулы (DIA-1). Новое поведение — новый компонент, а не ветка здесь.

## Высота центра положенного алмаза над ступнями, м.
const DROP_HEIGHT := 0.25

## Каталог скинов по роли игрока (хост/клиент); переопределяется в тестах и редакторе.
const SKIN_CATALOG_PATH := "res://data/skins/catalog.tres"

@export var movement: MovementConfig
@export var skin_catalog: SkinCatalog

## Снимок канала презентации действий сменился (DIA-98, T-59). Испускается на каждой машине:
## у владельца — по своей публикации, у остальных — по RPC. Подписан `PlayerAnimator`, позже
## `ActionAudio` (DIA-42); оба читают один и тот же снимок, веток «владелец/напарник» нет.
signal presentation_changed(presentation: ActionPresentation)

## Что сейчас показывается у персонажа — снимок общего канала (DIA-98, T-59, контракт T-31).
## Начальное значение — пустой снимок: канал сообщает только о смене, идущая презентация
## задним числом не играет (поздний подключившийся её не видит).
var _presentation: ActionPresentation = ActionPresentation.idle()
## Зажат прицел на месте (правая кнопка мыши, решение владельца 2026-12-05): направление броска
## и разворот корпуса заморожены, камеру можно свободно вести по коридору и смотреть на дугу.
var aim_locked := false
## Замороженное направление броска, пока прицел зафиксирован.
var _locked_aim := Vector3.ZERO

@onready var body: Node3D = $Body
## Визуальная поза модели: локальна на каждом пире, синхронизатор её не трогает.
@onready var pose: Node3D = $Body/Pose
## Перекраска модели под скин роли (DIA-XX): две цвет-слота — маска и акцент полос.
@onready var skin_applier: CharacterSkinApplier = $Body/Pose/Skin
@onready var hold_point: Marker3D = $Body/HoldPoint
@onready var name_label: Label3D = $NameLabel
@onready var carry: PlayerCarry = $Carry
@onready var caught_feedback: CaughtFeedback = $CaughtFeedback
@onready var ragdoll: PlayerRagdoll = $Ragdoll
@onready var motion: PlayerMovement = $Movement
@onready var view: PlayerCamera = $Camera
@onready var aim: PlayerAim = $Aim
@onready var actions: PlayerActions = $Actions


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

	_apply_role_skin(owner_id)

	if is_multiplayer_authority():
		name_label.hide()
		_move_to_spawn()
		# Канал презентации (DIA-98, T-59): у владельца снимок ставится локально по сигналам
		# компонента действий — событием на смене, а не опросом (T-08). Подписка на компонент,
		# а не на машину: пересборка `ActionState` по сеттеру config канал не рвёт (plan.md, «Риски»).
		if actions != null:
			actions.action_started.connect(_on_action_started)
			actions.action_finished.connect(_on_action_finished)
			actions.action_cancelled.connect(_on_action_cancelled)

	print("[Player] %s готов: владелец=%d, локальный id=%d" % [name, owner_id, multiplayer.get_unique_id()])


## Скин по роли: хост и клиент различаются цвет-слотом полос (REFERENCES.md, §4).
func _apply_role_skin(owner_id: int) -> void:
	if skin_catalog == null:
		skin_catalog = load(SKIN_CATALOG_PATH) as SkinCatalog
	if skin_catalog == null:
		push_warning("[Player] нет каталога скинов %s" % SKIN_CATALOG_PATH)
		return
	apply_skin(skin_catalog.for_peer(owner_id))


## Наложить скин на модель; меню выбора скина тоже ходит сюда.
func apply_skin(character_skin: CharacterSkin) -> void:
	if character_skin == null or skin_applier == null:
		return
	skin_applier.apply(character_skin)


## Текущий скин персонажа (для интерфейса и тестов).
func character_skin() -> CharacterSkin:
	return skin_applier.current() if skin_applier != null else null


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


## Куда полетит алмаз (Д3, DIA-60, решение 04): азимут — от корпуса (`LookDirection`),
## высота — наклон вида плюс постоянная поправка из `AimConfig`. Оси броска и взгляда
## намеренно не совпадают: иначе дуга на экране схлопывается (замеры в `decision-04.md`).
## Без узла `Aim` — горизонтальное направление корпуса. Всегда единичный.
func aim_direction() -> Vector3:
	if aim_locked and _locked_aim != Vector3.ZERO:
		return _locked_aim
	return _free_aim_direction()


## Направление, которое даёт текущий вид без заморозки: азимут корпуса плюс угол броска.
func _free_aim_direction() -> Vector3:
	var flat := facing_direction()
	var config: AimConfig = aim.config if aim != null else null
	if config == null:
		return flat
	var pitch := view.pitch() if view != null else 0.0
	return AimRules.throw_direction(flat, pitch, config.throw_pitch_offset_deg,
			config.throw_pitch_min_deg, config.throw_pitch_max_deg)


## Снимок канала презентации действий (контракт T-31, как `CarryStatus`/`ActionSnapshot`):
## текущее состояние и начальное состояние подписчика.
func presentation() -> ActionPresentation:
	return _presentation


## Идёт ли прицел у этого персонажа — производный запрос от снимка канала (DIA-98, T-61),
## а не отдельное поле: прицел — то же удерживаемое действие `&"throw"`, и его пара
## `(id, active)` едет общим каналом. Читают `PlayerMovement` (поворот корпуса), `PlayerAim`
## (линия) и `PlayerAnimator` (поза) — их контракт не меняется.
func is_aiming() -> bool:
	return _presentation.active and _presentation.action_id == ActionState.DURATIONS_KEY_THROW


## Заморозить прицел на месте (зажата правая кнопка мыши) или отпустить: направление броска
## и разворот корпуса замирают, камера свободна — так дугу и точку падения видно со стороны.
func set_aim_lock(engaged: bool) -> void:
	if engaged and not is_aiming():
		return
	if engaged:
		_locked_aim = _free_aim_direction()
		aim_locked = true
		return
	aim_locked = false
	_locked_aim = Vector3.ZERO


## Зафиксирован ли прицел на месте — читает `PlayerMovement`, чтобы не доворачивать корпус.
func is_aim_locked() -> bool:
	return aim_locked


## Показ действия на остальных пирах (DIA-98, T-59): один метод на все действия и на прицел
## (T-61 заменяет канал T-56), событие на смене, а не синхронизатор (T-07) — признак
## дискретный и меняется два раза на действие. Шлёт только владелец персонажа, Godot
## проверяет это режимом "authority" (авторитет узла `Player` — владелец, T-04). У владельца
## `call_local` даёт ранний выход: там снимок уже поставлен локальной публикацией, и своё же
## событие не должно его перебивать. Синхронизатор персонажа не меняется.
@rpc("authority", "call_local", "reliable")
func _apply_action_presentation(action_id: StringName, active: bool) -> void:
	if is_multiplayer_authority():
		return
	_set_presentation(action_id, active)


## Владелец начал действие (сигнал компонента `PlayerActions`, испускается до `action_changed`).
func _on_action_started(action_id: StringName) -> void:
	_publish_presentation(action_id, true)


## Владелец доиграл действие: показ гаснет, эффект приходит обычным путём.
func _on_action_finished(action_id: StringName) -> void:
	_publish_presentation(action_id, false)


## Владелец сорвал действие (движение, тревога, потеря алмаза): то же событие `active = false`,
## отдельного «сброса канала» не пишется — канал сообщает только о смене.
func _on_action_cancelled(action_id: StringName, _reason: int) -> void:
	_publish_presentation(action_id, false)


## Поставить снимок локально и, если мы владелец, разослать пару остальным. У себя состояние
## появляется в том же кадре (задержки нет), у напарника — на одностороннюю задержку позже.
func _publish_presentation(action_id: StringName, active: bool) -> void:
	var normalized := ActionPresentationRules.normalize_id(action_id)
	if not _set_presentation(normalized, active):
		return
	if is_multiplayer_authority():
		_apply_action_presentation.rpc(normalized, active)


## Применить пару к снимку. false — менять нечего (повтор пары или пустой id): повтор не
## перезапускает клип и не дёргает позу (plan.md, «Требования к реестру»).
func _set_presentation(action_id: StringName, active: bool) -> bool:
	var next_state := ActionPresentationRules.next(_presentation, action_id, active)
	if next_state == null:
		return false
	var was_aiming := is_aiming()
	_presentation = next_state
	# T-58: прицел кончился — заморозка снимается сама, иначе следующее нажатие F начало бы
	# прицел со старым направлением (решение владельца 2026-12-05). Срабатывает на любом
	# переходе `throw` в неактивное, а не только на завершении: отмена гасит так же.
	if was_aiming and not is_aiming():
		aim_locked = false
		_locked_aim = Vector3.ZERO
	presentation_changed.emit(_presentation)
	return true


## Видимость модели: узел Body/Pose, а не Body — в Body лежит HoldPoint, и алмаз в руках
## не должен гаснуть вместе с моделью (Д4, К11). Локальная презентация, по сети не идёт.
func set_model_visible(model_visible: bool) -> void:
	if pose == null:
		return
	pose.visible = model_visible


func is_model_visible() -> bool:
	return pose != null and pose.visible


## Просвет от точки мира до поверхности капсулы тела, м; 0 — точка внутри.
## Капсула — из своего CollisionShape3D (CapsuleShape3D, центр и высота — из сцены).
## Формы нет или она не капсула → INF: это выключенное правило гашения, а не ошибка —
## так камеру спрашивает её компонент (DIA-1): PlayerCamera не лезет в позу.
func body_clearance(point: Vector3) -> float:
	var collider := _body_collider()
	var capsule := _body_capsule()
	if collider == null or capsule == null:
		return INF
	var axis := collider.global_basis.y.normalized()
	var half_segment := maxf(capsule.height * 0.5 - capsule.radius, 0.0)
	var center := collider.global_position
	return CameraClipRules.clearance(point, center - axis * half_segment,
			center + axis * half_segment, capsule.radius)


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


## Тело без капсулы камеру прятать не умеет: body_clearance() даёт INF, правило выключено.
func _body_collider() -> CollisionShape3D:
	return get_node_or_null("CollisionShape3D") as CollisionShape3D


func _body_capsule() -> CapsuleShape3D:
	var collider := _body_collider()
	if collider == null:
		return null
	return collider.shape as CapsuleShape3D
