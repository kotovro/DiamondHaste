# Персонаж — `scripts/player/`

Модуль персонажа игрока: точка сборки `Player` и дочерние компоненты — движение, перенос алмаза с выносливостью, вид от третьего лица, позы и регдолл — плюс чистые правила и конфиги.
Знает свою сцену `scenes/player/player.tscn`, ввод владельца и запросы к алмазу; правила тревоги, UI, сетевой транспорт и содержимое уровня — вне его.

## Файлы

| файл | класс и слой | роль |
|---|---|---|
| `player.gd` | `Player` — узел (`CharacterBody3D`) | Точка сборки: authority по имени узла, ссылки на компоненты, ответы о себе (`view_basis()`, `get_hold_transform()`, `get_drop_position()`, `body_clearance()`), видимость модели (`set_model_visible()/is_model_visible()` на `Body/Pose`). |
| `player_movement.gd` | `PlayerMovement` — узел (`Node`) | Читает ввод владельца, единственный пишет `velocity` и вызывает `move_and_slide()`. |
| `movement_rules.gd` | `MovementRules` — логика | Целевая скорость, разгон, поворот, скорость прыжка из `MovementConfig`. |
| `movement_config.gd` | `MovementConfig` — данные | `data/movement_config.tres`: скорость, разгон, прыжок, поворот. |
| `movement_modifiers.gd` | `MovementModifiers` — логика | Композиция утиного контракта группы `movement_modifiers`: произведение множителей, логическое И запретов. |
| `player_carry.gd` | `PlayerCarry` — узел (`Node`) | Перенос, передача и бросок запросами к алмазу, выносливость, снимок `CarryStatus`. |
| `carry_config.gd` | `CarryConfig` — данные | `data/carry_config.tres`: множители скорости и выносливость. |
| `carry_status.gd` | `CarryStatus` — логика (снимок) | Payload переноса и выносливости для подписчиков. |
| `stamina.gd` | `Stamina` — логика | Расход и восстановление выносливости, порог подъёма, сигналы. |
| `player_camera.gd` | `PlayerCamera` — узел (`Node3D`) | Поддерево `Pivot → SpringArm3D → Camera3D`, мышь, захват курсора, `look()`, `view_basis()`; геометрия вида (минимум пружины, плечо, near, радиус сферы) и гашение своей модели и напарников из группы `players` — локально. |
| `camera_rules.gd` | `CameraRules` — логика | Чувствительность, пределы и стартовый наклон, накопление yaw. |
| `camera_clip_rules.gd` | `CameraClipRules` — логика | Длина пружины после клампа, просвет до поверхности капсулы тела и правило «ближе порога — не рисовать»; без узлов, физики и `Input`. |
| `camera_config.gd` | `CameraConfig` — данные | `data/camera_config.tres`: мышь, наклон, два порога гашения, минимум пружины, плечо, радиус сферы, near. |
| `player_animator.gd` | `PlayerAnimator` — узел (`Node`) | Ретаргет CC0-клипов на скелет, выбор Idle/Walk/Jog/Jump, поза несения. |
| `carry_pose_rules.gd` | `CarryPoseRules` — логика | Режим позы, вес перехода, ограничение крена пары. |
| `carry_pose_config.gd` | `CarryPoseConfig` — данные | `data/carry_pose_config.tres`: углы и тайминги позы. |
| `player_ragdoll.gd` | `PlayerRagdoll` — узел (`Node`) | Обмякание по тревоге, подъём по сбросу, гасит физику корня. |
| `caught_feedback.gd` | `CaughtFeedback` — узел (`Node`) | Наклон `Body/Pose` и мигание мешей у пойманного. |
| `caught_feedback_config.gd` | `CaughtFeedbackConfig` — данные | `data/caught_feedback_config.tres`: наклон, цвета, частота. |
| `character_skin.gd` | `CharacterSkin` — данные | Скин: цвета по слотам модели (`Mask`, `Accent`, …), `data/skins/*.tres`. |
| `character_skin_applier.gd` | `CharacterSkinApplier` — узел (`Node`) | Красит меши модели под скин: копия материала на экземпляр через `surface override`. |
| `skin_catalog.gd` | `SkinCatalog` — данные | Каталог `data/skins/catalog.tres`: скин хоста и клиента, выбор по peer id. |

