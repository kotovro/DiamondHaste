# Часы секции — `scripts/components/clock/`

Модуль хранит общее время секции, от которого детерминированно считается движение подвижных
объектов. Граница ответственности: часы не знают ни сцены, ни уровня; временем управляют
события `LevelRoot`, а время передаётся параметром `now_usec`, поэтому логика тестируется без
кадров.

## Файлы

| Файл | Класс и слой | Роль |
|---|---|---|
| `section_clock.gd` | `SectionClock` — логика (`RefCounted`) | Накопленное время секции: старт, пауза, продолжение, догон |

## Классы и API

### `SectionClock` — `section_clock.gd`

- Роль: счётчик времени секции; движение по пути (`PathMover`) читает его каждый физический
  кадр, а `LevelRoot` двигает время только событиями уровня.
- API:
  - `func start(now_usec: int) -> void` — сбросить в ноль и запустить (старт уровня, сброс секции);
  - `func pause(now_usec: int) -> void` — зафиксировать текущее время (тревога);
  - `func resume(now_usec: int) -> void` — продолжить с накопленного;
  - `func elapsed(now_usec: int) -> float` — время на момент `now_usec`, с;
  - `func elapsed_now() -> float` — обёртка над `Time.get_ticks_usec()` для узлов;
  - `func set_elapsed(seconds: float, now_usec: int) -> void` — поставить время (догон
    подключившегося), дальше часы идут от него;
  - `func is_running() -> bool`.
  - Внутреннее состояние: `_elapsed: float`, `_started_usec: int`, `_running: bool`.
- Зависит от: ничего (кроме `Time` в `elapsed_now()`).
- Используется: `SectionRoot` (`clock`, `reset_clock()`, `pause_clock()`, `resume_clock()`),
  `LevelRoot` (`_clocks()`, `_apply_clocks()`), `PathMover.bind_clock()`,
  `tests/unit/test_section_clock.gd`, `tests/integration/test_path_mover.gd`.

## Связи

Входы: `SectionRoot` создаёт часы и запускает их в `_ready`; `LevelRoot` при старте уровня и
сбросе секции зовёт `reset_clock()`, при тревоге — `pause_clock()`, после тревоги —
`resume_clock()`; при подключении пира `LevelRoot._apply_clocks()` передаёт снимок
`{section_id: elapsed}` и вызывает `set_elapsed()`. `SectionRoot._bind_path_movers()` отдаёт
часы каждому `PathMover` группы `path_movers` через `bind_clock()`.

Выходы: сигналов нет — время читается опросом (`elapsed_now()`), потому что это непрерывная
величина. Положение движущихся объектов у всех пиров совпадает, так как является функцией
общего времени, а не реплицируемого поля.

Чего не знает: какая это секция, что за объекты движутся, когда начинается тревога; не
обращается к `Time` нигде, кроме `elapsed_now()`, и не хранит ссылок на узлы.

## Границы и слабые места

- `SectionRoot.clock` — публичное поле: `LevelRoot` читает `section.clock.elapsed_now()` и
  пишет через `section.clock.set_elapsed()` в обход методов секции.
- `set_elapsed()` не меняет `_running`: если часы стоят, после установки времени они остаются
  на паузе — это должен учитывать вызывающий.
- Часы запускаются в `SectionRoot._ready()` ещё до того, как уровень стал играбельным;
  `LevelRoot._start_clocks()` затем запускает их заново, и время до старта отбрасывается.
- `pause()` и `resume()` идемпотентны (повторный вызов ничего не делает), отдельных сигналов
  о смене состояния нет — подписчики узнают о паузе только по событиям уровня.
