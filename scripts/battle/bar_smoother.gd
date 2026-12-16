class_name BarSmoother
extends Resource

@export var frame_count: int
@export var gain_start_frame: int
@export var loss_end_frame: int
@export var gain_end_frame: int
@export var shown: Array[bool]
@export var xs: PackedFloat32Array
@export var x_scales: PackedFloat32Array
@export var colors: PackedColorArray