## Классы и API
### `Player` — `player.gd`
- Роль: точка сборки и владелец; ввода не читает, правил не считает; `respawn*` выполняет только на своём пире. Владелец визуальной модели `Body/Pose` и геометрии тела: по запросу камеры отвечает просветом до поверхности капсулы и прячет/возвращает модель.
- API: `get_hold_transform() -> Transform3D`, `get_drop_position() -> Vector3`, `facing_yaw() -> float`, `facing_direction() -> Vector3`, `view_basis() -> Basis`, `body_clearance(point: Vector3) -> float`, `set_model_visible(model_visible: bool)`, `is_model_visible() -> bool`, `set_controls_locked(locked: bool)`, `is_controls_locked() -> bool`, `respawn()`, `respawn_at(point: Transform3D)`, `apply_skin(character_skin: CharacterSkin)`, `character_skin() -> CharacterSkin`; поля `movement: MovementConfig`, `skin_catalog: SkinCatalog`, `body`, `pose`, `skin_applier`, `hold_point`, `carry`, `caught_feedback`, `ragdoll`, `motion`, `view`.
- Модель: скрывается ровно `Body/Pose`, не `Body` — в `Body` лежат `HoldPoint` и алмаз в руках, они должны оставаться видны (К11); видимость локальна и по сети не идёт. Тело без `CapsuleShape3D` → `body_clearance() == INF`, правило гашения для него выключено (без предупреждения в редакторе).
- Зависит от: свои компоненты, `MovementConfig`, `CameraClipRules.clearance()`; используется `Main`, `LevelRoot`, `Diamond`, `PlayerCamera` (просвет и гашение), тестами `test_player_movement.gd`, `test_player_camera.gd`.
### `PlayerMovement` — `player_movement.gd`
- Роль: единственный писатель `velocity` и вызывающий `move_and_slide()`; `_physics_process` только у владельца; при `_controls_locked` ввод игнорируется, гравитация остаётся.
- API: `refresh_modifiers()`, `modifier_nodes() -> Array[Node]`, `set_controls_locked(locked: bool)`, `is_controls_locked() -> bool`, `set_body_enabled(enabled: bool)`, `is_body_enabled() -> bool`; поля `config: MovementConfig`, `rules: MovementRules`.
- Зависит от: `MovementRules`, `MovementModifiers`, `Player.view_basis()`; используется `Player`, `PlayerRagdoll`, тестом `test_player_movement.gd`.
### `MovementRules` — `movement_rules.gd`
- Роль: чистая арифметика движения без узлов, `Input` и физики.
- API: `static from_config(source: MovementConfig) -> MovementRules`, `config() -> MovementConfig`, `target_velocity(direction: Vector3, speed_multiplier: float) -> Vector3`, `approach_velocity(current: Vector3, target: Vector3, delta: float) -> Vector3`, `turn_yaw(current_yaw: float, direction: Vector3, delta: float) -> float`, `jump_velocity() -> float`.
- Зависит от: `MovementConfig`; используется `PlayerMovement`, `test_movement_rules.gd`.
### `MovementConfig` — `movement_config.gd`
- Роль и API: данные `data/movement_config.tres`; `@export walk_speed = 5.0`, `acceleration = 30.0`, `jump_velocity = 4.8`, `turn_speed = 12.0`.
- Связи: читают `Player.movement`/`PlayerMovement.config` и `MovementRules`; тест `test_movement_rules.gd`.
### `MovementModifiers` — `movement_modifiers.gd`
- Роль: композиция утиного контракта группы `movement_modifiers`; множители перемножаются, запреты складываются логическим И.
- API: `static speed_multiplier(providers: Array[Node]) -> float`, `static can_jump(providers: Array[Node]) -> bool`, `static can_interact_with_objects(providers: Array[Node]) -> bool`.
- Связи: вызывает `PlayerMovement`; поставщик — `PlayerCarry` с методами `speed_multiplier()`, `can_jump()`, `can_interact_with_objects()`; тесты `test_movement_modifiers.gd`, `test_movement_modifier_contract.gd`.
### `PlayerCarry` — `player_carry.gd`
- Роль: перенос алмаза одним и двумя игроками и выносливость; несёт ли персонаж — приходит событием `Diamond.carrier_changed`, действия уходят запросами `request_*` хосту.
- API: сигналы `carrying_changed(carrying: bool)`, `status_changed(status: CarryStatus)`; `bind_diamond(diamond: Diamond)`, `status() -> CarryStatus`, `is_carrying() -> bool`, `pick_up()`, `join_carry()`, `leave_carry()`, `put_down()`, `pass_diamond()`, `throw_diamond()`, `is_coop() -> bool`, `balance() -> Vector2`, `speed_multiplier() -> float`, `can_jump() -> bool`, `can_interact_with_objects() -> bool`; поля `config: CarryConfig`, `stamina: Stamina`.
- Зависит от: `Diamond`, `Stamina`, `CarryConfig`, `CarryStatus`, `Player`; используется `Main._on_player_ready()` (`carry.bind_diamond`), `Hud.bind_status_source()`, `PlayerAnimator`, `MovementModifiers`, тестами `test_diamond_carry.gd`, `test_status_events.gd`, `test_movement_modifier_contract.gd`.
### `CarryConfig` — `carry_config.gd`
- Роль и API: данные `data/carry_config.tres`; `@export speed_multiplier = 0.55`, `coop_speed_multiplier = 0.75`, `max_stamina = 100.0`, `drain_per_second = 12.0`, `regen_per_second = 25.0`, `min_stamina_to_pick_up = 30.0`.
- Связи: читают `PlayerCarry` и `Stamina.from_config()`; тест `test_stamina.gd`.
### `CarryStatus` — `carry_status.gd`
- Роль: снимок переноса и выносливости — payload сигнала и начальное состояние для подписчиков.
- API: `static of(status_carrying: bool, current: float, maximum: float, min_to_pick_up: float) -> CarryStatus`; поля `carrying`, `stamina_current`, `stamina_max`, `stamina_ratio`, `stamina_min_ratio`.
- Связи: создаёт `PlayerCarry.status()`; читают `Hud`, `test_status_events.gd`.
### `Stamina` — `stamina.gd`
- Роль: расход с алмазом, восстановление без него, порог подъёма; исполняется у владельца.
- API: сигналы `changed(current: float, maximum: float)`, `depleted`; `static from_config(config: CarryConfig) -> Stamina`, `tick(delta: float, carrying: bool)`, `can_pick_up() -> bool`, `is_depleted() -> bool`, `ratio() -> float`; поля `maximum`, `current`, `drain_per_second`, `regen_per_second`, `min_to_pick_up`.
- Связи: создаёт `PlayerCarry`; тест `test_stamina.gd`.
### `PlayerCamera` — `player_camera.gd`
- Роль: поддерево вида и мышь; включается сам у владельца, у чужого выключен; новые эффекты вида — методы компонента. Геометрию кадра (кламп пружины минимумом, плечо, near, радиус сферы) и гашение моделей обновляет в обеих фазах — в `_process` и в `_physics_process`, оба с приоритетом 100 (`process_priority`/`process_physics_priority`): `SpringArm3D` переставляет камеру в своём физическом кадре, поэтому поправка нужна и сразу после него, и в кадре; без физического прохода между физикой и `_process` камера стоит ближе `min_spring_length`.
- API: `set_active(active: bool)`, `is_active() -> bool`, `apply_config()`, `view_distance() -> float`, `look(relative: Vector2)`, `view_basis() -> Basis`, `yaw() -> float`, `pitch() -> float`; поля `config: CameraConfig`, `rules: CameraRules`, `pivot`, `spring_arm`, `camera`.
- Видимость: своя модель — по `hide_self_distance`, напарники из группы `players` — по `hide_partner_distance`; меряется просвет от фактического положения камеры до поверхности капсулы тела. Состояние не защёлкивается (пересчёт каждый кадр), а `set_active(false)` и `_exit_tree` возвращают всем скрытым моделям видимость (К5). Модель гаснет только на своей машине — это презентация, не сеть.
- Зависит от: `CameraRules`, `CameraClipRules`, `CameraConfig`, группы `players`, `Player.body_clearance()/set_model_visible()`; используется `Main._activate_local_view()`, `Player.view_basis()`, тестами `test_player_camera.gd`, контент-тестом `test_camera_config.gd`.
### `CameraRules` — `camera_rules.gd`
- Роль: чувствительность, пределы наклона (порядок в конфиге не важен), накопление yaw с обёрткой в `[-PI, PI]`.
- API: `static from_config(config: CameraConfig) -> CameraRules`, `look(current: Vector2, relative: Vector2) -> Vector2`, `sensitivity() -> float`, `pitch_min() -> float`, `pitch_max() -> float`, `start_pitch() -> float`.
- Связи: использует `PlayerCamera`; тест `test_camera_rules.gd`.
### `CameraClipRules` — `camera_clip_rules.gd`
- Роль: чистые правила «камера не проходит сквозь персонажа» (DIA-1) — состояние не хранит, только `static`, без узлов, физики и `Input`; узел меряет мир и передаёт сюда числа.
- API: `static effective_length(hit_length: float, min_length: float, max_length: float) -> float` — длина пружины после клампа: `hit` в `[min_length, max_length]`, отрицательный минимум считается нулём, при `min > max` возвращается минимум (камера у стены не ближе минимума); `static clearance(point: Vector3, body_start: Vector3, body_end: Vector3, body_radius: float) -> float` — просвет от точки до поверхности капсулы, `max(0, расстояние до отрезка − радиус)`, сферические торцы учтены, `0` — точка внутри или на поверхности; `static should_hide(clearance: float, distance: float) -> bool` — «просвет не больше порога»: порог `< 0` выключает правило, `0` гасит только внутри тела.
- Связи: вызывает `PlayerCamera`; `Player.body_clearance()` строит по нему просвет; тест `tests/unit/test_camera_clip_rules.gd` (торцы капсулы, перепутанные пределы, отрицательный и нулевой порог).
### `CameraConfig` — `camera_config.gd`
- Роль и API: данные `data/camera_config.tres`; мышь и наклон — `@export mouse_sensitivity = 0.003`, `pitch_min_deg = -70.0`, `pitch_max_deg = 25.0`, `start_pitch_deg = -15.0`; числа фикса (все — м, заглушки, подбираются на H3): `hide_self_distance = 0.6` и `hide_partner_distance = 1.0` — пороги гашения своей модели и напарника по просвету до поверхности капсулы (`< 0` — правило выключено, `0` — гасить только внутри тела); `min_spring_length = 0.8` — минимум пружины; `shoulder_offset = 0.3` — сдвиг вбок (плечо, `+` вправо); `spring_radius = 0.25` — радиус сферы пружины; `near_plane = 0.05` — near камеры, обязан быть меньше `min_spring_length`.
- Связи: читают `CameraRules`, `PlayerCamera` (пороги — каждый кадр, near и форма сферы — в `apply_config()`); назначается в `player.tscn`; тесты `test_camera_rules.gd`, `test_player_camera.gd`, контент-тест `test_camera_config.gd` (числа в `.tres`, связи `near < min_spring_length < 4.0`, маска `world`).
### `PlayerAnimator` — `player_animator.gd`
- Роль: ретаргет клипов Quaternius UAL на скелет (поправка rest-поз), выбор Idle/Walk/Jog_Fwd/Jump по реплицированной скорости, поза несения поверх `AnimationPlayer` при `process_priority = 100`.
- API: `bone_index(bone: String) -> int`, `play_pose(clip: String)`; поле `carry_config: CarryPoseConfig`; константы `LOCOMOTION_CLIPS`, `CARRY_BONES`, `MOVE_SPEED = 0.2`, `AIR_SPEED = 0.5`.
- Rest-позы: клип задаёт локальные повороты костей, поэтому скелет персонажа должен совпадать с ригом UAL. Поправка `target_rest⁻¹ × source_rest` применяется к трекам, которые есть в клипе, и **отдельным треком** — к костям, которых клип не касается (иначе кость стоит в своей rest-позе и тело перекашивает). Так персонаж «лежал» на 90°, пока корневая кость не была приведена к ригу UAL (история — `art/blender/scripts/README.md`); результат держит тест `tests/integration/test_character_pose.gd`.
- Зависит от: `CarryPoseRules`, `CarryPoseConfig`, `PlayerCarry.is_carrying()/is_coop()/balance()`, `AnimationPlayer`, `assets/models/animations/ual_standard.glb`; используется сценой, тестами `test_carry_pose.gd` (поза) и `test_player_animator.gd` (выбор клипа: с грузом — Walk, без — Jog_Fwd, в воздухе — Jump).
### `CarryPoseRules` — `carry_pose_rules.gd`
- Роль: режим позы, плавные веса перехода, ограничение крена пары.
- API: `enum Mode { NONE, SOLO, PAIR }`; `static mode(carrying: bool, coop: bool) -> Mode`, `static approach(current: float, target: float, delta: float, enter_seconds: float, exit_seconds: float) -> float`, `static pair_roll(balance_x: float, gain: float, limit_degrees: float) -> float`.
- Связи: использует `PlayerAnimator`; тест `test_carry_pose_rules.gd`.
### `CarryPoseConfig` — `carry_pose_config.gd`
- Роль и API: данные `data/carry_pose_config.tres`; `@export` тайминги `enter_seconds`, `exit_seconds`; одиночная поза `solo_arm_lift`, `solo_arm_inward`, `solo_elbow_bend`, `solo_spine_lean_back`; парная — `pair_arm_lift`, `pair_arm_inward`, `pair_elbow_bend`, `pair_spine_lean_forward`, `pair_lean_gain`, `pair_lean_max`.
- Связи: читает `PlayerAnimator` (`carry_config` или `preload`-фолбэк).
### `PlayerRagdoll` — `player_ragdoll.gd`
- Роль: обмякание по `alarm_started` с причиной `PLAYER_CAUGHT` для своего пира, подъём по `section_reset`; гасит физику корня через `PlayerMovement.set_body_enabled(false)`.
- API: `bind_level(level: Node)`, `is_limp() -> bool`.
- Зависит от: `DropInRagdoll` (аддон), сигналы `LevelRoot`, `SectionReset.Cause`, `PlayerMovement`; используется `Main._on_player_ready()`.
### `CaughtFeedback` — `caught_feedback.gd`
- Роль: у пойманного — наклон `player.pose` и мигание до `section_reset`. Мигание — подсветка поверх скина (`CharacterSkinApplier.set_tint`): цвета не закрашиваются одним жёлтым материалом, маска и полосы остаются узнаваемыми. Постоянной константы веса цвета — `BLINK_TINT_WEIGHT`.
- API: `bind_level(level: Node)`, `is_showing() -> bool`; поле `config: CaughtFeedbackConfig`.
- Зависит от: `LevelRoot.alarm_started`/`section_reset`, `SectionReset.Cause`; используется `Main._on_player_ready()`.
### `CaughtFeedbackConfig` — `caught_feedback_config.gd`
- Роль и API: данные `data/caught_feedback_config.tres`; `@export tilt_degrees = 28.0`, `blink_color = Color(1.0, 0.9, 0.2)`, `blink_low = Color(1.0, 0.6, 0.2)`, `blink_hz = 5.0`.
- Связи: читает `CaughtFeedback`.
### `CharacterSkin` — `character_skin.gd`
- Роль: скин как данные — цвета по слотам модели. Слот — имя материала в `character_thief.glb`: `Mask` (маска-капюшон), `Accent` (цвет-слот игрока — полосы свитера), `Stripes`, `Pants`, `Gloves`, `Boots`, `Eyes`, `Pupil`. Слот добавили в модель — он сразу доступен в скинах, код не меняется.
- API: `color_for(slot: StringName, fallback := Color.WHITE) -> Color`, `has_color(slot) -> bool`, `is_complete() -> bool`, `title() -> String`, `slots() -> Array[StringName]`; константа `REQUIRED_SLOTS = [&"Mask", &"Accent"]`; поля `id: StringName`, `display_name: String`, `colors: Dictionary` (`{&"Accent": Color(...)}`).
- Связи: данные `data/skins/*.tres`; накладывает `CharacterSkinApplier`, выбирает `SkinCatalog`; тесты `test_character_skin.gd`, контент-тест `test_skin_content.gd`.
### `CharacterSkinApplier` — `character_skin_applier.gd`
- Роль: перекрашивает меши **своего** экземпляра персонажа. Материалы `.glb` общие для всех экземпляров, поэтому при первом применении каждый материал копируется и ставится как `surface override material`; повторное применение перекрашивает те же копии (смена скина не размножает материалы). Мигание поимки (`CaughtFeedback`) работает поверх скина свечением: `set_flash(color, energy)` / `clear_flash()`, альбедо не трогается — модель не «желтеет».
- API: `apply(skin: CharacterSkin)`, `current() -> CharacterSkin`, `skin_id() -> StringName`, `meshes() -> Array[MeshInstance3D]`, `slot_of(mesh, surface) -> StringName`, `clear()`; поле `model: Node3D` (в `player.tscn` — `..`, то есть `Body/Pose`).
- Жизненный цикл: копии материалов живут, пока узел в дереве. `_exit_tree()` снимает override-материалы (рендерер не держит их после смерти персонажа), `_enter_tree()` применяет скин заново — так уход/возврат в дерево не оставляет грязного состояния.
- Связи: читает `CharacterSkin`; ставится в `player.tscn` (`Body/Pose/Skin`), вызывает `Player.apply_skin()`; тест `test_character_skin_applier.gd`.
### `SkinCatalog` — `skin_catalog.gd`
- Роль: какие скины получают хост и клиент. Скин выбирается по peer id локально на каждом пире (это презентация, не сеть): имя узла персонажа — тот же peer id на всех машинах, картинка совпадает.
- API: `for_peer(peer_id: int) -> CharacterSkin` (1 — хост, остальные — клиент; неизвестному отдаётся клиентский, чтобы персонаж не остался без раскраски), `by_id(skin_id) -> CharacterSkin`, `all() -> Array[CharacterSkin]`, `is_complete() -> bool`; поля `host`, `client`.
- Связи: данные `data/skins/catalog.tres`; читают `Player._apply_role_skin()` и превью `scripts/dev/character_preview.gd`; тесты `test_character_skin.gd`, `test_skin_content.gd`.

