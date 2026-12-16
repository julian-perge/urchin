@tool
extends EditorScript


func _run() -> void:
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/achievement_banner/banner.json"))
	var motion: BannerMotion = BannerMotion.new()
	motion.frame_rate = record["fps"]
	for entry: Variant in record["frames"]:
		var frame: Dictionary = {"x": 0.0, "y": 0.0, "scale": 1.0, "white": false} if entry == null else entry
		motion.positions.append(Vector2(frame["x"], frame["y"]))
		motion.scales.append(frame["scale"])
		motion.white.append(frame["white"])
	var err: int = ResourceSaver.save(motion, "res://resources/achievement_banner_motion.tres")
	if err != OK:
		print("Failed to save the achievement banner's motion: err %s" % err)
