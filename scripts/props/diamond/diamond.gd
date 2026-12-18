class_name Diamond
extends RigidBody3D
## Алмаз — узел-адаптер.
##
## Состояние (кто несёт, прочность) ведёт хост по правилам CarryRules и Durability.
## Клиенты присылают хосту запросы request_* через RPC.
##
## События. Каждое изменение — дискретное событие: хост применяет правило и рассылает его
## надёжным RPC всем пирам (себе тоже). На каждом пире событие обновляет состояние
## (carrier_id, durability_value) и испускает сигнал ниже — подписчики (HUD, компоненты,
## будущие звуки и эффекты) реагируют на сигнал, а не опрашивают состояние.
## Непрерывное — положение свободного алмаза — идёт через MultiplayerSynchronizer (net_transform).
##
## Пока алмаз несут, каждый пир сам ставит его в точку хвата несущего (позиция персонажа
## и так синхронизирована), поэтому у несущего алмаз не отстаёт на время пинга.

## Сменился несущий (0 — никто). Испускается на каждом пире.
signal carrier_changed(carrier_id: int)
signal picked_up(peer_id: int)
signal put_down(peer_id: int)
signal passed(from_id: int, to_id: int)
signal thrown(peer_id: int)
signal caught(peer_id: int, thrower_id: int)
## Брошенный алмаз остановился.
signal settled
signal damaged(amount: float, current: float, maximum: float)
signal durability_changed(current: float, maximum: float)
signal destroyed
## Алмаз возвращён на старт целым.
signal restored
## Второй игрок взялся за алмаз вдвоём (DIA-50).
signal coop_joined(peer_id: int)
## Один из пары отпустил: второй продолжает нести один (DIA-50).
signal coop_left(peer_id: int)
## Непрерывный крен пары (DIA-50): ratio — доля порога падения 0…1, stage — Stage.
signal balance_changed(lean: Vector2, ratio: float, stage: int)
## Переход CALM↔CRITICAL (DIA-50).
signal balance_stage_changed(stage: int, previous: int)
## Алмаз выпал из пары (DIA-50).
signal balance_lost(lean: Vector2)
## Игрок применил «выровнять» (DIA-50).
signal leveled(peer_id: int)

enum CarryEvent { PICKED_UP, PUT_DOWN, PASSED, THROWN, CAUGHT, SETTLED, RESTORED, COOP_JOINED, COOP_LEFT, LOST_BALANCE }

const LAYER_DIAMOND := 4
const MASK_WORLD := 1
## Запас на задержку сети при проверке расстояний на хосте, м.
const DISTANCE_TOLERANCE := 0.5

@export var config: DiamondConfig

var _authority: Authority = Authority.new()

## Кто несёт алмаз (peer id) или 0. Меняется только событием от хоста.
var carrier_id := 0:
	set(value):
		if carrier_id == value:
			return
		carrier_id = value
		if is_inside_tree():
			_apply_physics_mode()
		carrier_changed.emit(value)

## Текущая прочность. Меняется только событием от хоста; источник — компонент Durability.
var durability_value: float:
	get:
		return durability_component.current() if durability_component != null else 0.0
	set(value):
		if durability_component != null:
			durability_component.rules.current = value

## Второй носильщик при совместном несении (DIA-50); приходит событием от хоста.
var second_carrier_id := 0

## Реплицируется синхронизатором: положение свободного алмаза у хоста.
var net_transform := Transform3D.IDENTITY

## Реплицируется синхронизатором: непрерывный крен пары (DIA-50, T-43).
var net_balance := Vector2.ZERO

## Только на хосте: правила переноса. Прочность — у компонента Durability (DIA-13).
var rules: CarryRules

var durability: Durability:
	get:
		return durability_component.rules

@onready var durability_component: DurabilityComponent = $Durability
@onready var coop_carry: CoopCarry = $CoopCarry

var _start_transform: Transform3D
var _prev_velocity := Vector3.ZERO
var _settle_elapsed := 0.0


func _ready() -> void:
	add_to_group("diamond")
	if config == null:
		config = DiamondConfig.new()
	rules = CarryRules.from_config(config)
	_start_transform = global_transform
	net_transform = global_transform
	# Прочность — компонент: Diamond только переизлучает её события своим подписчикам.
	durability_component.damaged.connect(func(amount: float, current: float, maximum: float) -> void:
		damaged.emit(amount, current, maximum))
	durability_component.durability_changed.connect(func(current: float, maximum: float) -> void:
		durability_changed.emit(current, maximum))
	durability_component.destroyed.connect(func() -> void: destroyed.emit())
	# Крен пары — компонент CoopCarry: Diamond переизлучает его сигналы своим подписчикам.
	coop_carry.bind_diamond(self)
	coop_carry.balance_changed.connect(func(lean: Vector2, ratio: float, stage: int) -> void:
		balance_changed.emit(lean, ratio, stage))
	coop_carry.balance_stage_changed.connect(func(stage: int, previous: int) -> void:
		balance_stage_changed.emit(stage, previous))
	coop_carry.balance_lost.connect(func(lean: Vector2) -> void: balance_lost.emit(lean))
	coop_carry.leveled.connect(func(peer_id: int) -> void: leveled.emit(peer_id))
	process_physics_priority = 10  # после персонажей: следуем за уже сдвинутой точкой хвата
	_use_model_collision()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	_apply_physics_mode()


