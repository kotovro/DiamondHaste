# Сохранения — `scripts/save/`

Прогресс игрока: ID самого дальнего чекпоинта и отметка «финал достигнут». Мир не
сериализуется — состояние на чекпоинте выводится из сцены уровня (`docs/tech/saves.md`).

## Файлы

| Файл | Класс и слой | Роль |
|---|---|---|
| `checkpoint_route.gd` | `CheckpointRoute` — логика | порядок чекпоинтов уровня: хранилище → финал |
| `progress_record.gd` | `ProgressRecord` — логика (данные) | `farthest_checkpoint`, `finished` |
| `progress_rules.gd` | `ProgressRules` — логика | правила роста записи, старта, сравнения |
| `save_format.gd` | `SaveFormat` — логика | JSON файла прогресса: текст, разбор, миграции, выбор `.tmp` |
| `save_load_result.gd` | `SaveLoadResult` — логика (значение) | статус разбора + запись |
| `save_storage.gd` | `SaveStorage` — контракт хранения | чтение/запись текста по пути |
| `file_save_storage.gd` | `FileSaveStorage` — адаптер | `user://`: чтение и атомарная запись |
| `save_read_result.gd` | `SaveReadResult` — логика (значение) | успех / «файла нет» / код ошибки |
| `save_write_result.gd` | `SaveWriteResult` — логика (значение) | успех / код ошибки |
| `progress_store.gd` | `ProgressStore` (`Node`) — узел | `Main/Progress`: читает при `setup`, пишет по событиям |
| `save_file.gd` | `SaveFile` — адаптер (не используется) | ранний адаптер файла, вытеснен `FileSaveStorage` |

## Классы и API

**`CheckpointRoute`** — порядок секций уровня, строит `Main` из `level.sections()`:
`_init(ids: PackedStringArray = PackedStringArray())`, `ids() -> PackedStringArray`,
`size() -> int`, `index_of(id: String) -> int` (`-1` — нет), `farther(a, b) -> String`
(неизвестный ID = хранилище), `range_to(id)`, `is_finale(id) -> bool` (последний ID).
Зависит: `SectionRoot.section_id`.

**`ProgressRecord`** — данные. Поля `farthest_checkpoint: String`, `finished: bool`;
`static func fresh(route: CheckpointRoute) -> ProgressRecord` (первый ID маршрута).

**`ProgressRules`** — правила поверх `ProgressRecord` и `CheckpointRoute`; `record` меняется
на месте. `record_reached(record, id, route) -> bool` (растёт только вперёд; финальный ID не
пишется; `true` — изменилось), `mark_finished(record, route) -> void` (`finished = true`,
`farthest` не меньше предпоследнего), `restart(route) -> ProgressRecord`,
`start_options(host_farthest, partner_farthest, route)`, `is_valid_start(id, ...) -> bool`,
`compare(mine, theirs, route) -> int`, `skips_sections(start_id, record, route)`.

**`SaveFormat`** — формат файла. `const CURRENT := 1`, `static to_text(record) -> String`
(`JSON.stringify` с отступом 2), `static parse(text) -> SaveLoadResult`,
`static migrate(data: Dictionary) -> Dictionary` (сейчас копия), `static pick(main_text,
tmp_text) -> SaveLoadResult`. Зависит от `ProgressRecord`, `SaveLoadResult`.

**`SaveLoadResult`** — `enum Status { OK, MISSING, CORRUPT, TOO_NEW }`, поля `status`,
`record`, `is_ok() -> bool`.

**`SaveStorage`** — контракт: `read_text(path) -> SaveReadResult`,
`write_atomic(path, text) -> SaveWriteResult` (по умолчанию `ERR_UNAVAILABLE`); о прогрессе
не знает. Реализации: `FileSaveStorage`, `FakeSaveStorage` (тесты), позже Steam Cloud.

**`FileSaveStorage`** — `user://`: `read_text` различает «нет файла» (`absent()`) и ошибку
открытия/чтения; `write_atomic` пишет `path + ".tmp"` → `flush()` → `close()` →
`DirAccess.rename_absolute`, при неудаче удаляет старый файл и повторяет rename.

