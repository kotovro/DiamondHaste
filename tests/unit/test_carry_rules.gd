extends GdUnitTestSuite

const HOST := 1
const GUEST := 2

## Заглушки DiamondConfig: доли единичного вектора (plan.md, «Новые числа DiamondConfig»).
const THROW_MIN_VERTICAL := -0.5
const THROW_MIN_HORIZONTAL := 0.3
const VALID_FALLBACK := Vector3(0.0, 0.0, 1.0)

var rules: CarryRules
var signals: SignalLog


func before_test() -> void:
	rules = CarryRules.new(1.6, 2.5, 1.2)
	signals = SignalLog.watch(rules)


func test_starts_resting_with_nobody() -> void:
	assert_int(rules.state).is_equal(CarryRules.State.RESTING)
	assert_int(rules.carrier_id).is_equal(CarryRules.NOBODY)


func test_pick_up_within_radius() -> void:
	assert_bool(rules.pick_up(HOST, 1.0)).is_true()
	assert_int(rules.state).is_equal(CarryRules.State.CARRIED)
	assert_bool(rules.is_carried_by(HOST)).is_true()
	assert_int(signals.count("changed")).is_equal(1)


func test_pick_up_rejected_out_of_radius() -> void:
	assert_bool(rules.pick_up(HOST, 1.7)).is_false()
	assert_int(rules.state).is_equal(CarryRules.State.RESTING)
	assert_int(signals.count("changed")).is_equal(0)


func test_cannot_take_diamond_from_carrier() -> void:
	rules.pick_up(HOST, 0.5)
	assert_bool(rules.pick_up(GUEST, 0.5)).is_false()
	assert_bool(rules.is_carried_by(HOST)).is_true()


func test_only_carrier_can_put_down() -> void:
	rules.pick_up(HOST, 0.5)
	assert_bool(rules.put_down(GUEST)).is_false()
	assert_bool(rules.put_down(HOST)).is_true()
	assert_int(rules.state).is_equal(CarryRules.State.RESTING)
	assert_int(rules.carrier_id).is_equal(CarryRules.NOBODY)


func test_pass_to_partner_within_radius() -> void:
	rules.pick_up(HOST, 0.5)
	assert_bool(rules.pass_to(HOST, GUEST, 2.0)).is_true()
	assert_bool(rules.is_carried_by(GUEST)).is_true()


func test_pass_rejected_cases() -> void:
	rules.pick_up(HOST, 0.5)
	assert_bool(rules.pass_to(HOST, GUEST, 3.0)).override_failure_message("слишком далеко").is_false()
	assert_bool(rules.pass_to(HOST, HOST, 0.0)).override_failure_message("самому себе").is_false()
	assert_bool(rules.pass_to(GUEST, HOST, 1.0)).override_failure_message("передаёт не тот, кто несёт").is_false()
	assert_bool(rules.pass_to(HOST, CarryRules.NOBODY, 1.0)).override_failure_message("никому").is_false()
	assert_bool(rules.is_carried_by(HOST)).is_true()


func test_throw_puts_diamond_in_flight() -> void:
	rules.pick_up(HOST, 0.5)
	assert_bool(rules.throw(GUEST)).override_failure_message("бросает не тот, кто несёт").is_false()
	assert_bool(rules.throw(HOST)).is_true()
	assert_int(rules.state).is_equal(CarryRules.State.THROWN)
	assert_int(rules.thrower_id).is_equal(HOST)
	assert_int(rules.carrier_id).is_equal(CarryRules.NOBODY)


func test_thrower_cannot_catch_or_pick_up_own_throw() -> void:
	rules.pick_up(HOST, 0.5)
	rules.throw(HOST)
	assert_bool(rules.try_catch(HOST, 0.1)).is_false()
	assert_bool(rules.pick_up(HOST, 0.1)).is_false()
	assert_int(rules.state).is_equal(CarryRules.State.THROWN)


func test_partner_catches_within_radius() -> void:
	rules.pick_up(HOST, 0.5)
	rules.throw(HOST)
	assert_bool(rules.try_catch(GUEST, 1.5)).override_failure_message("слишком далеко").is_false()
	assert_bool(rules.try_catch(GUEST, 1.0)).is_true()
	assert_bool(rules.is_carried_by(GUEST)).is_true()
	assert_int(rules.thrower_id).is_equal(CarryRules.NOBODY)


func test_catch_only_while_thrown() -> void:
	assert_bool(rules.try_catch(GUEST, 0.1)).override_failure_message("лежащий алмаз не ловят, а поднимают").is_false()


func test_settle_ends_flight() -> void:
	rules.pick_up(HOST, 0.5)
	rules.throw(HOST)
	rules.settle()
	assert_int(rules.state).is_equal(CarryRules.State.RESTING)
	assert_bool(rules.pick_up(HOST, 0.5)).override_failure_message("после остановки бросивший может поднять").is_true()


