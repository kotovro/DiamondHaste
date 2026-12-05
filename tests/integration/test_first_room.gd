extends GdUnitTestSuite
## Первая комната F-002 — парадный холл банка: состав уровня и секций, чекпоинты,
## свободный проход, покой алмаза и подключение уровня в main.tscn
## (card.md К1–К4, plan.md «Тесты (для тест-инженера)»).
##
## Сцены фичи собираются параллельно с этим тестом, поэтому уровень грузится по пути через
## load(), а не preload(): пока файла нет, тест падает с понятным сообщением, а не роняет
## разбор всего сьюта (Parse Error).

const LEVEL_PATH := "res://scenes/level/first_room.tscn"
const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const FIRST_SECTION_ID := "bank_hall"
const FINAL_SECTION_ID := "bank_exit"

## Слой физики world (project.godot, layer_names).
const WORLD_LAYER := 1
## Сечения зала для проверки прохода: старт у сейфовой двери, середина, выход.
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


## Секции в порядке прохождения: bank_hall → bank_exit, ID непусты и уникальны (saves.md §2).
func test_level_has_two_sections_in_route_order() -> void:
	var level := _open_level()
	if level == null:
		return
	var sections := _group_under(level, "sections")
	assert_int(sections.size()).override_failure_message(
		"в first_room две секции: bank_hall → bank_exit (plan.md, «Уровень»)"
	).is_equal(2)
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
		"секции в порядке прохождения: [«bank_hall», «bank_exit»]"
	).is_equal([FIRST_SECTION_ID, FINAL_SECTION_ID])


## У каждой секции свой чекпоинт, финальный — только у bank_exit; в парадном зале есть
## препятствия и хотя бы один подвижный объект (plan.md «Препятствия», game-flow.md §3).
func test_sections_have_one_checkpoint_and_hall_has_obstacles() -> void:
	var level := _open_level()
	if level == null:
		return
	var sections := _group_under(level, "sections")
	var checkpoints := _group_under(level, "checkpoints")
	assert_int(checkpoints.size()).override_failure_message(
		"чекпоинтов два — по одному у каждой секции (saves.md §2, plan.md)"
	).is_equal(2)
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

	var hall := _section_with_id(sections, FIRST_SECTION_ID)
	assert_object(hall).override_failure_message(
		"в уровне есть секция bank_hall"
	).is_not_null()
	if hall == null:
		return
	assert_int(_group_under(hall, "obstacles").size()).override_failure_message(
		"в bank_hall минимум четыре препятствия (plan.md, «Препятствия»)"
	).is_greater_equal(4)
	assert_int(_group_under(hall, "path_movers").size()).override_failure_message(
		"в bank_hall хотя бы один подвижный объект — MovingLaser (plan.md, «Препятствия»)"
	).is_greater_equal(1)


## Точки появления (группа spawn_points и SpawnHost/SpawnClient чекпоинтов) и алмаз дальше
## beam_thickness / 2 + 1 м от каждого луча (К2; как К13 в test_test_level.gd).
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
				"%s в %.2f м от луча %s, нужно больше %.2f м (К2)"
				% [str(place["name"]), distance, str(beam.name), clearance]
			).is_greater(clearance)


## Алмаз стоит на полу с первого кадра: за 2 с физики не смещается больше 0,1 м и не теряет
## прочность (К3, plan.md «Тесты»).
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
		"алмаз лежит на ковре, а не висит над полом: сдвиг %.3f м за 2 с (К3)" % moved
	).is_less(0.1)
	assert_float(diamond.durability_value).override_failure_message(
		"за 2 с покоя прочность алмаза не меняется (К3)"
	).is_equal(diamond.max_durability())


## Поперечный проход в трёх сечениях зала: от ряда колонн до стены и между рядами нет стены
## во всю ширину зала. Годится только попадание в колонну (|x| 5,0…6,2 м); попадание в
## средний коридор (|x| < 5,0) или в боковой проход (|x| > 6,2) — это застрявшая стена или
## дверь поперёк зала (К4, plan.md «Тесты»).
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
			"z = %.1f: перекрыт поперечный проход от колонн до стены — %s (К4)"
			% [z, "; ".join(problems)]
		).is_true()


## main.tscn играет первую комнату: Main/Level — LevelRoot с секциями bank_hall → bank_exit.
## Main в дерево не добавляем: его _ready поднимает сессию, прогресс и сеть (game-flow.md §1),
## а проверить нужно только сборку уровня (plan.md «Тесты»).
func test_main_level_is_first_room_with_two_sections() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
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
		"Main/Level — первая комната: секции bank_hall → bank_exit (plan.md, «Уровень»)"
	).is_equal([FIRST_SECTION_ID, FINAL_SECTION_ID])


# --- Помощники -------------------------------------------------------------------


func _open_level() -> LevelRoot:
	var packed := load(LEVEL_PATH) as PackedScene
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


func _diamond_in(level: Node) -> Diamond:
	for node: Node in _group_under(level, "diamond"):
		if node is Diamond:
			return node as Diamond
	return null


## Места, которые должны быть чисты от лучей: маркеры уровня и точки обоих чекпоинтов.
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
