# Алмаз — `scripts/props/diamond/`

Несомый предмет уровня: правила владения, прочность, крен пары носильщиков и узел `Diamond`,
который переводит физику и сеть в вызовы правил. Граница — модуль не знает уровня, секций,
HUD и текстов: он сообщает события, а последствия (сброс, тревога) выбирает `LevelRoot`.

## Файлы

| файл | класс и слой | роль |
|---|---|---|
| `diamond.gd` | `Diamond` — узлы (`RigidBody3D`) | физика, `request_*`-RPC, события, следование за руками |
| `carry_rules.gd` | `CarryRules` — логика (`RefCounted`) | кто несёт (один или пара), передача, бросок, ловля |
| `coop_carry.gd` | `CoopCarry` — узлы (`Node`, ребёнок `Diamond`) | адаптер модели крена: тик на хосте, сглаживание, наклон |
| `balance_carry.gd` | `BalanceCarry` — логика (`RefCounted`) | модель B: крен от разницы скоростей, затухание, импульс |
| `coop_carry_motion.gd` | `CoopCarryMotion` — логика (`RefCounted`) | вход модели за кадр: две горизонтальные скорости |
| `diamond_config.gd` | `DiamondConfig` — данные (`Resource`) | радиусы, бросок, порог удара, высота падения |
| `coop_carry_config.gd` | `CoopCarryConfig` — данные (`Resource`) | числа крена, наклона и сглаживания |

## Классы и API

### `Diamond` (`RigidBody3D`, узлы)

Роль: владелец состояния алмаза в сцене. Правила переноса — `rules: CarryRules` (только хост),
прочность — компонент `DurabilityComponent`, крен — компонент `CoopCarry`; их события `Diamond`
переиспускает своими сигналами.

- Константы: `LAYER_DIAMOND := 4`, `MASK_WORLD := 1`, `DISTANCE_TOLERANCE := 0.5` (запас на пинг);
  `enum CarryEvent { PICKED_UP, PUT_DOWN, PASSED, THROWN, CAUGHT, SETTLED, RESTORED, COOP_JOINED, COOP_LEFT, LOST_BALANCE }`.
- Поля: `@export var config: DiamondConfig`; `carrier_id` (сеттер эмитит `carrier_changed`), `second_carrier_id`,
  `durability_value` (read-геттер компонента; сеттер убран), `rules`,
  `durability_component`, `coop_carry`; реплицируемые `net_transform`, `net_balance`.
- Запросы, `@rpc("any_peer", "call_local", "reliable")`, тело — только хост: `request_pick_up()`, `request_join_carry()`,
  `request_leave_coop()`, `request_put_down()`, `request_pass()`, `request_throw(direction: Vector3)`, `request_level()`.
  `request_throw` принимает направление **с вертикалью** (T-54; с решения 04 азимут берётся от модели, высота — от
  наклона вида с поправкой, но для алмаза это по-прежнему единичный вектор): горизонталь не обнуляется, а
  правдоподобие проверяет `CarryRules.sanitize_throw_direction()` с числами `throw_min_vertical`/`throw_min_horizontal`
  из `DiamondConfig` (числа и порядок проверки не меняются); полёт хост не пересчитывает — скорость и подъём те же
  (`throw_speed`, `throw_lift`).
- События хоста: `_apply_carry_event(event, new_carrier, actor, other, second)` и `_apply_leveled(peer_id)` —
  `@rpc("authority", "call_local", "reliable")`; `_apply_full_state(new_carrier, current_durability, second = 0, balance = Vector2.ZERO)` —
  `@rpc("authority", "call_remote", "reliable")`, шлётся по `peer_connected`.
- Публичные методы: `bind_authority(value: Authority)`, `is_carried()`, `is_carried_by(peer_id)`, `is_coop()`, `is_host()`, `max_durability()`,
  `host_balance_lost(lean)` (хост), `reset_to_start()`, `restore_full()`, `place_at(point: Transform3D)`.
- Сигналы: `carrier_changed(carrier_id)`, `picked_up(peer_id)`, `put_down(peer_id)`, `passed(from_id, to_id)`, `thrown(peer_id)`,
  `caught(peer_id, thrower_id)`, `settled`, `damaged(amount, current, maximum)`, `durability_changed(current, maximum)`, `destroyed`, `restored`,
  `coop_joined(peer_id)`, `coop_left(peer_id)`, `balance_changed(lean, ratio, stage)`, `balance_stage_changed(stage, previous)`, `balance_lost(lean)`, `leveled(peer_id)`.
