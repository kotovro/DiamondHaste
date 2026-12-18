# Препятствия — `scripts/props/obstacles/`

Сцены-ловушки уровня на примере лазерного луча: логика взвода и засчёта касания, узел `LaserBeam`
с зоной касания и видом, звук. Граница — модуль не решает, что делать после срабатывания: последствие
лежит в `LaserConfig.consequence`, сброс и тревогу ведёт `SectionRoot` → `LevelRoot` (`obstacles.md` §1–3).

## Файлы

| файл | класс и слой | роль |
|---|---|---|
| `obstacle.gd` | `Obstacle` — логика (`RefCounted`, только перечисления и статика) | что коснулось и кто судит касание |
| `laser_beam.gd` | `LaserBeam` — узлы (`Node3D`) | зона касания, видимый луч, RPC срабатывания, сигналы |
| `laser_touch.gd` | `LaserTouch` — логика (`RefCounted`) | взвод, засчитывается ли касание, срабатывание |
| `laser_config.gd` | `LaserConfig` — данные (`Resource`) | высота, толщина, последствие, цвета, свет |
| `laser_audio.gd` | `LaserAudio` — узлы (`Node3D`, ребёнок `LaserBeam`) | гудение луча и треск касания |
| `laser_audio_config.gd` | `LaserAudioConfig` — данные (`Resource`) | громкости и дистанции звука |

## Классы и API

### `Obstacle` (`RefCounted`, логика)

Общий словарь препятствий без состояния: `enum Target { PLAYER, DIAMOND }`, `enum Consequence { NONE, SECTION_RESET }`
(разбирает `SectionRoot`), `static judges_here(target, is_own_body, is_host) -> bool` — своё тело судит владелец персонажа,
свободный алмаз — хост. Используется `LaserBeam`, `LaserTouch`, `LaserConfig`, `SectionReset` (`cause_for_touch`,
`consequence_resets`); тест `tests/unit/test_obstacle.gd`.

### `LaserTouch` (`RefCounted`, логика)

Правила одного луча без сцены: `reacts_to_diamond`, `armed = true`, `tripped`. `static from_config(config: LaserConfig)`;
`counts(target: Obstacle.Target) -> bool` — `armed and (PLAYER or reacts_to_diamond)`; `trip()` — снять с взвода и запомнить
срабатывание; `disarm()` — снять с взвода, не меняя `tripped`; `arm() -> bool` — взвести и вернуть, срабатывал ли луч раньше.
Используется `LaserBeam`; тест `tests/unit/test_laser_touch.gd`.

### `LaserConfig` (`Resource`, данные)

`beam_height` (ось луча над полом), `beam_thickness` (диаметр луча и сечение зоны),
`reacts_to_diamond`, `consequence: Obstacle.Consequence` (`SECTION_RESET` по умолчанию),
`report_tolerance` (допуск отчёта о касании, м), `beam_color`, `alarm_color`, `alarm_blink_hz`,
`light_energy_calm`, `light_energy_alarm`, `light_range`. Используется `LaserBeam`, `LaserTouch`;
тест `tests/integration/test_laser_config.gd`.

### `LaserBeam` (`Node3D`, узлы)

Узел-адаптер препятствия: луч — отрезок вдоль локальной X длиной `length` на высоте
`config.beam_height`; видимый меш и `BoxShape3D` зоны строятся в `_ready` из одних чисел.
`@export var config: LaserConfig`, `@export var length: float = 2.2`, `var touch: LaserTouch`;
`bind_authority(value: Authority)` — роль машины (по умолчанию реальный `Authority.new()`).

- Сигналы: `tripped(target: int, actor_id: int, point: Vector3)` (на каждом пире, от хоста),
  `calmed` (луч снова спокоен после сброса).
- Контракт препятствия: `set_armed(armed)`, `is_armed()`, `is_tripped()`, `get_consequence() -> int`,
  `get_beam_segment() -> PackedVector3Array`.
- RPC: `request_report_player_touch(point: Vector3)` — `@rpc("any_peer", "call_local", "reliable")`,
  хост проверяет отправителя и допуск; `_apply_tripped(target, actor_id, point)` —
  `@rpc("authority", "call_local", "reliable")`, делает `touch.trip()`, показывает тревогу и эмитит `tripped`.
- `_on_body_entered`: `Player` — только свой (`is_multiplayer_authority()`) и при `touch.counts(PLAYER)`,
  дальше отчёт хосту; `Diamond` — только хост, сразу `_host_trip`. Кто судит — `Obstacle.judges_here`.
- Вид: `_build()` (`CylinderMesh`, излучатели, `OmniLight3D`, искра, `UNSHADED`), `_show_calm()`, `_show_alarm(point)` — `Tween` с циклами, не `_process`.
- Зависит от `LaserConfig`, `LaserTouch`, `Obstacle`, `Authority` (`scripts/net/authority.gd`), `Player`, `Diamond`; используется `SectionRoot` (группа `obstacles`), `LaserAudio`, `PathMover`; тест `tests/integration/test_laser_beam.gd`.

### `LaserAudio` (`Node3D`, узлы)

