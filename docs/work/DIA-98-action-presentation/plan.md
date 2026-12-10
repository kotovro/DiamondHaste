# DIA-98 — Презентация действий по сети: технический план

Статус: **утверждён (H2 2026-12-10)**. Слова владельца: «да, всё так; источником истины будет
`.tres` файл». Решения `decision-01…03.md` — **A / A / A**: прицел вливается в общий канал
(T-56 в части канала меняет T-61), поза живёт ровно столько, сколько действие, отдельной
страховки от залипшей позы нет. Реестр `data/action_presentation_config.tres` — единственный
источник истины по презентации.
Автор: architect
Карточка: **не заведена.** Вход — формулировка владельца в задаче DIA-98 (дефект «поза
„кладёт“ у хоста не видна клиенту» + запрет точечного RPC на `put_down`). Приёмочные
требования П1…П6 взяты из неё дословно и перечислены ниже; если геймдизайнер заведёт
`card.md` с другими критериями — план пересматривается до шага 3.
Техзадание: `docs/tech/components.md` §1 (контракты, T-31), §2 (каталог), §10 (действия,
T-47…T-50), §12 (прицел, T-52…T-58); `docs/tech/game-flow.md` §4 (RPC), §6 (что догоняет
подключившегося, T-34); журнал `docs/tech/00-index.md` T-04, T-07, T-08, T-19, T-34,
T-47…T-50, T-52…T-61.
Правила: `ARCHITECTURE.md` «Три слоя», «Композиция», «События, а не опрос», «Сеть», «Данные»,
«Тесты».

## Приёмочные требования (из задачи владельца)

| № | Требование |
|---|---|
| П1 | Поза «кладёт» (и любая будущая анимация действия) видна напарнику — у хоста и у клиента одинаково |
| П2 | Один общий канал: новый RPC на каждый случай не заводится |
| П3 | Новая анимация = запись в данных + клип в библиотеке, **ноль правок кода** |
| П4 | Неизвестный `action_id` игнорируется (совместимость версий) |
| П5 | Непрерывное (локомоушен, поза несения) в канал не входит: синхронизатор — только положение (T-07) |
| П6 | Владелец видит то же, что напарник: один источник, ветки «владелец/напарник» в аниматоре нет |

## Что сломано (дефект)

`PlayerAnimator` читает снимок `ActionSnapshot`, а он существует только на машине владельца:
машина действий (`ActionState`) у чужого персонажа не тикает (`PlayerActions.set_physics_process`
включается только у владельца). Поэтому поза укладки у напарника не появляется вовсе. По сети
для персонажа идут только `position`, `Body:rotation`, `velocity` (синхронизатор) и `aiming`
(RPC `_apply_aim`, T-56 — единственное исключение, сделанное точечно под прицел).

**Точечный RPC на `put_down` владелец отклонил.** Причина отклонения — архитектурная: при таком
решении каждое новое действие требует нового RPC, нового поля в `Player`, новой ветки в
аниматоре и нового теста. Чинится не случай, а отсутствующий слой: у действий нет общего
канала презентации и нет данных, описывающих, как действие показывать.

## Решение в двух абзацах

Вводится **один канал презентации действий** — пара `action_id: StringName` + `active: bool`,
которой владеет **владелец персонажа** (авторитет узла `Player`, T-04) и которая меняется
**событием на смене**, а не опросом (T-08): `Player` получает
`@rpc("authority", "call_local", "reliable") _apply_action_presentation(action_id, active)` и
снимок `ActionPresentation` с контрактом T-31 (сигнал `presentation_changed` + метод
`presentation()`). Машина действий остаётся там же, где была (T-47): она по-прежнему решает
«какое действие идёт» локально, но теперь сообщает об этом не только своему снимку
`ActionSnapshot`, а общему каналу — по сигналам `action_started/finished/cancelled`. Канал
однозначный: одновременно активно не больше одного действия (это уже гарантирует
`ActionState`), поэтому приоритетов и очередей внутри канала нет, а повтор того же события
ничего не перезапускает. Наблюдатели — `PlayerAnimator` (поза/клип) и позже `ActionAudio`
(DIA-42) — читают **один и тот же снимок** на всех машинах, поэтому ветки
«владелец/напарник» в аниматоре не остаётся, а `is_aiming()` превращается в производный
запрос от того же снимка.

Как показывать действие, решают **данные**: `ActionPresentationConfig` (`data/…tres`) +
записи `ActionPresentationRecord` (`action_id`, `clip`, `kind` = `one_shot`/`hold`, тайминги
входа/выхода, поза из `ActionPoseOffset`). Новая анимация существующего действия — это запись
в `.tres` и клип в библиотеке; код не меняется. Нет записи — нет презентации: это же правило
покрывает неизвестный `action_id` от сборки другой версии (П4). Числа поз-заглушек из
`ActionPoseConfig` (DIA-83) переезжают в записи **без изменения значений** и
`ActionPoseConfig` растворяется в реестре — иначе получаются две параллельные таблицы поз.

## Что утверждается (H2) — чеклист

**Утверждено владельцем 2026-12-10 (H2):** «да, всё так; источником истины будет `.tres`
файл». Все пункты ниже — в силе; решения `decision-01/02/03` = **A / A / A**.

**При 01 = A T-56 в части канала заменяется:** T-61 «меняет канал T-56» — `_apply_aim` и поле
`Player.aiming` из кода удаляются, прицел ездит тем же каналом
`_apply_action_presentation(&"throw", active)`. Само решение T-56 («напарник видит позу
прицела») действует.

1. **Новый RPC** `Player._apply_action_presentation(action_id: StringName, active: bool)` —
   `authority`, `call_local`, `reliable`; владелец — владелец персонажа (T-04). Становится
   единственным каналом презентации действий; заменяет `Player._apply_aim` (T-56, канал T-61).
2. **Смена владельца признака презентации.** Сейчас поза читается из локального
   `ActionSnapshot` (T-48: «презентация действием не управляет», но и не реплицируется).
   Становится: источник презентации на **каждой** машине — снимок `ActionPresentation` у
   `Player`, порождённый владельцем персонажа. `ActionSnapshot` остаётся снимком машины и
   остаётся у HUD (локальный текст, сети не касается).
3. **Формат данных.** Новый реестр `ActionPresentationConfig` + `ActionPresentationRecord` +
   `ActionPoseOffset` (`data/action_presentation_config.tres`) — единственный источник истины по
   презентации; `ActionPoseConfig` и `data/action_pose_config.tres` заменяются записями с теми
   же числами (`test_action_pose_config.gd` → `test_action_presentation_config.gd`).
4. **Миграция T-56** (решение 01 = A): `_apply_aim` и `Player.aiming` уходят,
   `Player.is_aiming()` остаётся запросом, но считается из `presentation()`. Потребители
   (`PlayerMovement`, `PlayerAim`, `PlayerAnimator`) правок не требуют.