- Зависит от `DiamondConfig`, `CarryRules`, `DurabilityComponent` (`scripts/components/durability`), `Authority` (`scripts/net/authority.gd`; `is_host()` идёт через `_authority.is_host(self)`, подмена — `bind_authority` до `add_child`), `CoopCarry` и API `Player`
  (`get_hold_transform()`, `get_drop_position()`, `facing_yaw()`, `facing_direction()`), группы `players`. Используется `Main`
  (`bind_diamond` в `Hud`, `LevelRoot`, `PlayerCarry`), `LevelRoot` (`place_at`, `is_carried_by`), `Hud`, `LaserBeam` (тело в `Area3D`).

### `CarryRules` (`RefCounted`, логика)

Правила владения без сцены и сети: расстояния приходят уже измеренными. `enum State { RESTING, CARRIED, THROWN }`,
`const NOBODY := 0`, сигнал `changed(state, carrier_id)`.

- `static from_config(config: DiamondConfig)`; поля `state`, `carrier_id`, `second_carrier_id`, `thrower_id`,
  радиусы `pickup_radius`, `pass_radius`, `catch_radius`; запросы `is_carried_by(peer_id)`, `is_coop()`, `other_carrier(peer_id)`;
  константа `MIN_DIRECTION_LENGTH` (ниже неё направление броска считается вырожденным).
- Переходы: `pick_up`, `join_carry`, `leave_coop`, `put_down`, `pass_to`, `throw`, `try_catch`, `settle`,
  `release_peer` (отключение — оба отпускают), `reset`; в паре `throw`/`pass_to` возвращают `false`.
- `sanitize_throw_direction(direction, fallback, min_vertical, min_horizontal) -> Vector3` (DIA-60, T-54) — проверка
  направления броска на хосте; порядок операций обязателен, по нему написаны тесты: 1) нечисловой или вырожденный
  вход → запасное; 2) нормализация; 3) горизонталь проверяется по **присланному** направлению (`< min_horizontal` →
  запасное; после подрезки вертикали она всегда ≥ 0,31 и проверка стала бы мёртвой); 4) вертикаль подрезается
  `clampf(y, min_vertical, 1.0)`, горизонталь пересобирается до единичной длины; 5) запасное — горизонталь
  `fallback`, вырождено и она → `Vector3.FORWARD`. Законное направление возвращается без изменений (К2/К3),
  «бросок в пол» невозможен.
- Зависит от `DiamondConfig`; используется `Diamond`; тест `tests/unit/test_carry_rules.gd`.

### `CoopCarry` (`Node`, узлы)

Роль: собрать `CoopCarryMotion` из скоростей пары, шагнуть модель на хосте, сгладить реплику крена
на клиенте, посчитать наклон и стадию. Стратегия — поле `model: RefCounted`, вызовы через
`call(&"метод")`, фабрика `_make_model() -> BalanceCarry`.

- `@export var config: CoopCarryConfig`; `enum Stage { CALM, CRITICAL }`; `bind_diamond(diamond)`, `is_active()`, `tick(delta)`.
- Методы: `balance()`, `magnitude()`, `stage()`, `balance_ratio()`, `tilt_degrees()`, `start_pair(first, second)`,
  `end_pair(remaining = 0)`, `request_level(peer_id) -> bool` (только хост), `on_leveled(peer_id)`, `on_balance_lost(lean)`.
- Сигналы (внутренние, `Diamond` переиспускает): `balance_changed(lean, ratio, stage)`, `balance_stage_changed(stage, previous)`,
  `balance_lost(lean)`, `leveled(peer_id)`.
- Зависит от `CoopCarryConfig`, `BalanceCarry`, `CoopCarryMotion`, `Diamond` (`is_host()`, `net_balance`, `carrier_id`,
  `second_carrier_id`, `host_balance_lost`) и `Player.velocity`; тест `tests/integration/test_coop_carry_contract.gd`.

### `BalanceCarry` (`RefCounted`, логика)

Модель B: `lean += (v_a - v_b) * lean_gain * delta`, затем `lean -= lean * lean_decay * delta`;
`is_fallen()` — `magnitude() >= fall_threshold`.

- `_init(config: CoopCarryConfig)`; `reset()`, `update(delta, motion)`, `request_level(peer_id) -> bool` (кулдаун на игрока
  внутри `update`, импульс гасит крен до нуля и не переворачивает), `lean()`, `magnitude()`, `is_fallen()`, `stage()`, `fall_direction() -> Vector3`.
- Зависит от `CoopCarryConfig` и `CoopCarryMotion`; используется `CoopCarry`; тесты
  `tests/integration/test_coop_carry_contract.gd`, `test_coop_carry_balance.gd`.

### `CoopCarryMotion` и конфиги

