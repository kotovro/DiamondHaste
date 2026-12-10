class_name PlayerAim
extends MeshInstance3D
## Компонент персонажа: полупрозрачная линия прицела броска (DIA-60, T-53).
##
## Узел `Aim` — ребёнок `Player`, а не `Body/Pose`: гашение модели камерой (DIA-1) прячет
## `Pose`, а линия прицела должна оставаться видимой. Меш один — `ImmediateMesh` с
## `PRIMITIVE_TRIANGLE_STRIP`; вершины даёт `AimRules.ribbon`, в локальных координатах узла.
## Материал — `StandardMaterial3D` без освещения и с альфой. Глубина **отключена**
## (`no_depth_test`): камера стоит за спиной и смотрит вдоль броска, поэтому тело закрывает
## дугу целиком — с тестом глубины линии не видно вовсе. Сквозь стены она не уходит: дугу
## обрывает луч по слою `world` (К5).
##
## Ничего не решает: числа берёт у `AimConfig` (линия), алмаза (`throw_speed`, `throw_lift`,
## `gravity_scale`, `linear_damp`) и `ProjectSettings` (гравитация и затухание проекта, шаг
## физики), обрыв — по первому попаданию луча по слою `world` (маска 1, T-09). Линия —
## локальная презентация (T-48): работает и видна только у владельца персонажа, у напарника
## узел выключен и невидим. Позу прицела напарник получает общим каналом презентации
## `Player.presentation()` (пара `&"throw"` + active, T-61).

## Цвет ленты — константа-заглушка, как `color` у `PathRails`: визуальный стиль не выбран
## (`DESIGN.md`, вопрос 7), чисел баланса здесь нет.
const LINE_COLOR := Color(0.85, 1.0, 1.0)
## Слой мира: линия обрывается о первый предмет слоя `world` (T-09), как `Diamond.MASK_WORLD`.
const WORLD_MASK := 1
## Высота запасного «глаза», если в кадре нет камеры (отдельная сцена, тесты), м.
const FALLBACK_EYE_HEIGHT := 1.5
## Запасное затухание проекта, если настройки нет: значение Godot по умолчанию, кг/с.
const DEFAULT_LINEAR_DAMP := 0.1
## Запасная гравитация проекта, если настройки нет, м/с².
const DEFAULT_GRAVITY := 9.8
## Длина пробного предсказания для кольца точки падения, м: заведомо больше любого броска.
const MARKER_PROBE_LENGTH := 40.0

## Числа линии и предсказания; правится в `data/aim_config.tres` (T-55).
@export var config: AimConfig

var _diamond: Diamond
var _path: ThrowPath
var _mesh: ImmediateMesh
var _material: StandardMaterial3D
## Кольцо в точке падения (DIA-60, решение 04): отвечает на вопрос «куда», даже когда дуга
## коротка на экране. Живёт ребёнком узла `Aim`, видно только при попадании в мир.
var _marker: MeshInstance3D
var _marker_radius := -1.0
## Нормаль поверхности в точке попадания: кольцо кладётся на неё, а не всегда горизонтально.
var _hit_normal := Vector3.UP

@onready var player: Player = get_parent() as Player


func _ready() -> void:
	if config == null:
		config = AimConfig.new()
	_mesh = ImmediateMesh.new()
	mesh = _mesh
	_material = _build_material()
	material_override = _material
	_marker = MeshInstance3D.new()
	_marker.name = "LandingMarker"
	_marker.visible = false
	add_child(_marker)
	# После камеры (приоритет 100): луч и лента строятся по уже поправленному кадру вида.
	process_physics_priority = 110
	visible = false
	# Линия локальна: у не-владельца узел не обрабатывает кадр и не виден (T-48).
	set_physics_process(player != null and player.is_multiplayer_authority())


## Видно ли кольцо точки падения — запрос для тестов.
func marker_visible() -> bool:
	return _marker != null and _marker.visible


