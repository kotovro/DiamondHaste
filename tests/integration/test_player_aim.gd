extends GdUnitTestSuite
## Прицел и траектория броска целиком (DIA-60, card.md К1…К7; plan.md, «Тесты» → test_player_aim).
##
## Прицел — то же действие персонажа, что и «положить»: удержание F с алмазом начинает
## удерживаемое действие &"throw" (ActionState.release()/is_held()), у владельца видна линия
## предсказания (узел Aim, PlayerAim), отпускание бросает алмаз по этой линии через
## существующий Diamond.request_throw. Смена наклона вида меняет дугу, стена слоя world
## обрывает линию, потеря алмаза и блок управления снимают прицел без броска, а признак
## прицела у напарника идёт событием Player._apply_aim (decision-03 = B).
##
## Локальный пир (id 1) — хост; персонаж «2» стоит рядом как напарник. Сеть не поднимается:
## доставку пакета проверить нечем, поэтому обработчик события зовётся напрямую, а
## объявленный режим RPC сторожит отдельный тест (и test_net_replication_config).
##
## Пол теста — на слое players (2), а не world (1): он держит персонажа, но не обрывает
## линию. Иначе К4 («вниз — ниже») мерил бы пол: и горизонтальный, и наклонённый вниз луч
## обрывались бы о пол в точке y = 0, и последняя точка обеих линий совпадала бы. Обрыв
## о слой world проверяется отдельной стеной (К5), как и требует план.
##
## PlayerAim, AimRules, ThrowPath, Player.aim_direction()/is_aiming() и Player._apply_aim
## ещё не реализованы: тест написан до кода и красный по понятной причине («нет узла Aim»,
## «нет метода», «нет RPC»), не ломая разбор проекта.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const DIAMOND_SCENE := preload("res://scenes/props/diamond.tscn")
const ACTION_STATE_PATH := "res://scripts/player/action_state.gd"
const ACTION_CONFIG_PATH := "res://data/action_config.tres"

## Слой мира: его видит луч прицела (plan.md, «Узел PlayerAim»), T-09.
const WORLD_LAYER := 1
## Слой персонажей: пол теста держит персонажа, но линии не мешает.
const PLAYER_LAYER := 2

## Допуск «первая точка линии — у точки хвата», м.
const GRIP_TOLERANCE := 0.05
## Допуск начальной скорости броска из плана (К3), м/с.
const SPEED_TOLERANCE := 0.05
## Допуск К2 на участке до 8 м (план: «расхождение ≤ 0,25 м»), м.
const PATH_TOLERANCE := 0.25
## Допуск «линия кончилась у поверхности стены», м (К5).
const WALL_TOLERANCE := 0.15
## Удержание F в К3: сила от времени не зависит, держим долго, с.
const LONG_HOLD_SECONDS := 2.0
## Порог «поза изменилась», рад (как в test_player_animator_pose.gd).
const POSE_EPSILON := 0.01

var host_player: Player
var partner: Player
var diamond: Diamond
var diamond_signals: SignalLog
var action_signals: SignalLog


func before_test() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	add_child(auto_free(_make_test_floor(60.0)))
	host_player = _spawn_player(1, Vector3.ZERO)
	partner = _spawn_player(2, Vector3(1.5, 0.0, 0.0))
	diamond = auto_free(DIAMOND_SCENE.instantiate()) as Diamond
	diamond.position = Vector3(0.0, 0.25, -0.75)
	add_child(diamond)
	host_player.carry.bind_diamond(diamond)
	partner.carry.bind_diamond(diamond)
	# Точка сборки, как в игре (`Main._on_player_ready`): алмаз приходит в PlayerAim явным
	# bind_diamond, а не поиском по группе. Без этой строки линия в тестах держалась бы на
	# запасном пути, и контракт `PlayerAim.bind_diamond` оставался бы непроверенным.
	_bind_aim(host_player, diamond)
	_bind_aim(partner, diamond)
	diamond_signals = SignalLog.watch(diamond)
	var actions := host_player.get_node_or_null("Actions")
	action_signals = SignalLog.watch(actions) if actions != null else null
	await TestWorld.physics_frames(self, 10)


func after_test() -> void:
	Input.action_release("throw_diamond")
	for action: String in ["move_forward", "move_back", "move_left", "move_right", "jump"]:
		Input.action_release(action)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# --- К1: прицел начинается с алмазом и не начинается без него -------------------


func test_aim_starts_on_hold_and_line_starts_at_grip() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	assert_str(String(actions.call(&"current"))) \
		.override_failure_message("К1: удержание F с алмазом начинает действие «throw»") \
		.is_equal("throw")
	assert_bool(_is_aiming(host_player)) \
		.override_failure_message("К1: Player.is_aiming() у владельца идёт из снимка своей машины действий") \
		.is_true()
	var aim := _require_aim(host_player)
	if aim == null:
		return
	assert_bool(aim.visible) \
		.override_failure_message("К1: узел Aim (PlayerAim) виден у владельца во время прицела") \
		.is_true()
	assert_bool(_aim_showing(aim)) \
		.override_failure_message("К1: PlayerAim.is_showing() — линия показывается") \
		.is_true()
	var path: Variant = _aim_path(aim)
	if path == null:
		return
	var points := _points(path)
	assert_int(points.size()) \
		.override_failure_message("К1: у линии не меньше двух точек (plan.md, «Тесты»)") \
		.is_greater_equal(2)
	if points.is_empty():
		return
	assert_vector(points[0]) \
		.override_failure_message("К1: первая точка линии — точка хвата, а не начало координат") \
		.is_equal_approx(host_player.get_hold_transform().origin, Vector3.ONE * GRIP_TOLERANCE)
	assert_float(points[points.size() - 1].distance_to(points[0])) \
		.override_failure_message("К1: линия уходит вперёд от рук, а не стоит точкой") \
		.is_greater(1.0)
	_release_throw()
	await TestWorld.physics_frames(self, 2)
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("К3: отпускание F бросает алмаз — событие хоста одно") \
		.is_equal(1)


