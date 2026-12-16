# radial_menu.gd
# The ring of ability orbs that fans out around a clicked unit while the player
# decides. battle_scene.gd keeps one for the whole battle, hands it the units
# and the two lookups through setup(), opens it when a unit is clicked, and sets
# decision_open as the turn loop opens and closes the decision.
#
# The eight orbs are fixed children, one per bar slot, the way the original's
# selector clip holds thing0 to thing7. Opening dresses them for the current bar
# and closing hides them, so no orb is ever created or freed.
#
# advance() plays the original ring's enterFrame once per SWF frame, from a clock
# the menu keeps itself, rather than through a Timer and a Tween. With neither
# of those, nothing can outlive a menu. A Tween that outlived its menu once
# closed the next menu to open (08dc6a7).
extends Control
class_name RadialMenu

signal move_picked(bar_index: int, move_id: int, target_slot: int)
# A click on an orb whose move the player cannot pick, with the message the
# Combat text banner shows for its Refusal. The menu stays open.
signal pick_refused(message: String)

# The ring's enterFrame adds a step to the clip's alpha each frame while it fades
# in, and takes a smaller step off each frame the mouse is off it. It sets the
# black cover's alpha to one value while the ring fades in and to a higher one
# once it has (frame_217/PlaceObject3_3382_500 enterFrame, lines 16, 32-35, 42
# and 50). The alpha is in Flash's 1/256 steps (FlashAlpha).
static var _tuning: BattleTuning = load(BattleTuning.PATH)
# Render deltas that add up to a whole SWF frame can fall short of it by a float
# rounding error, so a frame counts as passed within this margin.
const FRAME_EPSILON: float = 0.000001

# Setting this false closes any menu that is up, and open() does nothing until
# it is true again.
var decision_open: bool = false:
	set(value):
		decision_open = value
		if not decision_open:
			_close()

var _units: Dictionary = {}
var _moves_by_id: Dictionary = {}
var _buffs_by_id: Dictionary = {}
var _target_slot: int = -1
var _tooltip_up: bool = false
var _frame_time: float = 0.0
var _frame_clock: float = 0.0
var _alpha: int = 0
# The original's "clicker" flag: true from the click until the fade-in ends.
var _fading_in: bool = false

@onready var orbs: Array[RadialOrb] = [$Orb0, $Orb1, $Orb2, $Orb3, $Orb4, $Orb5, $Orb6, $Orb7]
@onready var _box: Control = $Box


func _ready() -> void:
	_frame_time = 1.0 / _tuning.black_fade_fps
	for bar_index in orbs.size():
		var orb: RadialOrb = orbs[bar_index]
		orb.pressed.connect(_on_orb_pressed.bind(bar_index))
		orb.mouse_entered.connect(_on_orb_entered.bind(bar_index))
		orb.mouse_exited.connect(_on_orb_exited)


func _process(delta: float) -> void:
	advance(delta, get_global_mouse_position())


func setup(units: Dictionary, moves_by_id: Dictionary, buffs_by_id: Dictionary) -> void:
	_units = units
	_moves_by_id = moves_by_id
	_buffs_by_id = buffs_by_id


# A click shows the clip at alpha 0 and starts its fade-in
# (frame_217/DoAction_3.as:46-48).
func open(target_slot: int, centre: Vector2) -> void:
	if not decision_open:
		return
	var target: CombatUnit = _units.get(target_slot)
	if target == null or not target.active:
		return
	_close()
	var player: CombatUnit = _units.get(BattleRunner.PLAYER_SLOT)
	if player == null:
		return
	var any_orb_shown: bool = false
	for bar_index in orbs.size():
		if _dress_orb(bar_index, player, target):
			any_orb_shown = true
	if not any_orb_shown:
		return
	_target_slot = target_slot
	position = centre
	_alpha = 0
	_fading_in = true
	_set_cover_alpha(_tuning.radial_cover_percent_fading_in)
	modulate.a = 0.0
	visible = true


# Plays one enterFrame of the ring for each whole SWF frame that delta completes,
# with the mouse at pointer. _process() passes the real mouse, and a test calls
# this directly after set_process(false) to pass a known point.
func advance(delta: float, pointer: Vector2) -> void:
	if not visible:
		return
	_frame_clock += delta
	while visible and _frame_clock >= _frame_time - FRAME_EPSILON:
		_frame_clock -= _frame_time
		_play_frame(pointer)