func bind_authority(value: Authority) -> void:
	_authority = value


func is_carried() -> bool:
	return carrier_id != 0


## Держит ли этот игрок алмаз — один или в паре (DIA-50).
func is_carried_by(peer_id: int) -> bool:
	return carrier_id != 0 and (carrier_id == peer_id or second_carrier_id == peer_id)


## Несут вдвоём (DIA-50).
func is_coop() -> bool:
	return carrier_id != 0 and second_carrier_id != 0


## Роль этой машины в сети узла алмаза (хост управляет состоянием).
func is_host() -> bool:
	return _authority.is_host(self)


func max_durability() -> float:
	return durability_component.maximum() if durability_component != null else 0.0


func _physics_process(delta: float) -> void:
	if not is_inside_tree():
		return
	_apply_physics_mode()
	coop_carry.tick(delta)
	if is_carried():
		_follow_carriers()
	elif is_host():
		_simulate_on_host(delta)
	else:
		global_transform = global_transform.interpolate_with(net_transform, minf(1.0, delta * 15.0))


# --- Запросы клиентов (исполняются на хосте) ------------------------------------

@rpc("any_peer", "call_local", "reliable")
func request_pick_up() -> void:
	if not is_host():
		return
	var peer := _sender_id()
	var player := _find_player(peer)
	if player == null:
		return
	var distance := player.get_hold_transform().origin.distance_to(global_position)
	if rules.pick_up(peer, distance - DISTANCE_TOLERANCE):
		_broadcast(CarryEvent.PICKED_UP, peer)


@rpc("any_peer", "call_local", "reliable")
func request_join_carry() -> void:
	if not is_host():
		return
	var peer := _sender_id()
	var player := _find_player(peer)
	if player == null:
		return
	var distance := player.get_hold_transform().origin.distance_to(global_position)
	if rules.join_carry(peer, distance - DISTANCE_TOLERANCE):
		_broadcast(CarryEvent.COOP_JOINED, peer)


@rpc("any_peer", "call_local", "reliable")
func request_leave_coop() -> void:
	if not is_host():
		return
	var peer := _sender_id()
	if rules.leave_coop(peer):
		_broadcast(CarryEvent.COOP_LEFT, peer)


@rpc("any_peer", "call_local", "reliable")
func request_put_down() -> void:
	if not is_host():
		return
	var peer := _sender_id()
	var player := _find_player(peer)
	if player == null or not rules.is_carried_by(peer):
		return
	global_transform = Transform3D(Basis(Vector3.UP, player.facing_yaw()), player.get_drop_position())
	rules.put_down(peer)
	_broadcast(CarryEvent.PUT_DOWN, peer)
	_set_velocity(Vector3.ZERO)


@rpc("any_peer", "call_local", "reliable")
func request_pass() -> void:
	if not is_host():
		return
	var peer := _sender_id()
	# В паре «отдать одному» — выход из пары, а не передача (DIA-50, T-44).
	if rules.is_coop() and rules.leave_coop(peer):
		_broadcast(CarryEvent.COOP_LEFT, peer)
		return
	var from_player := _find_player(peer)
	var partner := _find_partner(peer)
	if from_player == null or partner == null:
		return
	var partner_id := partner.get_multiplayer_authority()
	var distance := from_player.global_position.distance_to(partner.global_position)
	if rules.pass_to(peer, partner_id, distance - DISTANCE_TOLERANCE):
		_broadcast(CarryEvent.PASSED, peer, partner_id)


@rpc("any_peer", "call_local", "reliable")
func request_throw(direction: Vector3) -> void:
	if not is_host():
		return
	var peer := _sender_id()
	var player := _find_player(peer)
	if player == null or not rules.throw(peer):
		return
	# Направление приходит с вертикалью из вида (Д3). Хост проверяет правдоподобие —
	# диапазон вертикали и ненулевая горизонталь (T-54), — но полёт не пересчитывает.
	var throw_dir := rules.sanitize_throw_direction(direction, player.facing_direction(),
			config.throw_min_vertical, config.throw_min_horizontal)
	_broadcast(CarryEvent.THROWN, peer)
	_set_velocity(throw_dir * config.throw_speed + Vector3.UP * config.throw_lift)
	_settle_elapsed = 0.0