func test_aim_does_not_start_without_diamond() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("К6/К7: без алмаза удержание F не начинает прицел") \
		.is_false()
	assert_bool(_is_aiming(host_player)) \
		.override_failure_message("К6: без алмаза прицела нет") \
		.is_false()
	var aim := _require_aim(host_player)
	if aim != null:
		assert_bool(aim.visible) \
			.override_failure_message("К6: без алмаза линии нет") \
			.is_false()
	_release_throw()
	await TestWorld.physics_frames(self, 2)
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("К7: отпускание F без прицела ничего не бросает") \
		.is_equal(0)


func test_aim_does_not_start_in_coop_carry() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _make_coop_pair()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("К7/DIA-50: вдвоём не бросают — прицел не начинается") \
		.is_false()
	assert_bool(_is_aiming(host_player)).is_false()
	var aim := _require_aim(host_player)
	if aim != null:
		assert_bool(aim.visible) \
			.override_failure_message("К7: вдвоём линии прицела нет") \
			.is_false()
	_release_throw()
	await TestWorld.physics_frames(self, 2)
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("К7/DIA-50: бросок вдвоём отклонён") \
		.is_equal(0)


# --- К3: отпускание бросает, сила от времени удержания не зависит ----------------


func test_release_throws_once_with_configured_speed() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, _frames(LONG_HOLD_SECONDS))
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("К3: всё время удержания действие «throw» активно (машина не завершила его таймером)") \
		.is_true()
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("К3: пока F удерживается, броска нет") \
		.is_equal(0)
	var direction := _aim_direction(host_player)
	_release_throw()
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("К3: отпускание F бросает алмаз — ровно одно событие Diamond.thrown") \
		.is_equal(1)
	assert_array(diamond_signals.args("thrown")).is_equal([1])
	var expected := direction * diamond.config.throw_speed + Vector3.UP * diamond.config.throw_lift
	assert_vector(diamond.linear_velocity) \
		.override_failure_message("К3: начальная скорость = направление * throw_speed + UP * throw_lift") \
		.is_equal_approx(expected, Vector3.ONE * SPEED_TOLERANCE)
	assert_int(diamond.carrier_id) \
		.override_failure_message("К3: брошенный алмаз больше ни у кого в руках") \
		.is_equal(0)


func test_throw_speed_does_not_depend_on_hold_time() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	# Первый бросок — короткое удержание.
	_press_throw()
	await TestWorld.physics_frames(self, 4)
	var short_direction := _aim_direction(host_player)
	_release_throw()
	var short_velocity := diamond.linear_velocity
	var expected := short_direction * diamond.config.throw_speed + Vector3.UP * diamond.config.throw_lift
	assert_vector(short_velocity) \
		.override_failure_message("К3: скорость короткого броска = направление * throw_speed + UP * throw_lift") \
		.is_equal_approx(expected, Vector3.ONE * SPEED_TOLERANCE)
	await TestWorld.physics_frames(self, 30)
	# Алмаз улетел и лежит брошенным: вернуть его на старт может только хост.
	diamond.reset_to_start()
	await TestWorld.physics_frames(self, 2)
	host_player.carry.pick_up()
	await TestWorld.physics_frames(self, 3)
	assert_int(diamond.carrier_id) \
		.override_failure_message("подготовка: алмаз снова в руках персонажа «1»") \
		.is_equal(1)
	# Второй бросок — долгое удержание.
	_press_throw()
	await TestWorld.physics_frames(self, _frames(LONG_HOLD_SECONDS))
	var long_direction := _aim_direction(host_player)
	_release_throw()
	var long_velocity := diamond.linear_velocity
	assert_vector(long_velocity) \
		.override_failure_message("К3: сила не зависит от времени удержания — 2 с дают ту же скорость") \
		.is_equal_approx(short_velocity, Vector3.ONE * SPEED_TOLERANCE)
	assert_vector(long_velocity) \
		.override_failure_message("К3: скорость долгого броска = направление * throw_speed + UP * throw_lift") \
		.is_equal_approx(long_direction * diamond.config.throw_speed + Vector3.UP * diamond.config.throw_lift,
			Vector3.ONE * SPEED_TOLERANCE)
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("К3: на два отпускания — два броска, ни одного лишнего") \
		.is_equal(2)


# --- К4: наклон вида меняет высоту и дальность ----------------------------------


