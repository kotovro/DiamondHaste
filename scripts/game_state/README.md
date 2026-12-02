# Сессия — `scripts/game_state`

Модуль ведёт машину состояний сессии (меню → подключение → игра → итог) и решает, пускать ли
пира в игру; мир уровня он не ведёт: тревога, сброс и чекпоинты живут в `scripts/level`, а
сессия лишь включает и выключает `Main/Level` через `process_mode`. Решения — `docs/tech/game-flow.md`
§1–2, §5; здесь состав, API, зависимости и границы.

## Файлы

| файл | класс и слой | роль |
|---|---|---|
| `session.gd` | `Session` (`Node`) — узлы | адаптер: сигналы меню и `Network` → события `SessionFlow`; состояние → видимость экранов и `process_mode` уровня; RPC выбора старта |
| `session_flow.gd` | `SessionFlow` (`RefCounted`) — логика | машина `State`/`Event` без узлов, сети и `Input` |
| `session_config.gd` | `SessionConfig` (`Resource`) — данные | `data/session_config.tres`: тайм-аут, длительность уведомления, подтверждение выхода |
| `join_rules.gd` | `JoinRules` (`RefCounted`) — логика | статический допуск пира хостом и ключ локализации отказа |

## Классы и API

### `SessionFlow` — логика

Правила переходов. Экран выбора чекпоинта у хоста — оверлей, а не состояние.

- `enum State { MAIN_MENU, HELP, SLOT_SELECT, STARTING, CONNECTING, START_WAIT, IN_GAME, RESULT }`
- `enum Event { HOST_PRESSED, JOIN_PRESSED, HELP_PRESSED, BACK, SLOT_CHOSEN, HOSTED, HOST_FAILED, JOINED, SESSION_STARTED, CONNECT_FAILED, QUIT_TO_MENU, HOST_ENDED, CONNECTION_LOST, FINALE, MENU_PRESSED, QUIT_GAME }`
- `func handle(event: Event, data: String = "") -> bool` — `false` значит «событие здесь
  недопустимо», состояние не менялось; `data` сохраняется в `payload`.
- `func can_quit_to_menu() -> bool` — всё, кроме `MAIN_MENU`.
- `func needs_quit_confirm(is_host: bool, partner_present: bool) -> bool` — только хост
  в `IN_GAME`/`START_WAIT` с напарником.
- `func is_level_enabled() -> bool` — `IN_GAME`, `START_WAIT`, `RESULT` (на итоге мир жив).
- поля: `var state: State`, `var previous_state: State`, `var payload: String`.

Зависит: ничего. Используется: `Session.flow`, `tests/unit/test_session_flow.gd`.

### `Session` — узлы

Владелец логики подключения; `Main` только связывает, спрашивает и перезагружает сцену.

- поля: `@export var config: SessionConfig`, `var flow := SessionFlow.new()`,
  `var partner: PartnerState`, `network: Node`, `level: Node`, `menu: Control`,
  `overlay: Control`, `progress: Node`, `route: CheckpointRoute`; `enum PartnerState { NONE, CHOOSING, PRESENT }`.
- сборка: `bind_network(node: Node)`, `bind_level(node: Node)`,
  `bind_ui(menu_node: Control, overlay_node: Control)`, `bind_progress(store: Node)`,
  `bind_route(checkpoint_route: CheckpointRoute)`.
- действия: `host(port: int)`, `join(address: String, port: int)`, `open_help()`,
  `close_help()`, `request_quit_to_menu()`, `quit_confirmed()`, `quit_cancelled()`,
  `choose_start(id: String)`, `confirm_start()`, `apply_command_line()`.
- запросы: `state() -> int`, `is_host() -> bool`, `needs_quit_confirm() -> bool`.
- сигналы: `state_changed(state: int, previous: int)`, `partner_changed(state: int)`,
  `session_started(start_id: String)`, `player_spawn_requested(id: int)`,
  `player_remove_requested(id: int)`, `notice_requested(key: StringName, args: Array)`,
  `return_to_menu_requested`, `start_choice_closed`, `start_options_changed(options: PackedStringArray,
  selected: String, host_farthest: String, partner_farthest: String, current: String)`.
- RPC: `request_join(farthest_id: String, finished: bool)` — `any_peer`, `call_remote`,
  `reliable`; `_apply_start_options(options, selected)` и `_apply_session_started(start_id)` —
  `authority`, `call_local`, `reliable`.

Зависит: `Network` (`hosted`, `joined`, `connection_failed`, `session_ended`, `peer_joined`,
`peer_left`, `host`, `join`, `close`, `end_session`, `close_join`, `is_online`, `is_server`),
`SessionFlow`, `SessionConfig`, `ProgressRules`, `CheckpointRoute`, `ProgressStore.record`,
`LevelRoot` (duck-typed: `sections`, `current_index`, `start_level`, `set_local_controls_locked`,
`finale_reached`). Используется: `scenes/main.tscn` (`Main`).

