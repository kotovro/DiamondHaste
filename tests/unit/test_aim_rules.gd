extends GdUnitTestSuite
## Прицел и траектория броска (DIA-60, plan.md, «Контракты» → AimRules и ThrowPath;
## направление броска — решение 04 владельца от 2026-12-05).
##
## Тест написан до реализации: scripts/player/aim_rules.gd и throw_path.gd ещё не созданы,
## поэтому скрипты грузятся по пути и проверяются на существование — красный по понятной
## причине, без ошибок разбора всего проекта (тот же приём, что в test_action_state.gd).
##
## Числа здесь — не баланс: скорость, подъём, гравитация, затухание и шаг приходят
## аргументами (plan.md: AimRules не знает ни ProjectSettings, ни алмаза). Эталон модели
## зафиксирован «Тестами» плана: полушаговый Эйлер, порядок операций
## «v += g*step; v *= 1 - damp*step; p += v*step».
##
## `throw_direction` после решения 04 принимает не вектор взгляда, а горизонтальное
## направление корпуса и отдельно наклон вида: азимут больше не склеен с высотой.

const AIM_RULES_PATH := "res://scripts/player/aim_rules.gd"
const THROW_PATH_PATH := "res://scripts/player/throw_path.gd"

const STEP := 1.0 / 60.0
const GRAVITY := 9.8
const SPEED := 7.0
const LIFT := 3.0
const DAMP := 0.1
const MAX_LENGTH := 100.0
const MAX_SECONDS := 2.0
## Сорок одна точка на 2,0 с — шаг 0,05 с: [0] в нуле, при пределе 1,0 с последняя точка
## ровно на t = 1,0 с (эталон модели ниже).
const POINT_COUNT := 41
## Поправка и границы угла броска (решение 04): те же числа, что в data/aim_config.tres.
## Здесь они нужны как аргументы `AimRules.throw_direction`; связь самих чисел конфига
## проверяет tests/unit/test_aim_config.gd.
const THROW_OFFSET_DEG := 25.0
const THROW_MIN_DEG := -50.0
const THROW_MAX_DEG := 50.0

## Эталон модели для t = 1,0 с: start = ZERO, direction = (0,0,-1), speed = 7, lift = 3,
## gravity = 9,8, damp = 0,1, step = 1/60. Посчитан вручную по формуле из «Контрактов»:
## v0 = (0; 3; -7), шестьдесят полушагов Эйлера → p = (0; -1,9618; -6,6556).
## Меняется только вместе с моделью (plan.md, «Тесты»).
const REFERENCE_POINT_1S := Vector3(0.0, -1.9618, -6.6556)
## Допуск — дискретизация: одна шестидесятая при 7 м/с сдвигает точку до 0,12 м,
## а Vector3 в движке — 32-битный. Допуск в один шаг пути покрывает и вариант «конец
## чуть раньше предела», и сам предел.
const REFERENCE_TOLERANCE := Vector3(0.15, 0.15, 0.15)
## Время последней точки: предел или один шаг до него (та же дискретизация).
const TIME_TOLERANCE := STEP + 0.001


# --- throw_direction -----------------------------------------------------------


## Азимут берётся из плоского направления корпуса; вертикаль входа (`y`) не участвует:
## иначе наклон вида снова склеился бы с направлением броска (решение 04).
func test_throw_direction_takes_azimuth_from_flat_forward() -> void:
	var rules := _rules_for(&"throw_direction")
	if rules == null:
		return
	var flat := _throw_direction(rules, Vector3(2.0, 0.0, -1.0), 0.0, 0.0,
			THROW_MIN_DEG, THROW_MAX_DEG)
	assert_float(flat.x) \
		.override_failure_message("азимут броска — вдоль горизонтали flat_forward (+X)") \
		.is_greater(0.8)
	assert_float(flat.z) \
		.override_failure_message("азимут броска — вдоль горизонтали flat_forward (−Z)") \
		.is_less(-0.3)
	var with_height := _throw_direction(rules, Vector3(2.0, 9.0, -1.0), 0.0, 0.0,
			THROW_MIN_DEG, THROW_MAX_DEG)
	assert_vector(with_height) \
		.override_failure_message("вертикаль входа (y = 9) игнорируется: направление не зависит от y") \
		.is_equal_approx(flat, Vector3.ONE * 0.0001)