func test_view_pitch_changes_line_height_and_reach() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var aim := _require_aim(host_player)
	if aim == null:
		return
	await _pick_up()
	# Горизонтальный вид — опора для сравнения.
	_set_pitch(host_player, 0.0)
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	var horizontal: Variant = _aim_path(aim)
	if horizontal == null:
		return
	var horizontal_points := _points(horizontal)
	assert_int(horizontal_points.size()) \
		.override_failure_message("К4: линия должна быть из ≥2 точек — иначе высоту и дальность конца сравнивать не на чем") \
		.is_greater_equal(2)
	if horizontal_points.size() < 2:
		return
	var grip: Vector3 = horizontal_points[0]
	var horizontal_end: Vector3 = horizontal_points[horizontal_points.size() - 1]
	var horizontal_reach := _flat_distance(grip, horizontal_end)

	# Вид вверх: дуга выше, конец линии дальше.
	_set_pitch(host_player, deg_to_rad(25.0))
	await TestWorld.physics_frames(self, 3)
	var up: Variant = _aim_path(aim)
	if up == null:
		return
	var up_points := _points(up)
	assert_int(up_points.size()) \
		.override_failure_message("К4: линия при взгляде вверх пуста — высоту и дальность конца сравнивать не на чем") \
		.is_greater_equal(2)
	if up_points.size() < 2:
		return
	var up_end: Vector3 = up_points[up_points.size() - 1]
	assert_float(up_end.y) \
		.override_failure_message("К4: наклон вида вверх поднимает конец линии (%.2f м против %.2f м)" \
			% [up_end.y, horizontal_end.y]) \
		.is_greater(horizontal_end.y + 0.1)
	assert_float(_flat_distance(grip, up_end)) \
		.override_failure_message("К4: наклон вида вверх уводит конец линии дальше (%.2f м против %.2f м)" \
			% [_flat_distance(grip, up_end), horizontal_reach]) \
		.is_greater(horizontal_reach + 0.2)

	# Вид вниз: дуга ниже, конец линии ближе.
	_set_pitch(host_player, deg_to_rad(-60.0))
	await TestWorld.physics_frames(self, 3)
	var down: Variant = _aim_path(aim)
	if down == null:
		return
	var down_points := _points(down)
	assert_int(down_points.size()) \
		.override_failure_message("К4: линия при взгляде вниз пуста — высоту и дальность конца сравнивать не на чем") \
		.is_greater_equal(2)
	if down_points.size() < 2:
		return
	var down_end: Vector3 = down_points[down_points.size() - 1]
	assert_float(down_end.y) \
		.override_failure_message("К4: наклон вида вниз опускает конец линии (%.2f м против %.2f м)" \
			% [down_end.y, horizontal_end.y]) \
		.is_less(horizontal_end.y - 0.1)
	assert_float(_flat_distance(grip, down_end)) \
		.override_failure_message("К4: наклон вида вниз делает конец линии ближе (%.2f м против %.2f м)" \
			% [_flat_distance(grip, down_end), horizontal_reach]) \
		.is_less(horizontal_reach - 0.2)


# --- К2: линия совпадает с фактическим полётом ----------------------------------


func test_line_matches_flight() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var aim := _require_aim(host_player)
	if aim == null:
		return
	await _pick_up()
	# Наклон вверх, чтобы линия шла на всю длину (8 м), а не обрывалась о пол.
	_set_pitch(host_player, deg_to_rad(20.0))
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	var path: Variant = _aim_path(aim)
	if path == null:
		return
	var points := _points(path)
	var times := _times(path)
	if points.size() < 2 or times.size() != points.size():
		assert_int(times.size()) \
			.override_failure_message("К2: у точек и времён одинаковая длина (ThrowPath)") \
			.is_equal(points.size())
		return
	var line_length := _line_length(aim)
	var start: Vector3 = points[0]
	assert_float(start.distance_to(points[points.size() - 1])) \
		.override_failure_message("К2: линия идёт на большую часть line_length (%.1f м) — сравнивать есть что" % line_length) \
		.is_greater_equal(line_length * 0.5)

	# Отпускаем и записываем фактический полёт по кадрам физики.
	_release_throw()
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var last_time := float(times[times.size() - 1])
	var samples: Array = []
	for index in 200:
		await get_tree().physics_frame
		samples.append({"t": float(index + 1) * dt, "p": diamond.global_position})
		if float(index + 1) * dt >= last_time:
			break

	var compared := 0
	var worst := 0.0
	for index in points.size():
		var moment := float(times[index])
		if moment < dt * 0.5:
			continue
		if start.distance_to(points[index]) > line_length + 0.01:
			continue
		var actual: Variant = _sample_at(samples, moment)
		if actual == null:
			continue
		worst = maxf(worst, (actual as Vector3).distance_to(points[index]))
		compared += 1
	assert_int(compared) \
		.override_failure_message("К2: с полётом сравнено хотя бы 5 точек линии") \
		.is_greater_equal(5)
	assert_float(worst) \
		.override_failure_message("К2: точки линии расходятся с положениями алмаза не больше %.2f м на участке %.1f м (худшее расхождение %.2f м)" \
			% [PATH_TOLERANCE, line_length, worst]) \
		.is_less_equal(PATH_TOLERANCE)


# --- К5: линия обрывается на первом препятствии слоя world ----------------------


func test_line_stops_at_wall() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var aim := _require_aim(host_player)
	if aim == null:
		return
	await _pick_up()
	_set_pitch(host_player, 0.0)
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	var open_path: Variant = _aim_path(aim)
	if open_path == null:
		return
	var open_points := _points(open_path)
	assert_int(open_points.size()) \
		.override_failure_message("К5: линия без стены пуста — сравнивать длину до стены и без неё не на чем") \
		.is_greater_equal(2)
	if open_points.size() < 2:
		return
	var grip: Vector3 = open_points[0]
	var open_end: Vector3 = open_points[open_points.size() - 1]
	var forward := _aim_direction(host_player)
	forward.y = 0.0
	assert_float(forward.length()) \
		.override_failure_message("подготовка: у направления броска есть горизонталь") \
		.is_greater(0.1)
	forward = forward.normalized()

	# Стена слоя world в 3 м: луч прицела обязан в неё попасть.
	var face := grip + forward * 3.0
	_add_wall(face, forward)
	await TestWorld.physics_frames(self, 3)
	var walled_path: Variant = _aim_path(aim)
	if walled_path == null:
		return
	var walled_points := _points(walled_path)
	assert_int(walled_points.size()) \
		.override_failure_message("К5: линия со стеной пуста — обрыв о поверхность стены не проверить") \
		.is_greater_equal(2)
	if walled_points.size() < 2:
		return
	var walled_end: Vector3 = walled_points[walled_points.size() - 1]
	assert_float(absf((walled_end - face).dot(forward))) \
		.override_failure_message("К5: последняя точка линии — у поверхности стены (допуск %.2f м): %s против %s" \
			% [WALL_TOLERANCE, walled_end, face]) \
		.is_less_equal(WALL_TOLERANCE)
	for index in walled_points.size():
		assert_float((walled_points[index] - face).dot(forward)) \
			.override_failure_message("К5: точки за стеной нет (точка %d: %s)" % [index, walled_points[index]]) \
			.is_less_equal(WALL_TOLERANCE)
	assert_float(open_end.distance_to(grip)) \
		.override_failure_message("К5: без стены линия длиннее (%.2f м против %.2f м)" \
			% [open_end.distance_to(grip), walled_end.distance_to(grip)]) \
		.is_greater(walled_end.distance_to(grip) + 1.0)


