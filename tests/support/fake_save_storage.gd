class_name FakeSaveStorage
extends SaveStorage
## Подмена хранилища для тестов (DIA-69): память вместо файла и отказы по счётчику.
## Позволяет проверить повтор записи и сигнал save_failed без реальной файловой системы.

var failures_left := 0
var read_failure: Error = OK
var writes := 0
var files: Dictionary = {}


func write_atomic(path: String, text: String) -> SaveWriteResult:
	writes += 1
	if failures_left > 0:
		failures_left -= 1
		return SaveWriteResult.failure(ERR_FILE_CANT_WRITE)
	files[path] = text
	return SaveWriteResult.success()


func read_text(path: String) -> SaveReadResult:
	if read_failure != OK:
		return SaveReadResult.failure(read_failure)
	if not files.has(path):
		return SaveReadResult.absent()
	return SaveReadResult.success(files[path] as String)
