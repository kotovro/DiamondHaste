extends GdUnitTestSuite
## Прицел и траектория броска целиком (DIA-60, card.md К1…К7; plan.md, «Тесты» → test_player_aim;
## направление броска — решение 04 владельца от 2026-12-05).
##
## Прицел — то же действие персонажа, что и «положить»: удержание F с алмазом начинает
## удерживаемое действие &"throw" (ActionState.release()/is_held()), у владельца видна линия
## предсказания (узел Aim, PlayerAim), отпускание бросает алмаз по этой линии через
## существующий Diamond.request_throw. Азимут броска — от корпуса (`facing_direction()`),
## высота — наклон вида плюс поправка AimConfig, поэтому наклон меняет высоту и дальность, а
## не сторону. Стена слоя world обрывает линию, потеря алмаза и блок управления снимают
## прицел без броска, а признак прицела у напарника идёт событием Player._apply_aim
## (decision-03 = B). Кольцо-маркер показывает точку падения, если полное предсказание до неё
## дотягивается, даже когда нарисованная линия оборвалась раньше (решение владельца).
##
## Локальный пир (id 1) — хост; персонаж «2» стоит рядом как напарник. Сеть не поднимается:
## доставку пакета проверить нечем, поэтому обработчик события зовётся напрямую, а
## объявленный режим RPC сторожит отдельный тест (и test_net_replication_config).
##
## Пол теста — на слое players (2), а не world (1): он держит персонажа, но не обрывает
## линию, поэтому К2 и К5 меряют дугу, а не пол. Исключение — К4: там пол слоя world
## добавляется явно, и «дальше» меряется точкой падения, а не концом отрезка в воздухе.
##
## Тесты — спецификация решения 04: `AimRules.throw_direction` сменил сигнатуру, у AimConfig
## появились поля поправки/границ/маркера, у PlayerAim — marker_visible()/marker_position().
## Пока этих контрактов нет в коде, тесты красные по понятной причине; на момент прогона
## реализация уже в рабочем дереве, поэтому исход — зелёный (см. отчёт шага).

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
## Допуск «маркер стоит в точке обрыва дуги», м (решение 04).
const MARKER_TOLERANCE := 0.2
## «Бросок по умолчанию уходит вперёд, а не в пол»: последняя точка не ближе, м по горизонтали.
const DEFAULT_AIM_MIN_REACH := 4.0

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
#
# Решение 04: высота броска = наклон вида + поправка +25°, поэтому при наклоне по умолчанию
# (−15°) дуга идёт вверх, а не в пол. «Дальше» здесь меряется точкой падения: в тесте
# добавлен пол слоя world, иначе конец линии в воздухе зависел бы от предела длины, а не от
# наклона. Проверка «вверх выше и дальше, вниз ниже и ближе» — контраст двух наклонов.


