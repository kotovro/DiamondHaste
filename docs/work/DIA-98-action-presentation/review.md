# DIA-98 — ревью, круг 1

Автор: reviewer
Ветка / коммит: `feature/DIA-98-action-presentation` @ `00a9e9f`
Вердикт: **нужны правки** (одно обязательное замечание, одна строка кода; остальное — в трекер)

## Проверка запуском

```
> tools\run_tests.cmd
Overall Summary: 678 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |
Executed test suites: (80/80)
Executed test cases : (678/678)
Total execution time: 1min 57s 531ms
Exit code: 0
VALIDATION OK
```

Ветка от `dev` содержит **4 коммита** (`eecd3bf` план, `0eedaff` H2, `0dfdf67` тесты, `00a9e9f`
код) — в задании названы три; содержательного расхождения нет, все четыре объяснимы планом.

## Соответствие

- [x] Каждый приёмочный пункт П1…П6 покрыт тестом (таблица ниже), все зелёные.
- [x] Контракты `plan.md` совпадают с кодом: один RPC `Player._apply_action_presentation(action_id,
      active)` — `authority` + `call_local` + `reliable`; снимок `ActionPresentation` (T-31:
      `presentation_changed` + `presentation()`); реестр `ActionPresentationConfig` /
      `ActionPresentationRecord.Kind` / `ActionPoseOffset` в `data/action_presentation_config.tres`.
- [x] Ветки «владелец/напарник» в `PlayerAnimator` нет: единственный вход — `player.presentation()`.
- [x] `Player.aiming` и `_apply_aim` удалены, `is_aiming()` — производный запрос; `PlayerMovement`
      и `PlayerAim` не правились (в `player_aim.gd` — только комментарий, см. ниже).
- [x] `ActionPoseConfig` и `data/action_pose_config.tres` удалены без хвостов: `grep` по
      `scripts/`, `scenes/`, `data/`, `tests/` не находит; в документации — только исторические
      упоминания, помеченные «удалены/больше нет».
- [ ] П3 в объявленном виде «новая анимация — только данные»: клип из записи, которого нет в
      собранной библиотеке, роняет `_load_clips` (замечание 1).

| Пункт | Тесты |
|---|---|
| П1 | `test_player_action_presentation::test_partner_sees_put_down_pose`, `..._returns_on_cancel/_move_cancel/_lost_item_cancel`, `test_player_animator_pose::test_partner_put_down_pose_comes_from_presentation_event`, `test_owner_sees_put_down_pose_locally` |
| П2 | `test_single_handler_for_all_actions`, `test_net_replication_config::test_action_presentation_rpc_mode_is_authority_reliable` |
| П3 | `test_action_presentation_config::test_stub_numbers_match_dia83`, `test_animator_plays_clip_from_record` |
| П4 | `test_unknown_action_is_silent`, `test_action_presentation_config::test_unknown_action_has_no_record`, `test_registry_is_valid` |
| П5 | `test_net_replication_config::test_player_replication_has_no_action_presentation_field` (нет ни `aiming`, ни `presentation`); синхронизатор и `SceneReplicationConfig` не тронуты |
| П6 | `test_owner_and_partner_pose_match`, `test_same_action_for_both_players`, `test_duplicate_event_does_not_restart` |

Изменения вне списка файлов плана (все объяснены):

- `scripts/player/player_aim.gd` — **только комментарий** (ссылка на `_apply_aim` заменена на
  канал `presentation()`); поведения нет, план запрещал менять `PlayerAim` по коду — не нарушено.
- `scenes/player/player.tscn` — содержательно добавлен только `presentation_config` у `Animator`;
  `load_steps` 12 → 22 — исправление давно устаревшего счётчика (в `dev` в сцене 17 ext + 3 sub,
  т. е. должно быть 22), сделано самим Godot.
- `docs/work/DIA-98-action-presentation/STATUS.md` — ведущий.

## Чек-лист роли и четыре дефекта `deslop-please` (вручную)

- **Слои.** Правил игры в узлах нет: канал — тонкий адаптер, решает только «менять ли снимок»
  (`ActionPresentationRules`), «как показывать» — данные аниматора. Новых цепочек наследования
  нет. Длинных путей `get_node("../../")` нет.
- **События.** `Player` не опрашивает состояние кадрами: публикация идёт по
  `action_started/finished/cancelled` (T-08), `PlayerActions` не тронут. Исключение —
  пересчёт цели веса в `PlayerAnimator._process` (замечание 3, не блокирует).
