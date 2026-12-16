# FighterPresenter on its own, with a hand-made unit and hand-made results and
# no battle scene or save behind it. Fades are stepped with custom_step(), the
# doll's swing with its own _process() and Floating numbers with their layer's
# advance(), so nothing here waits on real time.
extends GutTest

const AlphaSteps = preload("res://test/alpha_steps.gd")
const FighterPresenterScene = preload("res://scenes/battle/fighter_presenter.tscn")
const StatusBarScene = preload("res://scenes/battle/status_bar.tscn")
var _top_bar: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/battle/top_bar/top_bar.json"))
const HOME: Vector2 = Vector2(300, 250)
const ENEMY_SLOT: int = 2
const ALLY_SLOT: int = 3
const VOICE_HIT: Array = ["hit_a", "hit_b"]
const VOICE_DIE: String = "die"
const STUN: CharacterVisual.State = CharacterVisual.State.STUN
const HIT: CharacterVisual.State = CharacterVisual.State.HIT
const DEAD: CharacterVisual.State = CharacterVisual.State.DEAD
const ENEMY_COLOR: Color = FighterPresenter.RING_COLORS[FighterPresenter.Relation.ENEMY]
# Frame n of the shield clip, as extract_shield_clip writes it.
const SHIELD_CLIP_ART: String = "res://assets/ui/battle/shield_clip/%d.png"

# BATTLEFLASH's labels and glows, as extract_result_flash writes them from
# DefineSprite 3416's frame scripts and frame_42/DoAction_3.as:117-130 and
# 162-168.
var _flash_layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/battle/result_flash.json"))
# The hover ring's steps, as extract_fade_steps writes them from
# frame_217/PlaceObject3_3394_450 enterFrame.
var _ring_fade: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/battle/fighter_ring_fade.json"))
var _hit_flash: Color = _flash_label_color("hit")
var _heal_flash: Color = _flash_label_color("heal")
var _focus_flash: Color = _flash_label_color("focus")
# What KrinNumberShow lays a number out with, as extract_floating_numbers
# writes it from frame_42/DoAction_7.as.
var _number_layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FloatingNumberLayer.LAYOUT_PATH))
var _presenter: FighterPresenter
var _doll: CharacterVisual
var _overlay: UnitOverlay
var _bar: StatusBar
var _flash: ResultFlash
var _shield_clip: ShieldClip
var _layer: FloatingNumberLayer
var _unit: CombatUnit
var _cues: Array = []


func before_each():
	_unit = _make_unit(CombatUnit.Team.TWO, ENEMY_SLOT)
	_present(_unit)


func _flash_label_color(label: String) -> Color:
	return Color.html(_flash_layout["labels"][label]["color"])


# Whether the filter is on for each frame the label plays.
func _flash_frames(label: String) -> Array:
	return _flash_layout["labels"][label]["frames"]


func _make_unit(team: CombatUnit.Team, slot: int) -> CombatUnit:
	var unit := CombatUnit.new()
	unit.player_id = slot
	unit.player_name = "Prison Guard"
	unit.plevel = 7
	unit.team_side = team
	unit.life_u = 100.0
	unit.life_n = 100.0
	unit.focus_u = 50.0
	unit.focus_n = 50.0
	unit.voice_hit = VOICE_HIT
	unit.voice_die = VOICE_DIE
	return unit


# Builds a presenter the way battle_scene.gd does, on a Floating number layer of
# its own that only steps when a test steps it, and records every cue it asks
# for in order in _cues.
func _present(unit: CombatUnit, items_by_id: Dictionary = {}, buffs_by_id: Dictionary = {}) -> void:
	_layer = add_child_autofree(FloatingNumberLayer.new())
	_layer.set_process(false)
	_bar = add_child_autofree(StatusBarScene.instantiate())
	_presenter = add_child_autofree(FighterPresenterScene.instantiate())
	_presenter.setup(unit, HOME, items_by_id, buffs_by_id, _layer, _bar)
	_doll = _presenter.get_node("Doll")
	_overlay = _presenter.get_node("Overlay")
	# The tests step the Result flash and the shield clip themselves through
	# advance().
	_flash = _presenter.get_node("ResultFlash")
	_flash.set_process(false)
	_shield_clip = _presenter.get_node("ShieldClip")
	_shield_clip.set_process(false)
	_cues = []
	_presenter.voice_cue.connect(func(cues): _cues.append(cues))
	_presenter.effect_cue.connect(func(cue): _cues.append(cue))


# What a hand-made event leaves on the unit: the unit as _make_unit builds it,
# at the given life, with no stun and no buffs.
func _state(life: float) -> UnitSnapshot:
	var state := UnitSnapshot.new()
	state.life = life
	state.life_max = 100.0
	state.focus = 50.0
	state.focus_max = 50.0
	return state


func _result(kind: MoveResult.Kind, direction: MoveResult.Direction, amount: float, life_after: float) -> MoveResult:
	var result := MoveResult.new()
	result.kind = kind
	result.direction = direction
	result.amount = amount
	result.target_after = _state(life_after)
	return result


func _damage(amount: float, life_after: float) -> MoveResult:
	return _result(MoveResult.Kind.DAMAGE, MoveResult.Direction.HARM, amount, life_after)


func _heal(amount: float, life_after: float) -> MoveResult:
	return _result(MoveResult.Kind.HEAL, MoveResult.Direction.HEAL, amount, life_after)


# Damage on a target under sswitch heals it.
func _damage_that_heals(amount: float, life_after: float) -> MoveResult:
	return _result(MoveResult.Kind.DAMAGE, MoveResult.Direction.HEAL, amount, life_after)


# A heal on a target under sswitch hurts it.
func _heal_that_hurts(amount: float, life_after: float) -> MoveResult:
	return _result(MoveResult.Kind.HEAL, MoveResult.Direction.HARM, amount, life_after)


func _critical(result: MoveResult) -> MoveResult:
	result.critical = true
	return result


func _killing(result: MoveResult) -> MoveResult:
	result.killed = true
	return result


func _stunned_at_hit(result: MoveResult) -> MoveResult:
	result.target_stunned = true
	result.target_after.stun = 1.0
	return result


func _stunning(result: MoveResult) -> MoveResult:
	result.target_after.stun = 1.0
	return result


func _fire_move() -> Ability:
	var move := Ability.new()
	move.damage_element_type = CombatUnit.Element.FIRE
	return move


func _numbers() -> Array[FloatingNumber]:
	return _layer.numbers()


# Shows `result` on a fresh fighter and returns the labels of the Floating
# numbers it draws, oldest first.
func _labels_drawn_by(result: MoveResult, move: Ability = null) -> Array:
	_present(_make_unit(CombatUnit.Team.TWO, ENEMY_SLOT))
	_presenter.show_result(result, move)
	return _numbers().map(func(number): return number.label)


# Where a Floating number's holder draws each of its glyphs, from the left, in
# the holder's own units.
func _glyph_offsets(number: FloatingNumber) -> Array:
	return number.flasher.get_children().map(func(glyph): return glyph.position.x)


# Every layer sprite of a Floating number, glyph by glyph from the left and
# bottom first within a glyph.
func _layer_sprites(number: FloatingNumber) -> Array:
	var sprites: Array = []
	for glyph in number.flasher.get_children():
		sprites.append_array(glyph.get_children())
	return sprites


# The shares of white a Floating number's layer sprites are drawn with, each
# share once.
func _whites(number: FloatingNumber) -> Array:
	var whites: Array = []
	for sprite in _layer_sprites(number):
		var white: float = (sprite.material as ShaderMaterial).get_shader_parameter("white")
		if not whites.has(white):
			whites.append(white)
	return whites


func _stun() -> void:
	_unit.stun = 1.0
	_presenter.snap_to_unit()


# Steps the doll for two seconds, which outlasts its hit label.
func _play_out_the_hit() -> void:
	for frame in 60:
		_doll._process(1.0 / 30.0)


# The frame that clears a dead bar, as top_bar.json records it.
func _clear_frame() -> int:
	return int(_top_bar["death"]["clear_frame"])


# Steps the presenter and its doll by `count` frames at the original's 30 fps.
func _step_frames(count: int) -> void:
	for frame in count:
		_bar._process(1.0 / 30.0)
		_doll._process(1.0 / 30.0)


func _present_with_a_buff() -> void:
	var buff := Buff.new()
	buff.internal_name = "FIRESAM"
	_unit.buff_slots = [{"cd": 3, "buff_id": 1, "buff_value": 0.0, "shield_buff_value": 0.0}]
	_present(_unit, {}, {1: buff})


# A hit that kills the unit _present_with_a_buff built. The unit keeps its buff
# through its death, so the result states it.
func _killing_hit_on_the_buffed_unit() -> MoveResult:
	var result: MoveResult = _killing(_damage(100.0, 0.0))
	result.target_after.buff_slots = _unit.buff_slots.duplicate(true)
	return result


# Returns what the status bar and the overlay draw besides the fills.
func _overlay_shows() -> Dictionary:
	var icons: Array = _bar.buff_row.get_children().filter(func(icon): return not icon.is_queued_for_deletion())
	return {
		"icons": icons.size() if _bar.buff_row.is_visible_in_tree() else 0,
		"name": _bar.name_label.is_visible_in_tree(),
		"number": _bar.life_now_label.is_visible_in_tree(),
	}


func test_setup_draws_the_unit():
	_unit.life_u = 250.0
	_unit.life_n = 180.0
	_unit.focus_n = 30.0
	_present(_unit)
	assert_eq(_bar.name_label.text, "Prison Guard", "the name")
	assert_eq(_bar.life_max, 250.0, "the health bar's scale")
	assert_eq(_bar.life, 180.0, "the health bar")
	assert_eq(_bar.life_now_label.text, "180", "the number beside it")
	assert_eq(_bar.focus_max, 50.0, "the focus bar's scale")
	assert_eq(_bar.focus, 30.0, "the focus bar")


# The first update of lifeBarUpdate leaves the Focus fill at the full width it loads
# with, whatever the unit's Focus is, and a max of 0 gives a width of 0 and not NaN
# once the Focus changes.
func test_a_fighter_with_no_focus_keeps_a_valid_focus_fill():
	_unit.focus_u = 0.0
	_unit.focus_n = 0.0
	_present(_unit)
	assert_eq(_bar.focus_max, 0.0)
	assert_gt(_bar.focus_fill.size.x, 0.0, "the first update leaves the fill at full")
	var state: UnitSnapshot = _state(100.0)
	state.focus = 5.0
	state.focus_max = 0.0
	_presenter.show_state(state)
	for frame in 20:
		_bar.advance_frame()
	assert_eq(_bar.focus_fill.size.x, 0.0, "the gain ends on no width, not a not-a-number one")


func test_setup_draws_the_hover_ring_through_the_presenter():
	assert_true(_overlay.ring.draw.is_connected(_presenter._draw_ring))


func test_a_unit_already_stunned_at_setup_plays_no_stun_animation():
	_unit.stun = 1.0
	_present(_unit)
	assert_ne(_doll.current_state(), STUN)


func test_setup_mirrors_an_enemy_doll_and_leaves_its_overlay_readable():
	assert_eq(_doll.position, HOME, "the doll stands at its slot")
	assert_eq(_doll.scale.x, -1.0, "team 2 is mirrored to face left")
	assert_eq(_overlay.position, HOME, "the overlay sits at the doll")
	assert_eq(_overlay.scale.x, 1.0, "and is not mirrored")


func test_setup_leaves_a_team_one_doll_unmirrored():
	_present(_make_unit(CombatUnit.Team.ONE, ALLY_SLOT))
	assert_eq(_doll.scale.x, 1.0)