5. **Журнал:** T-59…T-61 — «принято» (H2 DIA-98 2026-12-10).
6. **Чего НЕТ:** `project.godot` не меняется (новых действий ввода, слоёв, автозагрузок нет);
   автозагрузок нет; `scenes/player/player.tscn` — только `presentation_config` у `Animator`;
   `SceneReplicationConfig` персонажа не меняется (признак дискретный — событие, T-07);
   сохранения не затрагиваются; `DESIGN.md` не правится.

**Примечание после H2.** Вариант B (прицел отдельным событием) отклонён, поэтому ветки «если
владелец ответит B» ниже по тексту (п. 1, раздел «Прицел», «Что остаётся спорным») не действуют
и оставлены как история решения; варианты 02 = B/C и 03 = B/C тоже не выбраны — строгий показ
по состоянию и отсутствие страховки от залипания.

## Слои

| Слой | Класс / файл | Ответственность |
|---|---|---|
| Данные | `ActionPresentationConfig` (`scripts/player/action_presentation_config.gd`) → `data/action_presentation_config.tres` | реестр записей + тайминги по умолчанию; ответ на «как показывать действие» |
| Данные | `ActionPresentationRecord` (`action_presentation_record.gd`, `Resource`) | одна запись: `action_id`, `clip`, `kind` (`ONE_SHOT`/`HOLD`), `enter/exit`, поза, `crouch_depth`/`lean_degrees`; поля приоритета нет — приоритет решён однозначностью канала |
| Данные | `ActionPoseOffset` (`action_pose_offset.gd`, `Resource`) | добавка поворота кости: `bone`, `axis`, `degrees` — поза-заглушка как данные |
| Логика | `ActionPresentation` (`action_presentation.gd`, `RefCounted`) | снимок канала: `action_id`, `active` (payload, как `CarryStatus`/`ActionSnapshot`) |
| Логика | `ActionPresentationRules` (`action_presentation_rules.gd`, `RefCounted`, только `static`) | нормализация id, идемпотентность, «следующее состояние или `null`»; без узлов, сети, `Input` |
| Логика | `ActionState` (есть) | какое действие идёт, длительность, отмена, удержание — **не меняется** |
| Узлы | `PlayerActions` (правка) | добавляет `signal action_started(action_id)`; остальное как есть |
| Узлы | `Player` (правка) | владелец канала: снимок `presentation()`, сигнал `presentation_changed`, RPC `_apply_action_presentation`, `is_aiming()` как производный запрос; локальная публикация по сигналам `Actions` |
| Узлы | `PlayerAnimator` (правка) | читает `presentation()`, находит запись в реестре, играет клип или накладывает позу; без веток владельца |
| Узлы | `PlayerCarry`, `PlayerMovement`, `PlayerAim`, `Hud` | **не меняются** (`is_aiming()`/`ActionSnapshot` сохраняют смысл) |

Направление зависимостей не меняется: `player/` по-прежнему знает `props/diamond/` и
`level/`, `ui/` по-прежнему только читает `player/`. Реестр — данные внутри `player/`, наружу
из модуля не используется.

## Контракты

### Канал: что именно реплицируется

Реплицируется **ровно пара** «какое действие показывать» и «активно ли оно»:

```gdscript
class_name ActionPresentation
extends RefCounted
## Что сейчас показывается у персонажа — payload общего канала презентации (T-59).
## Только для чтения: снимок создаёт Player, подписчики его не меняют.
var action_id: StringName = &""
var active := false

static func of(presentation_action_id: StringName, presentation_active: bool) -> ActionPresentation
static func idle() -> ActionPresentation
func is_same(presentation_action_id: StringName, presentation_active: bool) -> bool
```

Не реплицируются: прогресс действия (непрерывное, презентации не нужно), причина отмены
(владельцу и его HUD она локальна), камера/линия/кольцо прицела (T-48, T-53), поза несения
и локомоушен (производные от реплицированного состояния).

### Правила канала (логика, юнит-тестируемо)

```gdscript
class_name ActionPresentationRules
extends RefCounted

## Идентификатор действия приводится к канону: обрезка пробелов и нижний регистр.
## Канон один на отправку, приём и поиск в реестре — иначе &"Put_Down" из другой сборки
## не нашёл бы запись, а опечатка в данных тихо ломала бы позу.
static func normalize_id(raw: StringName) -> StringName

## Следующее состояние канала или null, если менять нечего:
##  - id нормализуется; пустой id при active = true и пустой id при active = false → null;
##  - та же пара «id + active», что уже в снимке → null (повтор не перезапускает клип);
##  - иначе — новый ActionPresentation (другой id при active = true заменяет текущий:
##    канал однозначный, двух одновременных действий в машине не бывает).
static func next(current: ActionPresentation, action_id: StringName, active: bool) -> ActionPresentation
```

Правила намеренно **не знают реестра**: `Player` — глупый канал, он не решает, что показывать.
Фильтр «есть запись / нет записи» живёт у наблюдателя (`PlayerAnimator`), у которого есть
конфиг. Так неизвестный `action_id` проходит по сети и молча ничего не показывает (П4), а
сборки разных версий не расходятся в трактовке состояния.

### RPC

| Метод | Кто вызывает | На ком выполняется | Надёжность | Кто и что проверяет |
|---|---|---|---|---|
| `Player._apply_action_presentation(action_id: StringName, active: bool)` | владелец персонажа по сигналам `Actions.action_started` / `action_finished` / `action_cancelled` — на смене, не в кадре | на остальных пирах; у владельца `call_local` даёт ранний выход (`is_multiplayer_authority()`), потому что там состояние уже поставлено локально | `authority`, `call_local`, `reliable` | Godot режимом `authority`: отправитель обязан быть владельцем узла `Player` (T-04) — подделать чужую позу нельзя. Тело дополнительно нормализует id и применяет `ActionPresentationRules.next()` |

Почему `authority`, а не `request_*` через хоста: авторитет узла `Player` — его владелец
(T-04), поворот корпуса уже ходит от владельца остальным (`Body:rotation` в синхронизаторе).
Событие идёт тем же маршрутом, не требует релея, а при `Network.MAX_PLAYERS = 2` хост и так
второй пир. Ограничение честно: при трёх и более игроках широковещание клиента до других
клиентов не дойдёт — расширение потребует релея через хоста (отдельное решение), как и у T-56.

**Порядок.** Один метод на все действия и одно направление (владелец → остальные) означают, что
все события одного персонажа идут по каналу 0 в порядке отправки: «конец A» не обгонит
«старт A», а «старт B» не придёт раньше «конца A». Это и есть причина держать все действия в
одном методе, а не в двух (см. `decision-01`).

### Сигналы

