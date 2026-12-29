# Компоненты и контракты — техзадание

Статус: принято (H2 2026-11-21, DIA-5). Журнал: T-31…T-33, T-37 в `00-index.md`.
Карточка: `docs/work/DIA-5-architecture-pillars/card.md` (decision-03 B, 04 A; Д10, Д11).
Правила — `ARCHITECTURE.md`, «Композиция»; T-02, T-16.

## 1. Правило: интерфейс = набор методов + контрактный тест

В GDScript нет интерфейсов; `@abstract` появился в 4.5, но общий базовый класс стратегий всё равно не заводим. Поэтому «интерфейс» в
проекте — это:

1. **Таблица контракта в этом файле**: группа (как найти), сигналы, методы, поля — с
   типами.
2. **Контрактный тест**, который гоняет одни и те же проверки по всем реализациям из
   списка (`tests/integration/test_<контракт>_contract.gd`, массив сцен или классов в
   начале файла). Новая реализация считается готовой, когда добавлена в этот список и тест
   зелёный.
3. Вызов чужого метода — через типизированную ссылку, если тип один (`DurabilityComponent`),
   или через `call(&"метод")` / `connect(&"сигнал")` для утиного контракта с несколькими
   типами узлов (как препятствия, T-16). `has_method` в штатном коде не используется —
   соответствие доказывает тест, а не проверка на лету.

Общий базовый класс **узлов** не заводим: один скрипт — один встроенный тип, а реализации
наследуют разные встроенные типы (`Node3D`, `RigidBody3D`, `StaticBody3D`,
`CharacterBody3D`). Общий базовый класс **логики** (`RefCounted`) тоже не заводим для
стратегий — сменные стратегии с одинаковым набором методов (`ARCHITECTURE.md`).

## 2. Каталог

| Контракт / компонент | Узел, тип | Логика | Конфиг | Контрактный тест | Статус |
|---|---|---|---|---|---|
| Препятствие (утиный) | корень сцены препятствия: `LaserBeam` (`Node3D`) | `Obstacle`, `LaserTouch` | `LaserConfig` | `test_obstacle_contract.gd` | есть (T-16) |
| Несение | `PlayerCarry` (`Node`) у `Player` | `CarryRules` (пара носильщиков), `Stamina` | `CarryConfig` | `test_carry_rules.gd` | есть; пара — **принято (H2 2026-11-27)** |
| Движение персонажа | `PlayerMovement` (`Node`) у `Player` | `MovementRules` | `MovementConfig` | — (одна реализация); `test_movement_rules.gd`, `test_player_movement.gd` | есть (DIA-55) |
| Вид от третьего лица | `PlayerCamera` (`Node`) у `Player` | `CameraRules`, `CameraClipRules` (правила гашения, DIA-1) | `CameraConfig` | — (одна реализация); `test_camera_rules.gd`, `test_camera_clip_rules.gd`, `test_player_camera.gd`; числа в `.tres` — `test_camera_config.gd` | есть (DIA-57); камера прижата — DIA-1 |
| Модификатор движения (утиный) | компоненты `Player` в группе `movement_modifiers` (`PlayerCarry`; позже `CoopCarry`, эффекты) | `MovementModifiers` (композиция) | в конфиге модификатора | `test_movement_modifier_contract.gd` | есть (DIA-55) |
| Модель совместного несения A/B | стратегия в `CoopCarry` (`Node`, ребёнок `Diamond`), узлы `Diamond`/`PlayerCarry` | `BalanceCarry` (DIA-50), `RigidCarry` (позже) | `CoopCarryConfig` (новый) | `test_coop_carry_contract.gd` | **принято (H2 2026-11-27)**; A — отдельной фичей |
| Поза поимки | `CaughtFeedback` (`Node`) у `Player` | — | `CaughtFeedbackConfig` (новый, № 7) | — | есть, конфиг — DIA-10 |
| **Прочность** | `DurabilityComponent` (`Node`) | `Durability` (+ стадии) | `DurabilityConfig` (новый) | `test_durability_contract.gd` (алмаз, учебный ящик) | новый, DIA-13 |
| **Движение по пути** | `PathMover` (`Node`) | `PathMotion` | `PathMoverConfig` (новый) | — (одна реализация); логика — `test_path_motion.gd`, узел на луче — `test_moving_laser.gd` | новый, DIA-14 |
| **Часы секции** | `SectionRoot` | `SectionClock` | — | `test_section_clock.gd` | новый, DIA-14 |
| Имитация задержки | стратегии в `Network` | — | — | `test_latency_contract.gd` | новый, DIA-9 (`latency.md`) |
| Звук объекта | `*Audio` (`Node`) | — | `*AudioConfig` | `test_*_audio.gd` | есть |
| HUD | `Hud` (`Control`) | `HudFormatter`, `HudMessage` (правила текста) | `HudConfig` (новый) | — (вид); `test_hud_formatter.gd` | переделано в DIA-52 |
| Статус переноса (событийный снимок) | владелец — `PlayerCarry` (`Node`); подписчики — `Hud`, звук | `CarryStatus` (снимок) | `CarryConfig` | `test_status_events.gd` | новый, DIA-56 |
| **Действия персонажа** | `PlayerActions` (`Node`) у `Player` | `ActionState` (машина), `ActionSnapshot` (снимок) | `ActionConfig` (новый) | — (одна реализация); `test_action_state.gd`, `test_player_actions.gd` | новый, DIA-58 |
| **Прицел броска** | `PlayerAim` (`MeshInstance3D`, узел `Aim`) у `Player` | `AimRules` (направление, предсказание, лента), `ThrowPath` (снимок) | `AimConfig` (новый) | — (одна реализация); `test_aim_rules.gd`, `test_aim_config.gd`, `test_player_aim.gd` | новый, DIA-60 |
| **Презентация действий** | канал в `Player`; читатели — `PlayerAnimator`, позже `ActionAudio` | `ActionPresentation` (снимок), `ActionPresentationRules` | `ActionPresentationConfig` + `ActionPresentationRecord` + `ActionPoseOffset` (новые) | — (данные); `test_action_presentation.gd`, `test_action_presentation_config.gd`, `test_player_action_presentation.gd` | **есть (DIA-98, H2 2026-12-10)** |

