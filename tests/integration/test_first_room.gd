extends GdUnitTestSuite
## Уровень после F-004 — три секции по маршруту: парадный холл банка (bank_hall),
## операционный зал (operations_hall) и выход (bank_exit). Здесь состав уровня и секций,
## чекпоинты, поворот точек появления, проход между холлом и залом, свободный коридор зала,
## зазор от лучей, покой алмаза и подключение уровня в main.tscn (card.md К1–К4,
## plan.md «Тесты»).
##
## Сцены фичи собираются параллельно с этим тестом, поэтому уровень грузится по пути через
## load() по UID, а не preload(): пока файла нет, тест падает с понятным сообщением, а не роняет
## разбор всего сьюта (Parse Error).

const LEVEL_PATH := "res://scenes/level/first_room.tscn"
const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const FIRST_SECTION_ID := "bank_hall"
const MIDDLE_SECTION_ID := "operations_hall"
const FINAL_SECTION_ID := "bank_exit"
## Маршрут ограбления в порядке прохождения — тот же, что в сейвах (saves.md §2).
const ROUTE_ORDER := [FIRST_SECTION_ID, MIDDLE_SECTION_ID, FINAL_SECTION_ID]

## Слой физики world (project.godot, layer_names).
const WORLD_LAYER := 1
## Сечения зала банка для проверки прохода: старт у сейфовой двери, середина, выход.
const PASSAGE_SECTIONS := [-13.0, 0.0, 13.0]
## Поперечный луч на высоте 0,5 м: лазеры — Area3D на слое 0, луч их не ловит.
const PASSAGE_HEIGHT := 0.5
const PASSAGE_FROM_X := -8.5
const PASSAGE_TO_X := 8.5
## Ряд колонн на x = ±5,6 (⌀0,9…1,2): допустимое попадание — поверхность колонны.
const COLUMN_NEAR_X := 5.0
const COLUMN_FAR_X := 6.2
const COLUMN_TOLERANCE := 0.02
## Луч продвигается за попадание, чтобы за колонной не спряталась стена во всю ширину зала.
const RAY_ADVANCE := 0.05
const MAX_RAY_STEPS := 512

## Проём холл → операционный зал: 3,8 м в стене z = 15…15,5, открыт, без двери.
## Луч идёт по z на высоте 0,6 м по центру и у краёв проёма.
const OPENING_HEIGHT := 0.6
const OPENING_XS := [-1.2, 0.0, 1.2]
const OPENING_FROM_Z := 14.0
const OPENING_TO_Z := 17.0

## Свободный коридор операционного зала: мебель (стойки, пульты, щиты) в сечении стоять
## может, но непрерывная полоса поперёк зала должна оставаться проходимой — не меньше 2,5 м
## (игрок ⌀0,7 м, запас на камеру и на двоих). Стойки стоят на |x| ≥ 6,2, поэтому полоса
## ищется по x = ±6,0.
const CORRIDOR_SECTIONS := [18.0, 20.5, 23.0, 25.5, 28.0, 30.5, 33.0, 35.5, 37.0, 38.0]
const CORRIDOR_HEIGHT := 0.5
const CORRIDOR_FROM_X := -6.0
const CORRIDOR_TO_X := 6.0
## Шаг сетки лучей вдоль x и глубина полосы вдоль z (лучи вперёд и назад от сечения).
const CORRIDOR_STEP := 0.1
const CORRIDOR_DEPTH := 1.2
## Минимальная ширина прохода, м.
const CORRIDOR_MIN_WIDTH := 2.5

## Точки появления не поворачивают персонажа: Player.respawn_at ставит корень по
## Checkpoint.spawn_point() целиком (player.gd), поэтому поворот точки развернул бы камеру
## игрока после старта и первого сброса. Допуск 0,001 по базису — это ≈ 0,06°.
const SPAWN_ROTATION_TOLERANCE := 0.001

