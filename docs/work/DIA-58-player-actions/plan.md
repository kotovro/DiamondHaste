# DIA-58 — Действия персонажа: технический план

Статус: **утверждён (H2 2026-11-29)** — план и решения T-47…T-50 приняты.
Автор: lead (без ролей команды — решение владельца 2026-11-27)
Карточка: `card.md` (утверждена 2026-11-29, H1: 01 = C, 02 = B, 04 = C; 03 вынесен в DIA-60)
Техзадание: `docs/tech/components.md` §1 (контракты), §2 (каталог), §7 (событийный снимок),
§10 (действия — новое); `docs/tech/game-flow.md` §3 (тревога блокирует управление, T-20);
`ARCHITECTURE.md` («Композиция», «События, а не опрос», «Сеть»).

## Решение в двух абзацах

Действия персонажа получают **одну локальную машину**: `ActionState` (`RefCounted`, без
узлов, сети и `Input`) знает, какое действие сейчас идёт, сколько ему осталось, и почему
оно сорвалось; `PlayerActions` (`Node`, ребёнок `Player`) переводит ввод и состояние мира
в вызовы этой машины и по завершении зовёт **существующие** действия `PlayerCarry`
(`pick_up`/`put_down` → `Diamond.request_*`). Тайминг и отмена — локальные, как решил
владелец (02 = B: «отмена — локальное решение машины игрока, хост ничего не получает»),
**новых RPC нет**: `request_put_down` уходит в конце укладки, `request_pick_up` — сразу
(длительность «взять» = 0), хост проверяет запрос теми же правилами, что и сегодня.
Поэтому DIA-58 не меняет сетевой контракт DIA-50/DIA-12 и безопасно встаёт в стек.

Презентацию делают **наблюдатели**: `PlayerAnimator` (`Node` на `Body/Pose`) наклоняет
капсулу по сигналам машины, HUD показывает подсказку «кладёшь…». Оба читают один и тот же
типизированный снимок `ActionSnapshot` (T-31, T-47), поэтому новая презентация (настоящая
анимация, звук) добавляется подписчиком, а не веткой в компоненте. Машина действий не знает
про алмаз: она знает идентификаторы действий, длительности и правила отмены из
`ActionConfig`, а «что значит действие» остаётся в `PlayerCarry` — так DIA-59 (перевод всех
действий на `ActionState`) и DIA-60 (прицел броска) расширяют таблицу действий, не ломая
правила.

## Что утверждается (H2)

1. **Новый компонент** `PlayerActions` (`Node`) и логика `ActionState` (`RefCounted`) +
   `ActionSnapshot` (снимок) — по правилу «интерфейс = таблица + контрактный тест» (T-31).
2. **Новый конфиг** `ActionConfig` → `data/action_config.tres`: длительности и правила
   отмены; числа подбираются без правок кода.
3. **Новая презентация:** `PlayerAnimator` (поза-заглушка) и подсказка HUD с ключами
   локализации; `Hud.bind_actions(source)` по контракту снимка.
4. **Изменение `PlayerCarry`:** ввод E/M с алмазом идёт через `ActionState`; при занятом
   действии другие действия не стартуют (К2).
5. **Новых RPC, действий ввода, реплицируемых полей и автозагрузок нет.** Существующие
   `request_pick_up`/`request_put_down` не меняются.
6. **Журнал:** T-47…T-50 («предложено»), `components.md` §2 и §10.

Если владелец захочет позже возвращать вес и «взять» — это одно число в конфиге
(`pick_up_seconds`), а не новый режим.

## Слои

| Слой | Класс / файл | Ответственность |
|---|---|---|
| Данные | `ActionConfig` (`scripts/player/action_config.gd`) → `data/action_config.tres` | длительности, отмена, блокировка других действий |
| Логика | `ActionState` (`scripts/player/action_state.gd`, `RefCounted`) | какое действие идёт, остаток времени, отмена, приоритет; без узлов, сети, `Input` |
| Логика | `ActionSnapshot` (`scripts/player/action_snapshot.gd`, `RefCounted`) | типизированный снимок для наблюдателей (id, активно, прогресс, причина) |
| Узлы | `PlayerActions` (`scripts/player/player_actions.gd`, `Node`) | ввод и мир → машина; по завершении → действие `PlayerCarry`; сигнал снимка |
| Узлы | `PlayerAnimator` (`scripts/player/player_animator.gd`, `Node` на `Body/Pose`) | поза-заглушка по снимку; заменяется настоящей анимацией без правок логики |
| Узлы | `PlayerCarry` (правка) | гейт ввода: занято — не стартовать; вызовы `request_*` остаются здесь |
| Узлы | `Hud` (правка) | подсказка «кладёшь…» из снимка, ключи `ru.po` |

