# Прочность — `scripts/components/durability/`

Модуль даёт объекту запас прочности, стадии износа и события удара, разрушения и
восстановления. Граница: компонент не знает, алмаз это или ящик и кто наносит удар; владелец
объекта переводит физику в `apply_impact()`, а вид и звук — отдельные соседние подписчики.

## Файлы

| Файл | Класс и слой | Роль |
|---|---|---|
| `durability.gd` | `Durability` — логика (`RefCounted`) | Правила урона, стадии, сигналы; без узлов и сети |
| `durability_config.gd` | `DurabilityConfig` — данные (`Resource`) | Числа прочности для `.tres` |
| `durability_component.gd` | `DurabilityComponent` — узел (`Node`) | Адаптер: владеет `Durability`, RPC хоста, сигналы |
| `durability_look.gd` | `DurabilityLook` — узел (`Node`) | Красит меш по стадии через `material_override` |
| `durability_look_config.gd` | `DurabilityLookConfig` — данные (`Resource`) | Цвета стадий |
| `durability_audio.gd` | `DurabilityAudio` — узел (`Node3D`) | Треск по стадиям и звук разрушения |
| `durability_audio_config.gd` | `DurabilityAudioConfig` — данные (`Resource`) | Громкости, дистанция, высота треска |

## Классы и API

### `Durability` — `durability.gd`
- Роль: чистая логика запаса; исполняется на хосте, стадии считаются одинаково у всех.
- API: `enum Stage { INTACT, DAMAGED, CRITICAL, BROKEN }`; сигналы `changed(current, maximum)`,
  `stage_changed(stage, previous)`, `damaged(amount, current, maximum)`, `broken`; поля `maximum`,
  `current` (только чтение; меняется методами), `min_impact_speed`, `damage_per_speed`,
  `stage_thresholds`; `from_config()`/`from_durability_config()`; `damage_for_impact(speed)`;
  `apply_damage(amount) -> float` — единственный путь урона (нечисловой/отрицательный/нулевой
  или после `broken` → 0 без сигналов, урон клампится остатком, порядок событий
  `changed → stage_changed → damaged → broken`, возвращает фактический урон);
  `apply_impact(speed)` = `apply_damage(damage_for_impact(speed))`; `destroy()`, `reset()`,
  `restore()`, `set_current(value)` (догон полного состояния: только `changed`, без стадии/урона);
  `ratio()`, `is_broken()`, `stage()`, `static stage_for(ratio, thresholds)`.
- Зависит от: `DurabilityConfig`.
- Используется: `DurabilityComponent`, `tests/unit/test_durability.gd`.

### `DurabilityConfig` — `durability_config.gd`
- Роль: числа баланса, одинаковые для любой сущности.
- API: `@export max_durability := 100.0`, `min_impact_speed := 3.5`, `damage_per_speed := 8.0`,
  `stage_thresholds := PackedFloat32Array([0.667, 0.333])`.
- Зависит от: ничего.
- Используется: `data/diamond_durability.tres` (100/3,5/8,0), `data/training_crate_durability.tres`
  (60/3,5/8,0), `DurabilityComponent.config`, `Durability.from_config`.

### `DurabilityComponent` — `durability_component.gd`
- Роль: узел-адаптер; хранит `Durability`, принимает решения хоста и рассылает их RPC.
- API: `@export config: DurabilityConfig`, `bind_authority(value: Authority)`; внутренний
  `_rules: Durability` снаружи не отдаётся; сигналы `damaged(amount, current, maximum)`,
  `durability_changed(current, maximum)`, `stage_changed(stage, previous)`, `destroyed`,
  `restored`, `full_state_applied`; `static of(node)`; чтение `current()`, `maximum()`,
  `ratio()`, `stage()`, `is_broken()`; хост `apply_impact(speed)`, `destroy()`, `restore()`;
  догон `apply_full_state(current)`, `set_current_remote(value)`; RPC
  `_apply_durability(damage: float)`, `_apply_destroy()`, `_apply_restore()` — `authority`,
  `call_local`, `reliable`.
- Единый переход: хост в `apply_impact()` считает урон и шлёт только его RPC, не меняя состояние
  до вызова; на всех пирах, включая хоста, `_apply_durability()` вызывает
  `_rules.apply_damage(damage)` — сигналы компонента `durability_changed → stage_changed → damaged
  → destroyed` приходят из одного перехода без ручных записей и дублей. `apply_full_state()`
  идёт через `_rules.set_current()` и испускает только `durability_changed` (без `damaged`,
  `stage_changed`, `destroyed`; `full_state_applied` по-прежнему не испускается).