## 3. Прочность — `DurabilityComponent` (T-32, decision-03 B, 04 A)

Прочность — дочерний компонент любого объекта, который может разбиться: `Diamond/Durability`,
`TrainingCrate/Durability`. Состояние ведёт хост; изменения — событиями на всех пирах.

**Конфиг** `DurabilityConfig` (`scripts/components/durability/durability_config.gd`, `Resource`):
- `max_durability: float` — ед. — `100.0`;
- `min_impact_speed: float` — м/с — `3.5`;
- `damage_per_speed: float` — ед. за м/с сверх порога — `8.0`;
- `stage_thresholds: PackedFloat32Array` — доли прочности, по убыванию — `[0.667, 0.333]`
  (ниже первой — «повреждён», ниже второй — «вот-вот разрушится»; заглушки).

Алмаз: `data/diamond_durability.tres` **с теми же числами**, что сейчас в
`data/diamond_config.tres` (100 / 3,5 / 8,0); поля прочности уходят из `DiamondConfig`
(`kill_height` остаётся). Контент-тест сторожит равенство (К28). Учебный ящик:
`data/training_crate_durability.tres` (заглушки по алмазу).

**Логика** `Durability` (есть, расширяется; старые методы и тесты не меняются):
- `enum Stage { INTACT, DAMAGED, CRITICAL, BROKEN }`;
- сигналы `changed(current, maximum)`, `stage_changed(stage, previous)`,
  `damaged(amount, current, maximum)`, `broken`;
- поле `current` — только для чтения; состояние меняется только методами `Durability`;
- `func apply_damage(amount: float) -> float` — единственный путь урона: нечисловой/отрицательный/
  нулевой урон и урон после `BROKEN` → `0` без сигналов; урон клампится остатком; порядок событий
  `changed → stage_changed (при смене) → damaged → broken (при разрушении)`, возвращает фактически
  нанесённый урон; `apply_impact(impact_speed)` считает `damage_for_impact()` и делегирует в
  `apply_damage()`;
- `func destroy() -> void`, `func reset() -> void`, `func restore() -> void` (синоним `reset()`);
- `func set_current(value: float) -> void` — контролируемая установка из полного состояния:
  только `changed`, без `stage_changed`/`damaged`/`broken`;
- `static func stage_for(ratio: float, thresholds: PackedFloat32Array) -> Stage` — `BROKEN`
  только при `ratio <= 0`; `func stage() -> Stage`;
- `static func from_durability_config(config: DurabilityConfig) -> Durability`.

**Узел** `DurabilityComponent` (`scripts/components/durability/durability_component.gd`, `extends Node`):
живой `Durability` лежит во внутреннем поле `_rules` и наружу не отдаётся — снаружи только узкий
API компонента ниже.

| Что | Сигнатура | Где / кто |
|---|---|---|
| сигнал | `damaged(amount: float, current: float, maximum: float)` | все пиры, по событию |
| сигнал | `durability_changed(current: float, maximum: float)` | все пиры |
| сигнал | `stage_changed(stage: int, previous: int)` | все пиры; только `INTACT`/`DAMAGED`/`CRITICAL`; ровно раз на переходе порога (К30) |
| сигнал | `destroyed()` | все пиры; переход в `BROKEN` |
| сигнал | `restored()` | все пиры; возврат к полной (чекпоинт, сброс) |
| сигнал | `full_state_applied()` | новый пир (`game-flow.md`, раздел 6); сейчас объявлен, но не испускается |
| поле | `config: DurabilityConfig` | экспорт |
| поле | `current: float`, `stage: int` | все пиры, меняются только событием |
| метод | `apply_impact(impact_speed: float) -> float` | хост; считает урон, шлёт только его RPC и не мутирует состояние до RPC; на клиенте `0` |
| метод | `bind_authority(value: Authority)` | подмена роли хоста (Main/тесты; по умолчанию реальный `Authority.new()`) |
| метод | `destroy() -> void`, `restore() -> void` | хост |
| метод | `ratio() -> float`, `is_broken() -> bool`, `maximum() -> float` | все |
| статика | `static func of(node: Node) -> DurabilityComponent` | первый ребёнок этого типа или `null` |

Сигналы компонента при уроне и разрушении идут в порядке `durability_changed → stage_changed
(если сменилась) → damaged → destroyed (если стал BROKEN)`; слабый удар не испускает ничего.
RPC: `_apply_durability(damage: float)` — `authority`, `call_local`, `reliable`: передаёт только
урон, все пиры (включая хоста) применяют его через `Durability.apply_damage(damage)` — один путь
перехода и один набор сигналов. `_apply_destroy()` и `_apply_restore()` — тот же режим;
`apply_full_state(current: float)` идёт через `Durability.set_current()` и испускает только
`durability_changed`. Стадия на каждом пире вычисляется из `current` (`stage_for`) — одинаково
у всех, без отдельного RPC.

