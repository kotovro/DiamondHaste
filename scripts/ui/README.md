# Интерфейс — `scripts/ui/`

Слой вида и текста: HUD, меню подключения и оверлеи сессии. Модуль показывает состояние,
переводит ключи локализации и отправляет намерения сигналами; игровых правил и сети здесь нет.

## Файлы

| Файл | Класс и слой | Роль |
|---|---|---|
| `hud.gd` | `Hud` (`Control`), узел вида | Прочность алмаза, выносливость, равновесие, лента событий, затемнение сброса |
| `hud_durability_scale.gd` | `HudDurabilityScale` (`HBoxContainer`), узел вида | Шкала прочности: значок алмаза и деления или плавная полоса (DIA-71) |
| `hud_durability_icon.gd` | `HudDurabilityIcon` (`Control`), узел вида | Значок алмаза, рисуется кодом; трещины по числу погасших делений |
| `hud_config.gd` | `HudConfig` (`Resource`), данные | Тайминги, порог и цвета HUD, вид шкалы прочности; `data/hud_config.tres` |
| `hud_formatter.gd` | `HudFormatter` (`RefCounted`), логика | Правила текста: какой ключ и какие аргументы; без `tr()` и узлов |
| `hud_message.gd` | `HudMessage` (`RefCounted`), данные | Ключ, аргументы и канал сообщения |
| `main_menu.gd` | без `class_name`, `Control`, узел | Меню: хост, подключение по адресу, справка, статус |
| `session_overlay.gd` | без `class_name`, `Control`, узел | Справка, подтверждение выхода, итог, выбор старта, знак напарника |

## Классы и API

### `Hud` — узел вида (`Control`; своей сцены нет, определён в `scenes/main.tscn`, узел `UI/HUD`)

- `bind_diamond(diamond: Diamond) -> void` — подписка на `durability_changed`, `picked_up`,
  `put_down`, `passed`, `thrown`, `caught`, `damaged`, `destroyed`, `coop_joined`,
  `coop_left`, `balance_changed`, `balance_stage_changed`, `balance_lost`; сразу читает
  `durability_value` и `max_durability()`.
- `bind_status_source(source: Node) -> void` — утиный контракт T-31: сигнал
  `status_changed(status: CarryStatus)` и метод `status() -> CarryStatus` для первого снимка.
- `bind_actions(source: Node) -> void` — утиный контракт T-31 для подсказки действия (DIA-58):
  сигнал `action_changed(snapshot)` и метод `snapshot() -> ActionSnapshot` для первого снимка.
  Подключён только к своему персонажу (`Main`): подсказка — локальному игроку.
- `bind_level(source: Node) -> void` — `reset_scheduled(delay)` и `section_reset(section_id)`.
- `bind_progress(store: Node) -> void` — `checkpoint_recorded(index, checkpoint_id, record_changed)`.
- `show_event(key: StringName) -> void` — служебное сообщение в ленту (например `ui.save.error`).
- Своих сигналов нет. Виджеты — по `%`: `DurabilityScale`, `StaminaPanel`, `StaminaBar`,
  `StaminaHint`, `EventLabel`, `ResetFade`, `BalancePanel`, `BalanceBar`.
- Зависит от `Diamond`, `CarryStatus`, `ActionSnapshot`, `CoopCarry.Stage`, `HudConfig`,
  `HudFormatter`, `HudMessage`, `multiplayer` (свой peer id). Использует `Main`.

### `HudConfig` — данные (`Resource`)

- `event_seconds := 2.5`, `low_stamina_ratio := 0.25`, `normal_color := Color(1, 1, 1)`,
  `low_color := Color(1, 0.35, 0.3)`, `balance_critical_color := Color(1, 0.3, 0.2)`,
  `fade_seconds := 0.4`. Ни от чего не зависит; читают `Hud` и `HudFormatter`.
- Шкала прочности (DIA-71): `durability_smooth := false` (true — плавная полоса),
  `durability_segments := 5`, цвета `durability_filled_color`, `durability_empty_color`,
  `durability_icon_color`. Читает `HudDurabilityScale`.

### `HudDurabilityScale` — вид (`HBoxContainer`)

- `static filled_segments(current, maximum, segments) -> int` — сколько делений горит:
  деление — доля 1/segments, при нуле прочности — 0, у живого алмаза — минимум 1.
- `setup(config: HudConfig) -> void` — собрать вид: значок и деления либо плавную полосу.
- `show_value(current, maximum) -> void` — обновить шкалу и число трещин на значке.
- `filled_count()`, `segment_count()`, `segment_color(index)`, `icon_damage()`,
  `is_smooth()`, `bar_value()` — для тестов и отладки.
- Зависит от `HudConfig`, `HudDurabilityIcon`; используется `Hud`, тесты
  `test_hud_durability_scale.gd`, `test_hud_durability_view.gd`.

### `HudDurabilityIcon` — вид (`Control`)

- `base_color`, `outline_color`, `crack_color`, `damage_level: int` (сколько делений
  погасло — столько трещин, не больше `MAX_CRACKS`).
- Рисуется кодом (`_draw`), без текстуры: заглушка до арта; зависимостей нет.

### `HudFormatter` — логика (`RefCounted`)

- `static from_config(source: HudConfig, local_id: int) -> HudFormatter`, `config() -> HudConfig`,
  `set_local_id(peer_id: int) -> void`.
