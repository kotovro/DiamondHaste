class_name PlayerCamera
extends Node3D
## Компонент персонажа: вид от третьего лица (DIA-57).
##
## Владеет поддеревом Pivot -> SpringArm3D -> Camera3D и мышью: читает движение мыши,
## применяет CameraRules и держит захват курсора. Геометрия кадра (DIA-1): длина пружины
## клампится минимумом из конфига, камера сдвинута плечом, а модели ближе порога не
## рисуются — своя и (локально) модели напарников из группы players. Появление и чужие
## персонажи — забота Player: компонент включается сам, если родитель — владелец персонажа
## (T-04). Новые эффекты вида (тряска, наклон, зум) — методы этого компонента, а не код
## в Player.

@export var config: CameraConfig

var rules: CameraRules

var _active := false
var _view_distance := 0.0
## Модели, которые компонент скрыл: вернуть видимость при выключении вида и в _exit_tree (К5).
var _hidden_players: Array[Player] = []

@onready var pivot: Node3D = $Pivot
@onready var spring_arm: SpringArm3D = $Pivot/SpringArm3D
@onready var camera: Camera3D = $Pivot/SpringArm3D/Camera3D
@onready var player: Player = get_parent() as Player


func _ready() -> void:
	if config == null:
		config = CameraConfig.new()
	# Позицию камеры поправляем и в физике, и в кадре, и оба раза последними (приоритет 100,
	# как у PlayerAnimator и Diamond): SpringArm3D ставит камеру в конце своего физического
	# кадра, а между этим моментом и следующим _process она может стоять ближе минимума.
	# Инвариант «камера не ближе min_spring_length» держится в любой момент кадра, а не только
	# к рендеру: позицию читают тесты, дальше — возможные потребители (слушатель звука,
	# проверки видимости) (DIA-1, К1).
	process_priority = 100
	process_physics_priority = 100
	apply_config()
	pivot.rotation.y = 0.0
	spring_arm.rotation.x = rules.start_pitch()
	set_active(player != null and player.is_multiplayer_authority())


## Включить вид: у владельца персонажа камера становится текущей, курсор захватывается.
## У чужого персонажа вид выключен: камера не текущая, ввод мыши, физика и кадр не
## обрабатываются, а модели, которые компонент скрыл, получают видимость обратно (Д3, К5).
func set_active(active: bool) -> void:
	_active = active
	set_process_unhandled_input(active)
	set_process(active)
	set_physics_process(active)
	camera.current = active
	if active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		_restore_models()


func is_active() -> bool:
	return _active


## Применить к узлам то, что читается один раз: near камеры, копию формы сферы пружины и
## правила мыши. Кламп, плечо и пороги гашения читаются каждый кадр из конфига, поэтому
## число в .tres меняет поведение после apply_config() без пересоздания персонажа (К3).
## Наклон (spring_arm.rotation.x) не сбрасывает.
func apply_config() -> void:
	if config == null:
		config = CameraConfig.new()
	rules = CameraRules.from_config(config)
	camera.near = config.near_plane
	spring_arm.shape = _sphere_from_config()


## Текущая длина пружины после клампа, м — запрос для правил гашения и тестов.
func view_distance() -> float:
	if config == null:
		return spring_arm.get_hit_length()
	return _effective_length()


## Повернуть вид по смещению мыши в пикселях. Вызывает обработчик ввода; тесты зовут напрямую.
func look(relative: Vector2) -> void:
	var rotated := rules.look(Vector2(pivot.rotation.y, spring_arm.rotation.x), relative)
	pivot.rotation.y = rotated.x
	spring_arm.rotation.x = rotated.y


## Базис вида: движение персонажа считается относительно него (в нём есть только yaw).
func view_basis() -> Basis:
	return pivot.global_basis


## Вперёд из вида, включая наклон (Д3): отсюда вертикаль направления броска (DIA-60).
## Горизонталь для движения по-прежнему даёт view_basis() — наклон на бег не влияет.
func forward_direction() -> Vector3:
	return (-spring_arm.global_basis.z).normalized()


func yaw() -> float:
	return pivot.rotation.y


func pitch() -> float:
	return spring_arm.rotation.x


## Поправка в физике: последней после SpringArm3D, чтобы камера не стояла ближе минимума
## в конце физического кадра и до поправки в _process.
func _physics_process(_delta: float) -> void:
	_update_view()


func _process(_delta: float) -> void:
	_update_view()


## Поставить камеру в конец пружины с клампом и плечом и обновить видимость моделей.
## Вызывается в обеих фазах — в физике и в кадре — и в каждой последней (приоритет 100):
## SpringArm3D переставляет камеру в конце своего физического кадра, поэтому без поправки
## в физике между физикой и кадром камера стояла бы ближе минимума. Инвариант «не ближе
## min_spring_length» держится в любой момент кадра, а не только к рендеру (К1).
func _update_view() -> void:
	if config == null:
		return
	_view_distance = _effective_length()
	# Локальные оси пружины: +z — от точки опоры назад, x — вбок (плечо, К3).
	camera.position = Vector3(config.shoulder_offset, 0.0, _view_distance)
	_apply_model_visibility()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look((event as InputEventMouseMotion).relative)
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	_restore_models()


## Длина пружины после клампа: у стены и в тоннеле камера не подходит к точке опоры ближе
## минимума из конфига (К1).
func _effective_length() -> float:
	return CameraClipRules.effective_length(spring_arm.get_hit_length(),
			config.min_spring_length, spring_arm.spring_length)


## Форма сферы — подресурс сцены, общий для всех инстансов персонажа: без копии радиус,
## применённый одному, изменил бы остальных (К3, test_config_copy_does_not_leak_between_players).
func _sphere_from_config() -> SphereShape3D:
	var source := spring_arm.shape as SphereShape3D
	var copy: SphereShape3D
	if source != null:
		copy = source.duplicate() as SphereShape3D
	else:
		copy = SphereShape3D.new()
	copy.radius = config.spring_radius
	return copy


## Гашение моделей: своя — по порогу hide_self_distance, напарники — по
## hide_partner_distance. Меряется просвет от фактического положения камеры до поверхности
## капсулы тела в мировых координатах, порядок — после клампа пружины. Состояние не
## защёлкивается: правило пересчитывается каждый кадр, поэтому после чекпоинта и сброса
## модели возвращаются сами (К5), а поимка скрытую модель не «включает» (К12).
func _apply_model_visibility() -> void:
	var camera_position := camera.global_position
	var hidden: Array[Player] = []
	if player != null and is_instance_valid(player) \
			and CameraClipRules.should_hide(player.body_clearance(camera_position),
					config.hide_self_distance):
		hidden.append(player)
	for node: Node in get_tree().get_nodes_in_group("players"):
		var partner := node as Player
		if partner == null or partner == player or partner.is_queued_for_deletion():
			continue
		if CameraClipRules.should_hide(partner.body_clearance(camera_position),
				config.hide_partner_distance):
			hidden.append(partner)
	for previous: Player in _hidden_players:
		if is_instance_valid(previous) and not hidden.has(previous):
			previous.set_model_visible(true)
	_hidden_players = hidden
	for target: Player in hidden:
		target.set_model_visible(false)


## Вернуть видимость всем, кого компонент скрыл: set_active(false) и _exit_tree (К5).
func _restore_models() -> void:
	for hidden: Player in _hidden_players:
		if is_instance_valid(hidden):
			hidden.set_model_visible(true)
	_hidden_players.clear()
