extends GutTest

const JSON_DIR: String = "res://dev/converted_json/"
const AGGRESSION_KEYS: Array[String] = ["Phalanx", "Defensive", "Tactical", "Aggressive", "Relentless"]
const ELEMENT_KEYS: Array[String] = ["Physical", "Magic", "Ice", "Fire", "Lightning", "Earth", "Shadow", "Poison"]


func test_every_item_file_holds_its_json_row() -> void:
	_check_files("items", func(item: GameItem, row: Dictionary) -> Dictionary:
		return {
			"looks": [item.looks, row["looks"]],
			"name": [item.name, row["name"]],
			"display_name": [item.display_name, row["display_name"]],
			"internal_name": [item.internal_name, row["internal_name"]],
			"tooltip": [item.tooltip, row["tool_tip"] if row["tool_tip"] is String else ""],
			"tooltipAlt": [item.tooltipAlt, row["tool_tip_alt"]],
			"item_type": [item.slot_type_display_name(), "" if row["item_type"] == "None" else row["item_type"]],
			"rarity": [item.rarity, GameItem.Rarity[row["rarity"].to_upper()]],
			"class_type": [item.class_type, GameItem.ClassType[row["class_type"].to_upper()]],
			"required_unit_id": [item.required_unit_id, row["class_unit_id"]],
			"required_level": [item.required_level, row["required_level"]],
			"price": [item.price, row["price"]],
			"price_modifier": [item.price_modifier, row["price_modifier"]],
			"stats": [item.stats, row["stats"]],
		})


func test_every_unit_file_holds_its_json_row() -> void:
	_check_files("units", func(unit: Character, row: Dictionary) -> Dictionary:
		var absolute: Array = row["moves"]["absolute"].map(
			func(move: Dictionary) -> Dictionary: return {"id": move["id"], "phase": move["turn"]})
		return {
			"name": [unit.name, row["name"]],
			"vitality": [unit.vitality, row["health"]],
			"strength": [unit.strength, row["strength"]],
			"magic": [unit.magic, row["magic"]],
			"speed": [unit.speed, row["speed"]],
			"focus": [unit.focus, row["focus"]],
			"moves": [unit.moves, {
				"absolute": absolute,
				"attack": _ids(row["moves"]["attack"]),
				"defense": _ids(row["moves"]["defense"]),
			}],
			"stats": [unit.stats, {
				"aggression": _ordered(row["stats"]["aggression"], AGGRESSION_KEYS),
				"piercing": _ordered(row["stats"]["piercing"], ELEMENT_KEYS),
				"defense": _ordered(row["stats"]["defense"], ELEMENT_KEYS),
			}],
			"visuals": [unit.visuals, {
				"model": row["visuals"]["model"],
				"equipment": _ids(row["visuals"]["equipment"]),
				"skin": row["visuals"]["skin"],
				"voice": row["visuals"]["voice"],
			}],
		})


func test_every_battle_file_holds_its_json_row() -> void:
	_check_files("battles", func(battle: BattleFight, row: Dictionary) -> Dictionary:
		var fields: Dictionary = {}
		for key: String in row:
			fields[key] = [battle.get(key), row[key]]
		return fields)


func test_every_buff_row_holds_its_json_row() -> void:
	var expected: Array = JSON.parse_string(FileAccess.get_file_as_string(JSON_DIR + "buffs.json")).map(Buff.from_json)
	_check_table(load("res://resources/buffs.tres").buffs, expected)


func test_every_move_row_holds_its_json_row() -> void:
	var expected: Array = JSON.parse_string(FileAccess.get_file_as_string(JSON_DIR + "moves_abilities.json")).map(Ability.from_json)
	_check_table(load("res://resources/moves.tres").moves, expected)