func test_setup_stands_a_model5_smaller_and_lower():
	var unit: CombatUnit = _make_unit(CombatUnit.Team.ONE, ALLY_SLOT)
	unit.model = ["MODEL5", "ONE", "ONE", "M"]
	_present(unit)
	assert_almost_eq(_doll.scale.x, 0.8, 0.001, "dressChar's 0.8x scale")
	assert_eq(_doll.position, HOME + Vector2(0, 10), "10 px lower")
	assert_eq(_overlay.position, _doll.position, "with the overlay on it")


func test_setup_puts_the_units_models_shadow_under_its_doll():
	var unit: CombatUnit = _make_unit(CombatUnit.Team.ONE, ALLY_SLOT)
	unit.model = ["MODEL5", "ONE", "ONE", "M"]
	_present(unit)
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://resources/sprites/doll_shadow.json"))
	var m: Array = layout["models"]["MODEL5"]
	var shadow: Sprite2D = _doll.get_node("Body/Shadow")
	var rect: Dictionary = layout["rect"]
	var want: Rect2 = Transform2D(Vector2(m[0], m[1]), Vector2(m[2], m[3]), Vector2(m[4], m[5])) * Rect2(rect["x"], rect["y"], rect["w"], rect["h"])
	var got: Rect2 = shadow.transform * shadow.get_rect()
	assert_true(got.position.is_equal_approx(want.position), "MODEL5's matrix, not MODEL1's")
	assert_true(got.size.is_equal_approx(want.size))


# dressChar attaches the unit's model[0] clip (frame_217/DoAction_2.as:17), so
# a MODEL4 unit's doll stands on MODEL4's first frame.
func test_setup_plays_a_model4_units_own_clip():
	var unit: CombatUnit = _make_unit(CombatUnit.Team.ONE, ALLY_SLOT)
	unit.model = ["MODEL4", "FEL", "", "F"]
	_present(unit)
	var animations: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CharacterVisual.animations_file("MODEL4")))
	var m: Array = animations["frames"][0]["chest"]
	var want := Transform2D(Vector2(m[0], m[1]), Vector2(m[2], m[3]), Vector2(m[4], m[5]))
	assert_true(_doll.get_node("Body/chest").transform.is_equal_approx(want), "MODEL4's frame 1, not MODEL1's")
	assert_eq(_doll.get_node("Body").get_child(0).name, &"Shadow", "with the shadow under it")


func test_setup_dresses_the_doll_from_the_item_table():
	var unit: CombatUnit = _make_unit(CombatUnit.Team.ONE, ALLY_SLOT)
	unit.equipment_ids = [0, 7]
	var armor: GameItem = GameItem.new()
	armor.looks = "ARCTIC"
	_present(unit, {7: armor})
	assert_eq(_doll.part("chest").get_child_count(), 2, "the chest's skin plus the ARCTIC armor")


# The runner applies a whole half-turn before the replay starts, so the unit is
# already at 40 here while the hit that took it there has not been shown.
func test_the_bars_only_move_when_the_hit_lands():
	_unit.life_n = 40.0
	assert_eq(_bar.life, 100.0, "before the hit the bar is where it was")
	assert_eq(_bar.life_now_label.text, "100", "and the number beside it")

	_presenter.show_result(_damage(60.0, 40.0), null)
	assert_eq(_bar.life, 40.0, "the bar drops when the hit lands")
	assert_eq(_bar.life_now_label.text, "40", "and so does the number")
	assert_eq(_presenter.displayed.life, 40.0, "and the health it displays")


func test_each_hit_of_a_half_turn_shows_the_life_it_left():
	_unit.life_n = 40.0
	_presenter.show_result(_damage(25.0, 75.0), null)
	assert_eq(_bar.life, 75.0, "the first hit shows only itself")
	_presenter.show_result(_damage(35.0, 40.0), null)
	assert_eq(_bar.life, 40.0, "and the second reaches the unit's life")


# A result states the target's whole life, so the bar shows that life even when
# the unit also lost life to something the screen has not shown yet. Here that
# was 40, and the move moved 10 either way.
func test_a_result_shows_the_life_it_states_with_an_earlier_loss_in_it():
	for result in [
		_damage(10.0, 50.0),
		_damage_that_heals(10.0, 70.0),
		_heal_that_hurts(10.0, 50.0),
		_heal(10.0, 70.0),
	]:
		var label: String = "%s that pushed %s" % [MoveResult.Kind.find_key(result.kind), MoveResult.Direction.find_key(result.direction)]
		_present(_make_unit(CombatUnit.Team.TWO, ENEMY_SLOT))
		_presenter.show_result(result, null)
		assert_eq(_presenter.displayed.life, result.target_after.life, "a %s takes the earlier loss along with it" % label)
		assert_eq(_bar.life_now_label.text, str(int(result.target_after.life)), "and so does the number beside the bar")


# A change that no event stated reaches the bars when the half-turn ends, because
# the snap shows the unit as it is.
func test_the_bars_snap_to_the_unit_at_half_turn_end():
	_unit.life_n = 63.0
	assert_eq(_bar.life, 100.0, "still held back before the snap")

	_presenter.snap_to_unit()
	assert_eq(_bar.life, 63.0, "the bar shows the unit's life")
	assert_eq(_bar.life_now_label.text, "63", "and so does the number")
	assert_eq(_presenter.displayed.life, 63.0, "and the health it displays")


# A unit pays its move's costs as the move dispatches, and the original redraws
# its bars right there (the conductor, lines 357-359). The runner has already
# taken the unit to its Focus at the half-turn's end, so the bar waits for the
# move to start.
func test_a_focus_cost_shows_when_the_move_starts_and_not_before():
	_unit.life_n = 70.0
	_unit.focus_n = 12.0
	_presenter.show_result(_damage(10.0, 90.0), null)
	assert_eq(_bar.focus, 50.0, "a hit before the move leaves the Focus it states")

	var dispatched: UnitSnapshot = _state(80.0)
	dispatched.focus = 30.0
	_presenter.show_state(dispatched)
	assert_eq(_bar.focus, 30.0, "the move's start shows the Focus its cost left")
	assert_eq(_bar.life, 80.0, "and the life its cost left")


func _buff_icons() -> Array:
	return _bar.buff_row.get_children().filter(func(icon): return not icon.is_queued_for_deletion())


# The runner resolves the whole half-turn before the replay, so a buff that a
# later hit lands is already on the unit when an earlier hit plays. The original
# draws a unit's buff icons in applyChangesKrin, which the conductor runs on the
# target after each strike that lands (line 103), so the icon waits for the hit
# that lands it.
func test_a_buff_landed_late_in_a_half_turn_shows_only_once_its_result_plays():
	var buff := Buff.new()
	buff.internal_name = "FIRESAM"
	_present(_unit, {}, {1: buff})
	var slot: Dictionary = {"cd": 3, "buff_id": 1, "buff_value": 0.0, "shield_buff_value": 0.0}
	_unit.buff_slots[0] = slot.duplicate()

	_presenter.show_result(_damage(10.0, 90.0), null)
	assert_eq(_buff_icons().size(), 0, "a hit before the one that lands the buff shows no icon")

	var landing: MoveResult = _damage(10.0, 80.0)
	landing.target_after.buff_slots = [slot.duplicate()]
	_presenter.show_result(landing, null)
	assert_eq(_buff_icons().size(), 1, "the hit that lands it shows it, from the buff table")


# applyChangesKrin recolors and glows the doll from the unit's FILTERSBUFFARRAY
# (frame_42/DoAction_10.as:380-466), and the conductor runs it on a target after
# each strike that lands (line 103). So the look waits for the event that lands
# the buff, as the icon does.
func _buff_of_filter_index(index: int) -> Buff:
	var buff := Buff.new()
	buff.internal_name = "FIRESAM"
	buff.visual_filter_index = index
	return buff


func _doll_shader() -> ShaderMaterial:
	return _doll.get_node("Body").material


func test_a_poison_buff_shows_the_poison_color_and_a_frost_buff_the_frost_filter():
	var looks: Dictionary = BuffLook.looks()
	_present(_unit, {}, {1: _buff_of_filter_index(1), 2: _buff_of_filter_index(2)})
	_unit.buff_slots[0] = {"cd": 3, "buff_id": 1, "buff_value": 0.0, "shield_buff_value": 0.0}
	_unit.buff_slots[1] = {"cd": 3, "buff_id": 2, "buff_value": 0.0, "shield_buff_value": 0.0}
	_presenter.snap_to_unit()
	var poison: Array = looks["colors"]["Poison"]
	assert_eq(_doll_shader().get_shader_parameter("buff_offset"), Vector3(poison[0], poison[1], poison[2]) / 255.0, "the Poison color")
	var frost: Array = looks["filters"]["Frost"]
	assert_eq(_doll_shader().get_shader_parameter("buff_glows"), frost.size(), "the Frost glows")
	assert_eq(_doll_shader().get_shader_parameter("buff_color_b"), Color.html(frost[1]["color"]))


func test_a_buff_look_shows_only_at_the_event_that_lands_the_buff_and_goes_with_it():
	_present(_unit, {}, {2: _buff_of_filter_index(2)})
	var slot: Dictionary = {"cd": 3, "buff_id": 2, "buff_value": 0.0, "shield_buff_value": 0.0}
	_unit.buff_slots[0] = slot.duplicate()

	_presenter.show_result(_damage(10.0, 90.0), null)
	assert_eq(_doll_shader().get_shader_parameter("buff_glows"), 0, "a hit before the one that lands the buff shows no look")

	var landing: MoveResult = _damage(10.0, 80.0)
	landing.target_after.buff_slots = [slot.duplicate()]
	_presenter.show_result(landing, null)
	assert_gt(_doll_shader().get_shader_parameter("buff_glows"), 0, "the hit that lands it shows it")

	var removing: MoveResult = _damage(10.0, 70.0)
	removing.target_after.buff_slots = []
	_presenter.show_result(removing, null)
	assert_eq(_doll_shader().get_shader_parameter("buff_glows"), 0, "the event that removes it shows the plain doll again")


func test_a_buff_tick_that_removes_the_buff_removes_the_look():
	_present(_unit, {}, {2: _buff_of_filter_index(2)})
	var slot: Dictionary = {"cd": 1, "buff_id": 2, "buff_value": 0.0, "shield_buff_value": 0.0}
	_presenter.show_state(_snapshot_with([slot]))
	assert_gt(_doll_shader().get_shader_parameter("buff_glows"), 0)
	_presenter.show_state(_snapshot_with([]))
	assert_eq(_doll_shader().get_shader_parameter("buff_glows"), 0)


func _snapshot_with(slots: Array) -> UnitSnapshot:
	var snapshot: UnitSnapshot = UnitSnapshot.of(_unit)
	snapshot.buff_slots = slots.duplicate(true)
	return snapshot


# changeForm redraws the doll when applyChangesKrin finds a form buff, and
# redraws it again when the buff goes (frame_42/DoAction_10.as:380-466 and
# 483-537). The visual filter index of BARON is 4 and of HOUND is 16.
func _chest_skin() -> Array:
	var files: Array = []
	for child in _doll.part("chest").get_children():
		if child is Sprite2D and not child.is_queued_for_deletion():
			files.append(child.texture.resource_path.get_file())
	return files


func _present_with_form_buffs() -> Dictionary:
	_present(_unit, {}, {4: _buff_of_filter_index(4), 16: _buff_of_filter_index(16)})
	return {
		"baron": {"cd": 3, "buff_id": 4, "buff_value": 0.0, "shield_buff_value": 0.0},
		"hound": {"cd": 3, "buff_id": 16, "buff_value": 0.0, "shield_buff_value": 0.0},
	}