## Ключевая проверка решения 04: смотрю вниз (−15°), а кидаю чуть вверх (+25° поправки).
func test_throw_direction_down_view_with_offset_goes_up() -> void:
	var rules := _rules_for(&"throw_direction")
	if rules == null:
		return
	var direction := _throw_direction(rules, Vector3(0.0, 0.0, -1.0), deg_to_rad(-15.0),
			THROW_OFFSET_DEG, THROW_MIN_DEG, THROW_MAX_DEG)
	var expected_elevation := deg_to_rad(-15.0 + THROW_OFFSET_DEG)
	assert_float(direction.y) \
		.override_failure_message("наклон −15° + поправка +25° даёт подъём sin(10°) ≈ 0,174 (допуск 0,01)") \
		.is_equal_approx(sin(expected_elevation), 0.01)
	assert_float(direction.y) \
		.override_failure_message("«смотрю вниз, а кидаю чуть вверх»: вертикаль броска положительна") \
		.is_greater(0.0)
	assert_float(Vector2(direction.x, direction.z).length()) \
		.override_failure_message("горизонталь броска — cos(10°) ≈ 0,985") \
		.is_equal_approx(cos(expected_elevation), 0.01)


func test_throw_direction_zero_pitch_and_zero_offset_is_horizontal() -> void:
	var rules := _rules_for(&"throw_direction")
	if rules == null:
		return
	var direction := _throw_direction(rules, Vector3(0.0, 0.0, -1.0), 0.0, 0.0,
			THROW_MIN_DEG, THROW_MAX_DEG)
	assert_float(absf(direction.y)) \
		.override_failure_message("pitch = 0 и offset = 0 — бросок горизонтален (y ≈ 0)") \
		.is_less(0.0001)
	assert_float(Vector2(direction.x, direction.z).length()) \
		.override_failure_message("горизонтальная часть единичная") \
		.is_equal_approx(1.0, 0.0001)


func test_throw_direction_clamps_elevation_to_limits() -> void:
	var rules := _rules_for(&"throw_direction")
	if rules == null:
		return
	# Нижняя граница: вид −80° даже без поправки не опускает бросок ниже −50°.
	var below := _throw_direction(rules, Vector3.FORWARD, deg_to_rad(-80.0), 0.0,
			THROW_MIN_DEG, THROW_MAX_DEG)
	assert_float(below.y) \
		.override_failure_message("pitch = −80° упирается в нижнюю границу −50°: sin(−50°)") \
		.is_equal_approx(sin(deg_to_rad(THROW_MIN_DEG)), 0.01)
	assert_float(below.y) \
		.override_failure_message("ниже throw_pitch_min_deg бросок не уходит") \
		.is_greater_equal(sin(deg_to_rad(THROW_MIN_DEG)) - 0.0001)
	# Законный край: −70° вида + 25° поправки = −45°, внутри границ, без подрезки.
	var legal := _throw_direction(rules, Vector3.FORWARD, deg_to_rad(-70.0), THROW_OFFSET_DEG,
			THROW_MIN_DEG, THROW_MAX_DEG)
	assert_float(legal.y) \
		.override_failure_message("законный наклон −70° с поправкой −45° не ниже min_deg") \
		.is_greater_equal(sin(deg_to_rad(THROW_MIN_DEG)) - 0.0001)
	# Верхняя граница: +25° вида + 25° поправки = ровно +50°.
	var top := _throw_direction(rules, Vector3.FORWARD, deg_to_rad(25.0), THROW_OFFSET_DEG,
			THROW_MIN_DEG, THROW_MAX_DEG)
	assert_float(top.y) \
		.override_failure_message("законный наклон +25° с поправкой даёт верхнюю границу sin(50°)") \
		.is_equal_approx(sin(deg_to_rad(THROW_MAX_DEG)), 0.01)
	assert_float(top.y) \
		.override_failure_message("выше throw_pitch_max_deg бросок не уходит") \
		.is_less_equal(sin(deg_to_rad(THROW_MAX_DEG)) + 0.0001)
	# Выше границы не пускает: +40° + 25° = 65° упирается в 50°.
	var above := _throw_direction(rules, Vector3.FORWARD, deg_to_rad(40.0), THROW_OFFSET_DEG,
			THROW_MIN_DEG, THROW_MAX_DEG)
	assert_vector(above) \
		.override_failure_message("pitch +40° с поправкой подрезан до верхней границы") \
		.is_equal_approx(top, Vector3.ONE * 0.0001)