func test_the_crit_numbers_of_a_move_are_the_seventh_and_eighth_slot_of_its_json_row() -> void:
	var differences: Array[String] = []
	for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(JSON_DIR + "moves_abilities.json")):
		var slots: Dictionary = row["ability_two"]
		var move: Ability = MoveManagerAuto.get_move(int(row["1_id"]))
		for pair: Array in [[move.crit_chance_bonus, slots["7_effect_duration_turns"]], [move.crit_chance_scalar, slots["8_base_damage_multiplier"]]]:
			if not _same(pair[0], pair[1] if _is_number(pair[1]) else 0.0):
				differences.append("move %d: %s, the JSON has %s" % [move.id, pair[0], pair[1]])
	assert_eq(differences, [] as Array[String])


func test_each_battle_holds_its_hint_from_the_hint_table() -> void:
	var hints: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JSON_DIR + "battle_hints.json"))
	var found: Dictionary[String, int] = {}
	for file_name: String in DirAccess.get_files_at("res://resources/battles/"):
		var battle: BattleFight = load("res://resources/battles/" + file_name)
		if battle.hint_index != -1:
			found[str(battle.id)] = battle.hint_index
	hints.erase("33")
	assert_true(_same(found, hints), "%s, the hint table has %s" % [found, hints])


func test_the_battle_tuning_holds_the_numbers_of_the_extracted_files() -> void:
	var tuning: BattleTuning = load(BattleTuning.PATH)
	var krin: Dictionary = _json("res://assets/battle/krin_settings.json")
	var radial: Dictionary = _json("res://assets/ui/battle/radial_menu_fade.json")
	var ring: Dictionary = _json("res://assets/ui/battle/fighter_ring_fade.json")
	var layout: Dictionary = _json("res://assets/backgrounds/battle/battle_layout.json")
	var expected: Dictionary[String, Variant] = {
		"body_move": krin["krinBodyMove"],
		"bolt_fade_in_step": _json("res://assets/vfx/bolts/bolt_fade.json")["fade_in_step"],
		"bolt_increase": krin["krinBoltIncrease"],
		"bolt_miss_x": krin["krinBoltMissX"],
		"bolt_speed": krin["krinBoltSpeed"],
		"bolt_start_rise": krin["krinBoltStartRise"],
		"bolt_time": krin["krinBoltTime"],
		"bolt_trail_growth": krin["krinBoltTrailGrowth"],
		"melee_attack_cd": krin["krinMeleeAttackCD"],
		"melee_attack_end_cd": krin["krinMeleeAttackEndCD"],
		"melee_dash_base": krin["krinMeleeDashBase"],
		"melee_dash_slope": krin["krinMeleeDashSlope"],
		"melee_home_tolerance": krin["krinMeleeHomeTolerance"],
		"melee_runback_slope": krin["krinMeleeRunbackSlope"],
		"melee_step_cap": krin["krinMeleeStepCap"],
		"radial_cover_percent": radial["cover_percent"],
		"radial_cover_percent_fading_in": radial["cover_percent_fading_in"],
		"radial_fade_in_step": radial["fade_in_step"],
		"radial_fade_out_step": radial["fade_out_step"],
		"ring_fade_in_step": ring["fade_in_step"],
		"ring_fade_out_step": ring["fade_out_step"],
		"cutscene_fade_step": _json("res://assets/cutscenes/cutscene_fade.json")["fade_step"],
		"talent_cover_percent": _json("res://assets/ui/abilities/talent_cover.json")["cover_percent"],
		"pick_delay": layout["clock"]["pick_delay"],
		"black_fade_color": Color(str(layout["fade"]["color"])),
		"black_fade_fps": layout["fade"]["fps"],
		"black_fade_stop_frame": layout["fade"]["stop_frame"],
		"black_fade_result_frame": layout["fade"]["result_frame"],
		"black_fade_alphas": layout["fade"]["alphas"],
	}
	var fields: Array[String] = []
	for property: Dictionary in tuning.get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			fields.append(property["name"])
	assert_eq(fields.size(), expected.size(), "the test covers every field")
	assert_eq(krin.size(), 14, "a new krin number needs a field")
	for field: String in fields:
		var value: Variant = tuning.get(field)
		assert_true(_same(Array(value) if value is PackedFloat32Array else value, expected.get(field)), "%s is %s, the extracted file has %s" % [field, value, expected.get(field)])


