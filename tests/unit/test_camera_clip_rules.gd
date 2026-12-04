extends GdUnitTestSuite
## Правила гашения модели камеры (DIA-1): чистые статические функции, без узлов и сцены.
## Тест проверяет контракт плана: длины и пороги приходят числами, констант игры здесь нет.

const BODY_START := Vector3(0.0, 0.0, 0.0)
const BODY_END := Vector3(0.0, 1.8, 0.0)
const BODY_RADIUS := 0.35


func test_effective_length_keeps_value_inside_limits() -> void:
	assert_float(CameraClipRules.effective_length(2.0, 0.8, 4.0)) \
		.override_failure_message("внутри пределов длина не меняется") \
		.is_equal_approx(2.0, 0.0001)


func test_effective_length_keeps_exact_limits() -> void:
	assert_float(CameraClipRules.effective_length(0.8, 0.8, 4.0)) \
		.override_failure_message("точное попадание в минимум") \
		.is_equal_approx(0.8, 0.0001)
	assert_float(CameraClipRules.effective_length(4.0, 0.8, 4.0)) \
		.override_failure_message("точное попадание в максимум") \
		.is_equal_approx(4.0, 0.0001)


func test_effective_length_clamps_to_minimum() -> void:
	assert_float(CameraClipRules.effective_length(0.3, 0.8, 4.0)) \
		.override_failure_message("К1: пружина не сжимается ниже минимума") \
		.is_equal_approx(0.8, 0.0001)
	assert_float(CameraClipRules.effective_length(-2.0, 0.8, 4.0)) \
		.override_failure_message("отрицательная длина попадания тоже даёт минимум") \
		.is_equal_approx(0.8, 0.0001)


func test_effective_length_clamps_to_maximum() -> void:
	assert_float(CameraClipRules.effective_length(5.0, 0.8, 4.0)) \
		.override_failure_message("выше максимума пружина не растягивается") \
		.is_equal_approx(4.0, 0.0001)


func test_effective_length_uses_minimum_when_limits_are_reversed() -> void:
	# Перепутанные пределы: минимум остаётся опорой, иначе камера могла бы провалиться в тело.
	assert_float(CameraClipRules.effective_length(2.0, 4.0, 0.8)) \
		.override_failure_message("min > max: результат равен минимуму") \
		.is_equal_approx(4.0, 0.0001)


func test_effective_length_treats_negative_minimum_as_zero() -> void:
	assert_float(CameraClipRules.effective_length(-1.0, -0.5, 4.0)) \
		.override_failure_message("отрицательный минимум считается нулём") \
		.is_equal_approx(0.0, 0.0001)
	assert_float(CameraClipRules.effective_length(2.0, -0.5, 4.0)) \
		.override_failure_message("положительное попадание не меняется") \
		.is_equal_approx(2.0, 0.0001)


func test_clearance_is_zero_inside_capsule() -> void:
	assert_float(CameraClipRules.clearance(Vector3(0.0, 0.9, 0.0), BODY_START, BODY_END, BODY_RADIUS)) \
		.override_failure_message("точка на оси внутри тела") \
		.is_equal_approx(0.0, 0.0001)
	assert_float(CameraClipRules.clearance(Vector3(0.2, 0.9, 0.2), BODY_START, BODY_END, BODY_RADIUS)) \
		.override_failure_message("точка внутри капсулы, но не на оси") \
		.is_equal_approx(0.0, 0.0001)


func test_clearance_is_zero_on_the_surface() -> void:
	assert_float(CameraClipRules.clearance(Vector3(BODY_RADIUS, 0.9, 0.0), BODY_START, BODY_END, BODY_RADIUS)) \
		.override_failure_message("боковая поверхность капсулы") \
		.is_equal_approx(0.0, 0.0001)
	assert_float(CameraClipRules.clearance(Vector3(0.0, 1.8 + BODY_RADIUS, 0.0), BODY_START, BODY_END, BODY_RADIUS)) \
		.override_failure_message("сферический торец сверху") \
		.is_equal_approx(0.0, 0.0001)


func test_clearance_outside_is_distance_to_surface() -> void:
	assert_float(CameraClipRules.clearance(Vector3(0.0, 0.9, 1.0), BODY_START, BODY_END, BODY_RADIUS)) \
		.override_failure_message("1.0 м от оси минус радиус 0.35 м") \
		.is_equal_approx(0.65, 0.0001)


func test_clearance_counts_the_rounded_caps_at_both_ends() -> void:
	# Точка за торцом по диагонали: до конца отрезка 0.5 м, до поверхности — 0.5 - 0.35 м.
	assert_float(CameraClipRules.clearance(Vector3(0.0, 2.1, 0.4), BODY_START, BODY_END, BODY_RADIUS)) \
		.override_failure_message("верхний торец — полусфера") \
		.is_equal_approx(0.15, 0.0001)
	assert_float(CameraClipRules.clearance(Vector3(0.0, -0.3, 0.4), BODY_START, BODY_END, BODY_RADIUS)) \
		.override_failure_message("нижний торец — полусфера") \
		.is_equal_approx(0.15, 0.0001)


func test_clearance_with_zero_radius_is_distance_to_the_segment() -> void:
	assert_float(CameraClipRules.clearance(Vector3(0.0, 0.9, 1.0), BODY_START, BODY_END, 0.0)) \
		.override_failure_message("радиус 0: расстояние до оси") \
		.is_equal_approx(1.0, 0.0001)
	assert_float(CameraClipRules.clearance(Vector3(0.0, 0.9, 0.0), BODY_START, BODY_END, 0.0)) \
		.override_failure_message("радиус 0: точка на отрезке") \
		.is_equal_approx(0.0, 0.0001)
	assert_float(CameraClipRules.clearance(Vector3(0.0, 2.2, 0.0), BODY_START, BODY_END, 0.0)) \
		.override_failure_message("радиус 0: за торцом — до конца отрезка") \
		.is_equal_approx(0.4, 0.0001)


func test_should_hide_when_clearance_is_below_or_equal_the_threshold() -> void:
	assert_bool(CameraClipRules.should_hide(0.4, 0.6)) \
		.override_failure_message("просвет меньше порога — скрываем") \
		.is_true()
	assert_bool(CameraClipRules.should_hide(0.6, 0.6)) \
		.override_failure_message("просвет равен порогу — скрываем") \
		.is_true()


func test_should_not_hide_when_clearance_is_above_the_threshold() -> void:
	assert_bool(CameraClipRules.should_hide(0.7, 0.6)) \
		.override_failure_message("просвет больше порога — показываем") \
		.is_false()


func test_negative_threshold_turns_the_rule_off() -> void:
	assert_bool(CameraClipRules.should_hide(0.1, -1.0)) \
		.override_failure_message("отрицательный порог выключает правило") \
		.is_false()
	assert_bool(CameraClipRules.should_hide(0.0, -0.5)) \
		.override_failure_message("даже внутри тела правило выключено") \
		.is_false()


func test_zero_threshold_hides_only_inside_the_body() -> void:
	assert_bool(CameraClipRules.should_hide(0.0, 0.0)) \
		.override_failure_message("порог 0: внутри тела скрываем") \
		.is_true()
	assert_bool(CameraClipRules.should_hide(0.01, 0.0)) \
		.override_failure_message("порог 0: снаружи показываем") \
		.is_false()
