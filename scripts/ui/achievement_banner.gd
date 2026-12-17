class_name AchievementBanner
extends Control

const IDLE_FRAME: int = 1

@export var motion: BannerMotion

var _frame: int = IDLE_FRAME
var _frames_due: float = 0.0

@onready var _plate: Control = $Plate
@onready var _art: TextureRect = $Plate/Art
@onready var _white_art: TextureRect = $Plate/WhiteArt
@onready var _name_label: Label = $Plate/Name
@onready var _name_color: Color = _name_label.get_theme_color("font_color")


func _ready() -> void:
	($Plate/Title as Label).text = Strings.text("ACHSAY", 0)
	_show_frame()


func _process(delta: float) -> void:
	advance(delta)


func show_achievement(achievement_id: int) -> void:
	_name_label.text = Strings.text("ACH", achievement_id)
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
	_frames_due += delta * motion.frame_rate
	while _frames_due >= 1.0 and is_up():
		_frames_due -= 1.0
		_frame = _frame + 1 if _frame < motion.positions.size() else IDLE_FRAME
	_show_frame()


func _show_frame() -> void:
	visible = is_up()
	if not visible:
		return
	var white: bool = motion.white[_frame - 1]
	_plate.position = motion.positions[_frame - 1]
	_plate.scale = Vector2.ONE * motion.scales[_frame - 1]
	_art.visible = not white
	_white_art.visible = white
	_name_label.add_theme_color_override("font_color", Color.WHITE if white else _name_color)
