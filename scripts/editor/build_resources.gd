extends SceneTree

const BUILDERS: Dictionary[String, String] = {
	"res://resources/items/": "res://scripts/editor/items.gd",
	"res://resources/units/": "res://scripts/editor/units.gd",
	"res://resources/battles/": "res://scripts/editor/battles.gd",
	"res://resources/buffs.tres": "res://scripts/editor/buffs.gd",
	"res://resources/moves.tres": "res://scripts/editor/moves.gd",
	"res://resources/starting_state/": "res://scripts/editor/starting_states.gd",
	"res://resources/battle_tuning.tres": "res://scripts/editor/battle_tuning.gd",
	"res://resources/battle_backdrops.tres": "res://scripts/editor/battle_backdrops.gd",
	"res://resources/status_bar_look.tres": "res://scripts/editor/status_bar_look.gd",
	"res://resources/combat_text_motion.tres": "res://scripts/editor/combat_text_motion.gd",
	"res://resources/speech_hint_colors.tres": "res://scripts/editor/speech_hint_colors.gd",
	"res://resources/rig_clips/": "res://scripts/editor/rig_clips.gd",
	"res://resources/hint_strips.tres": "res://scripts/editor/hint_strips.gd",
	"res://resources/achievement_banner_motion.tres": "res://scripts/editor/banner_motion.gd",
}


func _process(_delta: float) -> bool:
	if EditorInterface.get_resource_filesystem().is_scanning():
		return false
	quit()
	var loaded: Array[Resource] = []
	for target: String in BUILDERS:
		for path: String in _existing_files(target):
			loaded.append(load(path))
		load(BUILDERS[target]).new()._run()
	print("rebuilt %d resources" % loaded.size())
	return true


func _existing_files(target: String) -> Array[String]:
	var paths: Array[String] = []
	if target.ends_with("/"):
		for file_name: String in ResourceLoader.list_directory(target):
			paths.append(target + file_name)
	elif ResourceLoader.exists(target):
		paths.append(target)
	return paths