func test_view_pitch_changes_line_height_and_reach() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var aim := _require_aim(host_player)
	if aim == null:
		return
	await _pick_up()
	# Пол слоя world: линия обрывается о настоящую поверхность, и «дальше» — точка падения.
	add_child(auto_free(_make_ground(60.0)))
	# По умолчанию наклон −15° (data/camera_config.tres), поправка +25° → бросок вверх.
	assert_float(host_player.view.pitch()) \
		.override_failure_message("подготовка: наклон вида по умолчанию — start_pitch_deg = −15°") \
		.is_equal_approx(host_player.view.rules.start_pitch(), 0.0001)
	assert_float(host_player.view.pitch()) \
		.override_failure_message("подготовка: наклон по умолчанию смотрит вниз") \
		.is_less(0.0)
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	var default_path: Variant = _aim_path(aim)
	if default_path == null:
		return
	var default_points := _points(default_path)
	assert_int(default_points.size()) \
		.override_failure_message("К4: линия должна быть из ≥2 точек — иначе высоту и дальность сравнивать не на чем") \
		.is_greater_equal(2)
	if default_points.size() < 2:
		return
	var grip: Vector3 = default_points[0]
	var default_end: Vector3 = default_points[default_points.size() - 1]
	var default_reach := _flat_distance(grip, default_end)
	var default_peak := _peak_height(default_points)
	assert_float(_aim_direction(host_player).y) \
		.override_failure_message("К4/решение 04: смотрю вниз (−15°), а кидаю чуть вверх: поправка +25° даёт положительную вертикаль") \
		.is_greater(0.0)
	assert_float(default_reach) \
		.override_failure_message("К4: при наклоне −15° линия не обрывается о пол в первых метрах — последняя точка в %.2f м по горизонтали" \
			% default_reach) \
		.is_greater_equal(DEFAULT_AIM_MIN_REACH)

	# Вид вверх: дуга выше, точка падения дальше.
	_set_pitch(host_player, deg_to_rad(25.0))
	await TestWorld.physics_frames(self, 3)
	var up: Variant = _aim_path(aim)
	if up == null:
		return
	var up_points := _points(up)
	assert_int(up_points.size()) \
		.override_failure_message("К4: линия при взгляде вверх пуста — высоту и дальность сравнивать не на чем") \
		.is_greater_equal(2)
	if up_points.size() < 2:
		return
	var up_end: Vector3 = up_points[up_points.size() - 1]
	var up_reach := _flat_distance(grip, up_end)
	var up_peak := _peak_height(up_points)

	# Вид вниз: дуга ниже, точка падения ближе.
	_set_pitch(host_player, deg_to_rad(-60.0))
	await TestWorld.physics_frames(self, 3)
	var down: Variant = _aim_path(aim)
	if down == null:
		return
	var down_points := _points(down)
	assert_int(down_points.size()) \
		.override_failure_message("К4: линия при взгляде вниз пуста — высоту и дальность сравнивать не на чем") \
		.is_greater_equal(2)
	if down_points.size() < 2:
		return
	var down_end: Vector3 = down_points[down_points.size() - 1]
	var down_reach := _flat_distance(grip, down_end)
	var down_peak := _peak_height(down_points)

	assert_float(up_peak) \
		.override_failure_message("К4: наклон вида вверх поднимает дугу (апекс %.2f м против %.2f м по умолчанию, %.2f м вниз)" \
			% [up_peak, default_peak, down_peak]) \
		.is_greater(default_peak + 0.1)
	assert_float(default_peak) \
		.override_failure_message("К4: наклон вида вниз опускает дугу (апекс %.2f м против %.2f м по умолчанию)" \
			% [down_peak, default_peak]) \
		.is_greater(down_peak + 0.1)
	assert_float(up_reach) \
		.override_failure_message("К4: наклон вида вверх уводит точку падения дальше, чем вниз (%.2f м против %.2f м)" \
			% [up_reach, down_reach]) \
		.is_greater(down_reach + 0.5)
	_release_throw()
	await TestWorld.physics_frames(self, 2)


# --- Решение 04: азимут броска — от корпуса, высота — от вида -------------------


func test_aim_azimuth_comes_from_body_and_not_from_view_pitch() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var aim := _require_aim(host_player)
	if aim == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	_set_pitch(host_player, 0.0)
	await TestWorld.physics_frames(self, 3)
	var flat_before := _flat(_aim_direction(host_player))
	assert_float(flat_before.dot(_flat(host_player.facing_direction()))) \
		.override_failure_message("К4/решение 04: азимут броска совпадает с facing_direction() по горизонтали (dot ≈ 1)") \
		.is_greater(0.999)
	# Смена наклона вида меняет только высоту — азимут не должен поехать.
	_set_pitch(host_player, deg_to_rad(25.0))
	await TestWorld.physics_frames(self, 3)
	var direction_up := _aim_direction(host_player)
	assert_float(flat_before.dot(_flat(direction_up))) \
		.override_failure_message("смена наклона вида не меняет азимут броска (развязка решения 04)") \
		.is_greater(0.999)
	assert_float(direction_up.y) \
		.override_failure_message("смена наклона вида меняет высоту броска") \
		.is_greater(0.0)
	# Поворот вида на +90° доворачивает корпус в прицеле — линия уходит в сторону корпуса.
	_set_pitch(host_player, 0.0)
	_set_yaw(host_player, PI / 2.0)
	await TestWorld.physics_frames(self, _frames(0.8))
	assert_float(absf(angle_difference(host_player.body.rotation.y, PI / 2.0))) \
		.override_failure_message("подготовка: в прицеле корпус довернулся к виду (+90°)") \
		.is_less(0.05)
	var facing := _flat(host_player.facing_direction())
	var flat_after_yaw := _flat(_aim_direction(host_player))
	assert_float(flat_after_yaw.dot(facing)) \
		.override_failure_message("после поворота азимут броска — снова facing_direction() (dot ≈ 1)") \
		.is_greater(0.999)
	assert_float(flat_before.dot(flat_after_yaw)) \
		.override_failure_message("поворот корпуса меняет сторону, куда уходит линия (dot ≈ 0)") \
		.is_less(0.5)
	var path: Variant = _aim_path(aim)
	if path == null:
		return
	var points := _points(path)
	if points.size() < 2:
		return
	var to_end := points[points.size() - 1] - points[0]
	to_end.y = 0.0
	assert_float(to_end.normalized().dot(facing)) \
		.override_failure_message("линия уходит туда, куда повёрнут корпус, а не по оси взгляда") \
		.is_greater(0.99)
	_release_throw()
	await TestWorld.physics_frames(self, 2)


