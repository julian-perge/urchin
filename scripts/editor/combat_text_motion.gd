@tool
extends EditorScript


func _run() -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/battle/combat_text.json"))
	var motion: CombatTextMotion = CombatTextMotion.new()
	motion.fps = layout["fps"]
	motion.go_frame = layout["go_frame"]
	motion.clear_frame = layout["clear_frame"]
	motion.alphas = PackedFloat32Array(layout["alphas"])
	motion.offsets = PackedFloat32Array(layout["offsets"])
	var err: int = ResourceSaver.save(motion, CombatTextMotion.PATH)
	if err != OK:
		print("Failed to save the combat text motion: err %s" % err)