# --- К6: потеря алмаза и блок управления снимают прицел без броска --------------


func test_lost_item_cancels_aim_without_throw() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var aim := _require_aim(host_player)
	if aim == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	assert_str(String(actions.call(&"current"))) \
		.override_failure_message("подготовка: прицел идёт") \
		.is_equal("throw")
	# Напарник забирает алмаз событием хоста: передача (Q) отдаёт carrier 1 → 2.
	diamond.request_pass()
	await TestWorld.physics_frames(self, 3)
	assert_int(diamond.carrier_id) \
		.override_failure_message("подготовка: алмаз у напарника") \
		.is_equal(2)
	var reason := _cancel_reason("LOST_ITEM")
	if reason >= 0:
		assert_array(action_signals.args("action_cancelled")) \
			.override_failure_message("К6: потеря алмаза снимает прицел с причиной LOST_ITEM") \
			.is_equal([&"throw", reason])
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("К6: после потери алмаза прицел снят") \
		.is_false()
	assert_bool(_is_aiming(host_player)).is_false()
	assert_bool(aim.visible) \
		.override_failure_message("К6: линия прицела скрыта вместе с прицелом") \
		.is_false()
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("К6: потеря алмаза — не бросок") \
		.is_equal(0)
	_release_throw()
	await TestWorld.physics_frames(self, 2)
	assert_int(diamond_signals.count("thrown")).is_equal(0)


func test_controls_lock_cancels_aim() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var aim := _require_aim(host_player)
	if aim == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	assert_str(String(actions.call(&"current"))) \
		.override_failure_message("подготовка: прицел идёт") \
		.is_equal("throw")
	host_player.set_controls_locked(true)
	await TestWorld.physics_frames(self, 3)
	var reason := _cancel_reason("LOCKED")
	if reason >= 0:
		assert_array(action_signals.args("action_cancelled")) \
			.override_failure_message("К6/T-20: тревога снимает прицел с причиной LOCKED") \
			.is_equal([&"throw", reason])
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("К6: при блоке управления прицел снят") \
		.is_false()
	assert_bool(aim.visible) \
		.override_failure_message("К6: линия скрыта") \
		.is_false()
	host_player.set_controls_locked(false)
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("К6: срыв по тревоге — не бросок") \
		.is_equal(0)


func test_aim_does_not_start_when_controls_locked() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	host_player.set_controls_locked(true)
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("К6: при заблокированном управлении прицел не начинается") \
		.is_false()
	assert_bool(_is_aiming(host_player)).is_false()
	var aim := _require_aim(host_player)
	if aim != null:
		assert_bool(aim.visible) \
			.override_failure_message("К6: при заблокированном управлении линии нет") \
			.is_false()
	host_player.set_controls_locked(false)
	_release_throw()
	await TestWorld.physics_frames(self, 2)
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("К6: отпускание после блокировки ничего не бросает") \
		.is_equal(0)


# --- К7: отпускание без прицела и ввод во время «положить» ----------------------


func test_release_without_aim_does_nothing() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	var changes := action_signals.count("action_changed")
	_release_throw()
	await TestWorld.physics_frames(self, 3)
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("К7: отпускание F без прицела не трогает машину действий") \
		.is_false()
	assert_int(action_signals.count("action_changed")) \
		.override_failure_message("К7: отпускание без прицела не меняет снимок действия") \
		.is_equal(changes)
	assert_int(action_signals.count("action_cancelled")) \
		.override_failure_message("К7: отпускание без прицела никого не отменяет") \
		.is_equal(0)
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("К7: отпускание без прицела не бросает алмаз") \
		.is_equal(0)
	assert_int(diamond.carrier_id) \
		.override_failure_message("К7: алмаз остался в руках") \
		.is_equal(1)


func test_throw_press_is_ignored_while_putting_down() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	_push_action("interact")
	await TestWorld.physics_frames(self, 2)
	assert_str(String(actions.call(&"current"))) \
		.override_failure_message("подготовка: идёт «положить»") \
		.is_equal("put_down")
	_press_throw()
	await TestWorld.physics_frames(self, 2)
	assert_str(String(actions.call(&"current"))) \
		.override_failure_message("К7: F во время «положить» не начинает прицел") \
		.is_equal("put_down")
	var aim := _require_aim(host_player)
	if aim != null:
		assert_bool(aim.visible) \
			.override_failure_message("К7: во время «положить» линии прицела нет") \
			.is_false()
	await TestWorld.physics_frames(self, _frames_for_put_down() + 8)
	assert_int(diamond_signals.count("put_down")) \
		.override_failure_message("К7: «положить» доходит до конца, ввод F его не срывает") \
		.is_equal(1)
	assert_str(String(actions.call(&"current"))) \
		.override_failure_message("К7: нажатие F не копится в очередь — после укладки прицел сам не начался") \
		.is_equal("")
	_release_throw()
	await TestWorld.physics_frames(self, 3)
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("К7: отпускание F после укладки не бросает (алмаз уже на полу)") \
		.is_equal(0)


