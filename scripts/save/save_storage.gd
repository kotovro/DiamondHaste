class_name SaveStorage
extends RefCounted
## Контракт хранилища прогресса (DIA-69, saves.md §3).
##
## Нижний уровень ничего не знает о прогрессе: читает и пишет текст по пути и возвращает
## результат. Реализации: файл пользователя (`FileSaveStorage`), память в тестах, позже —
## Steam Cloud. Ошибки приходят статусом, а не исключением: верхний слой (`ProgressStore`)
## одинаково решает, повторять ли запись и что сообщить игроку.

## Прочитать текст по пути. Базовая реализация — ошибка: наследник обязан переопределить.
func read_text(_path: String) -> SaveReadResult:
	return SaveReadResult.failure(ERR_UNAVAILABLE)


## Записать текст по пути (наследник сам решает, как обеспечить атомарность).
func write_atomic(_path: String, _text: String) -> SaveWriteResult:
	return SaveWriteResult.failure(ERR_UNAVAILABLE)