## Контракты

### Поля конфига `ActionConfig`

| Поле | Тип | Единицы | Заглушка | Смысл |
|---|---|---|---|---|
| `pick_up_seconds` | float | с | `0.0` | длительность «взять» (решение 01 = C) |
| `put_down_seconds` | float | с | `0.45` | длительность «положить» |
| `cancel_on_move` | bool | — | `true` | движение срывает действие (решение 02 = B) |
| `cancel_on_jump` | bool | — | `true` | прыжок срывает действие |
| `cancel_on_controls_locked` | bool | — | `true` | тревога секции срывает действие (T-20) |
| `cancel_on_lost_item` | bool | — | `true` | потерял алмаз — действие сорвано |
| `block_other_actions` | bool | — | `true` | пока действие идёт, другие не стартуют (К2) |

`move_speed_multiplier` убран из конфига как мёртвое поле (DIA-83): его не читал ни один
скрипт, движение и так срывает действие (H2, решение 02 = B).

### Методы логики `ActionState`

- `func _init(source: ActionConfig) -> void`
- `func start(action_id: StringName) -> bool` — `false`, если уже занято (или id неизвестен)
- `func update(delta: float) -> void` — тик; по истечении длительности — `finished`
- `func cancel(reason: int) -> bool` — `false`, если нечего отменять
- `func is_busy() -> bool`; `func current() -> StringName`; `func progress() -> float` (0…1)
- `func snapshot() -> ActionSnapshot` — для начального состояния наблюдателей
- сигналы: `started(action_id: StringName)`, `finished(action_id: StringName)`,
  `cancelled(action_id: StringName, reason: int)`
- `enum CancelReason { MOVE, JUMP, LOCKED, LOST_ITEM, RESET }`

Машина не знает, что такое «алмаз»: длительности и отменяемость приходят из таблицы
`{ &"pick_up": seconds, &"put_down": seconds }`, собранной по конфигу в `_init`.

### Снимок `ActionSnapshot`

`action_id`, `active`, `progress` (0…1), `cancel_reason` (последний, или `-1`).
`static func of(action_id: StringName, active: bool, progress: float) -> ActionSnapshot`.

### Контракт источника снимка (T-31, как у `CarryStatus` в DIA-56)

Любой источник, на который подписывается HUD/аниматор: сигнал `action_changed(snapshot:
ActionSnapshot)` и метод `snapshot() -> ActionSnapshot`. Сейчас источник — `PlayerActions`;
в DIA-59 им станет общий компонент действий, интерфейс не меняется.

### Сигналы `PlayerActions` (на машине владельца персонажа)

- `action_changed(snapshot: ActionSnapshot)` — старт, завершение, отмена;
- `action_finished(action_id: StringName)` — удобная точка для «эффект в конце»;
- `action_cancelled(action_id: StringName, reason: int)`.

Сигналы не сетевые: действие идёт локально, у напарника своя машина для своего персонажа.
Вид у напарника — из события алмаза (`carrier_changed`), как сейчас.

### RPC

Новых нет. Существующие и когда вызываются:

| Метод | Кто вызывает | На ком | Надёжность | Что проверяет хост |
|---|---|---|---|---|
| `Diamond.request_pick_up()` | `PlayerCarry` по `finished(pick_up)` | хост | reliable | персонаж, расстояние (как сейчас) |
| `Diamond.request_put_down()` | `PlayerCarry` по `finished(put_down)` | хост | reliable | носильщик (как сейчас) |

Отмена: хост не получает ничего (решение 02 = B). Если хост откажет в конце (успел
отойти, алмаз уже забрали), отказ молчаливый — как сейчас.

### Кто чем управляет

| Состояние | Владелец | Как доходит |
|---|---|---|
| Какое действие идёт и сколько осталось | машина игрока (его персонаж) | локально; напарнику не нужно |
| Поза и подсказка | каждая машина сама | снимок `ActionSnapshot` |
| Кто несёт алмаз | хост (T-05) | события `Diamond` (не меняется) |

## Порядок ввода и отмены