func test_throw_release_does_not_break_putting_down() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	_push_action("interact")
	await TestWorld.physics_frames(self, 2)
	assert_str(String(actions.call(&"current"))) \
		.override_failure_message("подготовка: идёт «положить»") \
		.is_equal("put_down")
	_press_throw()
	await TestWorld.physics_frames(self, 2)
	_release_throw()
	await TestWorld.physics_frames(self, 2)
	assert_str(String(actions.call(&"current"))) \
		.override_failure_message("К7: отпускание F не рвёт чужое действие — «положить» продолжается") \
		.is_equal("put_down")
	assert_int(action_signals.count("action_cancelled")) \
		.override_failure_message("К7: отпускание F во время «положить» никого не отменяет") \
		.is_equal(0)
	await TestWorld.physics_frames(self, _frames_for_put_down() + 8)
	assert_int(diamond_signals.count("put_down")) \
		.override_failure_message("К7: «положить» доигрывает до конца") \
		.is_equal(1)
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("К7: отпускание F во время «положить» не бросает") \
		.is_equal(0)


# --- Локальность линии и поворот корпуса ---------------------------------------


func test_aim_line_is_local_to_owner() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var host_aim := _require_aim(host_player)
	if host_aim == null:
		return
	var partner_aim := _require_aim(partner)
	if partner_aim == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	assert_str(String(actions.call(&"current"))) \
		.override_failure_message("подготовка: у владельца прицел идёт") \
		.is_equal("throw")
	assert_bool(host_aim.visible) \
		.override_failure_message("подготовка: у владельца линия видна") \
		.is_true()
	assert_bool(host_aim.is_physics_processing()) \
		.override_failure_message("у владельца узел Aim строит линию каждый кадр физики") \
		.is_true()
	assert_bool(partner_aim.visible) \
		.override_failure_message("К1/план: у напарника линия не рисуется — она локальна") \
		.is_false()
	assert_bool(partner_aim.is_physics_processing()) \
		.override_failure_message("у напарника узел Aim выключен и не обрабатывает кадр") \
		.is_false()
	assert_bool(_aim_showing(partner_aim)) \
		.override_failure_message("PlayerAim.is_showing() у напарника ложно: чужая линия не передаётся") \
		.is_false()
	assert_bool(_is_aiming(partner)) \
		.override_failure_message("прицел хоста не делает напарника целящимся: у него своя машина") \
		.is_false()


func test_body_turns_to_view_while_aiming() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	var target_yaw := -0.6
	_set_yaw(host_player, target_yaw)
	await TestWorld.physics_frames(self, 20)
	assert_float(absf(angle_difference(host_player.body.rotation.y, 0.0))) \
		.override_failure_message("до прицела без ввода движения корпус остаётся на месте (правило прежнее)") \
		.is_less(0.1)
	_press_throw()
	await TestWorld.physics_frames(self, _frames(0.8))
	assert_bool(_is_aiming(host_player)).is_true()
	assert_float(absf(angle_difference(host_player.body.rotation.y, target_yaw))) \
		.override_failure_message("К2/план: во время прицела корпус идёт за видом даже без ввода движения (%.2f против %.2f)" \
			% [host_player.body.rotation.y, target_yaw]) \
		.is_less(0.05)
	_release_throw()
	await TestWorld.physics_frames(self, 2)


# --- Страховка от потерянного отпускания ---------------------------------------


func test_lost_hold_cancels_aim_without_throw() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var aim := _require_aim(host_player)
	if aim == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("подготовка: прицел идёт") \
		.is_true()
	# Удержание пропало без события отпускания: окно потеряло фокус, событие не дошло.
	Input.action_release("throw_diamond")
	await TestWorld.physics_frames(self, 3)
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("страховка (decision-02 = A): потерянное удержание снимает прицел") \
		.is_false()
	assert_int(action_signals.count("action_cancelled")) \
		.override_failure_message("страховка: прицел снят отменой без эффекта") \
		.is_equal(1)
	var args := action_signals.args("action_cancelled")
	if args.size() == 2:
		assert_str(String(args[0])) \
			.override_failure_message("страховка: отменено именно действие «throw»") \
			.is_equal("throw")
		assert_int(int(args[1])) \
			.override_failure_message("страховка: причина отмены — из CancelReason") \
			.is_greater_equal(0)
	assert_int(action_signals.count("action_finished")) \
		.override_failure_message("страховка: снятие без броска не испускает finished") \
		.is_equal(0)
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("страховка: броска без нажатой клавиши не случается") \
		.is_equal(0)
	assert_bool(aim.visible).is_false()
	_release_throw()
	await TestWorld.physics_frames(self, 2)
	assert_int(diamond_signals.count("thrown")).is_equal(0)


# --- decision-03 = B: событие прицела и поза напарника --------------------------


