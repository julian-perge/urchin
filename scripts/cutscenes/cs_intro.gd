# cs_intro.gd
# CS_INTRO, the text screen the original opens the Tutorial on: four lines over a
# dark gradient. The original draws it from the root timeline and not from an
# animation, so CutscenePlayer shows this scene where it plays a clip for every
# other Cutscene.
#
# The lines are MENU[86] to MENU[89], which the original's frame script puts in
# its four text fields (frame_263/DoAction.as:2-5). They are not the text the
# fields bake in as their initialText, which differs from MENU[86] in the first
# field. The extractor never writes it.
#
# The gradient is 800x575, the Stage's size, and so is the game's viewport. The
# gradient fills the viewport without scaling, and the lines sit at their Stage
# coordinates.
class_name CsIntro
extends Control

# How long the original holds the lines, in seconds. It is the frame count of the
# original's silent timer sprite, at the SWF's frame rate.
@export var hold_seconds: float
