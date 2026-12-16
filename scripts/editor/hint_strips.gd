@tool
extends EditorScript


func _run() -> void:
	var folder: String = "res://assets/ui/menu/hint_steps/"
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "hint_steps.json"))
	var strips: SpriteFrames = SpriteFrames.new()
	strips.remove_animation(&"default")
	for strip_name: String in layout["strips"]:
		strips.add_animation(strip_name)
		strips.set_animation_speed(strip_name, layout["fps"])
		for png: String in layout["strips"][strip_name]["frames"]:
			strips.add_frame(strip_name, load(folder + png))
	var err: int = ResourceSaver.save(strips, "res://resources/hint_strips.tres")
	if err != OK:
		print("Failed to save the hint strips: err %s" % err)
