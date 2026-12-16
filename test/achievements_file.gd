extends RefCounted


static func remove_with_backup(path: String) -> void:
	for file: String in [path, Achievements.backup_path(path)]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