## Позднее подключение: персонаж второго игрока появляется уже после рассылки
## `_apply_level_started`, и точку ему обязан раздать уровень (`place_local_player`), а не
## запасные `spawn_points` первой комнаты (иначе выбравший старт во второй комнате гость
## оказывался в холле).
const PLAYER_SCENE_PATH := "res://scenes/player/player.tscn"
## Допуск позиции персонажа на точке чекпоинта, м.
const CHECKPOINT_SPAWN_TOLERANCE := 0.6
## Запасные spawn_points уровня стоят в первой комнате (z ≈ −9,5): персонаж не должен
## оказаться ближе этого расстояния к ним после старта со второго чекпоинта.
const FALLBACK_SPAWN_MIN_DISTANCE := 10.0


## Секции в порядке прохождения: bank_hall → operations_hall → bank_exit, ID непусты и
## уникальны (saves.md §2).
func test_level_has_three_sections_in_route_order() -> void:
	var level := _open_level()
	if level == null:
		return
	var sections := _group_under(level, "sections")
	assert_int(sections.size()).override_failure_message(
		"в first_room три секции: bank_hall → operations_hall → bank_exit (plan.md, «Уровень»)"
	).is_equal(3)
	var ids: Array[String] = []
	for section: Node in sections:
		var section_id := str(section.get("section_id"))
		assert_str(section_id).override_failure_message(
			"у секции %s пустой section_id (saves.md §2)" % str(section.name)
		).is_not_empty()
		assert_bool(ids.has(section_id)).override_failure_message(
			"section_id «%s» повторяется — маршрут чекпоинтов неоднозначен (saves.md §2)"
			% section_id
		).is_false()
		ids.append(section_id)
	assert_array(ids).override_failure_message(
		"секции в порядке прохождения: [«bank_hall», «operations_hall», «bank_exit»]"
	).is_equal(ROUTE_ORDER)


## У каждой секции свой чекпоинт, финальный — только у bank_exit; в холле и в операционном
## зале есть препятствия и хотя бы один подвижный объект (К1, К4; plan.md «Препятствия»,
## game-flow.md §3).
func test_sections_have_one_checkpoint_and_hall_has_obstacles() -> void:
	var level := _open_level()
	if level == null:
		return
	var sections := _group_under(level, "sections")
	var checkpoints := _group_under(level, "checkpoints")
	assert_int(checkpoints.size()).override_failure_message(
		"чекпоинтов три — по одному у каждой секции (bank_hall, operations_hall, bank_exit)"
	).is_equal(3)
	var finale_sections: Array[String] = []
	for section: Node in sections:
		var own: Array[Node] = []
		for checkpoint: Node in checkpoints:
			if section.is_ancestor_of(checkpoint):
				own.append(checkpoint)
		var section_id := str(section.get("section_id"))
		assert_int(own.size()).override_failure_message(
			"у секции %s ровно один чекпоинт" % section_id
		).is_equal(1)
		for checkpoint: Node in own:
			if bool(checkpoint.get("is_finale")):
				finale_sections.append(section_id)
	assert_array(finale_sections).override_failure_message(
		"is_finale только у чекпоинта последней секции bank_exit (game-flow.md §3)"
	).is_equal([FINAL_SECTION_ID])

	var bank_hall := _section_with_id(sections, FIRST_SECTION_ID)
	assert_object(bank_hall).override_failure_message(
		"в уровне есть секция bank_hall"
	).is_not_null()
	var operations_hall := _section_with_id(sections, MIDDLE_SECTION_ID)
	assert_object(operations_hall).override_failure_message(
		"в уровне есть секция operations_hall (plan.md, «Уровень»)"
	).is_not_null()
	if bank_hall == null or operations_hall == null:
		return
	_assert_section_obstacles(bank_hall, FIRST_SECTION_ID, 4, 1)
	_assert_section_obstacles(operations_hall, MIDDLE_SECTION_ID, 10, 1)


