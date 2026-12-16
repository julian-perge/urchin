# stance_row.gd
# One member row in the battle bottom bar, the original's sprite 3311. Its
# `active` frame shows a companion's name and the five aggression-preset
# buttons, and its `inactive` frame shows the text of MENU[52] in place of them.
# battle_scene.gd keeps one per slot, wires each button's press to that
# companion's party id and mode, calls show_active() or show_inactive() at each
# Decision, and calls set_selected() when the stance changes.
#
# The art is the original's own, extracted by dev/urchin_dev/swf/extract/
# battle_screen.py. The scene holds every position, and the rect test compares
# them with what that script measured off the SWF.
extends Control
class_name StanceRow

@onready var name_label: Label = $NameLabel
@onready var panel: TextureRect = $Panel
@onready var inactive_label: Label = $InactiveLabel
@onready var buttons: Array[TextureButton] = [$Mode0, $Mode1, $Mode2, $Mode3, $Mode4]

# The stance button's tooltip, MENU[54 + n] + " " + MENU[64] over MENU[59 + n]
# for mode n (DefineSprite_3306, the enterFrame of PlaceObject2_3305_1).
const STANCE_NAMES: int = 54
const STANCE_TEXTS: int = 59
const MODE_WORD: int = 64
const INACTIVE_TEXT: int = 52


static func stance_title(mode: int) -> String:
	return "%s %s" % [Strings.menu(STANCE_NAMES + mode), Strings.menu(MODE_WORD)]


static func stance_text(mode: int) -> String:
	return Strings.menu(STANCE_TEXTS + mode)


func _ready() -> void:
	for mode in buttons.size():
		var button: TextureButton = buttons[mode]
		button.mouse_entered.connect(func(): GameTooltip.show_title_and_body(stance_title(mode), stance_text(mode), button))
		button.mouse_exited.connect(GameTooltip.hide_tooltip)
	inactive_label.text = Strings.menu(INACTIVE_TEXT)


func setup(unit_name: String) -> void:
	name_label.text = unit_name


# Shows the `active` frame: the name and the five buttons. This is the row's state
# until show_inactive() is called.
func show_active() -> void:
	_show_frame(true)


# Shows the `inactive` frame, which the original shows for a slot whose unit is
# not active (frame_217/PlaceObject2_3389_480 enterFrame, lines 696 to 746).
func show_inactive() -> void:
	_show_frame(false)


func _show_frame(active: bool) -> void:
	name_label.visible = active
	for button in buttons:
		button.visible = active
	inactive_label.visible = not active


# The original marks the picked stance by putting the WHITE cover on that one
# button and the BLACK cover on the other four (setAG, in DefineSprite 3312's
# own onClipEvent(load)).
func set_selected(mode: int) -> void:
	for index in buttons.size():
		buttons[index].get_node("Cover").visible = index != mode
		buttons[index].get_node("SelectedCover").visible = index == mode