func test_a_form_buff_shows_its_form_at_the_event_that_lands_it_and_the_units_own_when_it_goes():
	var slots: Dictionary = _present_with_form_buffs()
	assert_eq(_chest_skin(), ["M_SCHEST_ONE.png"], "the unit's own skin")
	_unit.buff_slots[0] = slots["baron"].duplicate()

	_presenter.show_result(_damage(10.0, 90.0), null)
	assert_eq(_chest_skin(), ["M_SCHEST_ONE.png"], "a hit before the one that lands the buff shows the own form")

	var landing: MoveResult = _damage(10.0, 80.0)
	landing.target_after.buff_slots = [slots["baron"].duplicate()]
	_presenter.show_result(landing, null)
	assert_eq(_chest_skin(), ["M_SCHEST_ZOMBIE2.png"], "the hit that lands it shows BARON")

	var removing: MoveResult = _damage(10.0, 70.0)
	removing.target_after.buff_slots = []
	_presenter.show_result(removing, null)
	assert_eq(_chest_skin(), ["M_SCHEST_ONE.png"], "the event that removes it shows the own form again")


func test_a_form_that_is_already_worn_is_not_redrawn():
	var slots: Dictionary = _present_with_form_buffs()
	_presenter.show_state(_snapshot_with([slots["baron"].duplicate()]))
	_doll.set_state(CharacterVisual.State.HIT)
	_presenter.show_state(_snapshot_with([slots["baron"].duplicate()]))
	assert_eq(_doll.current_state(), CharacterVisual.State.HIT, "dressNow already says BARON, so changeForm does not run")


func test_a_stunned_doll_stays_in_the_stun_loop_when_its_form_changes():
	var slots: Dictionary = _present_with_form_buffs()
	var stunned: UnitSnapshot = _snapshot_with([])
	stunned.stun = 1.0
	_presenter.show_state(stunned)
	assert_eq(_doll.current_label(), "stun", "the entry plays first")
	var swapped: UnitSnapshot = _snapshot_with([slots["baron"].duplicate()])
	swapped.stun = 1.0
	_presenter.show_state(swapped)
	assert_eq(_doll.current_state(), STUN)
	assert_eq(_doll.current_label(), "stun2", "the swap puts the new clip in the stun loop")


func test_a_form_change_that_also_raises_the_stun_plays_the_stun_entry():
	var slots: Dictionary = _present_with_form_buffs()
	var landing: UnitSnapshot = _snapshot_with([slots["baron"].duplicate()])
	landing.stun = 1.0
	_presenter.show_state(landing)
	assert_eq(_doll.current_label(), "stun", "the rise in the stun runs after changeForm, so it wins")


func test_a_model5_form_stands_smaller_and_lower_and_the_units_own_form_stands_back():
	var slots: Dictionary = _present_with_form_buffs()
	_presenter.show_state(_snapshot_with([slots["hound"].duplicate()]))
	assert_almost_eq(_doll.scale.x, -0.8, 0.001, "dressChar's 0.8x for a MODEL5 clip, still mirrored")
	assert_eq(_doll.position, HOME + Vector2(0, 10), "10 px lower")
	assert_eq(_presenter.rig_position(), _presenter.position + HOME, "the rig stays where it was")
	_presenter.show_state(_snapshot_with([]))
	assert_almost_eq(_doll.scale.x, -1.0, 0.001)
	assert_eq(_doll.position, HOME)


func test_a_model5_swap_during_a_swing_moves_the_saved_home_too():
	var slots: Dictionary = _present_with_form_buffs()
	_doll.play_melee(func(): return HOME + Vector2(200, 0), 0.0)
	var home_before: Vector2 = _doll.home_position()
	_presenter.show_state(_snapshot_with([slots["hound"].duplicate()]))
	assert_eq(_doll.home_position(), home_before + Vector2(0, 10))


func test_a_dead_fighter_keeps_its_form():
	var slots: Dictionary = _present_with_form_buffs()
	_presenter.die()
	_presenter.show_state(_snapshot_with([slots["baron"].duplicate()]))
	assert_eq(_chest_skin(), ["M_SCHEST_ONE.png"], "a dead doll is not redressed")


# Shatter Bolt lands its stun as a buff, so its target shows the stun pose and
# the buff's icon. Both wait for the hit that lands them, where the original's
# applyChangesKrin draws them (the conductor, line 103).
func test_a_stun_icon_shows_only_at_the_hit_that_lands_it():
	var buff := Buff.new()
	buff.internal_name = "SHATTERBOLT"
	_present(_unit, {}, {1: buff})
	var slot: Dictionary = {"cd": 2, "buff_id": 1, "buff_value": 0.0, "shield_buff_value": 0.0}
	_unit.buff_slots[0] = slot.duplicate()
	_unit.stun = 1.0

	_presenter.show_result(_damage(10.0, 90.0), null)
	_play_out_the_hit()
	assert_eq(_buff_icons().size(), 0, "a hit before the stun shows no icon")
	assert_ne(_doll.current_state(), STUN, "and no stun")

	var stunning: MoveResult = _stunning(_result(MoveResult.Kind.STATUS_ONLY, MoveResult.Direction.NONE, 0.0, 90.0))
	stunning.target_after.buff_slots = [slot.duplicate()]
	_presenter.show_result(stunning, null)
	assert_eq(_buff_icons().size(), 1, "the hit that lands the stun shows its icon")
	assert_eq(_doll.current_state(), STUN, "and starts the stun")


func test_a_hit_bigger_than_the_displayed_health_stops_the_bar_at_empty():
	_presenter.show_result(_damage(250.0, 0.0), null)
	assert_eq(_presenter.displayed.life, 0.0, "the displayed health stops at zero")
	assert_eq(_bar.life_now_label.text, "0", "and so does the number")


# KrinNumberShow draws a heal in its HEAL color, 0x66FF00, with the same digits
# as any other number (frame_42/DoAction_7.as:10-13).
func test_a_heal_raises_the_bar_with_a_green_number_and_no_plus():
	_unit.life_n = 40.0
	_presenter.snap_to_unit()
	_presenter.show_result(_heal(12.0, 52.0), null)
	assert_eq(_bar.life, 52.0, "the bar rises by the heal")
	var number: FloatingNumber = _numbers()[-1]
	assert_eq(number.label, "normal", "the normal label")
	assert_eq(number.glyphs, ["1", "2"], "12 with no plus")
	assert_eq(number.tint, Color("66FF00"), "in heal green")
	assert_eq(_cues, [], "a heal plays no voice")
	_presenter.show_result(_heal(500.0, 100.0), null)
	assert_eq(_presenter.displayed.life, 100.0, "and it stops at full")


# The original's whole heal branch is inside DamageOutputKrinFinal > 0
# (frame_42/DoAction_8.as:172), so a heal of 0 draws nothing.
func test_a_heal_of_zero_draws_no_number():
	_presenter.show_result(_heal(0.0, 100.0), null)
	assert_eq(_numbers().size(), 0)


# KrinNumberShow colors a number by the move's element, from elementColorArray
# (frame_42/DoAction_7.as:14-22 and frame_41/DoAction_2.as:2).
func test_a_damage_number_takes_the_moves_element_color():
	assert_eq(_labels_drawn_by(_damage(12.0, 88.0), _fire_move()), ["normal"], "one number")
	assert_eq(_numbers()[0].glyphs, ["1", "2"], "12")
	assert_eq(_numbers()[0].tint, Color("FF6600"), "in the Fire color")


func test_a_damage_number_without_an_element_is_white():
	_presenter.show_result(_damage(5.0, 95.0), null)
	assert_eq(_numbers()[-1].tint, Color.WHITE, "no move")
	var elementless := Ability.new()
	elementless.damage_element_type = -1 as CombatUnit.Element
	_presenter.show_result(_damage(5.0, 90.0), elementless)
	assert_eq(_numbers()[-1].tint, Color.WHITE, "a move with no element")


# KrinNumberShow plays the critical label for any number while perKSuccess is
# set (frame_42/DoAction_7.as:42-49), so a crit heal plays it too. That label
# starts at 2.84x and flickers white every other frame over its frames 7 to 18
# (DefineSprite 53, frames 75-86).
func test_a_crit_plays_the_critical_label_for_a_heal_as_well_as_damage():
	for result in [
		_critical(_damage(12.0, 88.0)),
		_critical(_damage_that_heals(12.0, 100.0)),
		_critical(_heal_that_hurts(12.0, 88.0)),
		_critical(_heal(12.0, 100.0)),
	]:
		var kind: String = "%s that pushed %s" % [MoveResult.Kind.find_key(result.kind), MoveResult.Direction.find_key(result.direction)]
		assert_eq(_labels_drawn_by(result), ["critical"], "a crit %s" % kind)
	var heal: FloatingNumber = _numbers()[0]
	assert_almost_eq(heal.flasher.scale.x, 2.842, 0.001, "2.84x on its first frame")
	_step(6)
	assert_eq(_whites(heal), [1.0], "white on frame 7")
	_step(1)
	assert_eq(_whites(heal), [0.0], "in its own color on frame 8")


func test_a_hit_flinches_the_doll_and_plays_the_hit_voice():
	_presenter.show_result(_damage(10.0, 90.0), null)
	assert_eq(_doll.current_state(), HIT, "the flinch")
	assert_eq(_cues, [VOICE_HIT], "and the unit's hit voices")


# A move-caused death used to play only when the queued DEATH event was reached,
# which for a melee hit is after the caster has run back.
func test_a_move_result_that_kills_plays_the_death_at_its_impact():
	_presenter.show_result(_killing(_damage(100.0, 0.0)), null)
	assert_eq(_doll.current_state(), DEAD, "the doll plays its death at the impact")


# The original plays the hit voice only when the target survives, in the else
# of IDKT.LIFEN == 0 (frame_42/DoAction_8.as:104-131).
func test_a_move_result_that_kills_plays_the_death_voice_and_not_the_hit_voice():
	_presenter.show_result(_killing(_damage(500.0, 0.0)), null)
	assert_eq(_cues, [VOICE_DIE])


# The original attaches LifeBarSmoother to the bar at the death, and the clip's
# frame 18, 17 frames later, removes the buff icons and sends the bar's inner
# clip to its empty "third" frame, which takes the name and the numbers away
# (DefineSprite_57_LifeBarSmoother/frame_18/DoAction.as).
func test_the_buff_icons_name_and_number_clear_on_the_clear_frame_after_a_killing_impact():
	_present_with_a_buff()
	_presenter.show_result(_killing_hit_on_the_buffed_unit(), null)
	_step_frames(_clear_frame() - 1)
	var before_the_clear: Dictionary = _overlay_shows()
	_step_frames(1)
	assert_eq([before_the_clear, _overlay_shows()], [
		{"icons": 1, "name": true, "number": true},
		{"icons": 0, "name": false, "number": false},
	])


# Returns the alpha the status bar is drawn at, which is 0 once it is hidden.
func _overlay_alpha() -> float:
	return _bar.fade if _bar.is_visible_in_tree() else 0.0


# The bar's alpha on each frame of a death in a Traced run of the web build in
# the Flash debug player, where frame 0 is the frame of the killing
# lifeBarUpdate. The test reads three fields of each frame line: the frame, the
# bar's _alpha and whether the bar's inner2 clip is still visible. Ruffle logged
# the same values (death_fade_web_ruffle.txt).
const DEATH_FADE_LOG := "res://references/traced_runs/death_fade_web_flash.txt"


# Returns [frame, alpha out of 1 as the original draws it, shown] for each frame
# the Traced run logged. A negative _alpha draws nothing, and a hidden bar draws
# nothing.
func _traced_death_fade() -> Array:
	var frames: Array = []
	for line in FileAccess.get_file_as_string(DEATH_FADE_LOG).split("\n"):
		var fields: PackedStringArray = line.split("\t")
		if fields.size() < 7 or fields[1] != "frame":
			continue
		var shown: bool = fields[5] == "true"
		var alpha: float = maxf(float(fields[4]), 0.0) / 100.0 if shown else 0.0
		frames.append([int(fields[2]), alpha, shown])
	return frames


