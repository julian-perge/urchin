extends SceneTree

const BUILDERS: Dictionary[String, String] = {
	"res://resources/items/": "res://scripts/editor/items.gd",
	"res://resources/units/": "res://scripts/editor/units.gd",
	"res://resources/battles/": "res://scripts/editor/battles.gd",
}


func _process(_delta: float) -> bool:
	if EditorInterface.get_resource_filesystem().is_scanning():
		return false
	var loaded: Array[Resource] = []
	for folder: String in BUILDERS:
		for file_name: String in ResourceLoader.list_directory(folder):
			loaded.append(load(folder + file_name))
		load(BUILDERS[folder]).new()._run()
	print("rebuilt %d resources" % loaded.size())
	quit()
	return true