# --- Заморозка прицела правой кнопкой мыши (решение владельца 2026-12-05) -------
#
# ПКМ при идущем прицеле фиксирует направление броска и разворот корпуса: камеру можно
# вести, а дуга и точка падения остаются на месте. Отпускание ПКМ возвращает слежение,
# конец прицела снимает заморозку сам.


func test_aim_lock_freezes_direction_and_path() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var aim := _require_aim(host_player)
	if aim == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	var frozen := _aim_direction(host_player)
	var before_path: Variant = _aim_path(aim)
	if before_path == null:
		return
	var before_points := _points(before_path)
	assert_int(before_points.size()) \
		.override_failure_message("подготовка: у линии есть ≥2 точки — точку обрыва сравнивать есть с чем") \
		.is_greater_equal(2)
	_push_mouse_button(MOUSE_BUTTON_RIGHT, true)
	await TestWorld.physics_frames(self, 1)
	assert_bool(host_player.is_aim_locked()) \
		.override_failure_message("ПКМ при идущем прицеле замораживает направление броска") \
		.is_true()
	_set_yaw(host_player, deg_to_rad(40.0))
	_set_pitch(host_player, deg_to_rad(10.0))
	await TestWorld.physics_frames(self, 3)
	assert_vector(_aim_direction(host_player)) \
		.override_failure_message("при заморозке aim_direction() не меняется после поворота вида") \
		.is_equal_approx(frozen, Vector3.ONE * 0.001)
	var after_path: Variant = _aim_path(aim)
	if after_path == null:
		return
	var after_points := _points(after_path)
	assert_int(after_points.size()) \
		.override_failure_message("при заморозке path() тот же: число точек не изменилось") \
		.is_equal(before_points.size())
	if after_points.is_empty() or before_points.is_empty():
		return
	assert_vector(after_points[after_points.size() - 1]) \
		.override_failure_message("при заморозке точка обрыва линии не поехала за камерой") \
		.is_equal_approx(before_points[before_points.size() - 1], Vector3.ONE * 0.001)
	_release_aim_lock()
	_release_throw()
	await TestWorld.physics_frames(self, 2)


func test_body_stays_while_aim_locked_and_turns_after_release() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	_push_mouse_button(MOUSE_BUTTON_RIGHT, true)
	await TestWorld.physics_frames(self, 1)
	assert_bool(host_player.is_aim_locked()).is_true()
	var before_body := host_player.body.rotation.y
	_set_yaw(host_player, deg_to_rad(40.0))
	await TestWorld.physics_frames(self, _frames(0.8))
	assert_float(absf(angle_difference(host_player.body.rotation.y, before_body))) \
		.override_failure_message("пока прицел заморожен, корпус не доворачивает за камерой (%.2f против %.2f)" \
			% [host_player.body.rotation.y, before_body]) \
		.is_less(0.01)
	_release_aim_lock()
	await TestWorld.physics_frames(self, _frames(0.8))
	assert_float(absf(angle_difference(host_player.body.rotation.y, host_player.view.yaw()))) \
		.override_failure_message("после отпускания ПКМ корпус снова доворачивается к виду (%.2f против yaw %.2f)" \
			% [host_player.body.rotation.y, host_player.view.yaw()]) \
		.is_less(0.05)
	_release_throw()
	await TestWorld.physics_frames(self, 2)


func test_release_aim_lock_resumes_tracking() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	var frozen := _aim_direction(host_player)
	_push_mouse_button(MOUSE_BUTTON_RIGHT, true)
	await TestWorld.physics_frames(self, 1)
	assert_bool(host_player.is_aim_locked()).is_true()
	_set_yaw(host_player, deg_to_rad(40.0))
	await TestWorld.physics_frames(self, _frames(0.8))
	assert_float(_flat(frozen).dot(_flat(_aim_direction(host_player)))) \
		.override_failure_message("до отпускания ПКМ направление всё ещё заморожено") \
		.is_greater(0.999)
	_release_aim_lock()
	await TestWorld.physics_frames(self, _frames(0.8))
	assert_bool(host_player.is_aim_locked()) \
		.override_failure_message("отпускание ПКМ снимает заморозку") \
		.is_false()
	var resumed := _aim_direction(host_player)
	assert_float(_flat(resumed).dot(_flat(host_player.facing_direction()))) \
		.override_failure_message("после отпускания ПКМ aim_direction() снова идёт от корпуса (dot ≈ 1)") \
		.is_greater(0.999)
	assert_float(_flat(resumed).dot(_flat(frozen))) \
		.override_failure_message("после отпускания ПКМ направление ушло за новым видом") \
		.is_less(0.9)
	_release_throw()
	await TestWorld.physics_frames(self, 2)