func test_throw_direction_degenerate_flat_forward_is_forward() -> void:
	var rules := _rules_for(&"throw_direction")
	if rules == null:
		return
	var bad_inputs: Array[Vector3] = [
		Vector3.ZERO,
		Vector3(NAN, 0.0, -1.0),
		Vector3(INF, 0.0, 0.0),
	]
	for flat_forward: Vector3 in bad_inputs:
		var result := _throw_direction(rules, flat_forward, 0.0, 0.0,
				THROW_MIN_DEG, THROW_MAX_DEG)
		assert_vector(result) \
			.override_failure_message("вырожденный или нечисловой flat_forward %s заменяется запасным Vector3.FORWARD" % flat_forward) \
			.is_equal_approx(Vector3.FORWARD, Vector3.ONE * 0.0001)


## NAN в наклоне не роняет расчёт: направление остаётся конечным, единичным и
## горизонтальным (запасная высота), азимут — из flat_forward.
func test_throw_direction_non_finite_pitch_does_not_break() -> void:
	var rules := _rules_for(&"throw_direction")
	if rules == null:
		return
	var direction := _throw_direction(rules, Vector3(0.0, 0.0, -1.0), NAN, THROW_OFFSET_DEG,
			THROW_MIN_DEG, THROW_MAX_DEG)
	assert_bool(direction.is_finite()) \
		.override_failure_message("NAN в pitch не даёт NAN/INF в направлении броска") \
		.is_true()
	assert_float(direction.length()) \
		.override_failure_message("направление с NAN в pitch остаётся единичным") \
		.is_equal_approx(1.0, 0.0001)
	assert_float(Vector2(direction.x, direction.z).length()) \
		.override_failure_message("запасная высота при NAN в pitch — горизонталь, азимут сохранён") \
		.is_greater(0.99)


func test_throw_direction_is_always_unit_length() -> void:
	var rules := _rules_for(&"throw_direction")
	if rules == null:
		return
	var flat_inputs: Array[Vector3] = [
		Vector3(0.0, 0.0, -1.0),
		Vector3(0.0, 0.0, 1.0),
		Vector3(0.001, 0.0, -0.002),
		Vector3(100.0, 0.0, -100.0),
		Vector3.ZERO,
		Vector3(NAN, 0.0, -1.0),
		Vector3(INF, 0.0, 0.0),
	]
	var pitches: Array[float] = [-90.0, -70.0, -15.0, 0.0, 25.0, 90.0, NAN]
	for flat_forward: Vector3 in flat_inputs:
		for pitch_deg: float in pitches:
			var result := _throw_direction(rules, flat_forward, deg_to_rad(pitch_deg),
					THROW_OFFSET_DEG, THROW_MIN_DEG, THROW_MAX_DEG)
			assert_bool(result.is_finite()) \
				.override_failure_message("направление броска из %s при pitch %.1f° — конечные числа" \
					% [flat_forward, pitch_deg]).is_true()
			assert_float(result.length()) \
				.override_failure_message("направление броска из %s при pitch %.1f° единичной длины" \
					% [flat_forward, pitch_deg]) \
				.is_equal_approx(1.0, 0.0001)


# --- predict -------------------------------------------------------------------