- **Сеть.** Дискретное — надёжный RPC с `call_local`; синхронизатор не тронут (тест
  `test_player_replication_has_no_action_presentation_field`); `authority` не даёт подделать
  чужую позу; отправитель — владелец; у владельца ранний выход, состояние ставится локально;
  путь узла одинаков у всех пиров (имя `Player` = peer id, как `Body:rotation`); сервер не
  проверяет запрос, потому что это не `request_*`, а собственное состояние владельца (T-04).
  Опроса дискретного состояния нет. `is_aiming()` как производный запрос не ломает
  `PlayerMovement`/`PlayerAim` — их тесты зелёные, правок в них нет.
- **Данные.** Реестр — единственный источник чисел: констант позы в `PlayerAnimator` не осталось
  (`MOVE_SPEED`/`AIR_SPEED` — локомоушен, не поза); `data/action_presentation_config.tres` валиден
  (2 записи, канонические уникальные id, числа DIA-83: 0,12/0,2/0,14/6/±5/15 — сверено глазами и
  контент-тестом); дублирующих таблиц нет.
- **Звук/ассеты/тексты/сохранения** — не затронуты; `project.godot` не менялся; новых
  автозагрузок, слоёв и действий ввода нет; `.uid` новых скриптов и теста закоммичены.
- **Тесты.** Не ослаблены: удалён только `test_action_pose_config.gd`, его девять чисел
  перенесены в `test_action_presentation_config.gd` с теми же значениями и более строгими
  проверками (канон/уникальность id, согласованность `HELD_ACTIONS` ↔ `kind`). Переписанные
  кейсы T-56 — смена контракта по H2 (`decision-01 = A`): ожидания прежние (`is_aiming()`,
  отпечаток позы, ранний выход у владельца), проверка режима RPC переехала в
  `test_net_replication_config` без ослабления. `action_signals.clear()` в
  `test_player_actions` — уточнение внутри нового кейса: `pick_up` законно испускает
  `action_started`, база снимается после него, до этого счётчики не читались. Новые тесты ловят
  исходный баг: `_assert_pose_held` проверяет позу и на входе, и через `HOLD_FRAMES`, и её
  стабильность между кадрами; `test_partner_put_down_pose_comes_from_presentation_event`
  дополнительно требует, чтобы `Body.rotation` не менялся.
- **Документация.** `scripts/player/README.md`, `components.md` §2/§10/§12, `00-index.md`
  T-48/T-56/T-59…T-61, `game-flow.md` §4/§6 совпадают с кодом; `ActionPoseConfig` и `_apply_aim`
  упоминаются только как история с явной пометкой «заменено T-61 / удалено». Расхождение —
  одно, в README про клип (замечание 1).
- **`deslop-please`:**
  - `module-cycle` — нет: все новые классы в `scripts/player/`, наружу модуль не торчит.
  - `tangle` — одна направленная связь данных от логики (`ActionPresentationConfig` →
    `ActionPresentationRules`), замечание 4 (не блокирует, предписана планом).
  - `field-leak` — нет. `PlayerAnimator` пишет `Body/Pose` только по X (наклон) и Y (присед),
    `rotation.y`/`rotation.z`/`position.x/z` не трогает; `.z` остаётся `CaughtFeedback` (DIA-80).
    Это проверено `test_pose_does_not_touch_foreign_axes` и
    `test_player_animator_pose::test_partner_put_down_pose_comes_from_presentation_event`, где
    чужой `.z = 0.4` переживает позу, а `Body.rotation` не меняется. Прямая запись `player.pose`
    — не новый дефект: так же пишет `CaughtFeedback`,
    и это записано в «Известном долге» README.
  - `shallow-module` — нет: у `ActionPresentationConfig` три метода по делу (`record`/`has`/
    `ids`), у `Player` — снимок, сигнал, RPC и производный `is_aiming()` на четыре потребителя.

## Замечания