func test_throw_uses_locked_direction() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	var frozen := _aim_direction(host_player)
	_push_mouse_button(MOUSE_BUTTON_RIGHT, true)
	await TestWorld.physics_frames(self, 1)
	assert_bool(host_player.is_aim_locked()).is_true()
	_set_yaw(host_player, deg_to_rad(40.0))
	_set_pitch(host_player, deg_to_rad(10.0))
	await TestWorld.physics_frames(self, 3)
	assert_vector(_aim_direction(host_player)) \
		.override_failure_message("подготовка: направление осталось замороженным") \
		.is_equal_approx(frozen, Vector3.ONE * 0.001)
	_release_throw()
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("К3: отпускание F бросает алмаз") \
		.is_equal(1)
	var expected := frozen * diamond.config.throw_speed + Vector3.UP * diamond.config.throw_lift
	assert_vector(diamond.linear_velocity) \
		.override_failure_message("бросок идёт по замороженному направлению, а не по новому виду") \
		.is_equal_approx(expected, Vector3.ONE * SPEED_TOLERANCE)
	await TestWorld.physics_frames(self, 2)


func test_aim_lock_clears_when_aim_ends() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	_push_mouse_button(MOUSE_BUTTON_RIGHT, true)
	await TestWorld.physics_frames(self, 1)
	assert_bool(host_player.is_aim_locked()).is_true()
	_release_throw()
	await TestWorld.physics_frames(self, 2)
	assert_bool(host_player.is_aim_locked()) \
		.override_failure_message("отпускание F (бросок) снимает заморозку") \
		.is_false()
	# Новый прицел не наследует старую заморозку.
	diamond.reset_to_start()
	await TestWorld.physics_frames(self, 2)
	host_player.carry.pick_up()
	await TestWorld.physics_frames(self, 3)
	assert_int(diamond.carrier_id) \
		.override_failure_message("подготовка: алмаз снова в руках") \
		.is_equal(1)
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	assert_bool(host_player.is_aim_locked()) \
		.override_failure_message("новый прицел начинается без заморозки") \
		.is_false()
	_release_throw()
	await TestWorld.physics_frames(self, 2)


func test_aim_lock_ignored_outside_aim() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	# Без прицела заморозка не включается.
	host_player.set_aim_lock(true)
	assert_bool(host_player.is_aim_locked()) \
		.override_failure_message("set_aim_lock(true) без прицела не включается") \
		.is_false()
	_push_mouse_button(MOUSE_BUTTON_RIGHT, true)
	await TestWorld.physics_frames(self, 1)
	assert_bool(host_player.is_aim_locked()) \
		.override_failure_message("ПКМ без прицела ничего не морозит") \
		.is_false()
	_push_mouse_button(MOUSE_BUTTON_RIGHT, false)
	await TestWorld.physics_frames(self, 1)
	# ПКМ во время «положить» не ломает действие.
	await _pick_up()
	_push_action("interact")
	await TestWorld.physics_frames(self, 2)
	assert_str(String(actions.call(&"current"))) \
		.override_failure_message("подготовка: идёт «положить»") \
		.is_equal("put_down")
	_push_mouse_button(MOUSE_BUTTON_RIGHT, true)
	await TestWorld.physics_frames(self, 2)
	assert_bool(host_player.is_aim_locked()) \
		.override_failure_message("ПКМ во время «положить» не включает заморозку") \
		.is_false()
	assert_str(String(actions.call(&"current"))) \
		.override_failure_message("ПКМ во время «положить» не срывает действие") \
		.is_equal("put_down")
	_push_mouse_button(MOUSE_BUTTON_RIGHT, false)
	await TestWorld.physics_frames(self, _frames_for_put_down() + 8)
	assert_int(diamond_signals.count("put_down")) \
		.override_failure_message("«положить» доходит до конца") \
		.is_equal(1)
	assert_int(diamond_signals.count("thrown")) \
		.override_failure_message("ПКМ во время «положить» ничего не бросает") \
		.is_equal(0)


