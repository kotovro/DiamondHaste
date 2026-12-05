# DIA-1 — ревью, круг 1

Автор: reviewer
Ветка / коммит: `feature/DIA-1-camera-clip` @ `5252e2c` (4 коммита над `origin/dev` `5f77d2a`:
`fcd61dc` карточка/решения, `0734212` план, `c1f2f6a` тесты и qa-manual, `5252e2c` код)
Вердикт: нужны правки — 1 блокирующее (документация), 3 неблокирующих

Код, тесты, сцена и данные фичи проверены по `card.md`. По авто-критериям К1–К7 код и тесты
сходятся, реализация контрактов плана на месте, сеть и проект не тронуты. Блокирует только
невыполненная задача 5 плана — документация. Правки текстовые, H2 не требуется.

## Проверка запуском

```
> GODOT_BIN="C:/godot/Godot_v4.7-stable_mono_win64/Godot_v4.7-stable_mono_win64_console.exe" \
    py -3 tools/run_tests.py
Overall Summary: 498 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |
Executed test suites: (66/66)
Executed test cases : (498/498)
Exit code: 0
VALIDATION OK

> py -3 tools/run_tests.py res://tests/integration/test_player_camera.gd
Statistics: 22 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED
VALIDATION OK

> py -3 tools/run_tests.py res://tests/integration/test_camera_config.gd
Statistics: 7 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED
VALIDATION OK

> py -3 tools/run_tests.py res://tests/unit/test_camera_clip_rules.gd
Statistics: 15 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED
VALIDATION OK

> py -3 tools/run_tests.py res://tests/integration/test_path_mover.gd
Statistics: 6 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED
VALIDATION OK
```

Известный флейк `test_path_mover.gd::test_scene_without_section_moves_on_own_clock` в полном
прогоне не воспроизвёлся; изолированно сьют зелёный. К DIA-1 не относится, замечанием не
считаю. `tests/integration/test_obstacle_configs.gd` (неотслеживаемый файл DIA-22) не трогал.

## Соответствие

- [x] Критерии `card.md` с пометкой «авто» покрыты тестами:
  К1 → `test_camera_stops_at_min_spring_length_at_wall` (+ `test_camera_returns_to_full_length_in_the_open`);
  К2 → `test_spring_mask_is_world_only` (маска сцены `collision_mask = 1`, слой `players` не вернулся);
  К3 → `test_all_fix_numbers_are_in_the_config`, `test_config_change_changes_behaviour`,
  `test_config_copy_does_not_leak_between_players`;
  К4 → `test_near_is_closer_than_min_spring_length`, `test_near_plane_comes_from_the_config`;
  К5 → `test_model_is_visible_after_respawn`, `test_caught_model_stays_hidden_and_returns_after_reset`,
  `test_deactivating_view_restores_models`, `test_camera_returns_to_full_length_in_the_open`;
  К6 → `test_self_model_hides_when_camera_is_pressed` / `..._is_back_when_camera_is_far`;
  К7 → `test_partner_model_hides_when_camera_is_close` / `..._is_back_when_camera_is_far`
  (+ `test_partner_does_not_compress_spring`). К8–К15 — H3, все есть в `qa-manual.md` (строки 1–24).
- [x] Контракты `plan.md` на месте: `CameraClipRules.effective_length/clearance/should_hide`
  (`RefCounted`, `static`, без узлов/физики/`Input`); шесть `@export`-полей `CameraConfig` и все
  шесть значений в `data/camera_config.tres`; `Player.body_clearance()/set_model_visible()/
  is_model_visible()`; `PlayerCamera.apply_config()/view_distance()` и `set_process` в
  `set_active()`. Сцена `player.tscn` и `project.godot` не тронуты: маска пружины `world`,
  `SceneReplicationConfig` без новых свойств, новых RPC нет. Гасится `Body/Pose`; `HoldPoint` —
  в `Body`, алмаз — отдельный узел, который ставится в точку хвата через `global_transform`
  (`diamond.gd:433`), поэтому видимостью модели не задевается. Числа вне конфига не зашиты;
  форма сферы — через `duplicate()`.
- [x] Изменения вне списка файлов плана объяснены: единственное — `docs/work/DIA-1-camera-clip/
  STATUS.md` (журнал; по TEAM.md файл ведущего, содержимое устарело — см. «Дальше»). Файлов
  `*.import`/`*.png` и `test_obstacle_configs.gd` в коммитах нет, тесты программист не правил
  (`c1f2f6a` отдельный, в `5252e2c` тестов нет).
- [ ] Документация модуля и техзадания не обновлена (замечание 1).

## Замечания