## Проём холл → операционный зал открыт: в стене z = 15…15,5 нет преграды ни по центру
## 3,8-метрового проёма, ни у его краёв (x = 0 и ±1,2) — двери на улицу переехали в конец
## зала (К2; plan.md, «Габариты и расстановка»).
func test_passage_between_hall_and_operations_hall_is_open() -> void:
	var level := _open_level()
	if level == null:
		return
	# Дождаться, пока физика зарегистрирует коллизии только что добавленной сцены.
	await TestWorld.physics_frames(self, 2)
	var space := level.get_world_3d().direct_space_state
	var problems: Array[String] = []
	for x: float in OPENING_XS:
		var hit := _cast_ray(
			space,
			Vector3(x, OPENING_HEIGHT, OPENING_FROM_Z),
			Vector3(x, OPENING_HEIGHT, OPENING_TO_Z)
		)
		if hit.is_empty():
			continue
		var point: Vector3 = hit["position"]
		problems.append("x = %.1f: %s в z = %.2f" % [x, _hit_owner_name(hit), point.z])
	assert_bool(problems.is_empty()).override_failure_message(
		"проём между холлом и операционным залом должен быть открыт, стены поперёк нет: %s (К2)"
		% "; ".join(problems)
	).is_true()


## Свободный коридор операционного зала: мебель в сечениях стоять может, но в каждом
## сечении обязана остаться непрерывная свободная полоса не меньше 2,5 м. В сечении z
## лучи идут по сетке x с шагом 0,1 м на высоте 0,5 м полосой ±1,2 м вдоль z; свободен
## луч, который не попал в статичную геометрию (слой world). Отдельно важны сечения
## z = 23,0 (перед решёткой) и z = 37,0 (перед дверями) — они в списке и проверяются теми
## же правилами (К3; plan.md, «Габариты и расстановка»).
func test_operations_hall_has_free_corridor() -> void:
	var level := _open_level()
	if level == null:
		return
	# Дождаться, пока физика зарегистрирует коллизии только что добавленной сцены.
	await TestWorld.physics_frames(self, 2)
	var space := level.get_world_3d().direct_space_state
	for z: float in CORRIDOR_SECTIONS:
		var widest := 0.0
		var widest_left := ""
		var widest_right := ""
		for span: Dictionary in _corridor_spans(space, z):
			var width := float(span["width"])
			if width <= widest:
				continue
			widest = width
			widest_left = str(span["left"])
			widest_right = str(span["right"])
		assert_float(widest).override_failure_message(
			"в сечении z = %.1f ширина прохода %.1f м, нужно ≥ %.1f м%s (К3)"
			% [z, widest, CORRIDOR_MIN_WIDTH, _corridor_edges(widest_left, widest_right)]
		).is_greater_equal(CORRIDOR_MIN_WIDTH)


## Точки появления не поворачивают персонажа: Player.respawn_at ставит корень по
## Checkpoint.spawn_point() целиком (player.gd), поэтому поворот точки развернул бы камеру
## после старта и первого сброса — владелец видел это как инвертированную анимацию ходьбы
## (plan.md, «Грабли: поворот точки появления»).
func test_spawn_points_do_not_rotate_player() -> void:
	var level := _open_level()
	if level == null:
		return
	var places := _spawn_point_nodes(level)
	assert_int(places.size()).override_failure_message(
		"на уровне есть точки появления: spawn_points и SpawnHost/SpawnClient чекпоинтов"
	).is_greater(0)
	for place: Dictionary in places:
		var point: Node3D = place["node"]
		var basis := point.global_transform.basis
		var deviation := 0.0
		for axis: int in range(3):
			deviation = maxf(deviation, basis[axis].distance_to(Basis.IDENTITY[axis]))
		var angle := rad_to_deg(basis.get_rotation_quaternion().get_angle())
		assert_float(deviation).override_failure_message(
			"%s повёрнут на %.1f°: после сброса камера развернётся — точки появления не поворачиваем (plan.md, «Грабли: поворот точки появления»)"
			% [str(place["label"]), angle]
		).is_less_equal(SPAWN_ROTATION_TOLERANCE)