func test_predict_starts_at_start_and_zero_time() -> void:
	var start := Vector3(0.2, 1.1, -0.3)
	var path: Variant = _predict(POINT_COUNT, start)
	if path == null:
		return
	var points := _points(path)
	var times := _times(path)
	if points.is_empty() or times.is_empty():
		return
	assert_vector(points[0]) \
		.override_failure_message("points[0] — точка хвата, а не начало координат") \
		.is_equal_approx(start, Vector3(0.0001, 0.0001, 0.0001))
	assert_float(times[0]) \
		.override_failure_message("times[0] == 0: время первой точки — старт") \
		.is_equal_approx(0.0, 0.0001)
	assert_int(times.size()) \
		.override_failure_message("у точек и времён одинаковая длина").is_equal(points.size())


func test_predict_returns_exactly_point_count_points() -> void:
	var path: Variant = _predict(POINT_COUNT)
	if path == null:
		return
	var points := _points(path)
	assert_int(points.size()) \
		.override_failure_message("точек ровно point_count = %d (plan.md, «Тесты»)" % POINT_COUNT) \
		.is_equal(POINT_COUNT)
	assert_int(_reason(path)) \
		.override_failure_message("ни длина, ни время не кончились — причин обрыва нет, остаётся TIME") \
		.is_equal(_cut_reason("TIME"))


func test_predict_without_lift_falls_monotonically() -> void:
	var path: Variant = _predict(POINT_COUNT, Vector3.ZERO, 0.0)
	if path == null:
		return
	var points := _points(path)
	if points.size() < 2:
		return
	for i in range(1, points.size()):
		assert_float(points[i].y) \
			.override_failure_message("К2/К4: без подъёма высота падает на каждом шаге (точка %d)" % i) \
			.is_less(points[i - 1].y)


func test_predict_with_lift_rises_first() -> void:
	var path: Variant = _predict(POINT_COUNT)
	if path == null:
		return
	var points := _points(path)
	if points.size() < 3:
		return
	assert_float(points[1].y) \
		.override_failure_message("К4: с lift > 0 дуга сначала растёт") \
		.is_greater(points[0].y)
	assert_float(_last_point(points).y) \
		.override_failure_message("К4: подъём не отменяет падение — к концу предсказания дуга ниже старта") \
		.is_less(points[0].y)


func test_predict_damping_shortens_the_arc() -> void:
	var damped: Variant = _predict(POINT_COUNT, Vector3.ZERO, LIFT, DAMP)
	if damped == null:
		return
	var undamped: Variant = _predict(POINT_COUNT, Vector3.ZERO, LIFT, 0.0)
	if undamped == null:
		return
	var damped_length := _path_length(_points(damped))
	var undamped_length := _path_length(_points(undamped))
	assert_float(damped_length) \
		.override_failure_message("К2: затухание тела (linear_damp = 0,1) учтено — путь короче, чем без него") \
		.is_less(undamped_length)


func test_predict_length_limit_sets_length_reason() -> void:
	var limit := 5.0
	var path: Variant = _predict(POINT_COUNT, Vector3.ZERO, LIFT, DAMP, limit, MAX_SECONDS)
	if path == null:
		return
	var points := _points(path)
	if points.is_empty():
		return
	assert_int(_reason(path)) \
		.override_failure_message("предел длины max_length = %.2f м даёт CutReason.LENGTH" % limit) \
		.is_equal(_cut_reason("LENGTH"))
	assert_float(_last_point(points).distance_to(Vector3.ZERO)) \
		.override_failure_message("К1: последняя точка не дальше max_length (%.2f м)" % limit) \
		.is_less_equal(limit + 0.01)
	assert_float(_last_point(points).distance_to(Vector3.ZERO)) \
		.override_failure_message("обрыв по длине использует предел, а не режет дугу сразу") \
		.is_greater(limit * 0.8)


func test_predict_time_limit_sets_time_reason() -> void:
	var limit := 0.5
	var path: Variant = _predict(POINT_COUNT, Vector3.ZERO, LIFT, DAMP, MAX_LENGTH, limit)
	if path == null:
		return
	var times := _times(path)
	if times.is_empty():
		return
	assert_int(_reason(path)) \
		.override_failure_message("предел времени max_seconds = %.2f с даёт CutReason.TIME" % limit) \
		.is_equal(_cut_reason("TIME"))
	assert_float(_last_time(times)) \
		.override_failure_message("время последней точки совпадает с max_seconds (допуск — шаг физики)") \
		.is_equal_approx(limit, TIME_TOLERANCE)


