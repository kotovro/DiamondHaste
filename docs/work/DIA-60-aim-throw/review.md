# DIA-60 — ревью, круг 1

Автор: reviewer
Ветка / коммит: `feature/DIA-60-aim-throw` @ `e9e4c8c` (код — `191ba46`, документация — `e9e4c8c`)
Вердикт: **нужны правки**

## Проверка запуском

Запускал сам, на текущем HEAD (`e9e4c8c`); рабочее дерево на момент запуска чистое.

```
> tools\run_tests.cmd
Overall Summary: 602 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |
Executed test suites: (73/73)
Executed test cases : (602/602)
Exit code: 0
Run dispose test resources
VALIDATION OK
```

```
> tools\run_tests.cmd res://tests/unit/test_aim_rules.gd
Statistics: 22 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED
Executed test suites: (1/1)
Executed test cases : (22/22)
Exit code: 0
VALIDATION OK
```

```
> tools\run_tests.cmd res://tests/integration/test_player_aim.gd
Statistics: 20 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED
Executed test suites: (1/1)
Executed test cases : (20/20)
Exit code: 0
VALIDATION OK
```

Примечание: коммит `e9e4c8c` — только документация (`README` модулей, `components.md` §2/§12); код и тесты те же, что в `191ba46`, на котором я сначала прогнал полный набор (результат совпал: 602/602, 0 failures). Полный набор перезапущен уже на `e9e4c8c`.

## Соответствие

### Критерии карточки (авто)

- [x] **К1** — линия от рук появляется с алмазом и не появляется без него: `test_aim_starts_on_hold_and_line_starts_at_grip`, `test_aim_does_not_start_without_diamond`; линия назначена узлу `Aim` — `test_config_is_assigned_to_aim_node_in_player_scene`. «Полупрозрачность» авто-тест проверяет только на уровне `AimConfig.alpha` (0 < α < 1); материал/цвет — на H3.
- [x] **К2** — линия совпадает с полётом на первых 8 м: `test_line_matches_flight` (допуск 0,25 м) и эталон модели `test_aim_rules::test_predict_reference_point_at_one_second`; порядок интегратора совпадает с планом (`v += g·step; v *= 1 − damp·step; p += v·step`), точки — по времени, обрезка по длине — интерполяцией.
- [x] **К3** — отпускание бросает ровно один раз, скорость равна `direction * throw_speed + UP * throw_lift` и не зависит от времени удержания: `test_release_throws_once_with_configured_speed`, `test_throw_speed_does_not_depend_on_hold_time`; старый `test_player_actions::test_throw_unchanged` переписан на press+release и проверяет, что нажатие больше не бросает — строже, не слабее.
- [x] **К4** — наклон вида меняет высоту и дальность конца линии, `forward_direction()` у камеры ведёт себя по знаку `pitch`: `test_view_pitch_changes_line_height_and_reach`, `test_forward_direction_*` в `test_player_camera`; полёт привязан к тому же направлению через К2/К3.
- [x] **К5** — линия обрывается о первый предмет слоя `world`: `test_line_stops_at_wall`, `test_aim_rules::test_truncate_*`, `test_carry_rules::test_sanitize_throw_direction_*`, контент-тест `test_host_throw_limits_cover_view_pitch`.
- [x] **К6** — без алмаза, при потере алмаза, при тревоге и при заблокированном управлении прицела нет: `test_aim_does_not_start_without_diamond`, `test_lost_item_cancels_aim_without_throw`, `test_controls_lock_cancels_aim`, `test_aim_does_not_start_when_controls_locked`; `test_action_state::test_cancel_of_held_action_emits_cancelled_without_finished`.
- [x] **К7** — отпускание без прицела ничего не делает, ввод во время «положить» не рвётся, вдвоём бросок отклонён: `test_release_without_aim_does_nothing`, `test_throw_press_is_ignored_while_putting_down`, `test_throw_release_does_not_break_putting_down`, `test_aim_does_not_start_in_coop_carry`, регресс DIA-50 `test_carry_rules::test_no_throw_or_pass_in_pair`.
- [x] **К8** — авто-часть: `test_aim_event_sets_partner_state_and_pose`, `test_player_animator_pose::test_partner_aim_pose_comes_from_aim_event`, `test_net_replication_config::test_player_replication_has_no_aiming_property`; ощущение и 150 мс — H3 у владельца (см. «Что не проверялось»).

