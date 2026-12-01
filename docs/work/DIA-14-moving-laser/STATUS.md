# DIA-14 — статус

Фаза: сделано 2026-12-01, ждёт H3 (К35–К36)
Ветка: `dev`
Обновлено: 2026-12-01

## Что сделано

- `SectionClock` (`scripts/level/section_clock.gd`) — общие часы секции: старт, пауза,
  продолжение, догон `set_elapsed`; время — параметр, не кадр.
- `PathMoverConfig` (`scripts/motion/path_mover_config.gd`) + `data/path_mover_config.tres`:
  `speed = 1.0`, `dwell = 0.5`.
- `PathMotion` (`scripts/motion/path_motion.gd`) — чистая функция времени: туда-обратно по
  прямой, пауза на концах, `period()`.
- `PathMover` (`scripts/motion/path_mover.gd`) — двигает `Node3D` от часов секции; без
  секции заводит свои; группа `path_movers`.
- `PathRails` (`scripts/motion/path_rails.gd`) — две тонкие полосы вдоль `travel`.
- Сцена `scenes/props/moving_laser_beam.tscn`; в `test_level.tscn` — подвижный луч в
  стартовой секции (ездит по X у постамента).
- `SectionRoot`: часы секции, `reset_clock/pause_clock/resume_clock`, раздача часов
  подвижным объектам после пересоздания `Content`.
- `LevelRoot`: старт часов при входе в игру, пауза в тревоге, сброс текущей секции при
  сбросе, `clocks` в полном состоянии для подключившегося.

## Проверка

- `test_path_motion` (10), `test_section_clock` (7), `test_path_mover` (5, включая
  «движущаяся Area3D ловит стоящего игрока»).
- `tools\run_tests.cmd` — 387/387, 53 сьюта, `VALIDATION OK`.

## Осталось

- H3 К35: под задержкой 150 мс на экране второго игрока луч задевает/не задевает так же,
  как засчитывается.
- H3 К36: по гудению слышно, где луч и куда едет.
- Дизайн: скорость/пауза и расстановка в `test_level` — заглушки.