# LifeBarSmoother clears the bar 17 frames after the death and from the next
# frame takes 5 off its _alpha every frame, until it hides it on frame 38
# (DefineSprite_57_LifeBarSmoother/frame_18 and frame_38). Flash keeps _alpha
# in steps of 1/256 and drops the rest, so each step takes 13/256 off.
func test_the_bar_fades_and_hides_on_the_frames_the_traced_run_measured():
	_presenter.show_result(_killing(_damage(100.0, 0.0)), null)
	var traced: Array = _traced_death_fade()
	assert_eq(traced.size(), 44, "the log holds frames 0 to 43")
	var ported: Array = []
	for frame in traced.size():
		if frame > 0:
			_step_frames(1)
		ported.append([frame, snappedf(_overlay_alpha(), 1.0 / 1024.0), _bar.is_visible_in_tree()])
	for row in traced:
		row[1] = snappedf(row[1], 1.0 / 1024.0)
	assert_eq(ported, traced)
	assert_eq(traced.filter(func(row): return row[2]).size(), 38, "the bar shows for 38 frames, 0 to 37")


# The scene snaps every fighter at the half-turn's end, and the bar's name,
# number and icons stay cleared through it.
func test_a_redraw_after_the_clear_leaves_the_overlay_cleared():
	_present_with_a_buff()
	_presenter.show_result(_killing_hit_on_the_buffed_unit(), null)
	_step_frames(20)
	_presenter.snap_to_unit()
	assert_eq(_overlay_shows(), {"icons": 0, "name": false, "number": false})


# The scene snaps every fighter at the half-turn's end, and a dead fighter's bar
# stays empty through it. The unit can hold life again after the tick that killed
# it, when a buff that cut max life runs out on that tick (see
# CombatUnit.tick_buffs).
func test_the_snap_at_half_turn_end_leaves_a_dead_fighters_bar_empty():
	_presenter.die()
	_unit.life_n = 40.0

	_presenter.snap_to_unit()

	assert_eq(_bar.life, 0.0, "the bar stays empty")
	assert_eq(_presenter.displayed.life, 0.0, "and the fighter still displays no life")


# LifeBarSmoother hides the bar the frame after its alpha reaches 0
# (DefineSprite_57_LifeBarSmoother/frame_38/DoAction.as), and the doll removes
# itself when its dead label ends. The Shield clip stays on the rig, as the
# original's does, but it rests on its frame 1, which is blank, so it counts as
# drawn only while it plays.
func test_a_dead_units_slot_shows_nothing_for_the_rest_of_the_battle():
	_present_with_a_buff()
	_presenter.show_result(_killing_hit_on_the_buffed_unit(), null)
	_step_frames(90)
	_presenter.snap_to_unit()
	var drawn: Array = _presenter.get_children().filter(func(child):
		# An idle clip rests on its frame 1, which shows nothing.
		if (child is ShieldClip or child is SpeechBubble) and not child.is_playing():
			return false
		return child is CanvasItem and child.is_visible_in_tree()
	)
	assert_eq(drawn.map(func(child): return child.name), [])


# lifeBarUpdate plays the death voice and starts the fade only when the bar's
# rounded percent changes (frame_42/DoAction_8.as:295-298 and 345-347), so the
# original kills a unit from under 0.5% life with neither. ADR 0005 counts that
# as an Original bug, and the port plays both on every death.
func test_a_unit_killed_from_under_half_a_percent_life_still_plays_its_death_voice_and_fade():
	_unit.life_u = 1000.0
	_unit.life_n = 4.0
	_present(_unit)
	_presenter.show_result(_killing(_damage(4.0, 0.0)), null)
	_step_frames(_clear_frame() + 10)
	assert_eq(_cues, [VOICE_DIE], "the death voice")
	assert_eq(_overlay_alpha(), _traced_death_fade()[_clear_frame() + 10][1], "and the bar halfway through its fade, as the Traced run measured")


# A death from a Buff tick has no Move result to move the bar. The original empties
# the bar on the tick that kills (frame_42/DoAction_10.as:108-114 and 135, and
# applyChangesKrin's lifeBarUpdate at 342), so the bar fades from empty.
func test_a_death_with_no_result_empties_the_bar_before_it_fades():
	_unit.life_n = 0.0
	_presenter.die()
	assert_eq(_bar.life, 0.0)


func test_die_plays_the_death_with_no_hit():
	_presenter.die()
	assert_eq(_doll.current_state(), DEAD, "the doll plays its death")
	assert_eq(_cues, [VOICE_DIE], "with the death cry alone")


# Damage on a target under an sswitch buff heals it. The original raises life
# capped at max and plays no hit animation (frame_42/DoAction_8.as:133-149). It
# leaves a heal green number on top (line 137), and the port draws only that
# one (ADR 0005).
func test_damage_on_a_sswitch_target_shows_as_a_heal():
	_unit.life_n = 50.0
	_presenter.snap_to_unit()
	_presenter.show_result(_damage_that_heals(15.0, 65.0), _fire_move())
	assert_eq(_bar.life, 65.0, "the bar rises, because the damage healed the target")
	assert_eq(_numbers().size(), 1, "one number")
	assert_eq(_numbers()[0].glyphs, ["1", "5"], "the amount the damage healed")
	assert_eq(_numbers()[0].tint, Color("66FF00"), "drawn in heal green")
	assert_ne(_doll.current_state(), HIT, "no hit animation")
	assert_eq(_cues, [], "and no hit voice")


func test_damage_on_a_sswitch_target_stops_the_bar_at_full():
	_presenter.show_result(_damage_that_heals(15.0, 100.0), null)
	assert_eq(_presenter.displayed.life, 100.0)


# A heal on a target under an sswitch buff hurts it. The original draws the
# number in the Shadow color, lowers life and plays the hit animation
# (frame_42/DoAction_8.as:189-207).
func test_heal_on_a_sswitch_target_shows_as_damage():
	_presenter.show_result(_heal_that_hurts(20.0, 80.0), null)
	assert_eq(_bar.life, 80.0, "the bar falls, because the heal hurt the target")
	assert_eq(_numbers()[-1].glyphs, ["2", "0"], "the amount the heal took")
	assert_eq(_numbers()[-1].tint, Color("664D80"), "drawn in the Shadow color")
	assert_eq(_doll.current_state(), HIT, "the hit animation plays")
	assert_eq(_cues, [], "but no hit voice")


# A heal bigger than an sswitch target's life kills it, and the original plays
# the death at that impact (frame_42/DoAction_8.as:208-228).
func test_heal_that_kills_a_sswitch_target_plays_the_death():
	_presenter.show_result(_killing(_heal_that_hurts(150.0, 0.0)), null)
	assert_eq(_doll.current_state(), DEAD, "the doll plays its death")
	assert_eq(_presenter.displayed.life, 0.0, "the bar drops to empty")
	assert_eq(_cues, [VOICE_DIE], "with the death cry and no hit voice")


# The original skips the hit animation on a stunned target for plain damage
# (frame_42/DoAction_8.as:101-104), so a hit that doesn't kill leaves the doll
# in its stun. The hit voice still plays.
func test_damage_on_a_stunned_target_keeps_it_stunned():
	_stun()
	_presenter.show_result(_stunned_at_hit(_damage(10.0, 90.0)), null)
	assert_eq(_doll.current_state(), STUN, "no hit animation on a stunned target")
	assert_eq(_cues, [VOICE_HIT], "the hit voice still plays")


# The same skip applies to a heal that hurts a stunned target
# (frame_42/DoAction_8.as:204-207).
func test_heal_on_a_stunned_sswitch_target_keeps_it_stunned():
	_stun()
	_presenter.show_result(_stunned_at_hit(_heal_that_hurts(10.0, 90.0)), null)
	assert_eq(_doll.current_state(), STUN, "no hit animation on a stunned target")


# The runner resolves the whole half-turn before the replay, so the unit's stun
# is already the one it ends the half-turn with when an earlier event plays. The
# original reads the stun when a hit lands to decide the flinch
# (frame_42/DoAction_8.as:100-103), and starts the stun pose at the strike that
# lands the stun (the conductor, line 103), so the doll goes by the stun each
# result states.
func test_a_stun_from_later_in_the_half_turn_waits_for_the_hit_that_lands_it():
	_unit.stun = 1.0
	assert_ne(_doll.current_state(), STUN, "the unit's stun doesn't show before the hit that lands it")
	_presenter.show_result(_damage(10.0, 90.0), null)
	assert_eq(_doll.current_state(), HIT, "a hit before it flinches")
	_play_out_the_hit()
	_presenter.show_result(_stunning(_damage(10.0, 80.0)), null)
	assert_eq(_doll.current_state(), STUN, "and the hit that lands it starts the stun")

	_present(_make_unit(CombatUnit.Team.TWO, ENEMY_SLOT))
	_presenter.show_result(_stunned_at_hit(_damage(10.0, 90.0)), null)
	assert_ne(_doll.current_state(), HIT, "a stun that has worn off by the half-turn's end still stops the flinch")


# The original plays a hit's flinch and starts the stun it lands at the same
# strike, so the doll ends up stunned.
func test_a_hit_that_lands_a_stun_leaves_the_doll_stunned():
	_presenter.show_result(_stunning(_damage(10.0, 90.0)), null)
	_play_out_the_hit()
	assert_eq(_doll.current_state(), STUN)


# The original's Focus branch draws no number, only the focus flash
# (frame_42/DoAction_8.as:232-249).
func test_a_focus_result_draws_no_number():
	_presenter.show_result(_result(MoveResult.Kind.FOCUS, MoveResult.Direction.NONE, 8.0, 100.0), null)
	assert_eq(_numbers().size(), 0)


# A focus move can dispel a buff that holds up max life, and the recompute after
# it then moves life. The original redraws the bar after every strike that lands
# (the conductor, line 103) and runs nothing on a miss, so every result but a
# miss moves the bar to the life it states.
func test_every_result_but_a_miss_moves_the_bar_to_the_life_it_states():
	for kind in [MoveResult.Kind.FOCUS, MoveResult.Kind.STATUS_ONLY]:
		_present(_make_unit(CombatUnit.Team.TWO, ENEMY_SLOT))
		_presenter.show_result(_result(kind, MoveResult.Direction.NONE, 0.0, 25.0), null)
		assert_eq(_bar.life, 25.0, "a %s result moves the bar" % MoveResult.Kind.find_key(kind))

	_present(_make_unit(CombatUnit.Team.TWO, ENEMY_SLOT))
	_presenter.show_result(_result(MoveResult.Kind.MISS, MoveResult.Direction.NONE, 0.0, 25.0), null)
	assert_eq(_bar.life, 100.0, "a miss leaves it")


# The conductor passes a miss the move's element (line 108), and KrinNumberShow
# gives the MISS word's KN fill that element's color (frame_42/DoAction_7.as:63-68).
# The miss sound depends on the move's type, so battle_scene.gd plays it and
# test_battle_scene.gd checks it.
func test_a_miss_shows_the_miss_word_in_the_moves_element_color_and_plays_nothing():
	var miss: MoveResult = _result(MoveResult.Kind.MISS, MoveResult.Direction.NONE, 0.0, 100.0)
	assert_eq(_labels_drawn_by(miss, _fire_move()), ["miss"], "the miss label")
	var number: FloatingNumber = _numbers()[0]
	assert_eq(number.glyphs, ["miss"], "the MISS word")
	assert_eq(number.tint, Color("FF6600"), "in the Fire color")
	assert_eq(_cues, [], "no sound and no voice")
	assert_ne(_doll.current_state(), HIT, "and no flinch")


