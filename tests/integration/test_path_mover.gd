extends GdUnitTestSuite
## Подвижный лазер (DIA-14): PathMover двигает цель от часов секции, секция раздаёт часы,
## уровень ставит их на паузу и сбрасывает, движущаяся Area3D ловит стоящего игрока.

const MOVING := preload("res://scenes/props/moving_laser_beam.tscn")
const LEVEL := preload("res://scenes/level/test_level.tscn")
const PLAYER := preload("res://scenes/player/player.tscn")


func test_mover_moves_target_by_clock() -> void:
	var root := auto_free(Node3D.new()) as Node3D
	add_child(root)
	var target := auto_free(Node3D.new()) as Node3D
	root.add_child(target)
	var mover := auto_free(PathMover.new()) as PathMover
	mover.target = target
	mover.travel = Vector3(0.0, 0.0, -4.0)
	var config := PathMoverConfig.new()
	config.speed = 2.0
	config.dwell = 0.0
	mover.config = config
	root.add_child(mover)
	var clock := auto_free(SectionClock.new()) as SectionClock
	var now := Time.get_ticks_usec()
	clock.start(now)
	clock.pause(now)
	clock.set_elapsed(1.0, now)
	mover.bind_clock(clock)
	mover._physics_process(0.0)
	assert_bool(target.position.is_equal_approx(Vector3(0.0, 0.0, -2.0))) \
		.override_failure_message("положение — функция времени часов").is_true()


func test_scene_without_section_moves_on_own_clock() -> void:
	# Без секции компонент заводит свои часы и двигает цель от них. Ждём время часов, а не
	# кадры: четыре кадра физики под нагрузкой — не гарантия 4/60 с, поэтому прогон то
	# падал, то проходил (DIA-79). Положение — функция времени часов, его и проверяем.
	var scene := auto_free(MOVING.instantiate()) as Node3D
	add_child(scene)
	var beam := scene.get_node("LaserBeam") as Node3D
	var mover := scene.get_node("PathMover") as PathMover
	var clock := mover.clock()
	assert_object(clock).override_failure_message("без секции у мувера свои часы").is_not_null()
	assert_bool(clock.is_running()).override_failure_message("часы сцены без секции идут").is_true()
	var before := beam.position
	# Время двигаем сами: от реальных кадров зависит, сколько успеет пройти за 4 физических
	# кадра (на быстрой машине это ~40 мс), и тест был бы плавающим.
	clock.set_elapsed(1.0, Time.get_ticks_usec())
	mover._physics_process(0.0)
	assert_float(beam.position.distance_to(before)).override_failure_message(
		"без секции луч едет от собственных часов").is_greater(0.001)
	var own := mover.clock()
	assert_object(own).override_failure_message(
		"без секции компонент заводит свои часы").is_not_null()
	assert_bool(own.is_running()).override_failure_message(
		"свои часы идут без событий уровня").is_true()
	var before := beam.position
	var lived := await TestWorld.clock_seconds(self, own, 0.1)
	assert_bool(lived).override_failure_message(
		"свои часы дожили до 0,1 с: положение — функция времени, а не кадров").is_true()
	await TestWorld.physics_frames(self, 1)
	var moved := beam.position.distance_to(before)
	assert_float(moved).override_failure_message(
		"без секции луч едет от собственных часов: за 0,1 с сдвиг %.3f м" % moved) \
		.is_greater(0.05)


func test_section_binds_its_clock_to_movers() -> void:
	var section := auto_free(SectionRoot.new()) as SectionRoot
	var mover := auto_free(PathMover.new()) as PathMover
	section.add_child(mover)
	add_child(section)
	await TestWorld.physics_frames(self, 1)
	assert_bool(mover.clock() == section.clock).override_failure_message(
		"часы секции — источник времени для подвижных объектов").is_true()


func test_level_pauses_resumes_and_resets_clocks() -> void:
	var level := auto_free(LEVEL.instantiate()) as LevelRoot
	add_child(level)
	await TestWorld.physics_frames(self, 2)
	var section: SectionRoot = level.sections()[0]
	assert_bool(section.clock.is_running()).override_failure_message(
		"в игре часы идут").is_true()
	level._pause_clocks()
	assert_bool(section.clock.is_running()).override_failure_message(
		"в тревоге часы стоят").is_false()
	level._resume_clocks()
	assert_bool(section.clock.is_running()).is_true()
	section.reset_clock()
	assert_float(section.clock.elapsed_now()).override_failure_message(
		"после сброса секция начинает с нуля").is_less(0.1)


func test_obstacles_are_armed_after_delay() -> void:
	var level := auto_free(LEVEL.instantiate()) as LevelRoot
	var config := (level.config as SectionConfig).duplicate() as SectionConfig
	config.arm_delay = 0.05
	level.config = config
	add_child(level)
	level._start_clocks()
	var laser := _first_laser(level)
	assert_bool(laser.touch.armed).override_failure_message(
		"сразу после старта препятствия ещё не взведены").is_false()
	await TestWorld.physics_frames(self, 10)
	assert_bool(laser.touch.armed).override_failure_message(
		"после паузы препятствия взводятся").is_true()
	level._arm_sections_after_delay()
	assert_bool(laser.touch.armed).override_failure_message(
		"сброс не взводит луч мгновенно").is_false()
	await TestWorld.physics_frames(self, 10)
	assert_bool(laser.touch.armed).override_failure_message(
		"после паузы луч снова опасен").is_true()


func _first_laser(level: LevelRoot) -> LaserBeam:
	for section: SectionRoot in level.sections():
		for node: Node in section.find_children("*", "", true, false):
			if node is LaserBeam:
				return node as LaserBeam
	return null


func test_moving_beam_trips_standing_player() -> void:
	add_child(auto_free(TestWorld.make_floor(20.0)))
	var scene := auto_free(MOVING.instantiate()) as Node3D
	add_child(scene)
	scene.global_position = Vector3(6.0, 0.0, 6.0)
	var beam := scene.get_node("LaserBeam") as LaserBeam
	var player := auto_free(PLAYER.instantiate()) as Player
	player.name = "1"
	add_child(player)
	await TestWorld.physics_frames(self, 2)
	assert_bool(beam.is_tripped()).override_failure_message(
		"пока луч далеко — касания нет").is_false()
	scene.global_position = Vector3.ZERO
	await TestWorld.physics_frames(self, 4)
	assert_bool(beam.is_tripped()).override_failure_message(
		"движущаяся Area3D ловит стоящего игрока").is_true()