func test_aim_event_sets_partner_state_and_pose() -> void:
	var partner_aim := _require_aim(partner)
	if partner_aim == null:
		return
	var animator := partner.get_node_or_null("Animator")
	assert_object(animator) \
		.override_failure_message("у напарника нет узла Animator (PlayerAnimator): позу прицела рисовать некому") \
		.is_not_null()
	if animator == null:
		return
	_freeze_animation(partner)
	await TestWorld.physics_frames(self, 5)
	var before := _pose_fingerprint(partner)
	assert_bool(_is_aiming(partner)) \
		.override_failure_message("до события напарник не целится") \
		.is_false()
	# Ровно то, что выполнит машина напарника, приняв событие прицела.
	if not _apply_aim(partner, true):
		return
	await TestWorld.physics_frames(self, 40)
	assert_bool(_is_aiming(partner)) \
		.override_failure_message("decision-03 = B: Player._apply_aim(true) ставит признак прицела напарнику") \
		.is_true()
	var during := _pose_fingerprint(partner)
	assert_float(_pose_delta(before, during)) \
		.override_failure_message("признак прицела поднимает позу напарника (PlayerAnimator читает player.is_aiming())") \
		.is_greater(POSE_EPSILON)
	assert_bool(partner_aim.visible) \
		.override_failure_message("напарнику приходит поза, а не линия: узел Aim остаётся скрыт") \
		.is_false()
	if not _apply_aim(partner, false):
		return
	await TestWorld.physics_frames(self, 40)
	assert_bool(_is_aiming(partner)) \
		.override_failure_message("Player._apply_aim(false) снимает признак прицела") \
		.is_false()
	var after := _pose_fingerprint(partner)
	assert_float(_pose_delta(before, after)) \
		.override_failure_message("после _apply_aim(false) поза напарника возвращается") \
		.is_less(POSE_EPSILON)


func test_owner_ignores_own_aim_event_and_flag_is_steady() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	# Прямой вызов события на машине владельца ничего не меняет: состояние — из своей машины.
	if not _apply_aim(host_player, true):
		return
	await TestWorld.physics_frames(self, 3)
	assert_bool(_is_aiming(host_player)) \
		.override_failure_message("у владельца событие не перебивает свою машину действий (authority → ранний выход)") \
		.is_false()
	assert_bool(bool(actions.call(&"is_busy"))) \
		.override_failure_message("событие на машине владельца не начинает действие") \
		.is_false()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	assert_bool(_is_aiming(host_player)).is_true()
	for index in 30:
		await get_tree().physics_frame
		assert_bool(_is_aiming(host_player)) \
			.override_failure_message("признак прицела держится всё удержание и не мигает (кадр %d)" % index) \
			.is_true()
	# Чужое (своё) событие не снимает прицел, пока удержание идёт.
	if not _apply_aim(host_player, false):
		return
	await TestWorld.physics_frames(self, 2)
	assert_bool(_is_aiming(host_player)) \
		.override_failure_message("событие не снимает прицел, которым управляет своя машина действий") \
		.is_true()
	_release_throw()
	await TestWorld.physics_frames(self, 2)
	assert_bool(_is_aiming(host_player)) \
		.override_failure_message("признак снимается один раз по отпусканию") \
		.is_false()
	assert_int(diamond_signals.count("thrown")).is_equal(1)


func test_aim_event_rpc_is_authority_reliable() -> void:
	var script := host_player.get_script() as Script
	assert_object(script) \
		.override_failure_message("у персонажа нет скрипта Player") \
		.is_not_null()
	if script == null:
		return
	assert_bool(script.has_method(&"get_rpc_config")) \
		.override_failure_message("у Script нет get_rpc_config(): сверься со справочником классов Godot 4.7") \
		.is_true()
	if not script.has_method(&"get_rpc_config"):
		return
	assert_bool(host_player.has_method(&"_apply_aim")) \
		.override_failure_message("у Player нет _apply_aim(aiming): событие прицела не объявлено (plan.md, «Событие прицела»)")\
		.is_true()
	var config: Variant = script.call(&"get_rpc_config")
	assert_bool(config is Dictionary) \
		.override_failure_message("Script.get_rpc_config() -> Dictionary (Godot 4.7)") \
		.is_true()
	if not (config is Dictionary):
		return
	var entry: Variant = (config as Dictionary).get(&"_apply_aim", null)
	assert_bool(entry is Dictionary) \
		.override_failure_message("у Player._apply_aim нет @rpc-конфигурации (plan.md, «Событие прицела»)") \
		.is_true()
	if not (entry is Dictionary):
		return
	var rpc_config: Dictionary = entry
	assert_int(int(rpc_config.get("rpc_mode", -1))) \
		.override_failure_message("режим RPC — authority: подделать чужую позу нельзя (T-04)") \
		.is_equal(MultiplayerAPI.RPC_MODE_AUTHORITY)
	assert_bool(bool(rpc_config.get("call_local", false))) \
		.override_failure_message("call_local: у себя событие выполняется локально (ранний выход в теле)") \
		.is_true()
	assert_int(int(rpc_config.get("transfer_mode", -1))) \
		.override_failure_message("доставка reliable: событие прицела не теряется") \
		.is_equal(MultiplayerPeer.TRANSFER_MODE_RELIABLE)


# --- Помощники: ввод ------------------------------------------------------------


## Нажатие F: состояние Input (страховка удержания его читает) и событие ввода.
func _press_throw() -> void:
	Input.action_press("throw_diamond")
	var event := InputEventAction.new()
	event.action = "throw_diamond"
	event.pressed = true
	get_viewport().push_input(event)


## Отпускание F: состояние Input и событие ввода.
func _release_throw() -> void:
	Input.action_release("throw_diamond")
	var event := InputEventAction.new()
	event.action = "throw_diamond"
	event.pressed = false
	get_viewport().push_input(event)


func _push_action(action_name: String) -> void:
	var event := InputEventAction.new()
	event.action = action_name
	event.pressed = true
	get_viewport().push_input(event)


# --- Помощники: сцена и ввод ----------------------------------------------------


