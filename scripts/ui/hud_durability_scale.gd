class_name HudDurabilityScale
extends HBoxContainer
## Значок алмаза и шкала прочности в HUD (DIA-71; DESIGN.md, «Интерфейс»).
##
## Два вида шкалы, оба из HudConfig: деления (каждое гаснет целиком, когда прочности
## остаётся меньше его доли) или плавная полоса. Числа, цвета и вид — в
## data/hud_config.tres, а не в коде (T-37). Индикатор один на двоих: прочность
## принадлежит алмазу, а не персонажу. Состояния не держит — только показывает значение.

const SEGMENT_WIDTH := 24.0
const SEGMENT_HEIGHT := 14.0
const ICON_SIZE := Vector2(44.0, 44.0)

## Сколько целых делений остаётся при прочности current из maximum.
## Деление — доля 1/segments: 80 из 100 при 5 делениях — это 4 деления, 81 — 5.
## Пока алмаз цел хоть на волосок, горит хотя бы одно деление; при нуле — ни одного.
static func filled_segments(current: float, maximum: float, segments: int) -> int:
	if segments <= 0 or maximum <= 0.0:
		return 0
	var ratio := clampf(current / maximum, 0.0, 1.0)
	if ratio <= 0.0:
		return 0
	return clampi(ceili(ratio * segments), 1, segments)


var config: HudConfig
var _icon: HudDurabilityIcon
var _segments: Array[ColorRect] = []
var _bar: ProgressBar
var _filled := 0


## Собирает вид по конфигу. Вызывается один раз из Hud; повторный вызов пересобирает.
func setup(source: HudConfig) -> void:
	config = source if source != null else HudConfig.new()
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_segments.clear()
	_bar = null
	_icon = HudDurabilityIcon.new()
	_icon.custom_minimum_size = ICON_SIZE
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.base_color = config.durability_icon_color
	add_child(_icon)
	if config.durability_smooth:
		_bar = ProgressBar.new()
		_bar.custom_minimum_size = Vector2(SEGMENT_WIDTH * maxi(1, config.durability_segments), SEGMENT_HEIGHT)
		_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_bar.show_percentage = false
		_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_bar)
		return
	for segment_index: int in maxi(0, config.durability_segments):
		var segment := ColorRect.new()
		segment.custom_minimum_size = Vector2(SEGMENT_WIDTH, SEGMENT_HEIGHT)
		segment.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
		segment.color = config.durability_empty_color
		_segments.append(segment)
		add_child(segment)


## Показывает прочность: горят filled делений, в плавном режиме — доля полосы.
## Трещин на значке столько же, сколько погасших делений (до MAX_CRACKS у значка).
func show_value(current: float, maximum: float) -> void:
	if config == null:
		return
	var ratio := 0.0 if maximum <= 0.0 else clampf(current / maximum, 0.0, 1.0)
	_filled = filled_segments(current, maximum, config.durability_segments)
	if _bar != null:
		_bar.value = ratio * 100.0
	if _icon != null:
		_icon.damage_level = maxi(0, config.durability_segments - _filled)
	for segment_index: int in _segments.size():
		var segment: ColorRect = _segments[segment_index]
		segment.color = config.durability_filled_color if segment_index < _filled \
			else config.durability_empty_color


## Сколько делений горит (для тестов и отладки).
func filled_count() -> int:
	return _filled


## Сколько трещин показывает значок: столько делений погасло.
func icon_damage() -> int:
	return _icon.damage_level if _icon != null else 0


## Значение плавной шкалы, % (в режиме делений — 0).
func bar_value() -> float:
	return _bar.value if _bar != null else 0.0


## Вид текущей шкалы: true — плавная полоса, false — деления.
func is_smooth() -> bool:
	return _bar != null


func segment_count() -> int:
	return _segments.size()


func segment_color(index: int) -> Color:
	return _segments[index].color if index >= 0 and index < _segments.size() else Color.TRANSPARENT