func test_predict_slower_speed_gives_shorter_arc() -> void:
	var slow: Variant = _predict(POINT_COUNT, Vector3.ZERO, LIFT, DAMP, MAX_LENGTH, MAX_SECONDS, SPEED / 2.0)
	if slow == null:
		return
	var fast: Variant = _predict(POINT_COUNT)
	if fast == null:
		return
	assert_float(_path_length(_points(slow))) \
		.override_failure_message("меньшая скорость даёт более короткую дугу при том же времени") \
		.is_less(_path_length(_points(fast)))


func test_predict_times_grow_strictly() -> void:
	var path: Variant = _predict(POINT_COUNT)
	if path == null:
		return
	var times := _times(path)
	if times.size() < 2:
		return
	for i in range(1, times.size()):
		assert_float(times[i]) \
			.override_failure_message("времена точек строго возрастают (точка %d)" % i) \
			.is_greater(times[i - 1])


func test_predict_reference_point_at_one_second() -> void:
	# Фиксация модели: предел времени 1,0 с, значит последняя точка — ровно t = 1,0 с.
	var path: Variant = _predict(POINT_COUNT, Vector3.ZERO, LIFT, DAMP, MAX_LENGTH, 1.0)
	if path == null:
		return
	var points := _points(path)
	var times := _times(path)
	if points.is_empty() or times.is_empty():
		return
	assert_float(_last_time(times)) \
		.override_failure_message("последняя точка — на t = 1,0 с (допуск — шаг физики)") \
		.is_equal_approx(1.0, TIME_TOLERANCE)
	assert_vector(_last_point(points)) \
		.override_failure_message("К2: эталон модели для t = 1,0 с — (0; -1,9618; -6,6556); полушаговый Эйлер с шагом 1/60, v0 = (0; 3; -7)") \
		.is_equal_approx(REFERENCE_POINT_1S, REFERENCE_TOLERANCE)


# --- truncate ------------------------------------------------------------------


func test_truncate_by_hit_cuts_at_hit_point() -> void:
	var path: Variant = _straight_path()
	if path == null:
		return
	var rules := _rules_for(&"truncate")
	if rules == null:
		return
	var hit := Vector3(0.0, 0.0, -2.5)
	var truncated: Variant = rules.call(&"truncate", path, hit)
	assert_object(truncated) \
		.override_failure_message("AimRules.truncate(path, hit) -> ThrowPath (plan.md)").is_not_null()
	if truncated == null:
		return
	var points := _points(truncated)
	if points.is_empty():
		return
	assert_vector(_last_point(points)) \
		.override_failure_message("К5: последняя точка обрезанного пути — точка попадания") \
		.is_equal_approx(hit, Vector3(0.0001, 0.0001, 0.0001))
	assert_vector(_cut_point(truncated)) \
		.override_failure_message("К5: cut() — точка попадания") \
		.is_equal_approx(hit, Vector3(0.0001, 0.0001, 0.0001))
	assert_int(_reason(truncated)) \
		.override_failure_message("К5: обрыв по попаданию даёт CutReason.HIT") \
		.is_equal(_cut_reason("HIT"))
	assert_int(points.size()) \
		.override_failure_message("точки за попаданием отброшены").is_less(_points(path).size())
	for point: Vector3 in points:
		assert_float(point.z) \
			.override_failure_message("К5: за точкой попадания (z < -2,5) точек нет") \
			.is_greater_equal(hit.z - 0.0001)


