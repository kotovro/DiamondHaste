class_name LevelAudioConfig
extends Resource
## Громкости звуков уровня (DIA-31). Правятся в data/level_audio_config.tres.
## Значения — заглушки, подбираются на плейтесте.

@export var start_volume_db: float = -3.0
@export var checkpoint_volume_db: float = -2.0
@export var finale_volume_db: float = 0.0