**`SaveReadResult`** — `ok`, `missing`, `text`, `error: Error`;
`static success(value)`, `static absent()`, `static failure(code)`.
**`SaveWriteResult`** — `ok`, `error: Error`; `static success()`, `static failure(code)`.

**`ProgressStore`** (`class_name`, `Node`) — верхний слой. `const MAX_WRITE_ATTEMPTS := 3`,
`@export var path: String = "user://progress.json"`, `record: ProgressRecord`,
`route: CheckpointRoute`, `storage: SaveStorage = FileSaveStorage.new()`;
`setup(path, route, level) -> void`, `bind_storage(storage: SaveStorage) -> void`,
`bind_level(level: Node) -> void`, `save() -> bool`, `record_start(id: String) -> void`,
`is_dirty() -> bool`. Сигналы: `checkpoint_recorded` (`index: int`, `checkpoint_id: String`,
`record_changed: bool`), `finished_recorded`, `save_failed(error: int)`,
`load_failed(error: int)`. Слушает `level.checkpoint_reached(index, id)` и
`level.finale_reached`. Используется: `Main` (`$Progress`), `Hud.bind_progress`,
`Session._my_farthest/_my_finished`.

## Формат / протокол

`user://progress.json` (с `--profile <имя>` — `user://profiles/<имя>/progress.json`), UTF-8:
`{"format": 1, "farthest_checkpoint": "vault", "finished": false}`.

- `format` (int) — версия; нет поля или не число (`int`/`float`) — `CORRUPT`; больше
  `CURRENT` — `TOO_NEW`; меньше — `migrate` (цепочка по шагу на версию, сейчас пустая).
- `farthest_checkpoint` (String) и `finished` (bool) — иначе `CORRUPT`; пустой текст —
  `MISSING`; неразбираемый JSON — `CORRUPT` (без `push_error`).
- **Выбор файла и запись:** `SaveFormat.pick(main, tmp)` — если основной не `OK`, берётся
  `.tmp` и сразу переписывается как основной; запись — `.tmp` → `flush()` → `close()` →
  rename на место (на Windows старый файл на миг исчезает, поэтому читать надо оба).
- **Повторы:** `save()` делает до 3 попыток за вызов; при полном отказе — `_dirty`, сигнал
  `save_failed(error)`, игра продолжается. Ошибка чтения (не «файла нет») — `load_failed`,
  старт с `ProgressRecord.fresh(route)`.

## Связи

Входы: маршрут и события `LevelRoot` (`checkpoint_reached`, `finale_reached`), старт сессии
(`record_start` из `Main._on_session_started`). Выходы: сигналы для `Hud` (знак чекпоинта —
по `checkpoint_recorded`, после записи) и `Main` (ошибки), `record` для `Session` (диапазон
старта, `compare`). Модуль не знает сеть, сцены, `Network` и `Session`: прогресс по сети не
передаётся, файл пишет каждая машина сама.

## Границы и слабые места

- `save_file.gd` (`SaveFile`) — мёртвый код: дублирует `FileSaveStorage` без результатов-
  обёрток, нигде не используется и не покрыт тестами.
- `saves.md` §3 объявляет `checkpoint_recorded(checkpoint_id, record_changed)`, в коде
  сигнал трёхаргументный (`index` добавлен); `Hud._on_checkpoint_recorded` и тест уже
  написаны под код.
- `TOO_NEW` не защищён от перезаписи: `_load` делает свежую запись, и первый чекпоинт пишет
  файл поверх более новой версии — вопреки «стирается только начать заново».
- `ProgressRules` названы чистыми функциями, но `record_reached` и `mark_finished` меняют
  переданный `record` на месте.
- `bind_storage` после `setup` меняет хранилище только для будущих записей — прочитанное
  остаётся от прежнего; порядок «сначала `bind_storage`, потом `setup`» ничем не проверяется.
- `_report_read_error` шлёт `load_failed` и при ошибке `.tmp` вопреки успешному основному,
  а о `CORRUPT` молчит; `save()` не сбрасывает `_last_error` и не различает причины отказа.