# Shatter Bolt only applies a status effect, and at its impact the original
# draws no number and plays no hit flinch. The target's stun animation still
# starts there, because the conductor runs applyChangesKrin on the target right
# after the status lands (conductor line 103).
func test_a_status_only_result_starts_the_stun_and_draws_no_number():
	_unit.stun = 1.0
	_presenter.show_result(_stunning(_result(MoveResult.Kind.STATUS_ONLY, MoveResult.Direction.NONE, 0.0, 100.0)), null)
	assert_eq(_numbers().size(), 0, "no number floats up")
	assert_eq(_doll.current_state(), STUN, "the target's stun animation starts at the impact")
	assert_eq(_cues, [], "and nothing plays")


func test_any_rise_in_stun_replays_the_stun_animation():
	_stun()
	assert_eq(_doll.current_state(), STUN, "the first stun")
	_doll._process(0.1)
	assert_gt(_doll.label_frames(), 0.0, "sanity: the animation has moved on")
	_unit.stun = 2.0
	_presenter.snap_to_unit()
	assert_eq(_doll.current_label(), "stun", "a second stun plays the stun-in label")
	assert_eq(_doll.label_frames(), 0.0, "from its start")


func test_a_result_with_no_change_in_stun_leaves_the_animation_alone():
	_stun()
	_doll._process(0.1)
	var frames_into_label: float = _doll.label_frames()
	_presenter.show_result(_stunned_at_hit(_damage(10.0, 90.0)), null)
	assert_eq(_doll.label_frames(), frames_into_label)


func test_any_fall_in_stun_plays_the_wake_up_even_while_still_stunned():
	_unit.stun = 2.0
	_presenter.snap_to_unit()
	_unit.stun = 1.0
	_presenter.snap_to_unit()
	assert_eq(_doll.current_label(), "outofstun", "a partial fall still plays the wake-up")


# A unit stunned when its half-turn starts can fall to a later hit in it, so the
# runner has it inactive before the replay reaches that hit. The original keeps
# it in its stun until the hit that kills it, and changes no dead unit's stun
# pose (frame_42/DoAction_10.as:468).
func test_a_stunned_unit_stays_stunned_until_its_death_plays():
	_stun()
	_unit.active = false
	assert_eq(_doll.current_state(), STUN, "the doll is still stunned")
	assert_ne(_doll.current_label(), "outofstun", "and doesn't wake up first")
	var killing_stun: MoveResult = _stunned_at_hit(_killing(_damage(100.0, 0.0)))
	killing_stun.target_after.stun = 2.0
	_presenter.show_result(killing_stun, null)
	assert_eq(_doll.current_state(), DEAD, "the hit that kills it plays the death, though it lands another stun")
	_unit.stun = 2.0
	_presenter.snap_to_unit()
	assert_eq(_doll.current_state(), DEAD, "and the half-turn's end leaves the death alone")


# The Traced run replayed the ring's enterFrame with the mouse over the fighter
# on frames 1 to 10 and off it from frame 11 (FADE case "ring" of
# alpha_steps_probe.as). The ring shows the alpha that each frame logged.
func test_the_ring_fades_in_and_out_on_the_frames_the_traced_run_measured():
	var measured: Array[float] = AlphaSteps.values("FADE", "ring")
	var ring: Control = _overlay.ring
	assert_eq(ring.modulate.a, 0.0, "starts invisible")
	var ported: Array[float] = [FlashAlpha.to_percent(_presenter._ring_alpha)]
	var shown: Array[float] = [ring.modulate.a]
	_presenter.show_hover(true)
	for frame: int in range(1, measured.size()):
		if frame == 11:
			_presenter.show_hover(false)
		_presenter.step_ring_frame()
		ported.append(FlashAlpha.to_percent(_presenter._ring_alpha))
		shown.append(ring.modulate.a)
	assert_eq(ported, measured, "every frame's _alpha")
	var drawn: Array[float] = []
	for percent: float in measured:
		drawn.append(maxf(percent, 0.0) / 100.0)
	assert_eq(shown, drawn, "drawn as the alpha over 100, and nothing below 0")


# _process() hands the ring each rendered frame's delta, so the ring steps once
# for each whole SWF frame and stops once it is fully in.
func test_the_ring_steps_once_per_swf_frame_and_stops_when_fully_in():
	var measured: Array[float] = AlphaSteps.values("FADE", "ring")
	var frame_seconds: float = 1.0 / BattleScreenClip.fps()
	_presenter.show_hover(true)
	_presenter._process(frame_seconds * 0.5)
	assert_eq(FlashAlpha.to_percent(_presenter._ring_alpha), measured[0], "half a frame steps nothing")
	_presenter._process(frame_seconds * 0.5)
	assert_eq(FlashAlpha.to_percent(_presenter._ring_alpha), measured[1], "the second half completes the frame")
	_presenter._process(frame_seconds * 9.0)
	assert_eq(FlashAlpha.to_percent(_presenter._ring_alpha), measured[10], "a long delta steps every frame it covers")
	assert_false(_presenter.is_processing(), "and the ring stops once it is fully in")


func test_leaving_mid_fade_turns_the_ring_around_from_where_it_is():
	_presenter.show_hover(true)
	_presenter.step_ring_frame()
	_presenter.step_ring_frame()
	var climbed: int = _presenter._ring_alpha
	_presenter.show_hover(false)
	_presenter.step_ring_frame()
	assert_eq(_presenter._ring_alpha, FlashAlpha.add(climbed, -float(_ring_fade["fade_out_step"])), "one step down from the climb")


func test_hover_shows_the_level_in_the_relation_color():
	_presenter.show_hover(true)
	var info: Label = _level_labels()[0]
	assert_eq(info.text, "Lvl. 7", "the unit's level")
	assert_eq(info.get_theme_color("font_color"), ENEMY_COLOR, "in the ring's color")


func test_the_ring_color_follows_the_units_relation_to_the_player():
	for case in [
		[BattleRunner.PLAYER_SLOT, CombatUnit.Team.ONE, FighterPresenter.Relation.PLAYER],
		[ALLY_SLOT, CombatUnit.Team.ONE, FighterPresenter.Relation.ALLY],
		[ENEMY_SLOT, CombatUnit.Team.TWO, FighterPresenter.Relation.ENEMY],
	]:
		_present(_make_unit(case[1], case[0]))
		_presenter.show_hover(true)
		assert_eq(_level_labels()[0].get_theme_color("font_color"), FighterPresenter.RING_COLORS[case[2]], "slot %d" % case[0])


# A label that is queued for deletion stays in the tree until the frame ends.
func _level_labels() -> Array:
	return _overlay.get_children().filter(func(child):
		return child is Label and child.text.begins_with("Lvl.") and not child.is_queued_for_deletion()
	)


func test_leaving_takes_the_level_away():
	_presenter.show_hover(true)
	assert_eq(_level_labels().size(), 1, "the level shows")
	_presenter.show_hover(false)
	assert_eq(_level_labels().size(), 0, "and goes without another taking its place")


func test_hovering_again_shows_one_level_at_a_time():
	_presenter.show_hover(true)
	_presenter.show_hover(true)
	assert_eq(_level_labels().size(), 1, "a second hover replaces the label")
	_presenter.show_hover(false)
	assert_eq(_level_labels().size(), 0, "and leaving takes it away")
	await wait_process_frames(1)
	_presenter.show_hover(true)
	assert_eq(_level_labels().size(), 1, "it comes back once the old one is gone")


func test_a_fighter_that_died_under_the_mouse_loses_its_ring_and_level():
	_presenter.show_hover(true)
	_unit.active = false
	_presenter.show_hover(false)
	assert_false(_presenter._ring_hovered)
	assert_eq(_level_labels().size(), 0)


func test_hovering_a_dead_fighter_does_nothing():
	_unit.active = false
	_presenter.show_hover(true)
	assert_false(_presenter._ring_hovered, "the ring is not hovered")
	assert_false(_presenter.is_processing(), "and no fade starts")
	assert_eq(_level_labels().size(), 0, "and no level shows")


# KrinNumberShow puts a number on the target rig's own spot with no offset
# (frame_42/DoAction_7.as:38-39). It sets the digits numberSpacingKrin apart
# along the holder, the first at -spacing * (digits - 2) / 2 less 10 (lines 3,
# 34-35 and 56). With a spacing of 19, three digits sit at -19.5, -0.5 and 18.5:
# around the rig's origin, half a unit to the left because half a spacing is 9.5.
func test_a_three_digit_number_draws_three_digits_one_spacing_apart_around_the_rig():
	_presenter.show_result(_damage(123.0, 0.0), null)
	var number: FloatingNumber = _numbers()[-1]
	assert_eq(number.position, HOME, "on the target rig's origin")
	assert_eq(number.glyphs, ["1", "2", "3"], "the digits from the left")
	var spacing: float = _number_layout["digits"]["spacing"]
	var first: float = -spacing / 2.0 + _number_layout["digits"]["offset"]
	assert_eq(_glyph_offsets(number), [first, first + spacing, first + spacing * 2.0], "one spacing apart around the origin")


# dressChar lowers only a MODEL5 unit's doll inside its rig
# (frame_217/DoAction_2.as:19-24), and KrinNumberShow puts the number on the
# rig itself.
func test_a_model5_units_number_stays_on_the_rig_above_its_lowered_doll():
	var unit: CombatUnit = _make_unit(CombatUnit.Team.ONE, ALLY_SLOT)
	unit.model = ["MODEL5", "ONE", "ONE", "M"]
	_present(unit)
	_presenter.show_result(_damage(5.0, 95.0), null)
	assert_eq(_numbers()[-1].position, HOME)


# KrinNumberShow attaches each number one depth above the last and goes from
# depth 1639 back to 1620 (frame_42/DoAction_7.as:4 and 75-79), and a clip
# attached at a depth that is in use replaces the clip there.
func test_a_live_number_past_the_last_depth_replaces_the_oldest():
	var slots: int = _number_layout["slots"]
	_presenter.show_result(_damage(1.0, 99.0), null)
	var oldest: FloatingNumber = _numbers()[0]
	for amount in range(2, slots + 2):
		_presenter.show_result(_damage(amount, 100.0 - amount), null)
	var shown: Array = _numbers().map(func(number): return "".join(number.glyphs))
	assert_eq(shown.size(), slots, "one number for each depth at most")
	assert_eq([shown[0], shown[-1]], ["2", str(slots + 1)], "from the second number to the last")
	assert_true(oldest.is_queued_for_deletion(), "and the first one is freed")


# A shield can leave less than 1 of a hit. KrinNumberShow still attaches a
# number for anything above 0, but its digit loop starts below the ones digit
# and draws no digit (frame_42/DoAction_7.as:8 and 26-61).
func test_a_hit_under_one_plays_a_number_with_no_digits():
	assert_eq(_labels_drawn_by(_damage(0.5, 99.5)), ["normal"], "a number")
	assert_eq(_numbers()[0].glyphs, [], "with no digits")


# Steps every Floating number on by `frames` frames of the SWF's 30 fps.
func _step(frames: int) -> void:
	for frame in frames:
		_layer.advance(1.0 / 30.0)


# The color each layer sprite of a Floating number replaces its own with, or
# null for a sprite that keeps its own.
func _layer_tints(number: FloatingNumber) -> Array:
	return _layer_sprites(number).map(func(sprite):
		var material: ShaderMaterial = sprite.material
		return material.get_shader_parameter("tint") if material.get_shader_parameter("tinted") else null
	)


# KrinNumberShow's setRGB colors only the KN fill of each digit, the middle of
# its three layers, and leaves the outline and the shine alone
# (frame_42/DoAction_7.as:58-59).
func test_only_each_digits_kn_fill_takes_the_numbers_color():
	_presenter.show_result(_damage(12.0, 88.0), _fire_move())
	var fire: Color = Color("FF6600")
	assert_eq(_layer_tints(_numbers()[-1]), [null, fire, null, null, fire, null])