**Алмаз переходит на компонент.** `Diamond` считает удары и `kill_height` как сейчас, но
вызывает `durability_component.apply_impact()`; свои сигналы `damaged`,
`durability_changed`, `destroyed` **оставляет и переиспускает** от компонента — подписчики
(`Hud`, `LevelRoot`) и тесты F-002/F-003 не меняются (К28). `durability_value` —
read-геттер компонента (сеттер убран), `max_durability()`, `reset_to_start()` остаются;
`Diamond` не обращается к внутреннему `_rules` компонента, внутренняя проверка разрушения идёт через
`durability_component.is_broken()`. `Diamond._apply_full_state` по-прежнему принимает
`current_durability` и передаёт его в `durability_component.apply_full_state()`.

**Кто бьёт по ящику.** Удар считает хост по алмазу (смена скорости за кадр, как сейчас).
Если в этот кадр алмаз касается тела с компонентом (`contact_monitor = true`,
`max_contacts_reported = 4`, `get_colliding_bodies()`), хост вызывает
`DurabilityComponent.of(body).apply_impact(impact)`. Ящик — `StaticBody3D` на слое `world`,
сцена `scenes/props/training_crate.tscn`, живёт в `Content` тестовой секции: возвращается
целым пересозданием `Content` (Д11, К31). Разрушен — на всех пирах по `destroyed`: прячет
меш, коллизия на слой 0.

**Видимые стадии** — `DurabilityLook` (`Node`, рядом с компонентом): по `stage_changed` и
`full_state_applied` меняет материал меша (`DurabilityLookConfig`: `stage_colors:
PackedColorArray`, заглушки). Декалей нет (Compatibility).

## 4. Движение по пути — `PathMover` (T-33, Д10)

**Почему не общий предок `Movable`.** Подвижными будут луч (`Node3D`), охранник
(`CharacterBody3D`), платформа (`AnimatableBody3D`). Один скрипт расширяет один встроенный
тип, значит, общий предок пришлось бы ставить выше их всех — такого типа нет; цепочки
наследования запрещены (T-02). Компонент `PathMover` двигает любой `Node3D` и не знает, что
двигает.

**Логика** `PathMotion` (`scripts/components/motion/path_motion.gd`, `RefCounted`) — чистая функция
времени:
- `static func from_config(config: PathMoverConfig, travel: Vector3) -> PathMotion`;
- `func offset_at(t: float) -> Vector3` — туда-обратно по прямой от `0` до `travel` с
  постоянной скоростью и остановкой `dwell` на концах; `t < 0` → начало;
- `func period() -> float` — `2 * (|travel| / speed + dwell)`.

**Конфиг** `PathMoverConfig`: `speed: float` — м/с — `1.0`; `dwell: float` — с — `0.5`.
Длина и направление хода — `@export var travel: Vector3` у узла (ставит левел-дизайнер, как
`LaserBeam.length`).

**Узел** `PathMover` (`scripts/components/motion/path_mover.gd`, `extends Node`): `@export var target:
Node3D` (по умолчанию родитель), `@export var travel: Vector3`, `@export var config`;
`func bind_clock(clock: SectionClock) -> void`; в `_physics_process`:
`target.position = _origin + motion.offset_at(clock.elapsed_now())`. Без секции (сцена
сама по себе) — свои часы с `_ready`. Группа `path_movers`: `SectionRoot` после создания
`Content` вызывает `bind_clock` у каждого.

**Часы секции** `SectionClock` (`RefCounted`): `start(now_usec: int)`, `pause(now_usec: int)`,
`resume(now_usec: int)`, `elapsed(now_usec: int) -> float`, `set_elapsed(seconds: float,
now_usec: int)`; `elapsed_now()` — обёртка с `Time.get_ticks_usec()`. Время — параметр,
поэтому логика детерминирована и тестируется без кадров.

**Детерминизм без синхронизатора.** Положение — функция общего времени секции, а время
двигают только события хоста: `level_started` (все часы с нуля), `section_reset` (часы
текущей секции с нуля, остальные продолжают), `alarm_started` (все на паузе — луч замирает,
К34), `checkpoint_reached` (ничего). Клиент получает события на одностороннюю задержку
позже, поэтому весь его мир сдвинут на неё одинаково — у хоста и клиента луч в одном месте
«без учёта задержки» (К32). Подключившийся получает `clocks: {section_id: elapsed}` в
`LevelRoot._apply_full_state`.

**Как сочетается с «касание судит владелец»** (T-15, К35). Владелец персонажа судит касание
по своему экрану: свой персонаж без задержки, луч — по своим часам. Что видел игрок, то и
засчитано. Хост факт не перепроверяет по своему положению луча (там и тело, и луч сдвинуты
по-разному), только допуск правдоподобия (`obstacles.md`, раздел 6: `report_tolerance` ≫
`speed × задержка`). Свободный алмаз судит хост по своим часам. Касание движущейся
`Area3D` неподвижного тела ловится физикой (риск — проверяет интеграционный тест
`test_moving_beam_trips_standing_player`).

**Сцена** `scenes/props/moving_laser_beam.tscn`: `MovingLaser` (`Node3D`) → `LaserBeam`
(экземпляр) + `PathMover` (`target = ../LaserBeam`) + `Rails` (`PathRails`, `Node3D`:
строит тонкий меш направляющих по `travel` в `_ready`). Контракт препятствия — у `LaserBeam`
(группа `obstacles`), секция находит его как обычно. Гудение (`LaserAudio`, 3D) — ребёнок
луча, едет вместе с ним (К36).