func test_the_battle_backdrops_hold_the_rects_of_the_battle_layout() -> void:
	var backdrops: BattleBackdrops = load("res://resources/battle_backdrops.tres")
	var layout: Dictionary = _json("res://assets/backgrounds/battle/battle_layout.json")
	for kind: String in ["halls", "skies"]:
		var rects: Dictionary[String, Rect2] = backdrops.get(kind)
		assert_eq(rects.size(), layout[kind].size(), kind)
		for label: String in layout[kind]:
			var entry: Dictionary = layout[kind][label]
			assert_true(rects[label].is_equal_approx(Rect2(entry["x"], entry["y"], entry["w"], entry["h"])), "%s %s" % [kind, label])


func test_the_status_bar_look_holds_the_clips_of_the_top_bar_record() -> void:
	var look: StatusBarLook = load(StatusBar.LOOK_PATH)
	var record: Dictionary = _json("res://assets/ui/battle/top_bar/top_bar.json")
	assert_eq(Array(look.life_colors), record["life_colors"].map(func(color: String) -> Color: return Color.html(color)))
	for pair: Array in [[look.life_smoother, "LifeBarSmoother"], [look.focus_smoother, "LifeBarSmoother2"]]:
		var smoother: BarSmoother = pair[0]
		var clip: Dictionary = record["smoothers"][pair[1]]
		var frames: Array = clip["shown"]
		assert_eq([smoother.frame_count, smoother.gain_start_frame], [int(clip["frames"]), int(clip["labels"]["healSmooth"])], pair[1])
		assert_eq([clip["scripts"][str(smoother.loss_end_frame)], clip["scripts"][str(smoother.gain_end_frame)]], ["loss_end", "gain_end"], pair[1])
		assert_eq(smoother.shown, frames.map(func(frame: Dictionary) -> bool: return frame["shown"]), pair[1])
		assert_true(_same(Array(smoother.xs), frames.map(func(frame: Dictionary) -> float: return frame.get("x", 0.0))), "%s x" % pair[1])
		assert_true(_same(Array(smoother.x_scales), frames.map(func(frame: Dictionary) -> float: return frame.get("x_scale", 0.0))), "%s x scale" % pair[1])
		assert_eq(Array(smoother.colors), frames.map(func(frame: Dictionary) -> Color: return Color.html(frame.get("color", "#ffffff"))), pair[1])
	var art: Dictionary = record["art"]["life_fill"]
	var row: Dictionary = record["buff_row"]
	var counter: Dictionary = row["counter"]
	var expected: Dictionary[String, Variant] = {
		"smoother_x_factor": record["smoother_factors"]["x_factor"],
		"smoother_x_offset": record["smoother_factors"]["x_offset"],
		"band_rect": Rect2(art["rect"][0] - art["origin"][0], art["rect"][1] - art["origin"][1], art["rect"][2], art["rect"][3]),
		"life_holder": Vector2(record["bars"]["life"]["x"], record["bars"]["life"]["y"]),
		"life_holder_x_scale": record["bars"]["life"]["scale_x"],
		"focus_holder": Vector2(record["bars"]["focus"]["x"], record["bars"]["focus"]["y"]),
		"focus_holder_x_scale": record["bars"]["focus"]["scale_x"],
		"death_clear_frame": record["death"]["clear_frame"],
		"death_fade_per_frame": record["death"]["fade_per_frame"],
		"buff_slots": row["slots"],
		"buff_offset": row["offset"],
		"buff_space": row["space"],
		"buff_counter_rect": Rect2(counter["rect"][0], counter["rect"][1], counter["rect"][2], counter["rect"][3]),
		"buff_counter_font_size": counter["font_size"],
		"buff_counter_color": Color.html(counter["color"]),
		"buff_counter_alignment": LabelLayout.ALIGNMENTS[counter["align"]],
	}
	for property: Dictionary in look.get_property_list():
		var field: String = property["name"]
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and field not in ["life_colors", "life_smoother", "focus_smoother"]:
			assert_true(_same(look.get(field), expected.get(field)), "%s is %s, the record has %s" % [field, look.get(field), expected.get(field)])


