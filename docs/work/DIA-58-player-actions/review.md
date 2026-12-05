# DIA-58 — ревью, круг 1 (ретроспективное)

Автор: reviewer
Ветка / коммит: PR #9 влит в `dev` коммитом `3b5d108` (родитель `5f77d2a`); ревью — ветка
`docs/DIA-58-retro-review` @ `6c34380` (от `origin/dev`)
Дата: 2026-12-05
Вердикт: **нужны правки** — 2 блокирующих и 6 неблокирующих замечаний. Все они — в долг:
PR #9 уже в `dev`, слияние ретроспективным ревью не отменяется.

Ревью **ретроспективное**: правило «ревью до слияния» (`docs/agents/TEAM.md:98-100`)
нарушено — PR #9 слит без `review.md`. Проверен диапазон `git diff 5f77d2a..3b5d108`;
история ветки фичи — `origin/feature/DIA-58-player-actions` (`c081d90` карточка/H1,
`97bbffe` план/H2, `9812377` тесты до реализации, `76c26b0` реализация).

## Проверка запуском

```
> cd D:\Repositories\DiamondHaste-dia58-review
> tools\run_tests.cmd res://tests/integration/test_player_actions.gd
Overall Summary: 9 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |
Executed test cases : (9/9)
Exit code: 0
VALIDATION OK

> tools\run_tests.cmd res://tests/unit
Overall Summary: 227 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |
Executed test cases : (227/227)
VALIDATION OK

> tools\run_tests.cmd res://tests/integration/test_hud_action_hint.gd
Overall Summary: 3 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |
VALIDATION OK

> tools\run_tests.cmd res://tests/integration/test_player_animator_pose.gd
Overall Summary: 4 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |
VALIDATION OK

> tools\run_tests.cmd res://tests/integration/test_section_reset_flow.gd
Overall Summary: 19 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |
VALIDATION OK

> tools\run_tests.cmd res://tests/integration/test_player_animator.gd   → 4/4, VALIDATION OK
> tools\run_tests.cmd res://tests/integration/test_carry_pose.gd         → 4/4, VALIDATION OK
> tools\run_tests.cmd res://tests/integration/test_diamond_carry.gd      → 9/9, VALIDATION OK
> tools\run_tests.cmd res://tests/integration/test_status_events.gd      → 5/5, VALIDATION OK
> tools\run_tests.cmd res://tests/integration/test_player_movement.gd    → 8/8, VALIDATION OK
```

Запускал `tools\run_tests.cmd` **своего worktree**: абсолютный путь
`D:\Repositories\DiamondHaste\tools\run_tests.cmd` подставляет `ROOT` из основного
чекаута (`tools/run_tests.py:ROOT`), а он сейчас на другой ветке и с локальными правками.
Полный `res://tests` в worktree не гонял (по заданию не обязателен; первый прогон долгий).
На слиянии полный прогон был зелёным: **498/498** — зафиксировано в
`docs/work/DIA-1-camera-clip/review.md:17`.

Оговорка по среде: в свежем worktree нет gitignored `*.glb` (`.gitignore:23`), без них
Godot не импортирует `player_animator.gd` (`preload("res://assets/models/animations/
ual_standard.glb")`): первый прогон дал
`SCRIPT ERROR: Could not preload resource file "res://assets/models/animations/
ual_standard.glb"` и `VALIDATION FAILED: script errors during import`. Я скопировал
3D-исходники из основного чекаута (они в `.gitignore` и в diff не попадают), после этого
импорт и все прогоны выше — зелёные.

## Соответствие

- [x] К1 → `test_player_actions::test_pick_up_is_instant`; К2 →
      `test_action_state::test_start_free_and_reject_when_busy`,
      `test_player_actions::test_other_actions_are_blocked_while_putting_down`; К3 →
      `test_player_actions::test_put_down_takes_config_time_and_places_in_front`; К4 →
      `test_action_state::test_cancel_emits_reason_and_snapshot_keeps_it` +
      `test_player_actions::test_{move,jump,controls_lock}_cancels_put_down`; К5 →
      `test_pass_unchanged`, `test_throw_unchanged`, `test_diamond_carry` (9/9).
- [x] К6–К8 — H3: 18 ручных проверок в `qa-manual.md` (два окна, `run_local_coop.cmd 150`),
      включая позу, подсказку и отмену под задержкой.