| Сигнал | Где | Кто подписан |
|---|---|---|
| `Player.presentation_changed(presentation: ActionPresentation)` | `Player`, на всех машинах: у владельца — по локальной публикации, у остальных — по RPC | `PlayerAnimator`, позже `ActionAudio` (DIA-42) |
| `Player.presentation() -> ActionPresentation` | `Player`, контракт T-31 (как `CarryStatus`/`ActionSnapshot`): начальное состояние подписчика | то же |
| `PlayerActions.action_started(action_id: StringName)` | `PlayerActions`, только у владельца (машина тикает только там) | `Player` — единственный подписчик |
| `PlayerActions.action_changed/action_finished/action_cancelled` | есть, не меняются | `Hud` (снимок), `PlayerCarry` (эффект), `Player` (конец действия) |

`action_started` нужен, потому что `action_changed` несёт снимок «что сейчас», а каналу нужна
точная пара событий: иначе переход A→B (теоретический, при `block_other_actions = false`)
потерял бы «конец A». Сигнал испускается до `action_changed` — порядок в `PlayerActions`
фиксирован и сторожится тестом.

### Реестр анимаций — данные, а не код

```gdscript
class_name ActionPresentationConfig
extends Resource
## Реестр презентации действий (T-60): как показывать действие. Числа и клипы правятся
## в data/action_presentation_config.tres, без правок кода (ARCHITECTURE.md, «Данные»).
@export var default_enter_seconds: float = 0.12
@export var default_exit_seconds: float = 0.2
@export var records: Array[ActionPresentationRecord] = []

func record(action_id: StringName) -> ActionPresentationRecord   # нормализует id, null — нет записи
func has(action_id: StringName) -> bool
func ids() -> Array[StringName]                                   # для контент-теста и отладки
```

```gdscript
class_name ActionPresentationRecord
extends Resource

## Чем кончается показ: у one_shot — действием (машина завершит его сама),
## у hold — только событием active = false (прицел живёт, пока держат).
enum Kind { ONE_SHOT, HOLD }

@export var action_id: StringName = &""
## Имя клипа в библиотеке AnimationPlayer. Пусто — показываем позой из pose (заглушка).
@export var clip: String = ""
@export var kind: int = Kind.ONE_SHOT
## < 0 — взять default_enter_seconds/default_exit_seconds из конфига.
@export var enter_seconds: float = -1.0
@export var exit_seconds: float = -1.0
## Поза-заглушка, пока клипа нет: присед (м, позиция Body/Pose по Y) и наклон (градусы, X).
@export var crouch_depth: float = 0.0
@export var lean_degrees: float = 0.0
## Добавки поворота костей (поза-заглушка); при непустом clip игнорируются.
@export var pose: Array[ActionPoseOffset] = []
```

```gdscript
class_name ActionPoseOffset
extends Resource
## Добавка поворота одной кости — единица позы-заглушки в данных (замена констант
## PlayerAnimator, DIA-83: числа не в коде).
@export var bone: StringName = &""
@export var axis: Vector3 = Vector3.RIGHT   # мировая ось, как Vector3.RIGHT/LEFT в коде
@export var degrees: float = 0.0
```

**Записи-заглушки** (значения — прежние числа DIA-83, поведение не меняется):

| `action_id` | `clip` | `kind` | `enter`/`exit`, с | `crouch_depth`, м | `lean`, ° | `pose` |
|---|---|---|---|---|---|---|
| `put_down` | `""` | `ONE_SHOT` | 0,12 / 0,2 | 0,14 | 6,0 | `spine.002` RIGHT 7,0°; `spine.003` RIGHT 7,0° |
| `throw` | `""` | `HOLD` | 0,12 / 0,2 | 0,0 | 0,0 | `spine.002` RIGHT −5,0°; `spine.003` RIGHT −5,0°; `upper_arm.L` LEFT 15,0°; `upper_arm.R` LEFT 15,0° |

`put_down`: прежние `spine_bend_degrees = 14` делились на две кости — теперь это две записи по
7°. `throw`: `aim_spine_bend_degrees = 10` с минусом и делением на две кости — −5° каждая;
`aim_arm_lift_degrees = 15` — по 15° на руку. `pick_up` записи не имеет: действие мгновенное
(0 с), показывать нечего — это штатное «нет записи», а не ошибка.

**Требования к реестру и как они выполняются:**

| Требование | Как выполняется |
|---|---|
| П3: новая анимация = запись + клип, кода ноль | `PlayerAnimator` не знает ни одного `action_id`: он берёт запись по id и играет `clip` или накладывает `pose`. Порядок для дизайнера: (1) клип в библиотеку (ассет-конвейер), (2) запись в `.tres` |
| П4: неизвестный id молчит | `config.record(id) == null` → цель веса 0, никакой позы и ошибки. То же для действия, у которого записи нет намеренно (`pick_up`) |
| повторы | `ActionPresentationRules.next()` возвращает `null` на ту же пару «id + active»: повторный/задвоенный пакет не перезапускает клип |
| регистр | `normalize_id()` (обрезка + нижний регистр) на отправке, приёме и поиске; контент-тест требует, чтобы id в данных уже были каноническими и уникальными |
| приоритеты слоёв | **внутри канала приоритетов нет** — канал однозначный: `ActionState` держит одно действие (`block_other_actions`), а при `false` сначала испускает `cancelled`, потом `started`. Порядок слоёв фиксирован и не является данными: клип локомоушена (`AnimationPlayer`, приоритет 0) → поза несения (DIA-65) → поза действия. Поле «приоритет» не вводится: оно было бы мёртвым (урок DIA-83, удалённое `move_speed_multiplier`) |
| звук (позже, DIA-42) | поле `sound` в запись добавит DIA-42 — это то же данные, второй таблицы не будет. Сейчас поле не заводится: нечитаемое поле — долг, а не задел |

**Как читает аниматор** (`PlayerAnimator`):

1. `_ready`: `presentation_config` (из сцены) или `preload`-фолбэк; подписка на
   `player.presentation_changed` + начальный `player.presentation()`; библиотека клипов
   собирается из локомоушена **и** из `clip` всех записей (ретаргет тот же);
2. на смену снимка: `record = config.record(presentation.action_id)`; если `presentation.active`
   и `record != null` → цель веса 1, запомнить запись; иначе → цель 0 (выход по
   `exit_seconds` последней записи);
3. в кадре: вес входит/выходит; если у записи есть `clip` — играем его (для `HOLD` клип
   зациклен, для `ONE_SHOT` — один раз и держим последний кадр), локомоушен на это время
   приостановлен; иначе накладываем `pose` и `crouch_depth`/`lean_degrees`;
4. пишет **только свои оси**: повороты костей, `Body/Pose` по X (наклон) и по Y (присед);
   `rotation.y`, `rotation.z`, `position.x/z` не трогает — `.z` держит `CaughtFeedback`
   (DIA-80). Это правило распространяется и на данные: реестр не умеет задавать чужую ось;
5. пока персонаж в регдолле (`player.ragdoll.is_limp()`), цель веса 0: поза не воюет с
   физикой падения.

### Кто читает (один источник на всех)

