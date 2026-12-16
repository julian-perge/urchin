# hint_steps.gd
# The tutorial steps of the Abilities window's hint box, the clip `reader`
# (DefineSprite 3059) on frame 25 of the original's menu clip.
#
# The clip rests on its label `stable`, where the window's HintLabel shows a
# random tip. When the window opens and the player has upgrade points, the
# clip's onClipEvent(load) sends it to `level` instead
# (DefineSprite_3142/frame_25/PlaceObject2_3059_675). Each later label shows
# one step, and a click on the box goes to the next label, until the click on
# the last step goes back to `stable` and its frame script picks a new tip.
#
# A box strip holds the 40 frames of the glowing box. It plays on from one label to
# the next, as the box does in the original, because every step label keeps
# the same box clip. A pointer strip holds one label's loop of the bar and the
# arrow, which starts again each time the label is entered.
#
# Each playhead is one number that advance() steps at the SWF's frame rate, as
# in ShieldClip, so a test can step it frame by frame.
class_name HintSteps
extends Control

# The Label that shows the tip on the resting label.
@export var tip_label: Label
@export var steps: Array[HintStep]
@export var strips: SpriteFrames
@export var first_tip: int
@export var tip_count: int

# The frame each strip shows, counted from 1 as in the SWF.
var box_frame: int = 1
var pointer_frame: int = 1
# The step the clip shows, or null on the resting label.
var current: HintStep
var _frames_due: float = 0.0

@onready var _click_button: Button = $ClickButton


func _process(delta: float) -> void:
	if is_visible_in_tree():
		advance(delta)


# The clip's onClipEvent(load), which runs each time the window opens. It goes
# to the first step when the player has ability or attribute points to spend,
# and rests on the tip otherwise. The clip is placed new on each opening, so
# the box starts again from its first frame even when the window closed on a
# step.
func open(save: PlayerSave) -> void:
	var points: int = 0 if save == null else save.skill_points + save.stat_points
	box_frame = 1
	_frames_due = 0.0
	_show(steps[0] if points > 0 else null)


# The release handler of the label's button, which goes to the next label.
func click() -> void:
	if current == null:
		return
	var next: int = steps.find(current) + 1
	_show(steps[next] if next < steps.size() else null)


# Steps the playheads on by `delta` seconds at the SWF's frame rate. _process()
# passes the real time, and a test calls this directly after set_process(false).
func advance(delta: float) -> void:
	if current == null:
		return
	_frames_due += delta * strips.get_animation_speed(current.box_strip)
	while _frames_due >= 1.0:
		_frames_due -= 1.0
		box_frame = box_frame % strips.get_frame_count(current.box_strip) + 1
		if current.pointer_strip != &"":
			pointer_frame = pointer_frame % strips.get_frame_count(current.pointer_strip) + 1
	current.show_frames(strips, box_frame, pointer_frame)


func _show(next: HintStep) -> void:
	current = next
	tip_label.visible = next == null
	_click_button.visible = next != null
	for step: HintStep in steps:
		step.visible = step == next
	if next == null:
		# DefineSprite_3059/frame_1/DoAction.as picks MENU[first + random(count)].
		tip_label.text = Strings.menu(first_tip + randi() % tip_count)
		return
	pointer_frame = 1
	next.show_frames(strips, box_frame, pointer_frame)