### `SessionConfig` — данные

`@export var connect_timeout := 10.0` (с, К4), `@export var notice_seconds := 3.0` (с),
`@export var quit_confirm_for_host := true` (Д3). Зависит: ничего; читается `Session` через
поле `config`.

### `JoinRules` — логика

- `enum Refusal { NONE, FULL, VERSION, FINISHED }`
- `static func check(protocol: int, peers: int, session_open: bool) -> Refusal` — порядок
  проверок: версия → финал → места.
- `static func refusal_key(refusal: Refusal) -> StringName`.

Зависит: `Network.PROTOCOL_VERSION`, `Network.MAX_PLAYERS`. Используется: `Network`
(`auth_callback`, `_end_reason_for_refusal`), `tests/unit/test_join_rules.gd`.

## Поток состояний / события

| из | событие | куда | кто двигает |
|---|---|---|---|
| `MAIN_MENU` | `JOIN_PRESSED` / `HELP_PRESSED` | `CONNECTING` / `HELP` | `Session.join()`, `open_help()` |
| `MAIN_MENU` | `HOST_PRESSED` → `SLOT_SELECT` → `SLOT_CHOSEN` | `STARTING` | `Session.host()` (два вызова подряд, экрана слота нет) |
| `STARTING` | `HOSTED` / `HOST_FAILED` | `IN_GAME` / `SLOT_SELECT` | `Network.hosted`, ошибка транспорта |
| `CONNECTING` | `JOINED` / `CONNECT_FAILED` | `START_WAIT` / `MAIN_MENU` | `Network.joined`, `connection_failed` |
| `START_WAIT` | `SESSION_STARTED` | `IN_GAME` | `_apply_session_started` от хоста |
| `IN_GAME` | `FINALE` | `RESULT` | `LevelRoot.finale_reached` |
| `RESULT` | `MENU_PRESSED` | `MAIN_MENU` | кнопка итога |
| любое, кроме `MAIN_MENU` | `QUIT_TO_MENU`, `HOST_ENDED`, `CONNECTION_LOST` | `MAIN_MENU` | `quit_confirmed`, `Network.session_ended` |

Подсостояние напарника у хоста: `NONE → CHOOSING` по `peer_joined`, `CHOOSING → PRESENT` по
`_apply_session_started`, `→ NONE` по `peer_left`; двигает его `Session`, а не `SessionFlow`.

## Связи

Входы: `Main` (пять `bind_*`, `apply_command_line`), `MainMenu`/`SessionOverlay` (сигналы
экранов), `Network` (шесть сигналов), `ProgressStore` и `CheckpointRoute` (прогресс).
Выходы: `state_changed`/`partner_changed`, `session_started`, `start_options_changed`,
`start_choice_closed`, `notice_requested`, `player_spawn_requested`/`player_remove_requested`
→ `Main` и оверлей; RPC хоста всем пирам; `return_to_menu_requested` → перезагрузка `Main`.
Не знает: устройства уровня (секции, чекпоинты, тревога), тексты (отдаёт ключи локализации),
транспорт (ENet/Steam — только `scripts/net`), сохранения на диск.

## Границы и слабые места

- Цикл `game_state` ↔ `net`: `JoinRules` берёт `Network.PROTOCOL_VERSION`/`MAX_PLAYERS`, а `Network` вызывает `JoinRules.check`.
- Чтение чужих полей: `_my_farthest()`/`_my_finished()` читают `progress.record.farthest_checkpoint`
  и `progress.record.finished` в обход `ProgressStore`; `_current_id()` и `_section_ids()`
  вызывают `sections()` и `current_index()` уровня по отдельности (дубль логики `Main`);
  автозагрузка `Network` используется напрямую в `apply_command_line()` и `_notice_end_reason()`.
- Дубли API: три похожих блока закрытия сети (`quit_confirmed`, `_on_menu_pressed`,
  `_on_level_finale`); `state()` дублирует `flow.state`; `host()` прогоняет `HOST_PRESSED` и
  `SLOT_CHOSEN` ради несуществующего экрана слота; `payload` заполняется, но не читается.
- `handle(QUIT_GAME)` только проверяет состояние и ничего не меняет — событие-заглушка.
- Расхождение с ТЗ: в `game-flow.md` §4 сигнал описан как `(options, current_id,
  host_farthest, partner_farthest, selected_id)`, в коде — `(options, selected, host_farthest,
  partner_farthest, current)`; `_apply_start_options` в ТЗ принимает пять аргументов, в коде —
  два, остальные берутся из локального состояния.
