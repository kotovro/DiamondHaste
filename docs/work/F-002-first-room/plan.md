# F-002 — Первая комната: парадный холл банка — технический план

Статус: H2 не требуется — новых систем, RPC и полей конфигов нет; правка сцен и одного
подключения в `main.tscn`
Автор: ведущий (роль архитектора, см. «Отступления»)
Карточка: `card.md` (черновик, задача владельца от 2026-12-05, толкование — в карточке)
Техзадание: `docs/tech/game-flow.md` §1, §3 (уровень и секции), `docs/tech/obstacles.md` §3
(лазер), `docs/tech/saves.md` §2 (маршрут чекпоинтов)

## Решение в двух абзацах

Комната — это **секция** `bank_hall` (`SectionRoot` со стабильным `section_id`), в которой
лежат её собственная неподвижная геометрия, её препятствия (`LaserBeam`,
`MovingLaser`) и её чекпоинт. Никакой новой логики не нужно: всё, что делает комнату
играбельной — чекпоинты, тревога, сброс, часы, звук — уже есть в `LevelRoot`,
`SectionRoot` и `Checkpoint`; геометрия комнаты — это те же `StaticBody3D`/`MeshInstance3D`,
что и в `test_level.tscn`, только собранные из повторяемых деталей (`scenes/props/room/`),
как требует `DESIGN.md` («Мир собран из повторяемых деталей»).

Уровень — новая сцена `scenes/level/first_room.tscn`: `LevelRoot` + окружение и свет +
алмаз + `LevelAudio` + две секции. Маршрут чекпоинтов строится по секциям
(`saves.md` §2), поэтому вторая секция `bank_exit` — это «выход» комнаты: в ней нет
геометрии, только финальный чекпоинт у дверей на улицу. `main.tscn` начинает ссылаться на
этот уровень вместо `test_level.tscn`; сам `test_level.tscn` остаётся — на нём держатся
тесты F-001/DIA-14.

## Слои

| Слой | Класс / файл | Ответственность |
|---|---|---|
| Данные | `data/laser_config.tres`, `data/path_mover_config.tres`, `data/checkpoint_config.tres`, `data/section_config.tres`, `data/*audio_config.tres` | существующие; не меняются |
| Данные | `assets/materials/bank/*.tres` — новый набор `StandardMaterial3D` | палитра темы: мрамор, беж, тёмное дерево, ковёр, золото, сталь, стекло, лампа |
| Логика | — | новой логики нет |
| Узлы | `scenes/props/room/*.tscn` — детали комнаты | колонна, стойка кассира, сейфовая дверь, висячая лампа, двери выхода, деревянная панель |
| Узлы | `scenes/sections/bank_hall.tscn` | `SectionRoot(bank_hall)`: `Geometry`, `Obstacles`, `Checkpoint`, `SectionAudio` |
| Узлы | `scenes/level/first_room.tscn` | `LevelRoot`: `WorldEnvironment`, свет, `Diamond`, `SpawnPoints`, `LevelAudio`, `Sections/BankHall`, `Sections/BankExit(bank_exit)` |

## Комната: числа (сцена `scenes/sections/bank_hall.tscn`)

Мир секции — локальные координаты; пол в `y = 0`, север (`-Z`) — сейфовая дверь,
юг (`+Z`) — двери на улицу. Холл: X от −9 до +9 (18 м), Z от −15 до +15 (30 м), высота 6,6 м.