### Контракты плана

- [x] `AimConfig`: ровно пять полей (`line_length`, `points`, `width`, `alpha`, `prediction_seconds`) → `data/aim_config.tres`; контент-тест проверяет поля, положительность, `points >= 2`, `0 < alpha < 1`, `line_length <= throw_speed * prediction_seconds`, назначение узлу `Aim`.
- [x] `AimRules`: `throw_direction(view_forward, fallback)`, `predict(start, direction, speed, lift, gravity, linear_damp, step, max_length, max_seconds, point_count)`, `truncate(path, hit_point)`, `ribbon(points, eye, width)` — сигнатуры и порядок операций совпадают; класс чистый (`RefCounted`, только `static`, без узлов/физики/`Input`/`ProjectSettings`).
- [x] `ThrowPath`: `enum CutReason { HIT, LENGTH, TIME }`, `points`/`times`/`cut_reason`, `of()`, `cut()`, `is_empty()`; времена совпадают по длине с точками; времена нужны тесту К2 и используются.
- [x] `ActionState.release()` / `is_held()` / `HELD_ACTIONS` / `&"throw"`: `start(&"throw")` не завершается нулевой длительностью, `update(60.0)` не завершает, `release()` даёт ровно один `finished`, `cancel()` — без `finished`; `release()` во время «положить» — `false`, чужое действие не рвётся.
- [x] `CarryRules.sanitize_throw_direction`: порядок из плана соблюдён (конечность/длина → запасное; нормализация; горизонталь по **присланному** направлению; подрезка вертикали и пересборка единичной горизонтали; запасное `fallback` → `Vector3.FORWARD`); тест ловит именно «почти вертикальный» вход, который после подрезки дал бы ложные 0,31.
- [x] `Player.aim_direction()` / `is_aiming()`, `PlayerCamera.forward_direction()`: есть, направления единичные, вертикаль из вида сохраняется; `view_basis()` (yaw) для движения не изменён.
- [x] `PlayerAim` API: `config`, `bind_diamond`, `is_showing`, `path`, `rebuild`; узел `Aim` — ребёнок `Player`, не `Body/Pose`; работает только у владельца; луч только в физическом кадре, приоритет 110.
- [ ] `Player._apply_aim`: RPC есть, `authority` + `call_local` + `reliable`, тело игнорирует вызов у владельца; но заявленный маршрут `bind_diamond` подменён запасным поиском по группе (см. замечания 1–2).
- [x] `Diamond.request_throw(direction)`: канал не расширен (`any_peer`, `call_local`, `reliable`), отправитель — владелец персонажа, хост проверяет `rules.throw()` и `sanitize_throw_direction`, скорость/подъём прежние, траектория не пересчитывается.
- [x] Синхронизатор персонажа и `SceneReplicationConfig` не изменены; `aiming` в репликатор не добавлен — негативный тест `test_net_replication_config`.
- [x] Новый RPC ровно один (`Player._apply_aim`); `project.godot`, `DESIGN.md`, слои физики, `scripts/net/*` не тронуты.
- [x] `throw_min_vertical`/`throw_min_horizontal` выведены из наклона вида: `camera_config.tres` `pitch_min_deg = -70`, `pitch_max_deg = +25`; `sin(-70°) = -0,94`, `cos(70°) = 0,34`; в `diamond_config.tres` `-0,95` и `0,3` покрывают законный диапазон (положительный `pitch` — вверх, проверено по `PlayerCamera`/`CameraRules`).
- [x] Изменения вне списка файлов плана: нет. `camera_config.gd` изменён только в комментариях, числа не тронуты; существующие числа `action_config.tres`/`diamond_config.tres` не менялись, только добавлены поля.