func test_the_combat_text_motion_holds_the_frames_of_the_combat_text_record() -> void:
	var motion: CombatTextMotion = load(CombatTextMotion.PATH)
	var record: Dictionary = _json("res://assets/ui/battle/combat_text.json")
	assert_eq([motion.fps, motion.go_frame, motion.clear_frame], [record["fps"], int(record["go_frame"]), int(record["clear_frame"])])
	assert_true(_same(Array(motion.alphas), record["alphas"]), "the alphas")
	assert_true(_same(Array(motion.offsets), record["offsets"]), "the offsets")


func _through_the_hints_pulse(base: Color, steps: Array) -> Array:
	return steps.map(func(step: Dictionary) -> Color:
		var mult: Array = step["mult"]
		var add: Array = step["add"]
		return Color(base.r * mult[0] + add[0], base.g * mult[1] + add[1], base.b * mult[2] + add[2], base.a * step["alpha"]))


func test_the_speech_hint_colors_are_the_hints_colors_through_each_frame_of_its_clip() -> void:
	var hint: Dictionary = _json("res://assets/ui/battle/speech_box.json")["hint"]
	var pulse: SpeechHintColors = load(SpeechHintColors.PATH)
	assert_eq(Array(pulse.colors), _through_the_hints_pulse(Color(hint["text"]["color"]), hint["colors"]), "the letters")
	assert_eq(Array(pulse.outline_colors), _through_the_hints_pulse(Color(hint["glow"]["color"], hint["glow"]["alpha"]), hint["colors"]), "the glow")


func test_the_frames_of_each_rig_clip_are_the_pngs_of_its_record_at_its_frame_rate() -> void:
	for clip: String in ["shield_clip", "speech_bubble"]:
		var folder: String = "res://assets/ui/battle/%s/" % clip
		var record: Dictionary = _json(folder + clip + ".json")
		var scene: RigClip = autofree(load("res://scenes/battle/%s.tscn" % clip).instantiate())
		var shown: Array = range(scene.frames.get_frame_count(RigClip.ANIMATION)).map(func(index: int) -> String:
			return scene.frames.get_frame_texture(RigClip.ANIMATION, index).resource_path)
		assert_eq(shown, record["frames"].map(func(png: String) -> String: return folder + png), clip)
		assert_eq(scene.frames.get_animation_speed(RigClip.ANIMATION), record["fps"], "%s frame rate" % clip)


func test_the_hint_steps_hold_the_labels_and_strips_of_the_hint_record() -> void:
	var layout: Dictionary = _json("res://assets/ui/menu/hint_steps/hint_steps.json")
	var window: Control = (load("res://scenes/ui/menu/abilities_window.tscn") as PackedScene).instantiate()
	var hint: HintSteps = window.get_node("HintSteps")
	assert_eq([hint.first_tip, hint.tip_count], [int(layout["tips"]["first"]), int(layout["tips"]["count"])])
	var label: String = layout["start"]
	for step: HintStep in hint.steps:
		var entry: Dictionary = layout["steps"][label]
		assert_eq([step.reader, step.clicker], [int(entry["reader"]), int(entry["clicker"])], label)
		assert_eq([String(step.box_strip), String(step.pointer_strip)], [entry["box"], "" if entry["pointer"] == null else entry["pointer"]], label)
		label = entry["next"]
	assert_eq(label, layout["rest"], "the last step goes back to the tip")
	for strip: String in layout["strips"]:
		var shown: Array[String] = []
		for frame: int in hint.strips.get_frame_count(strip):
			shown.append(hint.strips.get_frame_texture(strip, frame).resource_path.trim_prefix("res://assets/ui/menu/hint_steps/"))
		assert_eq(shown, Array(layout["strips"][strip]["frames"], TYPE_STRING, "", null), strip)
		assert_eq(hint.strips.get_animation_speed(strip), layout["fps"], strip)
	assert_eq(hint.strips.get_animation_names().size(), layout["strips"].size())
	window.free()