## Замороженный прицел держит корпус совсем — даже когда игрок идёт: шаг вбок не должен
## менять только что зафиксированное направление броска. После отпускания ПКМ корпус снова
## доворачивается (в прицеле — к виду).
func test_aim_lock_holds_body_while_moving() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	_push_mouse_button(MOUSE_BUTTON_RIGHT, true)
	await TestWorld.physics_frames(self, 1)
	assert_bool(host_player.is_aim_locked()).is_true()
	var before_body := host_player.body.rotation.y
	Input.action_press("move_left")
	await TestWorld.physics_frames(self, _frames(0.5))
	assert_float(absf(angle_difference(host_player.body.rotation.y, before_body))) \
		.override_failure_message("пока прицел заморожен, корпус не доворачивает и к движению (%.2f против %.2f)" \
			% [host_player.body.rotation.y, before_body]) \
		.is_less(0.001)
	# Вид уводим, пока корпус ещё заморожен: после отпускания ПКМ ему есть куда довернуться.
	_set_yaw(host_player, deg_to_rad(40.0))
	await TestWorld.physics_frames(self, 3)
	assert_float(absf(angle_difference(host_player.body.rotation.y, before_body))) \
		.override_failure_message("поворот вида не размораживает корпус") \
		.is_less(0.001)
	_release_aim_lock()
	await TestWorld.physics_frames(self, _frames(0.8))
	assert_float(absf(angle_difference(host_player.body.rotation.y, before_body))) \
		.override_failure_message("после отпускания ПКМ корпус снова доворачивается (%.2f против %.2f)" \
			% [host_player.body.rotation.y, before_body]) \
		.is_greater(0.05)
	Input.action_release("move_left")
	_release_throw()
	await TestWorld.physics_frames(self, 2)


func test_aim_lock_clears_on_lost_item() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	_push_mouse_button(MOUSE_BUTTON_RIGHT, true)
	await TestWorld.physics_frames(self, 1)
	assert_bool(host_player.is_aim_locked()).is_true()
	diamond.request_pass()
	await TestWorld.physics_frames(self, 3)
	assert_int(diamond.carrier_id) \
		.override_failure_message("подготовка: алмаз у напарника") \
		.is_equal(2)
	assert_bool(_is_aiming(host_player)) \
		.override_failure_message("К6: потеря алмаза снимает прицел") \
		.is_false()
	assert_bool(host_player.is_aim_locked()) \
		.override_failure_message("потеря алмаза снимает и заморозку прицела") \
		.is_false()
	_release_throw()
	await TestWorld.physics_frames(self, 2)


func test_aim_lock_clears_on_controls_lock() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	_push_mouse_button(MOUSE_BUTTON_RIGHT, true)
	await TestWorld.physics_frames(self, 1)
	assert_bool(host_player.is_aim_locked()).is_true()
	host_player.set_controls_locked(true)
	await TestWorld.physics_frames(self, 3)
	assert_bool(_is_aiming(host_player)) \
		.override_failure_message("К6/T-20: блок управления снимает прицел") \
		.is_false()
	assert_bool(host_player.is_aim_locked()) \
		.override_failure_message("блок управления снимает и заморозку прицела") \
		.is_false()
	host_player.set_controls_locked(false)
	_release_throw()
	await TestWorld.physics_frames(self, 2)


# --- К2: линия совпадает с фактическим полётом ----------------------------------


func test_line_matches_flight() -> void:
	var actions := _require_actions()
	if actions == null:
		return
	var aim := _require_aim(host_player)
	if aim == null:
		return
	await _pick_up()
	# Наклон вверх, чтобы линия шла на всю свою длину, а не обрывалась о пол.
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


# --- Решение 04: кольцо-маркер в точке падения ----------------------------------


