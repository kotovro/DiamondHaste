# Сеть — `scripts/net/`

Создание подключения, допуск в сессию и её конец, а также роль машины «хост/клиент» для
узлов. Единственное место, где выбирается транспорт; геймплей видит только `multiplayer`,
RPC, сигналы этого модуля и `Authority` (`docs/tech/game-flow.md` §5, `docs/tech/latency.md`).

## Файлы

| Файл | Класс и слой | Роль |
|---|---|---|
| `network.gd` | без `class_name`, `Node`, автозагрузка `Network` | хост/клиент, авторизация `SceneMultiplayer`, сигналы сессии, причина конца |
| `authority.gd` | `Authority` — логика (`RefCounted`) | роль машины в сети конкретного узла: `is_host(node) -> bool` |

Автозагрузка объявлена в `project.godot`: `Network="*uid://h35u3fgidm8c"` (UID скрипта) —
глобальное состояние, разрешённое `ARCHITECTURE.md`. `Authority` — не автозагрузка и не
транспорт: экземпляр передаётся узлу через `bind_authority(value: Authority)`.

## Классы и API

### `Authority` — `authority.gd`

Роль машины в сети узла. `is_host(node: Node) -> bool` читает `node.multiplayer.is_server()`:
`Node.multiplayer` — API именно того поддерева, где живёт узел (в `NetPair` у каждого корня свой
`SceneMultiplayer`), поэтому автозагрузка или синглтон здесь недопустимы. Узлы-потребители
(`Diamond`, `LaserBeam`, `DurabilityComponent`, `LevelRoot`, `Main`) держат поле
`_authority: Authority = Authority.new()` и сеттер `bind_authority(value: Authority)`;
в тестах подменяется `FakeAuthority` (`tests/support/fake_authority.gd`). Граница: `Authority`
не выбирает транспорт, не знает про RPC и не управляет соединением — это только вопрос «хост ли
эта сеть для узла». Зависит от `MultiplayerAPI` узла; используется игровыми узлами и тестами
`tests/unit/test_authority.gd`, `tests/integration/test_authority_branches.gd`,
`tests/integration/test_authority_net.gd`.

### `Network` — «единственная автозагрузка»: транспорт, авторизация, конец сессии.

Сигналы: `hosted`, `joined`, `connection_failed`, `server_disconnected`,
`peer_joined(id: int)`, `peer_left(id: int)`, `session_ended(reason: int)`.

Константы: `DEFAULT_PORT := 24680`, `MAX_CLIENTS := 1`, `MAX_PLAYERS := 2`,
`PROTOCOL_VERSION := 1`, `AUTH_TIMEOUT := 3.0`, `SESSION_END_GRACE := 0.25`.

`enum EndReason { NONE, LEFT, HOST_ENDED, CONNECTION_LOST, CONNECT_FAILED, REFUSED_FULL,
REFUSED_VERSION, REFUSED_FINISHED }`.

Поля: `last_end_reason: EndReason` (читается один раз), `session_open := true`
(хост закрывает на финале); приватные `_auth_sent`, `_join_protocol`, `_host_ended`,
`_end_timer`.

Методы: `host(port: int = DEFAULT_PORT) -> Error`,
`join(address: String, port: int = DEFAULT_PORT, protocol: int = PROTOCOL_VERSION) -> Error`,
`close_join() -> void`, `close() -> void`, `end_session() -> void`, `is_online() -> bool`,
`is_server() -> bool`, `take_end_reason() -> EndReason`. Приватные:
`_scene_api() -> SceneMultiplayer`, `_on_auth_callback(id, data)`,
`_server_accept_or_refuse(id, message)`, `_client_finish_or_abort(id, message)`,
`_end_reason_for_refusal(refusal) -> EndReason`, `_auth_payload(protocol) -> PackedByteArray`,
`_parse_message(data) -> Dictionary`, `_finish_end_session()`, RPC `_apply_host_ended()`
(`authority`, `call_remote`, `reliable`) и обработчики сигналов `multiplayer` /
`SceneMultiplayer`.

Зависит от: `JoinRules` (`scripts/game_state/join_rules.gd`) — решение о допуске;
`ENetMultiplayerPeer`, `SceneMultiplayer`, `OfflineMultiplayerPeer`. Используется: `Main`
(`session.bind_network(Network)`), `Session` (все сигналы и `close_join`),
`JoinRules`/`main_menu` (`PROTOCOL_VERSION`, `MAX_PLAYERS`, `DEFAULT_PORT`),
`NetPair` (`tests/support/net_pair.gd`). `Authority` из этого же модуля используется
компонентами и игровыми узлами; `Network` от них не зависит.

## Формат / протокол

- **Транспорт** выбирается только здесь: сейчас `ENetMultiplayerPeer`
  (`create_server(port, MAX_CLIENTS + 1)` — третий должен получить ответ «заполнено», а не
  молчаливый отказ; `create_client`). Steam (`SteamMultiplayerPeer`) подключается в этом же
  файле, остальной код не меняется.
