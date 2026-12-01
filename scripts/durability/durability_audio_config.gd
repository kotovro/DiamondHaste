class_name DurabilityAudioConfig
extends Resource
## Звуки прочности (DIA-13, DIA-34): громкости, дистанция, высота по стадии. Заглушки.
## Сами потоки — на AudioStreamPlayer3D в сцене (как у LaserAudio), не в конфиге.

@export var damaged_volume_db := 0.0
@export var destroyed_volume_db := 0.0
@export var max_distance := 30.0
## Высота треска по стадии: [INTACT, DAMAGED, CRITICAL]. BROKEN — отдельный звук разрушения.
@export var pitch_by_stage := PackedFloat32Array([1.0, 1.0, 0.7])


func pitch_for(stage: int) -> float:
	if pitch_by_stage.is_empty():
		return 1.0
	return pitch_by_stage[clampi(stage, 0, pitch_by_stage.size() - 1)]