## Позднее подключение: персонаж второго игрока появляется уже после рассылки
## `_apply_level_started`, поэтому точку ему раздаёт сборка через `place_local_player` —
## текущий чекпоинт, а не запасные `spawn_points` уровня у первого чекпоинта (иначе гость,
## выбравший старт во второй комнате, оказывался в холле; main.gd, `_on_player_ready`).
func test_late_join_lands_on_current_checkpoint() -> void:
	# Идём тем же путём, что реальная сборка: Main поднимает уровень, хост выбирает старт
	# со второй комнаты, и только потом появляется персонаж второго игрока.
	var main_packed := load(ResourceUID.path_to_uid(MAIN_SCENE_PATH)) as PackedScene
	assert_object(main_packed).override_failure_message(
		"нет сцены сборки %s" % MAIN_SCENE_PATH
	).is_not_null()
	if main_packed == null:
		return
	var main := main_packed.instantiate()
	auto_free(main)
	add_child(main)
	# Дождаться _ready сборки: она подписывается на появление персонажей.
	await TestWorld.physics_frames(self, 2)

	var level := main.get_node_or_null("Level") as LevelRoot
	var players := main.get_node_or_null("Players") as Node3D
	assert_object(level).override_failure_message("в main.tscn нет основного уровня").is_not_null()
	assert_object(players).override_failure_message("в main.tscn нет узла Players").is_not_null()
	if level == null or players == null:
		return

	# Хост выбрал старт со второй комнаты — до появления персонажа второго игрока.
	assert_bool(level.start_level(1)).override_failure_message(
		"уровень должен принять старт с чекпоинта 1"
	).is_true()
	await TestWorld.physics_frames(self, 2)

	var player_packed := load(ResourceUID.path_to_uid(PLAYER_SCENE_PATH)) as PackedScene
	assert_object(player_packed).override_failure_message(
		"нет сцены персонажа %s" % PLAYER_SCENE_PATH
	).is_not_null()
	if player_packed == null:
		return
	var player := player_packed.instantiate() as Node3D
	assert_object(player).override_failure_message(
		"%s не инстанцируется" % PLAYER_SCENE_PATH
	).is_not_null()
	if player == null:
		return
	# Имя задаёт владельца: Player._enter_tree берёт authority из имени (так же main.gd).
	player.name = "1"
	auto_free(player)
	players.add_child(player, true)
	# Персонаж ставит себя в _ready (запасная группа spawn_points), затем сборка — на чекпоинт.
	await get_tree().process_frame
	await TestWorld.physics_frames(self, 2)

	var checkpoint := level.checkpoint_at(level.current_index())
	assert_object(checkpoint).override_failure_message(
		"уровень должен знать текущий чекпоинт — зал (plan.md, «Уровень»)"
	).is_not_null()
	if checkpoint == null:
		return
	var expected: Vector3 = checkpoint.spawn_point(player.get_multiplayer_authority()).origin
	var actual := player.global_position
	var offset := actual.distance_to(expected)
	assert_float(offset).override_failure_message(
		"подключившийся персонаж должен встать на чекпоинт зала (z ≈ 17,8), а не на запасные spawn_points (z ≈ −9,5): до точки чекпоинта %.2f м"
		% offset
	).is_less_equal(CHECKPOINT_SPAWN_TOLERANCE)

	var fallback: Array[Node] = _group_under(main, "spawn_points")
	assert_int(fallback.size()).override_failure_message(
		"у уровня есть запасные spawn_points (группа spawn_points)"
	).is_greater(0)
	var nearest := INF
	for point: Node in fallback:
		if point is Node3D:
			nearest = minf(nearest, actual.distance_to((point as Node3D).global_position))
	assert_float(nearest).override_failure_message(
		"персонаж встал у запасных spawn_points первой комнаты (z ≈ −9,5): до них %.2f м, а должен быть дальше %.1f м"
		% [nearest, FALLBACK_SPAWN_MIN_DISTANCE]
	).is_greater(FALLBACK_SPAWN_MIN_DISTANCE)


