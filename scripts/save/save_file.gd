class_name SaveFile
extends RefCounted
## Адаптер файловой системы для сохранения (DIA-7, saves.md §3): чтение и атомарная запись
## через временный файл. Ошибки — кодами, не исключениями.

func read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text


func write_atomic(path: String, text: String) -> Error:
	var dir := path.get_base_dir()
	if not dir.is_empty() and not DirAccess.dir_exists_absolute(dir):
		var made := DirAccess.make_dir_recursive_absolute(dir)
		if made != OK:
			return made
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.close()
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK:
		# На части платформ rename не перезаписывает существующий файл.
		DirAccess.remove_absolute(path)
		err = DirAccess.rename_absolute(tmp, path)
	return err
