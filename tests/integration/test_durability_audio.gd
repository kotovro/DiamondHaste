extends GdUnitTestSuite
## Звук прочности (coverage-analysis §6, DIA-13/34): треск по стадии, отдельный звук
## разрушения, громкости и дистанция из конфига. Проводка сигналов, а не слышимость.

const CRATE_SCENE := preload("res://scenes/props/training_crate.tscn")


func test_ready_applies_config_to_both_players() -> void:
	var crate := _spawn_crate()
	var audio := _audio(crate)
	var damaged := audio.get_node("Damaged") as AudioStreamPlayer3D
	var destroyed := audio.get_node("Destroyed") as AudioStreamPlayer3D
	assert_float(damaged.volume_db).is_equal(audio.config.damaged_volume_db)
	assert_float(destroyed.volume_db).is_equal(audio.config.destroyed_volume_db)
	assert_float(damaged.max_distance).is_equal(audio.config.max_distance)
	assert_float(destroyed.max_distance).is_equal(audio.config.max_distance)


func test_stage_change_plays_crack_with_stage_pitch() -> void:
	var crate := _spawn_crate()
	var audio := _audio(crate)
	var damaged := audio.get_node("Damaged") as AudioStreamPlayer3D
	_component(crate).stage_changed.emit(
		Durability.Stage.CRITICAL, Durability.Stage.DAMAGED)
	assert_bool(damaged.playing).override_failure_message("треск запущен").is_true()
	assert_float(damaged.pitch_scale).override_failure_message(
		"высота берётся по стадии из конфига").is_equal_approx(
			audio.config.pitch_for(Durability.Stage.CRITICAL), 0.001)


func test_broken_stage_does_not_play_the_crack() -> void:
	var crate := _spawn_crate()
	var damaged := _audio(crate).get_node("Damaged") as AudioStreamPlayer3D
	_component(crate).stage_changed.emit(Durability.Stage.BROKEN, Durability.Stage.CRITICAL)
	assert_bool(damaged.playing).override_failure_message(
		"у разрушения свой звук, треск не дублируется").is_false()


func test_destroyed_event_plays_destruction_sound() -> void:
	var crate := _spawn_crate()
	var destroyed := _audio(crate).get_node("Destroyed") as AudioStreamPlayer3D
	assert_bool(destroyed.playing).is_false()
	_component(crate).destroyed.emit()
	assert_bool(destroyed.playing).override_failure_message(
		"разрушение звучит").is_true()


func test_restored_event_is_silent() -> void:
	var crate := _spawn_crate()
	var audio := _audio(crate)
	var damaged := audio.get_node("Damaged") as AudioStreamPlayer3D
	var destroyed := audio.get_node("Destroyed") as AudioStreamPlayer3D
	_component(crate).restored.emit()
	assert_bool(damaged.playing).override_failure_message(
		"восстановление не трещит").is_false()
	assert_bool(destroyed.playing).is_false()


func _spawn_crate() -> Node3D:
	var crate := auto_free(CRATE_SCENE.instantiate()) as Node3D
	add_child(crate)
	return crate


func _audio(crate: Node3D) -> DurabilityAudio:
	return crate.get_node("DurabilityAudio") as DurabilityAudio


func _component(crate: Node3D) -> DurabilityComponent:
	var component := DurabilityComponent.of(crate)
	assert_object(component).override_failure_message("у ящика есть прочность").is_not_null()
	return component