## Точки появления (группа spawn_points и SpawnHost/SpawnClient всех чекпоинтов) и алмаз
## дальше beam_thickness / 2 + 1 м от каждого луча (К4; как К13 в test_test_level.gd).
func test_spawn_points_and_diamond_are_clear_of_beams() -> void:
	var level := _open_level()
	if level == null:
		return
	var beams: Array[Node] = []
	for node: Node in _group_under(level, "obstacles"):
		if node.has_method("get_beam_segment"):
			beams.append(node)
	assert_int(beams.size()).override_failure_message(
		"в first_room есть хотя бы один луч (get_beam_segment)"
	).is_greater(0)
	if beams.is_empty():
		return

	var places := _spawn_places(level)
	var diamond := _diamond_in(level)
	assert_object(diamond).override_failure_message(
		"на уровне есть алмаз в группе diamond (plan.md, «Уровень»)"
	).is_not_null()
	if diamond != null:
		places.append({"name": "Diamond", "position": diamond.global_position})
	if places.is_empty():
		return

	for beam: Node in beams:
		var segment: PackedVector3Array = beam.call("get_beam_segment")
		var config: Resource = beam.get("config")
		assert_object(config).override_failure_message(
			"у луча %s есть config (obstacles.md §1)" % str(beam.name)
		).is_not_null()
		if config == null:
			continue
		var clearance: float = float(config.get("beam_thickness")) / 2.0 + 1.0
		for place: Dictionary in places:
			var position: Vector3 = place["position"]
			var closest := Geometry3D.get_closest_point_to_segment(position, segment[0], segment[1])
			var distance := closest.distance_to(position)
			assert_float(distance).override_failure_message(
				"%s в %.2f м от луча %s, нужно больше %.2f м (К4)"
				% [str(place["name"]), distance, str(beam.name), clearance]
			).is_greater(clearance)


## Алмаз стоит на полу с первого кадра: за 2 с физики не смещается больше 0,1 м и не теряет
## прочность (К3 у F-002, plan.md «Тесты»).
func test_diamond_rests_on_floor_without_damage() -> void:
	var level := _open_level()
	if level == null:
		return
	var diamond := _diamond_in(level)
	assert_object(diamond).override_failure_message(
		"на уровне есть алмаз в группе diamond"
	).is_not_null()
	if diamond == null:
		return
	var start := diamond.global_position
	await TestWorld.physics_frames(self, 120)
	var moved := diamond.global_position.distance_to(start)
	assert_float(moved).override_failure_message(
		"алмаз лежит на ковре, а не висит над полом: сдвиг %.3f м за 2 с (К3 F-002)" % moved
	).is_less(0.1)
	assert_float(diamond.durability_value).override_failure_message(
		"за 2 с покоя прочность алмаза не меняется (К3 F-002)"
	).is_equal(diamond.max_durability())


## Поперечный проход в трёх сечениях зала банка: от ряда колонн до стены и между рядами нет
## стены во всю ширину зала. Годится только попадание в колонну (|x| 5,0…6,2 м); попадание
## в средний коридор (|x| < 5,0) или в боковой проход (|x| > 6,2) — это застрявшая стена или
## дверь поперёк зала (К4 F-002, plan.md «Тесты»).
func test_hall_has_free_passage_in_three_cross_sections() -> void:
	var level := _open_level()
	if level == null:
		return
	# Дождаться, пока физика зарегистрирует коллизии только что добавленной сцены.
	await TestWorld.physics_frames(self, 2)
	var space := level.get_world_3d().direct_space_state
	for z: float in PASSAGE_SECTIONS:
		var problems: Array[String] = []
		for hit: Dictionary in _sweep_along_x(space, z):
			var point: Vector3 = hit["position"]
			var abs_x := absf(point.x)
			if abs_x < COLUMN_NEAR_X - COLUMN_TOLERANCE \
					or abs_x > COLUMN_FAR_X + COLUMN_TOLERANCE:
				problems.append("x = %.2f (%s)" % [point.x, _collider_label(hit)])
		assert_bool(problems.is_empty()).override_failure_message(
			"z = %.1f: перекрыт поперечный проход от колонн до стены — %s (К4 F-002)"
			% [z, "; ".join(problems)]
		).is_true()