Реализовано в DIA-14: `scripts/components/motion/path_motion.gd`, `path_mover.gd`, `path_rails.gd`,
`scripts/components/clock/section_clock.gd`, `data/path_mover_config.tres`; часы секции ведёт
`LevelRoot` событиями уровня, подвижные узлы получают их через `SectionRoot.bind_clock`.

## 5. Конфиги вместо констант (замечание ревью F-001 № 7, T-37)

Всё, что подбирают на плейтесте, — в `.tres` (`ARCHITECTURE.md`, «Почему не…»):
`CaughtFeedbackConfig` (`data/caught_feedback_config.tres`): `tilt_degrees: float = 28.0`,
`blink_color: Color = Color(1, 0.9, 0.2)`, `blink_hz: float = 5.0` — значения как сейчас в
константах `caught_feedback.gd`. Так же — `HudConfig` (`data/hud_config.tres`, DIA-52): `event_seconds`, `low_stamina_ratio`,
цвета полоски. Форматирование текста — `HudFormatter`/`HudMessage`, вид — `Hud`.

## 6. Движение персонажа (DIA-55)

Движение — компонент `PlayerMovement` (`Node`, ребёнок `Player`), данные — `MovementConfig`
(`data/movement_config.tres`), правила — `MovementRules` (`RefCounted`, без узлов/`Input`/физики).
Компонент читает ввод, считает гравитацию, прыжок, скорость и поворот, единственный пишет
`velocity` и вызывает `move_and_slide()`. `_physics_process` включён только у владельца
персонажа (T-04), у остальных физика движения не обрабатывается. `Player` — точка сборки:
делегирует `set_controls_locked()`/`is_controls_locked()`; вид и мышь — компонент `Camera`
(§8), `Player` отдаёт его базис вида методом `view_basis()`.

Модификаторы движения — утиный контракт (T-31): компонент `Player` в группе
`movement_modifiers` обязан иметь `speed_multiplier() -> float`, `can_jump() -> bool`,
`can_interact() -> bool`; `MovementModifiers` перемножает множители и складывает запреты
логическим И. Сейчас поставщик один — `PlayerCarry` (0.55 и запрет прыжка/взаимодействия с
алмазом); совместное несение (DIA-50) добавит `CoopCarry`, эффекты — свои компоненты, без
правок в `Player` и `PlayerMovement`. Соответствие контракту проверяет
`tests/integration/test_movement_modifier_contract.gd`, новую реализацию добавляют в его
список.

Блокировка управления на время тревоги секции (T-20) живёт в `PlayerMovement`: движение и
прыжок не реагируют на ввод, гравитация и камера работают; `SectionRoot` по-прежнему зовёт
`Player.set_controls_locked()`.

Физика тела выключается отдельно от ввода: `set_body_enabled(false)` (DIA-66) останавливает
`_physics_process` и обнуляет `velocity`, но камера и мышь продолжают работать. Так
`PlayerRagdoll` на поимке гасит корень персонажа — кости падают отдельно, а камера не
проваливается сквозь пол; на сбросе секции `set_body_enabled(true)` возвращает физику.
## 7. Событийный трекинг состояния (DIA-56)

Состояние, нужное нескольким потребителям, отдаётся типизированным снимком, а не чтением
полей чужой реализации. Контракт источника статуса (утиный, T-31): сигнал
`status_changed(status: CarryStatus)` и метод `status() -> CarryStatus` для начального
снимка; снимок содержит `carrying`, `stamina_current`, `stamina_max`, `stamina_ratio`,
`stamina_min_ratio`. Сейчас источник — `PlayerCarry`; HUD подписывается через
`Hud.bind_status_source(source: Node)` и берёт данные из payload; так же сюда смогут
подписаться звук, подсказки и телеметрия, не зная про `PlayerCarry`. Секция сообщает тайминг
презентации событием `SectionRoot.reset_scheduled(delay: float)`, а не через чтение
`SectionConfig` подписчиком; визуальные числа затемнения — в `HudConfig.fade_seconds`.
Контракт проверяет `tests/integration/test_status_events.gd`.

## 8. Вид от третьего лица (DIA-57)

Вид — компонент `PlayerCamera` (`Node`, ребёнок `Player`, узел `Camera`), данные —
`CameraConfig` (`data/camera_config.tres`), правила — `CameraRules` (`RefCounted`: пределы
наклона, чувствительность, накопление и обёртка yaw), правила гашения — `CameraClipRules`
(`RefCounted`, см. «Камера прижата»). Компонент владеет поддеревом
`Pivot → SpringArm3D → Camera3D` и мышью: при включении камера становится текущей и курсор
захватывается, `_unhandled_input` читает `InputEventMouseMotion` и зовёт `look(relative)`.
Публичный метод `look()` — граница для тестов и для эффектов: тряска, наклон, зум,
смена плеча добавляются методами этого компонента и его конфигом, а не кодом в `player.gd`.

`Player` про вид не знает: он не читает мышь, не хранит пределы наклона и не трогает
`SpringArm3D`. Наружу он отдаёт только `view_basis()` для движения (компонент `Movement`
считает направление относительно вида). Включается компонент сам по праву владения
персонажем (T-04), у чужих персонажей вид выключен. Соглашения о наклоне и захвате курсора
на время тревоги секции (T-20) не меняются: блокируется движение, а не вид.

