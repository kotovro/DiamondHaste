class_name PlayerMovement
extends Node
## Компонент персонажа: движение, гравитация и прыжок (DIA-55).
##
## Единственный писатель velocity и единственный обработчик физики движения. Работает
## только у владельца персонажа (T-04): у остальных физика движения выключена.
## Скорость и запреты собираются с поставщиков контракта movement_modifiers
## (PlayerCarry, позже совместное несение и эффекты) через MovementModifiers.
## Блокировка управления на время тревоги секции (T-20) живёт здесь; Player делегирует.

@export var config: MovementConfig

var rules: MovementRules

var _controls_locked := false
var _body_enabled := true
var _modifiers: Array[Node] = []

@onready var player: Player = get_parent()


func _ready() -> void:
	if config == null:
		config = player.movement if player.movement != null else MovementConfig.new()
	rules = MovementRules.from_config(config)
	refresh_modifiers()
	# У не-владельца нет ввода: физику движения не обрабатываем совсем.
	set_physics_process(player.is_multiplayer_authority())


## Заново собрать поставщиков модификаторов — компоненты Player в группе movement_modifiers.
func refresh_modifiers() -> void:
	_modifiers.clear()
	for child in player.get_children():
		if child.is_in_group("movement_modifiers"):
			_modifiers.append(child)


func modifier_nodes() -> Array[Node]:
	return _modifiers.duplicate()


## Блокировка управления (тревога секции): движение и прыжок не реагируют на ввод,
## гравитация работает. Вид/камера не блокируются.
func set_controls_locked(locked: bool) -> void:
	_controls_locked = locked


func is_controls_locked() -> bool:
	return _controls_locked


## Выключить физику тела (регдолл, DIA-66): корень персонажа не падает и не едет, пока
## кости падают отдельно; камера остаётся на месте и не проваливается сквозь уровень.
func set_body_enabled(enabled: bool) -> void:
	_body_enabled = enabled
	if not enabled:
		player.velocity = Vector3.ZERO


func is_body_enabled() -> bool:
	return _body_enabled


func _physics_process(delta: float) -> void:
	if not player.is_multiplayer_authority():
		return
	if not _body_enabled:
		return

	if not player.is_on_floor():
		player.velocity += player.get_gravity() * delta
	elif not _controls_locked and Input.is_action_just_pressed("jump") \
			and MovementModifiers.can_jump(_modifiers):
		player.velocity.y = rules.jump_velocity()

	# Движение относительно вида: компонент Camera вращается только по Y (DIA-57).
	var input := Vector2.ZERO
	if not _controls_locked:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := player.view_basis() * Vector3(input.x, 0.0, input.y)
	direction.y = 0.0
	direction = direction.normalized()

	var target := rules.target_velocity(direction, MovementModifiers.speed_multiplier(_modifiers))
	player.velocity = rules.approach_velocity(player.velocity, target, delta)

	# Пока идёт прицел (DIA-60), корпус смотрит туда, куда смотрит камера, а не туда, куда
	# идут ноги: иначе линия и поза расходятся с бросающим. Body.rotation.y остаётся у
	# одного писателя — этого компонента.
	# Замороженный прицел (T-58) держит корпус совсем: ни к виду, ни к движению — иначе
	# шаг вбок менял бы направление броска, который игрок только что зафиксировал.
	if not player.is_aim_locked():
		if player.is_aiming():
			player.body.rotation.y = rules.turn_yaw(player.body.rotation.y, _view_forward(), delta)
		elif direction != Vector3.ZERO:
			player.body.rotation.y = rules.turn_yaw(player.body.rotation.y, direction, delta)

	player.move_and_slide()


## Горизонталь направления вида для поворота корпуса в прицеле (наклон не нужен).
func _view_forward() -> Vector3:
	var forward := -player.view_basis().z
	forward.y = 0.0
	return forward.normalized()
