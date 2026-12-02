# Анализ покрытия тестами — 2026-12-02

Снимок без правок кода: что есть, что покрыто, где дыры и чем мерить дальше.

## 1. Размер и распределение

- Скрипты: **78 файлов, 6106 строк** (`scripts/`), сцены — 30+ `.tscn`.
- Тесты: **55 сьютов, 397 тестов, 5911 строк** (`tests/`, включая support).
- Соотношение тест/код ≈ 1:1 по строкам — для проекта нормально, но распределение неровное:
  - «тяжёлые» сьюты: `test_carry_rules` 24, `test_section_reset_flow` 19, `test_laser_beam` 19,
    `test_durability` 18, `test_level_checkpoint` 13, `test_level_flow` 13, `test_session_flow` 12;
  - тонкие: `test_content_consequence` 1, `test_diamond_damages_crate` 2, `test_durability_look` 2,
    `test_section_content` 2, `test_input_actions` 2, `test_help_content` 2.
- Крупнейшие модули по числу функций: `Session` 42, `LevelRoot` 40, `Diamond` 38, `Network` 25,
  `Hud` 23, `PlayerCarry` 21, `CoopCarry` 20.

## 2. Граф вызовов (крупными блоками)

```
main.tscn ─ main.gd ─┬─ Session ── SessionFlow, Network, JoinRules
                     ├─ LevelRoot ─┬─ LevelFlow / SectionReset
                     │             ├─ SectionRoot ─┬─ LaserBeam ── LaserTouch, LaserAudio
                     │             │               └─ Checkpoint, TrainingCrate
                     │             ├─ SectionClock ── PathMover ── PathMotion
                     │             └─ LevelAudio / SectionAudio
                     ├─ Hud ── HudFormatter, HudMessage, HudConfig
                     ├─ ProgressStore ── SaveStorage/FileSaveStorage ── SaveFormat, ProgressRules
                     └─ Network (автозагрузка)
player.tscn ─ Player ─┬─ PlayerMovement (MovementRules, MovementModifiers)
                      ├─ PlayerCarry (CarryRules, Stamina, CarryStatus)
                      ├─ PlayerCamera (CameraRules)
                      ├─ PlayerAnimator (CarryPoseRules, UAL-клипы)
                      ├─ PlayerRagdoll, CaughtFeedback
                      └─ Diamond ── DurabilityComponent / CoopCarry / BalanceCarry
```

Почти всё общение — сигналы и `bind_*`; RPC — только в `Diamond` (10), `LevelRoot` (6),
`Session` (3), `DurabilityComponent` (3), `Network` (1), `LaserBeam` (2).

## 3. Что реально покрыто

| Подсистема | Тесты | Оценка |
|---|---|---|
| Чистая логика (RefCounted) | `carry_rules` 24, `durability` 18, `movement_rules` 12, `path_motion` 10, `progress_rules` 8, `section_reset` 9, `laser_touch` 9, `join_rules` 7, `save_format` 6 | **хорошо**, это ядро правил |
| Уровень/секции | `section_reset_flow` 19, `level_flow` 13, `level_checkpoint` 13, `section_audio` 8, `level_audio` 6 | хорошо, включая сброс и чекпоинты |
| Алмаз/несение | `diamond_carry` 9, `coop_carry` 4, `coop_carry_balance` 5, `coop_carry_contract` 8 | хорошо по логике; визуал — H3 |
| Прочность | `durability` 18, `durability_contract` 10, `look` 2 | логика хорошо, вид/звук — слабо |
| Сохранения | `progress_store` 6, `save_storage` 5, `save_format` 6 | хорошо, включая отказы |
| Сеть | `session_flow_net` 3, `join_rules` 7, `net_replication_config` 3 | только авторизация и конфиг репликации |
| Сцены/загрузка | `project_loads` 4 (компиляция скриптов, инстанцирование всех сцен, ресурсы) | смоук есть — это плюс |
| UI | `hud_formatter` 9, `localization` 7, `help_content` 2 | вид/кнопки — почти нет |
| Анимация/камера | `player_camera` 7, `carry_pose` 4, `carry_pose_rules` 5 | механика позы/камеры есть |

## 4. Дыры

### 4.1 Скрипты без прямого упоминания в тестах

Не все из них «не покрыты» (часть живёт через сцены), но внимания требуют:

- `main.gd` — сборка (`bind_*`, `_spawn_player`, `_return_to_menu`) — **0 тестов**;
- `ui/main_menu.gd` — кнопки/статусы — **0**;
- `ui/session_overlay.gd` — только контент справки, поведение панелей/кнопок — нет;
- `player/player_ragdoll.gd` — регдолл/`go_limp`/`get_up` — **0**;
- `player/player_camera.gd` — покрыт через `test_player_camera`, но не по классу (ок);
- `motion/path_rails.gd` — визуал, **0**;
- `durability/durability_audio.gd` — **0**;
- `save/save_file.gd` — **мёртвый код** после DIA-69 (`SaveFile` больше нигде не используется);
- конфиги-ресурсы (`*_config.gd`) тестами не проверяются, кроме «загружается»; часть
  значений проверяется через поведение.

### 4.2 RPC и сетевые пути

25 RPC, но по-настоящему по сокету проверена только авторизация (3 теста). Не покрыто:

- проверки отправителя (`request_report_checkpoint`, `request_report_player_touch`,
  `request_join`) при неверном/чужом id;