1. `PlayerActions._unhandled_input` видит `interact`/`pass_diamond`/`throw_diamond`
   (сейчас они читаются в `PlayerCarry`; в этой фиче ввод остаётся в `PlayerCarry`, который
   спрашивает `actions.is_busy()` и зовёт `actions.start(&"put_down")` вместо прямого
   `request_put_down`). Раскладка не меняется.
2. `ActionState.start()` смотрит таблицу и блокировку; если принято — `started` и снимок.
3. `PlayerActions._physics_process` (только у владельца): если действие активно —
   `cancel` по первым сработавшим правилам (`cancel_on_move` — любое из `move_*`
   нажато, `cancel_on_jump`, `cancel_on_controls_locked`, `cancel_on_lost_item`), иначе
   `update(delta)`.
4. `finished` → `PlayerCarry` зовёт соответствующий `request_*` (маппинг id → метод живёт
   в одном месте, `PlayerCarry._apply_action()`).
5. Если действие сорвано — эффекта нет, поза и подсказка возвращаются, хост не уведомлён.

## Звук (для звукового дизайнера)

| Сигнал | Звук | Шина | 2D/3D | Кто слышит | Параметры в конфиге |
|---|---|---|---|---|---|
| `PlayerActions.started(put_down)` | шорох укладки (заглушка) | SFX | 3D, у персонажа | оба | громкость, дальность |
| `PlayerActions.finished(put_down)` | стук алмаза о пол | SFX | 3D, у алмаза | оба | то же |
| `PlayerActions.action_cancelled` | **тишина** | — | — | — | намеренно: отмена без эффекта |

Звук — только подписчик; по сети не передаётся. Файлы и строки `assets/LICENSES.md` — в
DIA-42, здесь только точки подписки.

## Файлы

Создать:
- `scripts/player/action_config.gd`, `data/action_config.tres`
- `scripts/player/action_state.gd`, `scripts/player/action_snapshot.gd`
- `scripts/player/player_actions.gd`, `scripts/player/player_animator.gd`
- `.uid` к новым скриптам (сгенерирует `tools\run_tests.cmd`)

Изменить:
- `scenes/player/player.tscn` — узел `Actions` (`PlayerActions`) с конфигом, `PlayerAnimator`
  на `Body/Pose`
- `scripts/player/player_carry.gd` — гейт ввода и вызовы через `ActionState`
- `scripts/ui/hud.gd`, `scripts/ui/hud_formatter.gd`, `scenes/main.tscn` — подсказка
  действия и `bind_actions`
- `locale/ru.po` — ключи `hud.action.putting_down` (и, если нужно, `hud.action.picking_up`)
- `docs/tech/components.md` §2, §10; `docs/tech/00-index.md` — T-47…T-50; `CHANGELOG.md`

Не трогать:
- `DESIGN.md`, `scripts/diamond/*`, `scripts/net/*`, `scripts/level/*`, `scripts/obstacles/*`
- `project.godot` (новых действий ввода нет)
- `DiamondConfig`, `CarryConfig` (числа переноса не меняются)

## Тесты (для тест-инженера)

Юнит:
- `tests/unit/test_action_state.gd`:
  старт при свободной машине и отказ при занятой (К2); длительность по конфигу;
  `update` копит время и испускает `finished` ровно раз; `pick_up_seconds = 0` —
  завершение в том же кадре; отмена по каждому правилу (`MOVE`, `JUMP`, `LOCKED`,
  `LOST_ITEM`) с причиной в снимке; отмена при `cancel_on_move = false` не срабатывает;
  `progress()` 0…1; `reset()`/`cancel` при простое — `false`; после отмены можно начать
  снова.
- `tests/unit/test_action_config.gd` (контент `data/action_config.tres`):
  `put_down_seconds = 0.45`, `pick_up_seconds = 0.0`, все `cancel_*` включены — по числам
  карточки. `move_speed_multiplier` убран из конфига и теста как мёртвое поле (DIA-83).

Интеграционные:
- `tests/integration/test_player_actions.gd` (сцена персонажа, локальный пир — хост, как в
  существующих тестах): E у лёжащего алмаза берёт мгновенно (К1); E с алмазом начинает
  «положить» и через 0,45 с алмаз на полу перед персонажем (К3); пока идёт «положить»,
  второе E и Q не стартуют (К2); нажатие `move_*`/`jump` до конца срывает действие, алмаз
  остаётся в руках и хост не получает запроса (К4); передача и бросок работают как раньше
  (К5); тревога (`set_controls_locked(true)`) срывает «положить».
