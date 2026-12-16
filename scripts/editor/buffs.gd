@tool
extends EditorScript


func _run() -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://dev/converted_json/buffs.json"))
	var table: BuffTable = BuffTable.new()
	for row: Dictionary in rows:
		var buff: Buff = Buff.from_json(row)
		buff.resource_scene_unique_id = "Buff_%d" % buff.id
		table.buffs.append(buff)
	table.buffs.sort_custom(func(a: Buff, b: Buff) -> bool: return a.id < b.id)
	var err: int = ResourceSaver.save(table, "res://resources/buffs.tres")
	if err != OK:
		print("Failed to save buffs: err %s" % err)
