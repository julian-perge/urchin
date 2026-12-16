class_name BattleTuning
extends Resource

const PATH: String = "res://resources/battle_tuning.tres"

@export var body_move: float
@export var bolt_fade_in_step: float
@export var bolt_increase: float
@export var bolt_miss_x: float
@export var bolt_speed: float
@export var bolt_start_rise: float
@export var bolt_time: float
@export var bolt_trail_growth: float
@export var melee_attack_cd: int
@export var melee_attack_end_cd: int
@export var melee_dash_base: float
@export var melee_dash_slope: float
@export var melee_home_tolerance: float
@export var melee_runback_slope: float
@export var melee_step_cap: float
@export var radial_cover_percent: float
@export var radial_cover_percent_fading_in: float
@export var radial_fade_in_step: float
@export var radial_fade_out_step: float
@export var ring_fade_in_step: float
@export var ring_fade_out_step: float
@export var cutscene_fade_step: float
@export var talent_cover_percent: float
@export var pick_delay: int
@export var black_fade_color: Color
@export var black_fade_fps: float
@export var black_fade_stop_frame: int
@export var black_fade_result_frame: int
@export var black_fade_alphas: PackedFloat32Array
