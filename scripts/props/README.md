# Свойства уровня — `scripts/props/...`

Самостоятельные сущности уровня, которые работают без конкретного уровня: алмаз, препятствия
и учебный ящик. Модуль не знает правил сессии и не решает последствий: сброс секции, тревогу
и чекпоинты ведёт `LevelRoot` (`docs/tech/obstacles.md`, «Сброс секции»).

## Файлы

| файл | класс и слой | роль |
|---|---|---|
| `training_crate.gd` | `TrainingCrate` — узлы (`StaticBody3D`) | ящик, разрушаемый ударами алмаза; прочность, вид и звук — компонентами |
| `diamond/diamond.gd` | `Diamond` — узлы (`RigidBody3D`) | алмаз: физика, RPC-запросы, события переноса и прочности |
| `diamond/carry_rules.gd` | `CarryRules` — логика (`RefCounted`) | кто несёт, передача, бросок, ловля, пара носильщиков |
| `diamond/balance_carry.gd` | `BalanceCarry` — логика (`RefCounted`) | крен пары, затухание, «выровнять», порог падения |
| `diamond/coop_carry_motion.gd` | `CoopCarryMotion` — логика (`RefCounted`) | вход модели крена: горизонтальные скорости двух носильщиков |
| `diamond/coop_carry.gd` | `CoopCarry` — узлы (`Node`, ребёнок `Diamond`) | адаптер модели крена: тик на хосте, сглаживание реплики |
| `diamond/diamond_config.gd` | `DiamondConfig` — данные (`Resource`) | числа алмаза |
| `diamond/coop_carry_config.gd` | `CoopCarryConfig` — данные (`Resource`) | числа совместного несения |
| `obstacles/obstacle.gd` | `Obstacle` — логика (`RefCounted`, без состояния) | перечисления и правило «кто судит касание» |
| `obstacles/laser_beam.gd` | `LaserBeam` — узлы (`Node3D`) | лазер: зона касания, вид, RPC срабатывания |
| `obstacles/laser_touch.gd` | `LaserTouch` — логика (`RefCounted`) | взвод, засчитывается ли касание |
| `obstacles/laser_config.gd` | `LaserConfig` — данные (`Resource`) | числа, цвета и мигание луча |
| `obstacles/laser_audio.gd` | `LaserAudio` — узлы (`Node3D`) | гудение луча и треск касания |
| `obstacles/laser_audio_config.gd` | `LaserAudioConfig` — данные (`Resource`) | громкости и дистанции звука |

## Классы и API

### `TrainingCrate` (`StaticBody3D`, узлы)

Ящик, который разрушается ударами алмаза (T-32): `const WORLD_LAYER := 1`, ссылки `$Durability`
(`DurabilityComponent`), `$DurabilityLook`, `$Mesh`. В `_ready` подписан на `destroyed`/`restored`
компонента: разрушен — меш скрыт, `collision_layer = 0`; восстановлен — меш и слой 1 обратно.
Своего API и сигналов нет: удары наносит `Diamond` через `DurabilityComponent.of(body)`, ящик
алмаза не знает. Возврат в исходное состояние — пересоздание `Content` секции.
Тест: `tests/integration/test_training_crate.gd`.

## Общие правила

- **Сцена — самостоятельная**, в `scenes/props/`: `diamond.tscn`, `laser_beam.tscn`,
  `moving_laser_beam.tscn`, `training_crate.tscn`. Ни одна не ссылается на уровень
  (`ARCHITECTURE.md`, «Композиция»).
- **Конфиг — ресурс в `data/`**, подставляется в `@export var config` сцены. Если
  `config == null`, узел создаёт `*Config.new()`: сцена работает и без данных, но с
  числами-заглушками.
- **Логика — `RefCounted`** без узлов, сети и `Input`, покрыта юнит-тестом; узел только
  переводит «мир Godot» в её вызовы (`ARCHITECTURE.md`, «Три слоя»).