**Камера прижата (DIA-1).** В `CameraConfig` добавились поля геометрии вида и пороги
гашения, все — в метрах: `min_spring_length` (минимум пружины), `shoulder_offset` (сдвиг
вбок, плечо), `spring_radius` (радиус сферы `SpringArm3D`), `near_plane` (near камеры,
меньше `min_spring_length`) и пороги близости `hide_self_distance` / `hide_partner_distance`
(`0` — гасить только внутри тела, `< 0` — правило выключено; запас порога напарника
покрывает задержку сети). Числа живут в `data/camera_config.tres`, `player.tscn` и
`project.godot` не меняются: `apply_config()` ставит из конфига то, что читается один раз
(near и копию формы сферы); кламп, плечо и пороги гашения читаются каждый кадр.

Правила — `CameraClipRules` (`RefCounted`, только `static`, без узлов и физики — слой
логики по T-31): `effective_length()` клампит длину пружины, `clearance()` считает просвет
от точки до поверхности капсулы тела (`max(0, расстояние до отрезка − радиус)`, торцы
учтены), `should_hide()` решает «ближе порога — не рисовать». `PlayerCamera` меряет
просвет от фактического положения камеры до поверхности капсулы и гасит `Body/Pose` — не
`Body`, иначе погас бы алмаз в `HoldPoint`; просвет отдаёт `Player.body_clearance()`,
видимостью владеет он же (`set_model_visible()/is_model_visible()`). Обновление — в
`_process` и `_physics_process`, оба с приоритетом 100: `SpringArm3D` ставит камеру в
своём физическом кадре, и без поправки в обеих фазах между ними камера оказывается ближе
`min_spring_length`; `set_active(false)` и `_exit_tree` возвращают модели. Маска пружины
остаётся `world`: напарник камеру не сжимает (decision-02 B), его модель гаснет по тому же
правилу с другим порогом.

Это локальная презентация по T-48: `pose.visible`, длина пружины, плечо и near не
реплицируются, новых RPC и синхронизаторов нет — на каждой машине своя камера и своё
решение. В каталоге §2 контракт по-прежнему «одна реализация»: отдельный контрактный тест
не заводится, покрытие дают юнит-тесты правил `test_camera_clip_rules.gd` и интеграционные
`test_player_camera.gd`, а связи чисел в `.tres` и сцене сторожит `test_camera_config.gd`.

## 9. Уровень и секции (DIA-12)

Тревогу, сброс и состояние уровня ведёт `LevelRoot` (`scripts/level/level_root.gd`, скрипт
корня сцены уровня), правила — `LevelFlow` (`RefCounted`, `game-flow.md` §3), внутри него
существующий `SectionReset`: правило «одно срабатывание — один сброс» (T-17) осталось в одном
месте. Секция `SectionRoot` отвечает только за своё содержимое: находит препятствия по группе
`obstacles`, сообщает о срабатывании в `LevelRoot.report_caught()` и по событию уровня
взводит или снимает их (`set_obstacles_armed`). Подписчики (`Hud`, `CaughtFeedback`,
`SectionAudio`) получают `alarm_started(cause, actor_id)`, `reset_scheduled(delay)` и
`section_reset(section_id)` от уровня, а не от секции; подключившийся получает тревогу
событием, а не только состоянием (T-34). Пересоздание `Content` (T-25) и чекпоинты (T-24) —
следующие шаги DIA-12.

## 10. Действия персонажа (DIA-58)

Действие персонажа — локальная машина `ActionState` (`RefCounted`: какое действие идёт,
сколько осталось, почему сорвалось) и компонент `PlayerActions` (`Node` у `Player`),
который переводит ввод и состояние мира в её вызовы. Тайминг и отмена локальные: хост об
отмене не узнаёт, а эффект по-прежнему применяют существующие `request_pick_up` /
`request_put_down`, поэтому новых RPC нет (`docs/work/DIA-58-player-actions/plan.md`).
Числа — `ActionConfig` (`data/action_config.tres`): сейчас «взять» 0 с, «положить» 0,45 с,
отмена движением, прыжком, тревогой и потерей алмаза; числа позы-заглушки действий и прицела —
записи реестра `ActionPresentationConfig` (`data/action_presentation_config.tres`, DIA-98).
Слой позы пишет только свои оси `Body/Pose` (поворот по X и позицию по Y): наклон поимки в `.z`
держит `CaughtFeedback`, и аниматор его не затирает (DIA-80).

Презентация действием не управляет: `PlayerAnimator` (поза на `Body/Pose`, клип через
`AnimationPlayer`) читает общий канал `Player.presentation()` (DIA-98, подраздел ниже), `Hud`
(подсказка «кладёшь…») — локальный снимок машины `ActionSnapshot` по контракту T-31
(сигнал `action_changed(snapshot)` и метод `snapshot()`), как `CarryStatus` в DIA-56; сети это
не касается.
Настоящая анимация и звук добавляются подписчиками, без правок машины. Машина не знает про
алмаз: идентификаторы действий и правила приходят из конфига, а «что значит действие» —
в `PlayerCarry`; перевод всех действий на машину — DIA-59; прицел броска — DIA-60, он уже в этой
машине как удерживаемое действие (§12).

### Один канал презентации действий (DIA-98, T-59/T-60; принято H2 2026-12-10)

Причина: `ActionSnapshot` локален, машина действий у чужого персонажа не тикает, поэтому поза
действия у напарника не появлялась; точечный RPC на каждое действие отклонён владельцем как
архитектурно неверный. Решение — общий канал и реестр в данных, а не новый RPC на случай.