| Читатель | Что берёт | Машины |
|---|---|---|
| `PlayerAnimator` (поза/клип) | `Player.presentation()` + реестр | все: у владельца снимок ставит локальная публикация, у остальных — RPC; значение одно и то же |
| `ActionAudio` (DIA-42, позже) | тот же `presentation_changed` + `presentation()` + запись реестра | все (звук 3D у персонажа слышат оба) |
| `Hud` (подсказка «кладёшь…») | `ActionSnapshot` — снимок **своей** машины, локальный текст с прогрессом | только владелец; сети не касается, второго канала не создаёт |
| `PlayerMovement`, `PlayerAim` | `Player.is_aiming()` — производный запрос от `presentation()` | все (у напарника линия выключена, поворот корпуса — нет) |

Ветки «владелец/напарник» в аниматоре не остаётся: раньше она была из-за `is_aiming()` у
напарника и снимка у владельца, теперь источник один (П6).

### Кто чем управляет по сети

| Состояние | Владелец | Как доходит до остальных |
|---|---|---|
| Какое действие идёт и сколько осталось | машина игрока (его `ActionState`, T-47) | локально; напарнику для управления не нужно |
| **Что показывать** (`action_id` + `active`) | владелец персонажа | событие `_apply_action_presentation`, `authority`+`call_local`+`reliable`, на смене |
| Как показывать (клип/поза, тайминги, вид) | данные `ActionPresentationConfig` на каждой машине | не передаётся: у всех одна и та же запись (разные версии — неизвестный id молчит) |
| Локомоушен (Idle/Walk/Jog/Jump) | каждая машина сама | производное от реплицированной `velocity` (`MultiplayerSynchronizer`, T-04, T-07) |
| Поза несения | каждая машина сама | производное от реплицированного переноса (`Diamond.carrier_changed`, `net_balance`, T-05, T-43) |
| Линия и кольцо прицела | владелец | не передаются (локальное предсказание, T-48, T-53) |
| Эффект действия (кто несёт, бросок, прочность) | хост (T-05) | существующие `request_*` и события алмаза — не меняются |

### Граница канала: что в него НЕ входит и почему

- **Локомоушен (Idle/Walk/Jog/Jump)** — производное от реплицированной скорости: событие на
  каждый шаг состояния было бы либо опросом, либо вторым синхронизатором, а T-07 это запрещает;
  значение уже едет непрерывно, и каждая машина считает клип сама (`PlayerAnimator._movement_state`).
- **Поза несения и крен пары** — производное от реплицированного переноса (T-05, T-43):
  событие «несу» уже есть (`carrier_changed`), крен едет синхронизатором алмаза (T-43).
  Дублировать это в канал значило бы иметь два источника одного состояния.
- **Прицел как направление, линия и кольцо** — локальное предсказание (T-48, T-53, T-57):
  по сети идёт только сам факт «целится/нет» (это действие) и направление в момент броска.
- **Поза поимки (`CaughtFeedback`), затемнение, сирена** — презентация событий уровня
  (`alarm_started`/`section_reset`, T-23, T-34); у них свой владелец (хост) и свой канал.
- **Геймплейные факты** (кто несёт, лежит ли алмаз, прочность) — хост (T-05). Канал презентации
  **никогда не является источником правды об игре**: аниматор по нему не решает, «положен ли
  алмаз», — иначе задержка 150 мс стала бы расхождением правил.
- **Подсказка HUD** — локальный текст владельца из `ActionSnapshot`; чужого действия он не
  показывает и по сети не идёт.

### Что видит напарник, что видит владелец

- **Владелец**: позу/клип с первого кадра действия (снимок ставится локально до `rpc`, поэтому
  задержки у себя нет).
- **Напарник**: то же самое, но на одностороннюю задержку позже (при пинге 150 мс —
  `tools\run_local_coop.cmd 150` — это ≈75 мс в одну сторону): поза появляется и гаснет с
  задержкой. Для укладки 0,45 с это значит, что напарник может увидеть позу ещё живой, когда
  алмаз у него уже опустился; обратного («алмаз опустился, а позы ещё не было») нет, потому
  что `request_put_down` и событие презентации идут от владельца в одну сторону по одному
  надёжному каналу и упорядочены.
- **Поздний подключившийся**: **не видит** презентацию, которая уже идёт, и не получает её
  задним числом. Канал — разовое событие, а не состояние (`game-flow.md` §6: разовые реакции
  при догоне не играют). Следствие: пир, подключившийся во время чужого прицела, увидит позу
  только на следующем прицеле — ограничение T-56 сохраняется и теперь записано в журнале явно.
  Осознанно: догон потребовал бы либо второго канала (запрещено П2/П5), либо хука после спавна
  персонажа, который проиграл бы «старую» анимацию с середины (П4: не проигрывать старое).

### Отмена, тревога, сброс, потеря алмаза

| Событие | Что происходит в машине | Что уходит в канал | Что видит напарник |
|---|---|---|---|
| Игрок нажал движение/прыжок при `cancel_on_move/jump` | `cancel(MOVE/JUMP)` | `(id, false)` | поза гаснет за `exit_seconds` |
| Тревога секции (`set_controls_locked(true)`, T-20) | `cancel(LOCKED)` | `(id, false)` | поза гаснет |
| Потерял алмаз (забрал напарник, выносливость) | `cancel(LOST_ITEM)` | `(id, false)` | поза гаснет |
| Действие доиграло | `finished` | `(id, false)` | поза гаснет, эффект приходит обычным путём |
| `section_reset` | машина владельца снимает действие (контроль блокируется тревогой → `LOCKED`), персонаж переносится | `(id, false)` если действие было | поза гаснет; узлы и снимок живут вместе с персонажем, «висячей» позы нет |
| Владелец отключился / персонаж удалён | узел `Player` удаляется | ничего (пир ушёл) | поза исчезает вместе с узлом — состояния-сироты не остаётся |
| Сброс из-за разрушения алмаза (T-17) | тревога → `LOCKED` | `(id, false)` | то же |
| Регдолл (поимка) | `LOCKED` + `ragdoll.is_limp()` | `(id, false)` | поза гаснет, кости падают |

Общее правило: **канал сообщает только о смене**, поэтому любая отмена — это одно событие
`active = false`. Специальных «сбросов канала» не пишется.

### Прицел: вливается в канал (рекомендация A решения 01)

Прицел — это **то же действие** (`&"throw"`, `ActionState.HELD_ACTIONS`, T-52), и его
презентация имеет ту же форму: «показываем X, пока активно». Поэтому он вливается в общий
канал, а `_apply_aim` (T-56) уходит. Причины:

1. иначе у одного понятия «поза действия» два канала, два формата и два места, где можно
   забыть отправить событие; новый род действия (удержание) потребует третьего RPC — ровно
   то, что владелец отклонил (П2);
2. у напарника признак прицела и поза укладки приходят одним и тем же событием, значит, в
   аниматоре остаётся один путь (П6), а не `is_aiming()` для прицела и снимок для остального;