| # | Файл:строка | Что не так | Правило | Адресат | Обязательно |
|---|---|---|---|---|---|
| 1 | `scripts/player/README.md:19,21,32,64-67,72-74,98-113`; `docs/tech/components.md:35,219-230` | Документация не догнала код: в README нет `CameraClipRules`, шести полей `CameraConfig`, `apply_config()/view_distance()/set_process` у `PlayerCamera`, `body_clearance()/set_model_visible()/is_model_visible()` у `Player`, группы `players` и локальности видимости в «Связях», строки про запись в чужие `Player` в «Границах». В `components.md` каталог §2 по-прежнему называет логику только `CameraRules` (без `CameraClipRules` и `test_camera_clip_rules.gd`), в §8 нет абзаца «Камера прижата» (поля, просвет до капсулы, `Body/Pose`, маска `world`, локальность) | AGENTS.md, «Архитектурная память» («шаг не считается готовым, пока документация не совпадает с кодом»); `plan.md`, «Файлы», «Документация после реализации», задача 5 (README и `docs/tech` — архитектор, `CHANGELOG` — программист; `CHANGELOG` сделан) | архитектор | да |
| 2 | `scripts/player/player_camera.gd:35-36,101-112` | `_physics_process` + `process_physics_priority = 100` — сверх контракта плана («`_process(delta)`, только у владельца»). Доказательства, что проход нужен, нет: кадр рендерится после `_process`, других читателей позиции камеры в физике нет, К1 проверяется после кадра. Проход удваивает `get_nodes_in_group("players")` и `body_clearance()` (2 игрока — 4 вызова за кадр) и пишет `visible` дважды за кадр. Либо убрать, либо архитектор фиксирует в плане потребителя, которому нужна позиция камеры в физике | ARCHITECTURE.md, «События, а не опрос» (опрос непрерывного допустим, лишняя работа — нет); `plan.md`, «Геометрия камеры» | программист | нет (в трекер) |
| 3 | `scripts/player/player.gd:153-158` | `_get_configuration_warnings()` в не-`@tool` скрипте редактор не вызывает: Godot показывает эти предупреждения только у tool-скриптов (docs `Node._get_configuration_warnings`; godotengine/godot@c4e08a4). Значит, обещанного планом предупреждения «тело без капсулы» нет, а `body_clearance()` при этом молча даёт `INF` и гашение выключается. Либо `@tool` с `Engine.is_editor_hint()`-guard'ами, либо убрать метод и строку плана | ARCHITECTURE.md, «Связи между объектами» (незаданную зависимость показывает `_get_configuration_warnings`); `plan.md`, «Методы `Player`» | архитектор | нет (в трекер) |
| 4 | `tests/integration/test_player_camera.gd` | Не проверены обещанные планом (задача 4) восстановления: выход `PlayerCamera` из дерева (`_exit_tree`) и исчезновение/удаление напарника (`is_instance_valid`, `is_queued_for_deletion`); а с появлением физического прохода `test_only_owner_camera_processes` сторожит только `is_processing()`, не `is_physics_processing()` | TEAM.md, «Тесты пишет не тот, кто пишет код», «Подумай за вторую машину»; `plan.md`, задача 4 | тесты | нет (в трекер) |

Адресаты: `дизайнер`, `архитектор`, `тесты`, `программист`, `владелец`.

Не замечания (риски плана, проверяются на H3): первый кадр после спавна (qa-manual № 23),
`NameLabel` без тела (№ 6, № 11), клип плечом у стены (№ 9–12), задержка 150 мс (№ 13–14),
дребезг на границе порога (К13).

## Что хорошо

- Правило гашения вынесено в `CameraClipRules` — `RefCounted`, только `static`, без узлов,
  физики и `Input`; 15 юнит-кейсов бьют по краям контракта (торцы капсулы, перепутанные
  пределы, отрицательный порог), а не по реализации. Слой выдержан: узел меряет мир, решение
  считает логика.
- Восстановление не защёлкивается: правило пересчитывается каждый кадр, `_restore_models()`
  вызывается из `set_active(false)` и `_exit_tree`, ссылки проверяются `is_instance_valid()` и
  `is_queued_for_deletion()`. Гасится ровно `Body/Pose`, поэтому `HoldPoint` и алмаз не гаснут —
  это доказано тестом-регрессией (Д4/К11).
- Числа и форма: все шесть значений из `.tres`, форма сферы — `duplicate()` подресурса сцены;
  `test_config_copy_does_not_leak_between_players` доказывает, что настройка одного персонажа
  не меняет другого. Тесты написаны до кода и программистом не правились.

Дальше: архитектор — README и `docs/tech/components.md` §2/§8 (замечание 1); программист —
замечание 2; тесты — замечание 4 (в трекер). Ведущему: обновить `STATUS.md` (шаг 4 всё ещё
«в работе» при закоммиченном коде) и после правок — круг 2 ревью.
