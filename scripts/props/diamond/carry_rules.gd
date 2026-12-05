class_name CarryRules
extends RefCounted
## Правила владения алмазом: кто его несёт, передача, бросок, ловля.
## Исполняется только на хосте; узел Diamond переводит сетевые запросы в вызовы этих правил.
## Покрыта tests/unit/test_carry_rules.gd.
##
## Расстояния передаются уже измеренными: правила не знают о сцене.

enum State { RESTING, CARRIED, THROWN }

const NOBODY := 0
## Ниже этой длины вектор направления считается вырожденным (DIA-60).
const MIN_DIRECTION_LENGTH := 0.0001

signal changed(state: State, carrier_id: int)

var state := State.RESTING
## Кто несёт алмаз (peer id) или NOBODY.
var carrier_id := NOBODY
## Второй носильщик при совместном несении (DIA-50) или NOBODY.
var second_carrier_id := NOBODY
## Кто бросил алмаз, пока он в полёте; бросивший не может его поймать.
var thrower_id := NOBODY

var pickup_radius: float
var pass_radius: float
var catch_radius: float


func _init(p_pickup_radius: float = 1.6, p_pass_radius: float = 2.5, p_catch_radius: float = 1.2) -> void:
	pickup_radius = p_pickup_radius
	pass_radius = p_pass_radius
	catch_radius = p_catch_radius


static func from_config(config: DiamondConfig) -> CarryRules:
	return CarryRules.new(config.pickup_radius, config.pass_radius, config.catch_radius)


## Держит ли этот игрок алмаз — один или в паре (DIA-50).
func is_carried_by(peer_id: int) -> bool:
	return state == State.CARRIED and peer_id != NOBODY \
		and (carrier_id == peer_id or second_carrier_id == peer_id)


## Несут вдвоём: есть второй носильщик.
func is_coop() -> bool:
	return state == State.CARRIED and second_carrier_id != NOBODY


## Второй из пары для этого игрока или NOBODY.
func other_carrier(peer_id: int) -> int:
	if not is_coop():
		return NOBODY
	if carrier_id == peer_id:
		return second_carrier_id
	if second_carrier_id == peer_id:
		return carrier_id
	return NOBODY


## Второй игрок подхватывает алмаз, который уже несёт первый (DIA-50).
func join_carry(peer_id: int, distance: float) -> bool:
	if peer_id == NOBODY or distance > pickup_radius:
		return false
	if state != State.CARRIED or second_carrier_id != NOBODY or peer_id == carrier_id:
		return false
	second_carrier_id = peer_id
	changed.emit(state, carrier_id)
	return true


## Один из пары отпускает: второй продолжает нести один (DIA-50).
func leave_coop(peer_id: int) -> bool:
	if not is_coop():
		return false
	if peer_id == carrier_id:
		carrier_id = second_carrier_id
		second_carrier_id = NOBODY
	elif peer_id == second_carrier_id:
		second_carrier_id = NOBODY
	else:
		return false
	changed.emit(state, carrier_id)
	return true


## Поднять лежащий алмаз. Брошенный может поднять любой, кроме бросившего.
func pick_up(peer_id: int, distance: float) -> bool:
	if peer_id == NOBODY or distance > pickup_radius:
		return false
	match state:
		State.CARRIED:
			return false
		State.THROWN:
			if peer_id == thrower_id:
				return false
	_set_state(State.CARRIED, peer_id, NOBODY)
	return true


func put_down(peer_id: int) -> bool:
	if not is_carried_by(peer_id):
		return false
	_set_state(State.RESTING, NOBODY, NOBODY)
	return true


func pass_to(from_id: int, to_id: int, distance: float) -> bool:
	if is_coop():
		return false
	if not is_carried_by(from_id) or to_id == NOBODY or to_id == from_id or distance > pass_radius:
		return false
	_set_state(State.CARRIED, to_id, NOBODY)
	return true


func throw(peer_id: int) -> bool:
	if is_coop():
		return false
	if not is_carried_by(peer_id):
		return false
	_set_state(State.THROWN, NOBODY, peer_id)
	return true


## Направление броска от клиента: единичный вектор с вертикалью в допустимом диапазоне
## (DIA-60, T-54). Порядок операций обязателен — по нему написаны тесты:
## 1) нечисловой или вырожденный вход → запасное направление;
## 2) нормализуем вход;
## 3) горизонталь проверяем по ПРИСЛАННОМУ направлению: после подрезки вертикали она
##    всегда ≥ 0,31, и проверка стала бы мёртвой;
## 4) вертикаль подрезаем, горизонталь пересобираем до единичной длины;
## 5) запасное — горизонталь `fallback`; вырождено и оно → Vector3.FORWARD.
func sanitize_throw_direction(direction: Vector3, fallback: Vector3,
		min_vertical: float, min_horizontal: float) -> Vector3:
	if not direction.is_finite() or direction.length() < MIN_DIRECTION_LENGTH:
		return _unit_horizontal(fallback)
	var normalized := direction.normalized()
	var horizontal := Vector2(normalized.x, normalized.z).length()
	if horizontal < min_horizontal:
		return _unit_horizontal(fallback)
	var vertical := clampf(normalized.y, min_vertical, 1.0)
	var flat := Vector2(normalized.x, normalized.z).normalized()
	var scale := sqrt(maxf(0.0, 1.0 - vertical * vertical))
	return Vector3(flat.x * scale, vertical, flat.y * scale)


## Поймать брошенный алмаз на лету.
func try_catch(peer_id: int, distance: float) -> bool:
	if state != State.THROWN or peer_id == NOBODY or peer_id == thrower_id or distance > catch_radius:
		return false
	_set_state(State.CARRIED, peer_id, NOBODY)
	return true


## Брошенный алмаз остановился.
func settle() -> void:
	if state == State.THROWN:
		_set_state(State.RESTING, NOBODY, NOBODY)


## Игрок отключился: если он держал алмаз (один или в паре), алмаз остаётся лежать.
## Отключение — не «устал»: вдвоём оба отпускают, алмаз падает там, где был (К11).
func release_peer(peer_id: int) -> void:
	if is_carried_by(peer_id):
		_set_state(State.RESTING, NOBODY, NOBODY)
	elif state == State.THROWN and thrower_id == peer_id:
		thrower_id = NOBODY


func reset() -> void:
	_set_state(State.RESTING, NOBODY, NOBODY)


## Горизонтальное запасное направление броска; вырожденное или нечисловое — Vector3.FORWARD.
func _unit_horizontal(fallback: Vector3) -> Vector3:
	if not fallback.is_finite():
		return Vector3.FORWARD
	var horizontal := Vector3(fallback.x, 0.0, fallback.z)
	if horizontal.length() < MIN_DIRECTION_LENGTH:
		return Vector3.FORWARD
	return horizontal.normalized()


func _set_state(new_state: State, new_carrier: int, new_thrower: int) -> void:
	# Вне CARRIED пары нет: второй носильщик существует только пока алмаз несут.
	var new_second := second_carrier_id if new_state == State.CARRIED else NOBODY
	var differs := new_state != state or new_carrier != carrier_id \
		or new_thrower != thrower_id or new_second != second_carrier_id
	state = new_state
	carrier_id = new_carrier
	thrower_id = new_thrower
	second_carrier_id = new_second
	if differs:
		changed.emit(state, carrier_id)