3. порядок улучшается: «прицел снят» и «бросок» (`Diamond.request_throw`) идут от владельца в
   одну сторону и одним методом — расхождение на кадр-два между разными методами, описанное
   в плане DIA-60, исчезает.

**Миграция `is_aiming()`** (его читают `PlayerMovement` — поворот корпуса, `PlayerAim` — линия,
`PlayerAnimator` — поза):

- поле `Player.aiming` **удаляется**; единственное состояние — `presentation()`;
- `Player.is_aiming() -> bool` **остаётся** публичным запросом и возвращает
  `presentation().active and presentation().action_id == ActionState.DURATIONS_KEY_THROW`.
  Поэтому `PlayerMovement` и `PlayerAim` не меняются вовсе;
- `Player._on_action_changed` заменяется на подписку на `action_started` / `action_finished` /
  `action_cancelled`; правило T-58 «прицел кончился — заморозка снимается» переезжает в
  `_set_presentation()` и срабатывает на любом переходе `throw` в неактивное;
- `PlayerAnimator` перестаёт звать `player.is_aiming()` и читать снимок: у него один вход —
  `presentation()`.

**Какие тесты меняются** (это не ослабление: контракт заменён решением владельца):

| Тест | Что меняется |
|---|---|
| `tests/integration/test_net_replication_config.gd::test_aim_event_rpc_mode_is_authority_reliable` | переименовывается в проверку `_apply_action_presentation` (тот же режим `authority`+`call_local`+`reliable`) и **негативную** проверку: в `SceneReplicationConfig` нет ни `aiming`, ни `presentation` (T-07) |
| `tests/integration/test_player_aim.gd::test_aim_event_sets_partner_state_and_pose` | зовёт `_apply_action_presentation(&"throw", true/false)` вместо `_apply_aim`; ожидания те же |
| `tests/integration/test_player_aim.gd::test_owner_ignores_own_aim_event_and_flag_is_steady` | тот же обработчик; ранний выход у владельца сохраняется |
| `tests/integration/test_player_aim.gd::test_aim_event_rpc_is_authority_reliable` | уходит в `test_net_replication_config` (там уже сторожатся режимы RPC) |
| `tests/integration/test_player_aim.gd` (помощники `_is_aiming`, `_apply_aim`) | `_is_aiming` без изменений; `_apply_aim` → `_apply_presentation(player, id, active)` |
| `tests/integration/test_player_animator_pose.gd::test_partner_aim_pose_comes_from_aim_event` | через общий канал; плюс новый тест «поза укладки у напарника приходит тем же событием» |
| прочие ~40 кейсов `test_player_aim.gd` | **не меняются**: они читают `is_aiming()`, `Aim.visible`, `thrown` — публичный контракт сохранён |

Если H2 ответит «B: прицел отдельно», раздел откатывается к T-56 (два RPC, две ветки в
аниматоре), а `decision-01` фиксирует, что дублирование принято осознанно.

**После H2 (2026-12-10) выбран A — предыдущий абзац не действует.** Миграция выполняется:
`_apply_aim` и `Player.aiming` удаляются, прицел идёт общим каналом (T-61 меняет канал T-56).

## Звук (для звукового дизайнера, DIA-42)

| Сигнал | Звук | Шина | 2D/3D | Кто слышит | Параметры в данных |
|---|---|---|---|---|---|
| `Player.presentation_changed` с активной записью `put_down` | шорох укладки (заглушка) | SFX | 3D, у персонажа | оба (событие приходит на обе машины) | громкость, дальность — в звуковом конфиге DIA-42 |
| `Player.presentation_changed` с активной записью `throw` | вдох/шелест прицела (заглушка) | SFX | 3D, у персонажа | оба | то же |
| тот же сигнал с `active = false` | **тишина** | — | — | — | намеренно: конец показа без эффекта |
| `Diamond.thrown` | свист броска (есть в DIA-60) | SFX | 3D, у алмаза | оба | `DiamondConfig` |

Звук — только подписчик на тот же снимок, по сети не передаётся. Поле `sound` в запись реестра
добавит DIA-42 (одна строка данных на действие, без второго канала). Файлы, шины и строки
`assets/LICENSES.md` — там же.

## Файлы

Создать (программист):
- `scripts/player/action_presentation.gd` (`ActionPresentation`)
- `scripts/player/action_presentation_rules.gd` (`ActionPresentationRules`)
- `scripts/player/action_presentation_config.gd` (`ActionPresentationConfig`)
- `scripts/player/action_presentation_record.gd` (`ActionPresentationRecord`)
- `scripts/player/action_pose_offset.gd` (`ActionPoseOffset`)
- `data/action_presentation_config.tres` — записи `put_down`, `throw` с числами DIA-83
- `.uid` к новым скриптам (сгенерирует `tools\run_tests.cmd`, коммитить со скриптами)

Создать (тест-инженер):
- `tests/unit/test_action_presentation.gd`
- `tests/unit/test_action_presentation_config.gd` (заменяет `test_action_pose_config.gd`)
- `tests/integration/test_player_action_presentation.gd`

Изменить (программист):
- `scripts/player/player.gd` — канал: `presentation_changed`, `presentation()`, RPC
  `_apply_action_presentation`, подписка на `Actions.action_started/finished/cancelled`,
  `is_aiming()` из снимка, перенос правила T-58; удаление `aiming` и `_apply_aim`
- `scripts/player/player_actions.gd` — сигнал `action_started(action_id)` (испускается до
  `action_changed`)
- `scripts/player/player_animator.gd` — реестр вместо констант поз и снимка; клип/поза,
  `kind`, неизвестный id, регдолл; ветки владельца нет
- `scenes/player/player.tscn` — у `Animator` поле `presentation_config` (новый `ext_resource`,
  id уникален)
- удалить `scripts/player/action_pose_config.gd` (+`.uid`), `data/action_pose_config.tres`
  (числа переехали в записи)

Изменить (тест-инженер, по этому плану):
- `tests/unit/test_action_presentation.gd`, `test_action_presentation_config.gd`,
  `tests/integration/test_player_action_presentation.gd` — новые
- `tests/integration/test_net_replication_config.gd` — режим RPC общего канала + негативная
  проверка репликатора
- `tests/integration/test_player_aim.gd` — помощник `_apply_aim` → `_apply_presentation`,
  RPC-конфигурация уходит в сетевой тест (остальные кейсы без правок)
- `tests/integration/test_player_animator_pose.gd` — прицел и укладка через канал, новый тест
  укладки у напарника
- `tests/unit/test_action_pose_config.gd` — удаляется (заменён контент-тестом реестра)
- `tests/integration/test_player_actions.gd` — новый кейс на `action_started` (порядок
  «started → changed»)