func test_truncate_hit_beyond_last_point_keeps_path() -> void:
	var path: Variant = _straight_path()
	if path == null:
		return
	var rules := _rules_for(&"truncate")
	if rules == null:
		return
	var original_points := _points(path)
	var original_times := _times(path)
	var original_reason := _reason(path)
	var truncated: Variant = rules.call(&"truncate", path, Vector3(0.0, 0.0, -10.0))
	assert_object(truncated).is_not_null()
	if truncated == null:
		return
	var points := _points(truncated)
	var times := _times(truncated)
	assert_int(points.size()) \
		.override_failure_message("попадание за последней точкой — не попадание, путь не меняется") \
		.is_equal(original_points.size())
	for i in points.size():
		assert_vector(points[i]) \
			.override_failure_message("точка %d не изменилась" % i) \
			.is_equal_approx(original_points[i], Vector3(0.0001, 0.0001, 0.0001))
	assert_int(times.size()).is_equal(original_times.size())
	assert_int(_reason(truncated)) \
		.override_failure_message("причина обрыва не подменяется на HIT").is_equal(original_reason)


func test_truncate_hit_at_first_point_leaves_single_point() -> void:
	var points := PackedVector3Array([
		Vector3(0.0, 1.0, 0.0),
		Vector3(0.0, 1.0, -1.0),
		Vector3(0.0, 1.0, -2.0),
	])
	var times := PackedFloat32Array([0.0, 0.3, 0.6])
	var path: Variant = _make_path(points, times, _cut_reason("TIME"))
	if path == null:
		return
	var rules := _rules_for(&"truncate")
	if rules == null:
		return
	var hit := points[0]
	var truncated: Variant = rules.call(&"truncate", path, hit)
	assert_object(truncated).is_not_null()
	if truncated == null:
		return
	var truncated_points := _points(truncated)
	var truncated_times := _times(truncated)
	assert_int(truncated_points.size()) \
		.override_failure_message("попадание в первую точку оставляет одну точку") \
		.is_equal(1)
	if truncated_points.is_empty():
		return
	assert_vector(truncated_points[0]).is_equal_approx(hit, Vector3(0.0001, 0.0001, 0.0001))
	assert_int(truncated_times.size()).is_equal(1)
	assert_float(truncated_times[0]).is_equal_approx(0.0, 0.0001)
	assert_int(_reason(truncated)).is_equal(_cut_reason("HIT"))


func test_truncate_does_not_lengthen_path_or_break_times() -> void:
	var path: Variant = _straight_path()
	if path == null:
		return
	var rules := _rules_for(&"truncate")
	if rules == null:
		return
	var truncated: Variant = rules.call(&"truncate", path, Vector3(0.0, 0.0, -2.5))
	if truncated == null:
		return
	var points := _points(truncated)
	var times := _times(truncated)
	var original_times := _times(path)
	assert_int(times.size()) \
		.override_failure_message("у обрезанного пути времён столько же, сколько точек") \
		.is_equal(points.size())
	if times.is_empty():
		return
	assert_float(times[0]).is_equal_approx(0.0, 0.0001)
	for i in range(1, times.size()):
		assert_float(times[i]) \
			.override_failure_message("времена обрезанного пути не убывают (точка %d)" % i) \
			.is_greater_equal(times[i - 1])
	assert_float(_last_time(times)) \
		.override_failure_message("обрезка не удлиняет время пути") \
		.is_less_equal(_last_time(original_times) + 0.0001)
	assert_float(_path_length(points)) \
		.override_failure_message("обрезка не удлиняет путь") \
		.is_less_equal(_path_length(_points(path)) + 0.0001)


# --- ribbon --------------------------------------------------------------------


func test_ribbon_has_two_vertices_per_point() -> void:
	var points := _line_points(5)
	var vertices := _ribbon(points, Vector3(5.0, 0.0, -2.0), 0.04)
	assert_int(vertices.size()) \
		.override_failure_message("вершин ровно 2 * points.size(): по две на точку (plan.md, «Контракты»)") \
		.is_equal(2 * points.size())


func test_ribbon_zero_width_is_finite() -> void:
	var points := _line_points(5)
	var vertices := _ribbon(points, Vector3(5.0, 0.0, -2.0), 0.0)
	if vertices.is_empty():
		return
	assert_int(vertices.size()).is_equal(2 * points.size())
	if vertices.size() != 2 * points.size():
		return
	for vertex: Vector3 in vertices:
		assert_bool(vertex.is_finite()) \
			.override_failure_message("width = 0 не даёт NaN/INF в вершинах") \
			.is_true()
	for i in points.size():
		assert_float(vertices[2 * i].distance_to(vertices[2 * i + 1])) \
			.override_failure_message("width = 0 — пара вершин совпадает") \
			.is_equal_approx(0.0, 0.0001)