@rpc("any_peer", "call_local", "reliable")
func request_level() -> void:
	if not is_host():
		return
	var peer := _sender_id()
	if not rules.is_coop() or not rules.is_carried_by(peer):
		return
	if coop_carry.request_level(peer):
		_apply_leveled.rpc(peer)


@rpc("authority", "call_local", "reliable")
func _apply_leveled(peer_id: int) -> void:
	coop_carry.on_leveled(peer_id)


## Только хост: модель перешла порог — пара снимается, алмаз выскальзывает (DIA-50, T-43).
func host_balance_lost(lean: Vector2) -> void:
	if not is_host():
		return
	rules.reset()
	net_balance = Vector2.ZERO
	_broadcast(CarryEvent.LOST_BALANCE)
	var direction := lean.normalized()
	var horizontal := Vector3(direction.x, 0.0, direction.y)
	if horizontal.length_squared() < 0.0001:
		horizontal = Vector3.RIGHT
	_set_velocity(horizontal * coop_carry.config.fall_speed)


## Вернуть алмаз в исходное положение целым (только хост).
func reset_to_start() -> void:
	if not is_host():
		return
	rules.reset()
	global_transform = _start_transform
	net_transform = _start_transform
	net_balance = Vector2.ZERO
	durability_component.restore()
	_broadcast(CarryEvent.RESTORED)
	_set_velocity(Vector3.ZERO)


# --- События (хост → все пиры) -------------------------------------------------

## Восстановить прочность до максимума, не трогая положение и носильщика (чекпоинт, T-24).
## Только хост; событие прочности уходит тем же каналом, что и урон.
func restore_full() -> void:
	if not is_host():
		return
	durability_component.restore()


## Положить алмаз в точку чекпоинта и восстановить прочность (T-24). Только хост:
## сброс возвращает секцию к исходному состоянию, а не к началу уровня.
func place_at(point: Transform3D) -> void:
	if not is_host():
		return
	rules.reset()
	global_transform = point
	net_transform = point
	net_balance = Vector2.ZERO
	durability_component.restore()
	_broadcast(CarryEvent.RESTORED)
	_set_velocity(Vector3.ZERO)

func _broadcast(event: CarryEvent, actor: int = 0, other: int = 0) -> void:
	_apply_carry_event.rpc(event, rules.carrier_id, actor, other, rules.second_carrier_id)


@rpc("authority", "call_local", "reliable")
func _apply_carry_event(event: int, new_carrier: int, actor: int, other: int, second: int) -> void:
	second_carrier_id = second
	carrier_id = new_carrier
	match event:
		CarryEvent.PICKED_UP:
			coop_carry.end_pair()
			picked_up.emit(actor)
		CarryEvent.PUT_DOWN:
			coop_carry.end_pair()
			put_down.emit(actor)
		CarryEvent.PASSED:
			coop_carry.end_pair()
			passed.emit(actor, other)
		CarryEvent.THROWN:
			coop_carry.end_pair()
			thrown.emit(actor)
		CarryEvent.CAUGHT:
			coop_carry.end_pair()
			caught.emit(actor, other)
		CarryEvent.SETTLED:
			coop_carry.end_pair()
			settled.emit()
		CarryEvent.RESTORED:
			coop_carry.end_pair()
			restored.emit()
		CarryEvent.COOP_JOINED:
			coop_carry.start_pair(carrier_id, second)
			coop_joined.emit(actor)
			carrier_changed.emit(carrier_id)
		CarryEvent.COOP_LEFT:
			coop_carry.end_pair()
			coop_left.emit(actor)
			carrier_changed.emit(carrier_id)
		CarryEvent.LOST_BALANCE:
			var lean := coop_carry.balance()
			coop_carry.end_pair()
			coop_carry.on_balance_lost(lean)


## Подключившийся пир получает текущее состояние разом.
@rpc("authority", "call_remote", "reliable")
func _apply_full_state(new_carrier: int, current_durability: float, second: int = 0, balance: Vector2 = Vector2.ZERO) -> void:
	second_carrier_id = second
	carrier_id = new_carrier
	durability_component.apply_full_state(current_durability)
	net_balance = balance
	if second != 0:
		coop_carry.start_pair(new_carrier, second)


# --- Внутреннее ----------------------------------------------------------------