### Слои и deslop (GDScript, вручную)

- **module-cycle**: нового модуля нет; `AimRules`/`ThrowPath` используются только внутри `scripts/player/`, в `props/diamond` не протекают (`sanitize_throw_direction` живёт в `CarryRules`). Существующий цикл `player` ↔ `props/diamond` не расширен обратной зависимостью: `props/diamond` не знает `AimRules`.
- **tangle**: `PlayerAim` читает `Diamond` (числа полёта), как и `PlayerCarry`; это существующая связь, новые модули не появились. Единственный новый «боковой» маршрут — поиск алмаза по группе в `PlayerAim` (замечание 1): это не новый модульный цикл, а незаявленная связь внутри модуля.
- **field-leak**: чужие поля не пишутся; `Player.body.rotation.y` по-прежнему пишет только `PlayerMovement`; `Player.aiming` снаружи читается через `is_aiming()`; `PlayerAim` читает данные `DiamondConfig`/физику тела — по плану.
- **shallow-module**: `PlayerAim` выставляет узкий набор из плана; `path()`/`rebuild()` — запрос для тестов, как `PlayerCamera.view_distance()`; `AimRules` — четыре статических метода, все используются; `ThrowPath` — payload, как `CarryStatus`.

### Тесты

- [x] Переписанные старые тесты стали строже: `test_throw_goes_where_player_faces` теперь разводит вид и корпус и падает, если бросок снова начнёт считаться по `Body.rotation.y`; `test_throw_unchanged` проверяет, что нажатие не бросает, а отпускание бросает; `test_partner_catches_throw` добавлены проверки подъёма и зазора; `_throw_through_beam` выставляет наклон 0, не ослабляя саму проверку луча.
- [x] `skip`/`xfail` нет; полный набор — `0 skipped`.
- [ ] В новых K4/K5-тестах есть `return` после проверки `size() < 2`/`is_empty()` без провалившегося assert — см. замечание 3.
- [x] `.uid` у всех новых скриптов и тестов закоммичены, дубликатов `uid://` нет.
- [x] Новые ключи локализации — только `locale/ru.po` (`hud.action.aiming`), строк в коде нет; `hud.hint.controls` обновлён.

### Данные и документация

- [x] `data/aim_config.tres`: 8,0 / 24 / 0,04 / 0,35 / 2,0 — числа карточки; `data/diamond_config.tres` только два новых поля; `data/action_config.tres` только два новых флага (`false`/`false`).
- [x] `scripts/player/README.md`, `scripts/props/diamond/README.md`, `docs/tech/components.md` §2/§12 — в коммите `e9e4c8c`; прочитал против кода: RPC, `sanitize`, числа, `PlayerAim`, локальность линии и ограничение позднего подключения описаны верно.
- [x] План содержит точный список «Документация после реализации» (README, `components.md` §2/§12, `00-index` T-52…T-56, `CHANGELOG`, `ARCHITECTURE.md` не меняется).
- [ ] `CHANGELOG.md` — записи DIA-60 в `[Unreleased]` нет (подзадача 10, программист).
- [ ] `docs/work/DIA-60-aim-throw/STATUS.md` — не обновлён после реализации: говорит «следующий шаг — тесты, затем код» (файл ведущего).

## Замечания