# SHIELDED (DefineSprite 52) is one layer with no KN child, so it takes no color.
func test_shielded_takes_no_color():
	_layer.show_shield(HOME)
	assert_eq(_layer_tints(_numbers()[-1]), [null])


# NumberFixer's normal label pops the number in all white at 1.78x, settles it
# at 1x in its own color by frame 6, lifts it 27.5 px by frame 45 and fades it
# out over frames 53 to 67 (DefineSprite 53).
func test_a_normal_number_pops_in_white_settles_rises_and_fades():
	_presenter.show_result(_damage(12.0, 88.0), _fire_move())
	var number: FloatingNumber = _numbers()[-1]
	assert_almost_eq(number.flasher.scale.x, 1.776, 0.001, "1.78x on frame 1")
	assert_eq(_whites(number), [1.0], "all white on frame 1")
	_step(5)
	assert_eq(number.flasher.scale, Vector2.ONE, "1x on frame 6")
	assert_eq(_whites(number), [0.0], "in its own color on frame 6")
	_step(39)
	assert_eq(number.flasher.position.y, -27.5, "27.5 px up on frame 45")
	assert_eq(number.flasher.modulate.a, 1.0, "and not faded yet")
	_step(22)
	assert_eq(number.flasher.modulate.a, 0.0, "faded out on frame 67")


# NumberFixer's labels run frames 1-67, 69-129, 131-181 and 183-233, and the
# frame after each one runs removeMovieClip(this) (DefineSprite 53).
func test_each_label_runs_its_swf_frame_count_and_frees_itself():
	for case in [
		["normal", 67, func(): _layer.show_number(HOME, 12.0, Color.WHITE, false)],
		["critical", 61, func(): _layer.show_number(HOME, 12.0, Color.WHITE, true)],
		["miss", 51, func(): _layer.show_miss(HOME, Color.WHITE)],
		["shield", 51, func(): _layer.show_shield(HOME)],
	]:
		case[2].call()
		var number: FloatingNumber = _numbers()[-1]
		assert_eq(number.label, case[0], "the label")
		_step(case[1] - 1)
		assert_true(_numbers().has(number), "%s still shows on frame %d" % [case[0], case[1]])
		_step(1)
		assert_false(_numbers().has(number), "%s is gone after frame %d" % [case[0], case[1]])
		assert_true(number.is_queued_for_deletion(), "and %s has freed itself" % case[0])


# Starts a melee at a fighter on the player's team, 200 px to the left. The
# test steps the swing by hand. The returned array holds true once melee() has
# returned.
func _start_melee(on_impact: Callable) -> Array:
	_doll.set_process(false)
	var target: FighterPresenter = _fighter_at(_make_unit(CombatUnit.Team.ONE, ALLY_SLOT), HOME - Vector2(200, 0))
	var returned: Array = []
	var run: Callable = func():
		await _presenter.melee(target, _swing("Attack"), on_impact)
		returned.append(true)
	run.call()
	return returned


# krinMelee hands the battle back at Impact and runs the fighter home on its
# own afterwards (frame_42/DoAction_4.as:73-135), so melee() returns at
# Impact, with the doll still where it struck.
func test_melee_reaches_impact_once_and_returns_at_it():
	var impacts: Array = []
	var returned: Array = _start_melee(func(): impacts.append(_doll.position))
	assert_eq(impacts.size(), 0, "nothing lands as the run starts")
	for frame in 600:
		if not returned.is_empty():
			break
		_doll._process(1.0 / 30.0)
	assert_eq(impacts.size(), 1, "Impact comes once")
	if impacts.size() == 1:
		assert_lt(impacts[0].x, HOME.x - 100.0, "after a run toward the target")
		assert_eq(_doll.position, impacts[0], "while the doll still stands where it struck")
	assert_eq(returned, [true], "melee returns at Impact")
	for frame in 120:
		_doll._process(1.0 / 30.0)
	assert_eq(_doll.position, HOME, "and the doll then runs home on its own")
	assert_eq(impacts.size(), 1, "with no second Impact")


func test_melee_without_waiting_reaches_impact_at_once():
	var impacts: Array = []
	var target: FighterPresenter = _fighter_at(_make_unit(CombatUnit.Team.ONE, ALLY_SLOT), HOME - Vector2(200, 0))
	await _presenter.melee(target, _swing("Attack"), func(): impacts.append(true), false)
	assert_eq(impacts.size(), 1, "Impact comes without the swing being played")


func test_a_melee_whose_presenter_left_the_tree_lands_nothing():
	var impacts: Array = []
	var returned: Array = _start_melee(func(): impacts.append(true))
	remove_child(_presenter)
	_doll.attack_connected.emit()
	assert_eq(impacts.size(), 0, "no Impact on a fighter that is gone")
	assert_eq(returned, [true], "and melee returns")


# Builds a second presenter for `unit` at `home`, on the same Floating number layer, and
# stops its doll's own processing so that the test steps the doll itself.
func _fighter_at(unit: CombatUnit, home: Vector2, items_by_id: Dictionary = {}) -> FighterPresenter:
	var presenter: FighterPresenter = add_child_autofree(FighterPresenterScene.instantiate())
	presenter.setup(unit, home, items_by_id, {}, _layer, add_child_autofree(StatusBarScene.instantiate()))
	presenter.get_node("Doll").set_process(false)
	return presenter


# Puts a weapon whose art is `looks` in both of `unit`'s hands, and returns the
# item table that holds it. Empty looks leave the unit bare.
func _armed(unit: CombatUnit, looks: String) -> Dictionary:
	var weapon := GameItem.new()
	weapon.looks = looks
	unit.equipment_ids = [0, 0, 0, 0, 0, 7, 7]
	return {7: weapon}


# Swings `caster` at `target`, steps the caster's doll until Impact, and
# returns where the caster's doll stands then.
func _impact_spot(caster: FighterPresenter, target: FighterPresenter) -> Vector2:
	var doll: CharacterVisual = caster.get_node("Doll")
	var spots: Array = []
	# Nothing awaits the swing, because the test steps it.
	caster.melee(target, _swing("Attack"), func(): spots.append(doll.position))
	for frame in 60:
		if not spots.is_empty():
			break
		doll._process(1.0 / 30.0)
	return spots[0] if not spots.is_empty() else Vector2.INF


# krinMelee stops the caster at the target's x less half of each fighter's
# width, the caster's in its run pose and the target's as it stands
# (frame_42/DoAction_4.as:46-56). A wide weapon widens a fighter, so two
# fighters with wide weapons stop further apart than two bare fighters.
func test_two_fighters_in_wide_gear_stop_further_apart_than_two_bare_fighters():
	var gaps: Dictionary = {}
	for looks in ["", "UBER1"]:
		var caster_unit: CombatUnit = _make_unit(CombatUnit.Team.ONE, ALLY_SLOT)
		var target_unit: CombatUnit = _make_unit(CombatUnit.Team.TWO, ENEMY_SLOT)
		var caster: FighterPresenter = _fighter_at(caster_unit, Vector2(160, 300), _armed(caster_unit, looks))
		var target: FighterPresenter = _fighter_at(target_unit, Vector2(640, 300), _armed(target_unit, looks))
		gaps[looks] = target.get_node("Doll").position.x - _impact_spot(caster, target).x
	assert_gt(gaps[""], 0.0, "sanity: two bare fighters stop short of each other")
	assert_gt(gaps["UBER1"], gaps[""], "two fighters with UBER1 in both hands stop further apart")


# dressChar draws a MODEL5 doll 10 px lower inside its rig, and krinMelee runs
# the rig toward the target's rig (frame_217/DoAction_2.as:19-24 and
# frame_42/DoAction_4.as:112-116). So a MODEL5 fighter runs level at a target
# whose rig stands level with its own.
func test_a_model5_fighter_runs_level_at_a_target_level_with_it():
	var caster_unit: CombatUnit = _make_unit(CombatUnit.Team.ONE, ALLY_SLOT)
	caster_unit.model = ["MODEL5", "ONE", "ONE", "M"]
	var caster: FighterPresenter = _fighter_at(caster_unit, Vector2(160, 300))
	var target: FighterPresenter = _fighter_at(_make_unit(CombatUnit.Team.TWO, ENEMY_SLOT), Vector2(640, 300))
	var doll: CharacterVisual = caster.get_node("Doll")
	var start: Vector2 = doll.position
	assert_eq(start.y, 310.0, "sanity: the MODEL5 doll stands 10 px lower")
	var impact: Vector2 = _impact_spot(caster, target)
	assert_gt(impact.x, start.x + 300.0, "sanity: the doll ran most of the way")
	assert_eq(impact.y, start.y, "and stayed level")


func test_a_melee_swing_asks_for_sfx_swing_once_before_its_impact():
	var impacts: Array = []
	var returned: Array = _start_melee(func(): impacts.append(_cues.duplicate()))
	for frame in 600:
		if not returned.is_empty():
			break
		_doll._process(1.0 / 30.0)
	assert_eq(impacts, [["sfx_swing"]], "the whoosh has played when Impact lands")
	for frame in 120:
		_doll._process(1.0 / 30.0)
	assert_eq(_cues, ["sfx_swing"], "and the rest of the swing adds none")


func test_a_cast_asks_for_no_swing_sound():
	var move := Ability.new()
	_presenter.cast(move)
	for frame in 120:
		_doll._process(1.0 / 30.0)
	assert_eq(_cues, [])


# Returns a Melee move that swings on `label`, in a colour of its own.
func _swing(label: String) -> Ability:
	var move := Ability.new()
	move.animation_label = label
	move.visual_effect_color = Color(1.0, 0.2, 0.4)
	return move


# The conductor sets colortobe to the move's param 11 before the cast's goto
# (frame_217/PlaceObject2_3389_480 enterFrame, lines 417 and 450). Only the
# cast glow takes it, and the doll keeps its own colours.
func test_cast_plays_the_cast_state_with_colortobe_set_to_the_moves_color():
	var move := Ability.new()
	move.visual_effect_color = Color(0.2, 1.0, 0.0)
	_presenter.cast(move)
	assert_eq(_doll.current_state(), CharacterVisual.State.CAST, "the cast state")
	assert_eq(_doll.colortobe, move.visual_effect_color)
	assert_eq(_doll.modulate, Color.WHITE, "the doll itself is not tinted")


# krinMelee sets colortobe to the move's param 11 as the strike starts
# (frame_42/DoAction_4.as:130-131).
func test_a_swing_sets_colortobe_to_the_moves_color_at_the_strike():
	_doll.set_process(false)
	var target: FighterPresenter = _fighter_at(_make_unit(CombatUnit.Team.ONE, ALLY_SLOT), HOME - Vector2(200, 0))
	var move: Ability = _swing("Attack")
	_presenter.melee(target, move, func(): pass, false)
	assert_ne(_doll.colortobe, move.visual_effect_color, "sanity: the dash has not set it")
	for frame in 120:
		if _doll.melee_phase() == CharacterVisual.MeleePhase.STRIKE:
			break
		_doll._process(1.0 / 30.0)
	assert_eq(_doll.colortobe, move.visual_effect_color)


# The color of the Result flash the doll shows, or null while it shows none. The
# flash is a filter in the shader that draws the doll's body, so this reads
# whether that filter is on and the color it draws.
func _flash_color_on(doll: CharacterVisual) -> Variant:
	var body_shader: ShaderMaterial = doll.get_node("Body").material
	if not body_shader.get_shader_parameter("result_flash"):
		return null
	return body_shader.get_shader_parameter("color")


func _flash_color() -> Variant:
	return _flash_color_on(_doll)


func _advance_flash(frames: int) -> void:
	for frame in frames:
		_flash.advance(1.0 / 30.0)


