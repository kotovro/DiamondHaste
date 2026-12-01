# DIA-50 — Совместное несение: равновесие: технический план

Статус: **утверждён 2026-11-27 (H2)**. H2 обязателен: новые RPC и расширение существующих,
новое действие ввода в `project.godot`, новые реплицируемые поля, расширение состояния
алмаза до пары носильщиков и уточнение T-24 для чекпоинта вдвоём (список — раздел
«H2: что утверждается»). H2 пройден 2026-11-27: после него `project.godot` меняет архитектор отдельным коммитом; код — после DIA-12 и DIA-13.
Автор: architect
Карточка: `card.md` (утверждена 2026-11-27; H1 2026-11-27: **1B 2B 3A 4A 5A 6B**)
Техзадание: `docs/tech/coop-carry.md` (новый, принято H2 2026-11-27); `docs/tech/components.md` §1–2
(контракты, T-31); `docs/tech/game-flow.md` §3 (чекпоинт, T-24 — уточнение для пары);
`docs/tech/obstacles.md` §2 (кто судит касание, T-15; без изменений); журнал T-42…T-46 (принято H2 2026-11-27).

> ⚠️ Реализация (части 1–4, 2026-11-29) уточнила модель: вход — **разница скоростей**
> носильщиков, а не ускорение/поворот/натяг; поля конфига и сигналы пары переименованы.
> Актуальное описание — `docs/tech/coop-carry.md` §3/§8 (выровнен под код); ниже разделы
> «Поля конфигов» и `CoopCarryMotion` оставлены как исторический контекст H2.
Зависимости от реализации: план ссылается на целевую архитектуру `docs/tech/`
(`LevelRoot`/`Checkpoint` — DIA-12, `DurabilityComponent` — DIA-13). Код в ветке сейчас —
состояние F-001, поэтому подзадачи DIA-50 идут **после DIA-12 и DIA-13** (иначе конфликт
в `diamond.gd` и чекпоинта ещё нет). `LatencySimulator` (DIA-9) H2/H3 не блокирует: для
прогона 150 мс уже есть `tools\run_local_coop.cmd 150` (UDP-посредник F-003); DIA-9 нужен
для повторяемости и оверлея, а не как условие H3 (см. «Задачи для трекера», подзадача 10).

Карточка исполнимости: все К1–К18 реализуемы в рамках ответов H1; нового решения владельца
(`decision-NN.md`) не требуется. Спорные места (жёсткая связка A, влияние прочности на
равновесие, датчики) карточка уже вынесла «вне рамок».

## Решение в двух абзацах

Модель B строится как **сменная стратегия** «физики равновесия»: класс логики `BalanceCarry`
(позже `RigidCarry` = модель A) за контрактом из семи методов, без общего предка
(`ARCHITECTURE.md`, «Композиция»; T-31), и узел-адаптер `CoopCarry` — ребёнок `Diamond`.
Крен — непрерывная величина 0…100, которую считает **только хост** по движению пары:
реплицируемая скорость персонажей (`Player.velocity`), скорость поворота, натяг связки
(1,5 м), затухание; «выровнять» — импульс 25 против крена с кулдауном 0,4 с на игрока,
валидируемый хостом; два нажатия подряд перелетают через ноль и раскачивают. Непрерывный
крен реплицируется `MultiplayerSynchronizer` (`Diamond.net_balance`), клиент его сглаживает;
всё дискретное — только событиями: начало/конец пары, нажатие «выровнять», потеря
равновесия, подхват/выход/положить. Падение — событие хоста: пара снимается, алмаз
выскальзывает, дальше работает **существующее** правило удара и прочности (T-32); новых
причин сброса секции нет (decision-03 A; T-17).

Пара носильщиков ложится в существующие `CarryRules`/`Diamond`/`PlayerCarry`: у
`CarryRules` появляется второй носильщик, подхват идёт через существующий
`request_pick_up`, выход из пары «отдать одному» — через существующий `request_pass`,
«положить» — через `request_put_down` любым из двоих; нового действия ввода для переходов
не нужно — единственное новое действие «выровнять» (`level_balance`, R). Пока держат
вдвоём, обоим запрещены прыжок и взаимодействие, выносливость не тратится, скорость 75 %;
партнёр видит то же, каждая машина сама ставит несомый алмаз в середину точек хвата и
наклоняет его по сглаженному крену (T-06 сохранён). Совместимость: чекпоинт (T-24) ловит
тело **любого** из двух носильщиков, второй отчёт отбрасывает `can_reach`; лазер F-001 не
меняется (тело судит его владелец, вдвоём не перепрыгнуть, алмаз переправляют передачей
или броском после того, как положили); сброс (T-17) чистит пару и крен; отключение
напарника роняет алмаз на пол по карточке К11; HUD показывает постоянную шкалу у обоих.

## H2: что утверждается

1. **Новый RPC** `Diamond.request_level()` (`any_peer`, хост) и событие
   `Diamond._apply_leveled(peer_id)` (`authority`, `call_local`, `reliable`) — действие
   «выровнять».
2. **Новое действие ввода** `level_balance` (R) в `project.godot [input]` — единственная
   правка проекта; `project.godot` меняется только после H2, отдельным коммитом (архитектор).