Не трогать: `DESIGN.md`; `project.godot`; слои физики; `scripts/net/*`, `scripts/level/*`,
`scripts/game_state/*`, `scripts/save/*`; `scripts/ui/*` (`Hud` остаётся на `ActionSnapshot`);
`ActionState`; `PlayerCarry`; `PlayerMovement`; `PlayerAim`; `MultiplayerSynchronizer` и его
`SceneReplicationConfig`; числа `ActionConfig`, `AimConfig`, `CarryConfig`.

## Тесты (для тест-инженера)

Тесты пишутся по этому плану до кода. Юниты — без сцены, интеграционные — на `player.tscn`,
локальный пир (id 1) — хост, как в существующих сьютах.

`tests/unit/test_action_presentation.gd` (**новый**, имена кейсов — для карты критериев):
- `test_normalize_id`: `&" Put_Down "` → `&"put_down"`; `&"THROW"` → `&"throw"`; пустой →
  пустой; id из одних пробелов → пустой (не «пробел»);
- `test_next_returns_null_on_repeat`: из `idle()` пара `(&"put_down", true)` даёт активный
  снимок; повтор той же пары → `null` (повтор не перезапускает клип);
- `test_next_toggles_active`: смена только `active` → новый снимок; `(&"", true)` и
  `(&"", false)` → `null`;
- `test_next_replaces_active_id`: другой id при `active = true` заменяет текущий (канал
  однозначный, двух одновременных действий не бывает);
- `test_idle_presentation_defaults`: `of`/`idle`/`is_same` — значения по умолчанию
  (`&""`, `false`) и сравнение пары.

`tests/unit/test_action_presentation_config.gd` (**новый**, контент-тест
`data/action_presentation_config.tres`, в духе `test_camera_config.gd`):
- `test_registry_is_valid`: файл есть, тип `ActionPresentationConfig`; `records` не пуст; у
  каждой записи `action_id` непустой, канонический (`normalize_id(id) == id`), уникальный;
  `kind` ∈ `{ONE_SHOT, HOLD}`; `enter_seconds`/`exit_seconds` ≥ 0 или ровно `-1`;
  `crouch_depth ≥ 0`, `lean_degrees` конечно;
- `test_pose_offsets_are_valid`: у каждого `ActionPoseOffset` непустая `bone`, ось ненулевой
  длины, конечные `degrees`;
- `test_stub_numbers_match_dia83`: записи `put_down` и `throw` есть, числа **совпадают с
  прежними DIA-83** (`0,12 / 0,2 / 0,14 / 6` и `0,12 / 0,2 / −5+−5 / 15+15`) — перенос без
  изменения поведения;
- `test_held_actions_have_hold_records`: для каждого id из `ActionState.HELD_ACTIONS` запись
  есть и она `HOLD`; для `put_down` — `ONE_SHOT` (согласованность двух источников истины);
- `test_lookup_normalizes_id`: `config.record(&" Put_Down ")` находит запись.

`tests/integration/test_player_action_presentation.gd` (**новый**):
- `test_partner_sees_put_down_pose` (**П1**): владелец стартует `put_down` → у напарника
  `presentation().action_id == &"put_down"`, `active == true`, отпечаток позы напарника
  отличается от его базовой; по завершении — `active == false` и поза возвращается;
- `test_partner_pose_returns_on_cancel` (**П1**): `player.set_controls_locked(true)` во время
  укладки → у напарника `active == false`, поза возвращается; алмаз остался в руках, `thrown`
  не было;
- `test_single_handler_for_all_actions` (**П2**): `_apply_action_presentation(&"put_down", true)`
  и `_apply_action_presentation(&"dance", true)` идут одним методом; в скрипте `Player` нет
  метода `_apply_aim` (`has_method` — обратная сторона контракта);
- `test_unknown_action_is_silent` (**П4**): `_apply_action_presentation(&"dance", true)` →
  снимок обновился (`action_id == &"dance"`), но поза не изменилась и `SCRIPT ERROR` не
  появилось; затем `_apply_action_presentation(&"dance", false)` → снимок неактивен, поза та же;
- `test_duplicate_event_does_not_restart` (**повторы**): `SignalLog` — два одинаковых события
  подряд дают ровно один `presentation_changed`, `AnimationPlayer.current_animation` не
  перезапускается;
- `test_owner_and_partner_pose_match` (**П6**): одинаковый снимок у двух персонажей даёт
  одинаковый отпечаток позы (в аниматоре нет ветки владельца);
- `test_late_join_has_no_replay` (**поздний вход**): после спавна второго персонажа его
  `presentation()` неактивен, хотя у первого идёт действие; ни один сигнал не «доигрывает»
  старое;
- `test_same_action_for_both_players` (**два персонажа одновременно**): у каждого свой снимок
  и своя поза, они независимы: `presentation()` первого не меняется от события второму;
- `test_no_pose_weight_in_ragdoll` (**регдолл**): при `ragdoll.is_limp()` вес позы уходит в 0;
- `test_animator_plays_clip_from_record` (**П3**): если у записи задан `clip`, аниматор играет
  его (`AnimationPlayer.current_animation == clip`); если `clip` пуст — играет позу, клип
  локомоушена не подменяется;
- `test_pose_does_not_touch_foreign_axes` (**DIA-80**): `Body.rotation` не меняется,
  `pose.rotation.z` остаётся за `CaughtFeedback`;
- `test_presentation_survives_actions_config_reload` (необязательный): пересборка `ActionState`
  по сеттеру конфига не рвёт подписку канала.

`tests/integration/test_net_replication_config.gd` (дополнить):
- `Player._apply_action_presentation` — `RPC_MODE_AUTHORITY`, `call_local` истинно,
  `TRANSFER_MODE_RELIABLE` (конфигурация читается у `Script.get_rpc_config()`);
- в `SceneReplicationConfig` персонажа **нет** `aiming` и `presentation` (дискретное —
  событием, T-07); прежние проверки (`position`, `Body:rotation`, `velocity`) остаются;
- у `Player` больше нет `_apply_aim` (канал один).

`tests/integration/test_player_aim.gd` (правки из «Прицел → какие тесты меняются»):
`_apply_aim` → `_apply_presentation`; `is_aiming()` и линия/кольцо/бросок — без изменений.

`tests/integration/test_player_animator_pose.gd` (правки + новый кейс):
укладка и прицел включаются каналом (`_apply_action_presentation`), поза укладки у напарника
отличается от его покоя; `Body.rotation` не трогается; неизвестное действие позу не меняет.

`tests/integration/test_player_actions.gd` (дополнить): `action_started` испускается до
`action_changed`, ровно один раз на старт, и не испускается у напарника.

Прежние `test_action_state.gd`, `test_hud_action_hint.gd`, `test_carry_pose.gd`,
`test_status_events.gd`, `test_diamond_carry.gd`, `test_coop_carry*.gd`, `test_localization.gd`,
`test_project_loads.gd` остаются зелёными без правок.

