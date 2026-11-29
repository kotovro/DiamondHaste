extends GdUnitTestSuite
## Контракт модели совместного несения (DIA-50, T-31): его обязана проходить любая
## реализация — сейчас BalanceCarry, позже RigidCarry (крена нет, падений нет).

const CONFIG := preload("res://data/coop_carry_config.tres")

var model: BalanceCarry


## Список реализаций контракта: новая модель готова, когда добавлена сюда и тест зелёный.
func _models() -> Array:
	return [BalanceCarry.new(CONFIG)]


func before_test() -> void:
	model = _models()[0] as BalanceCarry


func test_contract_has_required_methods() -> void:
	for candidate: RefCounted in _models():
		assert_bool(candidate.has_method("reset")).is_true()
		assert_bool(candidate.has_method("update")).is_true()
		assert_bool(candidate.has_method("request_level")).is_true()
		assert_bool(candidate.has_method("lean")).is_true()
		assert_bool(candidate.has_method("magnitude")).is_true()
		assert_bool(candidate.has_method("is_fallen")).is_true()
		assert_bool(candidate.has_method("fall_direction")).is_true()


func test_after_reset_no_lean_and_not_fallen() -> void:
	for candidate: RefCounted in _models():
		candidate.reset()
		assert_float(candidate.magnitude()).override_failure_message("после reset крен 0").is_equal(0.0)
		assert_bool(candidate.is_fallen()).is_false()


func test_symmetric_motion_keeps_balance() -> void:
	var both := CoopCarryMotion.of(Vector3(2.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0))
	for i in 60:
		model.update(1.0 / 60.0, both)
	assert_float(model.magnitude()).override_failure_message("одинаковые скорости не раскачивают") \
		.is_less(0.01)


func test_different_speeds_build_lean_until_fall() -> void:
	var pull := CoopCarryMotion.of(Vector3(3.0, 0.0, 0.0), Vector3(-3.0, 0.0, 0.0))
	for i in 120:
		model.update(1.0 / 60.0, pull)
	assert_float(model.magnitude()).is_greater(0.0)
	assert_bool(model.is_fallen()).override_failure_message("долгая разница скоростей роняет алмаз").is_true()
	assert_float(model.fall_direction().length()).is_equal_approx(1.0, 0.01)


func test_level_impulse_reduces_lean_and_respects_cooldown() -> void:
	var pull := CoopCarryMotion.of(Vector3(3.0, 0.0, 0.0), Vector3(-3.0, 0.0, 0.0))
	for i in 30:
		model.update(1.0 / 60.0, pull)
	var before := model.magnitude()
	assert_bool(model.request_level(1)).override_failure_message("импульс принят").is_true()
	assert_float(model.magnitude()).is_less(before)
	assert_bool(model.request_level(1)).override_failure_message("повтор раньше кулдауна отклонён").is_false()
	assert_bool(model.request_level(2)).override_failure_message("второму — свой кулдаун").is_true()


func test_level_impulse_without_lean_is_rejected() -> void:
	model.reset()
	assert_bool(model.request_level(1)).is_false()


func test_stage_is_derived_from_magnitude() -> void:
	var pull := CoopCarryMotion.of(Vector3(3.0, 0.0, 0.0), Vector3(-3.0, 0.0, 0.0))
	assert_int(model.stage()).is_equal(BalanceCarry.Stage.CALM)
	for i in 120:
		model.update(1.0 / 60.0, pull)
	assert_int(model.stage()).override_failure_message("сильный крен — CRITICAL").is_equal(BalanceCarry.Stage.CRITICAL)


func test_reset_clears_lean_and_cooldowns() -> void:
	var pull := CoopCarryMotion.of(Vector3(3.0, 0.0, 0.0), Vector3(-3.0, 0.0, 0.0))
	for i in 30:
		model.update(1.0 / 60.0, pull)
	model.request_level(1)
	model.reset()
	assert_float(model.magnitude()).is_equal(0.0)
	assert_bool(model.request_level(1)).override_failure_message("после reset кулдаун снят").is_false()