| # | Файл:строка | Что не так | Правило | Адресат | Обязательно |
|---|---|---|---|---|---|
| 1 | `scripts/player/player_aim.gd:108-115` | `_resolve_diamond()` при несвязанном `bind_diamond` молча берёт первый узел группы `"diamond"`. План и README модуля описывают маршрут `Main._on_player_ready()` → `player.aim.bind_diamond(diamond)`; группового запасного пути в них нет. Это второй, незаявленный маршрут внутри модуля: `main.gd` можно сломать/забыть, линия всё равно появится, а `bind_diamond` остаётся непроверенным. | `ARCHITECTURE.md`, «Связи между объектами» и «main.gd — точка сборки»; план, «Узел `PlayerAim`»; `AGENTS.md`, «Архитектурная память» | программист | да |
| 2 | `tests/integration/test_player_aim.gd:62-63` | В `before_test` связывается только `carry.bind_diamond(diamond)`, `aim.bind_diamond(diamond)` не вызывается ни в одном тесте. Все проверки линии зелёные только благодаря запасному пути из замечания 1 — заявленный контракт `bind_diamond` тестами не выполняется. | `plan.md`, «Файлы»/«Узел `PlayerAim`»; `TEAM.md`, «Тесты пишет не тот, кто пишет код»; чек-лист «тесты не ослаблены» | тесты | да |
| 3 | `tests/integration/test_player_aim.gd:263-264, 276-277, 295-296, 390-391, 409-410` | После `_aim_path()` ветки `if ...size() < 2: return` / `is_empty(): return` завершают K4/K5-тест без провалившегося assert. Пустая или одноточечная линия делает `test_view_pitch_changes_line_height_and_reach` и `test_line_stops_at_wall` зелёными (от полностью пустой линии страхует K1, но сами K4/K5 не падают). | `TEAM.md`, «Чего не делать никогда» (не ослаблять тест); чек-лист ревью «нет `skip`/`return`-заглушек» | тесты | да |
| 4 | `scripts/player/aim_config.gd:13` | Комментарий «24 точки на 8 м — шаг точек ≈ 0,35 м» не соответствует реализации: `predict` распределяет точки по `prediction_seconds` (2 с), а предел `line_length` 8 м обрывает линию на ≈1,14 с, оставляя ≈14 точек с шагом ≈0,6 м. Та же формулировка в `plan.md` (таблица «Поля конфига `AimConfig`», строка 109). | Данные и документация должны совпадать с кодом (`AGENTS.md`); план, «Поля конфига `AimConfig`» | программист | нет (в трекер) |
| 5 | `docs/work/DIA-60-aim-throw/plan.md:398` | Строка таблицы «Esc, потеря фокуса окна → снятие без броска» расходится с `decision-02` A («Esc по-прежнему только отпускает курсор, как сейчас») и с кодом: Esc не снимает действие, прицел живёт до отпускания F (или до потери алмаза/управления). Нужно однозначно записать, что ожидается на H3. | Согласованность план/decision; `TEAM.md`, «Решения — в документах» | архитектор | нет (в трекер) |

Адресаты: `дизайнер`, `архитектор`, `тесты`, `программист`, `владелец`.

**Оценка отклонения `PlayerAim` (группа `"diamond"`).** Группа сама по себе — штатный способ, которым объекты разных сцен находят друг друга (`ARCHITECTURE.md`, «Связи между объектами»), и запрещать его в модуле персонажа нельзя. Но у этой зависимости уже есть явный маршрут `Main._on_player_ready()` → `player.aim.bind_diamond(diamond)`, описанный планом и README; групповой путь — второй, необъявленный дубль, и именно на нём держатся тесты линии. Это не «запрещённая скрытая зависимость», а **незаявленный запасной маршрут**: он маскирует ошибку точки сборки и оставляет `bind_diamond` без проверки. Лечится одной строкой в тестах (замечание 2) и удалением fallback (замечание 1); если fallback нужен для отдельных сцен — его надо объявить в README/плане как осознанное исключение.

## Что хорошо

- **Предсказание честное, а не декоративное.** `AimRules` не знает ни сцены, ни `ProjectSettings`, числа полёта приходят аргументами; эталон модели зафиксирован юнит-тестом, а К2 сравнивает точки с фактическим полётом алмаза по кадрам физики, а не «на глаз».
- **Удержание сделано в одной машине.** `ActionState.release()`/`is_held()` — маленькое расширение T-47, без второй машины состояний и без таймеров; `cancel()` остаётся отменой без эффекта, `finished` — ровно один; старые действия не сломаны.
- **Сеть не разъехалась.** Ровно один новый RPC, `authority`/`call_local`/`reliable`, синхронизатор персонажа и `SceneReplicationConfig` не тронуты (есть негативный тест); направление на хосте проверяется в заданном порядке, а числа страховки выведены из пределов наклона вида и сторожатся контент-тестом.