func _spawn_player(peer_id: int, position: Vector3) -> Player:
	var player := auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = str(peer_id)
	player.position = position
	add_child(player)
	return player


## Пол, который держит персонажа, но не обрывает линию: слой players, а не world.
func _make_test_floor(size: float) -> StaticBody3D:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = PLAYER_LAYER
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size, 1.0, size)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	return floor_body


## Стена слоя world (1) с ближней гранью в face_center и нормалью forward (К5).
func _add_wall(face_center: Vector3, forward: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = WORLD_LAYER
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 0.4)
	shape.shape = box
	wall.add_child(shape)
	add_child(auto_free(wall))
	wall.global_transform = Transform3D(Basis.looking_at(forward, Vector3.UP), face_center + forward * 0.2)
	return wall


## Наклон вида в заданный угол (рад) через публичный look(); + — вид вверх.
func _set_pitch(player: Player, pitch: float) -> void:
	var sensitivity: float = player.view.rules.sensitivity()
	if sensitivity <= 0.0:
		assert_bool(false) \
			.override_failure_message("у CameraRules нулевая чувствительность: наклон вида не выставить") \
			.is_true()
		return
	player.view.look(Vector2(0.0, (player.view.pitch() - pitch) / sensitivity))
	assert_float(player.view.pitch()) \
		.override_failure_message("подготовка: наклон вида выставлен в %.1f°" % rad_to_deg(pitch)) \
		.is_equal_approx(pitch, 0.001)


## Поворот вида по yaw (рад) через публичный look().
func _set_yaw(player: Player, yaw: float) -> void:
	var sensitivity: float = player.view.rules.sensitivity()
	if sensitivity <= 0.0:
		assert_bool(false) \
			.override_failure_message("у CameraRules нулевая чувствительность: поворот вида не выставить") \
			.is_true()
		return
	player.view.look(Vector2((player.view.yaw() - yaw) / sensitivity, 0.0))
	assert_float(player.view.yaw()) \
		.override_failure_message("подготовка: yaw вида выставлен в %.2f рад" % yaw) \
		.is_equal_approx(yaw, 0.001)


func _pick_up() -> void:
	host_player.carry.pick_up()
	await TestWorld.physics_frames(self, 3)
	assert_int(diamond.carrier_id) \
		.override_failure_message("подготовка: алмаз в руках персонажа «1»") \
		.is_equal(1)


## Пара, как в test_coop_carry.gd: несёт «2», локальный пир «1» — второй носильщик.
## Прямой `partner.carry.join_carry()` в сьюте с одним пиром не сработает: отправитель
## запроса — локальный пир 1, а второй носильщик — это и есть он.
func _make_coop_pair() -> void:
	diamond.rules.state = CarryRules.State.CARRIED
	diamond.rules.carrier_id = 2
	diamond.carrier_id = 2
	await TestWorld.physics_frames(self, 2)
	diamond.request_join_carry()
	await TestWorld.physics_frames(self, 2)
	assert_int(diamond.second_carrier_id) \
		.override_failure_message("подготовка: в паре два носильщика (2 и 1)") \
		.is_equal(1)
	assert_bool(host_player.carry.is_coop()) \
		.override_failure_message("подготовка: локальный персонаж несёт вдвоём") \
		.is_true()


func _frames(seconds: float) -> int:
	return maxi(1, ceili(seconds * float(Engine.physics_ticks_per_second)))


func _frames_for_put_down() -> int:
	if not FileAccess.file_exists(ACTION_CONFIG_PATH):
		return 1
	var config := load(ACTION_CONFIG_PATH) as Resource
	if config == null:
		return 1
	return maxi(1, ceili(float(config.get(&"put_down_seconds"))
		* float(Engine.physics_ticks_per_second)))


# --- Помощники: узлы и контракты ------------------------------------------------


func _require_actions() -> Node:
	var actions := host_player.get_node_or_null("Actions")
	assert_object(actions) \
		.override_failure_message("в scenes/player/player.tscn нет узла Actions (PlayerActions): план DIA-58, «Файлы»") \
		.is_not_null()
	return actions


func _require_aim(player: Player) -> Node3D:
	var aim := player.get_node_or_null(^"Aim") as Node3D
	assert_object(aim) \
		.override_failure_message("К1: у персонажа нет узла Aim (PlayerAim): план DIA-60, «Файлы»") \
		.is_not_null()
	return aim


## `player.aim.bind_diamond(diamond)` — ровно то, что делает точка сборки
## `Main._on_player_ready()`. Запасного поиска алмаза по группе в проверяемом контракте нет:
## линия обязана работать от явного связывания (plan.md, «Узел PlayerAim»; ревью, замечание 2).
func _bind_aim(player: Player, target: Diamond) -> void:
	var aim := player.get_node_or_null(^"Aim")
	assert_object(aim) \
		.override_failure_message("К1: у персонажа нет узла Aim (PlayerAim): план DIA-60, «Файлы»") \
		.is_not_null()
	if aim == null:
		return
	assert_bool(aim.has_method(&"bind_diamond")) \
		.override_failure_message("у PlayerAim нет bind_diamond(): алмаз связывает точка сборки Main (plan.md, «Узел PlayerAim»)") \
		.is_true()
	if not aim.has_method(&"bind_diamond"):
		return
	aim.call(&"bind_diamond", target)


func _is_aiming(player: Player) -> bool:
	var present := player.has_method(&"is_aiming")
	assert_bool(present) \
		.override_failure_message("у Player нет is_aiming(): план DIA-60, «Контракты»") \
		.is_true()
	return bool(player.call(&"is_aiming")) if present else false


