# combat_text_banner.gd
# The Combat text banner, the original's KrinCombatText (DefineSprite 2852): a
# line of text over a pink band near the top of the Battle screen. It tells the
# player the Refusal of a pick they cannot make, or why their own move failed as
# it dispatched. The Hub shows the same clip higher up, for the hotbar's Respec
# button. battle_scene.tscn and game.tscn hold where each one sits, and
# CombatTextMotion holds how the clip slides and fades.
#
# The clip waits on its empty frame 1. Its GO frame, frame 2, copies the message
# into the text field, and from there the clip slides up and fades in, holds,
# empties the text on frame 125 and slides down as it fades out until frame 136,
# then loops to frame 1 and stops. show_text() is the original's
# gotoAndPlay("GO"), which starts the banner over with the new text. It is not
# called show() because every Control already has one. show_if_idle() is the
# original's bare play(), which leaves a banner that is already up alone
# (frame_217/DoAction.as:19-26).
#
# The playhead is one number that advance() steps at the SWF's frame rate,
# rather than a Timer and a Tween, so nothing can outlive the banner. A Tween
# that outlived the Radial menu once closed the next menu to open (08dc6a7).
extends Control
class_name CombatTextBanner

# The frame that runs stop() and shows nothing, which the clip loops back to.
const IDLE_FRAME: int = 1

static var _motion: CombatTextMotion = load(CombatTextMotion.PATH)

var _frame: int = IDLE_FRAME
# The time since the playhead last stepped, counted in frames of the SWF.
var _frames_due: float = 0.0

@onready var label: Label = $Label
@onready var _origin: Vector2 = position


func _ready() -> void:
	_show_frame()


func _process(delta: float) -> void:
	advance(delta)


func show_text(text: String) -> void:
	label.text = text
	_frame = _motion.go_frame
	_frames_due = 0.0
	_show_frame()


func show_if_idle(text: String) -> void:
	if not is_up():
		show_text(text)


func is_up() -> bool:
	return _frame != IDLE_FRAME


# Steps the playhead on by `delta` seconds at the SWF's frame rate. _process()
# passes the real time, and a test calls this directly after set_process(false).
func advance(delta: float) -> void:
	if not is_up():
		return
	_frames_due += delta * _motion.fps
	while _frames_due >= 1.0 and is_up():
		_frames_due -= 1.0
		_frame += 1
		if _frame > _motion.alphas.size():
			_frame = IDLE_FRAME
			_frames_due = 0.0
		elif _frame == _motion.clear_frame:
			label.text = ""
	_show_frame()


func _show_frame() -> void:
	visible = is_up()
	position = _origin + Vector2(0.0, _motion.offsets[_frame - 1])
	modulate.a = _motion.alphas[_frame - 1]