# executeMove plays BATTLEFLASH's `hit` label on a hit
# (frame_42/DoAction_8.as:95-99) and on a heal that hurts under sswitch
# (199-203), its `heal` label on damage that heals under sswitch (144-148) and on
# a heal (182-186), and its `focus` label on every focus result, a drain
# included (232-249).
func test_each_result_starts_the_result_flash_in_its_color():
	for case in [
		[_damage(10.0, 90.0), _hit_flash, "a hit"],
		[_heal_that_hurts(10.0, 90.0), _hit_flash, "a heal that hurts under sswitch"],
		[_damage_that_heals(10.0, 100.0), _heal_flash, "damage that heals under sswitch"],
		[_heal(10.0, 100.0), _heal_flash, "a heal"],
		[_result(MoveResult.Kind.FOCUS, MoveResult.Direction.NONE, 8.0, 100.0), _focus_flash, "a focus result"],
		[_result(MoveResult.Kind.FOCUS, MoveResult.Direction.NONE, -8.0, 100.0), _focus_flash, "a focus drain"],
	]:
		_present(_make_unit(CombatUnit.Team.TWO, ENEMY_SLOT))
		_presenter.show_result(case[0], null)
		assert_eq(_flash_color(), case[1], case[2])


func _shield_block() -> MoveResult:
	var result: MoveResult = _damage(0.0, 100.0)
	result.shield_took_all = true
	return result


# A Shield block takes the hit off the shield and then plays the shield's own
# label, sound and clip, and nothing of the hit: no flinch and no hit voice
# (frame_42/DoAction_8.as:70-76). The label is the same on a crit, because
# KrinNumberShow only checks perKSuccess for a number (frame_42/DoAction_7.as:40-49).
func test_a_shield_block_draws_shielded_and_plays_its_sound_with_no_flinch_or_hit_voice():
	assert_eq(_labels_drawn_by(_critical(_shield_block()), _fire_move()), ["shield"], "the shield label")
	assert_eq(_numbers()[0].glyphs, ["shield"], "SHIELDED and no digits")
	assert_eq(_cues, ["sfx_shield"], "the shield sound and no hit voice")
	assert_ne(_doll.current_state(), HIT, "and no flinch")


# The art the shield clip shows now.
func _shield_clip_art() -> String:
	return _shield_clip.sprite.texture.resource_path


func _step_shield_clip(frames: int) -> void:
	for frame in frames:
		_shield_clip.advance(1.0 / 30.0)


# executeMove plays the target rig's shield clip, DefineSprite 2675, on a Shield
# block (frame_42/DoAction_8.as:73). The clip rests on its frame 1, which shows
# nothing and runs stop(). play() leaves the playhead there until the next frame
# of the SWF, and the clip then runs frames 2 to 20, loops back to frame 1 and
# stops again.
func test_a_shield_block_plays_the_shield_clip_once_from_its_extracted_frames():
	assert_false(_shield_clip.is_playing(), "the clip rests before the block")
	_presenter.show_result(_shield_block(), null)
	var shown: Array = [_shield_clip_art()]
	for step in 21:
		_step_shield_clip(1)
		shown.append(_shield_clip_art())
	var frames: Array = [1]
	frames.append_array(range(2, 21))
	frames.append_array([1, 1])
	assert_eq(shown, frames.map(func(frame): return SHIELD_CLIP_ART % frame), "frames 2 to 20 once, then frame 1")
	assert_false(_shield_clip.is_playing(), "and the clip rests again")


# A Buff tick has no Move result, so show_tick() plays the clip on its own, with no
# sound, for a tick that a shield soaked whole. The original draws SHIELDED for
# such a tick and plays no clip (frame_42/DoAction_10.as:68-73), and ADR 0005 has
# the port play it.
func test_the_shield_clip_plays_on_its_own_with_no_number_or_sound():
	_presenter.play_shield_clip()
	_step_shield_clip(1)
	assert_eq(_shield_clip_art(), SHIELD_CLIP_ART % 2, "the clip plays")
	assert_eq(_numbers().size(), 0, "with no number")
	assert_eq(_cues, [], "and no sound")


# The shield clip is a child of the rig, placed at its origin, and the halls
# mirror the right side's rigs (DefineSprite 2676's placements in 3435), so the
# spark the clip draws at x 40.55 goes to the side the doll faces. Its
# onClipEvent(load) runs swapDepths(1000), which puts it over the doll that
# dressChar attaches at depth 0 (frame_217/DoAction_2.as:18). The Result flash
# filters only that doll, so the flash never covers the clip.
func test_the_shield_clip_sits_on_the_rig_over_the_doll_and_mirrors_with_team_2():
	assert_eq(_shield_clip.position, HOME, "on the rig's origin")
	assert_eq(_shield_clip.scale, Vector2(-1, 1), "mirrored on team 2")
	assert_gt(_shield_clip.get_index(), _doll.get_index(), "over the doll, outside its body")
	_present(_make_unit(CombatUnit.Team.ONE, ALLY_SLOT))
	assert_eq(_shield_clip.scale, Vector2.ONE, "and not mirrored on team 1")


func test_the_shield_clips_art_fills_the_box_the_extractor_measured_around_the_rig():
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ShieldClip.LAYOUT_PATH))
	var rect: Dictionary = layout["rect"]
	var art: Sprite2D = _shield_clip.sprite
	var drawn := Rect2(art.position, art.texture.get_size() * art.scale)
	assert_almost_eq(drawn.position, Vector2(rect["x"], rect["y"]), Vector2(0.01, 0.01), "the box's corner")
	assert_almost_eq(drawn.size, Vector2(rect["w"], rect["h"]), Vector2(0.01, 0.01), "the box's size")
	assert_false(art.centered, "drawn from that corner")


# A shield exactly as big as the hit soaks it, but executeMove takes the hit's
# branch for it, a Quirk that ADR 0005 keeps. KrinNumberShow draws no number for
# 0 (frame_42/DoAction_7.as:8), and the flinch and the hit voice play with no
# shield clip or sound (frame_42/DoAction_8.as:79-131).
func test_a_hit_exactly_as_big_as_the_shield_draws_nothing_and_plays_as_a_hit():
	_presenter.show_result(_damage(0.0, 100.0), null)
	assert_eq(_numbers().size(), 0, "no number")
	assert_eq(_doll.current_state(), HIT, "the flinch")
	assert_eq(_cues, [VOICE_HIT], "the hit voice and no shield sound")
	assert_false(_shield_clip.is_playing(), "and no shield clip")


# A hit bigger than the shield takes the shield's value off the hit and empties
# it, and executeMove draws what got through as a hit (frame_42/DoAction_8.as:79-131).
func test_a_hit_bigger_than_the_shield_draws_what_got_through_and_flinches():
	_presenter.show_result(_damage(15.0, 85.0), _fire_move())
	assert_eq(_numbers()[-1].glyphs, ["1", "5"], "what got through")
	assert_eq(_numbers()[-1].tint, Color("FF6600"), "in the move's element color")
	assert_eq(_doll.current_state(), HIT, "the flinch")
	assert_eq(_cues, [VOICE_HIT], "the hit voice and no shield sound")
	assert_false(_shield_clip.is_playing(), "and no shield clip")


# dressChar shrinks and lowers only a MODEL5 unit's doll inside its rig
# (frame_217/DoAction_2.as:19-24), and the shield clip is the rig's own.
func test_a_model5_units_shield_clip_stays_on_the_rig_at_full_size():
	var unit: CombatUnit = _make_unit(CombatUnit.Team.ONE, ALLY_SLOT)
	unit.model = ["MODEL5", "ONE", "ONE", "M"]
	_present(unit)
	assert_eq(_shield_clip.position, HOME, "on the rig's origin")
	assert_eq(_shield_clip.scale, Vector2.ONE, "at full size")


# A Shield block stops short of executeMove's call to BATTLEFLASH
# (frame_42/DoAction_8.as:70-76). A hit exactly as big as the shield is not a
# Shield block, and ADR 0005 keeps it as a Quirk: it plays the hit's flash with
# no number (79-99).
func test_a_shield_block_plays_no_flash_but_a_hit_the_shield_soaks_exactly_does():
	_presenter.show_result(_shield_block(), null)
	assert_null(_flash_color(), "a Shield block")
	_presenter.show_result(_damage(0.0, 100.0), null)
	assert_eq(_flash_color(), _hit_flash, "a hit the shield soaked exactly")


# The original's whole heal branch, its calls to BATTLEFLASH included, is inside
# DamageOutputKrinFinal > 0 (frame_42/DoAction_8.as:172), so a heal of 0 plays
# no flash, under sswitch too.
func test_a_heal_of_0_plays_no_flash():
	_presenter.show_result(_heal(0.0, 100.0), null)
	assert_null(_flash_color())


# The conductor runs executeMove only on a strike that lands, and a miss takes
# its else branch (lines 19 and 105-109). Shatter Bolt's "Attack" category has
# no branch in executeMove.
func test_a_miss_and_a_status_only_result_play_no_flash():
	_presenter.show_result(_result(MoveResult.Kind.MISS, MoveResult.Direction.NONE, 0.0, 100.0), null)
	assert_null(_flash_color(), "a miss")
	_presenter.show_result(_result(MoveResult.Kind.STATUS_ONLY, MoveResult.Direction.NONE, 0.0, 100.0), null)
	assert_null(_flash_color(), "a status-only result")


# Only executeMove calls BATTLEFLASH, and buffTicker plays no sound
# (frame_42/DoAction_10.as:14-136). The one clip the port plays for a tick is the
# Shield clip, and only when a shield soaks the whole of it (lines 68-73 and
# ADR 0005).
func test_a_buff_tick_plays_no_flash_and_no_sound_and_the_shield_clip_only_when_soaked_whole():
	for case in [[_damage_tick(10.0, 90.0), false, "a damage tick"], [_heal_tick(10.0, 100.0), false, "a heal tick"], [_soaked_tick(), true, "a soaked tick"]]:
		_present(_make_unit(CombatUnit.Team.TWO, ENEMY_SLOT))
		_presenter.show_tick(case[0])
		assert_null(_flash_color(), "%s plays no flash" % case[2])
		assert_eq(_cues, [], "%s plays no sound" % case[2])
		assert_eq(_shield_clip.is_playing(), case[1], "%s plays the Shield clip: %s" % [case[2], case[1]])


# Each of BATTLEFLASH's labels puts its filter on at its first frame and on the
# 4th, 8th and 12th frames after it, takes it off 2 frames after each, and takes
# it off for good and stops on the 14th frame after it (DefineSprite_3416/frame_2
# to frame_46). The doll shows that filter from the frame the result lands on.
func test_the_flash_is_on_for_the_frames_its_label_has_it_on_then_stops():
	for case in [
		[_damage(10.0, 90.0), "hit"],
		[_heal(10.0, 100.0), "heal"],
		[_result(MoveResult.Kind.FOCUS, MoveResult.Direction.NONE, 8.0, 100.0), "focus"],
	]:
		_present(_make_unit(CombatUnit.Team.TWO, ENEMY_SLOT))
		_presenter.show_result(case[0], null)
		var frames: Array = _flash_frames(case[1])
		var shown: Array = [_flash_color()]
		for frame in frames.size() + 1:
			_advance_flash(1)
			shown.append(_flash_color())
		var on: Color = _flash_label_color(case[1])
		var expected: Array = frames.map(func(is_on: bool) -> Variant: return on if is_on else null)
		assert_eq(shown, expected + [null, null], case[1])