- [x] Контракты плана: `ActionConfig` (8 полей), API/сигналы/enum `ActionState`,
      `ActionSnapshot.of`, сигналы и `snapshot()` у `PlayerActions`, `Hud.bind_actions`,
      узел `Actions` в `player.tscn`, гейт ввода в `PlayerCarry`, ключ
      `hud.action.putting_down` — на месте.
- [x] Сеть: новых `@rpc`/`rpc_id`, реплицируемых полей и автозагрузок в diff нет (единственное
      упоминание `request_level.rpc_id(1)` — контекст существующей строки); `project.godot`
      не тронут; существующие `request_pick_up`/`request_put_down` — как были.
- [x] `DESIGN.md` не тронут; числа существующих `data/*.tres` не менялись; новых текстов
      строкой нет — только ключ и `tr()`. `.uid` ко всем новым скриптам/тестам приложены,
      выдуманных `uid://` в сценах нет.
- [x] Тесты не ослаблены: `test_localization` только расширен; единственная правка теста
      после реализации (`bf3929d`) — совместимость с API Godot 4.7 (`Script.has_method` →
      `get_script_method_list`), не ослабление.
- [~] Изменения вне списка файлов плана объяснены: `scripts/main.gd` (в плане ошибочно
      указан `scenes/main.tscn` — `bind_actions` вызывается из точки сборки),
      `qa-manual.md` (артефакт тест-инженера по регламенту) и
      `test_player_animator_pose.gd` (имя `test_player_animator.gd` занято DIA-65).
- [ ] Документация модулей не совпадает с кодом — см. замечание 2; журнал `[Unreleased]`
      без записи — см. замечание 8.

### Архитектурные границы (deslop-please вручную, GDScript)

- `module-cycle` — нет: новые классы в `scripts/player/`, `ui` зависит от снимка `player/`
  (`ui → player` разрешено картой `ARCHITECTURE.md:56`), обратной зависимости нет.
- `tangle` — `PlayerAnimator` знает `ActionSnapshot` и узел `Actions` внутри своего модуля,
  HUD знает только снимок по контракту T-31, а не внутренности машины.
- `field-leak` — **есть**: `PlayerAnimator` пишет `Player.pose` каждый кадр
  (`player_animator.gd:99-100`), затирая позу `CaughtFeedback` (замечание 1).
- `shallow-module` — нет: `PlayerActions` выставляет 5 методов и 3 сигнала, это контракт
  плана; потребители — `PlayerCarry`, `PlayerAnimator`, `Hud`, `Main`.

## Замечания

