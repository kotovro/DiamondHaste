extends GdUnitTestSuite
## Компонент вида от третьего лица (DIA-57): камера — отдельный компонент персонажа,
## Player ничего не знает про мышь и наклон, только делегирует базис вида.
## DIA-1: ближе порога своя модель не рисуется; напарник пружину не сжимает
## (decision-02 = B), а его модель гаснет, когда камера проходит сквозь него.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const DIAMOND_SCENE := preload("res://scenes/props/diamond.tscn")


## Уровень-двойник: только сигналы, на которые подписываются PlayerRagdoll и CaughtFeedback.
class FakeLevel:
	extends Node

	signal alarm_started(cause: int, actor_id: int)
	signal section_reset(section_id: String)


func before_test() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	add_child(auto_free(TestWorld.make_floor(80.0)))


func after_test() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func test_player_has_camera_component_with_rules() -> void:
	var player := _spawn_player(1)
	assert_object(player.view).override_failure_message("у Player нет компонента Camera").is_not_null()
	assert_object(player.view.rules).override_failure_message("CameraRules не созданы").is_not_null()


func test_owner_camera_is_current() -> void:
	var player := _spawn_player(1)
	assert_bool(player.view.is_active()).override_failure_message("у владельца вид включён").is_true()
	assert_bool(player.view.camera.current).override_failure_message("камера владельца текущая").is_true()


func test_foreign_player_camera_is_off() -> void:
	# Локальный пир в тесте — 1, значит у персонажа «2» вид выключен.
	var player := _spawn_player(2)
	assert_bool(player.view.is_active()).override_failure_message("у чужого персонажа вид выключен").is_false()
	assert_bool(player.view.camera.current).is_false()


func test_start_pitch_comes_from_config() -> void:
	var player := _spawn_player(1)
	assert_float(player.view.pitch()).is_equal_approx(player.view.rules.start_pitch(), 0.0001)


func test_look_rotates_view_and_clamps_pitch() -> void:
	var player := _spawn_player(1)
	player.view.look(Vector2(100.0, 0.0))
	assert_float(player.view.yaw()).is_equal_approx(-0.3, 0.0001)
	player.view.look(Vector2(0.0, -10000.0))
	assert_float(player.view.pitch()).is_equal_approx(player.view.rules.pitch_max(), 0.0001)


func test_view_basis_follows_yaw() -> void:
	var player := _spawn_player(1)
	var before := player.view_basis()
	player.view.look(Vector2(-300.0, 0.0))
	assert_bool(player.view_basis().is_equal_approx(before)) \
		.override_failure_message("поворот мыши должен менять базис вида").is_false()


func test_forward_direction_is_horizontal_at_zero_pitch() -> void:
	# DIA-60: forward_direction() — «вперёд из вида», включая наклон (Д3). Горизонталь
	# проверяется как в плане: наклон 0 → вертикальной составляющей нет.
	var player := _spawn_player(1)
	var view := player.view
	if not _require_forward_direction(view):
		return
	_set_pitch(player, 0.0)
	var forward: Vector3 = view.call(&"forward_direction")
	assert_float(absf(forward.y)) \
		.override_failure_message("К4: при наклоне 0 forward_direction() горизонтален (y = %.4f)" % forward.y) \
		.is_less(0.001)
	assert_vector(forward) \
		.override_failure_message("К4: горизонталь forward_direction() — это -Z вида (а не его +Z)") \
		.is_equal_approx(Vector3(0.0, 0.0, -1.0), Vector3.ONE * 0.001)


func test_forward_direction_drops_when_looking_down() -> void:
	# План: «опускается при взгляде вниз (look с положительным relative.y)».
	var player := _spawn_player(1)
	var view := player.view
	if not _require_forward_direction(view):
		return
	_set_pitch(player, 0.0)
	var level: Vector3 = view.call(&"forward_direction")
	view.look(Vector2(0.0, 100.0))
	var down: Vector3 = view.call(&"forward_direction")
	assert_float(down.y) \
		.override_failure_message("К4: положительный relative.y смотрит вниз — forward_direction() опускается (%.3f против %.3f)" \
			% [down.y, level.y]) \
		.is_less(level.y - 0.05)
	view.look(Vector2(0.0, 100.0))
	var lower: Vector3 = view.call(&"forward_direction")
	assert_float(lower.y) \
		.override_failure_message("К4: чем ниже взгляд, тем ниже forward_direction() (%.3f против %.3f)" % [lower.y, down.y]) \
		.is_less(down.y)


