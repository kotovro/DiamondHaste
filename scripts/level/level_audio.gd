class_name LevelAudio
extends Node
## Звук уровня: начало, чекпоинт, финал (DIA-31; game-flow.md §7).
##
## Сирена и сброс остаются у SectionAudio (они привязаны к секции и сбросу), а события
## уровня — здесь: начало игры, знак чекпоинта, финальный джингл. Подписка — из точки
## сборки уровня; каждый пир играет сам, по сети звук не идёт.

@export var config: LevelAudioConfig

var _level: Node

@onready var _start: AudioStreamPlayer = $Start
@onready var _checkpoint: AudioStreamPlayer = $Checkpoint
@onready var _finale: AudioStreamPlayer = $Finale


func _ready() -> void:
	if config == null:
		config = LevelAudioConfig.new()
	_start.volume_db = config.start_volume_db
	_checkpoint.volume_db = config.checkpoint_volume_db
	_finale.volume_db = config.finale_volume_db


## Подписка на события уровня; старые подписки снимаются.
func bind_level(level: Node) -> void:
	if _level == level:
		return
	if is_instance_valid(_level):
		_disconnect(&"level_started", _on_level_started)
		_disconnect(&"checkpoint_reached", _on_checkpoint_reached)
		_disconnect(&"finale_reached", _on_finale_reached)
	_level = level
	if _level:
		_level.connect(&"level_started", _on_level_started)
		_level.connect(&"checkpoint_reached", _on_checkpoint_reached)
		_level.connect(&"finale_reached", _on_finale_reached)


func is_start_playing() -> bool:
	return _start.playing


func is_checkpoint_playing() -> bool:
	return _checkpoint.playing


func is_finale_playing() -> bool:
	return _finale.playing


func _disconnect(signal_name: StringName, handler: Callable) -> void:
	if _level.is_connected(signal_name, handler):
		_level.disconnect(signal_name, handler)


func _on_level_started(_checkpoint_id: String) -> void:
	_start.play()


func _on_checkpoint_reached(_index: int, _checkpoint_id: String) -> void:
	_checkpoint.play()


func _on_finale_reached() -> void:
	_finale.play()