3. **Новое реплицируемое поле** `Diamond.net_balance: Vector2` в существующем
   `MultiplayerSynchronizer` алмаза — непрерывный крен (T-07: синхронизатор для непрерывного).
4. **Новое реплицируемое поле** `Player.velocity: Vector3` в `MultiplayerSynchronizer`
   персонажа — хост считает ускорение пары без дифференцирования позиций (T-04 сохраняет
   владельца персонажа; поле не влияет на симуляцию у не-владельца).
5. **Расширение состояния алмаза до пары**: `second_carrier_id`, `carriers_changed`,
   события `COOP_JOINED`/`COOP_LEFT`/`LOST_BALANCE`, расширенные сигнатуры
   `_apply_carry_event` и `_apply_full_state`; владелец состояния по-прежнему хост (T-05),
   новые правила только у него.
6. **Уточнение T-24** (`game-flow.md` §3): при несении вдвоём чекпоинт засчитывает тело
   любого из носильщиков; оба могут отправить отчёт — второй отбрасывает `can_reach`.
7. **Изменение правил существующих запросов**: `request_pick_up` у несомого алмаза
   означает подхват в пару, `request_pass` при паре — выход из пары (а не передача),
   `request_throw` в паре отклоняется.
8. Ничего из запрещённого H2 не требуется: нет новых автозагрузок, аддонов, слоёв физики,
   формата сохранения и новых причин сброса секции.

Готовый блок `project.godot` (после H2, в `[input]`):

```
level_balance={
"deadzone": 0.2,
"events": [Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":82,"key_label":0,"unicode":114,"location":0,"echo":false,"script":null)
]
}
```

## Слои

| Слой | Класс / файл | Ответственность |
|---|---|---|
| Данные | `CoopCarryConfig` (`scripts/diamond/coop_carry_config.gd`) → `data/coop_carry_config.tres` | числа крена, натяга, импульса, наклона (см. «Поля конфигов») |
| Данные | `CarryConfig` (правка, `scripts/player/carry_config.gd`, `data/carry_config.tres`) | `coop_speed_multiplier = 0.75` |
| Логика | `CoopCarryMotion` (`scripts/diamond/coop_carry_motion.gd`, `RefCounted`) | данные шага модели: ускорение, поворот, натяг |
| Логика | `BalanceCarry` (`scripts/diamond/balance_carry.gd`, `RefCounted`) | крен, затухание, импульс, порог падения; контракт — `coop-carry.md` §1 |
| Логика | `CarryRules` (правка) | второй носильщик, подхват/выход/положить, запреты для пары |
| Логика | `RigidCarry` — **не создаётся** | будущая модель A, отдельной фичей; те же методы |
| Узлы | `CoopCarry` (`scripts/diamond/coop_carry.gd`, `Node`, ребёнок `Diamond`) | адаптер: `CoopCarryMotion` из персонажей, тик модели на хосте, сглаживание реплики на клиенте, сигналы |
| Узлы | `Diamond` (правка, `scripts/diamond/diamond.gd`) | пара, `net_balance`, RPC, события, позиция между руками и наклон |
| Узлы | `PlayerCarry` (правка), `Player` (только репликация `velocity`) | `_carrying`/`_coop`, скорость, выносливость, ввод «выровнять», выход из пары |
| Узлы | `Hud` (правка), `main.tscn`, `diamond.tscn`, `player.tscn` | постоянная шкала, подсказки, узел `CoopCarry`, поля синхронизаторов |
| Узлы | `Checkpoint`/`LevelRoot` — правка после DIA-12 | «я носильщик» через `is_carried_by`, реакция на `carriers_changed` |

## Контракты

### Поля конфигов (тип, единицы, значение-заглушка)

`class_name CoopCarryConfig extends Resource` → `data/coop_carry_config.tres`:
- `max_lean: float` — ед. — `100.0` — верх шкалы;
- `fall_threshold: float` — ед. — `100.0` — порог падения;
- `critical_threshold: float` — ед. — `70.0` — порог «критический крен» (HUD, звук);
- `acceleration_influence: float` — ед./с на 1 м/с² — `4.0`;
- `turn_influence: float` — ед./с на 1 рад/с — `15.0`;
- `tether_influence: float` — ед./с на 1 м сверх `max_tether` — `40.0`;
- `decay_per_second: float` — ед./с — `3.0`;
- `level_impulse: float` — ед. — `25.0`;
- `level_cooldown: float` — с — `0.4` (на игрока);
- `max_tether: float` — м — `1.5`;
- `fall_speed: float` — м/с — `1.0` (горизонтальный вылет при падении);
- `motion_smoothing: float` — с — `0.15` (сглаживание ускорения/поворота на хосте);
- `balance_smoothing: float` — 1/с — `12.0` (сглаживание реплики на клиенте);
- `max_tilt_degrees: float` — ° — `25.0` (наклон модели на пороге).

`CarryConfig` (правка): `coop_speed_multiplier: float = 0.75` — множитель скорости ходьбы
вдвоём (одиночный `speed_multiplier = 0.55` не меняется).

