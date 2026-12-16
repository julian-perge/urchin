# hub_fade.gd
# The Hub's fade-in, the original's clip 2837, which the Navigation frame places
# above every Window and the Info card. It shows the clip's black at the clip's
# load alpha when the Hub opens, and takes the clip's step off that alpha once
# for each SWF frame until it is clear, as the clip's enterFrame handler does
# (frame_181/PlaceObject2_2837_1660). The clip fades back to black only when a
# script sets its frameGo, and no script in the original does, so the port has
# no fade-out.
class_name HubFade
extends ColorRect

@export var start_alpha: float
@export var alpha_step: float
@export var frame_rate: float

# The clip's _alpha in Flash's 1/256 steps (FlashAlpha). It goes below 0 on its
# last step, as in the original, and Flash draws that as clear.
var _alpha: int = 0
var _elapsed: float = 0.0

@onready var _frame_seconds: float = 1.0 / frame_rate


func _ready() -> void:
	restart()


# Shows the black at the load alpha again and starts the steps over, as the
# original does each time a jump to Navigation places the clip again.
func restart() -> void:
	_alpha = FlashAlpha.from_percent(start_alpha)
	_elapsed = 0.0
	_show_alpha()
	set_process(true)


func _process(delta: float) -> void:
	advance(delta)


# Moves the fade on by `delta` seconds of display time. Flash plays a slow
# frame late and drops none, so a long delta still steps only once and drops the
# time it ran over. A delta of a normal length keeps the time it ran over, so
# the steps keep the SWF's frame rate when the frames of the display do not
# divide it evenly.
func advance(delta: float) -> void:
	_elapsed += delta
	if _elapsed < _frame_seconds:
		return
	_elapsed -= _frame_seconds
	if _elapsed >= _frame_seconds:
		_elapsed = 0.0
	step_frame()
	if _alpha <= 0:
		set_process(false)


# One run of the clip's enterFrame handler.
func step_frame() -> void:
	if _alpha > 0:
		_alpha = FlashAlpha.add(_alpha, -alpha_step)
	_show_alpha()


func _show_alpha() -> void:
	color.a = FlashAlpha.multiplier(_alpha)