| Что | Где | Размер | Материал |
|---|---|---|---|
| пол | `y = 0` | 18 × 30 | мрамор светлый |
| потолок | `y = 6,6` | 18 × 30 | светлый |
| стены (4) | X = ±9, Z = ±15 | толщина 0,5, высота 6,6 | беж |
| карниз (полоса сверху) | `y = 5,9…6,6` по периметру | 0,35 толщиной | беж тёмный |
| балки потолка | поперёк, Z = −12, −6, 0, 6, 12 | 0,35 × 0,45 | дерево балок |
| балки потолка продольные | X = ±5,6 | 0,45 × 0,35 | дерево балок |
| ковровая дорожка | `y = 0,05`, X = 0 | 4,8 × 28 | красный ковёр |
| золотой кант | `y = 0,06`, X = ±2,1 | 0,28 × 28 | золото ковра |
| колонны | X = ±5,6, Z = −12, −6, 0, 6, 12 (10 шт.) | ⌀0,9…1,2, высота 5,9 | мрамор колонны |
| стойки кассиров | западная стена X = −8,72, Z = 9, 3, −3 (3 шт.), поворот Y = +90° | 3,6 длиной, 1,15 высотой | дерево тёмное + мраморная столешница + стекло |
| сейфовая дверь | Z = −14,9, X = 0 | 3,6 × 4,6 | сталь |
| двери на улицу | Z = 14,9, X = 0, поворот Y = 180° | 3,2 × 4,0 | дерево + стекло + зелёная лампа |
| деревянные панели (плинтус-панели) | стены, `y = 0…1,35` | 4,0 длиной | дерево тёмное |
| лампы | `y = 6,6`, X = 0, Z = −9, −3, 3, 9 (4 шт.) | отступ 1,3 м | золото + светящийся плафон |
| чекпоинт старта | (0; 0,1; −9,5), поворот Y = 180° | радиус 1,5 (конфиг) | зелёная зона (сцена `checkpoint.tscn`) |

Стартовая зона отодвинута от сейфовой двери на 5 м: камера от третьего лица
садится за 3–4 м позади, у северной стены ей негде развернуться (проверено запуском
игры: камера прижималась к фигуре).

Проходы: между рядами колонн 10,2 м минус ⌀ колонны; между колонной и стеной
9 − 5,6 − 0,5 = **2,9 м** — не уже минимального зазора камеры (`CAMERA_FREE`, конфиг
`data/camera_config.tres`: `spring_radius` 0,25 м, `min_spring_length` 0,8 м).

## Препятствия (в той же сцене, узел `Obstacles`)

Луч — узел на полу посередине прохода, `length` — по ширине прохода, высота луча =
`config.beam_height` (0,4 м) + `position.y`. Значит `y = желаемая_высота − 0,4`.

| Узел | Центр (x; z) | Длина | Высота луча | Проход |
|---|---|---|---|---|
| `LaserA` | 0; −6 | 11,2 (между рядами колонн) | 1,05 | по боковым проходам |
| `LaserB` | −7,25; −4 | 3,3 (стена ↔ колонна) | 0,55 | по центру и справа |
| `LaserC` | −7,25; −1 | 3,3 | 1,0 | по центру и справа |
| `LaserD` | 0; 2 | 11,2 | 0,5 (перепрыгнуть) | с алмазом — в обход |
| `LaserE` | 7,25; 5 | 3,3 | 0,5 | по центру и слева |
| `MovingLaser` | 0; 8 (ход до z = 11) | 8,0 | 0,6 | ждать промежуток |
| `LaserF` | 7,25; 10,5 | 3,3 | 0,75 | короткий коридор перед выходом |

Свободный проход есть на всём пути: каждая перегородка перекрывает либо центр, либо один
боковой проход, но не оба бока сразу. Проверка — тестом по отрезкам лучей (см. «Тесты»).

Точка спавна (0; 0,1; −9,5) и точка алмаза (0; 0,22; −8,5) дальше `beam_thickness / 2 + 1` от
всех лучей (ближайший — `LaserF` на z = −11,5, это 1,5 м от алмаза по прямой; луч идёт по
X от 5,6 до 8,9, расстояние по прямой ≈ 7 м — запас есть).

## Уровень: `scenes/level/first_room.tscn`

| Узел | Значение |
|---|---|
| `LevelRoot` | `config = data/section_config.tres` |
| `WorldEnvironment` | фон — тёмный; ambient: цвет (0,86; 0,82; 0,74), энергия 0,75; tonemap filmic |
| `Sun` | `DirectionalLight3D`, энергия 0,35, тени выключены (внутри помещения свет от ламп) |
| `Diamond` | `(0; 0,22; -8,5)` — лежит на ковре там же, где `DiamondPoint` чекпоинта (0,22 — высота покоя цилиндра ⌀0,44) |
| `SpawnPoints/SpawnHost`, `SpawnClient` | группа `spawn_points`, координаты точек чекпоинта (запасной спавн) |
| `LevelAudio` + `Start`/`Checkpoint`/`Finale` | как в `test_level.tscn`, те же `.wav` и конфиг |
| `Sections/BankHall` | инстанс `scenes/sections/bank_hall.tscn` |
| `Sections/BankExit` | `SectionRoot`, `section_id = "bank_exit"`, дочерний `Checkpoint` в `(0; 0,1; 13,2)`, `is_finale = true` |
| `Sections/BankHall/SectionAudio` + `Siren`/`Reset` | как в `test_level.tscn` (сирена, сброс) |