func test_ribbon_width_matches_from_the_side() -> void:
	var width := 0.04
	var points := _line_points(5)
	var vertices := _ribbon(points, Vector3(5.0, 0.0, -2.0), width)
	if vertices.is_empty():
		return
	assert_int(vertices.size()) \
		.override_failure_message("вершин 2 * points.size(), иначе ширину не измерить") \
		.is_equal(2 * points.size())
	if vertices.size() != 2 * points.size():
		return
	for i in points.size():
		assert_float(vertices[2 * i].distance_to(vertices[2 * i + 1])) \
			.override_failure_message("при взгляде сбоку ширина ленты в точке %d равна width" % i) \
			.is_equal_approx(width, 0.0001)


func test_ribbon_does_not_collapse_when_looking_along_the_line() -> void:
	var width := 0.04
	var points := _line_points(5)
	# Глаз на продолжении линии: вектор взгляда параллелен сегментам, поперечная нормаль
	# вырождена — по контракту берётся запасная, но вершины не слипаются.
	var vertices := _ribbon(points, Vector3(0.0, 0.0, -10.0), width)
	if vertices.is_empty():
		return
	assert_int(vertices.size()) \
		.override_failure_message("вершин 2 * points.size(), иначе запасную нормаль не проверить") \
		.is_equal(2 * points.size())
	if vertices.size() != 2 * points.size():
		return
	for i in points.size():
		var gap: float = vertices[2 * i].distance_to(vertices[2 * i + 1])
		assert_bool(gap > width * 0.5) \
			.override_failure_message("взгляд вдоль линии: вершины не совпадают, запасная нормаль даёт ширину (точка %d)" % i) \
			.is_true()


# --- Помощники -----------------------------------------------------------------


func _load_script(path: String) -> GDScript:
	if not FileAccess.file_exists(path):
		return null
	return load(ResourceUID.path_to_uid(path)) as GDScript


func _rules_for(method: StringName) -> GDScript:
	var script := _load_script(AIM_RULES_PATH)
	assert_object(script) \
		.override_failure_message("нет %s: слой «Логика» DIA-60 (AimRules) ещё не реализован" % AIM_RULES_PATH) \
		.is_not_null()
	if script == null:
		return null
	assert_bool(script.has_method(method)) \
		.override_failure_message("у AimRules нет %s: контракт plan.md, «Методы логики AimRules»" % method) \
		.is_true()
	if not script.has_method(method):
		return null
	return script


## Вызов нового контракта решения 04: азимут, наклон, поправка и границы — отдельными
## аргументами. До реализации сигнатура другая, и `call` вернёт null — тест красный.
func _throw_direction(rules: GDScript, flat_forward: Vector3, pitch: float,
		offset_deg: float, min_deg: float, max_deg: float) -> Vector3:
	var result: Variant = rules.call(&"throw_direction", flat_forward, pitch, offset_deg,
			min_deg, max_deg)
	assert_bool(result is Vector3) \
		.override_failure_message("AimRules.throw_direction(flat_forward, pitch, offset_deg, min_deg, max_deg) -> Vector3 (решение 04)") \
		.is_true()
	if not (result is Vector3):
		return Vector3.ZERO
	return result


func _throw_path_script() -> GDScript:
	var script := _load_script(THROW_PATH_PATH)
	assert_object(script) \
		.override_failure_message("нет %s: слой «Логика» DIA-60 (ThrowPath) ещё не реализован" % THROW_PATH_PATH) \
		.is_not_null()
	return script


func _predict(point_count: int, start: Vector3 = Vector3.ZERO, lift: float = LIFT,
		damp: float = DAMP, max_length: float = MAX_LENGTH,
		max_seconds: float = MAX_SECONDS, speed: float = SPEED) -> Variant:
	var rules := _rules_for(&"predict")
	if rules == null:
		return null
	var path: Variant = rules.call(&"predict", start, Vector3(0.0, 0.0, -1.0),
			speed, lift, GRAVITY, damp, STEP, max_length, max_seconds, point_count)
	assert_object(path) \
		.override_failure_message("AimRules.predict(...) -> ThrowPath (plan.md)").is_not_null()
	return path


