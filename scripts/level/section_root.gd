class_name SectionRoot
extends Node3D
## Секция уровня: своё содержимое, препятствия и звук (T-25; game-flow.md §3).
##
## Тревогу, сброс и чекпоинты ведёт LevelRoot (T-23): секция только сообщает о срабатывании
## своего препятствия и по событию уровня возвращает препятствия в исходное состояние
## (пока — set_obstacles_armed; пересоздание Content — T-25, следующий шаг).
##
## Препятствия находятся среди потомков по группе obstacles (утиный контракт препятствия,
## T-31). Алмаз и уровень секции передаёт LevelRoot через bind_level()/bind_diamond().

## Стабильный ID секции; по нему строится маршрут чекпоинтов.
@export var section_id: String = ""
## Сцена содержимого секции: пересоздаётся при сбросе (T-25). Пока пусто — откат на set_armed.
@export var content_scene: PackedScene

var _level: LevelRoot
var _obstacles: Array[Node] = []
var _content: Node
## Общие часы секции (DIA-14): от них едут подвижные препятствия.
var clock: SectionClock = SectionClock.new()


func _ready() -> void:
	add_to_group("sections")
	clock.start(Time.get_ticks_usec())
	_collect_obstacles()
	_bind_path_movers()


## Часы секции: старт уровня, пауза в тревоге, сброс — событиями уровня.
func reset_clock() -> void:
	clock.start(Time.get_ticks_usec())


func pause_clock() -> void:
	clock.pause(Time.get_ticks_usec())


func resume_clock() -> void:
	clock.resume(Time.get_ticks_usec())


## Подвижные объекты (группа path_movers) едут от часов своей секции.
func _bind_path_movers() -> void:
	for node: Node in find_children("*", "", true, false):
		if node.is_in_group("path_movers") and node.has_method("bind_clock"):
			node.call(&"bind_clock", clock)


## Уровень-владелец: тревога и сброс живут там.
func bind_level(level: LevelRoot) -> void:
	_level = level
	for child: Node in get_children():
		if child is SectionAudio:
			(child as SectionAudio).bind_level(level)


func bind_obstacle(obstacle: Node) -> void:
	if _obstacles.has(obstacle) or not obstacle.has_signal(&"tripped"):
		return
	_obstacles.append(obstacle)
	obstacle.connect(&"tripped", _on_obstacle_tripped.bind(obstacle))


func obstacles() -> Array[Node]:
	return _obstacles.duplicate()


## Взвести или снять препятствия секции. После пересоздания Content (T-25) список
## препятствий собирается заново.
func set_obstacles_armed(armed: bool) -> void:
	for obstacle: Node in _obstacles:
		if is_instance_valid(obstacle) and not obstacle.is_queued_for_deletion():
			obstacle.call(&"set_armed", armed)


## Пересобрать препятствия: вызывается после пересоздания Content (T-25).
func _collect_obstacles() -> void:
	_obstacles.clear()
	for node: Node in find_children("*", "", true, false):
		if node.is_in_group("obstacles"):
			bind_obstacle(node)


## Текущее содержимое секции (то, что меняется во время игры).
func content() -> Node:
	return _content


## Сброс: удалить Content и создать его заново из той же сцены (T-25). Имя узла прежнее,
## поэтому пути RPC совпадают у всех пиров. Без content_scene — откат на set_obstacles_armed.
func recreate_content() -> bool:
	if content_scene == null:
		set_obstacles_armed(true)
		return false
	if is_instance_valid(_content):
		remove_child(_content)
		_content.queue_free()
		_content = null
	_content = content_scene.instantiate()
	_content.name = "Content"
	add_child(_content)
	_collect_obstacles()
	_bind_path_movers()
	set_obstacles_armed(true)
	return true


func _on_obstacle_tripped(target: int, actor_id: int, _point: Vector3, obstacle: Node) -> void:
	if _level == null or not is_instance_valid(obstacle):
		return
	var consequence: int = obstacle.call(&"get_consequence")
	if SectionReset.consequence_resets(consequence as Obstacle.Consequence):
		_level.report_caught(SectionReset.cause_for_touch(target as Obstacle.Target), actor_id)
