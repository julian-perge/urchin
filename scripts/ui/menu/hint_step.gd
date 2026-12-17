class_name HintStep
extends Control

@export var reader: int
@export var clicker: int
@export var box_strip: StringName
@export var pointer_strip: StringName

@onready var _box_art: TextureRect = $BoxArt
@onready var _pointer_art: TextureRect = get_node_or_null("PointerArt")


func _ready() -> void:
	($StepLabel as Label).text = Strings.menu(reader)
	($ClickLabel as Label).text = Strings.menu(clicker)


func show_frames(strips: SpriteFrames, box_frame: int, pointer_frame: int) -> void:
	_box_art.texture = strips.get_frame_texture(box_strip, box_frame - 1)
	if _pointer_art != null:
		_pointer_art.texture = strips.get_frame_texture(pointer_strip, pointer_frame - 1)
