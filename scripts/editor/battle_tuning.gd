@tool
extends EditorScript

const KRIN_FIELDS: Dictionary[String, String] = {
	"body_move": "krinBodyMove",
	"bolt_increase": "krinBoltIncrease",
	"bolt_miss_x": "krinBoltMissX",
	"bolt_speed": "krinBoltSpeed",
	"bolt_start_rise": "krinBoltStartRise",
	"bolt_time": "krinBoltTime",
	"bolt_trail_growth": "krinBoltTrailGrowth",
	"melee_attack_cd": "krinMeleeAttackCD",
	"melee_attack_end_cd": "krinMeleeAttackEndCD",
	"melee_dash_base": "krinMeleeDashBase",
	"melee_dash_slope": "krinMeleeDashSlope",
	"melee_home_tolerance": "krinMeleeHomeTolerance",
	"melee_runback_slope": "krinMeleeRunbackSlope",
	"melee_step_cap": "krinMeleeStepCap",
}


func _run() -> void:
	var err: int = ResourceSaver.save(_tuning(_read("res://assets/backgrounds/battle/battle_layout.json")), BattleTuning.PATH)
	if err != OK:
		print("Failed to save the battle tuning: err %s" % err)


func _tuning(layout: Dictionary) -> BattleTuning:
	var tuning: BattleTuning = BattleTuning.new()
	var krin: Dictionary = _read("res://assets/battle/krin_settings.json")
	for field: String in KRIN_FIELDS:
		tuning.set(field, krin[KRIN_FIELDS[field]])
	tuning.bolt_fade_in_step = _read("res://assets/vfx/bolts/bolt_fade.json")["fade_in_step"]
	var radial: Dictionary = _read("res://assets/ui/battle/radial_menu_fade.json")
	tuning.radial_cover_percent = radial["cover_percent"]
	tuning.radial_cover_percent_fading_in = radial["cover_percent_fading_in"]
	tuning.radial_fade_in_step = radial["fade_in_step"]
	tuning.radial_fade_out_step = radial["fade_out_step"]
	var ring: Dictionary = _read("res://assets/ui/battle/fighter_ring_fade.json")
	tuning.ring_fade_in_step = ring["fade_in_step"]
	tuning.ring_fade_out_step = ring["fade_out_step"]
	tuning.cutscene_fade_step = _read("res://assets/cutscenes/cutscene_fade.json")["fade_step"]
	tuning.talent_cover_percent = _read("res://assets/ui/abilities/talent_cover.json")["cover_percent"]
	tuning.pick_delay = layout["clock"]["pick_delay"]
	var fade: Dictionary = layout["fade"]
	tuning.black_fade_color = Color(str(fade["color"]))
	tuning.black_fade_fps = fade["fps"]
	tuning.black_fade_stop_frame = fade["stop_frame"]
	tuning.black_fade_result_frame = fade["result_frame"]
	tuning.black_fade_alphas = PackedFloat32Array(fade["alphas"])
	return tuning


func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
