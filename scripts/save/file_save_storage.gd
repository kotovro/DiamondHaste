class_name FileSaveStorage
extends SaveStorage
## Хранилище прогресса в `user://` (DIA-7, DIA-69): обычный файл пользователя.
##
## Запись атомарная: сначала `path.tmp`, затем rename; на части платформ rename не
## перезаписывает существующий файл, поэтому при ошибке старый файл удаляется и rename
## повторяется. Перед закрытием — `flush()`, чтобы данные ушли в ОС до переименования.

func read_text(path: String) -> SaveReadResult:
	if not FileAccess.file_exists(path):
		return SaveReadResult.absent()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return SaveReadResult.failure(FileAccess.get_open_error())
	var text := file.get_as_text()
	var err := file.get_error()
	file.close()
	if err != OK:
		return SaveReadResult.failure(err)
	return SaveReadResult.success(text)


func write_atomic(path: String, text: String) -> SaveWriteResult:
	var dir := path.get_base_dir()
	if not dir.is_empty() and not DirAccess.dir_exists_absolute(dir):
		var made := DirAccess.make_dir_recursive_absolute(dir)
		if made != OK:
			return SaveWriteResult.failure(made)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return SaveWriteResult.failure(FileAccess.get_open_error())
	file.store_string(text)
	file.flush()
	file.close()
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK:
		# На части платформ rename не перезаписывает существующий файл.
		DirAccess.remove_absolute(path)
		err = DirAccess.rename_absolute(tmp, path)
	if err != OK:
		return SaveWriteResult.failure(err)
	return SaveWriteResult.success()
