@tool
extends EditorScript


func _run() -> void:
	var hint: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/battle/speech_box.json"))["hint"]
	var base: Color = Color(hint["text"]["color"])
	var pulse: SpeechHintColors = SpeechHintColors.new()
	for step: Dictionary in hint["colors"]:
		var mult: Array = step["mult"]
		var add: Array = step["add"]
		pulse.colors.append(Color(base.r * mult[0] + add[0], base.g * mult[1] + add[1], base.b * mult[2] + add[2], step["alpha"]))
	var err: int = ResourceSaver.save(pulse, SpeechHintColors.PATH)
	if err != OK:
		print("Failed to save the speech hint colors: err %s" % err)