## Связи

- Входы: `Main._on_player_ready()` — `PlayerCarry.bind_diamond(Diamond)`, `CaughtFeedback.bind_level(LevelRoot)`, `PlayerRagdoll.bind_level(LevelRoot)`, `PlayerCamera.set_active(true)`, `Hud.bind_status_source(PlayerCarry)`; `Player._enter_tree()` ставит authority по имени узла, `_ready()` добавляет в группу `players`, а точку появления ищет в группе `spawn_points`; действия — `Input` (`move_*`, `jump`, `interact`, `pass_diamond`, `throw_diamond`, `level_balance`); событие `Diamond.carrier_changed(carrier_id: int)`; поставщики модификаторов — дети `Player` в группе `movement_modifiers`; конфиг вида — `data/camera_config.tres`, напарники для гашения — группа `players`; числа — из `.tres` и `@export` сцены.
- Выходы: сигналы `carrying_changed(carrying: bool)`, `status_changed(status: CarryStatus)` и метод `status()`; API `Player` (см. выше), включая `body_clearance()`, `set_model_visible()/is_model_visible()`; `PlayerMovement.set_controls_locked()`, `set_body_enabled()`; `PlayerCamera.set_active()`, `apply_config()`, `view_distance()`, `look()`, `view_basis()`; `PlayerRagdoll.is_limp()`; `CaughtFeedback.is_showing()`; методы контракта модификаторов.
- Не знает: правил тревоги и сброса (только слушает сигналы), HUD, локализации и звука (кроме ключей `ui.role.*` в `Player`), транспорта сети и RPC (их ведёт `Diamond`), препятствий, охраны, секций, сохранений; не решает, кто несёт алмаз.
- Видимость модели и геометрия вида — локальная презентация (T-48): `Body/Pose.visible`, длина пружины, плечо и near не реплицируются, запросов хосту нет. Напарники находятся по группе `players`, их просвет меряется на машине владельца камеры; у напарника модель видна как обычно, а свою он гасит своей камерой.