Существующие числа не меняются: радиусы `DiamondConfig` (подхват/передача/ловля), урон и
пороги `DiamondConfig`/`DurabilityConfig`, `SectionConfig`, `LaserConfig`. Карточное
«время до падения при критическом крене ~0,8 с» (decision-03 B) и «окно подтверждения
~0,5 с» (decision-05 B) не используются — варианты не выбраны; «высота падения ~0,7 м» —
ориентир: фактическая высота падения — высота точки хвата (`HoldPoint` 1,1 м), отдельного
поля нет, подбирается точкой хвата или порогами урона (владелец).

### Методы логики (сигнатуры с типами)

`class_name BalanceCarry extends RefCounted` (контракт модели, проверяется
`test_coop_carry_contract.gd`; `RigidCarry` позже):
- `func _init(config: CoopCarryConfig) -> void`;
- `func reset() -> void`;
- `func update(delta: float, motion: CoopCarryMotion) -> void`;
- `func request_level(peer_id: int) -> bool`;
- `func lean() -> Vector2`;
- `func magnitude() -> float`;
- `func is_fallen() -> bool`;
- `func fall_direction() -> Vector3`.

`class_name CoopCarryMotion extends RefCounted`: `var acceleration: Vector3`,
`var turn_rate: float`, `var right: Vector3`, `var tether_stretch: float`,
`var tether_direction: Vector3`; `func _init(acceleration := Vector3.ZERO, turn_rate := 0.0,
right := Vector3.RIGHT, tether_stretch := 0.0, tether_direction := Vector3.ZERO) -> void`.

`class_name CarryRules extends RefCounted` (правки; существующие методы и тесты не меняются):
- `var second_carrier_id: int` — второй носильщик или `NOBODY`;
- `func is_coop() -> bool`; `func is_carried_by(peer_id: int) -> bool` (любой из двоих);
- `func other_carrier(peer_id: int) -> int`;
- `func join_carry(peer_id: int, distance: float) -> bool`;
- `func leave_coop(peer_id: int) -> bool`;
- `put_down(peer_id)` — любой из двоих; `throw`/`pass_to` — только одиночное;
- `release_peer(peer_id)` — из пары отпускают оба (К11); `reset()` — чистит обоих;
- сигнал `changed(state: State, carrier_id: int, second_carrier_id: int)`.

`class_name CoopCarry extends Node` (ребёнок `Diamond`):
- `@export var config: CoopCarryConfig`; `var model: RefCounted` (стратегия, `call(&"…")`);
- `func bind_diamond(diamond: Diamond) -> void`;
- `func start_pair(first_id: int, second_id: int) -> void` — все пиры, по событию;
- `func end_pair(remaining_id: int) -> void` — все пиры, по событию;
- `func tick(delta: float) -> void` — хост: `_make_motion()`, `model.update`; клиент:
  сглаживание `net_balance`;
- `func request_level(peer_id: int) -> bool` — хост: `model.request_level`;
- `func balance() -> Vector2`, `func magnitude() -> float`, `func stage() -> int`,
  `func is_active() -> bool`, `func balance_ratio() -> float`;
- `enum Stage { CALM, CRITICAL }`; сигналы компонента: `balance_changed(lean: Vector2,
  magnitude: float, stage: int)`, `balance_stage_changed(stage: int, previous: int)`,
  `balance_lost(lean: Vector2)`, `leveled(peer_id: int)`.

`Diamond` (правки): `var second_carrier_id: int`, `var net_balance: Vector2`
(реплицируется), `func is_coop() -> bool`, `func is_carried_by(peer_id: int) -> bool`,
`func balance_ratio() -> float`, приватные `_apply_carriers(first, second)`,
`_follow_carriers()`, `_host_balance_lost()`; RPC — ниже.

`PlayerCarry` (правки): `var _coop: bool`, `func is_coop() -> bool`,
`_on_carriers_changed(first: int, second: int)` (пересчёт `_carrying`/`_coop` и
`carrying_changed`), `speed_multiplier()` — `coop_speed_multiplier` при паре,
`_physics_process` — `stamina.tick(delta, _carrying and not _coop)`; в
`_unhandled_input` — новое действие `level_balance` (только при паре и не заблокировано).

`Hud` (правки): узлы `%BalancePanel`, `%BalanceTitle`, `%BalanceBar`; в `bind_diamond`
подписки на `coop_started`/`coop_ended`/`balance_changed`/`balance_stage_changed`/
`balance_lost`; `static func stamina_hint_text(carrying: bool, ratio: float,
min_ratio_to_pick_up: float, coop: bool = false) -> String` (старые вызовы и тесты
работают). Цвета/мигание шкалы — константы-заглушки (стиль — вопрос 7; переезд в
`HudConfig` — DIA-46, не эта фича).

### Сигналы (прошедшее время; аргументы с типами; на каких машинах)

- `Diamond.carriers_changed(first_id: int, second_id: int)` — состав держащих изменился
  (`0,0` — никто); на всех пирах, от событий хоста. Для `PlayerCarry`.
- `Diamond.coop_started(first_id: int, second_id: int)` — взялись вдвоём; все пиры.
- `Diamond.coop_ended(remaining_id: int)` — остался один (`0` — свободен); все пиры.
- `Diamond.balance_changed(lean: Vector2, magnitude: float, stage: int)` — непрерывно при
  изменении; на каждом пире (HUD, наклон, скрип).
- `Diamond.balance_stage_changed(stage: int, previous: int)` — переход `CALM`↔`CRITICAL`,
  ровно раз; на каждом пире.