## Что не проверялось

- **H3 (владелец, `tools\run_local_coop.cmd 150`, два окна):** отзывчивость линии и позы на 150 мс, отсутствие «залипания» при отпускании, читаемость линии на полу/стенах/свете, линия в дверных проёмах и на углах, Alt-Tab/потеря фокуса во время прицела, подключение во время чужого прицела, ощущение дальности и высоты броска, читаемость позы напарника.
- **Настоящая доставка RPC между двумя машинами:** в сьюте один пир; тесты зовут `_apply_aim` напрямую, а объявленный режим сторожит `Script.get_rpc_config()`. Сценарий «клиент шлёт → хост видит позу» и «хост шлёт → клиент видит позу» — только H3.
- **Живой бросок под задержкой:** старт полёта из отстающей точки хвата и скачок, сглаженный интерполяцией алмаза (`minf(1, delta * 15)`), — H3.
- **Три и более игроков:** широковещание клиента рассчитано на `Network.MAX_PLAYERS = 2`; релей через хоста — отдельное решение, в этой фиче не проверялось.
- **Визуальный материал:** `TRANSPARENCY_ALPHA`, цвет, ширина на расстоянии и тени авто-тестами не проверяются — H3.
- **Защита хоста от подделки направления:** проверяется только диапазон/норма/горизонталь; подделка «правдоподобного» направления клиентом — по плану вне рамок (хост траекторию не пересчитывает).
- **`DESIGN.md`, `project.godot`, слои физики** — проверены только статически по diff: не менялись.
- **`CHANGELOG.md` и `STATUS.md`** — не обновлены; см. «Дальше».

## Дальше

- **программист:** замечание 1 (убрать групповой запасной путь; если он нужен для отдельных сцен — объявить его в `README`/плане и показать `_get_configuration_warnings()`), замечание 4 (комментарий к `points`); `CHANGELOG.md` → `[Unreleased]` → «Добавлено»: прицел броска по удержанию F, линия траектории, поза напарнику (DIA-60).
- **тесты:** замечание 2 (`host_player.aim.bind_diamond(diamond)` и `partner.aim.bind_diamond(diamond)` в `before_test`, как делает `Main` — тогда запасной путь не нужен) и замечание 3 (assert вместо `return` в guard-ветках K4/K5).
- **архитектор:** поправить в плане формулировку про 24 точки/0,35 м (та же, что в замечании 4); строка `plan.md:398` «Esc → снятие без броска» расходится с `decision-02` A («Esc по-прежнему только отпускает курсор») и с кодом — уточнить, что именно ожидается на H3; если групповой запасной путь остаётся — внести его в план/`README` как осознанное исключение.
- **ведущий:** обновить `STATUS.md` (сейчас говорит «следующий шаг — тесты»), закоммитить `CHANGELOG`; после правок — круг 2 (не больше двух), затем PR в `dev` по зелёному CI.
- **владелец:** H3 по `qa-manual.md` — два окна, 150 мс, читаемость линии и позы.

## Круг 2 (2026-12-05, коммит `35db4b7`)

Вердикт: **одобрено**. Все пять замечаний круга 1 закрыты; новых блокирующих и новых
неблокирующих замечаний нет. `CHANGELOG.md` и `STATUS.md` из «Дальше» круга 1 тоже обновлены.

### Что закрыто по замечаниям круга 1