- Зависит от: `Durability`, `DurabilityConfig`, `Authority` (`scripts/net/authority.gd`; по умолчанию
  реальный `Authority.new()`, подмена — `bind_authority` до `add_child`).
- Используется: `Diamond` (`$Durability`), `TrainingCrate` (`$Durability`), `DurabilityLook`,
  `DurabilityAudio`, `tests/integration/test_durability_contract.gd`.

### `DurabilityLook` — `durability_look.gd`
- Роль: видимая стадия без декалей (Compatibility): меняет `albedo_color` меша.
- API: `@export config: DurabilityLookConfig`, `@export_node_path("MeshInstance3D") mesh_path`;
  берёт `DurabilityComponent.of(get_parent())` и первый `MeshInstance3D` владельца, слушает
  `stage_changed`/`full_state_applied`, начальное состояние применяет сразу.
- Зависит от: `DurabilityComponent`, `DurabilityLookConfig`, `MeshInstance3D`.
- Используется: `scenes/props/training_crate.tscn`, `tests/integration/test_durability_look.gd`,
  `test_training_crate.gd`.

### `DurabilityLookConfig` — `durability_look_config.gd`
- Роль: цвета стадий.
- API: `@export stage_colors: PackedColorArray` — `[INTACT, DAMAGED, CRITICAL, BROKEN]`; `color_for(stage) -> Color` с зажимом индекса.
- Зависит от: ничего; используется: `DurabilityLook`; отдельного `.tres` нет, по умолчанию создаётся в узле.

### `DurabilityAudio` — `durability_audio.gd`
- Роль: локальный звук прочности; по сети не передаётся.
- API: `@export config: DurabilityAudioConfig`; дочерние `$Damaged`, `$Destroyed`
  (`AudioStreamPlayer3D`); по `stage_changed` (кроме `BROKEN`) ставит `pitch_for(stage)` и играет
  треск, по `destroyed` — разрушение; громкости и `max_distance` из конфига.
- Зависит от: `DurabilityComponent`, `DurabilityAudioConfig`, имён детей `Damaged`/`Destroyed`.
- Используется: `scenes/props/training_crate.tscn`.

### `DurabilityAudioConfig` — `durability_audio_config.gd`
- Роль: настройки звука; сами потоки лежат на плеерах сцены.
- API: `@export damaged_volume_db := 0.0`, `destroyed_volume_db := 0.0`, `max_distance := 30.0`, `pitch_by_stage := PackedFloat32Array([1.0, 1.0, 0.7])`; `pitch_for(stage) -> float`.
- Зависит от: ничего; используется: `DurabilityAudio`, конфиг — `data/durability_audio_config.tres`.

## Связи

Входы: сцена кладёт `DurabilityComponent` ребёнком сущности и задаёт `config` через `@export`;
`DurabilityLook`/`DurabilityAudio` находят компонент через `of(get_parent())`; `Diamond` зовёт
`apply_impact()`, `destroy()`, `restore()`, `apply_full_state()`; `TrainingCrate` подписан на
`destroyed` и `restored`.

Выходы: сигналы компонента — для HUD, `Diamond` (переиспускает `damaged`, `durability_changed`,
`destroyed`), `TrainingCrate`, вида и звука; RPC идут от хоста всем пирам.

Чего не знает: кто и чем бьёт, какая это сущность, где находится HUD; не читает ввод и физику.

## Границы и слабые места

- Живой `Durability` снаружи компонента не отдаётся: `_rules` — внутреннее поле, состояние
  меняется только узким API компонента и его RPC; поле `current` в логике тоже только для чтения.
  `Diamond.durability` удалён, у `Diamond` остались `durability_value`, `max_durability()` и
  публичный `durability_component`.
- `full_state_applied` объявлен, но нигде не испускается: подписка `DurabilityLook` на него мертва.
- `DurabilityComponent.apply_full_state()` при догоне не испускает `stage_changed`/`destroyed`:
  вид и звук на подключившемся могут отставать от фактической стадии (известный долг, не в этой задаче).
- Дубли API: `from_config()`/`from_durability_config()` — один и тот же конструктор под двумя
  именами (оставлен ради теста и старых вызовов).
- `DurabilityLook` при чужом `material_override` создаёт новый `StandardMaterial3D` и теряет
  исходный материал; `DurabilityAudio` жёстко зависит от имён детей.
