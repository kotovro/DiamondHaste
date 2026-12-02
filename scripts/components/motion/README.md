# Движение по пути — `scripts/components/motion/`

Модуль двигает любой `Node3D` по прямой туда-обратно от исходной точки. Граница
ответственности: `PathMover` не знает, что двигает (луч, платформу, охранника), и не
синхронизирует положение по сети — оно считается из общего времени секции.

## Файлы

| Файл | Класс и слой | Роль |
|---|---|---|
| `path_motion.gd` | `PathMotion` — логика (`RefCounted`) | Чистая функция времени: смещение и период |
| `path_mover_config.gd` | `PathMoverConfig` — данные (`Resource`) | Скорость и пауза на концах |
| `path_mover.gd` | `PathMover` — узел (`Node`) | Двигает `target`, берёт время у `SectionClock` |
| `path_rails.gd` | `PathRails` — узел (`Node3D`) | Видимые направляющие вдоль `travel` |

## Классы и API

### `PathMotion` — `path_motion.gd`

- Роль: детерминированное движение по прямой без узлов, физики и `Time`; `t` — время в секундах.
- API:
  - поля `travel: Vector3`, `speed: float`, `dwell: float`;
  - `_init(p_travel: Vector3 = Vector3.ZERO, p_speed: float = 1.0, p_dwell: float = 0.5)`;
  - `static func from_config(config: PathMoverConfig, p_travel: Vector3) -> PathMotion`
    (при `null` — скорость 1,0 и пауза 0,5);
  - `func period() -> float` — `2 * (|travel| / speed + dwell)`;
  - `func offset_at(t: float) -> Vector3` — смещение от начала; `t < 0` даёт начало, время
    циклично через `fposmod`.
- Зависит от: `PathMoverConfig`.
- Используется: `PathMover`, `tests/unit/test_path_motion.gd`.

### `PathMoverConfig` — `path_mover_config.gd`

- Роль: числа движения, которые подбираются на плейтесте.
- API: `@export var speed: float = 1.0` (м/с), `@export var dwell: float = 0.5` (с).
- Зависит от: ничего.
- Используется: `PathMotion.from_config`, `PathMover.config`, `data/path_mover_config.tres`.

### `PathMover` — `path_mover.gd`

- Роль: узел-адаптер, который каждый физический кадр ставит `target.position` по времени часов.
- API:
  - `@export var travel := Vector3(2.0, 0.0, 0.0)`, `@export var config: PathMoverConfig`,
    `@export var target_path: NodePath`;
  - `var target: Node3D`, `var motion: PathMotion`;
  - `func bind_clock(clock: SectionClock) -> void`, `func clock() -> SectionClock`,
    `func offset_now() -> Vector3`;
  - `_physics_process(_delta)` пишет `target.position = _origin + motion.offset_at(clock.elapsed_now())`;
  - в `_ready` входит в группу `path_movers`, создаёт конфиг по умолчанию, выбирает цель
    (`target`, иначе `target_path`, иначе родитель), запоминает `_origin` и заводит собственные
    часы, если секция ещё не дала свои.
- Зависит от: `PathMotion`, `PathMoverConfig`, `SectionClock`.
- Используется: `scenes/props/moving_laser_beam.tscn` (`PathMover` с `target_path = ../LaserBeam`
  и `travel = Vector3(6, 0, 0)`), `SectionRoot._bind_path_movers()`, `LevelRoot._has_moving_obstacles()`,
  `tests/integration/test_path_mover.gd`.

### `PathRails` — `path_rails.gd`

- Роль: только вид; две тонкие полосы вдоль пути, на геймплей не влияют.
- API: `@export var travel := Vector3(2.0, 0.0, 0.0)`, `color := Color(0.45, 0.95, 1.0, 0.35)`,
  `thickness := 0.03`, `gauge := 0.35`; в `_ready` берёт `travel` у соседнего узла `PathMover`
  (`get_parent().get_node_or_null("PathMover")`) и строит два `MeshInstance3D` с общим
  `StandardMaterial3D` (`SHADING_MODE_UNSHADED`, `TRANSPARENCY_ALPHA`).
- Зависит от: `PathMover` (чтение `travel`), встроенных `BoxMesh`/`StandardMaterial3D`.
- Используется: `scenes/props/moving_laser_beam.tscn` (`Rails`).

## Связи

Входы: `@export travel` и `config` ставит левел-дизайнер в сцене; `SectionRoot` находит
потомков в группе `path_movers` и зовёт `bind_clock(clock)` в `_ready` и после
`recreate_content()`; без секции `PathMover` заводит собственные часы. `PathRails` читает
`travel` у соседнего `PathMover`.

Выходы: сигналов нет; результат — изменённый `target.position`. Положение одинаково у всех
пиров, потому что это функция общего времени секции, а не синхронизируемое поле.

Чего не знает: что за объект двигается, есть ли у него физика и коллизия, как устроен уровень;
`PathRails` не знает геймплея.

## Границы и слабые места

- `PathMover` пишет чужое поле `target.position` напрямую и запоминает `_origin` только в
  `_ready`: смена `travel`/`config`/родителя в рантайме не пересчитывает `motion` и начало пути.
- `PathRails` ищет соседа по жёсткому имени `PathMover`, а `travel` продублирован в `.tscn`
  (`PathMover` и `Rails`); при отсутствии соседа остаётся значение из сцены.
- У `PathMover` одновременно живут `_clock` и `_own_clock`; после `bind_clock` собственные часы
  продолжают идти вхолостую.
- `SectionRoot` связывает часы только при `_ready` и после пересоздания `Content`; `PathMover`,
  добавленный позже, останется на собственных часах.
- `_physics_process` не выключается на паузе часов: позиция пересчитывается каждый кадр, даже
  когда время не меняется.
