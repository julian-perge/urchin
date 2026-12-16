@tool
extends EditorScript


func _run() -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://dev/converted_json/moves_abilities.json"))
	var table: MoveTable = MoveTable.new()
	for row: Dictionary in rows:
		var move: Ability = Ability.from_json(row)
		move.resource_scene_unique_id = "Move_%d" % move.id
		table.moves.append(move)
	table.moves.sort_custom(func(a: Ability, b: Ability) -> bool: return a.id < b.id)
	var err: int = ResourceSaver.save(table, "res://resources/moves.tres")
	if err != OK:
		print("Failed to save moves: err %s" % err)