Маршрут: `["bank_hall", "bank_exit"]`; `finale_index` вычисляет `LevelRoot` сам
(последний чекпоинт), поле в сцене не задаётся.

## Контракты

Новых сигналов, RPC и полей конфигов нет. Используются существующие:

- `LaserBeam` (группа `obstacles`): `tripped`, `set_armed`, `get_consequence`,
  `get_beam_segment`, `config`, `length`;
- `Checkpoint`: `player_entered`, `spawn_point`, `is_within`, дети `Zone`, `SpawnHost`,
  `SpawnClient`, `DiamondPoint`;
- `SectionRoot`: `section_id`, `content_scene` (пусто — откат на `set_obstacles_armed`).

## Звук

| Сигнал | Звук | Шина | 2D/3D | Кто слышит | Параметры |
|---|---|---|---|---|---|
| `LevelRoot.level_started` | `level_start.wav` | SFX | 2D | оба | `data/level_audio_config.tres` |
| `LevelRoot.checkpoint_reached` | `checkpoint.wav` | SFX | 2D | оба | там же |
| `LevelRoot.finale_reached` | `finale.wav` | Music | 2D | оба | там же |
| `LevelRoot.alarm_started` | `section_alarm_siren_loop.wav` | SFX | 2D | оба | `data/section_audio_config.tres` |
| `LevelRoot.section_reset` | `section_reset_01.wav` | SFX | 2D | оба | там же |
| лазер (свой) | гул/треск | SFX | 3D | оба | `data/laser_audio_config.tres` |

Атмосферы зала (гул, эхо шагов) в этой фиче нет — нет готовых CC0-петель; зоны
реверберации ставит звуковой дизайнер отдельной фичей.

## Файлы

Создать:
- `assets/materials/bank/*.tres` — 14 материалов темы;
- `scenes/props/room/marble_column.tscn`, `teller_window.tscn`, `vault_door.tscn`,
  `ceiling_lamp.tscn`, `exit_door.tscn`, `wall_panel.tscn`;
- `scenes/sections/bank_hall.tscn`;
- `scenes/level/first_room.tscn`;
- `tests/integration/test_first_room.gd` (тест-инженер);
- `docs/work/F-002-first-room/{card,plan,qa-manual,STATUS,review}.md`.

Изменить:
- `scenes/main.tscn` — `Level` ссылается на `first_room.tscn`;
- `scripts/level/README.md` — уровень `first_room.tscn` рядом с `test_level.tscn`;
- `CHANGELOG.md` — строка в `[Unreleased]` → `Добавлено`.

Не трогать: `DESIGN.md` (владелец), `scenes/level/test_level.tscn` (тесты F-001/DIA-14),
`docs/tech/*` (контракты не изменились), логику препятствий и уровня.

## Тесты (для тест-инженера)

`tests/integration/test_first_room.gd`:
- уровень `res://scenes/level/first_room.tscn` загружается, в нём ровно две секции, их
  `section_id` — `["bank_hall", "bank_exit"]` и они не пусты (`saves.md` §2);
- у каждой секции ровно один чекпоинт, чекпоинтов два, последний — с `is_finale = true`;
- в `bank_hall` есть хотя бы четыре препятствия и хотя бы одно подвижное (`path_movers`);
- точки появления (группа `spawn_points` и точки чекпоинта) и точка `Diamond` дальше
  `beam_thickness / 2 + 1 м` от каждого луча (`get_beam_segment`);
- алмаз стоит на полу на старте и не теряет прочность за 2 с физики;
- двери и стены не перекрывают свободный проход шириной 2,5 м между рядами колонн и от
  ряда колонн до стены (проверить `PhysicsRayQuery` по слою `world` в трёх сечениях зала);
- `main.tscn` ссылается на уровень `first_room` (уровень в `Main/Level` — `LevelRoot` с
  секциями `bank_hall`/`bank_exit`).
