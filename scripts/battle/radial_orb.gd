class_name RadialOrb
extends Button

@onready var move_icon: TextureRect = $Icon
@onready var cover: TextureRect = $Icon/Cover
@onready var count: Label = $Icon/Count
@onready var _ring_up: TextureRect = $RingUp
@onready var _ring_over: TextureRect = $RingOver


func _ready() -> void:
	for change: Signal in [mouse_entered, mouse_exited, button_down, button_up]:
		change.connect(_show_ring, CONNECT_DEFERRED)


# It runs deferred after each mouse or press change, because Control emits
# mouse_entered before the Button marks itself hovered. A Flash button that is
# pressed and then dragged off shows its over art until the release, as Ruffle's
# DragOut arm in avm1_button.rs does, so a held press off the orb is "over".
func _show_ring() -> void:
	_ring_over.visible = is_pressed() or is_hovered()
	_ring_up.visible = not _ring_over.visible
