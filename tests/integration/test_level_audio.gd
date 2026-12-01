extends GdUnitTestSuite
## Звук уровня (DIA-31): начало, чекпоинт и финал играют по событиям уровня,
## звук не идёт по сети и живёт на шине SFX (docs/audio/SOUND.md).

const LEVEL_SCENE := preload("res://scenes/level/test_level.tscn")

var level: LevelRoot
var audio: LevelAudio


func before_test() -> void:
	level = auto_free(LEVEL_SCENE.instantiate()) as LevelRoot
	add_child(level)
	audio = level.get_node("LevelAudio") as LevelAudio


func test_level_has_level_audio() -> void:
	assert_object(audio).override_failure_message("в уровне есть узел LevelAudio").is_not_null()
	assert_array(level.checkpoints()).is_not_empty()


func test_level_start_plays_start_sound() -> void:
	assert_bool(level.start_level(0)).is_true()
	assert_bool(audio.is_start_playing()).override_failure_message("начало уровня звучит").is_true()


func test_checkpoint_plays_checkpoint_sound() -> void:
	level.checkpoint_reached.emit(1, "steps")
	assert_bool(audio.is_checkpoint_playing()).override_failure_message("знак чекпоинта звучит").is_true()


func test_finale_plays_finale_sound() -> void:
	level.finale_reached.emit()
	assert_bool(audio.is_finale_playing()).override_failure_message("финал звучит").is_true()


func test_players_use_sfx_bus() -> void:
	for child: Node in audio.get_children():
		if child is AudioStreamPlayer:
			assert_str(str((child as AudioStreamPlayer).bus)).override_failure_message("шина SFX").is_equal("SFX")


func test_audio_has_no_rpc() -> void:
	var rpc_config: Variant = (audio.get_script() as Script).get_rpc_config()
	assert_bool(rpc_config is Dictionary).override_failure_message("RPC-конфиг скрипта читается").is_true()
	if rpc_config is Dictionary:
		assert_array((rpc_config as Dictionary).keys()) \
			.override_failure_message("звук не идёт по сети: у LevelAudio нет @rpc-методов").is_empty()