## Маркер — дочерний узел PlayerAim: при обрыве попаданием он виден и стоит в path.cut().
## После отпускания прицела (бросок) маркера нет.
func test_marker_shows_at_hit_and_hides_after_release() -> void:
	var aim := _require_aim(host_player)
	if aim == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	var forward := _flat(_aim_direction(host_player))
	assert_float(forward.length()) \
		.override_failure_message("подготовка: у направления броска есть горизонталь") \
		.is_greater(0.1)
	var open_path: Variant = _aim_path(aim)
	if open_path == null:
		return
	var open_points := _points(open_path)
	if open_points.size() < 2:
		assert_int(open_points.size()) \
			.override_failure_message("подготовка: линия из ≥2 точек — стену ставить от точки хвата") \
			.is_greater_equal(2)
		return
	_add_wall(open_points[0] + forward * 3.0, forward)
	await TestWorld.physics_frames(self, 3)
	var path: Variant = _aim_path(aim)
	if path == null:
		return
	assert_int(_path_cut_reason(path)) \
		.override_failure_message("подготовка: дуга оборвалась попаданием в стену (CutReason.HIT) — иначе маркер проверять не на чем") \
		.is_equal(ThrowPath.CutReason.HIT)
	assert_bool(_marker_visible(aim)) \
		.override_failure_message("решение 04: при обрыве попаданием кольцо-маркер виден") \
		.is_true()
	assert_vector(_marker_position(aim)) \
		.override_failure_message("маркер стоит в path.cut() (допуск %.1f м)" % MARKER_TOLERANCE) \
		.is_equal_approx(_cut_point(path), Vector3.ONE * MARKER_TOLERANCE)
	_release_throw()
	await TestWorld.physics_frames(self, 3)
	assert_bool(_marker_visible(aim)) \
		.override_failure_message("после отпускания прицела маркера нет") \
		.is_false()


## Отмена прицела потерей алмаза (LOST_ITEM) — не бросок: маркер гаснет вместе с линией.
func test_marker_hides_when_lost_item_cancels_aim() -> void:
	var aim := _require_aim(host_player)
	if aim == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	var forward := _flat(_aim_direction(host_player))
	var open_path: Variant = _aim_path(aim)
	if open_path == null:
		return
	var open_points := _points(open_path)
	if open_points.size() < 2:
		assert_int(open_points.size()) \
			.override_failure_message("подготовка: линия из ≥2 точек — стену ставить от точки хвата") \
			.is_greater_equal(2)
		return
	_add_wall(open_points[0] + forward * 3.0, forward)
	await TestWorld.physics_frames(self, 3)
	var path: Variant = _aim_path(aim)
	if path == null:
		return
	assert_int(_path_cut_reason(path)) \
		.override_failure_message("подготовка: дуга оборвалась попаданием в стену") \
		.is_equal(ThrowPath.CutReason.HIT)
	assert_bool(_marker_visible(aim)) \
		.override_failure_message("подготовка: маркер виден до отмены") \
		.is_true()
	diamond.request_pass()
	await TestWorld.physics_frames(self, 3)
	assert_int(diamond.carrier_id) \
		.override_failure_message("подготовка: алмаз у напарника") \
		.is_equal(2)
	assert_bool(_is_aiming(host_player)) \
		.override_failure_message("подготовка: прицел снят") \
		.is_false()
	assert_bool(_marker_visible(aim)) \
		.override_failure_message("после отмены прицела (LOST_ITEM) маркера нет") \
		.is_false()
	_release_throw()
	await TestWorld.physics_frames(self, 2)


## В открытом поле полного попадания нет вовсе (пол теста — не слой world): точки падения
## нет, маркера нет. Обрыв нарисованной линии по длине сам по себе маркер не отменяет —
## это проверяет test_marker_shows_landing_when_line_ends_by_length.
func test_marker_hidden_when_line_ends_by_length_in_open_field() -> void:
	var aim := _require_aim(host_player)
	if aim == null:
		return
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	var path: Variant = _aim_path(aim)
	if path == null:
		return
	assert_int(_path_cut_reason(path)) \
		.override_failure_message("подготовка: в открытом поле дуга обрывается пределом длины (CutReason.LENGTH)") \
		.is_equal(ThrowPath.CutReason.LENGTH)
	assert_bool(_marker_visible(aim)) \
		.override_failure_message("полного попадания нет — маркера нет") \
		.is_false()
	_release_throw()
	await TestWorld.physics_frames(self, 2)