## main.tscn играет первую комнату: Main/Level — LevelRoot с секциями маршрута
## bank_hall → operations_hall → bank_exit. Main в дерево не добавляем: его _ready
## поднимает сессию, прогресс и сеть (game-flow.md §1), а проверить нужно только сборку
## уровня (plan.md «Тесты»).
func test_main_level_is_first_room_with_three_sections() -> void:
	var packed := load(ResourceUID.path_to_uid(MAIN_SCENE_PATH)) as PackedScene
	assert_object(packed).override_failure_message(
		"нет сцены %s" % MAIN_SCENE_PATH
	).is_not_null()
	if packed == null:
		return
	var main := packed.instantiate()
	assert_object(main).override_failure_message(
		"%s не инстанцируется" % MAIN_SCENE_PATH
	).is_not_null()
	if main == null:
		return
	auto_free(main)
	var level := main.get_node_or_null("Level")
	assert_object(level).override_failure_message(
		"в main.tscn нет узла Level (game-flow.md §1)"
	).is_not_null()
	if level == null:
		return
	assert_bool(level is LevelRoot).override_failure_message(
		"Main/Level — не LevelRoot: main.tscn не подключён к first_room (plan.md, «Уровень»)"
	).is_true()
	if not (level is LevelRoot):
		return
	var sections_root := (level as LevelRoot).get_node_or_null("Sections")
	assert_object(sections_root).override_failure_message(
		"у Main/Level нет узла Sections (plan.md, «Уровень»)"
	).is_not_null()
	if sections_root == null:
		return
	var ids: Array[String] = []
	for child: Node in sections_root.get_children():
		if child is SectionRoot:
			ids.append((child as SectionRoot).section_id)
	assert_array(ids).override_failure_message(
		"Main/Level — first_room: секции bank_hall → operations_hall → bank_exit (plan.md, «Уровень»)"
	).is_equal(ROUTE_ORDER)


# --- Помощники -------------------------------------------------------------------


func _open_level() -> LevelRoot:
	var packed := load(ResourceUID.path_to_uid(LEVEL_PATH)) as PackedScene
	assert_object(packed).override_failure_message(
		"нет сцены уровня %s (plan.md, «Уровень»)" % LEVEL_PATH
	).is_not_null()
	if packed == null:
		return null
	var node := packed.instantiate()
	assert_object(node).override_failure_message(
		"%s не инстанцируется" % LEVEL_PATH
	).is_not_null()
	if node == null:
		return null
	assert_bool(node is LevelRoot).override_failure_message(
		"%s: корень сцены — не LevelRoot (game-flow.md §1)" % LEVEL_PATH
	).is_true()
	if not (node is LevelRoot):
		node.free()
		return null
	auto_free(node)
	add_child(node)
	return node as LevelRoot


func _group_under(root: Node, group: String) -> Array[Node]:
	var result: Array[Node] = []
	for node: Node in get_tree().get_nodes_in_group(group):
		if node == root or root.is_ancestor_of(node):
			result.append(node)
	return result


func _section_with_id(sections: Array[Node], section_id: String) -> Node:
	for section: Node in sections:
		if str(section.get("section_id")) == section_id:
			return section
	return null