- **Канал.** `Player` держит снимок `ActionPresentation` (`action_id: StringName`, `active: bool`)
  и RPC `@rpc("authority", "call_local", "reliable") _apply_action_presentation(action_id,
  active)`. Владелец — владелец персонажа (T-04); событие испускается на смене по сигналам
  `PlayerActions.action_started` / `action_finished` / `action_cancelled`, а не опросом (T-08).
  Канал однозначный: одновременно активно не больше одного действия (`ActionState`), поэтому
  приоритетов внутри канала нет; повтор той же пары ничего не перезапускает
  (`ActionPresentationRules.next()` → `null`). Контракт наблюдателя — T-31: сигнал
  `presentation_changed(presentation)` + метод `presentation()`.
- **Реестр — данные.** `ActionPresentationConfig` (`data/action_presentation_config.tres`):
  записи `action_id → clip` (клип библиотеки `AnimationPlayer`) либо `pose` (`ActionPoseOffset`:
  кость, ось, градусы) плюс `kind` (`ONE_SHOT`/`HOLD`), тайминги входа/выхода, присед и наклон
  `Body/Pose`. Новая анимация существующего действия — запись и клип, правок кода ноль; нет
  записи (неизвестный `action_id`, сборка другой версии) — молча ничего. `kind` — поле записи
  (`ActionPresentationRecord.Kind`): по нему аниматор выставляет режим клипа (`HOLD` —
  `LOOP_LINEAR`, `ONE_SHOT` — `LOOP_NONE`, один раз и последний кадр; уточнено по коду).
  Числа поз-заглушек DIA-83 переехали в записи без изменения значений, `ActionPoseConfig` и
  `data/action_pose_config.tres` удалены.
- **Наблюдатели.** `PlayerAnimator` играет клип или накладывает позу по записи — на всех
  машинах одинаково, ветки «владелец/напарник» нет; `ActionAudio` (DIA-42) подпишется на тот же
  снимок, поле `sound` появится в записи. `Hud` остаётся на `ActionSnapshot`: подсказка нужна
  только владельцу, содержит прогресс и по сети не идёт.
- **Границы.** Локомоушен (производное от реплицированной скорости), поза несения (производное от
  реплицированного переноса), линия и кольцо прицела (локальное предсказание) в канал не входят
  (T-07, T-48, T-53). Канал — только презентация и никогда не источник правды об игре.
- **Позднее подключение.** Идущая поза не догоняется: канал разовый, при догоне не играет
  (`game-flow.md` §6). Подробности, файлы и тесты — `docs/work/DIA-98-action-presentation/plan.md`;
  журнал — T-59…T-61 («принято», H2 2026-12-10).

## 11. Совместное несение (принято, H2 2026-11-27)

Полное описание — `coop-carry.md`. Здесь — место в каталоге (в плане DIA-50 этот раздел
шёл как §6, до разделов DIA-55…DIA-58):

- **Модель несения A/B** — сменная стратегия (`BalanceCarry` сейчас; `RigidCarry` позже)
  с контрактом из семи методов (`reset`, `update`, `request_level`, `lean`, `magnitude`,
  `is_fallen`, `fall_direction`) и общим контрактным тестом
  `tests/integration/test_coop_carry_contract.gd`. Реализация добавляется в список
  (фабрику `_models(config)`) в начале этого теста — как сцены препятствий в T-16.
- **Узел-адаптер** `CoopCarry` (`Node`, ребёнок `Diamond` в `diamond.tscn`): собирает вход
  модели из персонажей, на хосте шагает модель, на клиенте сглаживает реплицированный
  крен, испускает сигналы; `Diamond` их переиспускает (как `DurabilityComponent`, §3).
- **Пара носильщиков** — расширение существующего `CarryRules` (второй носильщик,
  подхват/выход/положить), без нового класса состояния.
- **Крен** — непрерывное поле `Diamond.net_balance` в синхронизаторе алмаза; дискретное —
  событиями от хоста. HUD-шкала подписана на сигналы `Diamond`; конфиг —
  `CoopCarryConfig`.

## 12. Прицел и траектория броска (DIA-60)

Прицел — не новая машина состояний, а **удерживаемое действие** той же `ActionState`
(§10, T-52): `&"throw"` лежит в таблице действий с нулевой длительностью и в списке
`HELD_ACTIONS`, поэтому `start()` не завершает его в том же кадре, `update()` время копит и не
кончает, а кончает `release()` — как обычный `finished`, с тем же эффектом (бросок). `cancel()`
остаётся отменой без эффекта, после неё `release()` возвращает `false`. Ввод не переехал:
`PlayerCarry` по нажатию `throw_diamond` стартует прицел (только с алмазом в руках и не вдвоём),
по отпусканию зовёт `PlayerActions.release()`, причём **отпускание обрабатывается до гейта
занятости** — иначе правило «пока действие идёт, ввод не принимается» съело бы бросок. Правила
отмены прицела — свои (`aim_cancel_on_move`/`aim_cancel_on_jump`, decision-02 = A: движение и
прыжок прицел не срывают), потеря алмаза (`LOST_ITEM`) и тревога (`LOCKED`) общие с §10.
Страховка от потерянного отпускания (потеря фокуса окна): `PlayerActions` раз в кадр проверяет
`Input.is_action_pressed("throw_diamond")` и снимает удержание причиной `RESET` **без броска** —
единственный опрос ввода в фиче, источник истины остаётся событием (T-08).

