class_name PathMover
extends Node
## Компонент движения любого Node3D по прямой (DIA-14, components.md §4): двигает цель
## туда-обратно от исходной точки. Не знает, что двигает: луч, платформу или охранника.
##
## Часы — SectionClock секции (bind_clock); без секции (сцена сама по себе) заводит свои.
## Положение — функция общего времени, поэтому у хоста и клиента движение согласовано
## событиями уровня, а не синхронизатором.

## Длина и направление хода от исходной точки, м. Ставит левел-дизайнер.
@export var travel := Vector3(2.0, 0.0, 0.0)
@export var config: PathMoverConfig
## Что двигать: путь к узлу от этого компонента; пусто — родитель.
@export var target_path: NodePath

## Цель движения (обычно LaserBeam рядом); можно задать кодом до добавления в дерево.
var target: Node3D

var motion: PathMotion

var _origin := Vector3.ZERO
var _clock: SectionClock
var _own_clock: SectionClock


func _ready() -> void:
	add_to_group("path_movers")
	if config == null:
		config = PathMoverConfig.new()
	if target == null and not target_path.is_empty():
		target = get_node_or_null(target_path) as Node3D
	if target == null:
		target = get_parent() as Node3D
	motion = PathMotion.from_config(config, travel)
	if target != null:
		_origin = target.position
	if _clock == null:
		_own_clock = SectionClock.new()
		_own_clock.start(Time.get_ticks_usec())


## Часы секции: движение идёт от общего времени (старт, пауза в тревоге, сброс).
func bind_clock(clock: SectionClock) -> void:
	_clock = clock


func clock() -> SectionClock:
	return _clock if _clock != null else _own_clock


## Смещение от исходной точки в текущий момент — для тестов и эффектов.
func offset_now() -> Vector3:
	if motion == null or clock() == null:
		return Vector3.ZERO
	return motion.offset_at(clock().elapsed_now())


func _physics_process(_delta: float) -> void:
	if target == null or not is_instance_valid(target) or motion == null:
		return
	var current := clock()
	if current == null:
		return
	target.position = _origin + motion.offset_at(current.elapsed_now())
