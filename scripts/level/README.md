# Уровень и секции — `scripts/level`

Владелец общего состояния уровня: текущий чекпоинт, тревога, сброс, финал и события уровня для
игроков, препятствий и звука. Машину сессии он не ведёт (это `scripts/game_state`) и не решает,
когда включаться: `process_mode` уровня задаёт `Session`. Решения — `docs/tech/game-flow.md` §3,
`docs/tech/components.md` §9; здесь состав, API, зависимости и границы.

## Файлы

| файл | класс и слой | роль |
|---|---|---|
| `level_root.gd` | `LevelRoot` (`Node3D`) — узлы | скрипт корня уровня (`scenes/level/first_room.tscn` → `Main/Level`, тестовый стенд — `scenes/level/test_level.tscn`): сбор секций и чекпоинтов, тревога, сброс, RPC, часы, полное состояние |
| `level_flow.gd` | `LevelFlow` (`RefCounted`) — логика | состояния `IDLE/ACTIVE/ALARM/FINISHED`, правило «только следующий чекпоинт» |
| `section_root.gd` | `SectionRoot` (`Node3D`) — узлы | своё содержимое и препятствия: `Content`, взвод, часы, сообщение о срабатывании |
| `section_reset.gd` | `SectionReset` (`RefCounted`) — логика | «одно срабатывание — один сброс», причина и виновник; вложен в `LevelFlow` |
| `section_config.gd` | `SectionConfig` (`Resource`) — данные | `data/section_config.tres`: `reset_delay`, `arm_delay`, `lock_controls_during_alarm` |
| `checkpoint.gd` | `Checkpoint` (`Node3D`) — узлы | `scenes/level/checkpoint.tscn`: `Zone`, точки спавна и алмаза, отчёт о входе тела в зону |
| `checkpoint_config.gd` | `CheckpointConfig` (`Resource`) — данные | `data/checkpoint_config.tres`: `zone_radius`, `report_tolerance`, `sign_seconds` |
| `level_audio.gd` | `LevelAudio` (`Node`) — узлы | звук начала, чекпоинта и финала |
| `level_audio_config.gd` | `LevelAudioConfig` (`Resource`) — данные | `data/level_audio_config.tres`: три громкости |
| `section_audio.gd` | `SectionAudio` (`Node`) — узлы | сирена тревоги и звук сброса |
| `section_audio_config.gd` | `SectionAudioConfig` (`Resource`) — данные | `data/section_audio_config.tres`: `siren_volume_db`, `reset_volume_db` |
| — | `SectionClock` (`RefCounted`) — **внешняя зависимость** | `scripts/components/clock/section_clock.gd` (`components.md` §4): часы секции, их ведёт `LevelRoot` |

## Сцены уровня

| сцена | что это |
|---|---|
| `scenes/level/first_room.tscn` | играбельный уровень (`Main/Level`): окружение и свет, алмаз, `SpawnPoints`, `LevelAudio`, секции `bank_hall` → `operations_hall` → `bank_exit` |
| `scenes/level/test_level.tscn` | тестовый стенд F-001/DIA-14 (лазер, ступени, хранилище-заглушка) — на нём стоят интеграционные тесты, в игру не идёт |
| `scenes/level/checkpoint.tscn` | чекпоинт секции: `Zone`, `SpawnHost`/`SpawnClient`, `DiamondPoint` |
| `scenes/sections/bank_hall.tscn` | первая комната: парадный холл банка (геометрия, детали `scenes/props/room/`, лучи, чекпоинт старта, звук секции) |
| `scenes/sections/operations_hall.tscn` | вторая комната: операционный зал (стойки, пульты, лотки, короба, щиты, 15 лучей, чекпоинт зала) |

**Первая комната.** Холл 18 × 30 м, высота 6,6 м; пол в `y = 0`, север — сейфовая дверь,
юг — двери на улицу. Геометрия — своя у секции, а не у уровня: секция отвечает за своё
помещение целиком (`SectionRoot._collect_obstacles` находит лучи среди её потомков).
Детали — повторяемые сцены `scenes/props/room/`: `marble_column`, `teller_window`,
`vault_door`, `ceiling_lamp`, `exit_door`, `wall_panel`; материалы темы —
`assets/materials/bank/*.tres`. Препятствия — статичные `LaserBeam` и один `MovingLaser`
между рядами колонн; высота луча = `config.beam_height` + `position.y`, поэтому узел луча
ставится на пол на `желаемая_высота − 0,4 м`. Второй чекпоинт (`bank_exit`, финальный) —
у дверей на улицу; маршрут чекпоинтов строится по секциям (`saves.md` §2), поэтому выхода
комнаты — отдельная секция без геометрии.