| # | Замечание | Закрыто | Чем проверено |
|---|---|---|---|
| 1 | Групповой запасной путь алмаза в `PlayerAim` | да | `scripts/player/player_aim.gd:54-66` — `_diamond` ставится только `bind_diamond()`; `_resolve_diamond()` и его вызовы удалены. Поиск по `scripts/**` подтверждает: `get_first_node_in_group("diamond")` остался только в точке сборки `scripts/main.gd:28`, в `PlayerAim` его нет. Без связи `is_showing()` → `false`, линия не строится. `plan.md` (283-288) и `scripts/player/README.md` описывают только этот маршрут; `components.md` §12 ему не противоречит. |
| 2 | Тесты не звали `aim.bind_diamond` | да | `tests/integration/test_player_aim.gd:67-68` — `_bind_aim(host_player, diamond)` и `_bind_aim(partner, diamond)` в `before_test`, ровно как `Main._on_player_ready()`. Helper `:1018-1033` падает с внятным сообщением, если нет узла `Aim` или метода `bind_diamond`; все 20 тестов сьюта зелёные без запасного пути. |
| 3 | `return`-заглушки в K4/K5 | да | Перед пятью guard-ветками добавлен `assert_int(...).is_greater_equal(2)` с сообщением критерия: `test_player_aim.gd:269-270` (K4, горизонталь), `:285-286` (вверх), `:307-308` (вниз), `:405-406` (K5, без стены), `:427-428` (K5, со стеной). Ранний `return` остался только страховкой от падения на индексах после уже зафиксированного провала. |
| 4 | Комментарий к `points` | да | `scripts/player/aim_config.gd:13-16` — точки распределяются по `prediction_seconds` (24 на 2 с ≈0,087 с), при обрыве по `line_length` 8 м в линии ≈14 точек с шагом ≈0,6 м. Та же формулировка исправлена в `plan.md:114-120`; таблица «Поля конфига `AimConfig`» больше не обещает 0,35 м на точку. |
| 5 | Esc / потеря фокуса в плане | да | `plan.md:415-416` разводит два случая: Esc (`ui_cancel`) отпускает только курсор, прицел живёт; пропавшее без события отпускания удержание (Alt-Tab/потеря фокуса) снимается страховкой `RESET` без броска. Оба случая добавлены в H3-чеклист `plan.md:778-781`. Код не менялся — он и раньше следовал `decision-02` A. |
| — | `CHANGELOG.md` | да | `[Unreleased]`: «Изменено» — направление броска с вертикалью из вида и проверка на хосте; «Добавлено» — прицел по удержанию F, линия, поза напарнику (DIA-60). |
| — | `STATUS.md` | да | Фаза «реализовано, круг 2 ревью»; `review.md` в таблице артефактов; журнал и «Что дальше» дополнены. |

### Проверка запуском (круг 2)

Запускал сам на `35db4b7`, рабочее дерево чистое.

```
> tools\run_tests.cmd
Overall Summary: 602 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |
Executed test suites: (73/73)
Executed test cases : (602/602)
Exit code: 0
Run dispose test resources
VALIDATION OK
```

```
> tools\run_tests.cmd res://tests/integration/test_player_aim.gd
Statistics: 20 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED
Executed test suites: (1/1)
Executed test cases : (20/20)
Exit code: 0
VALIDATION OK
```

```
> tools\run_tests.cmd res://tests/unit/test_aim_rules.gd
Statistics: 22 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED
Executed test suites: (1/1)
Executed test cases : (22/22)
Exit code: 0
VALIDATION OK
```

### Что осталось

- **H3 — владелец, не агент:** `tools\run_local_coop.cmd 150`, два окна; отзывчивость линии и
  позы, читаемость, Esc как «курсор отпущен, прицел живёт», Alt-Tab (снятие без броска),
  подключение во время чужого прицела, ощущение дальности и высоты. Это по-прежнему вне
  авто-проверки, как и в круге 1.
- **Новых находок нет.** Изменения коммита `35db4b7` — только правки по замечаниям:
  `player_aim.gd` (минус запасной путь), `test_player_aim.gd` (явный bind + assert),
  комментарий `aim_config.gd`, `plan.md`, `README.md`, `CHANGELOG.md`, `STATUS.md`; данные,
  сцена, `project.godot`, `DESIGN.md` и остальной код не тронуты.

## Правка после H3 (2026-12-05, коммит `fc1e95d`)

Вердикт: **одобрено** по коду. Правка устраняет причину невидимости (тест глубины отключён,
лента шире и ярче), не ломает обрыв К5 и не ослабляет тесты; саму картинку я не видел —
headless-тесты материал не рендерят, визуальная проверка остаётся за H3/владельцем. До мержа
нужно закоммитить параллельные правки документации и комментариев (они уже лежат в рабочем
дереве, но не входят в `fc1e95d`) — иначе коммит противоречит `plan.md`/`README`.