- `Diamond.balance_lost(lean: Vector2)` — крен перешёл порог, алмаз выпал; все пиры.
- `Diamond.leveled(peer_id: int)` — носильщик применил выравнивание; все пиры.
- `Diamond.full_state_applied()` — добавляется по T-34: полное состояние алмаза применено
  (в т.ч. пара и крен); подписчики длящихся реакций.
- Существующие сигналы алмаза/`PlayerCarry`/`CarryRules` не меняются по смыслу.

### RPC (запросы `request_*` → хост, события хоста → все)

| Метод | Аннотация | Кто вызывает | На ком | Надёжность | Что проверяет хост |
|---|---|---|---|---|---|
| `Diamond.request_pick_up()` | существующий | владелец персонажа | хост | reliable | персонаж существует; алмаз несёт другой — `join_carry` в радиусе (`pickup_radius` + `DISTANCE_TOLERANCE`); иначе `pick_up` |
| `Diamond.request_put_down()` | существующий | носильщик | хост | reliable | `is_carried_by(отправитель)`; `put_down` — отпускают оба |
| `Diamond.request_pass()` | существующий, правило расширено | носильщик | хост | reliable | при паре — `leave_coop` (выход «отдать одному»), событие `PASSED`; иначе существующая передача |
| `Diamond.request_throw(direction)` | существующий | носильщик | хост | reliable | при паре — отказ; иначе как сейчас |
| `Diamond.request_level()` | **новый** `@rpc("any_peer","call_local","reliable")` | носильщик пары | хост | reliable | отправитель в паре; `model.request_level` (кулдаун, крен); при успехе `_apply_leveled.rpc(peer)` |
| `Diamond._apply_leveled(peer_id: int)` | **новый** `@rpc("authority","call_local","reliable")` | хост | все | reliable | — (сигнал `leveled`) |
| `Diamond._apply_carry_event(event, first, second, actor, other)` | существующий, сигнатура расширена | хост | все | reliable | — (пара, события, сигналы) |
| `Diamond._apply_full_state(first: int, second: int, balance: Vector2)` | существующий, сигнатура расширена | хост при `peer_connected` | новый пир | reliable | — (пара и крен; подключение в паре невозможно, но контракт полный) |
| `Diamond._apply_durability(...)` | существующий (уходит в `DurabilityComponent` по T-32) | — | — | — | не трогаем |

Порядок: все дискретные события — одним каналом надёжных RPC (канал 0), поэтому
`LEVELED`/`LOST_BALANCE`/`RESTORED` приходят в порядке испускания на хосте. Непрерывный
крен — синхронизатором, скорость персонажа — синхронизатором; события на синхронизатор не
полагаются (T-07).

### Кто чем управляет по сети

| Состояние | Владелец | Как доходит до остальных |
|---|---|---|
| Положение и поворот персонажа | владелец персонажа | синхронизатор (как сейчас) |
| Скорость персонажа (вход крена) | владелец персонажа | синхронизатор, новое поле `Player.velocity` |
| Состав пары (кто держит), канал несения | хост | события `COOP_JOINED`/`COOP_LEFT`/`PUT_DOWN`/`LOST_BALANCE`/`RESTORED`; подключившемуся — `_apply_full_state`; локального состояния пары нет |
| Крен пары (непрерывная величина) | хост | синхронизатор `Diamond.net_balance`; на клиенте сглаживание |
| Стадия крена `CALM`/`CRITICAL` | каждая машина сама | вычисляется из крена и порога, без RPC |
| Наклон и позиция несомого алмаза | каждая машина сама | из двух точек хвата и сглаженного крена (T-06); физика несомого заморожена |
| Импульс «выровнять» | игрок жмёт у себя (`level_balance`), решает хост | `request_level` → `_apply_leveled` всем (звук/вспышка) |
| Падение от крена | хост судит (крен его) | событие `LOST_BALANCE`; дальше алмаз свободный — хост, существующие события |
| Прочность после падения | хост, существующим правилом (T-32) | существующие события прочности |
| Отключение напарника при паре | хост | существующее событие `PUT_DOWN` (алмаз падает) |
| Касание лазера телами носильщиков | каждый владелец своего тела (T-15) | `request_report_player_touch` хосту; при паре два отчёта — одно срабатывание (T-17) |
| Чекпоинт при паре | машина **любого** носильщика (T-24) | `request_report_checkpoint`; хост проверяет `is_carried_by`, `can_reach`, допуск; второй отчёт отбрасывается |
| Сброс секции | хост (T-17/T-25) | `_apply_alarm_started`/`_apply_section_reset`; без изменений, чистит пару |
| Выносливость | владелец персонажа локально | не тратится в паре (К2) |
| Шкала HUD, звук, наклон | каждая машина сама | по сигналам/реплике |

## Звук (для звукового дизайнера)

Звук — только подписчик на сигналы, по сети не передаётся. `CoopCarryAudio` — дочерний узел
`Diamond/CoopCarry` (или `Diamond`), конфиг `CoopCarryAudioConfig` + `.tres`; файлы —
`audio/sfx/coop_carry/`, строки — `assets/LICENSES.md`. Шины — как в проекте: сейчас только
Master; раскладка Master/Music/SFX/UI/Ambience — T-21, после H2.

