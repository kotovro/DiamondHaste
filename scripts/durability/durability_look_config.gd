class_name DurabilityLookConfig
extends Resource
## Цвета стадий прочности (DIA-13, T-32). Заглушки; Compatibility-рендерер — без декалей,
## только смена albedo.

## Цвета по стадиям: [INTACT, DAMAGED, CRITICAL, BROKEN].
@export var stage_colors := PackedColorArray([
	Color(0.85, 0.80, 0.68),
	Color(0.95, 0.75, 0.30),
	Color(0.93, 0.38, 0.20),
	Color(0.32, 0.28, 0.26),
])


func color_for(stage: int) -> Color:
	if stage_colors.is_empty():
		return Color.WHITE
	var index := clampi(stage, 0, stage_colors.size() - 1)
	return stage_colors[index]