## Препятствия секции: их не меньше minimum, и есть хотя бы movers подвижных объектов
## (группа path_movers) — иначе зал проходится без вызова (plan.md, «Препятствия»).
func _assert_section_obstacles(
	section: Node, section_id: String, minimum: int, movers: int
) -> void:
	assert_int(_group_under(section, "obstacles").size()).override_failure_message(
		"в %s не меньше %d препятствий (plan.md, «Препятствия»)" % [section_id, minimum]
	).is_greater_equal(minimum)
	assert_int(_group_under(section, "path_movers").size()).override_failure_message(
		"в %s не меньше %d подвижного объекта — иначе зал проходится без вызова (plan.md, «Препятствия»)"
		% [section_id, movers]
	).is_greater_equal(movers)


## Непрерывные свободные отрезки сечения z: по сетке x с шагом CORRIDOR_STEP и лучом полосой
## ±CORRIDOR_DEPTH вдоль z. Ширина — между крайними свободными точками, то есть нижняя
## оценка (за крайней точкой до препятствия остаётся ещё до шага сетки). У отрезка — имя
## узла слева и справа, если он есть: сразу видно, чем проход перекрыт.
func _corridor_spans(space: PhysicsDirectSpaceState3D, z: float) -> Array[Dictionary]:
	var spans: Array[Dictionary] = []
	var steps := int(round((CORRIDOR_TO_X - CORRIDOR_FROM_X) / CORRIDOR_STEP))
	var run_start := -1
	var run_left := ""
	var blocker := ""
	for index in steps + 1:
		var x := CORRIDOR_FROM_X + float(index) * CORRIDOR_STEP
		var hit := _cast_ray(
			space,
			Vector3(x, CORRIDOR_HEIGHT, z - CORRIDOR_DEPTH),
			Vector3(x, CORRIDOR_HEIGHT, z + CORRIDOR_DEPTH)
		)
		if hit.is_empty():
			if run_start < 0:
				run_start = index
				run_left = blocker
			continue
		blocker = _hit_owner_name(hit)
		if run_start >= 0:
			spans.append(_corridor_span(run_start, index - 1, run_left, blocker))
			run_start = -1
	if run_start >= 0:
		spans.append(_corridor_span(run_start, steps, run_left, ""))
	return spans


func _corridor_span(from_index: int, to_index: int, left: String, right: String) -> Dictionary:
	return {
		"from": CORRIDOR_FROM_X + float(from_index) * CORRIDOR_STEP,
		"to": CORRIDOR_FROM_X + float(to_index) * CORRIDOR_STEP,
		"width": float(to_index - from_index) * CORRIDOR_STEP,
		"left": left,
		"right": right,
	}


## Чем перекрыт проход по краям самой широкой полосы — имена узлов, если они есть.
func _corridor_edges(left: String, right: String) -> String:
	var sides: Array[String] = []
	if not left.is_empty():
		sides.append("слева " + left)
	if not right.is_empty():
		sides.append("справа " + right)
	if sides.is_empty():
		return ""
	return " (" + ", ".join(sides) + ")"


## Один луч по слою world: тела ловим, Area3D (лазеры, зоны чекпоинтов) — нет, они не
## геометрия, и их касание судится отдельно (obstacles.md §3).
func _cast_ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_LAYER)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return space.intersect_ray(query)


## Что стоит на пути: у CollisionShape3D — владелец формы с путём, чтобы в отчёте было
## видно, чей это коробок. У стен тело — сам узел (WallWest), у пропсов форма лежит в Body,
## а читаемое имя даёт родитель (Console0, RackW00).
func _hit_owner_name(hit: Dictionary) -> String:
	var collider: Variant = hit.get("collider")
	if collider is CollisionShape3D:
		var owner_body: Node = (collider as CollisionShape3D).get_parent()
		if owner_body != null:
			var label: Node = owner_body
			if label.name == &"Body" and label.get_parent() != null:
				label = label.get_parent()
			return "%s (%s)" % [str(label.name), str(label.get_path())]
	if collider is Node:
		return str((collider as Node).get_path())
	return "не узел"