| # | Файл:строка | Что не так | Правило | Адресат | Обязательно |
|---|---|---|---|---|---|
| 1 | `scripts/player/player_animator.gd:399` | `_load_clips()` зовёт `source.get_animation(clip_name).duplicate()` без проверки на `null`, а `_clip_names()` теперь включает `clip` **всех** записей реестра. Опечатка или клип, которого нет в `ual_standard.glb`, даёт `SCRIPT ERROR` в `_ready` посреди сборки библиотеки — персонаж остаётся без анимации вовсе (и без клипа, и без локомоушена), а подписка на канал идёт после `_load_clips`. `README.md:244` обещает обратное: «клип… просто не играется (`has_animation()`)». Тот же промах не ловит контент-тест: он не сверяет `clip` с библиотекой. | ARCHITECTURE.md, «Данные»; П3 (новая анимация — только данные, без правок кода); чек-лист ревью «README модуля совпадает с кодом» | программист (проверка на `null` + `continue`; по желанию — проверка в контент-тест, адресат `тесты`) | **да** |
| 2 | `scripts/player/player_animator.gd:185-188` | Комментарий «клипы библиотеки — копии, поэтому режим не общий с локомоушеном» неверен при совпадении имён: `_load_clips()` кладёт **один** `Animation` на имя, поэтому `loop_mode` записи (тест использует `clip = "Walk"`) перезапишет зацикливание этого же клипа локомоушена у этого персонажа. Сейчас данные не сталкиваются (у записей `clip = ""`), но обещание независимости ложное. Либо не переиспользовать имена клипов локомоушена (зафиксировать правилом в README/контент-тесте), либо держать режим отдельно от общего клипа. | ARCHITECTURE.md, «Данные»; комментарий должен совпадать с кодом | программист (или `тесты` — контент-проверка пересечения имён) | нет (в трекер) |
| 3 | `scripts/player/player_animator.gd:95` | `_presentation_target = _presentation_wanted()` в `_process` каждый кадр перечитывает дискретный снимок `presentation()` и флаг `ragdoll.is_limp()`; событие уже ставит цель. Формально это опрос дискретного состояния. Смягчает: у регдолла нужна реакция без события, а такой же опрос несения был и раньше; поведение корректно. | ARCHITECTURE.md, «События, а не опрос» | программист (в трекер: оставить пересчёт только для регдолла или перевести его на сигнал) | нет |
| 4 | `scripts/player/action_presentation_config.gd:29` | Данные (`ActionPresentationConfig`) вызывают логику (`ActionPresentationRules.normalize_id`), т. е. зависимость «данные → логика»: по «Трём слоям» данные не зависят ни от чего. План сам предписал нормализацию в `record()`, циклов нет, класс чистый — поэтому не блокирует, но направление стоит зафиксировать в README/плане или вынести канон в нейтральное место. | ARCHITECTURE.md, «Три слоя»; AGENTS.md, `deslop-please` → `tangle` | архитектор (в трекер) | нет |
| 5 | `scripts/player/player_animator.gd:188` | Кроссфейд клипа записи — жёстко `play(record.clip, 0.1)`, отдельно от `enter_seconds`/`exit_seconds` из записи. План это фиксирует как деталь реализации и прямо предупреждает, что числа разные, но при подборе на H3 правка потребует кода — вопреки «числа в данных». | ARCHITECTURE.md, «Данные» | программист / архитектор (в трекер, если H3 покажет) | нет |

## Спорное (проверено, решение)

1. **`kind` задаёт режим клипа.** Принято: `HOLD` → `LOOP_LINEAR`, `ONE_SHOT` → `LOOP_NONE`
   (один раз и последний кадр). Это то же поле, что говорит «чем кончается показ», и другой
   семантики у него нет; поведение записано в T-60 («уточнено по коду»), `components.md` §10 и
   README. Оговорка — замечание 2 (совпадение имён).
2. **`play(clip, 0.1)` и `stop()` в конце.** Принято: `stop()` рвёт клип ровно тогда, когда
   действие кончилось (decision-02 = A: поза не изображает того, чего не было), а возврат
   локомоушена идёт его фейдом 0,15 с — это существующий код. Число 0,1 — замечание 5.
   Возможный рывок на стыке `stop()` → Idle — предмет H3, а не теста.
3. **`ActionPresentationConfig.record()` нормализует id записей.** Принято: канон один на
   отправку, приём и поиск; контент-тест всё равно требует, чтобы id в данных были уже
   каноническими и уникальными, так что это страховка, а не замазывание ошибки данных.
4. **`_publish_presentation()` нормализует до `.rpc()`.** Принято: все пиры получают одну и ту
   же каноническую пару, дедупликация и поиск в реестре совпадают; двойная нормализация на
   приёме безвредна.
5. **Ленивый кеш `bone_index()` для костей из данных.** Принято и необходимо: `CARRY_BONES` —
   только поза несения, а `ActionPoseOffset` может назвать любую кость; кеширование в `_bones`
   не даёт искать её каждый кадр. `-1` для отсутствующей кости — молчаливое пропускание,
   задокументировано в «Известном долге» README.

## Что хорошо

