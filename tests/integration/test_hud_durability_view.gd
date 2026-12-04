extends GdUnitTestSuite
## Вид шкалы прочности в HUD (DIA-71; DESIGN.md, «Интерфейс»).
##
## Проверяем то, что видит игрок: число горящих делений, цвет делений, «сколько делений
## погасло» на значке алмаза и плавный режим. Конфиг — свой, копия data/hud_config.tres,
## чтобы тест не зависел от правок баланса в .tres (T-37).

const SEGMENTS := 5
const MAXIMUM := 100.0

var config: HudConfig
var scale: HudDurabilityScale


func before_test() -> void:
	config = auto_free(HudConfig.new())
	config.durability_segments = SEGMENTS
	scale = auto_free(HudDurabilityScale.new())
	add_child(scale)
	scale.setup(config)


func test_full_durability_fills_all_segments() -> void:
	scale.show_value(MAXIMUM, MAXIMUM)
	assert_int(scale.segment_count()).override_failure_message("в режиме делений строится 5 делений").is_equal(SEGMENTS)
	assert_int(scale.filled_count()).is_equal(SEGMENTS)
	assert_int(scale.icon_damage()).is_equal(0)


func test_lost_segment_turns_grey_and_cracks_icon() -> void:
	scale.show_value(80.0, MAXIMUM)
	assert_int(scale.filled_count()).is_equal(4)
	assert_bool(scale.segment_color(0).is_equal_approx(config.durability_filled_color)).is_true()
	assert_bool(scale.segment_color(4).is_equal_approx(config.durability_empty_color)).is_true()
	assert_int(scale.icon_damage()).override_failure_message("погасло одно деление — одна трещина").is_equal(1)


func test_destroyed_diamond_has_no_segments() -> void:
	scale.show_value(0.0, MAXIMUM)
	assert_int(scale.filled_count()).is_equal(0)
	assert_int(scale.icon_damage()).is_equal(SEGMENTS)
	for index: int in scale.segment_count():
		assert_bool(scale.segment_color(index).is_equal_approx(config.durability_empty_color)).is_true()


func test_smooth_mode_uses_bar_instead_of_segments() -> void:
	var smooth_config: HudConfig = auto_free(HudConfig.new())
	smooth_config.durability_segments = SEGMENTS
	smooth_config.durability_smooth = true
	var smooth_scale: HudDurabilityScale = auto_free(HudDurabilityScale.new())
	add_child(smooth_scale)
	smooth_scale.setup(smooth_config)
	smooth_scale.show_value(80.0, MAXIMUM)
	assert_bool(smooth_scale.is_smooth()).override_failure_message("плавный режим — полоса").is_true()
	assert_int(smooth_scale.segment_count()).is_equal(0)
	assert_float(smooth_scale.bar_value()).is_equal_approx(80.0, 0.01)


func test_reset_to_full_restores_all_segments() -> void:
	scale.show_value(20.0, MAXIMUM)
	scale.show_value(MAXIMUM, MAXIMUM)
	assert_int(scale.filled_count()).override_failure_message("после сброса шкала полная").is_equal(SEGMENTS)
	assert_int(scale.icon_damage()).is_equal(0)