- `tests/integration/test_player_animator.gd`: поза наклоняется по `started(put_down)`,
  возвращается по `finished` и по `cancelled`; при неизвестном действии поза не меняется.
- `tests/integration/test_hud_action_hint.gd`: подсказка «кладёшь…» появляется по снимку и
  исчезает по завершении/отмене; при `pick_up` (0 с) подсказка не мелькает.
- `tests/integration/test_localization.gd` — новые ключи на месте (существующий контент-тест).
- Прежние `test_diamond_carry.gd`, `test_player_movement.gd`, `test_status_events.gd`,
  `test_coop_carry.gd` остаются зелёными (К5, регресс).

Критерии карточки → тесты:
К1 → `test_player_actions::test_pick_up_is_instant`; К2 → `test_action_state::test_busy_*`,
`test_player_actions::test_other_actions_blocked`; К3 → `test_player_actions::test_put_down_*`;
К4 → `test_action_state::test_cancel_*`, `test_player_actions::test_move_cancels_put_down`;
К5 → `test_diamond_carry`, `test_player_actions::test_pass_and_throw_unchanged`;
К6–К8 → H3 (два окна, 150 мс, `tools\run_local_coop.cmd 150`).

## Задачи для трекера

| Подзадача | Роль | Готово, когда |
|---|---|---|
| 1. `ActionConfig` + `ActionState` + `ActionSnapshot` | тест-инженер → программист | `test_action_state`, `test_action_config` зелёные |
| 2. `PlayerActions`, ввод через машину, отмена | тест-инженер → программист | `test_player_actions` зелёный (К1–К5) |
| 3. Аниматор-заглушка и HUD-подсказка | программист; тест-инженер | `test_player_animator`, `test_hud_action_hint` зелёные |
| 4. Перевод на `ActionState` всех действий (передача, бросок, взяться вдвоём) | программист | DIA-59 — отдельная задача, не входит в DIA-58 |

## Риски и как узнаем рано

- **Локальный таймер против решения хоста.** Игрок «положил» у себя, хост отказал (успел
  отойти, алмаз забрали, тревога) — поза сыграна, эффекта нет. Рано: `test_player_actions`
  с отказом хоста; на H3 — ощущение «фальстарта». Средство при жалобе: проверка расстояния
  до старта (локальная) или подтверждение от хоста (новый RPC — потребует H2).
- **Залипание на 150 мс.** Отмена по движению должна срабатывать в первом кадре после
  нажатия. Рано: `test_action_state::test_cancel_on_first_frame`, прогон 150 мс (К6).
- **Двойной владелец ввода.** Пока `PlayerCarry` читает E/Q/F, а `PlayerActions` — гейт,
  легко получить две обработки одного нажатия. Рано: `test_player_actions` «одно нажатие —
  один старт»; средство — ввод действий остаётся в одном месте (`PlayerCarry`), машина
  только решает «можно ли».
- **Совместимость с DIA-50.** «Взяться вдвоём» — мгновенное действие вне машины; при
  занятом «положить» E не должно подхватывать в пару. Рано: тест «занято — `join_carry`
  не стартует».
- **Ключи локализации.** Новые ключи только в `ru.po`, иначе контент-тест красный; в
  штатном коде — без строк на русском (T-39).
- **Поза поверх камеры/вида.** `PlayerAnimator` крутит `Body/Pose`, не `Body` (поворот тела
  реплицируется), иначе у напарника «дёргается» поворот. Рано: тест «поза не трогает
  `Body.rotation`».

## Изменения техзадания

- `docs/tech/components.md` §2 — строка «Действия персонажа» в каталоге; §10 — раздел
  «Действия персонажа (DIA-58)» со ссылкой на этот план.
- `docs/tech/00-index.md` — записи T-47…T-50 («предложено»):
  - T-47 — действия: `ActionState` (RefCounted) + `PlayerActions`, тайминг и отмена
    локально, эффект — существующими `request_*`; новых RPC нет;
  - T-48 — презентация действием не управляет: `PlayerAnimator` и HUD читают снимок
    `ActionSnapshot`, контракт T-31;
  - T-49 — `ActionConfig` + `data/action_config.tres`: длительности и правила отмены —
    числа в конфиге;
  - T-50 — «взять» 0 с, «положить» 0,45 с; отмена движением/прыжком/тревогой/потерей
    алмаза без уведомления хоста (H1 01 = C, 02 = B).
- `ARCHITECTURE.md` не правится: новые сигналы укладываются в «события в прошедшем
  времени», «состояние для нескольких потребителей — снимком».