func _simulate_on_host(delta: float) -> void:
	# Удар = резкая смена скорости за кадр; гравитация за кадр даёт ~0.16 м/с и порог не проходит.
	var impact := (linear_velocity - _prev_velocity).length()
	_prev_velocity = linear_velocity
	durability_component.apply_impact(impact)
	if impact > 0.0:
		_damage_colliding_bodies(impact)

	if global_position.y < config.kill_height and not durability.is_broken():
		durability_component.destroy()

	if rules.state == CarryRules.State.THROWN:
		if _try_catch():
			return
		if linear_velocity.length() < config.settle_speed:
			_settle_elapsed += delta
			if _settle_elapsed >= config.settle_time:
				rules.settle()
				_broadcast(CarryEvent.SETTLED)
		else:
			_settle_elapsed = 0.0

	net_transform = global_transform


## Удар по объекту с прочностью, которого алмаз касается в этот кадр (T-32: «кто бьёт по ящику»).
func _damage_colliding_bodies(impact: float) -> void:
	_damage_bodies(impact, get_colliding_bodies())


## Повредить каждый из `bodies`, у которого есть DurabilityComponent (кроме своего).
## Вынесено отдельно для юнит-теста без физики.
func _damage_bodies(impact: float, bodies: Array) -> void:
	for body: Node in bodies:
		var durability := DurabilityComponent.of(body)
		if durability != null and durability != durability_component:
			durability.apply_impact(impact)


func _try_catch() -> bool:
	var thrower := rules.thrower_id
	for player in _players():
		var peer := player.get_multiplayer_authority()
		var distance := player.get_hold_transform().origin.distance_to(global_position)
		if rules.try_catch(peer, distance):
			_broadcast(CarryEvent.CAUGHT, peer, thrower)
			return true
	return false


func _follow_carriers() -> void:
	if second_carrier_id != 0:
		var first := _find_player(carrier_id)
		var second := _find_player(second_carrier_id)
		if first != null and second != null:
			global_transform = _mid_hold_transform(first, second)
			net_transform = global_transform
			return
	_follow_carrier()


func _follow_carrier() -> void:
	var carrier := _find_player(carrier_id)
	if carrier == null:
		return
	global_transform = carrier.get_hold_transform()
	net_transform = global_transform


## Точка между руками двух носильщиков с наклоном по крену (DIA-50, T-43).
func _mid_hold_transform(first: Player, second: Player) -> Transform3D:
	var a := first.get_hold_transform()
	var b := second.get_hold_transform()
	var midpoint := (a.origin + b.origin) * 0.5
	var result := Transform3D(a.basis, midpoint)
	var tilt := coop_carry.tilt_degrees()
	if tilt > 0.0:
		var lean := coop_carry.balance()
		var axis := Vector3(lean.y, 0.0, -lean.x)
		if axis.length_squared() > 0.0001:
			result.basis = result.basis.rotated(axis.normalized(), deg_to_rad(tilt))
	return result


## Форма столкновений — выпуклая оболочка модели: гранёный камень, в отличие от
## цилиндра-заглушки, не катится по полу колесом.
func _use_model_collision() -> void:
	var shape_node := get_node_or_null("CollisionShape3D") as CollisionShape3D
	var meshes := find_children("*", "MeshInstance3D", true, false)
	if shape_node == null or meshes.is_empty():
		return
	var mesh := (meshes[0] as MeshInstance3D).mesh
	if mesh:
		shape_node.shape = mesh.create_convex_shape(true, true)


func _apply_physics_mode() -> void:
	var carried := is_carried()
	collision_layer = 0 if carried else LAYER_DIAMOND
	collision_mask = 0 if carried else MASK_WORLD
	var should_freeze := carried or not is_host()
	if freeze != should_freeze:
		freeze = should_freeze
		_prev_velocity = linear_velocity


func _set_velocity(velocity: Vector3) -> void:
	linear_velocity = velocity
	angular_velocity = Vector3.ZERO
	_prev_velocity = velocity
	sleeping = false


func _on_peer_connected(peer_id: int) -> void:
	if is_host():
		_apply_full_state.rpc_id(peer_id, carrier_id, durability_value, second_carrier_id, net_balance)


func _on_peer_disconnected(peer_id: int) -> void:
	if not is_host():
		return
	var was_carrier := rules.is_carried_by(peer_id)
	rules.release_peer(peer_id)
	net_balance = Vector2.ZERO
	if was_carrier:
		_broadcast(CarryEvent.PUT_DOWN, peer_id)


func _sender_id() -> int:
	var sender := multiplayer.get_remote_sender_id()
	return sender if sender != 0 else multiplayer.get_unique_id()


func _players() -> Array[Player]:
	var result: Array[Player] = []
	for node in get_tree().get_nodes_in_group("players"):
		if node is Player:
			result.append(node)
	return result


func _find_player(peer_id: int) -> Player:
	for player in _players():
		if player.get_multiplayer_authority() == peer_id:
			return player
	return null


func _find_partner(peer_id: int) -> Player:
	for player in _players():
		if player.get_multiplayer_authority() != peer_id:
			return player
	return null