func _diamond_in(level: Node) -> Diamond:
	for node: Node in _group_under(level, "diamond"):
		if node is Diamond:
			return node as Diamond
	return null


## Места, которые должны быть чисты от лучей: маркеры уровня и точки всех чекпоинтов.
func _spawn_places(level: Node) -> Array[Dictionary]:
	var places: Array[Dictionary] = []
	var seen: Array[Node] = []
	for point: Node in _group_under(level, "spawn_points"):
		_add_place(places, seen, point, str(point.name))
	for checkpoint: Node in _group_under(level, "checkpoints"):
		for marker_name: String in ["SpawnHost", "SpawnClient"]:
			var marker := checkpoint.get_node_or_null(marker_name)
			if marker != null:
				_add_place(places, seen, marker,
					"%s (%s)" % [marker_name, str(checkpoint.get_path())])
	return places


func _add_place(places: Array[Dictionary], seen: Array[Node], node: Node, label: String) -> void:
	if seen.has(node) or not (node is Node3D):
		return
	seen.append(node)
	places.append({"name": label, "position": (node as Node3D).global_position})


## Точки появления с подписями для отчёта: маркеры уровня и SpawnHost/SpawnClient всех
## чекпоинтов. У маркера чекпоинта в подписи — точка самого чекпоинта, чтобы в отчёте было
## видно, какой это чекпоинт.
func _spawn_point_nodes(level: Node) -> Array[Dictionary]:
	var places: Array[Dictionary] = []
	var seen: Array[Node] = []
	for point: Node in _group_under(level, "spawn_points"):
		if not (point is Node3D):
			continue
		var spot: Vector3 = (point as Node3D).global_position
		_add_spawn_point(places, seen, point,
			"`%s` уровня (%.1f, %.1f, %.1f)" % [str(point.name), spot.x, spot.y, spot.z])
	for checkpoint: Node in _group_under(level, "checkpoints"):
		if not (checkpoint is Node3D):
			continue
		var at: Vector3 = (checkpoint as Node3D).global_position
		for marker_name: String in ["SpawnHost", "SpawnClient"]:
			var marker := checkpoint.get_node_or_null(marker_name)
			if marker != null:
				_add_spawn_point(places, seen, marker,
					"`%s` у чекпоинта (%.1f, %.1f, %.1f)"
					% [marker_name, at.x, at.y, at.z])
	return places


func _add_spawn_point(
	places: Array[Dictionary], seen: Array[Node], node: Node, label: String
) -> void:
	if seen.has(node):
		return
	seen.append(node)
	places.append({"node": node, "label": label})


## Один поперечный луч, который после каждого попадания продолжается за препятствие:
## иначе первая же колонна спрятала бы от проверки стену во всю ширину зала. Старт внутри
## геометрии (стена накрыла боковой проход, луч уже в колонне) тоже считается попаданием:
## иначе такая стена молча пропускалась бы.
func _sweep_along_x(space: PhysicsDirectSpaceState3D, z: float) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	var from_x := PASSAGE_FROM_X
	var step := 0
	while from_x < PASSAGE_TO_X and step < MAX_RAY_STEPS:
		step += 1
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(from_x, PASSAGE_HEIGHT, z),
			Vector3(PASSAGE_TO_X, PASSAGE_HEIGHT, z),
			WORLD_LAYER
		)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		query.hit_from_inside = true
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		hits.append(hit)
		var point: Vector3 = hit["position"]
		# Всегда вперёд не меньше чем на RAY_ADVANCE: попадание изнутри может прийти позади старта.
		from_x = maxf(point.x, from_x) + RAY_ADVANCE
	return hits


func _collider_label(hit: Dictionary) -> String:
	var collider: Variant = hit.get("collider")
	if collider is Node:
		return str((collider as Node).get_path())
	return "не узел"