Приёмочные требования → тесты:
П1 → `test_player_action_presentation::test_partner_sees_put_down_pose`,
`test_partner_pose_returns_on_cancel`; П2 → `test_single_handler_for_all_actions` и
`test_net_replication_config` (один метод, режим RPC); П3 → `test_action_presentation_config`
и `test_animator_plays_clip_from_record`; П4 → `test_unknown_action_is_silent`,
`test_action_presentation_config::test_registry_is_valid` (уникальность и канон id);
П5 → `test_net_replication_config` (нет полей `presentation`/`aiming` в репликаторе) и
отсутствие правок в `PlayerCarry`/`PlayerMovement`; П6 → `test_owner_and_partner_pose_match`.
Ощущение (150 мс, читаемость) — H3, `qa-manual.md`.

## Задачи для трекера

**Финальный список (H2 2026-12-10)** — заводить подзадачами задачи DIA-98 в YouGile по этому
списку; номер — порядок работ, не приоритет.

| # | Подзадача | Роль | Готово, когда |
|---|---|---|---|
| 1 | Реестр презентации — данные: `ActionPresentationConfig` / `ActionPresentationRecord` / `ActionPoseOffset`, `data/action_presentation_config.tres` с числами DIA-83 (единственный источник истины), удаление `ActionPoseConfig` | тест-инженер → программист | `test_action_presentation_config` зелёный; числа совпадают с прежними |
| 2 | Правила канала: `ActionPresentation`, `ActionPresentationRules` (нормализация id, идемпотентность, «следующее состояние или `null`») | тест-инженер → программист | `test_action_presentation` зелёный |
| 3 | Канал в `Player` + `action_started` в `PlayerActions` + миграция прицела по T-61 (`_apply_aim` и `aiming` уходят, `is_aiming()` производный) | тест-инженер → программист | `test_player_action_presentation` зелёный; правки `test_player_aim` и `test_net_replication_config` зелёные |
| 4 | `PlayerAnimator` на реестр и канал (клип/поза, `kind`, неизвестный id, регдолл) + `presentation_config` в `player.tscn` | тест-инженер → программист | `test_player_animator_pose`, `test_carry_pose` зелёные; веток «владелец/напарник» нет |
| 5 | Клип укладки из UAL (`PickUp_Table`/`Interact` — кандидаты; выбор и стиль — H3): запись и клип, кода ноль | ассет-конвейер → программист (только данные) | клип в собранной библиотеке, контент-тест видит запись; читаемость — H3 |
| 6 | Документация: `scripts/player/README.md`, `components.md` §2/§10/§12, `game-flow.md` §4/§6 | архитектор | документация совпадает с кодом |
| 7 | `qa-manual.md`: два окна, 150 мс — поза укладки у напарника, отмена, поздний вход (без реплея), прицел в общем канале | тест-инженер | сценарий готов до H3 |
| 8 | H3: прогон `qa-manual.md` в двух окнах с задержкой 150 мс | владелец | замечания внесены в план/трекер |

Вне DIA-98 (отдельные задачи, **не** подзадачи этой фичи): звук действий на тот же снимок —
DIA-42 (поле `sound` в записи добавит она); перевод всех действий на машину — DIA-59 (добавит
записи в реестр, не трогая аниматор и сеть — это и есть проверка П3 на практике).

## Риски и как узнаем рано

- **Задержка 150 мс на презентации.** Поза у напарника начинается и гаснет на одностороннюю
  задержку позже (при пинге 150 мс — ≈75 мс; `tools\run_local_coop.cmd 150`).
  Рано: `test_player_action_presentation` (порядок событий), H3 (два окна). Смягчение — не код,
  а данные: `enter_seconds` того же порядка, что задержка, если на H3 будет выглядеть рвано.
- **Отмена в середине клипа.** Если клип длиннее действия, он обрывается по `active = false` с
  `exit_seconds` (рекомендация A решения 02). Рано: `test_partner_pose_returns_on_cancel` +
  H3; если обрыв читается как рывок — решение 02 = C (поле «доиграть клип» в записи), не правка кода.
- **Неизвестный id / разные версии.** Молчание — это по контракту, но при опечатке в данных
  действие исчезает без ошибки. Рано: контент-тест канона и уникальности id; `test_unknown_action_is_silent`.
  `push_error` в штатном пути не используется (правило проекта).
- **Две анимации в один момент.** Контракт говорит «невозможно» (`ActionState` однозначна).
  Если событие всё же пришло на активный другой id — новое заменяет старое, старая поза гаснет
  мгновенно (без двухслотового кроссфейда). Рано:
  `test_action_presentation::test_next_replaces_active_id`; в данных такие записи не
  появляются, потому что действия стартует машина.
- **Одна и та же анимация у обоих игроков.** Каждый персонаж — свой узел `Player`, свой
  снимок, свой RPC; состояния независимы. Рано: `test_same_action_for_both_players`.
- **Потеря пакета.** Надёжный канал: не теряется и не переупорядочивается в одну сторону.
  Остаются крайние случаи: зависший (но живой) пир и уход пира. Первый — `decision-03`;
  второй закрывается удалением узла вместе с позой (тест на удаление не нужен: состояние
  живёт в узле).
- **Трафик.** Два события на действие, в каждом id (до ~16 байт) и bool: ≈20–40 байт плюс
  заголовок ENet. Одно действие в 0,45 с и прицел на 2 с — единицы пакетов в секунду; «взять»
  (0 с) даёт два события, но его и так единицы в минуту. Синхронизатор по сравнению с этим
  шлёт непрерывно (T-07), так что канал трафик не растит.
- **Поза тянет чужую ось.** Данные умеют задавать только повороты костей + X-наклон и
  Y-присед `Body/Pose`; `.z` остаётся `CaughtFeedback` (DIA-80). Рано:
  `test_pose_does_not_touch_foreign_axes`, регресс `test_player_animator_pose`.
- **Регдолл.** Поза, наложенная на обмякшие кости, выглядела бы сломанной. Рано:
  `test_no_pose_weight_in_ragdoll`.
- **Расхождение двух источников «удержание».** `ActionState.HELD_ACTIONS` и `record.kind`
  могут разъехаться (машина считает действие удерживаемым, данные — нет). Рано: контент-тест
  сверяет оба списка.
- **Миграция чисел DIA-83.** Позы-заглушки переезжают в данные; ошибка в числах тихо меняет
  ощущение. Рано: контент-тест фиксирует прежние значения; прежние тесты позы остаются
  зелёными без правок ожиданий.
- **Перезапуск простоя машины при смене конфига.** `PlayerActions` пересобирает `ActionState`
  по сеттеру конфига; канал подписан на сигналы компонента, а не на машину, поэтому пересборка
  его не рвёт. Рано: `test_presentation_survives_actions_config_reload` (необязательный кейс).

## Порядок шагов

1. **Данные реестра** (`ActionPresentationConfig`/`Record`/`PoseOffset`, `.tres` с числами
   DIA-83) + `ActionState.HELD_ACTIONS` в контент-тесте. Сеть не участвует.