**Направление броска** (T-57, решение 04). Азимут берётся у модели — горизонталь фронта
персонажа (`Player.facing_direction()`, `LookDirection`); в прицеле корпус доворачивается к
камере (`PlayerMovement`), поэтому «куда смотрю» и «куда кидаю» совпадают по азимуту. Высота —
`view.pitch()` плюс постоянная поправка `throw_pitch_offset_deg` (заглушка +25°), зажатая в
`throw_pitch_min_deg…throw_pitch_max_deg` (заглушки −50…+50°); это и есть
`AimRules.throw_direction(flat_forward, pitch, offset_deg, min_deg, max_deg)`, результат —
`Player.aim_direction()`. Оси броска и взгляда **намеренно не совпадают**: при совпадении дуга
лежит на оси взгляда, камера смотрит вдоль неё, и на экране дуга схлопывается (замеры: 37 px при
наклоне −15°, 85 px при 0°, 137 px при +15°; A/B прицельной камеры дал 37 → 41 px, то есть
перемещением камеры это не лечится). С поправкой ось уходит с оси взгляда на 25–40°, и дуга
читается сбоку без новых эффектов. Следствия для ощущения: бросок по умолчанию идёт **вверх**
(≈ +10° при стартовом наклоне −15°), «под ноги» — только взглядом вниз и не круче −45°; при
текущих пределах вида (−70…+25°) угол броска лежит в **[−45°, +50°]**, поэтому верхняя граница
срабатывает ровно на пределе взгляда вверх, а нижняя остаётся страховкой на случай смены
пределов. Числа — заглушки `AimConfig`, подбираются на H3 без правок кода. Проверка направления
на хосте при этом **не меняется** (`sanitize_throw_direction`, `throw_min_*` по-прежнему
выводятся из пределов вида, связь сторожит `test_aim_config`).

Траектория — **локальное предсказание** (T-53), а не общее состояние. Логика `AimRules`
(`RefCounted`, только `static`, без узлов, физики, `Input` и `ProjectSettings`) считает дугу по
направлению `Player.aim_direction()` (T-57) теми же числами, что у тела алмаза: `throw_speed`,
`throw_lift`, гравитация проекта, затухание
`RigidBody3D` (`linear_damp` в режиме `COMBINE` складывается с `physics/3d/default_linear_damp`)
и шаг `1 / Engine.physics_ticks_per_second`; интегрирование — полушаговый Эйлер
(`v += g·step; v *= 1 − damp·step; p += v·step`), точки равномерны по времени, обрыв — по
первому из пределов (`line_length`, `prediction_seconds`), обрезка по длине — интерполяцией
дуги, а не «перелетевшей» точкой. Результат — `ThrowPath` (точки, времена, `CutReason`), payload
как `CarryStatus`: времена нужны тесту К2, чтобы сравнивать предсказание с полётом в один
момент. Расхождение модели с движком измерено при разборе плана: worst 0,021 м на 1,13 с при
допуске К2 0,25 м на 8 м.

**Презентация.** `PlayerAim` (узел `Aim`, `MeshInstance3D` у `Player`) строит одну ленту
`ImmediateMesh` (`PRIMITIVE_TRIANGLE_STRIP`, вершины `AimRules.ribbon`, материал
`StandardMaterial3D` без освещения, с альфой `AimConfig.alpha` и **`no_depth_test`**) и обрывает
её первым попаданием луча по слою `world` (`маска 1`, T-09) — луч идёт по кускам дуги, поэтому
сквозь стену линия не уходит (К5). Глубина отключена не для эффекта: камера стоит за спиной и
смотрит почти вдоль броска, дуга оказывается за силуэтом персонажа, и с тестом глубины линии
не видно вообще (H3: логика работала — `is_aiming`, точки, обрыв о пол, — а владелец прицела не
увидел). Цена приёма: линия может оказаться поверх предмета, который ближе к камере, чем сама
дуга (угол проёма, колонна), — проверяется на H3. Узел — ребёнок `Player`, а не `Body/Pose`:
гашение модели камерой (DIA-1) погасило бы и линию. Работает он только у владельца
(`set_physics_process(is_multiplayer_authority())`), у напарника выключен и невидим; `rebuild()`
идёт из `_physics_process` с `process_physics_priority = 110`, потому что физика мира доступна
только в физическом кадре, а камеру надо брать уже поправленной (у неё приоритет 100). Числа
линии — `AimConfig` (`data/aim_config.tres`: длина 14 м, 24 точки, ширина 15 см, прозрачность
0,65, предсказание 2 с, T-55; ширина и прозрачность подняты после H3 — при 4 см и 0,35 дуга на
экране ≈37–137 px не читалась), числа направления — поправка +25° и границы −50…+50° (T-57),
числа полёта — `DiamondConfig` и физика тела алмаза; цвет — константа-заглушка (стиль не выбран,
вопрос 7 `DESIGN.md`). Линия локальна (T-48): по сети не передаётся, чужой линии нет.

**Заморозка прицела** (T-58, решение 05). Пока идёт прицел, зажатая правая кнопка мыши фиксирует
направление броска и разворот корпуса: `PlayerCarry` ловит `InputEventMouseButton` с
`MOUSE_BUTTON_RIGHT` до гейта занятости и зовёт `Player.set_aim_lock(true/false)`;
`Player.aim_direction()` при заморозке возвращает направление, снятое в момент нажатия, а
`PlayerMovement` не доворачивает корпус ни к виду, ни к движению. Камеру при этом можно вести
свободно, и именно это делает дугу и кольцо читаемыми: при камере, уве́денной на 40°, дуга видна
целиком. Заморозка снимается отпусканием кнопки и сама — когда прицел кончился (отпускание F,
отмена `LOST_ITEM`/`LOCKED`). Нового действия ввода не вводилось: `project.godot` не менялся,
H2 не требовался.

