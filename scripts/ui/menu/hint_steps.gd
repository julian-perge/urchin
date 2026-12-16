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

const LAYOUT_PATH: String = "res://assets/ui/menu/hint_steps/hint_steps.json"
const ART_DIR: String = "res://assets/ui/menu/hint_steps/"
const ALIGNMENTS: Dictionary = {
	"left": HORIZONTAL_ALIGNMENT_LEFT,
	"center": HORIZONTAL_ALIGNMENT_CENTER,
	"right": HORIZONTAL_ALIGNMENT_RIGHT,
}

# The Label that shows the tip on the resting label.
@export var tip_label: Label

var steps: Array[HintStep] = []
var strips: SpriteFrames = SpriteFrames.new()
var first_tip: int
var tip_count: int
# The frame each strip shows, counted from 1 as in the SWF.
var box_frame: int = 1
var pointer_frame: int = 1
# The step the clip shows, or null on the resting label.
var current: HintStep
var _frames_due: float = 0.0
var _click_button: Button


func _ready() -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
	first_tip = layout["tips"]["first"]
	tip_count = layout["tips"]["count"]
	for strip_name: String in layout["strips"]:
		strips.add_animation(strip_name)
		strips.set_animation_speed(strip_name, layout["fps"])
		for png: String in layout["strips"][strip_name]["frames"]:
			strips.add_frame(strip_name, load(ART_DIR + png))
	_click_button = Button.new()
	_click_button.name = "ClickButton"
	_click_button.flat = true
	_click_button.focus_mode = Control.FOCUS_NONE
	_click_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for style: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		_click_button.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	_click_button.pressed.connect(click)
	_click_button.visible = false
	add_child(_click_button)
	var state: String = layout["start"]
	while state != layout["rest"]:
		var entry: Dictionary = layout["steps"][state]
		var hit: Array = entry["button"]
		_click_button.position = Vector2(hit[0], hit[1])
		_click_button.size = Vector2(hit[2], hit[3])
		var step := HintStep.new()
		step.name = state.to_pascal_case()
		step.reader = entry["reader"]
		step.clicker = entry["clicker"]
		step.mouse_filter = Control.MOUSE_FILTER_IGNORE
		step.visible = false
		_place_label(step, "StepLabel", entry["reader_field"])
		_place_label(step, "ClickLabel", entry["clicker_field"])
		step.box_strip = entry["box"]
		_place_art(step, "BoxArt", layout["strips"], entry["box"])
		if entry["pointer"] != null:
			step.pointer_strip = entry["pointer"]
			_place_art(step, "PointerArt", layout["strips"], entry["pointer"])
		add_child(step)
		for node: String in ["Step", "Click"]:
			var rect: Array = entry["reader_field" if node == "Step" else "clicker_field"]["rect"]
			(step.get_node(node + "Label") as Label).size = Vector2(rect[2], rect[3])
		steps.append(step)
		state = entry["next"]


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


func _place_art(step: HintStep, node_name: String, rects: Dictionary, strip_name: String) -> void:
	var art := TextureRect.new()
	art.name = node_name
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.texture = strips.get_frame_texture(strip_name, 0)
	var rect: Dictionary = rects[strip_name]["rect"]
	art.position = Vector2(rect["x"], rect["y"])
	art.size = Vector2(rect["w"], rect["h"])
	step.add_child(art)


# Draws a field as test_screen_rects.gd checks a text piece: font 65 in the
# theme's bold face and font 295 through RegularLabel, and the line pitch as
# the font's height plus the line spacing.
func _place_label(step: HintStep, node_name: String, field: Dictionary) -> void:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.theme_type_variation = &"" if field["bold"] else &"RegularLabel"
	var font_size: int = roundi(float(field["font_size"]))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.html(field["color"]))
	label.horizontal_alignment = ALIGNMENTS[field["align"]]
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if field["wrap"] else TextServer.AUTOWRAP_OFF
	var height: float = ThemeDB.get_project_theme().get_font("font", "Label" if field["bold"] else "RegularLabel").get_height(font_size)
	label.add_theme_constant_override("line_spacing", roundi(float(field["line_pitch"]) - height))
	var rect: Array = field["rect"]
	label.position = Vector2(rect[0], rect[1])
	label.size = Vector2(rect[2], rect[3])
	step.add_child(label)