2. **Правила канала** (`ActionPresentation`, `ActionPresentationRules`) — юниты без сцены.
3. **Канал в `Player`** + `action_started` в `PlayerActions` + миграция прицела
   (`_apply_aim`/`aiming` уходят, `is_aiming()` производный). Правки `test_player_aim`,
   `test_net_replication_config`.
4. **Аниматор на реестр и канал**: клип/поза, `kind`, неизвестный id, регдолл, сцена
   `player.tscn` (`presentation_config`).
5. **Клип укладки** (данные + ассет) — проверка П3 на живом примере; H3.
6. **Документация** и QA-сценарий для H3 (два окна, 150 мс) — H2 пройден 2026-12-10, можно
   делать параллельно с шагами 1–4.
7. **H3** — владелец: поза укладки у напарника, отмена, поздний вход, прицел.

## Решения владельца (H2 2026-12-10)

| Файл | Вопрос | Ответ владельца 2026-12-10 |
|---|---|---|
| `decision-01.md` | Прицел вливается в общий канал (T-56 заменяется) или остаётся отдельным событием? | **A** — влить; «источник истины — `.tres`, нового RPC на каждую анимацию не заводим» |
| `decision-02.md` | Поза живёт ровно столько, сколько действие (клип обрезается), или клип доигрывает до конца? | **A** — по состоянию; «поза не должна изображать действие, которого не было» |
| `decision-03.md` | Нужна ли страховка от залипшей удерживаемой позы (потолок времени в данных)? | **A** — без страховки; «начнём без страховки, вернёмся по факту залипания» |

Ответы получены, блокировок нет: шаги 1–4 плана можно начинать в порядке «Порядок шагов».
Реестр `data/action_presentation_config.tres` — единственный источник истины по презентации
(слова владельца), поэтому числа поз и тайминги живут только там, а не в коде и не в сцене.

## Изменения техзадания

- `docs/tech/00-index.md` — записи в статусе **«принято» (H2 DIA-98 2026-12-10)**:
  - **T-59** — один канал презентации действий: `Player._apply_action_presentation(action_id,
    active)`, снимок `ActionPresentation`, владелец — владелец персонажа, событие на смене,
    `authority`+`call_local`+`reliable`; синхронизатор и полное состояние не меняются;
  - **T-60** — реестр презентации действий — данные: `ActionPresentationConfig` +
    `ActionPresentationRecord` (+`ActionPoseOffset`), `action_id → клип/поза`, `kind`
    `ONE_SHOT`/`HOLD`; новая анимация = запись + клип, код не меняется; неизвестный id молчит;
    `ActionPoseConfig` растворяется в записях теми же числами (заменяет практику DIA-83);
  - **T-61** — прицел вливается в общий канал: `_apply_aim` и `Player.aiming` уходят,
    `is_aiming()` — производный запрос от `presentation()`; **меняет канал T-56** (само решение
    «поза прицела видна напарнику» остаётся, меняется транспорт).
- `docs/tech/components.md` §2 — строка «Презентация действий» в каталоге; §10 — подраздел «Один
  канал презентации действий (DIA-98, T-59/T-60)»; §12 — «Прицел вливается в общий канал
  (DIA-98, T-61, принято H2 2026-12-10)».
- `docs/tech/game-flow.md` §4 — строка `Player._apply_action_presentation` в таблице RPC;
  §6 — презентация действий — разовое событие, при догоне не играет (позднее подключение не
  видит идущую позу).
- `ARCHITECTURE.md` не правится: канал укладывается в «События, а не опрос» и «Сеть»
  (дискретное — событием, синхронизатор — только положение).

## Что остаётся спорным (для ревью)

1. **Где живёт канал — `Player` или `PlayerActions`.** Выбран `Player`: авторитет и путь узла
   уже проверены T-56, и все потребители держат `Player`. Вариант «канал в `PlayerActions`»
   чище по композиции, но требует рекурсивного `set_multiplayer_authority` для детей и нового
   доказательства, что авторитет `Actions` совпадает с владельцем, — это отдельное решение,
   не в этой фиче.
2. **`ActionSnapshot` у HUD.** Подсказка остаётся на снимке машины (T-48), а не на канале:
   текст нужен только владельцу и содержит прогресс. Если DIA-59 будет добавлять действия,
   `hint_key` логично положить в запись реестра — тогда HUD перейдёт на канал; сейчас это была
   бы мёртвая ветка.
3. **Судьба `ActionPoseConfig`.** План убирает его как отдельный конфиг (числа в записях).
   H2 2026-12-10 подтвердил: `.tres` — единственный источник истины по презентации, поэтому
   удаление `ActionPoseConfig` и перенос чисел — часть утверждённого формата данных; ревью
   проверяет, что числа совпали.

## Реализация шагов 1–4 (уточнено по коду, 2026-12-10)

Сделано в рабочем дереве ветки `feature/DIA-98-action-presentation`: реестр
(`ActionPresentationConfig`/`Record`/`PoseOffset` + `data/action_presentation_config.tres`),
`ActionPresentationRules`, `Player.presentation()`/`presentation_changed`/RPC
`_apply_action_presentation`, `PlayerActions.action_started`, `PlayerAnimator` на реестр;
`ActionPoseConfig` + `data/action_pose_config.tres` удалены; `Player.aiming` и `_apply_aim`
удалены, `is_aiming()` производный; `player.tscn` — `presentation_config` у `Animator`.

Где код уточнил план (расхождений в контракте нет, есть детали реализации):

- `kind` — поле записи (`ActionPresentationRecord.Kind`), а не свойство машины: по нему
  аниматор выставляет режим клипа (`HOLD` — `LOOP_LINEAR`, `ONE_SHOT` — `LOOP_NONE`); журнал
  T-60 помечен «уточнено по коду»;
- кроссфейд **клипа** — фиксированный `play(clip, 0.1)`, а `enter_seconds`/`exit_seconds`
  записи управляют весом слоя (вход/выход позы); конец клипа — `AnimationPlayer.stop()` и
  возврат локомоушена его фейдом 0,15 с. План не задавал кроссфейд клипа — на контракт это не
  влияет, но при подборе чисел на H3 помнить: это разные числа;
- `ActionPresentationConfig.record()` нормализует и id записей, а не только входной id (данные
  и так канонические, это страховка);
- `PlayerAnimator.bone_index()` ищет кость из данных лениво и кеширует: поза действия не
  зависит от списка `CARRY_BONES`;
- `Player._publish_presentation()` нормализует id до рассылки и не шлёт пакет, если пара не
  изменилась.

Не сделано и остаётся шагами плана: прогон тестов на зелёный (тесты канала уже в ветке —
коммит «тесты канала презентации по плану (красные до кода)», код шагов 1–4 в рабочем дереве),
клип укладки (шаг 5 — записи пока с `clip = ""`, показ позой), `qa-manual.md` (шаг 7), звук
(DIA-42).