- **Дискретное — событием**, непрерывное — синхронизатором или расчётом на каждой машине:
  события алмаза идут `_apply_carry_event.rpc`, событие луча — `_apply_tripped.rpc`;
  `Diamond.net_transform` и `Diamond.net_balance` реплицируются.
- **Чужие сцены находятся по группам**: `diamond`, `obstacles`, персонажи — `players`.
  Возврат объекта в исходное состояние — пересоздание `Content` секции (T-25), а не код
  «сбрось себя» внутри пропа.

## Подмодули

| папка | что внутри | README |
|---|---|---|
| `diamond/` | алмаз: `Diamond`, `CarryRules`, `CoopCarry`, `BalanceCarry`, `CoopCarryMotion` и их конфиги | [diamond/README.md](diamond/README.md) |
| `obstacles/` | препятствия: `Obstacle`, `LaserBeam`, `LaserTouch`, `LaserAudio` и их конфиги | [obstacles/README.md](obstacles/README.md) |
| `training_crate.gd` | учебный ящик поверх `DurabilityComponent` | этот README, «Классы и API» |

## Данные

| файл | класс | к какой сцене |
|---|---|---|
| `data/diamond_config.tres` | `DiamondConfig` | `diamond.tscn` |
| `data/diamond_durability.tres` | `DurabilityConfig` | `diamond.tscn` → `Durability` |
| `data/coop_carry_config.tres` | `CoopCarryConfig` | `diamond.tscn` → `CoopCarry` |
| `data/laser_config.tres` | `LaserConfig` | `laser_beam.tscn` |
| `data/laser_audio_config.tres` | `LaserAudioConfig` | `laser_beam.tscn` → `LaserAudio` |
| `data/training_crate_durability.tres` | `DurabilityConfig` | `training_crate.tscn` → `Durability` |

## Связи

- **Входы.** `Main` — точка сборки: берёт `Diamond` из группы `diamond` и раздаёт
  (`hud.bind_diamond`, `level.bind_diamond`), `player.carry.bind_diamond`. `LevelRoot` —
  `place_at`, `reset_to_start`, `restore_full`, `is_carried_by`; `SectionRoot` — `set_armed`,
  `get_consequence`, сигнал `tripped`; `PlayerCarry` — `request_*`; `PathMover` двигает
  `LaserBeam` подвижного луча.
- **Выходы.** Сигналы `Diamond` (HUD, `LevelRoot`, `PlayerCarry`), `LaserBeam.tripped` /
  `calmed` (`SectionRoot`, `LaserAudio`), `DurabilityComponent` (`TrainingCrate`,
  `DurabilityLook`, `DurabilityAudio`).
- **Не знает.** Пропы не знают секций, уровня, HUD, текстов и того, какое последствие
  выберет `SectionRoot`; `TrainingCrate` не знает алмаза, а `LaserAudio` ничего не решает
  в игре.

## Границы и слабые места

- Границы общих классов заданы утиным контрактом, а не базовым классом: у препятствия —
  таблица в `docs/tech/obstacles.md` §1 (`tests/integration/test_obstacle_contract.gd`),
  у модели крена — `tests/integration/test_coop_carry_contract.gd`. Новый класс обязан
  проходить тот же тест, компилятор этого не проверит.
- Данные зависят от логики: `LaserConfig.consequence` типизирован как
  `Obstacle.Consequence`, хотя слой данных по `ARCHITECTURE.md` не зависит ни от чего.
- `TrainingCrate`: `_look` объявлен и нигде не используется (вид ведёт `DurabilityLook` сам);
  при разрушении меняется только `collision_layer`, маска 4 остаётся; `restored` приходит от
  `DurabilityComponent` лишь если ящик был сломан, а штатный возврат — пересоздание `Content`.
- Подробности и остальные слабые места — в README подмодулей.