## Где стоит кольцо в мире (обычно точка обрыва дуги) — запрос для тестов.
func marker_position() -> Vector3:
	if _marker == null or not _marker.visible:
		return Vector3.ZERO
	return _marker.global_position


## Алмаз даёт числа полёта (скорость, подъём, гравитацию тела и его затухание); связывает
## `Main`, как для `PlayerCarry`. Без алмаза линии нет, ошибки нет.
func bind_diamond(diamond: Diamond) -> void:
	_diamond = diamond


## Идёт ли показ: прицел активен, алмаз есть, персонаж — владелец.
func is_showing() -> bool:
	if player == null or not player.is_multiplayer_authority():
		return false
	if _diamond == null or not is_instance_valid(_diamond):
		return false
	return player.is_aiming()


## Последняя построенная линия — запрос для тестов (как `view_distance()` у `PlayerCamera`).
func path() -> ThrowPath:
	return _path


## Перестроить линию по текущему виду: направление, предсказание, обрыв лучом и меш.
## Луч зовётся только в физическом кадре (вне его физика мира недоступна) — поэтому и
## `_physics_process`, и запрос из тестов идут внутри `physics_frame`.
func rebuild() -> void:
	if not is_showing() or config == null:
		_path = null
		_hide()
		return
	var diamond := _diamond
	var step := _physics_step()
	if step <= 0.0:
		_path = null
		_hide()
		return
	_path = AimRules.predict(player.get_hold_transform().origin, player.aim_direction(),
			diamond.config.throw_speed, diamond.config.throw_lift, _gravity(diamond),
			_linear_damp(diamond), step, config.line_length, config.prediction_seconds,
			config.points)
	var hit := _first_hit(_path.points)
	if hit.is_finite():
		_path = AimRules.truncate(_path, hit)
	_draw(_path)
	_place_marker(diamond, step)


func _physics_process(_delta: float) -> void:
	if not is_showing():
		_path = null
		_hide()
		return
	rebuild()


func _build_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Линия рисуется поверх персонажа: камера стоит за спиной и смотрит вдоль броска,
	# поэтому тело закрывает всю дугу — без отключения теста глубины линию не видно.
	# Сквозь стены она не уходит: дугу обрывает луч по слою `world` (К5).
	material.no_depth_test = true
	material.albedo_color = Color(LINE_COLOR.r, LINE_COLOR.g, LINE_COLOR.b,
			clampf(config.alpha, 0.0, 1.0))
	return material


## Гравитация тела: гравитация проекта, умноженная на `gravity_scale` алмаза, м/с².
func _gravity(diamond: Diamond) -> float:
	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity", DEFAULT_GRAVITY))
	return gravity * diamond.gravity_scale


## Затухание тела (К2): у `RigidBody3D` `linear_damp` по умолчанию складывается с затуханием
## проекта (режим COMBINE); режим REPLACE проект не использует, но проверяется явно.
func _linear_damp(diamond: Diamond) -> float:
	if diamond.linear_damp_mode == RigidBody3D.DAMP_MODE_REPLACE:
		return maxf(0.0, diamond.linear_damp)
	var project_damp := float(ProjectSettings.get_setting("physics/3d/default_linear_damp",
			DEFAULT_LINEAR_DAMP))
	return maxf(0.0, project_damp + diamond.linear_damp)


## Шаг предсказания — шаг физики, тот же, что у тела алмаза.
func _physics_step() -> float:
	var ticks := Engine.physics_ticks_per_second
	if ticks <= 0:
		return 0.0
	return 1.0 / float(ticks)


## Первое попадание луча по слою `world` вдоль уже посчитанных отрезков дуги; `Vector3.INF`,
## если попадания нет. Луч идёт по кускам дуги, а не одной хордой: линия обрывается там, где
## её действительно встретит мир (К5).
func _first_hit(points: PackedVector3Array) -> Vector3:
	_hit_normal = Vector3.UP
	if points.size() < 2 or not Engine.is_in_physics_frame():
		return Vector3.INF
	var space := get_world_3d().direct_space_state
	for index in range(points.size() - 1):
		var query := PhysicsRayQueryParameters3D.create(points[index], points[index + 1], WORLD_MASK)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var position: Vector3 = hit.get("position", Vector3.ZERO)
			_hit_normal = (hit.get("normal", Vector3.UP) as Vector3).normalized()
			return position
	return Vector3.INF