| Сигнал | Звук | Шина | 2D/3D | Кто слышит | Параметры в конфиге |
|---|---|---|---|---|---|
| `Diamond.coop_started` | короткий захват + возглас «взяли» (заглушка) | SFX | 3D, у алмаза | оба, по расстоянию | `grab_volume_db = 0.0`, `grab_max_distance = 25.0` м |
| `Diamond.balance_changed` (величина) | тихий скрип/позвякивание в такт шагам, громкость растёт с креном | SFX | 3D, у алмаза | оба, по расстоянию | `creak_volume_db`, `creak_min_magnitude`, `creak_max_distance` |
| `Diamond.balance_stage_changed` → `CRITICAL` | тревожный сигнал/скрип на пределе, петля | SFX | 3D, у алмаза | оба | `critical_volume_db`, `critical_max_distance`, `critical_loop` |
| `Diamond.balance_stage_changed` → `CALM` | петля критического затихает | SFX | 3D | оба | `critical_release_seconds` |
| `Diamond.leveled` | короткий звук выравнивания / облегчённый выдох | SFX | 3D, у алмаза | оба | `level_volume_db`, `level_max_distance` |
| `Diamond.balance_lost` | грохот, комедийный вскрик, выскальзывание | SFX | 3D, у упавшего алмаза | оба | `fall_volume_db`, `fall_max_distance` |
| `Diamond.coop_ended` | звук «один отпустил/передал» | SFX | 3D | оба | `release_volume_db` |
| `Diamond.damaged`/`DurabilityComponent.stage_changed` | существующие звуки удара/трещины | SFX | 3D | оба | не в этой фиче (T-32/DIA-13) |
| Отказ «выровнять» (кулдаун) | **тишина** | — | — | — | намеренно: панические нажатия не поощряются |
| Отказ подхвата (далеко/уже пара) | **тишина** | — | — | — | стандартное поведение запросов |

## Файлы

Создать (программист):
- `scripts/diamond/coop_carry_config.gd`, `data/coop_carry_config.tres`
- `scripts/diamond/coop_carry_motion.gd`, `scripts/diamond/balance_carry.gd`
- `scripts/diamond/coop_carry.gd`
- `.uid` ко всем новым скриптам (после `tools\run_tests.cmd`)

Изменить (программист):
- `scripts/diamond/carry_rules.gd` — пара носильщиков (раздел «Методы логики»)
- `scripts/diamond/diamond.gd` — пара, `net_balance`, RPC, события, `_follow_carriers`,
  отключение, сброс; интеграция с `DurabilityComponent` не меняется (T-32)
- `scripts/player/player_carry.gd` — `_coop`, скорость, выносливость, ввод `level_balance`,
  выход из пары через `pass`
- `scripts/player/carry_config.gd`, `data/carry_config.tres` — `coop_speed_multiplier`
- `scripts/ui/hud.gd` — шкала, подсказки; `scenes/main.tscn` — узлы шкалы, строка `Hint`
- `scenes/props/diamond.tscn` — узел `CoopCarry` + конфиг, поле `net_balance` в
  синхронизаторе; `scenes/player/player.tscn` — поле `velocity` в синхронизаторе
- `CHANGELOG.md` — строка в `[Unreleased]`

Изменить после DIA-12 (программист):
- `scripts/level/checkpoint.gd` (или где окажется проверка зоны по T-24) — «я носильщик» =
  `diamond.is_carried_by(свой id)`, подписка на `carriers_changed` вместо `carrier_changed`.

Создать (тест-инженер): файлы тестов из раздела «Тесты».
Создать (звуковой дизайнер, шаг 4з): `CoopCarryAudio`, `CoopCarryAudioConfig`, `.tres`,
звуковые файлы, строки `assets/LICENSES.md`.
Изменить (архитектор, после H2 отдельным коммитом): `project.godot` — действие
`level_balance`.
Не трогать: `DESIGN.md`, `ARCHITECTURE.md`, `scripts/net/network.gd`,
`scripts/level/section_root.gd`/`section_reset.gd` (правило сброса T-17 не меняется),
`scripts/obstacles/*`, `scripts/save/*`, `data/diamond_config.tres` (радиусы и урон —
существующие; балансовые числа новой модели — в новом конфиге), `data/laser_config.tres`,
`data/section_config.tres`, `data/movement_config.tres`.

## Тесты (для тест-инженера)

Юнит:
- `tests/unit/test_balance_carry.gd` — модель B:
  старт ровно (`magnitude() == 0`, падения нет); `update` без входа (нулевое ускорение,
  поворот, натяг) крена не создаёт и затухает по `decay_per_second`; постоянное ускорение
  даёт рост крена со скоростью `acceleration_influence × ускорение`; поворот — по
  `turn_influence` в направлении `right`; натяг `tether_stretch` даёт вклад в
  `tether_direction`, без натяга вклада нет (К4);
  `request_level` при крене больше импульса уменьшает `magnitude` на `level_impulse` (К5);
  два нажатия подряд (второй после кулдауна) при крене меньше импульса перелетают через
  ноль — знак меняется, мгновенного обнуления нет (К5); кулдаун на игрока: повторный вызов
  того же игрока до `level_cooldown` — `false`, у второго игрока свой кулдаун (К5);
  при `magnitude >= fall_threshold` — `is_fallen()` и `fall_direction()` единичный/нулевой,
  ниже порога — нет (К6); `reset()` обнуляет крен и падение; повторные `update` не дают
  `NaN` и не меняют знак самопроизвольно.
