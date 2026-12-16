@tool
extends EditorScript


func _run() -> void:
	var points: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://dev/converted_json/starting_state.json"))
	for point: String in points:
		var state: StartingState = StartingState.new()
		state.equip.assign(points[point]["equip"])
		state.stat_allocation.assign(points[point]["stat_allocation"])
		var err: int = ResourceSaver.save(state, "res://resources/starting_state/%s.tres" % point)
		if err != OK:
			print("Failed to save starting state %s: err %s" % [point, err])