### Что проверено

- **Diff `6287175..fc1e95d`:** только `data/aim_config.tres` (`width` 0,04 → 0,15, `alpha`
  0,35 → 0,65) и `scripts/player/player_aim.gd` (`LINE_COLOR` ярче, `no_depth_test = true`).
  Логика построения линии, луч `_first_hit`, `truncate`, RPC, сцена и тесты не менялись.
- **К5 не сломан.** `no_depth_test` — состояние материала, оно не влияет на `_first_hit()` и
  `AimRules.truncate()`: точки по-прежнему кончаются на первом попадании по слою `world`,
  `test_player_aim.gd::test_line_stops_at_wall` зелёный. Цена правки записана в параллельно
  обновляемых (пока не закоммиченных) `plan.md`/`README`/`components.md`: линия может быть
  видна **поверх** предмета, который ближе к камере, чем дуга (угол проёма, колонна), но сквозь
  стену по пути не уходит. Это визуальный риск H3, а не нарушение обрыва.
- **Тесты не ослаблены:** файлы тестов в коммите не менялись; `test_aim_config` принимает
  `width > 0`, `0 < alpha < 1` (0,15/0,65 проходят), полный набор — 602/602.
- **Визуальная видимость не проверялась мной:** headless-тесты не рендерят линию, а
  `no_depth_test`/ширина/альфа — это состояние материала. Причину невидимости правка
  устраняет по коду; «видно ли на самом деле» — H3 владельца (не-headless).
- **Числа:** 0,15 и 0,65 — заглушки в `.tres`, H2 для них не требуется; они подобраны на H3.
  Контент-тест связей (`line_length <= throw_speed * prediction_seconds`) не затронут.
- **Документация/комментарии:** в `fc1e95d` ещё старые формулировки — `plan.md` («глубина не
  отключается», ширина 4 см, alpha 0,35), `scripts/player/aim_config.gd:5-6,19,21` (4 см/0,35
  и старые дефолты), `scripts/player/player_aim.gd:8-9` («глубина не отключается»),
  `scripts/player/README.md` и `components.md` §12 (4 см/0,35). Параллельно в рабочем дереве
  уже лежат их исправленные версии (плюс `00-index.md` T-53/T-55), но они **не закоммичены**.

### Прогон

Полный набор на ветке `fix/DIA-60-aim-visibility` (в рабочем дереве уже были незакоммиченные
правки комментариев/дефолтов и документации; на прогон они не влияют — тесты и сцена берут
числа из `.tres`, а не из дефолтов `AimConfig`):

```
> tools\run_tests.cmd
Overall Summary: 602 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |
Executed test suites: (73/73)
Executed test cases : (602/602)
Exit code: 0
Run dispose test resources
VALIDATION OK
```

```
> tools\run_tests.cmd res://tests/integration/test_player_aim.gd
Statistics: 20 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED
Executed test suites: (1/1)
Executed test cases : (20/20)
Exit code: 0
VALIDATION OK
```

### Осталось

- **До мержа (ведущий/архитектор/программист):** закоммитить параллельные правки
  `plan.md`, `scripts/player/README.md`, `docs/tech/components.md`, `docs/tech/00-index.md`,
  `scripts/player/aim_config.gd` (комментарий и дефолты 0,15/0,65) и
  `scripts/player/player_aim.gd` (шапка про `no_depth_test`). В проверенном `fc1e95d` этих
  правок нет, поэтому документация коммита пока расходится с кодом.
- **H3 — владелец:** проверить, что линия читается и не «просвечивает» через углы/колонны, а
  также что 15 см и 0,65 не выглядят слишком грубо; при необходимости — решение по
  `decision-01` (проекция/маркер/камера), а не тихая правка материала.
- **Новых блокеров нет:** поведение правки корректно, тесты зелёные, К5 сохранён.