- отключение напарника в разных фазах (во время выбора, тревоги, финала);
- полное состояние при подключении (`_apply_full_state`) в бою, а не на старте;
- `end_session`/`HOST_ENDED`/`CONNECTION_LOST` на клиенте в игре;
- гонки: два RPC в одном кадре, повторный `report_caught` во время тревоги по сети.

### 4.3 Комбинации состояний

- `SessionFlow`: 8 состояний × 16 событий = 128 пар; валидных переходов ~40, тестов 12.
  Проверены основные пути, но не все «недопустимые» пары и повторы (`HELP` из `RESULT`,
  `FINALE` повторно, `MENU_PRESSED` из игры и т. п.).
- `LevelFlow`: 4 состояния × операции; 13 тестов покрывают основные, но не все комбинации
  «тревога × чекпоинт × финал × повторный вход».
- `JoinRules`: 2 версии × 3 числа игроков × 2 «сессия открыта» = 12 комбинаций, 7 тестов.
- `LaserBeam`: 19 тестов, но комбинации «тип цели × взвод × тревога × сброс × сеть» не таблицей.
- `DurabilityComponent`: 3 RPC и стадии; сетевые ветки — через `call_local`, не по сокету.
- Аниматор: поза проверена математически, а **выбор клипа** (`Idle/Jog/Walk/Jump` и
  «с грузом — Walk») — нет; регресс «с грузом снова бежит» тест не поймает.

### 4.4 Визуал и «ощущение»

Покрываются только H3: позы несения, пазы лазера, камера при поимке, крен пары, звук.
Автотесты их не заменяют, но могут ловить грубые регрессы (позиция кистей, выбор клипа,
наличие узлов в сцене).

## 5. Чем мерить дальше

Нативного покрытия в Godot 4.7 нет (`--help` знает только `--profiling`, GdUnit4 6.x
покрытие не считает). Предлагаю три фазы.

### Фаза 0 — статический «манифест покрытия» (дёшево, в CI уже сейчас)

Тест-контент (`test_coverage_manifest.gd`):
- каждый `.gd` в `scripts/` либо упомянут в тестах/сценах, либо в явном allowlist
  (`dev/*`, мёртвый код — удалить);
- каждый публичный `func` имеет хотя бы одно упоминание в тестах или в allowlist;
- каждый `@rpc` имеет тест, упоминающий его имя.

Это не %, но ловит «новый скрипт без теста» и мёртвый код (`save_file.gd` уже поймал бы).

### Фаза 1 — табличные тесты на комбинации (максимальная отдача)

Для чистых машин — матрицы «состояние × событие» с ожидаемым результатом:
`SessionFlow` (все 128 пар), `LevelFlow`, `JoinRules`, `CarryRules`, `Durability`,
`PathMotion` (границы времени), `SaveFormat` (статусы). Это поднимет покрытие ветвей
сильно и без инструментирования.

### Фаза 2 — динамическое покрытие строк (кастомный тулинг)

Godot не отдаёт hit-строки. Варианты:
1. **Инструментирование копии проекта:** `tools/coverage.py` копирует проект в temp,
   в каждый `scripts/**/*.gd` вставляет в начало функций/ветвей вызов
   `Coverage.hit("file", line)`; автозагрузка `Coverage` пишет JSON; тесты гоняются в копии;
   отчёт по `scripts/` (без `addons/`, `tests/`). Плюс: настоящие строки/ветви. Минус:
   медленно, нужна аккуратность с отступами (`if/elif/else`, `match`).
2. **Функциональное покрытие через профилировщик:** `--profiling` даёт сэмплы функций в
   редакторе, не в CLI — для CI не годится.
3. **Трассировка по `Callable`** невозможна без правок движка.

Реалистичный порядок: Фаза 0 → Фаза 1 → Фаза 2 (инструментирование) как отдельный
инструмент с отчётом `coverage.json/html`.

## 6. Ближайшие действия (без кода)

1. Удалить `scripts/save/save_file.gd` (мёртвый) — либо вернуть в `SaveStorage`-схему.
2. Добавить тесты: `MainMenu`/`SessionOverlay` (кнопки, busy/error), `PlayerRagdoll`
   (go_limp/get_up), `PathRails` (меши по travel), `DurabilityAudio` (событие → звук).
3. Табличные матрицы `SessionFlow`/`LevelFlow`/`JoinRules`.
4. Тест выбора клипа аниматора: «с грузом и движется → Walk», «без груза → Jog».
5. Затем — `tools/coverage.py` (Фаза 2) и отчёт в CI.

## 7. Итог

Для 6 тысяч строк 397 тестов — это не «мало», но покрытие **неравномерное**: правила и
сбросы покрыты хорошо, а сборка (`Main`), UI, регдолл, сетевые RPC и выбор анимаций —
почти нет. Ощущение «мало тестов» верное для **сетевых и UI-путей**, а не для логики.

## 8. Обновление 2026-12-03

Закрыто (тесты 446 вместо 397):

- Фаза 1 для правил: таблицы всех 128 пар `SessionFlow`, всех операций `LevelFlow` из
  каждого состояния, всех комбинаций `JoinRules`.
- §6 п. 2: `MainMenu`, `SessionOverlay`, `PlayerRagdoll`, `PathRails`, `DurabilityAudio`.
- §6 п. 4: выбор клипа аниматора (`test_player_animator`).
- Конвейер тестов стал кросс-платформенным (`tools/run_tests.py`, Python 3), CI гоняет его
  на Windows и Linux.

Открыто: `save_file.gd` — мёртвый код (п. 1 §6), сетевые RPC §4.2, динамическое покрытие
§5 (Фаза 2, `tools/coverage.py`), `main.gd` и `session_overlay` шире, чем проверено.