## Решение владельца: кольцо — точка падения, а не причина обрыва нарисованной линии. Линия
## кончается по line_length в воздухе, а полное предсказание дотягивается до пола — маркер
## обязан стоять на полу и быть дальше конца линии. line_length здесь уменьшен копией
## конфига: при 14 м бросок +15° встречает пол раньше (≈7,6 м), и линия обрывалась бы
## попаданием, а не длиной.
func test_marker_shows_landing_when_line_ends_by_length() -> void:
	var aim := _require_aim(host_player)
	if aim == null:
		return
	var config := aim.config.duplicate() as AimConfig
	assert_object(config) \
		.override_failure_message("AimConfig дублируется: тесту нужен локальный line_length") \
		.is_not_null()
	if config == null:
		return
	config.line_length = 5.0
	aim.config = config
	# Пол слоя world: полное предсказание обязано до него дотянуться.
	add_child(auto_free(_make_ground(60.0)))
	await _pick_up()
	_set_pitch(host_player, deg_to_rad(15.0))
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	var path: Variant = _aim_path(aim)
	if path == null:
		return
	assert_int(_path_cut_reason(path)) \
		.override_failure_message("подготовка: линия оборвалась по line_length = 5 м в воздухе (CutReason.LENGTH)") \
		.is_equal(ThrowPath.CutReason.LENGTH)
	var points := _points(path)
	assert_int(points.size()) \
		.override_failure_message("подготовка: у линии есть ≥2 точки — конец линии сравнивать с маркером") \
		.is_greater_equal(2)
	if points.size() < 2:
		return
	var grip: Vector3 = points[0]
	var line_end: Vector3 = points[points.size() - 1]
	assert_bool(_marker_visible(aim)) \
		.override_failure_message("решение владельца: маркер виден, даже когда линия кончилась по длине") \
		.is_true()
	var marker := _marker_position(aim)
	assert_float(marker.y) \
		.override_failure_message("маркер стоит на полу слоя world (y ≈ 0, допуск 0,05; получено %.3f)" % marker.y) \
		.is_equal_approx(0.0, 0.05)
	assert_float(_flat_distance(grip, marker)) \
		.override_failure_message("маркер дальше конца линии по горизонтали (%.2f м против %.2f м)" \
			% [_flat_distance(grip, marker), _flat_distance(grip, line_end)]) \
		.is_greater(_flat_distance(grip, line_end))
	_release_throw()
	await TestWorld.physics_frames(self, 2)


## (б) Полного попадания нет: предсказание кончается в воздухе по времени — маркера нет.
## Пол слоя world опущен в яму глубже, чем достаёт предсказание за prediction_seconds.
func test_marker_hidden_when_full_prediction_ends_in_air() -> void:
	var aim := _require_aim(host_player)
	if aim == null:
		return
	add_child(auto_free(_make_ground(60.0, -10.0)))
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	var path: Variant = _aim_path(aim)
	if path == null:
		return
	assert_bool(_marker_visible(aim)) \
		.override_failure_message("полного попадания нет — предсказание кончается в воздухе, маркера нет") \
		.is_false()
	_release_throw()
	await TestWorld.physics_frames(self, 2)


## Кольцо лежит на поверхности попадания: на вертикальной стене его ось (локальная Y) идёт
## по нормали стены, а не вверх — иначе кольцо тонуло бы в стене.
func test_marker_orientation_follows_wall_normal() -> void:
	var aim := _require_aim(host_player)
	if aim == null:
		return
	await _pick_up()
	_set_pitch(host_player, 0.0)
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	var forward := _flat(_aim_direction(host_player))
	assert_float(forward.length()) \
		.override_failure_message("подготовка: у направления броска есть горизонталь") \
		.is_greater(0.1)
	var open_path: Variant = _aim_path(aim)
	if open_path == null:
		return
	var open_points := _points(open_path)
	if open_points.size() < 2:
		assert_int(open_points.size()) \
			.override_failure_message("подготовка: линия из ≥2 точек — стену ставить от точки хвата") \
			.is_greater_equal(2)
		return
	_add_wall(open_points[0] + forward * 3.0, forward)
	await TestWorld.physics_frames(self, 3)
	var path: Variant = _aim_path(aim)
	if path == null:
		return
	assert_int(_path_cut_reason(path)) \
		.override_failure_message("подготовка: дуга оборвалась попаданием в стену (CutReason.HIT)") \
		.is_equal(ThrowPath.CutReason.HIT)
	assert_bool(_marker_visible(aim)) \
		.override_failure_message("подготовка: кольцо в точке попадания видно") \
		.is_true()
	var axis := _marker_axis(aim)
	assert_float(absf(axis.dot(forward))) \
		.override_failure_message("кольцо развёрнуто по нормали стены: ось Y совпадает с нормалью (dot %.2f)" \
			% absf(axis.dot(forward))) \
		.is_equal_approx(1.0, 0.1)
	assert_float(absf(axis.dot(Vector3.UP))) \
		.override_failure_message("на вертикальной стене ось кольца горизонтальна, а не вертикальна") \
		.is_less(0.1)
	_release_throw()
	await TestWorld.physics_frames(self, 2)