- `tests/unit/test_carry_rules.gd` (дополнить, старые тесты не менять): `join_carry` в
  радиусе/вне радиуса/себя/третьего; `is_carried_by` для обоих; `other_carrier`;
  `put_down` любым из двоих; `pass_to`/`throw`/`try_catch` в паре запрещены; `leave_coop`
  из любого из двоих (второй остаётся носильщиком), вне пары — `false`; `release_peer`
  любого из пары → `RESTING` (К11); `reset` чистит пару; одиночные сценарии не изменились
  (К1, К10, К17, К18).
- `tests/unit/test_coop_carry_config.gd` (контент `data/*.tres`): числа
  `coop_carry_config.tres` равны заглушкам плана; `critical_threshold < fall_threshold`;
  влияния и импульс положительны; `carry_config.coop_speed_multiplier` между
  `speed_multiplier` и `1.0` (опора К2).
- `tests/unit/test_hud.gd` (дополнить, старые тесты не менять): `stamina_hint_text(..., coop
  = true)` говорит, что вдвоём выносливость не тратится, и подсказывает R; старое
  поведение при `coop = false` сохранено (К2, К14 опора).

Интеграционные (локальный пир = хост, как в существующих тестах; сеть — на H3/после DIA-9):
- `tests/integration/test_coop_carry_contract.gd` — общий контракт стратегий: список
  реализаций в фабрике `_models(config)` (сейчас `BalanceCarry.new(config)`; `RigidCarry` —
  когда появится); методы `reset/update/request_level/lean/magnitude/is_fallen/
  fall_direction` есть и вызываются; после `reset` крен ноль, падения нет; `update` с
  экстремальным входом не даёт `NaN`; `is_fallen()` влечёт `magnitude() >=
  fall_threshold`; `request_level` возвращает `bool`, повтор раньше кулдауна — `false`.
- `tests/integration/test_coop_carry.gd` — сцена алмаза и двух персонажей на полу:
  второй подхватывает одиночное несение (`interact`) → пара, оба `is_carrying()`,
  `coop_started` (К1); если оба жмут `interact` у лежащего — сразу пара (К1);
  прыжок/взаимодействие недоступны обоим, `speed_multiplier() == coop_speed_multiplier`
  (К2, К3); выносливость за 5 с пары не упала (К2); алмаз стоит в середине точек хвата и
  наклонён по крену (К4 опора); разгон/поворот/остановка растят крен, ровная ходьба — нет
  (К4); `level_balance` уменьшает крен и даёт `leveled` (К5); крен до порога →
  `carrier_id == 0`, пара снята, `balance_lost`, алмаз на полу, сброса секции нет
  (`alarm_started` не испущен) (К6, К12); падение с высоты хвата даёт `damaged` и
  уменьшение прочности, алмаз лежит и снова берётся (К7); «положить» любым — оба
  свободны, алмаз без урона (К18); `pass` любым из пары — один продолжает нести,
  второй свободен, `passed` (К10); второй снова подхватывает (К10); отключение напарника
  (`multiplayer.peer_disconnected.emit(2)` + `queue_free`) — алмаз на полу, хост
  продолжает (К11); `reset_to_start()` чистит пару (К8 опора, К12); одиночное несение не
  изменилось: скорость, трата выносливости, прыжок, передача, бросок, прочность (К17).
- `tests/integration/test_section_reset_flow.gd` (дополнить): поимка/касание алмазом/
  разрушение при несении вдвоём → обычный сброс: оба на точках, алмаз на постаменте,
  прочность полная, пара снята (К8, К12).
- `tests/integration/test_net_replication_config.gd` — сцены: `diamond.tscn` содержит
  `CoopCarry`, в синхронизаторе алмаза есть `net_transform` и `net_balance`; в
  синхронизаторе персонажа — `position`, `Body:rotation`, `velocity` (сеть-контракт без
  соединения).
- `tests/integration/test_hud_balance.gd` — шкала: скрыта до пары, показывается по
  `coop_started`, значение по `balance_changed`, цвет/мигание по `balance_stage_changed`,
  скрывается по `coop_ended` и `balance_lost` (К14 опора; ощущение — H3).
- `tests/integration/test_input_actions.gd` — после H2: `InputMap.has_action(
  "level_balance")` и у действия есть клавиша R; существующие действия на месте.
- `tests/integration/test_level_checkpoint.gd` (DIA-12, дополнить после DIA-12): пара
  входит в зону, второй вне зоны — чекпоинт засчитан один раз, прочность полная; оба
  отчёта в одном кадре — один чекпоинт (К9).
- `tests/integration/test_diamond_carry.gd`, `test_laser_beam.gd`,
  `test_project_loads.gd`, `test_obstacle_contract.gd` — остаются зелёными (К17; правка
  сцен не ломает загрузку).