**Операционный зал.** 14 × 24,5 м, высота 5,2 м; вход из холла через проём в южной стене
(z = 15,5), двери на улицу — в конце зала (z = 39,9). Палитра — `assets/materials/ops/`:
тёмно-синие стены, серый металл, голубые экраны, янтарные и зелёные лампы; красный остаётся
только за лучами. Детали — `scenes/props/room/`: `server_rack`, `control_console`,
`cable_tray`, `ceiling_duct`, `access_panel`, `passage_frame`. Стойки (x = ±6,6, 1,2 × 2,2 ×
0,8) стоят вдоль стен и оставляют коридор 12,4 м. Решётка из 10 вертикальных лучей — обычные
`LaserBeam`, повёрнутые на 90° по Z: у повёрнутого узла середина луча на 1,9 м (луч 3 м от
пола), а сдвиг узла на +0,4 м по X компенсирует локальный подъём луча над началом. Щель
1,2 м по центру: вдвоём с алмазом не пройти, поэтому пара расцепляется (`Q`).

**Подключившийся второй игрок.** Его персонаж создаётся уже после рассылки
`_apply_level_started` (хост спавнит его по `confirm_start`, после старта уровня), поэтому
рассылка уровня его не двигает. Точку раздаёт сборка: `Main._on_player_ready` →
`LevelRoot.place_local_player(player)` — на машине владельца персонаж встаёт на точку
текущего чекпоинта. Без этого он оказывался на запасных `spawn_points` уровня, то есть
в первой комнате, при любом выбранном старте. Чужого персонажа метод не двигает: у
остальных позиция приходит синхронизатором.

**Точки появления не поворачиваем.** `Checkpoint.spawn_point()` отдаёт полный
`Transform3D`, а `Player.respawn_at` поворачивает весь корень персонажа — вместе с камерой
(она его ребёнок). Поворот чекпоинта на 180° разворачивает вид при каждом сбросе, и
кажется, что анимация ходьбы инвертирована. Направление «лицом в комнату» задаётся местом
чекпоинта, а не его поворотом; точка алмаза (`DiamondPoint`) сдвигается локально по Z.

У омни-ламп теней нет: в Compatibility омни-тени только CubeMap (шесть проходов на лампу),
поэтому тень персонажей дают два `SpotLight3D` с направлением вниз. Тона — Ambient
цветом плюс лампы, без карт теней от солнца.

## Классы и API

### `LevelRoot` — узлы

- `@export var config: SectionConfig`, `@export var finale_index: int`, `var flow := LevelFlow.new()`;
  сигналы `alarm_started(cause: int, actor_id: int)`, `reset_scheduled(delay: float)`, `section_reset(section_id: String)`,
  `checkpoint_reached(index: int, checkpoint_id: String)`, `finale_reached()`, `level_started(checkpoint_id: String)`,
  `full_state_applied()`.
- `place_local_player(player: Node3D) -> bool` — поставить персонажа этой машины на точку
  текущего чекпоинта; зовёт сборка (`main.gd`), когда персонаж появляется после старта
  уровня (иначе его ставит запасная группа `spawn_points` — у первого чекпоинта).
- `bind_diamond(diamond: Diamond)`, `sections() -> Array[SectionRoot]`, `is_alarm() -> bool`, `current_index() -> int`,
  `is_finished() -> bool`, `checkpoints() -> Array[Checkpoint]`, `checkpoint_at(index: int)`, `start_level(index: int) -> bool`,
  `set_local_controls_locked(locked: bool)`, `report_caught(cause, actor_id) -> void` (только хост).
- RPC: `request_report_checkpoint(index: int)` — `any_peer`, `call_remote`, `reliable`;
  `_apply_level_started(index)`, `_apply_alarm_started(cause, actor_id)`, `_apply_section_reset(index)`,
  `_apply_checkpoint_reached(index)` — `authority`, `call_local`, `reliable`;
  `_apply_full_state(state: Dictionary)` — `authority`, `call_remote`, `reliable`.

Зависит: `LevelFlow`, `SectionRoot`, `Checkpoint`, `SectionConfig`, `Diamond`, `SectionReset`
(типы причин), `Player` (`respawn_at`, `respawn`, `set_controls_locked`, `get_multiplayer_authority`),
`LevelAudio`, группы `players`/`sections`. Используется: `Main`, `Session`, `Hud`, `CaughtFeedback`,
`PlayerRagdoll`, `SectionAudio`.

### `LevelFlow` — логика

- `enum State { IDLE, ACTIVE, ALARM, FINISHED }`; поля `state`, `current`, `finale_index`, `reset`.
- `start(index: int) -> bool`, `begin_alarm(cause, actor_id) -> bool`, `finish_alarm() -> bool`, `can_reach(index: int) -> bool`, `reach(index: int) -> bool`,
  `is_active()`, `is_alarm()`, `is_finished()`, `is_last()`, `cause()`, `actor_id() -> int`.

### `SectionRoot` — узлы

- `@export var section_id: String`, `@export var content_scene: PackedScene`, `var clock: SectionClock`;
  `reset_clock()`, `pause_clock()`, `resume_clock()`, `bind_level(level: LevelRoot)`, `bind_obstacle(obstacle)`,
  `obstacles()`, `set_obstacles_armed(armed: bool)`, `content()`, `recreate_content() -> bool`.

### `SectionReset` — логика