## Скины

Модель персонажа — `assets/models/character_thief.glb` (в `player.tscn`), скелет UAL `DEF-*`, два цвет-слота. Скин — это файл данных, а не модель: цвета по слотам. Модель различает игроков двумя
цвет-слотами — `Mask` (маска-капюшон) и `Accent` (полосы свитера); остальные слоты
(`Stripes`, `Pants`, `Gloves`, `Boots`, `Eyes`, `Pupil`) — необязательные.

Свой скин добавляется без кода:

1. `data/skins/<id>.tres` — новый `CharacterSkin`: `id`, `display_name`, `colors`
   (`Mask` и `Accent` обязательны, остальное по вкусу).
2. В `data/skins/catalog.tres` сослаться на него (поле `host` или `client`; каталог
   с двумя слотами пока один на роль).
3. Открыть `scenes/dev/character_preview.tscn` (превью крутит модель и надевает скин
   `preview_peer` — 1 хост, 2 клиент).

Проверки держат контракт: `test_skin_content.gd` падает, если слот из скина исчез в
модели или хост с клиентом перестали различаться цветом; `test_character_skin_applier.gd`
— если перекраска начала портить общий материал `.glb`.

## Границы и слабые места

- Цикл `scripts/player` ↔ `scripts/props/diamond`: `PlayerCarry` зовёт `Diamond.request_*` и слушает `Diamond.carrier_changed`, `Diamond` зовёт `Player.get_hold_transform()`, `get_drop_position()`, `facing_yaw()`, `facing_direction()`.
- Цикл `scripts/player` ↔ `scripts/level`: `CaughtFeedback`/`PlayerRagdoll` подписаны на `LevelRoot.alarm_started`/`section_reset` и используют `SectionReset.Cause`, `LevelRoot` зовёт `Player.respawn_at()`, `respawn()`, `set_controls_locked()`.
- `PlayerCarry` читает публичные поля чужого модуля: `Diamond.carrier_id`, `Diamond.second_carrier_id`, `Diamond.net_balance`.
- Дублирование API: `CaughtFeedback.bind_level()` и `PlayerRagdoll.bind_level()` — одинаковый код подписки и отписки на те же сигналы.
- Конфиг движения задан дважды: `Player.movement` и `PlayerMovement.config`, в `player.tscn` оба указывают на `data/movement_config.tres`, плюс свой фолбэк в `PlayerMovement._ready()`.
- Компоненты пишут внутренности родителя напрямую: `PlayerMovement` — `player.velocity` и `player.body.rotation.y`, `CaughtFeedback` — `player.pose.rotation.z`, `PlayerRagdoll` — `CollisionShape3D.disabled`.
- `Player` находит точку появления по строковой группе `spawn_points`, то есть знает соглашение уровня.
- `PlayerAnimator` жёстко привязан к именам костей `DEF-*` и пути `ual_standard.glb`: у другой модели `bone_index()` вернёт `-1`, и поза молча не применится.
- `CharacterSkinApplier` держится за имена материалов `.glb` (`resource_name`): переименовали слот в Blender — скин молча не найдёт его. Ловит контент-тест `test_skin_content.gd`, а не редактор.
- `PlayerAnimator` рассчитывает на совпадение rest-поз персонажа и UAL: если скелет пересобрать с другим поворотом корневой кости, тело ляжет на бок. Ловит `test_character_pose.gd`.
- `PlayerCamera` пишет состояние чужих `Player`: скрывает напарников из группы `players` через их `set_model_visible()`. Интерфейс узкий, но компонент хранит ссылки на скрытых у себя в `_hidden_players` и обязан чистить список (`is_instance_valid()`, `is_queued_for_deletion()`).
- `Player.body_clearance()` при теле без `CapsuleShape3D` молча возвращает `INF` — правило гашения для такого персонажа выключено, и редактор об этом не предупреждает: ошибку видно только по камере, проходящей сквозь модель.
- Радиус сферы пружины дублируется: `spring_radius` в конфиге и форма-заглушка в `player.tscn`. `apply_config()` применяет радиус копией (`duplicate()`), без копии настройка одного персонажа меняла бы форму у всех.
- `NameLabel` живёт у `Player`, а не в `Body/Pose`, поэтому при погашенной модели табличка остаётся (риск H3); гистерезиса на границе порога нет — возможен дребезг `visible`.
