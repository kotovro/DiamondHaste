class_name DurabilityAudio
extends Node3D
## Звуковой компонент прочности (DIA-13, DIA-34): треск по стадиям и разрушение, позиционно.
## Подписчик на DurabilityComponent (рядом); логику не меняет, звук по сети не ходит
## (docs/audio/SOUND.md, «Связь со звуком в коде»).

@export var config: DurabilityAudioConfig

var _component: DurabilityComponent

@onready var _damaged: AudioStreamPlayer3D = $Damaged
@onready var _destroyed: AudioStreamPlayer3D = $Destroyed


func _ready() -> void:
	if config == null:
		config = DurabilityAudioConfig.new()
	_damaged.volume_db = config.damaged_volume_db
	_damaged.max_distance = config.max_distance
	_destroyed.volume_db = config.destroyed_volume_db
	_destroyed.max_distance = config.max_distance
	_component = DurabilityComponent.of(get_parent())
	if _component != null:
		_component.stage_changed.connect(_on_stage_changed)
		_component.destroyed.connect(_on_destroyed)


func _on_stage_changed(stage: int, _previous: int) -> void:
	if stage == Durability.Stage.BROKEN:
		return
	_damaged.pitch_scale = config.pitch_for(stage)
	_damaged.play()


func _on_destroyed() -> void:
	_destroyed.play()