- `CoopCarryMotion`: `velocity_a`, `velocity_b`, `static of(a, b)` (вертикаль обнуляется) — чистые данные шага.
- `DiamondConfig`: `max_durability`, `min_impact_speed`, `damage_per_speed`, `kill_height`, `pickup_radius`, `pass_radius`,
  `catch_radius`, `throw_speed`, `throw_lift`, `settle_speed`, `settle_time`; числа проверки направления броска
  (DIA-60): `throw_min_vertical = -0.95` — ниже вертикаль не опускается (≈72° вниз, защита от «броска в пол»),
  `throw_min_horizontal = 0.3` — минимальная горизонталь. Оба выводятся из пределов наклона вида и сторожатся
  контент-тестом `test_aim_config.gd`: `throw_min_vertical <= sin(pitch_min_deg)`,
  `throw_min_horizontal <= cos(pitch_min_deg)` — иначе хост подрезал бы законный бросок и линия разошлась бы с полётом (К2).
- `CoopCarryConfig`: `lean_gain`, `lean_decay`, `fall_threshold`, `critical_ratio`, `level_impulse`, `level_cooldown`,
  `fall_speed`, `balance_smoothing`, `max_tilt_degrees`.

## Сцена и данные

`scenes/props/diamond.tscn`: `Diamond` (`RigidBody3D`, слой 4, маска 1, `mass = 5.0`, `contact_monitor = true`, `continuous_cd = true`,
`config = diamond_config.tres`) → `Model` (`assets/models/diamond.glb`), `CollisionShape3D` (`CylinderShape3D` 0.44 × 0.33; в `_ready` —
выпуклая оболочка первого меша), `MultiplayerSynchronizer` (`net_transform` — always, `net_balance` — on change, `spawn = false`),
`Durability` (`DurabilityComponent` + `diamond_durability.tres`), `CoopCarry` (`CoopCarry` + `coop_carry_config.tres`).

Данные: `data/diamond_config.tres`, `data/diamond_durability.tres` (прочность и `stage_thresholds`),
`data/coop_carry_config.tres`. Числа — заглушки, подбираются на плейтесте (`docs/tech/coop-carry.md` §8).

## Связи

- **Входы.** `Main` — `bind_diamond` в `Hud`, `LevelRoot`, `PlayerCarry`; `PlayerCarry` — `request_pick_up`,
  `request_join_carry`, `request_leave_coop`, `request_put_down`, `request_pass`, `request_throw`, `request_level` по вводу;
  `LevelRoot` — `place_at` (чекпоинт, сброс), `reset_to_start`, `restore_full`, `is_carried_by`; `LaserBeam` — тело в `Area3D`.
- **Выходы.** 17 сигналов (HUD, `LevelRoot`, `PlayerCarry`), RPC `_apply_carry_event`, `_apply_leveled`, `_apply_full_state`; непрерывно — `net_transform`, `net_balance`.
- **Не знает.** Уровня, секций, `SectionReset`, HUD, ввода и того, кто наказывает за потерю равновесия.

## Границы и слабые места

- **Цикл `player` ↔ `props/diamond`**: `PlayerCarry` зовёт `Diamond.request_*`, а `Diamond` читает `Player.get_hold_transform()`,
  `get_drop_position()`, `facing_yaw()`, `facing_direction()`, `Player.velocity` (через `CoopCarry`). Папки зависят друг от
  друга в обе стороны; без персонажа в группе `players` не работают ни следование, ни запросы.
- **Чтение чужих полей**: `CoopCarry` пишет `Diamond.net_balance` и читает `carrier_id` / `second_carrier_id`;
  `Diamond` читает `coop_carry.config.fall_speed` вместо метода компонента.
- **Дубли API**: `is_carried_by`/`is_coop` есть в `CarryRules`, `Diamond` и `PlayerCarry`; к прочности ведут
  `durability_value` (read-геттер), `max_durability()` и публичный `durability_component` (геттер
  `Diamond.durability` удалён); прямых записей `durability_value` и внутреннего состояния компонента нет,
  состояние прочности меняет только компонент через `apply_impact`/`destroy`/`restore`/`apply_full_state`;
  `enum Stage` объявлен и в `CoopCarry`, и в `BalanceCarry`; `carrier_changed` эмитится и сеттером `carrier_id`, и вручную в `_apply_carry_event`.
- **`DiamondConfig.max_durability`, `min_impact_speed`, `damage_per_speed` не читаются**: прочность живёт в `DurabilityComponent` + `data/diamond_durability.tres` (`scripts/components/durability/durability.gd`, «перенос — DIA-13»), числа лежат в двух `.tres`.
- **Расхождение с техзаданием**: `coop-carry.md` §7 описывает подхват расширением `request_pick_up` — в коде отдельный
  `request_join_carry`; у `_apply_full_state` есть значения по умолчанию (`second = 0`), вызов без аргументов снимает пару.
- **Модель шагает только при обоих `Player`**: `_make_motion()` возвращает `null`, если напарник не найден, — пара остаётся
  `_active`, крен замирает до события `COOP_LEFT`; поведение задумано (отключение), но состояние пары живёт дольше узлов.