func _make_path(points: PackedVector3Array, times: PackedFloat32Array,
		reason: int) -> Variant:
	var script := _throw_path_script()
	if script == null:
		return null
	assert_bool(script.has_method(&"of")) \
		.override_failure_message("у ThrowPath нет of(): контракт plan.md, «ThrowPath»").is_true()
	if not script.has_method(&"of"):
		return null
	var path: Variant = script.call(&"of", points, times, reason)
	assert_object(path) \
		.override_failure_message("ThrowPath.of(points, times, reason) (plan.md)").is_not_null()
	return path


## Прямой путь вниз по -Z с шагом 1 м: удобно считать попадание «в 2,5 м».
func _straight_path() -> Variant:
	var points := PackedVector3Array([
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 0.0, -1.0),
		Vector3(0.0, 0.0, -2.0),
		Vector3(0.0, 0.0, -3.0),
		Vector3(0.0, 0.0, -4.0),
	])
	var times := PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	return _make_path(points, times, _cut_reason("TIME"))


func _line_points(count: int) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in count:
		points.append(Vector3(0.0, 0.0, -float(i)))
	return points


func _points(path: Variant) -> PackedVector3Array:
	var value: Variant = path.get(&"points")
	assert_bool(value is PackedVector3Array) \
		.override_failure_message("у ThrowPath нет поля points: PackedVector3Array (plan.md, «ThrowPath»)") \
		.is_true()
	if not (value is PackedVector3Array):
		return PackedVector3Array()
	return value


func _times(path: Variant) -> PackedFloat32Array:
	var value: Variant = path.get(&"times")
	assert_bool(value is PackedFloat32Array) \
		.override_failure_message("у ThrowPath нет поля times: PackedFloat32Array (plan.md, «ThrowPath»); по ним проверяется К2") \
		.is_true()
	if not (value is PackedFloat32Array):
		return PackedFloat32Array()
	return value


func _reason(path: Variant) -> int:
	var value: Variant = path.get(&"cut_reason")
	assert_bool(value is int) \
		.override_failure_message("у ThrowPath нет поля cut_reason: int (plan.md, «ThrowPath»)").is_true()
	if not (value is int):
		return -1
	return int(value)


func _cut_point(path: Variant) -> Vector3:
	assert_bool(path.has_method(&"cut")) \
		.override_failure_message("у ThrowPath нет cut() (plan.md, «ThrowPath»)").is_true()
	if not path.has_method(&"cut"):
		return Vector3.ZERO
	return path.call(&"cut")


func _cut_reason(name: String) -> int:
	var script := _throw_path_script()
	if script == null:
		return -1
	var constants: Dictionary = script.get_script_constant_map()
	var reasons: Variant = constants.get("CutReason", null)
	assert_bool(reasons is Dictionary) \
		.override_failure_message("у ThrowPath нет enum CutReason {HIT, LENGTH, TIME} (plan.md)").is_true()
	if not (reasons is Dictionary):
		return -1
	return int((reasons as Dictionary).get(name, -1))


func _last_point(points: PackedVector3Array) -> Vector3:
	return points[points.size() - 1]


func _last_time(times: PackedFloat32Array) -> float:
	return times[times.size() - 1]


func _path_length(points: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i].distance_to(points[i - 1])
	return total


func _ribbon(points: PackedVector3Array, eye: Vector3, width: float) -> PackedVector3Array:
	var rules := _rules_for(&"ribbon")
	if rules == null:
		return PackedVector3Array()
	var vertices: Variant = rules.call(&"ribbon", points, eye, width)
	assert_bool(vertices is PackedVector3Array) \
		.override_failure_message("AimRules.ribbon(points, eye, width) -> PackedVector3Array (plan.md)") \
		.is_true()
	if not (vertices is PackedVector3Array):
		return PackedVector3Array()
	return vertices
