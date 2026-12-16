# rig_clip.gd
# A clip that the original's fighter rig (DefineSprite 2676) holds beside the
# doll: the Shield clip (DefineSprite 2675), which the Fighter presenter plays on
# a Shield block, and the Speech bubble (DefineSprite 2674), which it plays on the
# speaker as each line starts (frame_217/PlaceObject2_3389_480 enterFrame, line
# 842).
#
# The clip rests on its frame 1, which shows nothing and runs stop(). play() runs
# it from there to its last frame, and then it loops back to frame 1 and stops
# again, the way the original's playhead wraps round to that stop().
#
# The playhead is one number that advance() steps at the SWF's frame rate, as in
# FloatingNumber and ResultFlash, so a test can step it frame by frame and
# nothing outlives the battle.
class_name RigClip
extends Node2D

const ANIMATION: StringName = &"default"

@export var frames: SpriteFrames

# The frame the clip shows, counted from 1 as in the SWF.
var frame: int = 1

var _playing: bool = false
# The time since the playhead last stepped, counted in frames of the SWF.
var _frames_due: float = 0.0

@onready var sprite: Sprite2D = $Sprite


func _process(delta: float) -> void:
	advance(delta)


func is_playing() -> bool:
	return _playing


# The original's play(), which leaves the playhead where it is until the SWF's
# next frame. Like Flash's play(), it changes nothing while the clip plays.
func play() -> void:
	_playing = true


# Steps the playhead on by `delta` seconds at the SWF's frame rate. _process()
# passes the real time, and a test calls this directly after set_process(false).
func advance(delta: float) -> void:
	if not _playing:
		return
	_frames_due += delta * frames.get_animation_speed(ANIMATION)
	while _frames_due >= 1.0 and _playing:
		_frames_due -= 1.0
		frame += 1
		if frame > frames.get_frame_count(ANIMATION):
			frame = 1
			_playing = false
			_frames_due = 0.0
	sprite.texture = frames.get_frame_texture(ANIMATION, frame - 1)