func _aim_direction(player: Player) -> Vector3:
	var present := player.has_method(&"aim_direction")
	assert_bool(present) \
		.override_failure_message("у Player нет aim_direction(): план DIA-60, «Контракты»") \
		.is_true()
	if not present:
		return Vector3.ZERO
	return player.call(&"aim_direction")


## Вызвать обработчик события прицела (то, что выполнит машина, приняв RPC).
func _apply_aim(player: Player, aiming: bool) -> bool:
	var present := player.has_method(&"_apply_aim")
	assert_bool(present) \
		.override_failure_message("у Player нет _apply_aim(aiming): событие прицела не объявлено (decision-03 = B)") \
		.is_true()
	if not present:
		return false
	player.call(&"_apply_aim", aiming)
	return true


func _aim_showing(aim: Node) -> bool:
	var present := aim.has_method(&"is_showing")
	assert_bool(present) \
		.override_failure_message("у PlayerAim нет is_showing(): план DIA-60, «Узел PlayerAim»") \
		.is_true()
	return bool(aim.call(&"is_showing")) if present else true


func _aim_path(aim: Node) -> Variant:
	var present := aim.has_method(&"path")
	assert_bool(present) \
		.override_failure_message("у PlayerAim нет path(): план DIA-60, «Узел PlayerAim»") \
		.is_true()
	if not present:
		return null
	var path: Variant = aim.call(&"path")
	assert_object(path) \
		.override_failure_message("PlayerAim.path() -> ThrowPath: линия ещё не построена (plan.md, «Узел PlayerAim»)") \
		.is_not_null()
	return path


func _points(path: Variant) -> PackedVector3Array:
	var value: Variant = path.get(&"points")
	assert_bool(value is PackedVector3Array) \
		.override_failure_message("у ThrowPath нет поля points: PackedVector3Array (plan.md, «ThrowPath»)") \
		.is_true()
	return value if value is PackedVector3Array else PackedVector3Array()


func _times(path: Variant) -> PackedFloat32Array:
	var value: Variant = path.get(&"times")
	assert_bool(value is PackedFloat32Array) \
		.override_failure_message("у ThrowPath нет поля times: PackedFloat32Array (plan.md, «ThrowPath»)") \
		.is_true()
	return value if value is PackedFloat32Array else PackedFloat32Array()


func _line_length(aim: Node) -> float:
	var config: Variant = aim.get(&"config")
	assert_object(config) \
		.override_failure_message("у узла Aim не назначен AimConfig (plan.md, «Узел PlayerAim»)") \
		.is_not_null()
	if config == null:
		return 0.0
	return float((config as Resource).get(&"line_length"))


func _flat_distance(first: Vector3, second: Vector3) -> float:
	return Vector2(first.x - second.x, first.z - second.z).length()


## Положение алмаза в момент seconds по записям кадров (линейная интерполяция).
func _sample_at(samples: Array, seconds: float) -> Variant:
	if samples.is_empty():
		return null
	if seconds <= float(samples[0]["t"]):
		return samples[0]["p"]
	for index in range(1, samples.size()):
		var previous: Dictionary = samples[index - 1]
		var current: Dictionary = samples[index]
		var from_time := float(previous["t"])
		var to_time := float(current["t"])
		if seconds <= to_time:
			var span := maxf(to_time - from_time, 0.000001)
			var weight := clampf((seconds - from_time) / span, 0.0, 1.0)
			return (previous["p"] as Vector3).lerp(current["p"] as Vector3, weight)
	return samples[samples.size() - 1]["p"]


func _cancel_reason(name: String) -> int:
	var state_script := _load_script(ACTION_STATE_PATH)
	if state_script == null:
		assert_bool(false) \
			.override_failure_message("нет %s: enum CancelReason" % ACTION_STATE_PATH) \
			.is_true()
		return -1
	var constants: Dictionary = state_script.get_script_constant_map()
	var reasons: Variant = constants.get("CancelReason", null)
	if not (reasons is Dictionary):
		assert_bool(false) \
			.override_failure_message("у ActionState нет enum CancelReason (plan.md)") \
			.is_true()
		return -1
	var reason: Variant = (reasons as Dictionary).get(name, null)
	assert_bool(reason != null) \
		.override_failure_message("в CancelReason нет %s" % name) \
		.is_true()
	return int(reason) if reason != null else -1


func _load_script(path: String) -> GDScript:
	if not FileAccess.file_exists(path):
		return null
	return load(path) as GDScript


# --- Помощники: поза ------------------------------------------------------------


func _freeze_animation(player: Player) -> void:
	var animation := player.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if animation != null:
		animation.speed_scale = 0.0


## Отпечаток позы: Body/Pose и повороты всех костей скелета (как в test_player_animator_pose).
func _pose_fingerprint(player: Player) -> Array:
	var values: Array = [player.pose.transform]
	var skeleton := _find_skeleton(player)
	if skeleton == null:
		return values
	for index in skeleton.get_bone_count():
		values.append(skeleton.get_bone_pose_rotation(index))
	return values


func _pose_delta(first: Array, second: Array) -> float:
	var result := 0.0
	var first_pose := first[0] as Transform3D
	var second_pose := second[0] as Transform3D
	result = maxf(result, first_pose.origin.distance_to(second_pose.origin))
	result = maxf(result, first_pose.basis.get_rotation_quaternion()
		.angle_to(second_pose.basis.get_rotation_quaternion()))
	for index in range(1, mini(first.size(), second.size())):
		result = maxf(result, (first[index] as Quaternion).angle_to(second[index] as Quaternion))
	return result


func _find_skeleton(node: Node) -> Skeleton3D:
	for child: Node in node.find_children("*", "Skeleton3D", true, false):
		return child as Skeleton3D
	return null
