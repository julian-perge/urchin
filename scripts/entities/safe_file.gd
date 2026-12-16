class_name SafeFile
extends RefCounted


static func replace(path: String, new_path: String, backup_path: String, move: Callable = DirAccess.rename_absolute) -> bool:
	var had_file: bool = FileAccess.file_exists(path)
	if had_file and not _copy(path, backup_path):
		return false
	if move.call(new_path, path) == OK:
		return true
	if had_file and not FileAccess.file_exists(path):
		_copy(backup_path, path)
	return false


static func _copy(from: String, to: String) -> bool:
	return DirAccess.copy_absolute(from, to) == OK and FileAccess.get_md5(from) == FileAccess.get_md5(to)