func test_settle_does_nothing_when_carried() -> void:
	rules.pick_up(HOST, 0.5)
	rules.settle()
	assert_bool(rules.is_carried_by(HOST)).is_true()


func test_release_peer_drops_diamond_of_disconnected_carrier() -> void:
	rules.pick_up(GUEST, 0.5)
	rules.release_peer(HOST)
	assert_bool(rules.is_carried_by(GUEST)).override_failure_message("отключился не тот, кто несёт").is_true()
	rules.release_peer(GUEST)
	assert_int(rules.state).is_equal(CarryRules.State.RESTING)


func test_reset_returns_to_resting() -> void:
	rules.pick_up(HOST, 0.5)
	rules.throw(HOST)
	rules.reset()
	assert_int(rules.state).is_equal(CarryRules.State.RESTING)
	assert_int(rules.thrower_id).is_equal(CarryRules.NOBODY)

# --- Совместное несение (DIA-50) ------------------------------------------------

func test_join_carry_makes_pair() -> void:
	rules.pick_up(HOST, 1.0)
	assert_bool(rules.join_carry(GUEST, 1.0)).override_failure_message("второй подхватывает").is_true()
	assert_bool(rules.is_coop()).is_true()
	assert_bool(rules.is_carried_by(GUEST)).is_true()
	assert_int(rules.other_carrier(HOST)).is_equal(GUEST)
	assert_int(rules.other_carrier(GUEST)).is_equal(HOST)


func test_join_carry_rejections() -> void:
	rules.pick_up(HOST, 1.0)
	assert_bool(rules.join_carry(GUEST, 99.0)).override_failure_message("далеко").is_false()
	assert_bool(rules.join_carry(HOST, 1.0)).override_failure_message("уже носильщик").is_false()
	rules.join_carry(GUEST, 1.0)
	assert_bool(rules.join_carry(HOST, 1.0)).override_failure_message("пара уже есть").is_false()
	rules.reset()
	assert_bool(rules.join_carry(GUEST, 1.0)).override_failure_message("лежит — подхватывать нечего").is_false()


func test_no_throw_or_pass_in_pair() -> void:
	rules.pick_up(HOST, 1.0)
	rules.join_carry(GUEST, 1.0)
	assert_bool(rules.throw(HOST)).override_failure_message("вдвоём не бросают").is_false()
	assert_bool(rules.pass_to(HOST, GUEST, 1.0)).override_failure_message("вдвоём не передают").is_false()
	assert_bool(rules.is_coop()).is_true()


func test_put_down_by_second_drops_for_both() -> void:
	rules.pick_up(HOST, 1.0)
	rules.join_carry(GUEST, 1.0)
	assert_bool(rules.put_down(GUEST)).is_true()
	assert_int(rules.state).is_equal(CarryRules.State.RESTING)
	assert_int(rules.second_carrier_id).override_failure_message("пара снята целиком").is_equal(CarryRules.NOBODY)


func test_leave_coop_keeps_other_carrying_solo() -> void:
	rules.pick_up(HOST, 1.0)
	rules.join_carry(GUEST, 1.0)
	assert_bool(rules.leave_coop(HOST)).is_true()
	assert_bool(rules.is_coop()).is_false()
	assert_int(rules.carrier_id).override_failure_message("второй продолжает нести один").is_equal(GUEST)
	assert_bool(rules.is_carried_by(GUEST)).is_true()


func test_leave_coop_by_second_keeps_main() -> void:
	rules.pick_up(HOST, 1.0)
	rules.join_carry(GUEST, 1.0)
	assert_bool(rules.leave_coop(GUEST)).is_true()
	assert_bool(rules.is_coop()).is_false()
	assert_int(rules.carrier_id).is_equal(HOST)


func test_disconnect_in_pair_drops_for_both() -> void:
	rules.pick_up(HOST, 1.0)
	rules.join_carry(GUEST, 1.0)
	rules.release_peer(GUEST)
	assert_int(rules.state).override_failure_message("отключение — оба отпускают (К11)").is_equal(CarryRules.State.RESTING)
	assert_int(rules.second_carrier_id).is_equal(CarryRules.NOBODY)


func test_reset_clears_pair() -> void:
	rules.pick_up(HOST, 1.0)
	rules.join_carry(GUEST, 1.0)
	rules.reset()
	assert_bool(rules.is_coop()).is_false()
	assert_int(rules.second_carrier_id).is_equal(CarryRules.NOBODY)