## Случай «попадание в пол»: ось кольца вертикальна (dot с Vector3.UP ≈ 1).
func test_marker_orientation_is_vertical_on_ground() -> void:
	var aim := _require_aim(host_player)
	if aim == null:
		return
	add_child(auto_free(_make_ground(60.0)))
	await _pick_up()
	_press_throw()
	await TestWorld.physics_frames(self, 3)
	var path: Variant = _aim_path(aim)
	if path == null:
		return
	assert_bool(_marker_visible(aim)) \
		.override_failure_message("подготовка: кольцо на полу видно (попадание в мир)") \
		.is_true()
	var axis := _marker_axis(aim)
	assert_float(axis.dot(Vector3.UP)) \
		.override_failure_message("на полу ось кольца вертикальна (dot с UP %.2f)" % axis.dot(Vector3.UP)) \
		.is_equal_approx(1.0, 0.1)
	_release_throw()
	await TestWorld.physics_frames(self, 2)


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


## Правая кнопка мыши: настоящее событие ввода через viewport (действия в project.godot нет —
## владелец решил обрабатывать её событием, не InputMap).
func _push_mouse_button(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = get_viewport().get_visible_rect().size * 0.5
	get_viewport().push_input(event)


func _release_aim_lock() -> void:
	_push_mouse_button(MOUSE_BUTTON_RIGHT, false)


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


## Пол слоя world (1): линия прицела обрывается о настоящую поверхность. Нужен К4, чтобы
## «дальше» было точкой падения, а не концом отрезка в воздухе (решение 04).
func _make_ground(size: float, top_y: float = 0.0) -> StaticBody3D:
	var ground := StaticBody3D.new()
	ground.collision_layer = WORLD_LAYER
	ground.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size, 1.0, size)
	shape.shape = box
	ground.add_child(shape)
	ground.position = Vector3(0.0, top_y - 0.5, 0.0)
	return ground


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


## Точка обрыва пути (`ThrowPath.cut()`): с ней сверяется маркер (решение 04).
func _cut_point(path: Variant) -> Vector3:
	assert_bool(path.has_method(&"cut")) \
		.override_failure_message("у ThrowPath нет cut(): точку падения маркера не с чем сверить") \
		.is_true()
	if not path.has_method(&"cut"):
		return Vector3.INF
	return path.call(&"cut")


func _path_cut_reason(path: Variant) -> int:
	var value: Variant = path.get(&"cut_reason")
	assert_bool(value is int) \
		.override_failure_message("у ThrowPath нет поля cut_reason: int (plan.md, «ThrowPath»)") \
		.is_true()
	return int(value) if value is int else -1


## Признак кольца-маркера. Имена — из контракта решения 04: `marker_visible()` и
## `marker_position()`; если код назовёт иначе, тест красный, а не подогнан под код.
func _marker_visible(aim: Node) -> bool:
	var present := aim.has_method(&"marker_visible")
	assert_bool(present) \
		.override_failure_message("у PlayerAim нет marker_visible() -> bool: контракт маркера точки падения (решение 04; архитектор/программист)") \
		.is_true()
	return bool(aim.call(&"marker_visible")) if present else false


func _marker_position(aim: Node) -> Vector3:
	var present := aim.has_method(&"marker_position")
	assert_bool(present) \
		.override_failure_message("у PlayerAim нет marker_position() -> Vector3: контракт маркера точки падения (решение 04; архитектор/программист)") \
		.is_true()
	if not present:
		return Vector3.INF
	var value: Variant = aim.call(&"marker_position")
	assert_bool(value is Vector3) \
		.override_failure_message("PlayerAim.marker_position() возвращает Vector3") \
		.is_true()
	return value if value is Vector3 else Vector3.INF


## Ось кольца — локальная Y узла `LandingMarker` (решение владельца: ось = нормаль
## поверхности попадания). Узел — дочерний у PlayerAim, как и сказано в контракте кольца.
func _marker_axis(aim: Node) -> Vector3:
	var marker := aim.get_node_or_null(^"LandingMarker") as Node3D
	assert_object(marker) \
		.override_failure_message("у PlayerAim нет дочернего узла LandingMarker: ось кольца не с чем сверить (решение владельца)") \
		.is_not_null()
	if marker == null:
		return Vector3.ZERO
	return marker.global_transform.basis.y.normalized()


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


## Горизонтальная проекция направления, единичная; вырожденная — ZERO.
func _flat(direction: Vector3) -> Vector3:
	var horizontal := Vector3(direction.x, 0.0, direction.z)
	if horizontal.length() < 0.0001:
		return Vector3.ZERO
	return horizontal.normalized()


## Наибольшая высота точек дуги: «бросок выше» по решению 04 — это апекс, а не конец
## линии (конец зависит от того, что оборвало дугу).
func _peak_height(points: PackedVector3Array) -> float:
	var peak := -INF
	for point: Vector3 in points:
		peak = maxf(peak, point.y)
	return peak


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