Критерии карточки → тесты:
К1 → `test_coop_carry::test_second_joins_paired_carry`, `test_second_join_from_ground_both_press`;
К2 → `test_coop_carry::test_speed_in_pair`, `test_stamina_not_drained`, `test_coop_carry_config`;
К3 → `test_coop_carry::test_jump_and_interact_blocked_for_both`;
К4 → `test_balance_carry::test_*`, `test_coop_carry::test_balance_grows_from_motion`,
`test_diamond_between_hands`;
К5 → `test_balance_carry::test_level_*`, `test_coop_carry::test_level_reduces_balance`;
К6 → `test_balance_carry::test_fall_threshold`, `test_coop_carry::test_fall_drops_diamond_keeps_section`;
К7 → `test_coop_carry::test_fallen_diamond_damaged_by_impact_rule`;
К8 → `test_section_reset_flow::test_coop_caught_gives_usual_reset`;
К9 → `test_level_checkpoint::test_pair_in_zone_counts_once` (после DIA-12);
К10 → `test_coop_carry::test_pass_leaves_one_carrying`, `test_join_again_after_leave`,
`test_carry_rules::test_leave_coop_*`;
К11 → `test_coop_carry::test_disconnect_partner_drops_diamond`;
К12 → `test_coop_carry::test_fall_drops_diamond_keeps_section`,
`test_section_reset_flow::test_one_alarm_one_reset`;
К13 → H3 (`qa-manual.md`, `tools\run_local_coop.cmd 150`);
К14 → H3 (опора: `test_hud_balance`);
К15 → H3;
К16 → H3 (опора: запрет прыжка в `test_coop_carry::test_jump_and_interact_blocked_for_both`);
К17 → `test_coop_carry::test_single_carry_unchanged`, `test_diamond_carry` (зелёные);
К18 → `test_coop_carry::test_put_down_by_any`, `test_pass_leaves_one_carrying`.

Для `qa-manual.md` (H3): взять алмаз вдвоём; пройти прямой участок, поворот, ступени;
потерять равновесие; выровнять вдвоём и по одному; выйти из пары «положить» и «передать»;
переправа через луч; отключение напарника при несении; 150 мс в двух окнах
(`tools\run_local_coop.cmd 150`) — ощущение крена и запас до падения; читаемость по
картинке и звуку. До H3 желательно, но не обязательно — `LatencySimulator` (DIA-9) для
повторяемости и оверлея пинга.

## Задачи для трекера

Подзадачи DIA-50; каждая самостоятельно проверяема и вливается отдельным шагом. Порядок:
сначала 1–2 (логика и пара), затем 3–5 (сеть/крен/падение) — они меняют одни и те же файлы;
6 и 7 — после 2; 8 — параллельно (звук); 9 — после DIA-12; 10 — перед H3. Работы по
`RigidCarry` (модель A) в DIA-50 нет — отдельная фича после H3, по желанию владельца.

| # | Подзадача | Роль | Готово, когда |
|---|---|---|---|
| 1 | Контракт стратегии + конфиг + `BalanceCarry` + `CoopCarryMotion` | тест-инженер → программист | `test_balance_carry`, `test_coop_carry_contract`, `test_coop_carry_config` зелёные |
| 2 | Пара носильщиков: `CarryRules`/`Diamond`/`PlayerCarry` — подхват, выход, положить, скорость, выносливость, отключение | тест-инженер → программист | `test_carry_rules` (доп.) и кооп-часть `test_coop_carry` зелёные (К1, К2, К3, К10, К11, К17, К18) |
| 3 | Непрерывный крен: `Diamond.net_balance`, синхронизатор, `CoopCarry.tick`, позиция между руками и наклон | тест-инженер → программист | `test_net_replication_config`, кооп-часть `test_coop_carry` (К4) и `test_diamond_between_hands` зелёные |
| 4 | Действие «выровнять»: RPC `request_level`/`_apply_leveled`, ввод `level_balance` (после H2 — `project.godot` архитектором), кулдаун, раскачка | архитектор (`project.godot`) → тест-инженер → программист | `test_coop_carry` (К5), `test_input_actions` зелёные; H2 п. 1–2 закрыты |
| 5 | Падение и прочность: `LOST_BALANCE`, выскальзывание, урон правилом удара, чистка пары при сбросе и отключении | тест-инженер → программист | `test_coop_carry` (К6, К7, К11, К12), `test_section_reset_flow` (К8) зелёные |
| 6 | HUD-шкала равновесия и подсказка при паре | программист; тест-инженер | `test_hud` (доп.), `test_hud_balance` зелёные (К14 опора) |
| 7 | Чекпоинт при несении вдвоём (после DIA-12) | тест-инженер → программист | `test_level_checkpoint` (К9) зелёный |
| 8 | Звук совместного несения (заглушки/файлы) | звуковой дизайнер | тест подписки на сигналы; H3 К14, К15 |
| 9 | `qa-manual.md` (два окна, 150 мс, ролики V-01) + прогон H3 | тест-инженер → владелец | H3 пройдена: К13, К14, К15, К16 |
| 10 | (не блокирует, «в трекер») `LatencySimulator` DIA-9 — повторяемость прогона 150 мс и оверлей пинга | тест-инженер → программист | `test_latency_peer` зелёный; до H3 не обязателен |
| 11 | (не блокирует, «в трекер») `RigidCarry` — модель A на том же контракте | — | отдельная фича с карточкой/H2, после H3 |

## Риски и как узнаем рано

