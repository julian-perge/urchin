@tool
extends EditorScript


func _run() -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/backgrounds/battle/battle_layout.json"))
	var backdrops: BattleBackdrops = BattleBackdrops.new()
	backdrops.halls = _rects(layout["halls"])
	backdrops.skies = _rects(layout["skies"])
	var err: int = ResourceSaver.save(backdrops, "res://resources/battle_backdrops.tres")
	if err != OK:
		print("Failed to save the battle backdrops: err %s" % err)


func _rects(entries: Dictionary) -> Dictionary[String, Rect2]:
	var rects: Dictionary[String, Rect2] = {}
	for label: String in entries:
		var entry: Dictionary = entries[label]
		rects[label] = Rect2(entry["x"], entry["y"], entry["w"], entry["h"])
	return rects
