@tool
extends EditorScript


func _run() -> void:
	for clip: String in ["shield_clip", "speech_bubble"]:
		var folder: String = "res://assets/ui/battle/%s/" % clip
		var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + clip + ".json"))
		var frames: SpriteFrames = SpriteFrames.new()
		frames.set_animation_speed(&"default", layout["fps"])
		frames.set_animation_loop(&"default", false)
		for png: String in layout["frames"]:
			frames.add_frame(&"default", load(folder + png))
		var err: int = ResourceSaver.save(frames, "res://resources/rig_clips/%s.tres" % clip)
		if err != OK:
			print("Failed to save the frames of %s: err %s" % [clip, err])