- Один канал на все действия и на прицел, с `authority` + `call_local` + `reliable`, и снимок
  по контракту T-31 — ровно то, что просил владелец вместо RPC на каждый случай; новый RPC
  (`_apply_aim`) удалён, `is_aiming()` стал производным, потребители не правились.
- Реестр — данные: `PlayerAnimator` не знает ни одного `action_id`, поэтому П3 проверяется
  тестом `test_animator_plays_clip_from_record` без правок кода; числа DIA-83 перенесены
  дословно и закреплены контент-тестом.
- Тесты ловят именно исходный баг (`test_partner_sees_put_down_pose` + `_assert_pose_held`:
  поза держится кадры, а не один), а не только «метод существует».
- DIA-80 соблюдён: аниматор пишет только свои оси, `.z` за `CaughtFeedback`, `Body.rotation`
  не трогается — и это проверено отдельным кейсом.
- Документация обновлена вместе с кодом (README, §2/§10/§12, журнал, `game-flow.md`), история
  T-56 явно помечена как заменённая, а не переписана.

## Дальше

- **Программист**: закрыть замечание 1 (проверка `null` в `_load_clips` — одна строка; при
  желании — контент-проверка `clip` в `test_action_presentation_config`, адресат `тесты`).
  Замечания 2–5 — не блокируют, в трекер (2 и 5 — к шагу 5, когда появится настоящий клип;
  3 — к DIA-42/регдоллу; 4 — архитектору).
- **Ревьюер**: круг 2 — только перепрогон `tools\run_tests.cmd` и проверка правки #1.
- **В `dev` до правки #1 не сливать.** После неё и зелёного прогона — PR (squash), CI, H3.
- **H3 (руками, `tools\run_local_coop.cmd 150`)**: `qa-manual.md` покрывает 14 проверок; главное —
  поза «кладёт» у напарника в обе стороны, отмена движением/тревогой, поздний вход без
  «догона», прицел в общем канале в обе стороны, долгое удержание без самогашения, регдолл,
  уход пира. Плюс посмотреть на рывок при `stop()` клипа и на читаемость позы на расстоянии —
  это вход в шаг 5 (выбор клипа и числа `enter/exit_seconds`).

## Круг 2

Автор: reviewer
Ветка / коммит: `feature/DIA-98-action-presentation` @ `c392045` (правка по замечанию 1; коммит
`263d19c` — коммит самого review.md круга 1, кода не касается)
Вердикт: **одобрено — в `dev` можно сливать**

### Проверка запуском

```
> tools\run_tests.cmd
Overall Summary: 678 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |
Executed test suites: (80/80)
Executed test cases : (678/678)
Total execution time: 1min 57s 106ms
Exit code: 0
VALIDATION OK
```

### Что проверено

- Дифф правки — **один файл**, `scripts/player/player_animator.gd`, +8/−1: перед `duplicate()`
  появилась проверка `var animation := source.get_animation(clip_name)` / `if animation == null:
  continue`. Ничего другого коммит не задел: ни сцены, ни данные, ни тесты, ни документацию.
- Guard корректен, `SCRIPT ERROR` при неизвестном клипе больше невозможен: `_clip_names()` даёт
  локомоушен плюс непустые уникальные `clip` записей; `_load_clips()` теперь пропускает
  отсутствующий в `ual_standard.glb` клип и всё равно доходит до
  `_player.add_animation_library("", library)` — библиотека собирается, локомоушен на месте.
  `source == null` (в GLB нет `AnimationPlayer`) по-прежнему обрабатывается ранним выходом.
  Запись с отсутствующим клипом при показе не играется: `_play_record_clip()` проверяет
  `has_animation()` и не выставляет `_playing_clip`, поэтому `_physics_process` продолжает
  локомоушен. `README.md:244` («клип просто не играется») теперь соответствует коду.
- Замечание 1 закрыто. Замечания 2–5 в этой ветке не правились — заведены отдельными задачами
  DIA-107…DIA-110; на слияние не влияют, вердикт круга 1 по ним в силе (в трекер).
- Круг 1 не переписывался: его разделы и вердикт остаются историей.
- H3 не отменяется: `qa-manual.md` (поза «кладёт» у напарника в обе стороны, отмена, поздний
  вход без «догона», прицел в общем канале, долгое удержание, регдолл, уход пира) плюс
  визуальная проверка стыка `stop()` → Idle и читаемости позы на расстоянии.

### Дальше

Ведущий: PR в `dev` (squash) по зелёному CI, затем H3 по `qa-manual.md`.
