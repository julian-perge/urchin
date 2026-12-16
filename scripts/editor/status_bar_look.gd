@tool
extends EditorScript


func _run() -> void:
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/battle/top_bar/top_bar.json"))
	var look: StatusBarLook = StatusBarLook.new()
	for color: String in record["life_colors"]:
		look.life_colors.append(Color.html(color))
	look.life_smoother = _smoother(record["smoothers"]["LifeBarSmoother"], "LifeBarSmoother")
	look.focus_smoother = _smoother(record["smoothers"]["LifeBarSmoother2"], "LifeBarSmoother2")
	look.smoother_x_factor = record["smoother_factors"]["x_factor"]
	look.smoother_x_offset = record["smoother_factors"]["x_offset"]
	var art: Dictionary = record["art"]["life_fill"]
	look.band_rect = _rect(art["rect"])
	look.band_rect.position -= Vector2(art["origin"][0], art["origin"][1])
	var life: Dictionary = record["bars"]["life"]
	look.life_holder = Vector2(life["x"], life["y"])
	look.life_holder_x_scale = life["scale_x"]
	var focus: Dictionary = record["bars"]["focus"]
	look.focus_holder = Vector2(focus["x"], focus["y"])
	look.focus_holder_x_scale = focus["scale_x"]
	look.death_clear_frame = record["death"]["clear_frame"]
	look.death_fade_per_frame = record["death"]["fade_per_frame"]
	var row: Dictionary = record["buff_row"]
	look.buff_slots = row["slots"]
	look.buff_offset = row["offset"]
	look.buff_space = row["space"]
	var counter: Dictionary = row["counter"]
	look.buff_counter_rect = _rect(counter["rect"])
	look.buff_counter_font_size = counter["font_size"]
	look.buff_counter_color = Color.html(counter["color"])
	look.buff_counter_alignment = LabelLayout.ALIGNMENTS[counter["align"]]
	var err: int = ResourceSaver.save(look, "res://resources/status_bar_look.tres")
	if err != OK:
		print("Failed to save the status bar look: err %s" % err)


func _smoother(clip: Dictionary, id: String) -> BarSmoother:
	var smoother: BarSmoother = BarSmoother.new()
	smoother.resource_scene_unique_id = id
	smoother.frame_count = clip["frames"]
	smoother.gain_start_frame = clip["labels"]["healSmooth"]
	for frame: String in clip["scripts"]:
		match clip["scripts"][frame]:
			"loss_end":
				smoother.loss_end_frame = int(frame)
			"gain_end":
				smoother.gain_end_frame = int(frame)
	for entry: Dictionary in clip["shown"]:
		smoother.shown.append(entry["shown"])
		smoother.xs.append(entry.get("x", 0.0))
		smoother.x_scales.append(entry.get("x_scale", 0.0))
		smoother.colors.append(Color.html(entry.get("color", "#ffffff")))
	return smoother


func _rect(values: Array) -> Rect2:
	return Rect2(values[0], values[1], values[2], values[3])