Звук луча без влияния на состояние: `@export var config: LaserAudioConfig`, `bind_laser(laser)`,
`is_humming() -> bool`. В `_ready` настраивает `Hum`/`Zap` из конфига и подписывается на
`tripped`/`calmed` родителя-`LaserBeam` (если родитель не готов — через `laser.ready`). Гудение —
петля у середины луча, гаснет по `tripped`, звучит снова по `calmed`; треск — позиционно в точке
касания. Зависит от `LaserBeam.get_beam_segment()` и `LaserAudioConfig`; используется сценой
`laser_beam.tscn`; тест `tests/integration/test_laser_audio.gd`.

### `LaserAudioConfig` (`Resource`, данные)

`hum_volume_db`, `hum_max_distance` (слышимость гудения), `hum_unit_size`, `zap_volume_db`,
`zap_max_distance`. Зависит от ничего.

## Сцена и данные

`scenes/props/laser_beam.tscn`: `LaserBeam` (`Node3D` + `laser_config.tres`) → `Beam`, `EmitterA`, `EmitterB`, `TouchArea`
(`Area3D`, слой 0, маска 6 — `players` и `diamond`, `monitorable = false`) → `TouchShape`, `AlarmLight` (`OmniLight3D`),
`Spark` (скрыт), `LaserAudio` → `Hum` и `Zap` (`AudioStreamPlayer3D`, шина `SFX`). Меши и `BoxShape3D` в сцене —
заглушки: `_build()` создаёт их заново из `config` и `length`.

`scenes/props/moving_laser_beam.tscn`: `MovingLaser` (`Node3D`, без скрипта) → `LaserBeam` (инстанс, `length = 2.2`),
`PathMover` (`travel = (6, 0, 0)`, `target_path = ../LaserBeam`, `path_mover_config.tres`), `Rails` (`PathRails`,
`travel = (6, 0, 0)`). Луч остаётся обычным препятствием (группа `obstacles`, взвод, касание, последствие), движение
даёт `PathMover` от `SectionClock` секции.

Данные: `data/laser_config.tres` (`consequence = 1` — `SECTION_RESET`), `data/laser_audio_config.tres`.
Числа — заглушки; что подбирается на плейтесте — `docs/tech/obstacles.md` §3, §5.

## Связи

- **Входы.** `SectionRoot`: находит по группе `obstacles` среди потомков, зовёт `set_armed` и
  `get_consequence`, слушает `tripped`; `LevelRoot` через секцию — `report_caught`; `PathMover` —
  двигает `LaserBeam` подвижного луча; `SectionClock` — общее время секции.
- **Выходы.** `tripped`, `calmed` (`SectionRoot`, `LaserAudio`), RPC `_apply_tripped` (все пиры) и
  `request_report_player_touch` (хост).
- **Не знает.** Какой будет сброс, что такое тревога и чекпоинт, кто такие HUD и уровень; не решает,
  наказывать ли команду. `LaserBeam` не знает про `LaserAudio` — тот подписывается сам.

## Границы и слабые места

- **Полного состояния луча нет.** `docs/tech/obstacles.md` §6 обещает `LaserBeam._apply_full_state(tripped, point)`
  для подключившегося пира, в коде такого RPC нет: подключившийся видит спокойный луч, даже если тот
  сработал. После сброса состояние восстанавливается только пересозданием `Content`.
- **Данные зависят от логики**: `LaserConfig.consequence` типизирован как `Obstacle.Consequence`, то есть
  `Resource` из `data/` знает класс из `scripts/` — против правила «данные не зависят ни от чего».
- **Луч рождается взведённым**: `LaserTouch.armed = true` по умолчанию, снимает взвод только
  `LevelRoot` после старта (и с задержкой `arm_delay` при подвижных объектах). Взвод не перепроверяет
  тела, уже стоящие в `Area3D`: входа в зону не будет, пока тело не выйдет и не войдёт снова.
- **Последствие `NONE` не реализовано**: `LaserConfig.rearm_delay` и `_apply_rearmed()` из §6
  отсутствуют, самоперевзвода нет — контент-тест пока запрещает `NONE` в данных. Мигание живёт до
  `set_armed(true)` и только если `touch.arm()` вернул `true` (луч был сработавшим); `set_armed(false)`
  твин не останавливает — по тревоге луч и должен мигать.
- **Допуск отчёта шире техзадания**: `_report_is_near` пропускает персонажа не дальше
  `length / 2 + report_tolerance` от отрезка, а не `report_tolerance`; при длинном луче допуск растёт
  с длиной. Проверка отправителя — поиск персонажа с этим authority в группе `players`.
- **Повторное срабатывание** отсекается дважды: `touch.counts()` на хосте (луч уже снят с взвода) и
  `SectionReset.begin` в `LevelRoot`; отдельного правила в луче нет.
- **Звук привязан к родителю жёстко**: `LaserAudio` берёт `get_parent() as LaserBeam`, иной родитель —
  молчаливое отсутствие звука без предупреждения, `@export` для луча нет. Гудение ставится в середину
  луча один раз при `bind_laser` и дальше едет вместе с узлом.