| # | Файл:строка | Что не так | Правило | Адресат | Обязательно |
|---|---|---|---|---|---|
| 1 | `scripts/player/player_animator.gd:97-100` | `_apply_action_crouch()` каждый кадр присваивает `player.pose.rotation` (при `weight = 0` — `Vector3(0,0,0)`) и `position`, затирая наклон позы поимки, который `CaughtFeedback` пишет один раз по событию в `player.pose.rotation.z` (`caught_feedback.gd:49-50`). Одноразовая проверка скриптом вне репозитория на живой сцене: сразу после `alarm_started` z = 28°, через 3 кадра z = 0° при `is_showing = true` — «нелепая поза» пойманного (DIA-10/К9) пропала. Существующий `test_section_reset_flow.gd:303-308` этого не ловит: проверяет наклон в том же кадре. | `ARCHITECTURE.md`, «Композиция» и `AGENTS.md`, `field-leak`: компонент не владеет полем чужой ответственности | программист | да (в трекер) |
| 2 | `scripts/player/README.md:10-27,82-85`; `scripts/ui/README.md:23-30,95-97` | README модулей не обновлены: в `player/README.md` нет файлов/классов `player_actions.gd`, `action_state.gd`, `action_snapshot.gd`, `action_config.gd` и зависимости `PlayerAnimator` от `ActionSnapshot`/`PlayerActions`; в `ui/README.md` нет `Hud.bind_actions`, `HudFormatter.action_hint` и вызова `hud.bind_actions(actions)` из `Main`. | `AGENTS.md`, «Архитектурная память»: «Шаг не считается готовым, пока документация не совпадает с кодом» (в DIA-1 это же было блокирующим — `docs/work/DIA-1-camera-clip/review.md`) | программист | да (в трекер) |
| 3 | `scripts/player/player_carry.gd:157` (и мёртвая ветка `:185`) | «Взять» обходит машину: `pick_up()` вызывается напрямую, хотя `ActionState` умеет `pick_up` с `pick_up_seconds`. Поэтому обещание `decision-01` «вернуть вес взятию — одна правка числа в конфиге, без правок кода и тестов» не выполняется: число в `.tres` ничего не изменит, а план («RPC»: `request_pick_up` по `finished(pick_up)`) разойдётся с кодом. Докстринг `player_carry.gd:14-16` при этом утверждает, что «взять» идёт через машину. | `plan.md`, «RPC» и `decision-01.md`, «Ответ владельца» | программист | нет (в трекер) |
| 4 | `scripts/player/action_config.gd:29`; `tests/unit/test_action_config.gd:61` | `move_speed_multiplier` не читает ни один скрипт (поиск по `*.gd` — только объявление и тест на значение в `.tres`): поле обещает замедление, но ни на что не влияет. | `ARCHITECTURE.md`, «Данные»: числа баланса — в конфиге, который реально читается; `plan.md`, «Поля конфига `ActionConfig`» | программист | нет (в трекер) |
| 5 | `scripts/player/player_animator.gd:14-18` | Тайминги, глубина приседа и углы наклона позы-заглушки зашиты константами в коде, тогда как аналогичные числа позы несения лежат в `data/carry_pose_config.tres` (`CarryPoseConfig`). | `ARCHITECTURE.md`, «Данные»: числа для баланса — в `.tres`, а не в константах; чек-лист ревьюера, «Данные и тексты» | программист | нет (в трекер) |
| 6 | `tests/integration/test_player_actions.gd` (нет теста); `player_actions.gd:95`; `tests/unit/test_action_state.gd:132` | Правило `LOST_ITEM` проверено только прямым `cancel(LOST_ITEM)` в юните; путь `PlayerActions._cancel_reason` («потерял алмаз во время укладки») не покрыт ни одним тестом. План требовал отмену по каждому правилу, включая `LOST_ITEM`. | `plan.md`, «Тесты»: «отмена по каждому правилу (`MOVE`, `JUMP`, `LOCKED`, `LOST_ITEM`) с причиной в снимке» | тесты | нет (в трекер) |
| 7 | `tests/integration/test_player_actions.gd:11-12`; `tests/unit/test_action_state.gd:4-7`; `tests/integration/test_player_animator_pose.gd:10-11` | Комментарии утверждают, что машина/узел «ещё не реализованы» и тест «падает по понятной причине». После реализации это неверно и вводит читателя в заблуждение. | `AGENTS.md`, «Архитектурная память»: документация должна совпадать с кодом | тесты | нет (в трекер) |
| 8 | `CHANGELOG.md:10` | В `[Unreleased]` нет строки DIA-58, хотя правило файла («каждая фича, влитая в `dev`, добавляет строку») и список файлов плана («Изменить: `CHANGELOG.md`») этого требуют; у соседнего PR #11 запись есть. | `CHANGELOG.md:10`; `plan.md`, «Файлы» | программист | нет (в трекер) |

Адресаты: `дизайнер`, `архитектор`, `тесты`, `программист`, `владелец`.
Пометка «в трекер» — долг: ведущий переносит его в «Беклог» (`TEAM.md:80-85`). Слияние
уже состоялось, поэтому в долг идут и блокирующие замечания этого ретро-ревью.

## Что хорошо

- Слои выдержаны: `ActionState` и `ActionSnapshot` — `RefCounted` без узлов, `Input` и сети;
  `PlayerActions` — тонкий адаптер; числа и правила отмены — в `ActionConfig`/`.tres`;
  «что значит действие» осталось в `PlayerCarry`. Новых RPC, полей синхронизатора и
  автозагрузок нет, `project.godot` и `DESIGN.md` не тронуты.
- Порядок TDD соблюдён: тесты (`9812377`) написаны до реализации (`76c26b0`), существующие
  тесты не ослаблены; презентация (поза, HUD) подписана на один снимок `ActionSnapshot` по
  контракту T-31, подсказка подключена только локальному игроку.
- `qa-manual.md` закрывает H3 и сеть: 18 проверок в двух окнах с задержкой 150 мс, включая
  отмену, срыв тревогой и «одно нажатие — один эффект».

## Что не проверялось

- Сеть в двух окнах и ощущение (К6–К8) — это H3 по `qa-manual.md`; `run_local_coop.cmd 150`
  не запускал.
- Полный прогон `res://tests` в worktree не делал (см. «Проверка запуском»); опираюсь на
  498/498 на слиянии и на точечные прогоны выше.
- `deslop-please` для GDScript не применим — четыре дефекта проверены вручную (раздел выше).