- **Задержка 150 мс: крен у клиента отстаёт на круг сети.** Клиент видит реакцию на своё
  движение позже — «борьба с задержкой» (главный риск `DESIGN.md`). Рано: прогон
  `tools\run_local_coop.cmd 150` (К13), измерить запас от критического крена до падения при
  непрерывном вкладе (по заглушкам — секунды, задержка ~0,15 с) и что ровная ходьба не
  кренит. Если запаса нет — только тогда предсказание крена на клиенте (отдельная задача,
  не эта фича).
- **Шум производной движения из-за 30 Гц синхронизации.** Ложный крен на ровной ходьбе
  (К4). Рано: `test_coop_carry` с «телепортами» положения (имитация сетевых ступенек) и
  прогон 150 мс. Средство: реплика `Player.velocity` + `motion_smoothing`; число в конфиге.
- **Порядок «событие падения (надёжно) vs крен (ненадёжно)».** На клиенте `balance_lost`
  может прийти раньше последнего `net_balance` — шкала дёрнется. Рано: тест «после
  `balance_lost` шкала скрыта, крен нулевой»; H3. Средство: на `LOST_BALANCE` локально
  обнулять отображение, синхронизатор догоняет.
- **Геометрия подхвата.** Второй может не достать: расстояние от его точки хвата до алмаза
  в руках первого сравнивается с `pickup_radius` (1,6 м + допуск 0,5). Рано:
  `test_coop_carry::test_second_joins_*` с настоящими персонажами; H3. Средство: число в
  `DiamondConfig` (владелец) или сдвиг `HoldPoint` (левел/анимация).
- **Двойной чекпоинт при паре.** Оба носильщика отправляют отчёт. Рано:
  `test_level_checkpoint` после DIA-12 (К9); средство — `can_reach` + `is_carried_by`
  (уже в T-24), если не хватает — хост сравнивает индекс.
- **Падение с высоты точки хвата (1,1 м) даёт урон ~9 ед.**, карточный ориентир — 0,7 м.
  Рано: `test_coop_carry::test_fallen_diamond_damaged_by_impact_rule`, H3. Средство:
  высота/порог в конфиге (владелец), без новых полей.
- **Новое поле `Player.velocity` в синхронизаторе** может конфликтовать с DIA-11/DIA-15
  (спавн после выбора) — поле только читается, симуляцию не меняет; рано:
  `test_project_loads`, `test_diamond_carry`, `test_laser_beam` зелёные.
- **Контракт модели A.** Проверяется контрактным тестом уже на `BalanceCarry`; `RigidCarry`
  позже добавляется одной строкой в `_models()` — если для A не хватит методов, это
  выяснится на контрактном тесте, а не на переделке.
- **Смена настроения владельца по «выровнять».** Числа (импульс, кулдаун, порог падения)
  подбираются на H3; их место — `CoopCarryConfig`, код не меняется.

## Изменения техзадания

Создано:
- `docs/tech/coop-carry.md` — система совместного несения (модель B): контракт стратегии,
  пара носильщиков, крен и сеть, «выровнять», совместимость, конфиг. Статус — «принято (H2 2026-11-27)».

Изменено (принято на H2 2026-11-27):
- `docs/tech/components.md` — §2: строка «Несение» дополнена парой (`CarryRules`,
  `PlayerCarry`), строка «Модель совместного несения A/B»: стратегия в `CoopCarry`,
  `BalanceCarry` (есть), `RigidCarry` (позже), конфиг `CoopCarryConfig`, контрактный тест
  `test_coop_carry_contract.gd`; добавлен §11 «Совместное несение» со ссылкой на
  `coop-carry.md`;
- `docs/tech/game-flow.md` — §3 «Чекпоинт (T-24)»: уточнение для несения вдвоём (тело
  любого носильщика, два отчёта — один чекпоинт);
- `docs/tech/00-index.md` — файл `docs/tech/coop-carry.md` в таблице техзадания; новые
  решения T-42…T-46 со статусом «принято».

Записи журнала (принято H2 2026-11-27):
- T-42 — модель B как сменная стратегия (`BalanceCarry`/`RigidCarry`), пара носильщиков в
  `CarryRules`/`Diamond`/`PlayerCarry`, контракт `test_coop_carry_contract.gd`;
- T-43 — крен: считает хост по реплицируемому движению пары, непрерывный крен —
  синхронизатор (`Diamond.net_balance`), скорость персонажа — синхронизатор
  (`Player.velocity`), дискретное — события; клиентского предсказания нет (риск К13);
- T-44 — переходы пары: подхват через `request_pick_up`, выход «отдать одному» через
  `request_pass`, «положить» любым через `request_put_down`, отключение любого из пары
  роняет алмаз; новых причин сброса нет;
- T-45 — уточнение T-24: чекпоинт при паре ловит тело любого носильщика, второй отчёт
  отбрасывается;
- T-46 — HUD-шкала равновесия у обоих: пороги из `CoopCarryConfig`, цвета/мигание —
  константы-заглушки до DIA-46 (`HudConfig` не создаётся в этой фиче).

`ARCHITECTURE.md` архитектор не правит: новые события укладываются в уже записанные
правила («события в прошедшем времени», «синхронизатор — только для непрерывного»,
«событие рождается на хосте»); список событий алмаза там иллюстративный. `DESIGN.md` не
правится никогда.