func test_forward_direction_matches_view_axis_and_stays_normalized() -> void:
	# Контракт плана: forward_direction() = -spring_arm.global_basis.z, нормализован.
	var player := _spawn_player(1)
	var view := player.view
	if not _require_forward_direction(view):
		return
	var looks: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(137.0, -61.0),
		Vector2(-240.0, 33.0),
		Vector2(90.0, 1000.0),
		Vector2(-1000.0, -1000.0),
	]
	for relative: Vector2 in looks:
		view.look(relative)
		var forward: Vector3 = view.call(&"forward_direction")
		assert_float(forward.length()) \
			.override_failure_message("контракт: forward_direction() всегда нормализован (look %s → %.4f)" \
				% [relative, forward.length()]) \
			.is_equal_approx(1.0, 0.0001)
		assert_vector(forward) \
			.override_failure_message("контракт: forward_direction() — это -spring_arm.global_basis.z (look %s)" % relative) \
			.is_equal_approx((-view.spring_arm.global_basis.z).normalized(), Vector3.ONE * 0.0001)


func test_camera_follows_player_position() -> void:
	# Регресс: Pivot под родителем не-Node3D становится top-level, и камера «активна»,
	# но стоит в начале координат. Камера обязана ехать за персонажем.
	var player := _spawn_player(1)
	player.global_position = Vector3(5.0, 0.0, -3.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var camera_position := player.view.camera.global_position
	assert_bool(camera_position.distance_to(player.global_position) < 6.0) \
		.override_failure_message("камера должна быть рядом с персонажем, а не в начале координат") \
		.is_true()
	assert_float(camera_position.z).override_failure_message("камера стоит за спиной") \
		.is_greater(player.global_position.z)


func test_partner_does_not_compress_spring() -> void:
	var player := _spawn_player(1)
	var partner := _spawn_player(2, Vector3(0.0, 0.0, 1.5))
	await _settle()
	assert_int(partner.collision_layer) \
		.override_failure_message("напарник на слое players (2) — иначе тест ничего не проверяет") \
		.is_equal(2)
	assert_float(player.view.view_distance()) \
		.override_failure_message("напарник не сжимает пружину: маска — только world (decision-02 B)") \
		.is_equal_approx(player.view.spring_arm.spring_length, 0.01)


func test_camera_stops_at_min_spring_length_at_wall() -> void:
	var player := _spawn_player(1)
	_add_wall(0.5)
	await _settle()
	var min_length: float = player.view.config.min_spring_length
	assert_float(player.view.view_distance()) \
		.override_failure_message("К1: у стены пружина останавливается на минимуме из конфига (%.2f м)" % min_length) \
		.is_equal_approx(min_length, 0.001)
	assert_float(player.view.camera.global_position.distance_to(player.view.pivot.global_position)) \
		.override_failure_message("К1: камера не подходит к точке опоры ближе минимума") \
		.is_greater_equal(min_length - 0.001)


func test_camera_returns_to_full_length_in_the_open() -> void:
	var player := _spawn_player(1)
	var wall := _add_wall(0.5)
	await _settle()
	assert_float(player.view.view_distance()) \
		.override_failure_message("сценарий: у стены пружина сжата") \
		.is_less(player.view.spring_arm.spring_length)
	wall.queue_free()
	await _settle()
	assert_float(player.view.view_distance()) \
		.override_failure_message("К1/К5: в открытом месте пружина распрямляется") \
		.is_equal_approx(player.view.spring_arm.spring_length, 0.01)


func test_self_model_hides_when_camera_is_pressed() -> void:
	var player := _spawn_player(1)
	_add_wall(0.5)
	await _settle()
	assert_bool(player.is_model_visible()) \
		.override_failure_message("К6: ближе порога своя модель не рисуется") \
		.is_false()
	assert_bool(player.pose.visible) \
		.override_failure_message("гаснет узел Body/Pose целиком (plan.md, «Как прячется модель»)") \
		.is_false()


func test_self_model_is_back_when_camera_is_far() -> void:
	var player := _spawn_player(1)
	await _settle()
	assert_bool(player.is_model_visible()) \
		.override_failure_message("К6: дальше порога модель обычная") \
		.is_true()
	assert_bool(player.pose.visible).is_true()


func test_partner_model_hides_when_camera_is_close() -> void:
	var player := _spawn_player(1)
	var partner := _spawn_player(2, Vector3(0.0, 0.0, 0.8))
	_add_wall(0.5)
	await _settle()
	assert_float(player.view.view_distance()) \
		.override_failure_message("сценарий: камера прижата к минимуму") \
		.is_equal_approx(player.view.config.min_spring_length, 0.01)
	var pass_points: Array[float] = [0.8, 1.2, 1.6, 1.8]
	for z: float in pass_points:
		partner.global_position = Vector3(0.0, 0.0, z)
		await _settle()
		assert_bool(partner.is_model_visible()) \
			.override_failure_message("К7: пока камера проходит сквозь напарника (z = %.1f), его модель не видна" % z) \
			.is_false()


func test_partner_model_is_back_when_camera_is_far() -> void:
	var player := _spawn_player(1)
	var partner := _spawn_player(2, Vector3(0.0, 0.0, 0.8))
	_add_wall(0.5)
	await _settle()
	assert_bool(partner.is_model_visible()) \
		.override_failure_message("сценарий: сначала модель напарника скрыта") \
		.is_false()
	partner.global_position = Vector3(0.0, 0.0, 12.0)
	await _settle()
	assert_bool(partner.is_model_visible()) \
		.override_failure_message("К7: напарник отошёл — его модель вернулась") \
		.is_true()


func test_only_owner_camera_processes() -> void:
	var owner := _spawn_player(1)
	var foreign := _spawn_player(2, Vector3(8.0, 0.0, 8.0))
	_add_wall(0.5)
	await _settle()
	assert_bool(owner.view.is_processing()) \
		.override_failure_message("у владельца персонажа компонент обрабатывает кадр") \
		.is_true()
	assert_bool(foreign.view.is_processing()) \
		.override_failure_message("у не-владельца компонент не обрабатывает кадр (Д3, T-04)") \
		.is_false()
	# С DIA-1 у владельца есть и физический проход (инвариант «камера не ближе минимума»
	# держится в любой момент кадра), поэтому «чужой ничего не делает» проверяется в обеих
	# фазах: иначе физика у не-владельца остаётся незамеченной.
	assert_bool(owner.view.is_physics_processing()) \
		.override_failure_message("у владельца персонажа компонент обрабатывает и физику") \
		.is_true()
	assert_bool(foreign.view.is_physics_processing()) \
		.override_failure_message("у не-владельца компонент не обрабатывает физику (Д3, T-04)") \
		.is_false()
	assert_bool(foreign.is_model_visible()) \
		.override_failure_message("чужой компонент ничего не гасит") \
		.is_true()


func test_deactivating_view_restores_models() -> void:
	var player := _spawn_player(1)
	var partner := _spawn_player(2, Vector3(0.0, 0.0, 0.8))
	_add_wall(0.5)
	await _settle()
	assert_bool(player.is_model_visible()).is_false()
	assert_bool(partner.is_model_visible()).is_false()
	player.view.set_active(false)
	assert_bool(player.is_model_visible()) \
		.override_failure_message("К5: set_active(false) возвращает свою модель") \
		.is_true()
	assert_bool(partner.is_model_visible()) \
		.override_failure_message("К5: set_active(false) возвращает модель напарника") \
		.is_true()


func test_hidden_models_return_when_camera_leaves_the_tree() -> void:
	# План DIA-1, задача 4: `_exit_tree` возвращает видимость всем, кого компонент скрыл.
	var player := _spawn_player(1)
	var partner := _spawn_player(2, Vector3(0.0, 0.0, 0.8))
	_add_wall(0.5)
	await _settle()
	assert_bool(player.is_model_visible()) \
		.override_failure_message("сценарий: камера прижата — своя модель скрыта") \
		.is_false()
	assert_bool(partner.is_model_visible()) \
		.override_failure_message("сценарий: камера прижата — модель напарника скрыта") \
		.is_false()
	remove_child(player)
	assert_bool(player.is_model_visible()) \
		.override_failure_message("К5: выход камеры из дерева возвращает свою модель") \
		.is_true()
	assert_bool(partner.is_model_visible()) \
		.override_failure_message("К5: выход камеры из дерева возвращает модель напарнику") \
		.is_true()


func test_partner_leaving_the_tree_is_not_left_invisible() -> void:
	# План DIA-1, задача 4: исчезнувший напарник не залипает скрытым, а список скрытых
	# продолжает работать — новый напарник гасится по тому же правилу.
	var player := _spawn_player(1)
	var partner := _spawn_player(2, Vector3(0.0, 0.0, 0.8))
	_add_wall(0.5)
	await _settle()
	assert_bool(partner.is_model_visible()) \
		.override_failure_message("сценарий: модель напарника скрыта") \
		.is_false()
	remove_child(partner)
	await _settle()
	assert_bool(partner.is_model_visible()) \
		.override_failure_message("напарник вышел из дерева — видимость вернулась, а не залипла") \
		.is_true()
	var newcomer := _spawn_player(3, Vector3(0.0, 0.0, 0.8))
	await _settle()
	assert_bool(newcomer.is_model_visible()) \
		.override_failure_message("К7: после исчезнувшего напарника новый скрывается как раньше") \
		.is_false()


func test_freed_partner_does_not_break_hidden_models() -> void:
	# План DIA-1, задача 4: проверки `is_instance_valid()`/`is_queued_for_deletion()` не
	# ломают `_hidden_players` — удаление напарника не оставляет чужих моделей скрытыми.
	var player := _spawn_player(1)
	var partner := _spawn_player(2, Vector3(0.0, 0.0, 0.8))
	_add_wall(0.5)
	await _settle()
	assert_bool(partner.is_model_visible()) \
		.override_failure_message("сценарий: модель напарника скрыта") \
		.is_false()
	partner.queue_free()
	await _settle()
	assert_bool(player.is_model_visible()) \
		.override_failure_message("К12: удаление напарника не включает скрытую свою модель") \
		.is_false()
	var newcomer := _spawn_player(3, Vector3(0.0, 0.0, 0.8))
	await _settle()
	assert_bool(newcomer.is_model_visible()) \
		.override_failure_message("К7: новый напарник скрывается — список скрытых не сломан") \
		.is_false()
	player.view.set_active(false)
	assert_bool(newcomer.is_model_visible()) \
		.override_failure_message("К5: set_active(false) возвращает модель и после удаления напарника") \
		.is_true()


func test_model_is_visible_after_respawn() -> void:
	var player := _spawn_player(1)
	_add_wall(0.5)
	await _settle()
	assert_bool(player.is_model_visible()) \
		.override_failure_message("сценарий: у стены модель скрыта") \
		.is_false()
	player.respawn_at(Transform3D(Basis(), Vector3(20.0, 0.0, 0.0)))
	await _settle()
	assert_bool(player.is_model_visible()) \
		.override_failure_message("К5: после чекпоинта модель снова видна") \
		.is_true()
	assert_float(player.view.view_distance()) \
		.override_failure_message("К5: после чекпоинта длина пружины обычная") \
		.is_equal_approx(player.view.spring_arm.spring_length, 0.01)


func test_caught_model_stays_hidden_and_returns_after_reset() -> void:
	var level := auto_free(FakeLevel.new()) as FakeLevel
	add_child(level)
	var player := _spawn_player(1)
	player.ragdoll.bind_level(level)
	player.caught_feedback.bind_level(level)
	_add_wall(0.5)
	await _settle()
	assert_bool(player.is_model_visible()).is_false()
	level.alarm_started.emit(SectionReset.Cause.PLAYER_CAUGHT, player.get_multiplayer_authority())
	await _settle()
	assert_bool(player.ragdoll.is_limp()) \
		.override_failure_message("сценарий поимки: регдолл сработал") \
		.is_true()
	assert_bool(player.caught_feedback.is_showing()) \
		.override_failure_message("сценарий поимки: обратная связь поимки сработала") \
		.is_true()
	assert_bool(player.is_model_visible()) \
		.override_failure_message("К12: поимка не включает скрытую модель обратно") \
		.is_false()
	level.section_reset.emit("cp_0")
	player.respawn_at(Transform3D(Basis(), Vector3(20.0, 0.0, 0.0)))
	await _settle()
	assert_bool(player.is_model_visible()) \
		.override_failure_message("К5: после сброса на открытом месте модель видна") \
		.is_true()


func test_diamond_stays_visible_when_model_is_hidden() -> void:
	var player := _spawn_player(1)
	var diamond := auto_free(DIAMOND_SCENE.instantiate()) as Node3D
	add_child(diamond)
	diamond.global_position = player.get_hold_transform().origin
	_add_wall(0.5)
	await _settle()
	assert_bool(player.is_model_visible()) \
		.override_failure_message("сценарий: модель скрыта прижатой камерой") \
		.is_false()
	assert_bool(player.is_ancestor_of(diamond)) \
		.override_failure_message("алмаз — отдельный узел, а не часть модели (Д4)") \
		.is_false()
	assert_bool(diamond.is_visible_in_tree()) \
		.override_failure_message("К11/Д4: алмаз в руках виден и при скрытой модели") \
		.is_true()


func test_near_plane_comes_from_the_config() -> void:
	var player := _spawn_player(1)
	assert_float(player.view.camera.near) \
		.override_failure_message("К4: near камеры применён из config.near_plane") \
		.is_equal_approx(player.view.config.near_plane, 0.0001)
	var config := (player.view.config as CameraConfig).duplicate() as CameraConfig
	config.near_plane = 0.031
	player.view.config = config
	player.view.apply_config()
	assert_float(player.view.camera.near) \
		.override_failure_message("near берётся из конфига, а не зашит в сцену или код") \
		.is_equal_approx(0.031, 0.0001)


func test_config_change_changes_behaviour() -> void:
	var player := _spawn_player(1)
	_add_wall(1.5)
	await _settle()
	var baseline: float = player.view.view_distance()
	assert_float(baseline) \
		.override_failure_message("сценарий: у стены пружина короче максимума") \
		.is_less(player.view.spring_arm.spring_length)
	var config := (player.view.config as CameraConfig).duplicate() as CameraConfig
	player.view.config = config
	config.min_spring_length = baseline + 0.4
	player.view.apply_config()
	await _settle()
	assert_float(player.view.view_distance()) \
		.override_failure_message("К3: min_spring_length из конфига задаёт длину пружины") \
		.is_equal_approx(config.min_spring_length, 0.01)
	config.hide_self_distance = 0.0
	player.view.apply_config()
	await _settle()
	assert_bool(player.is_model_visible()) \
		.override_failure_message("порог 0 не гасит модель, когда камера снаружи тела") \
		.is_true()
	config.hide_self_distance = 100.0
	player.view.apply_config()
	await _settle()
	assert_bool(player.is_model_visible()) \
		.override_failure_message("К3: hide_self_distance из конфига гасит модель") \
		.is_false()


func test_config_copy_does_not_leak_between_players() -> void:
	var first := _spawn_player(1)
	var second := _spawn_player(2, Vector3(6.0, 0.0, 6.0))
	var second_radius := (second.view.spring_arm.shape as SphereShape3D).radius
	var second_near := second.view.camera.near
	var config := (first.view.config as CameraConfig).duplicate() as CameraConfig
	config.spring_radius = second_radius + 0.5
	config.near_plane = 0.2
	first.view.config = config
	first.view.apply_config()
	assert_float((first.view.spring_arm.shape as SphereShape3D).radius) \
		.override_failure_message("свой радиус сферы применяется из копии конфига") \
		.is_equal_approx(config.spring_radius, 0.0001)
	assert_float((second.view.spring_arm.shape as SphereShape3D).radius) \
		.override_failure_message("радиус сферы — подресурс сцены: без duplicate() настройка одного персонажа меняет другого") \
		.is_equal_approx(second_radius, 0.0001)
	assert_float(second.view.camera.near) \
		.override_failure_message("near второго персонажа не изменился") \
		.is_equal_approx(second_near, 0.0001)
	assert_bool(first.view.config == second.view.config) \
		.override_failure_message("у первого персонажа отдельная копия конфига") \
		.is_false()


func _spawn_player(id: int, position: Vector3 = Vector3.ZERO) -> Player:
	var player := auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = str(id)
	player.position = position
	add_child(player)
	return player


## Есть ли у вида forward_direction(): DIA-60, контракт PlayerCamera. Тест написан до кода.
func _require_forward_direction(view: PlayerCamera) -> bool:
	var present := view.has_method(&"forward_direction")
	assert_bool(present) \
		.override_failure_message("у PlayerCamera нет forward_direction(): план DIA-60, «Контракты»") \
		.is_true()
	return present


## Наклон вида в заданный угол (рад) через публичный look(): + — вид вверх.
func _set_pitch(player: Player, pitch: float) -> void:
	var sensitivity: float = player.view.rules.sensitivity()
	if sensitivity <= 0.0:
		assert_bool(false) \
			.override_failure_message("у CameraRules нулевая чувствительность: наклон вида не выставить") \
			.is_true()
		return
	player.view.look(Vector2(0.0, (player.view.pitch() - pitch) / sensitivity))
	assert_float(player.view.pitch()) \
		.override_failure_message("подготовка: наклон вида выставлен в %.1f°" % rad_to_deg(pitch)) \
		.is_equal_approx(pitch, 0.001)


## Стена за спиной персонажа: грань на face_z (+Z), слой world — её и видит SpringArm3D.
func _add_wall(face_z: float) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 6.0, 0.4)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0.0, 3.0, face_z + 0.2)
	add_child(auto_free(wall))
	return wall


## Кадры физики для пружины + кадры процесса, в которых компонент ставит камеру и гасит модели.
func _settle() -> void:
	await TestWorld.physics_frames(self, 4)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
