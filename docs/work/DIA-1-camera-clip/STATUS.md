# DIA-1 — Камера не проходит сквозь персонажа

Ветка: `feature/DIA-1-camera-clip` → PR [#11](https://github.com/kotovro/DiamondHaste/pull/11)
влит в `dev` (squash, коммит `5bd3896`).
Сейчас: PR влит, ждём владельца (H3)
Обновлено: 2026-12-05

| Шаг | Роль | Артефакт | Состояние |
|---|---|---|---|
| H0 | владелец | задача DIA-1 | ✓ 2026-12-04 |
| 1 | game-designer | card.md, decision-01.md, decision-02.md | ✓ |
| H1 | владелец | card.md | ✓ 2026-12-04 — decision-01 = **A** (своя модель не рисуется целиком), decision-02 = **B** (напарник камеру не сжимает, гаснет его модель) |
| 2 | architect | plan.md | ✓ (H2 не требуется) |
| H2 | владелец | | не требуется |
| 3 | test-engineer | tests, qa-manual.md | ✓ 37 новых проверок |
| 4 | programmer | код | ✓ |
| 5 | reviewer | review.md | ✓ круг 1 — замечания закрыты |
| PR | ведущий | PR #11 | ✓ влит в `dev`, CI ubuntu/windows зелёный |
| H3 | владелец | qa-manual.md | ждёт |

## Журнал

- 2026-12-04 lead: задача взята из беклога после выбора владельца (H0), переведена в «В работе».
- 2026-12-04 game-designer: карточка (15 критериев: 7 `авто`, 8 `H3`), два запроса решения.
- 2026-12-04 владелец (H1): decision-01 = A, decision-02 = B.
- 2026-12-04 architect: `plan.md`; H2 не требуется (новых RPC, слоёв и правок `project.godot` нет).
- 2026-12-04 test-engineer: 37 проверок + `qa-manual.md`, красные до реализации.
- 2026-12-05 lead: worktree удалён, ветка переехала в основную папку (решение владельца).
- 2026-12-05 programmer: код — `CameraClipRules`, 6 полей `CameraConfig`, кламп/плечо/near,
  гашение `Body/Pose` (своя модель и напарники из группы `players`).
- 2026-12-05 reviewer: `review.md`, 1 блокирующее (документация) + 3 неблокирующих.
- 2026-12-05 круг 2: документация (`scripts/player/README.md`, `docs/tech/components.md` §2/§8,
  план), мёртвый `_get_configuration_warnings()` убран, физический проход камеры возвращён —
  без него инвариант К1 нарушается на границе кадра, это ловил тест.
- 2026-12-05 lead: PR #11 → `dev` (squash `5bd3896`), CI ubuntu/windows зелёный, полный прогон
  до слияния 498/498. Тестовый пробел из ревью и флейк `test_path_mover` заведены в беклог.

## После H3 / долг

- В беклоге: «DIA-1 · Тесты вида: выход из дерева и исчезновение напарника (из ревью)»;
  «Флейк теста PathMover в полном прогоне».
- Числа подобрать на плейтесте: `hide_self_distance` 0,6 м, `hide_partner_distance` 1,0 м,
  `min_spring_length` 0,8 м, `shoulder_offset` 0,3 м, `near_plane` 0,05 м — `data/camera_config.tres`.