`enum State { ACTIVE, ALARM }`, `enum Cause { PLAYER_CAUGHT, DIAMOND_TOUCHED, DIAMOND_DESTROYED }`;
`begin(cause, actor_id) -> bool`, `finish() -> bool`, `is_alarm() -> bool`, `static cause_for_touch(target) -> Cause`,
`static consequence_resets(consequence) -> bool`; вложен в `LevelFlow.reset`.

### `Checkpoint` — узлы

`signal player_entered(player: Player)`; `@export var config: CheckpointConfig`, `@export var is_finale := false`;
`spawn_point(peer_id: int) -> Transform3D`, `center() -> Vector3`, `is_within(position: Vector3) -> bool`; узлы `Zone`, `Zone/Shape`,
`SpawnHost`, `SpawnClient`, `DiamondPoint`.

### `LevelAudio` и `SectionAudio` — узлы

Оба: `@export var config`, `bind_level(level: Node) -> void` (переподписка со снятием старых).
`LevelAudio` — `level_started`, `checkpoint_reached`, `finale_reached`, отдаёт `is_start_playing()`,
`is_checkpoint_playing()`, `is_finale_playing()`; `SectionAudio` — `alarm_started`, `section_reset`, `is_siren_playing()`.

## Поток состояний / события

Тревога и сброс: `Obstacle.tripped` → `SectionRoot._on_obstacle_tripped` →
`SectionReset.consequence_resets` → `LevelRoot.report_caught` (только хост) →
`_apply_alarm_started.rpc` → `LevelFlow.begin_alarm` → секции сняты со взвода, управление
заблокировано, часы на паузе, испущены `reset_scheduled(reset_delay)` и `alarm_started` →
`ResetTimer` → `_apply_section_reset.rpc(flow.current)` → `finish_alarm`, алмаз на `DiamondPoint`,
`recreate_content()` текущей секции, часы с нуля, персонажи на `spawn_point()`, взвод через
`arm_delay` → `section_reset(section_id)`.

Чекпоинт: `Zone.body_entered` → `Checkpoint.player_entered` → `LevelRoot._on_checkpoint_entered`
(только своё тело, `Diamond.is_carried_by`) → `request_report_checkpoint` хосту →
`_host_report_checkpoint`: носильщик, `can_reach`, `is_within` → `restore_full()` +
`_apply_checkpoint_reached.rpc` → `LevelFlow.reach` → `checkpoint_reached`, при финале
`finale_reached`; смену состава пары ловят `Diamond.coop_joined`/`coop_left`.

Часы: `start` — при `_apply_level_started` и входе в `ACTIVE`, пауза — тревога, сброс — только
текущая секция. Догон: `_on_peer_connected` шлёт `_apply_full_state` с `index`, `alarm`, `cause`,
`actor_id`, `alarm_remaining`, `clocks`. Слушатели: `Hud` — `reset_scheduled`, `section_reset`;
`CaughtFeedback`/`PlayerRagdoll` — `alarm_started`, `section_reset`; `LevelAudio` — три события;
`SectionAudio` — два; `Session` — `finale_reached`.

## Связи

Входы: `Main` (`bind_diamond`, `hud.bind_level`, `session.bind_level`), `Session` (`process_mode`,
`start_level`, `current_index`, `sections`, `set_local_controls_locked`), `Network`/`multiplayer`
(RPC, `peer_connected`), `Diamond` (`destroyed`, `coop_joined`, `coop_left`), препятствия
(`tripped`, `set_armed`, `get_consequence`). Выходы: семь сигналов уровня; отдельного сигнала о
пересоздании нет — `recreate_content()` вызывается напрямую. Не знает: меню, транспорт,
запись прогресса (только события), тексты.

## Границы и слабые места

- Циклы: `level` ↔ `player` (`LevelRoot` вызывает `Player.respawn_at`/`respawn`/`set_controls_locked`
  и читает `global_position`, а `CaughtFeedback`/`PlayerRagdoll` подписаны на его `alarm_started`/
  `section_reset`) и `level_root` ↔ `section_root` (`bind_level(self)` против `_level.report_caught`).
- `level` → `props` односторонняя, без цикла: `LevelRoot` знает `Diamond`, `SectionReset` —
  `Obstacle.Target`/`Obstacle.Consequence`; обратных ссылок из `scripts/props` нет.
- Чтение чужих полей и дубли API: `_clocks()`/`_apply_clocks()` работают с `section.clock` напрямую
  (`elapsed_now()`, `set_elapsed()`), минуя методы `SectionRoot`; `is_finished()` дублирует
  `flow.is_finished()`; `_checkpoint_id()` отдаёт `section_id` в `level_started` и `section_reset`;
  `start_level` делает переход дважды — локально и по RPC.
- Мёртвые данные: `Checkpoint.is_finale` и `CheckpointConfig.sign_seconds` кодом не читаются,
  `reset_scheduled` нет в списке сигналов `game-flow.md` §4, но на него подписан `Hud`.
- `_apply_full_state` вне тревоги не пересоздаёт `Content` и не взводит секции; `_ready` вызывает `flow.start(0)`, поэтому стартовый индекс нулевой до `start_level` от `Session`.