- `who(peer_id: int) -> StringName` — `ui.role.you`, `ui.role.host` (id 1), иначе `ui.role.player_2`.
- `stamina_hint(carrying, ratio, min_ratio_to_pick_up, coop := false) -> HudMessage`.
- `action_hint(action_id: StringName, active: bool) -> HudMessage` — подсказка идущего действия
  (DIA-58), `null` — показывать нечего. Ключи `hud.action.putting_down` (укладка) и
  `hud.action.aiming` (прицел броска, DIA-60); мгновенное «взять» (0 с) подсказки не получает.
- `durability(current, maximum) -> HudMessage` — процент через `roundi`.
- Лента: `picked_up`, `put_down`, `thrown`, `caught`, `destroyed`, `damaged`,
  `checkpoint(number)`, `passed(from_id, to_id)` (три варианта ключа по локальному id).
- Зависит от `HudConfig`, `HudMessage`; используется `Hud`, тест `test_hud_formatter.gd`.

### `HudMessage` — данные (`RefCounted`)

- `enum Channel { FEED, DURABILITY, HINT }`; поля `key: StringName`, `args: Array`, `channel`.
- `static of(message_key, message_args := [], message_channel := Channel.FEED) -> HudMessage`
  (аргументы копируются через `duplicate()`).

### Меню и оверлей — узлы без `class_name`

- `main_menu.gd`: сигналы `host_requested(port)`, `join_requested(address, port)`,
  `help_requested`; `set_busy(busy: bool, message := "")`, `show_error(message: String)`.
  Зависит от `Network.DEFAULT_PORT` (автозагрузка), ключей `ui.menu.*`; используется `Session`.
- `session_overlay.gd`: сигналы `help_closed`, `quit_confirmed`, `quit_cancelled`,
  `menu_pressed`, `start_selected(id)`, `start_confirmed`;
  `apply_state(state: int, partner: int, is_host := false)`, `show_quit_confirm()`,
  `hide_quit_confirm()`, `show_start_choice(options, selected, host_farthest,
  partner_farthest, current, is_host)`, `hide_start_choice()`,
  `show_notice(key: StringName, args := [])`, `local_address() -> String`.
  Зависит от `SessionFlow.State`, `Session.PartnerState`, `IP`, группы `main_menu`.

## Как связывается с игрой

`Main._ready()` — точка сборки: `hud.bind_diamond(diamond)`, `hud.bind_level(level)`,
`hud.bind_progress(progress)`; в `_on_player_ready()` для своего персонажа —
`hud.bind_status_source(player.carry)` и `hud.bind_actions(player.actions)` (узел `Actions`
персонажа, DIA-58). `Main` же переключает `hud.visible` по состоянию
сессии и сам заполняет `$UI/HUD/Status` (`ui.status`, `ui.role.host`/`ui.role.client`).
`Session.bind_ui(menu, overlay)` соединяет сигналы меню и оверлея; `Session.notice_requested`
идёт в `overlay.show_notice`, `partner_changed` — в `overlay.apply_state`;
`overlay.start_selected`/`start_confirmed` вызывают `session.choose_start()`/`confirm_start()`.

HUD читает только снимки: `CarryStatus` из `status_changed` (никаких чтений полей
`PlayerCarry`) и `ActionSnapshot` из `action_changed` — по нему `HudFormatter.action_hint()`
даёт подсказку действия. Тайминг затемнения приходит событием `reset_scheduled(delay)`,
а числа (`fade_seconds`) — из `HudConfig`.

Текст: в сценах в `text` лежат ключи (`scenes/ui/main_menu.tscn`: `text = "ui.menu.title"`),
их переводит сам Godot; в коде перевод — только на границе вида: `Hud._text()` делает
`tr(message.key)`, переводит аргументы-`StringName` и подставляет числа через `%`.
`HudFormatter` переводов не делает и возвращает ключи. Ключи: `ui.*` — меню и сессия,
`hud.*` — игра (`hud.stamina.*`, `hud.event.*`, `hud.durability`), файл `locale/ru.po`.

## Границы и слабые места

- `Hud` знает конкретные классы: `Diamond` (типизированный параметр и 13 сигналов),
  `CarryStatus`, `CoopCarry.Stage.CRITICAL`, `HudConfig`, `HudFormatter`, `HudMessage`.
  `bind_level`/`bind_progress` принимают `Node`, но ждут конкретные имена сигналов.
- `HudMessage.channel` заполняется, но нигде не читается: `Hud._show_event()` всегда пишет
  в `event_label`, а `HINT`/`DURABILITY` дублируют прямые обработчики — поле без потребителя.
- `HudFormatter.config()` в проекте не вызывается.
- Имя `bind_level` есть у `Hud`, `Session`, `SectionRoot`, `SectionAudio`, `LevelAudio`,
  `CaughtFeedback`, `PlayerRagdoll` с разными сигнатурами и смыслом.
- `main_menu.gd` и `session_overlay.gd` без `class_name`: `Session` держит их как `Control`
  и зовёт `set_busy`/`show_error` через `has_method`, а `apply_state`/`show_quit_confirm` —
  по имени без проверки.
- `Hud._ready()` молча подставляет `HudConfig.new()`, если `config` не задан: числа тогда
  не из `data/hud_config.tres`.
- `Hud.show_event(key)` не принимает аргументов — сообщения с подстановкой идут только
  через меню (`Session.notice_requested`).
- Русских строк в `.gd` модуля нет — все тексты по ключам; в сценах в `text` — ключи.