## Построить ленту: вершины `AimRules.ribbon` в локальных координатах узла.
func _draw(path: ThrowPath) -> void:
	_mesh.clear_surfaces()
	if path == null or path.points.size() < 2:
		visible = false
		_hide_marker()
		return
	var ribbon := AimRules.ribbon(path.points, _eye_position(path.points[0]), config.width)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _material)
	for vertex: Vector3 in ribbon:
		_mesh.surface_add_vertex(to_local(vertex))
	_mesh.surface_end()
	visible = true


## Кольцо в точке падения: только когда дуга оборвалась попаданием в мир. При обрыве по
## длине или времени бросок кончается в воздухе — точки падения нет, и кольцо врало бы.
## Кольцо точки падения считается по **полному** предсказанию, а не по нарисованной линии:
## линия обрывается на `line_length` (К1), и у крутого переброса она кончается в воздухе,
## хотя алмаз всё равно упадёт на пол — кольцо обязано показать, куда.
func _place_marker(diamond: Diamond, step: float) -> void:
	if _marker == null or config == null:
		_hide_marker()
		return
	var full := AimRules.predict(player.get_hold_transform().origin, player.aim_direction(),
			diamond.config.throw_speed, diamond.config.throw_lift, _gravity(diamond),
			_linear_damp(diamond), step, MARKER_PROBE_LENGTH, config.prediction_seconds,
			config.points)
	var hit := _first_hit(full.points)
	if not hit.is_finite():
		_hide_marker()
		return
	_ensure_marker_mesh()
	_marker.global_transform = _marker_transform(hit)
	_marker.visible = true


## Кольцо лежит на поверхности попадания: ось кольца (локальная Y) направлена по нормали,
## поэтому на стене оно висит на стене, а не тонет в ней. Отступ 2 см — чтобы не мерцало.
func _marker_transform(hit: Vector3) -> Transform3D:
	var normal := _hit_normal if _hit_normal.length() > 0.001 else Vector3.UP
	var up := normal.normalized()
	var helper := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var right := helper.cross(up).normalized()
	var back := right.cross(up).normalized()
	return Transform3D(Basis(right, up, back), hit + up * 0.02)


## Меш кольца — плоский тор радиусом `config.marker_radius`; пересобирается, если радиус
## в конфиге поменяли (числа подбираются на H3 без правок кода).
func _ensure_marker_mesh() -> void:
	if is_equal_approx(_marker_radius, config.marker_radius) and _marker.mesh != null:
		return
	_marker_radius = config.marker_radius
	var ring := TorusMesh.new()
	ring.inner_radius = config.marker_radius * 0.75
	ring.outer_radius = config.marker_radius
	ring.rings = 32
	ring.ring_segments = 6
	_marker.mesh = ring
	_marker.material_override = _marker_material()


## Материал кольца: без освещения, полупрозрачный; цвет — тот же, что у линии.
func _marker_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Кольцо тоже поверх персонажа: точка падения часто попадает ровно за силуэт.
	material.no_depth_test = true
	material.albedo_color = Color(LINE_COLOR.r, LINE_COLOR.g, LINE_COLOR.b, 0.8)
	return material


func _hide_marker() -> void:
	if _marker != null:
		_marker.visible = false


## Точка обзора для разворота ленты: камера кадра, иначе — над точкой хвата.
func _eye_position(grip: Vector3) -> Vector3:
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null:
		return camera.global_position
	return grip + Vector3.UP * FALLBACK_EYE_HEIGHT


func _hide() -> void:
	visible = false
	_hide_marker()
	if _mesh != null:
		_mesh.clear_surfaces()
