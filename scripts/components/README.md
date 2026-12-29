# Компоненты — `scripts/components/`

Общие компоненты, которые добавляются дочерними узлами к разным сущностям и не знают, к какой
именно. Здесь живут прочность, движение по пути и часы секции; компоненты конкретного
персонажа (движение, камера, несение) лежат в `scripts/player/`.

## Подмодули

| Папка | Компонент (узел) | Логика | Данные | Кого обслуживает |
|---|---|---|---|---|
| `durability/` | `DurabilityComponent` (`Node`); вид — `DurabilityLook`, звук — `DurabilityAudio` | `Durability` (`RefCounted`) | `DurabilityConfig`, `DurabilityLookConfig`, `DurabilityAudioConfig` | `Diamond`, `TrainingCrate` |
| `motion/` | `PathMover` (`Node`); вид — `PathRails` | `PathMotion` (`RefCounted`) | `PathMoverConfig` | `MovingLaser` (луч), позже платформы и охрана |
| `clock/` | — (владелец — `SectionRoot`) | `SectionClock` (`RefCounted`) | — | `SectionRoot`, `PathMover` |

## Правило: компонент не знает конкретную сущность

Компонент добавляется ребёнком к любому подходящему узлу и не содержит веток «если это алмаз»
или «если это луч». `DurabilityComponent` не знает, кто и чем бьёт: владелец объекта переводит
физику в `apply_impact(impact_speed)`. `PathMover` не знает, что двигает: он получает `target`
и `travel`. `SectionClock` не знает ни сцены, ни уровня: время ему передают параметром или
событием. Связывание — через `@export`, `bind_*` или группу (`path_movers`), а не через
жёсткие пути к чужим сценам.

## Три слоя (кратко)

- **Данные** — `*Config` (`Resource`) и `.tres` в `data/`: числа баланса, правятся в инспекторе.
- **Логика** — `RefCounted` без узлов, сети и `Input`: правила, которые можно проверить
  юнит-тестом. В модуле это `Durability`, `PathMotion`, `SectionClock`.
- **Узлы** — тонкие адаптеры (`Node`, `Node3D`): читают сцену и сеть, вызывают логику,
  показывают и озвучивают результат. В модуле это `DurabilityComponent`, `DurabilityLook`,
  `DurabilityAudio`, `PathMover`, `PathRails`.

Если решение можно принять без сцены, оно живёт в логике; узел только переводит «мир Godot»
в вызовы логики и обратно.

## Кто использует

- `Diamond` (`scenes/props/diamond.tscn`) держит `Durability` и переиспускает сигналы
  компонента своим подписчикам (`Hud`, `LevelRoot`).
- `TrainingCrate` (`scenes/props/training_crate.tscn`) держит `Durability`,
  `DurabilityLook` и `DurabilityAudio`; по `destroyed`/`restored` прячет меш и снимает коллизию.
- `MovingLaser` (`scenes/props/moving_laser_beam.tscn`) — `LaserBeam` + `PathMover` +
  `PathRails`.
- `SectionRoot` владеет `SectionClock`, раздаёт его `PathMover`-ам группы `path_movers` и
  принимает команды старта/паузы/сброса от `LevelRoot`.
- `LevelRoot` двигает часы событиями уровня и передаёт подключившемуся снимок
  `clocks: {section_id: elapsed}`.

## Сеть и события

Прочность — дискретное состояние хоста: `DurabilityComponent` меняет его RPC
(`authority`, `call_local`, `reliable`), который передаёт только урон; все пиры, включая хоста,
применяют урон через `Durability.apply_damage()` — единый путь перехода, сигналы испускаются на
всех пирах. Движение по пути —
непрерывное, но синхронизатор не нужен: положение считается из общего времени секции, а время
двигают только события уровня. Вид и звук — локальные подписчики, их состояние по сети не ходит.

## Границы

- Компоненты не читают ввод и не управляют персонажем — это `scripts/player/`.
- Компонент не ищет сущности по путям через полдерева: зависимости приходят через `@export`
  или `bind_*`.
- Общего базового класса компонентов нет: контракт — набор методов и сигналов, проверяемый
  тестом (`docs/tech/components.md` §1).
