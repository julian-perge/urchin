class_name AchievementBanner
extends Control

const LAYOUT_PATH: String = "res://assets/ui/achievement_banner/banner.json"
const PLATE: Texture2D = preload("res://assets/ui/achievement_banner/plate.png")
const WHITE_PLATE: Texture2D = preload("res://assets/ui/achievement_banner/plate_white.png")
const IDLE_FRAME: int = 1

var _layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
var _frame: int = IDLE_FRAME
var _frames_due: float = 0.0

@onready var _plate: Control = $Plate
@onready var _art: TextureRect = $Plate/Art
@onready var _labels: Dictionary[String, Label] = {"title": $Plate/Title, "name": $Plate/Name}


func _ready() -> void:
	position = Vector2(_layout["position"]["x"], _layout["position"]["y"])
	var plate: Dictionary = _layout["plate"]
	_art.position = Vector2(plate["x"], plate["y"])
	_art.size = Vector2(plate["w"], plate["h"])
	for text: String in _labels:
		var layout: Dictionary = _layout["texts"][text]
		var label: Label = _labels[text]
		label.position = Vector2(layout["rect"]["x"], layout["rect"]["y"])
		label.size = Vector2(layout["rect"]["w"], layout["rect"]["h"])
		label.horizontal_alignment = LabelLayout.ALIGNMENTS[layout["align"]]
		label.add_theme_font_size_override("font_size", int(layout["size"]))
		label.add_theme_color_override("font_color", Color(layout["color"]))
	_art.texture = PLATE
	var held: Dictionary = _layout["frames"][13]
	_plate.position = Vector2(held["x"], held["y"])
	_labels["title"].text = Strings.text("ACHSAY", 0)
	_show_frame()


func _process(delta: float) -> void:
	advance(delta)


func show_achievement(achievement_id: int) -> void:
	_labels["name"].text = Strings.text("ACH", achievement_id)
	_frame = IDLE_FRAME + 1
	_frames_due = 0.0
	_show_frame()


func take_down() -> void:
	_frame = IDLE_FRAME
	_show_frame()


func is_up() -> bool:
	return _frame != IDLE_FRAME


func advance(delta: float) -> void:
	if not is_up():
		return
	_frames_due += delta * float(_layout["fps"])
	while _frames_due >= 1.0 and is_up():
		_frames_due -= 1.0
		_frame = _frame + 1 if _frame < _layout["frames"].size() else IDLE_FRAME
	_show_frame()


func _show_frame() -> void:
	visible = is_up()
	if not visible:
		return
	var frame: Dictionary = _layout["frames"][_frame - 1]
	_plate.position = Vector2(frame["x"], frame["y"])
	_plate.scale = Vector2.ONE * float(frame["scale"])
	_art.texture = WHITE_PLATE if frame["white"] else PLATE
	for text: String in _labels:
		var color: Color = Color.WHITE if frame["white"] else Color(_layout["texts"][text]["color"])
		_labels[text].add_theme_color_override("font_color", color)