func test_the_achievement_banners_motion_holds_the_frames_of_its_record() -> void:
	var motion: BannerMotion = load("res://resources/achievement_banner_motion.tres")
	var record: Dictionary = _json("res://assets/ui/achievement_banner/banner.json")
	assert_eq(motion.frame_rate, record["fps"])
	assert_eq([motion.positions.size(), motion.scales.size(), motion.white.size()], [70, 70, 70])
	assert_eq(record["frames"].size(), 70)
	assert_null(record["frames"][0], "the clip shows nothing on the frame it waits on")
	for index: int in range(1, 70):
		var frame: Dictionary = record["frames"][index]
		assert_true(motion.positions[index].is_equal_approx(Vector2(frame["x"], frame["y"])), "frame %d place" % (index + 1))
		assert_almost_eq(motion.scales[index], float(frame["scale"]), 0.00001, "frame %d scale" % (index + 1))
		assert_eq(motion.white[index], frame["white"], "frame %d white" % (index + 1))


func test_each_starting_state_holds_its_json_entry() -> void:
	var points: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JSON_DIR + "starting_state.json"))
	for point: String in points:
		var state: StartingState = load("res://resources/starting_state/%s.tres" % point)
		assert_true(_same(state.equip, points[point]["equip"]), "%s gear" % point)
		assert_true(_same(state.stat_allocation, points[point]["stat_allocation"]), "%s allocation" % point)


func _check_table(rows: Array, expected: Array) -> void:
	assert_eq(rows.size(), expected.size())
	var by_id: Dictionary[int, Resource] = {}
	for row: Resource in rows:
		by_id[row.get("id")] = row
	var differences: Array[String] = []
	for wanted: Resource in expected:
		var id: int = wanted.get("id")
		if not by_id.has(id):
			differences.append("row %d is missing" % id)
			continue
		for property: Dictionary in wanted.get_property_list():
			if not property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
				continue
			var field: String = property["name"]
			if not _same(by_id[id].get(field), wanted.get(field)):
				differences.append("row %d: %s is %s, the JSON has %s" % [id, field, by_id[id].get(field), wanted.get(field)])
	assert_eq(differences, [] as Array[String])


func _check_files(table: String, fields_of: Callable) -> void:
	var rows: Dictionary[int, Dictionary] = {}
	for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(JSON_DIR + table + ".json"))[table]:
		rows[int(row["id"])] = row
	var folder: String = "res://resources/%s/" % table
	var seen: Array[int] = []
	var differences: Array[String] = []
	for file_name: String in DirAccess.get_files_at(folder):
		var resource: Resource = load(folder + file_name)
		var id: int = resource.get("id")
		seen.append(id)
		if not rows.has(id):
			differences.append("%s: no row %d in %s.json" % [file_name, id, table])
			continue
		var fields: Dictionary = fields_of.call(resource, rows[id])
		for field: String in fields:
			if not _same(fields[field][0], fields[field][1]):
				differences.append("%s: %s is %s, %s.json has %s" % [file_name, field, fields[field][0], table, fields[field][1]])
	assert_eq(differences, [] as Array[String])
	seen.sort()
	var ids: Array[int] = rows.keys()
	ids.sort()
	assert_eq(seen, ids, "one file per row of %s.json" % table)


func _same(actual: Variant, expected: Variant) -> bool:
	if _is_number(actual) and _is_number(expected):
		return is_equal_approx(actual, expected) if actual is float else actual == expected
	if actual is Array and expected is Array:
		return actual.size() == expected.size() and range(actual.size()).all(
			func(i: int) -> bool: return _same(actual[i], expected[i]))
	if actual is Dictionary and expected is Dictionary:
		return actual.size() == expected.size() and actual.keys().all(
			func(key: Variant) -> bool: return expected.has(key) and _same(actual[key], expected[key]))
	return typeof(actual) == typeof(expected) and actual == expected


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _is_number(value: Variant) -> bool:
	return value is int or value is float


func _ids(entries: Array) -> Array:
	return entries.map(func(entry: Dictionary) -> Variant: return entry["id"])


func _ordered(values: Dictionary, order: Array[String]) -> Array:
	return order.map(func(key: String) -> Variant: return values[key])