# doll_body.gdshader draws the label's three GlowFilters, and it takes their
# blurs and strengths from the label's filter list. A glow reaches half its blur
# past the px it reads, so the body draws half the colored blur and 1 px past
# the doll, and clears the screen texture half the white blur past that.
func test_the_flash_hands_the_shader_the_extracted_glows_and_sizes_the_body_for_them():
	_presenter.show_result(_damage(10.0, 90.0), null)
	var body: CanvasGroup = _doll.get_node("Body")
	var shader: ShaderMaterial = body.material
	var white: Dictionary = _flash_layout["white_glow"]
	var colored: Dictionary = _flash_layout["color_glow"]
	assert_eq(shader.get_shader_parameter("white_blur"), white["blur"], "the white glow's blur")
	assert_eq(shader.get_shader_parameter("white_strength"), white["strength"], "the white glow's strength")
	assert_eq(shader.get_shader_parameter("color_blur"), colored["blur"], "the colored glows' blur")
	assert_eq(shader.get_shader_parameter("color_strength"), colored["strength"], "the colored glows' strength")
	var stage_scale: float = _doll.get_viewport().get_final_transform().get_scale().x
	assert_almost_eq(body.fit_margin, (colored["blur"] / 2.0 + 1.0) * stage_scale, 0.0001, "half the colored blur and 1 px")
	assert_almost_eq(body.clear_margin, white["blur"] / 2.0 * stage_scale, 0.0001, "half the white blur")


# The flash only puts its filter on the doll's body and takes it off, so the doll
# ends it looking the way it did before. A caster that heals itself keeps the
# cast glow colour it had when its heal landed, and a stunned doll keeps its
# stun pose.
func test_the_doll_looks_the_same_after_the_flash():
	var heal_move := Ability.new()
	heal_move.visual_effect_color = Color(0.2, 1.0, 0.0)
	_presenter.cast(heal_move)
	var tint: Color = _doll.modulate
	_presenter.show_result(_heal(10.0, 100.0), heal_move)
	assert_eq(_flash_color(), _heal_flash, "a heal flashes the caster it lands on")
	_advance_flash(_flash_frames("heal").size())
	assert_null(_flash_color(), "the flash is over")
	assert_eq(_doll.modulate, tint, "and the doll keeps its colours")

	_present(_make_unit(CombatUnit.Team.TWO, ENEMY_SLOT))
	_stun()
	_presenter.show_result(_stunned_at_hit(_damage(10.0, 90.0)), null)
	assert_eq(_flash_color(), _hit_flash, "a hit flashes a stunned doll")
	_advance_flash(_flash_frames("hit").size())
	assert_null(_flash_color(), "the flash is over")
	assert_eq(_doll.current_state(), STUN, "and the doll is still in its stun")
	assert_eq(_doll.current_label(), "stun", "on the same label")


# executeMove's gotoAndPlay() starts BATTLEFLASH's label over, so a result that
# lands during a flash starts a new one in its own color, which runs all of its
# label's frames. The label's last frame has the filter on.
func test_a_result_during_a_flash_starts_it_over_in_its_own_color():
	_presenter.show_result(_damage(10.0, 90.0), null)
	_advance_flash(2)
	_presenter.show_result(_heal(10.0, 100.0), null)
	assert_eq(_flash_color(), _heal_flash, "the new flash shows at once")
	_advance_flash(_flash_frames("heal").size() - 1)
	assert_eq(_flash_color(), _heal_flash, "it still pulses on its label's last frame")
	_advance_flash(1)
	assert_null(_flash_color(), "and stops on the frame after it")


# The original has one BATTLEFLASH for the whole battle, so a move that hits
# several units flashes only the last one, an Original bug that ADR 0005 has the
# port fix. Each Fighter presenter runs its own Result flash.
func test_every_target_of_a_move_flashes():
	var first_target: FighterPresenter = _presenter
	var first_doll: CharacterVisual = _doll
	_present(_make_unit(CombatUnit.Team.TWO, ENEMY_SLOT + 2))
	first_target.show_result(_damage(10.0, 90.0), null)
	_presenter.show_result(_damage(10.0, 90.0), null)
	assert_eq(_flash_color_on(first_doll), _hit_flash, "the first target")
	assert_eq(_flash_color(), _hit_flash, "the second target")


# Returns a Buff tick as tick_buffs states it, with the unit it left at the life
# given.
func _tick(direction: MoveResult.Direction, amount: float, life_after: float) -> BuffTick:
	var tick := BuffTick.new()
	tick.direction = direction
	tick.amount = amount
	tick.after = _state(life_after)
	return tick


func _damage_tick(amount: float, life_after: float, element: CombatUnit.Element = CombatUnit.Element.PHYSICAL) -> BuffTick:
	var tick: BuffTick = _tick(MoveResult.Direction.HARM, amount, life_after)
	tick.element = element
	return tick


func _heal_tick(amount: float, life_after: float) -> BuffTick:
	return _tick(MoveResult.Direction.HEAL, amount, life_after)


# Returns a tick whose total a shield soaked whole. Its direction is HARM and its
# amount is 0, as tick_buffs states it.
func _soaked_tick() -> BuffTick:
	var tick: BuffTick = _tick(MoveResult.Direction.HARM, 0.0, 100.0)
	tick.shield_took_all = true
	return tick


# buffTicker draws its total with KrinNumberShow in `normal`, because it resets
# perKSuccess first, and fills the number with the color of the element that dealt
# the most (frame_42/DoAction_10.as:24-40 and 94). The colors are
# elementColorArray, in the order of elementMainArray (frame_41/DoAction_2.as:1-2).
func test_a_damage_tick_draws_its_amount_as_a_normal_number_in_its_elements_color():
	var element_colors: Array = ["C40000", "FB95C8", "68CBF4", "FF6600", "FFCC00", "856B47", "664D80", "508349"]
	for element in element_colors.size():
		_present(_make_unit(CombatUnit.Team.TWO, ENEMY_SLOT))
		_presenter.show_tick(_damage_tick(12.0, 88.0, element as CombatUnit.Element))
		var numbers: Array[FloatingNumber] = _numbers()
		assert_eq(numbers.size(), 1, "element %d draws one number" % element)
		if numbers.size() != 1:
			continue
		assert_eq(numbers[0].glyphs, ["1", "2"], "element %d's amount" % element)
		assert_eq(numbers[0].label, "normal", "element %d's number is never critical" % element)
		assert_eq(numbers[0].tint, Color(element_colors[element]), "element %d's color" % element)


# KrinNumberShow's "HEAL" color is 6749952, which is #66FF00
# (frame_42/DoAction_7.as:10-13), and buffTicker asks for it whenever the total is
# below 0 (frame_42/DoAction_10.as:88-91). The number has no plus sign.
func test_a_heal_tick_draws_its_amount_in_heal_green_with_no_plus():
	_presenter.show_tick(_heal_tick(300.0, 100.0))
	var numbers: Array[FloatingNumber] = _numbers()
	assert_eq(numbers.size(), 1, "one number")
	if numbers.size() != 1:
		return
	assert_eq(numbers[0].glyphs, ["3", "0", "0"], "the amount and no plus sign")
	assert_eq(numbers[0].label, "normal", "in the normal label")
	assert_eq(numbers[0].tint, Color("66FF00"), "in heal green")


# A shield that soaks a whole Buff tick draws SHIELDED, and plays no sound and no
# flinch (frame_42/DoAction_10.as:68-73). The port also plays the Shield clip on
# the unit whose shield soaked the tick. The original's call for the clip names
# IDKT, which buffTicker never declares, so it plays none, and ADR 0005 counts
# that as an Original bug.
func test_a_tick_that_a_shield_soaked_whole_draws_shielded_and_plays_the_shield_clip_with_no_sound():
	_presenter.show_tick(_soaked_tick())
	var numbers: Array[FloatingNumber] = _numbers()
	assert_eq(numbers.size(), 1, "one number")
	if numbers.size() == 1:
		assert_eq([numbers[0].label, numbers[0].glyphs], ["shield", ["shield"]], "SHIELDED and no digits")
	_step_shield_clip(1)
	assert_eq(_shield_clip_art(), SHIELD_CLIP_ART % 2, "the Shield clip plays")
	assert_eq(_cues, [], "with no sound")
	assert_ne(_doll.current_state(), HIT, "and no flinch")


# The original redraws a unit's bars, buff icons and stun pose in the
# applyChangesKrin that ends buffTicker (frame_42/DoAction_10.as:135), so a Buff
# tick moves the bars when it is shown. The runner has already taken the unit to
# the half-turn's end, so the bars show nothing of it until then.
func test_a_buff_tick_moves_the_bars_when_it_is_shown_and_not_before():
	_unit.life_n = 40.0
	assert_eq(_bar.life, 100.0, "before the tick the bar is where it was")

	_presenter.show_tick(_damage_tick(60.0, 40.0))
	assert_eq(_bar.life, 40.0, "the bar drops when the tick is shown")
	assert_eq(_bar.life_now_label.text, "40", "and so does the number beside it")
	assert_eq(_presenter.displayed.life, 40.0, "and the health the fighter displays")


# Judge's Hammer and Iricin take life off a unit's max life, and the unit's bar
# keeps the max and the fill it had until the tick that runs the buff out gives
# both back. Here the bar shows 85 of 85 and the unit has already gone back to
# 100 of 100.
func test_a_buff_tick_gives_the_bar_its_max_life_back_and_not_before():
	var cut: UnitSnapshot = _state(85.0)
	cut.life_max = 85.0
	_presenter.show_state(cut)
	_unit.life_u = 100.0
	_unit.life_n = 100.0
	assert_eq([_bar.life_max, _bar.life], [85.0, 85.0], "until the tick the bar keeps its max and its fill")

	_presenter.show_tick(_tick(MoveResult.Direction.NONE, 0.0, 100.0))
	assert_eq([_bar.life_max, _bar.life], [100.0, 100.0], "the tick gives it both")


# buffTicker draws nothing when its total comes to 0 (frame_42/DoAction_10.as:85),
# but the applyChangesKrin that ends it still redraws the unit, so a Focus change
# shows.
func test_a_buff_tick_of_nothing_draws_no_number_but_shows_the_focus_it_moved():
	var tick: BuffTick = _tick(MoveResult.Direction.NONE, 0.0, 100.0)
	tick.after.focus = 38.0

	_presenter.show_tick(tick)

	assert_eq(_numbers().size(), 0, "no number")
	assert_eq(_bar.focus, 38.0, "and the Focus bar moves")


# A buff that runs out at a tick leaves the icon row at that tick, and a stun that
# runs out plays the wake-up there (frame_42/DoAction_10.as:344-379 and 468-481).
func test_a_buff_running_out_at_a_tick_leaves_the_icon_row_and_wakes_a_stunned_doll():
	var buff := Buff.new()
	buff.internal_name = "SHATTERBOLT"
	_unit.buff_slots = [{"cd": 1, "buff_id": 1, "buff_value": 0.0, "shield_buff_value": 0.0}]
	_present(_unit, {}, {1: buff})
	_stun()
	assert_eq(_buff_icons().size(), 1, "sanity: the buff's icon shows")
	assert_eq(_doll.current_state(), STUN, "sanity: and the doll is stunned")

	_presenter.show_tick(_tick(MoveResult.Direction.NONE, 0.0, 100.0))

	assert_eq(_buff_icons().size(), 0, "the icon is gone")
	assert_eq(_doll.current_label(), "outofstun", "and the stunned doll wakes up")


# The speech clip runs 57 frames and then rests on its empty frame 1
# (DefineSprite 2674).
func test_the_speech_bubble_plays_57_frames_and_then_stops():
	# A hair over one frame, so float rounding cannot leave a step short.
	const SWF_FRAME_NUDGED: float = 0.0334
	_present(_unit)
	var bubble: SpeechBubble = _presenter.get_node("SpeechBubble")
	bubble.set_process(false)
	_presenter.play_speech_bubble()
	assert_true(_presenter.speech_bubble_playing)
	for frame in 56:
		bubble.advance(SWF_FRAME_NUDGED)
	assert_true(_presenter.speech_bubble_playing, "still playing on frame 57")
	bubble.advance(SWF_FRAME_NUDGED)
	assert_false(_presenter.speech_bubble_playing, "and at rest after it")
	assert_eq(bubble.frame, 1)