**Кольцо в точке падения** (T-57, решение 04). Рядом с лентой `PlayerAim` держит дочерний
`MeshInstance3D` — плоское кольцо радиусом `AimConfig.marker_radius` (0,35 м, заглушка стиля),
с тем же материалом и `no_depth_test`. Оно ставится в точку падения полного предсказания и видно только тогда, когда
прицел идёт и есть полное попадание. Считается оно отдельным предсказанием до `prediction_seconds`,
а не по нарисованной дуге: дуга обрывается на `line_length`, и у крутого переброса она кончается в
воздухе, хотя точка падения есть (К5 — обрыв по слою `world` тем же лучом). Кольцо кладётся по
нормали поверхности попадания, поэтому на стене висит на стене. Локально,
как и линия: у напарника его нет, по сети оно не идёт. Полоса по полу как индикатор дальности
отклонена владельцем: на перебросах через препятствия она врёт.

**Событие прицела для напарника** (T-56, decision-03 = B; **канал заменён T-61, DIA-98** — см.
следующий абзац, код уже на общем канале). Поза и разворот корпуса читаются
напарником, но `ActionSnapshot` локальный, поэтому признак прицела реплицировался отдельно:
`Player.aiming` и RPC `@rpc("authority", "call_local", "reliable") _apply_aim(aiming_now: bool)`.
Шлёт только владелец персонажа — Godot сам проверяет это режимом `authority` (авторитет узла
`Player` — его владелец, T-04), у себя событие выходит сразу (`call_local`) и ничего не
перебивает: у владельца признак идёт из снимка своей машины действий. Синхронизатор персонажа
**не меняется**: признак дискретный и идёт событием (T-07), реплицируемого поля `aiming` нет —
это сторожит `test_net_replication_config.gd` (конфигурация RPC читается у скрипта:
`Script.get_rpc_config()`, `RPC_MODE_AUTHORITY` + `TRANSFER_MODE_RELIABLE`). Ограничение:
признак не входит в полное состояние, поэтому пир, подключившийся во время чужого прицела,
увидит позу только на следующем (досылка — отдельная правка, `game-flow.md` §6 не расширялся);
широковещание клиента рассчитано на двух игроков (`Network.MAX_PLAYERS = 2`).

**Прицел вливается в общий канал презентации действий (DIA-98, T-61; принято H2 2026-12-10,
`decision-01` = A).** `_apply_aim` и поле `Player.aiming` ушли из кода; прицел ездит тем же
событием `_apply_action_presentation(&"throw", active)` (T-59), потому что это то же
удерживаемое действие той же машины, а отдельный канал заставлял бы заводить новый RPC на
каждое будущее удерживаемое действие и оставлял в аниматоре ветку «владелец/напарник».
`Player.is_aiming()` остаётся публичным запросом и считается из `presentation()`;
`PlayerMovement` и `PlayerAim` не меняются.
Ограничение позднего подключения сохраняется и записывается явно. Подробности —
`docs/work/DIA-98-action-presentation/plan.md`, «Прицел: вливается в канал».

**Проверка направления на хосте** (T-54). `Diamond.request_throw(direction)` не обнуляет
вертикаль: направление считает клиент (азимут от модели, высота от наклона вида с поправкой —
T-57), и хост проверяет правдоподобие
`CarryRules.sanitize_throw_direction()` — порядок операций обязателен, по нему написаны тесты:
нечисловой/вырожденный вход → запасное; нормализация; горизонталь проверяется по **присланному**
направлению (после подрезки вертикали она всегда ≥ 0,31, и проверка стала бы мёртвой); вертикаль
подрезается, горизонталь пересобирается до единичной длины; запасное — горизонталь `fallback`
персонажа. Числа — `DiamondConfig.throw_min_vertical = -0.95` и `throw_min_horizontal = 0.3`;
они не баланс, а страховка от абсурда и **выводятся из пределов наклона вида** (положительный
`pitch` — взгляд вверх): `throw_min_vertical <= sin(pitch_min_deg) = -0.94`,
`throw_min_horizontal <= cos(pitch_min_deg) = 0.34`, иначе хост подрезал бы законный бросок и
линия разошлась бы с полётом (К2). После T-57 это строже необходимого (угол броска не ниже
−45°, то есть вертикаль не ниже ≈ −0,71), но числа хоста не меняются: тест сторожит худший
случай «пределы вида расширили, а страховку забыли». Связь сторожит контент-тест
`test_aim_config.gd`. Полёт хост не пересчитывает — скорость и подъём прежние
(`throw_speed`, `throw_lift`).

**Наблюдатели.** `HudFormatter` отдаёт подсказку `hud.action.aiming` по локальному снимку
`ActionSnapshot` (T-48, §10), `PlayerAnimator` держит позу прицела из одного снимка канала:
`presentation()` — на всех машинах (DIA-98), `is_aiming()` остаётся запросом для `PlayerMovement`
и `PlayerAim`; `PlayerMovement` единственный пишет `Body.rotation.y` и в прицеле поворачивает
корпус к горизонтали вида. Числа позы — записи реестра
(`data/action_presentation_config.tres`; перенесены из `ActionPoseConfig` без изменения чисел,
DIA-98).
Тесты: `test_aim_rules.gd`, `test_aim_config.gd`, `test_player_aim.gd`,
`test_player_animator_pose.gd`, `test_hud_action_hint.gd`, `test_net_replication_config.gd`,
`test_action_presentation.gd`, `test_action_presentation_config.gd`,
`test_player_action_presentation.gd`; план и решения — `docs/work/DIA-60-aim-throw/`,
`docs/work/DIA-98-action-presentation/`.