func test_pick_up_after_pair_is_solo() -> void:
	rules.pick_up(HOST, 1.0)
	rules.join_carry(GUEST, 1.0)
	rules.put_down(HOST)
	assert_bool(rules.pick_up(GUEST, 1.0)).is_true()
	assert_bool(rules.is_coop()).is_false()
	assert_int(rules.carrier_id).is_equal(GUEST)

# --- Направление броска на хосте (DIA-60, plan.md, «Изменения броска») ----------


func test_sanitize_throw_direction_keeps_valid_direction() -> void:
	if not _has_sanitize():
		return
	var directions: Array[Vector3] = [
		Vector3(0.0, 0.0, -1.0),
		Vector3(0.6, -0.2, -0.75).normalized(),
		Vector3(0.0, 0.0, 1.0),
	]
	for direction: Vector3 in directions:
		assert_vector(_sanitize(direction)) \
			.override_failure_message("К2/К3: допустимое направление %s не меняется — линия и полёт совпадают" % direction) \
			.is_equal_approx(direction, Vector3(0.0001, 0.0001, 0.0001))


func test_sanitize_throw_direction_clips_vertical_below_limit() -> void:
	if not _has_sanitize():
		return
	var direction := Vector3(0.0, -0.8, -0.6).normalized()
	var result := _sanitize(direction)
	assert_float(result.y) \
		.override_failure_message("вертикаль ниже min_vertical подрезана: %.3f >= %.3f" % [result.y, THROW_MIN_VERTICAL]) \
		.is_greater_equal(THROW_MIN_VERTICAL - 0.0001)
	assert_float(result.y) \
		.override_failure_message("подрезка не задирает бросок выше предела: y ≈ min_vertical") \
		.is_less_equal(THROW_MIN_VERTICAL + 0.05)
	assert_float(result.length()) \
		.override_failure_message("после подрезки вектор остаётся единичным") \
		.is_equal_approx(1.0, 0.0001)


func test_sanitize_throw_direction_falls_back_for_degenerate_inputs() -> void:
	if not _has_sanitize():
		return
	var bad_inputs: Array[Vector3] = [
		Vector3.ZERO,
		Vector3(NAN, 0.0, -1.0),
		Vector3(INF, 0.0, 0.0),
		Vector3(0.0, 1.0, 0.0),
		Vector3(0.05, -0.99, 0.1).normalized(),
	]
	for direction: Vector3 in bad_inputs:
		assert_vector(_sanitize(direction)) \
			.override_failure_message("нулевой, нечисловой и почти вертикальный вход %s → запасное направление персонажа" % direction) \
			.is_equal_approx(VALID_FALLBACK, Vector3(0.0001, 0.0001, 0.0001))


func test_sanitize_throw_direction_never_throws_into_the_floor() -> void:
	if not _has_sanitize():
		return
	var into_floor := _sanitize(Vector3(0.0, -1.0, 0.0))
	assert_float(into_floor.y) \
		.override_failure_message("К5: бросок в пол не проходит — вертикаль не ниже min_vertical") \
		.is_greater_equal(THROW_MIN_VERTICAL - 0.0001)
	var horizontal := Vector2(into_floor.x, into_floor.z).length()
	assert_float(horizontal) \
		.override_failure_message("К5: у броска есть горизонталь не меньше min_horizontal") \
		.is_greater_equal(THROW_MIN_HORIZONTAL - 0.0001)


func test_sanitize_throw_direction_always_unit_length() -> void:
	if not _has_sanitize():
		return
	var inputs: Array[Vector3] = [
		Vector3(0.0, 0.0, -3.0),
		Vector3(0.0, -0.8, -0.6).normalized(),
		Vector3(0.0, -1.0, 0.0),
		Vector3.ZERO,
		Vector3(NAN, 0.0, -1.0),
		Vector3(0.05, -0.99, 0.1).normalized(),
	]
	for direction: Vector3 in inputs:
		var result := _sanitize(direction)
		assert_bool(result.is_finite()) \
			.override_failure_message("направление из %s — конечные числа" % direction).is_true()
		assert_float(result.length()) \
			.override_failure_message("результат всегда единичной длины (вход %s)" % direction) \
			.is_equal_approx(1.0, 0.0001)


func _has_sanitize() -> bool:
	assert_bool(rules.has_method(&"sanitize_throw_direction")) \
		.override_failure_message("у CarryRules нет sanitize_throw_direction(): проверка направления броска на хосте ещё не реализована (DIA-60, plan.md, «Изменения броска»)") \
		.is_true()
	return rules.has_method(&"sanitize_throw_direction")


func _sanitize(direction: Vector3) -> Vector3:
	if not rules.has_method(&"sanitize_throw_direction"):
		return Vector3.ZERO
	return rules.call(&"sanitize_throw_direction", direction, VALID_FALLBACK,
			THROW_MIN_VERTICAL, THROW_MIN_HORIZONTAL)