- **Авторизация** (`SceneMultiplayer`): в `host`/`join` ставятся `auth_callback =
  _on_auth_callback` и `auth_timeout = AUTH_TIMEOUT`. Клиент в `peer_authenticating` шлёт
  `send_auth(id, {"protocol": PROTOCOL_VERSION})` один раз (`_auth_sent`). Хост в
  `_on_auth_callback` зовёт `JoinRules.check(protocol, peers + 1, session_open)` (порядок:
  версия → финал → места) и **всегда** отвечает `{"ok": bool, "refusal": int}`. При допуске
  — `complete_auth(id)`; при отказе `complete_auth` не зовётся и связь не рвётся: закрывается
  сам клиент по ответу. Отказ до `peer_connected` — отклонённый не получает спавнов и
  полного состояния.
- **RPC:** единственный — `_apply_host_ended` (`authority`, `call_remote`, `reliable`).
  Путь `/root/Network` у автозагрузки; в `NetPair` под каждым корнем свой экземпляр с именем
  `Network`, поэтому пути совпадают. `Network` берёт API только через `multiplayer` узла.
- **`end_session()`:** `_host_ended = true`, `session_open = false`, при живых пирах —
  `_apply_host_ended.rpc()`, затем `Timer` на `SESSION_END_GRACE` → `close()` и
  `session_ended(LEFT)`; клиент по RPC получает `HOST_ENDED`.
- **`last_end_reason`:** выставляется при отказе (`REFUSED_*`), обрыве (`CONNECTION_LOST`
  без `_apply_host_ended`), уходе хоста (`HOST_ENDED`), неудаче (`CONNECT_FAILED`),
  отключении пира на хосте (`LEFT`); `take_end_reason()` читает и сбрасывает в `NONE`.
- **Имитации задержки и `_ping/_pong` в файле нет.** `latency.md` §3–4 (`LatencySimulator`,
  `set_latency`, `--lag*`, `ping_measured`, `get_ping_ms`) не реализованы: каталог
  `scripts/net/latency/` отсутствует. Сейчас задержка — только внешний
  `tools/lag_proxy.py` (`run_local_coop.cmd 150`, клиент на порт 24681), код о ней не знает.

## Связи

Входы: `host`/`join`/`close`/`close_join`/`end_session` от `Session`; сигналы движка
`peer_connected`, `peer_disconnected`, `connected_to_server`, `connection_failed`,
`server_disconnected`, `peer_authentication_failed`. Выходы: `hosted`, `joined`,
`connection_failed`, `server_disconnected`, `peer_joined`, `peer_left`, `session_ended`,
`take_end_reason()`. Модуль не знает геймплей, сцены, прогресс и состояния сессии — их
разбирает `Session`; не знает он и о UI.

## Границы и слабые места

- `latency.md` §3–4 не реализованы: нет полей `latency`/`set_latency`, разбора `--lag`,
  RPC `_ping`/`_pong` (оба `unreliable`), `ping_measured`/`get_ping_ms`, `NetOverlay`.
  Документация описывает модуль, которого в `scripts/net/` нет.
- Нет `CONNECT_TIMEOUT`: `game-flow.md` §5 называет `Network.CONNECT_TIMEOUT`, но тайм-аут
  подключения в файле не заведён; `SessionConfig.connect_timeout` объявлен, однако в
  `scripts/` нигде не читается.
- `_on_peer_authentication_failed` только печатает: клиент, не дождавшийся ответа
  (`auth_timeout`), не получает ни `connection_failed`, ни `session_ended`, хотя
  `game-flow.md` §5 обещает `CONNECT_FAILED`.
- `last_end_reason` не сбрасывается в `host()`/`join()`: причина прошлой сессии может
  попасть в меню новой, пока её не заберут через `take_end_reason()`.
- `_host_ended` не сбрасывается в `close()` (только в `host`/`join`), а `_finish_end_session`
  всегда сообщает `LEFT` — по хосту и по клиенту причина «хост ушёл» различается только
  через RPC.
- `host()` и `join()` дублируют настройку `auth_callback`/`auth_timeout`; `peer_joined` и
  `peer_left` испускаются на обеих сторонах, роль фильтрует потребитель (`Session`).
- `Authority` лежит в `net/` рядом с `Network`, но транспортом не является и в автозагрузку не
  входит: `components/` и `props/` получают его через `bind_authority`, чтобы не знать о
  `Network`; `Network` и `Authority` напрямую на потребителей не ссылаются. Ребро
  `components/ → net/` вместе с известной цепочкой `net/ → game_state/ → level/ → components/`
  замыкает межпапочный цикл — он зафиксирован в `ARCHITECTURE.md`, «Известный долг».