# One enterFrame of the ring (frame_217/PlaceObject3_3382_500 enterFrame). The
# fade-in runs to 100 and ends on the frame after, and only then does the mouse
# count. Off the clip alpha falls until the clip hides at 0, and over it alpha
# goes straight back to 100.
func _play_frame(pointer: Vector2) -> void:
	if _fading_in:
		if FlashAlpha.to_percent(_alpha) < 100.0:
			_alpha = FlashAlpha.add(_alpha, _tuning.radial_fade_in_step)
		else:
			_alpha = FlashAlpha.from_percent(100.0)
			_fading_in = false
			_set_cover_alpha(_tuning.radial_cover_percent)
	elif not _is_over_menu(pointer):
		_alpha = FlashAlpha.add(_alpha, -_tuning.radial_fade_out_step)
		if _alpha <= 0:
			_close()
			return
	else:
		_alpha = FlashAlpha.from_percent(100.0)
	modulate.a = FlashAlpha.multiplier(_alpha)


func _set_cover_alpha(percent: float) -> void:
	for orb in orbs:
		orb.cover.modulate.a = FlashAlpha.multiplier(FlashAlpha.from_percent(percent))


func _close() -> void:
	visible = false
	_fading_in = false
	_frame_clock = 0.0
	if _tooltip_up:
		_tooltip_up = false
		GameTooltip.hide_tooltip()


# The original tests the mouse with hitTest and no shape flag, which tests the
# clip's bounding box, so the gaps between orbs, an empty slot and the unit
# inside the ring all count as over it (enterFrame line 48).
func _is_over_menu(point: Vector2) -> bool:
	return (_box.get_global_transform() * Rect2(Vector2.ZERO, _box.size)).has_point(point)


# Returns whether this bar slot shows an orb.
func _dress_orb(bar_index: int, player: CombatUnit, target: CombatUnit) -> bool:
	var orb: RadialOrb = orbs[bar_index]
	var move: Ability = _move_on_bar(player, bar_index)
	orb.visible = move != null
	if move == null:
		return false
	# The ring darkens an orb for a bad target or a cooldown and for nothing else,
	# and it tests the cooldown on its own, so a cooldown darkens its orb even when
	# another check names the message (frame_217/PlaceObject3_3382_500
	# enterFrame, lines 15-29). refusal() tests the target before anything else,
	# so it names BAD_TARGET whenever the target is wrong.
	var bad_target: bool = MoveLegality.refusal(player, move, bar_index, target, _buffs_by_id) == MoveLegality.Refusal.BAD_TARGET
	var turns_left: int = int(player.ability_cooldowns[bar_index]) if bar_index < player.ability_cooldowns.size() else 0
	orb.cover.visible = bad_target or turns_left > 0
	orb.count.text = str(turns_left) if turns_left > 0 else ""
	orb.move_icon.texture = AbilityIcon.for_move(move)
	return true


# An empty ("None") slot is the only thing that hides an orb - the source's
# refreshOrbs() never renumbers around a temporarily-unusable one, it only hides
# move id 0.
func _move_on_bar(player: CombatUnit, bar_index: int) -> Ability:
	if bar_index >= player.equipped_moves.size():
		return null
	var move_id: int = int(player.equipped_moves[bar_index])
	return null if move_id == 0 else _moves_by_id.get(move_id)


# The original's orb buttons call addMoveForPlayer with no gate of their own, so
# every orb takes the click, darkened or not. Only a pick that passes every
# check closes the menu (frame_42/DoAction_11.as:60-104).
func _on_orb_pressed(bar_index: int) -> void:
	var player: CombatUnit = _units[BattleRunner.PLAYER_SLOT]
	var move: Ability = _move_on_bar(player, bar_index)
	var refusal: MoveLegality.Refusal = MoveLegality.refusal(player, move, bar_index, _units.get(_target_slot), _buffs_by_id)
	if refusal != MoveLegality.Refusal.NONE:
		pick_refused.emit(MoveLegality.message(refusal))
		return
	var move_id: int = int(player.equipped_moves[bar_index])
	_close()
	move_picked.emit(bar_index, move_id, _target_slot)


func _on_orb_entered(bar_index: int) -> void:
	var move: Ability = _move_on_bar(_units[BattleRunner.PLAYER_SLOT], bar_index)
	GameTooltip.show_sections(
		_tooltip_sections(move), orbs[bar_index], null, Color.WHITE, TooltipTheme.TEXT_WIDTH_ABILITY, "", true
	)
	_tooltip_up = true


func _on_orb_exited() -> void:
	_tooltip_up = false
	GameTooltip.hide_tooltip()


func _tooltip_sections(move: Ability) -> Array:
	var sections: Array = [
		{"bg_color": TooltipTheme.BG_HEADER, "lines": [{"text": move.display_name, "color": TooltipTheme.TEXT_TITLE}]},
		{"bg_color": TooltipTheme.BG_COST, "lines": [{"text": move.tooltip_cost, "color": TooltipTheme.TEXT_SUBHEADER}]},
	]
	if not move.tooltip_description.is_empty():
		sections.append({"bg_color": TooltipTheme.BG_BODY, "lines": [{"text": move.tooltip_description, "color": TooltipTheme.TEXT_BODY}]})
	return sections

