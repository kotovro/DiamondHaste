class_name SectionAudio
extends Node
## Звуковой компонент уровня (docs/audio/SOUND.md).
##
## Сирена — петля без позиции: её слышно обоим в любой точке (К17). Начинается по
## alarm_started уровня, обрывается по section_reset, и тогда же звучит сброс («перемотка»).
## Сигналы испускаются на каждом пире, поэтому каждая машина играет звук сама, без сети.
## Состояние игры компонент не меняет.

@export var config: SectionAudioConfig

var _level: Node

@onready var _siren: AudioStreamPlayer = $Siren
@onready var _reset: AudioStreamPlayer = $Reset


func _ready() -> void:
	if config == null:
		config = SectionAudioConfig.new()
	_siren.volume_db = config.siren_volume_db
	_reset.volume_db = config.reset_volume_db


## Подписка на события уровня: тревога и сброс (DIA-12, перенос из секции).
func bind_level(level: Node) -> void:
	if _level == level:
		return
	if is_instance_valid(_level):
		if _level.is_connected(&"alarm_started", _on_alarm_started):
			_level.disconnect(&"alarm_started", _on_alarm_started)
		if _level.is_connected(&"section_reset", _on_section_reset):
			_level.disconnect(&"section_reset", _on_section_reset)
	_level = level
	if _level:
		_level.connect(&"alarm_started", _on_alarm_started)
		_level.connect(&"section_reset", _on_section_reset)


func is_siren_playing() -> bool:
	return _siren.playing


func _on_alarm_started(_cause: int, _actor_id: int) -> void:
	_siren.play()


func _on_section_reset(_section_id: String) -> void:
	_siren.stop()
	_reset.play()
