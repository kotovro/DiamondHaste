class_name HudDurabilityIcon
extends Control
## Значок алмаза для шкалы прочности (DIA-71; DESIGN.md, «Интерфейс»).
##
## Рисуется кодом, без текстуры: это заглушка до арта, зато не тянет зависимость от
## ассетов и не спорит с Compatibility. Трещины — по числу погасших делений шкалы:
## чем меньше прочности, тем больше трещин (не больше MAX_CRACKS).

const MAX_CRACKS := 3

@export var base_color := Color(0.86, 0.93, 0.98)
@export var outline_color := Color(0.16, 0.2, 0.28)
@export var crack_color := Color(0.32, 0.37, 0.46)

## Сколько делений прочности уже потеряно: столько трещин рисуется (до MAX_CRACKS).
var damage_level := 0:
	set(value):
		damage_level = maxi(0, value)
		queue_redraw()


func _draw() -> void:
	var area := get_rect().size
	if area.x <= 0.0 or area.y <= 0.0:
		return
	var w := area.x
	var h := area.y
	var top := w * 0.5
	var crown := h * 0.34
	var tip := h * 0.96
	var left := w * 0.06
	var right := w * 0.94
	var gem := PackedVector2Array([
		Vector2(w * 0.3, h * 0.06),
		Vector2(w * 0.7, h * 0.06),
		Vector2(right, crown),
		Vector2(top, tip),
		Vector2(left, crown),
	])
	draw_colored_polygon(gem, base_color)
	var outline := gem.duplicate()
	outline.append(gem[0])
	draw_polyline(outline, outline_color, 2.0, true)
	# Огранка: пояс и две грани от него к вершине.
	draw_line(Vector2(left, crown), Vector2(right, crown), outline_color, 1.5, true)
	draw_line(Vector2(w * 0.3, h * 0.06), Vector2(w * 0.36, crown), outline_color, 1.2, true)
	draw_line(Vector2(w * 0.7, h * 0.06), Vector2(w * 0.64, crown), outline_color, 1.2, true)
	# Трещины: короткие ломаные от случайных рёбер к центру.
	var cracks := mini(damage_level, MAX_CRACKS)
	for crack_index: int in cracks:
		var start := Vector2(w * (0.42 + 0.08 * crack_index), h * (0.1 + 0.12 * crack_index))
		var end := Vector2(w * (0.5 + 0.06 * crack_index), h * (0.55 + 0.1 * crack_index))
		var middle := Vector2(w * (0.46 + 0.04 * crack_index), h * (0.33 + 0.1 * crack_index))
		draw_polyline(PackedVector2Array([start, middle, end]), crack_color, 1.6, true)
