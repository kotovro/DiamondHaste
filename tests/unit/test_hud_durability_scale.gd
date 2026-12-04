extends GdUnitTestSuite
## Шкала прочности алмаза в HUD (DIA-71; DESIGN.md, «Интерфейс»).
##
## Деление — доля 1/segments: пока прочности хватает на долю, деление горит; при нуле
## не горит ни одного. Пока алмаз цел хоть на волосок, горит хотя бы одно деление.
## Числа и цвета берутся из HudConfig (T-37), правила — чистая статика.

const SEGMENTS := 5
const MAXIMUM := 100.0


func test_full_durability_shows_all_segments() -> void:
	assert_int(HudDurabilityScale.filled_segments(100.0, MAXIMUM, SEGMENTS)).is_equal(5)


func test_segment_goes_out_only_below_its_share() -> void:
	# Доля одного деления — 20 %: 80 даёт ровно 4 деления, 79.9 — 4, 81 — 5.
	assert_int(HudDurabilityScale.filled_segments(80.0, MAXIMUM, SEGMENTS)).is_equal(4)
	assert_int(HudDurabilityScale.filled_segments(79.9, MAXIMUM, SEGMENTS)).is_equal(4)
	assert_int(HudDurabilityScale.filled_segments(81.0, MAXIMUM, SEGMENTS)).is_equal(5)


func test_alive_diamond_keeps_at_least_one_segment() -> void:
	assert_int(HudDurabilityScale.filled_segments(0.1, MAXIMUM, SEGMENTS)).is_equal(1)


func test_zero_durability_shows_no_segments() -> void:
	assert_int(HudDurabilityScale.filled_segments(0.0, MAXIMUM, SEGMENTS)).is_equal(0)


func test_broken_inputs_give_no_segments() -> void:
	assert_int(HudDurabilityScale.filled_segments(50.0, 0.0, SEGMENTS)).is_equal(0)
	assert_int(HudDurabilityScale.filled_segments(50.0, MAXIMUM, 0)).is_equal(0)


func test_over_maximum_does_not_exceed_segments() -> void:
	assert_int(HudDurabilityScale.filled_segments(150.0, MAXIMUM, SEGMENTS)).is_equal(SEGMENTS)
