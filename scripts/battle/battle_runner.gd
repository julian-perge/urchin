# battle_runner.gd
# The battle turn-loop orchestrator - the headless port of the AS3 per-frame
# conductor (frame217_KRIN_BATTLE_SCENE/onClipEvent_enterFrame.txt) plus its
# helpers TeamSelect/TeamSpeedAdder (frame217/2_dressing_chars.txt),
# krinAddMove (sonny2_moves.txt) and LowerCD (frame42/sonny2_ai_move_adder.txt).
#
# Slot layout (playerKrin1..6): odd slots = team 1, even slots = team 2.
# Slot 1 is the human player in single-player; slots 3/5 are allies, 2/4/6
# enemies. Empty slots simply have no entry in `units`.
#
# Flow per round: at the start of every full round, the team with the higher
# average derived speed is picked to act first and each team's units are put
# in speed order, fastest first. A half-turn = one team's (up to) 3 units
# acting in that order. advance_half_turn() runs one half-turn: it collects
# moves (AI units choose via BattleAI; the human's move comes in as
# player_action), executes them, ticks buffs, then does the end-of-half-turn
# bookkeeping (boss phases, win/lose, speeches, team rotation).
#
# The original's decision countdown (BattleTime/BattleTimeLimit,
# frame_217/DoAction.as) is 120 frames, which is 4 seconds at 30 fps, and it
# only runs on Heroic, where the half-turn starts when it runs out whether or
# not the player picked. Easy and Normal set turnBasedKrin and wait for the
# player instead. The runner keeps no clock of its own: battle_scene.gd counts
# the Heroic window down, and when it runs out it passes for the player by
# calling advance_half_turn() with no player action.
#
# No autoload references (same rule as CombatUnit/BattleAI) - every lookup is
# injected via setup().
class_name BattleRunner
extends RefCounted

enum Outcome { LOSS = 0, WIN = 1, DRAW = 2, ONGOING = -1 }

# Every _log()'d entry's own "type" key - what battle_scene.gd's
# _play_events() matches on to decide how to present a half-turn's worth of
# events. A typo previously failed silently (a plain match on a bare string
# with no `_:` default just does nothing for an unrecognized case).
#
# PASSED is an action that dispatched with nothing to do: its caster passed,
# chose a move at a target that was already dead, or was dead itself.
#
# BUFF_TICK is the Buff tick that follows an action of a caster that is alive
# when the action ends, whether or not the tick changes anything. Its "tick" key
# is the BuffTick that states what the tick did and the unit it left. A tick that
# kills its caster is followed by a DEATH event.
enum EventType {
	MOVE, STUNNED, MOVE_FAILED, DISPEL, DEATH, SPEECH, PHASE_ADVANCED, BATTLE_ENDED, PASSED, BUFF_TICK,
}

# A DEATH event's own "cause" key - MOVE plays at the killing blow's impact
# (see battle_scene.gd's _show_move_result), DAMAGE_OVER_TIME (a Buff tick, not
# a move) has no impact to hook into, so it plays from its own event, which
# follows the BUFF_TICK event of the tick that killed.
enum DeathCause { MOVE, DAMAGE_OVER_TIME }

# A MOVE_FAILED event's own "reason" key: the cost its caster couldn't pay when
# the move dispatched.
enum FailReason { FOCUS, HEALTH }

# The original's BattleTimeLimit (frame_217/DoAction.as:2). It counts frames of
# the SWF's 30 fps, not seconds, so the Heroic decision window is 4 seconds.
const BATTLE_TIME_LIMIT: float = 120.0
const PLAYER_SLOT: int = 1
const TEAM_SLOTS: Dictionary[CombatUnit.Team, Array] = {
	CombatUnit.Team.ONE: [1, 3, 5], CombatUnit.Team.TWO: [2, 4, 6],
}

var units: Dictionary = {}  # slot (1..6) -> CombatUnit
var battle: BattleFight = null
var moves_by_id: Dictionary = {}
var buffs_by_id: Dictionary = {}
var buffs_by_name: Dictionary = {}

var phase: int = 1
var turn_count: int = 0  # turnTimeKKK - half-turns elapsed
var turns_in_phase: int = 0  # turnTimeKKK2 - half-turns since the last phase change
var win_condition: int = Outcome.ONGOING
var team_move: int = 1  # team that won this round's speed check
var team_move_now: int = 1  # team acting this half-turn
var turn_time: int = 2  # half-turns left before the next speed re-evaluation
var absolute_start: int = 0
var healed_this_turn: Dictionary = {}
var speech_cursor: int = 0  # speechOn
var events: Array = []  # full battle log; advance_half_turn() also returns its slice

# The last hit roll of any unit, the original's _root.strikeSuccess. A move whose
# caster could not pay for it can still land with this roll (see
# _land_bound_move). The original keeps it on _root for the whole session, so it
# carries over from one battle to the next.
static var strike_success: bool = false

# True from the cost check of a move's dispatch until a move resolves, the
# opposite of the conductor's own moveBammer. The conductor's onClipEvent(load)
# never sets moveBammer, and undefined == false is false in ActionScript 2, so no
# bound move can land before the first cost check of a battle (see
# _land_bound_move).
var _bound_move_waiting: bool = false


# Returns any events generated during setup itself (currently just a
# turnTime:0 speech, if the battle has one) - the caller must play these the
# same way it plays advance_half_turn()'s return value. advance_half_turn()
# only ever returns events.slice(events_start) measured from that specific
# call's own starting point, so anything _drain_speeches() appends here,
# before the first such call exists, would otherwise sit in events ahead of
# every future call's slice window and never reach whoever's actually
# consuming play-by-play events (battle_scene.gd doesn't read runner.events
# directly - only test code that inspects the full log after the fact does).
func setup(units_by_slot: Dictionary, battle_fight: BattleFight, moves: Dictionary, buffs_id: Dictionary, buffs_name: Dictionary, player_passive_buff_names: Array = []) -> Array:
	var events_start: int = events.size()
	units = units_by_slot
	battle = battle_fight
	moves_by_id = moves
	buffs_by_id = buffs_id
	buffs_by_name = buffs_name
	absolute_start = battle.absolute_start if battle else 0

	for slot in units:
		var unit: CombatUnit = units[slot]
		unit.player_id = slot
		unit.team_side = 1 if slot % 2 == 1 else 2

	# updateStat_Player's buffAdderMatrix -> passiveBuffs hookup: the player's
	# learned passive talents applied as self-cast buffs at battle load.
	var player: CombatUnit = units.get(PLAYER_SLOT)
	if player:
		for buff_name in player_passive_buff_names:
			var buff: Buff = buffs_name.get(buff_name)
			if buff == null:
				push_warning("setup: unknown passive buff '%s'" % buff_name)
				continue
			player.apply_buff(buff, 1, player)
		player.apply_changes()

	_team_select()
	_drain_speeches()
	return events.slice(events_start)


func is_over() -> bool:
	return win_condition != Outcome.ONGOING


# True when it's the human player's team's half-turn and their unit can act -
# the caller should collect input and pass it to advance_half_turn().
func is_player_turn() -> bool:
	if is_over():
		return false
	var player: CombatUnit = units.get(PLAYER_SLOT)
	if player == null or not player.active or player.ai_enabled:
		return false
	return player.team_side == team_move_now


# Runs one half-turn. player_action ({target_slot, move_id, bar_index}) is
# consumed only when is_player_turn(); pass {} to make the player pass.
# Returns the events generated by this half-turn.
func advance_half_turn(player_action: Dictionary = {}) -> Array:
	if is_over():
		return []
	var events_start: int = events.size()

	for slot in TEAM_SLOTS[CombatUnit.Team.ONE] + TEAM_SLOTS[CombatUnit.Team.TWO]:
		healed_this_turn[slot] = 0.0

	# The original adds a Heal's estimate to healedThisTurn the moment the player
	# picks it (frame_42/DoAction_11.as:92-95), and the allies decide after the
	# pick, so they see that target as already being healed. It also counts a
	# move whose animation type is "DispelF", but no move has one.
	var player_move: Ability = moves_by_id.get(int(player_action.get("move_id", 0)))
	if is_player_turn() and player_move != null and player_move.effect_category == "Heal":
		var heal_target: int = int(player_action.get("target_slot", PLAYER_SLOT))
		var estimate: float = BattleAI.heal_guess(units[PLAYER_SLOT], player_move)
		healed_this_turn[heal_target] = healed_this_turn.get(heal_target, 0.0) + estimate

	# TeamSpeedAdder fixes both the acting order and the order the AI decides in
	# when a full turn starts, inactive units included
	# (frame_217/DoAction_2.as:284-310), so a speed change in the first half-turn
	# only reorders a team from the next full turn.
	var slots: Array = TEAM_SLOTS[team_move_now].filter(func(slot): return units.get(slot) != null)
	slots.sort_custom(func(a, b): return units[a].team_adder < units[b].team_adder)
	var queue: Array[Variant] = []
	for slot in slots:
		var unit: CombatUnit = units[slot]
		var action: Dictionary[Variant, Variant] = {"caster_slot": slot, "target_slot": slot, "move_id": 0}
		if unit.active:
			if unit.ai_enabled:
				_lower_pool_cooldowns(unit)
				var choice: Dictionary = BattleAI.choose_move(slot, units, phase, healed_this_turn, moves_by_id)
				if not choice.is_empty():
					action = {
						"caster_slot": slot,
						"target_slot": choice["target_slot"],
						"move_id": choice["move_id"],
						"pool": choice["pool"],
						"pool_index": choice["pool_index"],
					}
			elif slot == PLAYER_SLOT and not player_action.is_empty():
				action = {
					"caster_slot": slot,
					"target_slot": int(player_action.get("target_slot", slot)),
					"move_id": int(player_action.get("move_id", 0)),
					"bar_index": int(player_action.get("bar_index", -1)),
				}
		queue.append(action)

	for action in queue:
		_execute_action(action)

	_end_half_turn()
	return events.slice(events_start)


func _team_slots_in_order(team: CombatUnit.Team) -> Array:
	var slots: Array = TEAM_SLOTS[team].duplicate()
	# TeamSpeedAdder: speed descending, slot id descending on ties.
	slots.sort_custom(func(a, b):
		var unit_a: CombatUnit = units.get(a)
		var unit_b: CombatUnit = units.get(b)
		var speed_a: float = unit_a.speed_u if unit_a else -1.0
		var speed_b: float = unit_b.speed_u if unit_b else -1.0
		if speed_a == speed_b:
			return a > b
		return speed_a > speed_b)
	return slots


func _lower_pool_cooldowns(unit: CombatUnit) -> void:
	for cooldowns in [unit.cooldowns_attack, unit.cooldowns_defense, unit.cooldowns_absolute]:
		for i in cooldowns.size():
			if cooldowns[i] > 0:
				cooldowns[i] -= 1


func _execute_action(action: Dictionary) -> void:
	var caster: CombatUnit = units.get(action["caster_slot"])
	if caster == null:
		return
	var should_tick_buffs: bool = caster.active  # usedBuff - dead units don't tick

	# The player's bar cooldowns tick down when their own action dispatches.
	if not caster.ai_enabled and action["caster_slot"] == PLAYER_SLOT:
		for i in caster.ability_cooldowns.size():
			if caster.ability_cooldowns[i] > 0:
				caster.ability_cooldowns[i] -= 1

	var move_id: int = int(action["move_id"])
	var target: CombatUnit = units.get(action.get("target_slot", 0))
	if move_id != 0 and caster.active and caster.stun != 0:
		_log({"type": EventType.STUNNED, "caster_slot": action["caster_slot"]})
	elif move_id != 0 and caster.active and target != null and target.active:
		_execute_move_action(action, caster, target)
	else:
		# A move at a target that is already dead costs nothing, because the
		# original pays for a move only once it finds the target alive (the
		# conductor, line 350).
		_log({"type": EventType.PASSED, "caster_slot": action["caster_slot"]})

	if should_tick_buffs and caster.active:
		var tick: BuffTick = caster.tick_buffs(buffs_by_id)
		_log({"type": EventType.BUFF_TICK, "caster_slot": action["caster_slot"], "tick": tick})
		if not caster.active:
			_log({"type": EventType.DEATH, "slot": action["caster_slot"], "cause": DeathCause.DAMAGE_OVER_TIME})
		elif _bound_move_waiting and tick.did_something():
			_land_bound_move(action, caster, target)


func _execute_move_action(action: Dictionary, caster: CombatUnit, target: CombatUnit) -> void:
	var move: Ability = moves_by_id.get(int(action["move_id"]))
	if move == null:
		push_warning("advance_half_turn: unknown move id %d" % action["move_id"])
		return

	_bound_move_waiting = true
	var life_cost = move.flat_life_cost + round(caster.life_u * move.health_cost_percentage)
	if caster.focus_n < move.focus_cost or caster.life_n <= life_cost:
		# A caster short of both fails with the Health reason, because the
		# original writes the Focus message and then overwrites it with the
		# Health one. MoveLegality.refusal() tests life first for the same reason.
		var reason: FailReason = FailReason.HEALTH if caster.life_n <= life_cost else FailReason.FOCUS
		_log({"type": EventType.MOVE_FAILED, "caster_slot": caster.player_id, "move_id": move.id, "reason": reason})
		return

	caster.focus_n -= move.focus_cost
	caster.life_n -= life_cost
	# The original redraws the caster's bars as soon as it pays (the conductor,
	# line 359), so the MOVE event carries the caster as the payment left it.
	var caster_after_dispatch: UnitSnapshot = UnitSnapshot.of(caster)

	# Cooldown starts when the move actually fires.
	if caster.ai_enabled and action.has("pool"):
		var cooldowns: Array = []
		match action["pool"]:
			CombatUnit.MovePool.ATTACK:
				cooldowns = caster.cooldowns_attack
			CombatUnit.MovePool.DEFENSE:
				cooldowns = caster.cooldowns_defense
			CombatUnit.MovePool.ABSOLUTE:
				cooldowns = caster.cooldowns_absolute
		if action["pool_index"] >= 0 and action["pool_index"] < cooldowns.size():
			cooldowns[action["pool_index"]] = move.cooldown_turns
	elif action.get("bar_index", -1) >= 0 and action["bar_index"] < caster.ability_cooldowns.size():
		caster.ability_cooldowns[action["bar_index"]] = move.cooldown_turns

	strike_success = _accuracy_roll(caster, target, move)
	_bound_move_waiting = false
	if not strike_success:
		# A miss is still a "move" event, not its own separate one - the
		# original always plays the caster's run/swing/cast animation for
		# the move's own type (dispatched on addNewMove param 10, gated by
		# nothing else - see DECODED_ALGORITHMS.md's "Battle presentation
		# per animation type") and only the impact-time damage NUMBER swaps
		# to a special miss frame. Logging a bare "miss" type here instead
		# skipped straight to a floating MISS label with no animation at all.
		_log_move_result(caster, target, move, BattleManager.miss(target), caster_after_dispatch)
		return

	var dispelled: Array = _resolve_dispels(move, target)
	if not dispelled.is_empty():
		_log({"type": EventType.DISPEL, "caster_slot": caster.player_id, "target_slot": target.player_id, "removed": dispelled})

	_log_move_result(caster, target, move, BattleManager.execute_move(move, caster, target, buffs_by_name), caster_after_dispatch)


# A buff tick that did something raises the original's impact flag. When no move
# has resolved since the last cost check, the conductor's impact block then runs
# the move bound at this action's dispatch, on the next frame, with no payment and
# no new hit roll (the conductor, lines 12-111, 513-520 and 569-575). That is a
# move whose cost failed, or, after a cost failure whose tick did nothing, the
# move of a stunned caster, of a caster whose target is dead, or the move 0 of a
# pass. DECODED_ALGORITHMS.md, "A cost failure at dispatch can still land the
# move", has the Trace logs. The MOVE event is marked free, so the scene shows
# only its result.
func _land_bound_move(action: Dictionary, caster: CombatUnit, target: CombatUnit) -> void:
	_bound_move_waiting = false
	var move: Ability = moves_by_id.get(int(action["move_id"]))
	if move == null or target == null:
		return
	var caster_now: UnitSnapshot = UnitSnapshot.of(caster)
	if not strike_success:
		_log_move_result(caster, target, move, BattleManager.miss(target), caster_now, true)
		return
	var dispelled: Array = _resolve_dispels(move, target)
	if not dispelled.is_empty():
		_log({"type": EventType.DISPEL, "caster_slot": caster.player_id, "target_slot": target.player_id, "removed": dispelled, "free": true})
	_log_move_result(caster, target, move, BattleManager.execute_move(move, caster, target, buffs_by_name), caster_now, true)


# The hit/miss roll, separate from the crit roll inside execute_move().
# "Shock"-type moves and attacks against stunned targets always hit.
func _accuracy_roll(caster: CombatUnit, target: CombatUnit, move: Ability) -> bool:
	if move.attack_animation_type == "Shock" or target.stun != 0:
		return true
	var miss_chance: float
	var denominator: float = caster.speed_u * move.combat_speed_modifier
	# Every non-Shock move a unit can cast has a speed modifier of at least
	# 0.5, and apply_changes() keeps speed_u at 0 or above, so this branch runs
	# only when the caster's speed debuffs stack to 100% or more, such as two
	# Surprise Shots in battle 502. With the change arrays holding floats, a
	# seeded scan of 300 runs each of battles 502 and 305 reached it 597 times.
	# The original divides here with no guard (conductor:362), so a caster
	# speed of 0 gives it Infinity, which its cap turns into this same 75. If
	# the target's speed is 0 as well, it divides 0 by 0 and the result fails
	# every comparison, so the move always misses, as it does here.
	if denominator <= 0:
		if target.speed_u == 0:
			return false
		miss_chance = 75.0
	else:
		var speed_ratio: float = target.speed_u / denominator
		miss_chance = speed_ratio * (speed_ratio * 3.0 + 3.0)
		if miss_chance > 75.0:
			miss_chance = 75.0
		if miss_chance < 1.0:
			miss_chance = 0.0
	return randi_range(0, 99) > miss_chance


# Ported from the dispel block that runs on a successful strike, before the
# damage/heal resolves. The dispel budget is consumed by every
# polarity-matched candidate, even when the chance/resist rolls fail. Slots
# are taken in buff_slots order, which CombatUnit.apply_changes() keeps the
# same as the original's. apply_buff() takes a removed buff's stun, sswitch,
# heal mods, idot and silenced off the target straight away, like the
# original's applyBuffKrin. This deliberately leaves apply_changes() to
# BattleManager.execute_move(), which calls it after the hit where the conductor
# calls applyChangesKrin (line 103 of its enterFrame handler), so the hit that
# removes a buff still lands with that buff's stat changes.
func _resolve_dispels(move: Ability, target: CombatUnit) -> Array:
	if move.dispel_count <= 0:
		return []
	var remaining: int = move.dispel_count
	var removed: Array[Variant] = []
	for slot_index in target.buff_slots.size():
		var slot = target.buff_slots[slot_index]
		if slot["cd"] <= 0:
			continue
		var buff: Buff = buffs_by_id.get(slot["buff_id"])
		if buff == null or not move.dispel_element_types.has(buff.element_type):
			continue
		if remaining <= 0:
			continue
		if move.dispel_target_polarity != buff.polarity:
			continue
		remaining -= 1
		if randf() <= move.dispel_chance and randf() >= buff.dispel_resist_chance:
			slot["cd"] = 0
			target.apply_buff(buff, -1, null, slot_index, slot["buff_value"])
			removed.append(buff.internal_name)
	return removed


func _end_half_turn() -> void:
	turn_count += 1
	turns_in_phase += 1

	_check_phase_advance()

	if battle and battle.win_date >= 0 and battle.win_date == turn_count:
		win_condition = battle.win_date_condition

	_check_win_lose()
	if is_over():
		_log({"type": EventType.BATTLE_ENDED, "outcome": win_condition, "turns": turn_count})
		return

	turn_time -= 1
	if turn_time == 0:
		_team_select()
	else:
		team_move_now = CombatUnit.Team.TWO if team_move_now == CombatUnit.Team.ONE else CombatUnit.Team.ONE

	_drain_speeches()
	if is_over():
		_log({"type": EventType.BATTLE_ENDED, "outcome": win_condition, "turns": turn_count})


func _check_phase_advance() -> void:
	var entry: Dictionary = _phase_entry(phase)
	if entry.is_empty():
		return
	var watched: CombatUnit = units.get(int(entry.get("player", 0)))
	if watched == null:
		return
	var advance: bool = false
	if watched.life_n / watched.life_u <= float(entry.get("life", 0.0)):
		advance = true
	elif int(entry.get("teamLeft", 0)) > 0 and _team_active_count(watched.team_side) <= int(entry.get("teamLeft", 0)):
		advance = true
	elif int(entry.get("turn", 0)) > 0 and int(entry.get("turn", 0)) <= turns_in_phase:
		advance = true
	if advance:
		phase += 1
		turns_in_phase = 0
		_log({"type": EventType.PHASE_ADVANCED, "phase": phase})


# battle.phases keys are String indices; entry "0" is the "EMPTY" placeholder.
# Tolerates both the cleaned shape (plain Dictionary) and the pre-2026-07-18
# converted shape ({"type": "Object", "members": {...}}) still present in
# older generated .tres files.
func _phase_entry(index: int) -> Dictionary:
	if battle == null or battle.phases.is_empty():
		return {}
	var entry = battle.phases.get(str(index))
	if entry is Dictionary:
		if entry.has("members") and entry["members"] is Dictionary:
			return entry["members"]
		return entry
	return {}


func _team_active_count(team: CombatUnit.Team) -> int:
	var count: int = 0
	for slot in TEAM_SLOTS[team]:
		var unit: CombatUnit = units.get(slot)
		if unit != null and unit.active:
			count += 1
	return count


func _check_win_lose() -> void:
	var win_count: int = 0
	var lose_count: int = 0
	var player: CombatUnit = units.get(PLAYER_SLOT)
	var player_team: CombatUnit.Team = player.team_side as CombatUnit.Team if player else CombatUnit.Team.ONE

	# Tutorial-battle special case: losing your own unit in KBR2 is an
	# immediate loss even though allies remain.
	if (player == null or not player.active) and battle and battle.id == 2:
		lose_count += 1

	if _team_active_count(CombatUnit.Team.ONE) == 0:
		if player_team == CombatUnit.Team.ONE:
			lose_count += 1
		else:
			win_count += 1
	if _team_active_count(CombatUnit.Team.TWO) == 0:
		if player_team == CombatUnit.Team.TWO:
			lose_count += 1
		else:
			win_count += 1

	if win_condition == Outcome.ONGOING:
		if win_count > 0:
			win_condition = Outcome.WIN
		if lose_count > 0:
			win_condition = Outcome.LOSS
		if win_count > 0 and lose_count > 0:
			win_condition = Outcome.DRAW


# TeamSelect(): the faster team (average derived speed of living units) opens
# the round; ties go to team 1 in single player. absolute_start (from the
# battle definition) force-picks the opener - once, unless time_lock holds it.
func _team_select() -> void:
	var averages: Dictionary[CombatUnit.Team, float] = {CombatUnit.Team.ONE: 0.0, CombatUnit.Team.TWO: 0.0}
	for team in [CombatUnit.Team.ONE, CombatUnit.Team.TWO]:
		var total: float = 0.0
		var count: int = 0
		for slot in TEAM_SLOTS[team]:
			var unit: CombatUnit = units.get(slot)
			if unit != null and unit.active:
				total += unit.speed_u
				count += 1
		averages[team] = total / count if count > 0 else 0.0

	if absolute_start != 0:
		averages[absolute_start] = INF
		if battle == null or not battle.time_lock:
			absolute_start = 0

	if averages[CombatUnit.Team.ONE] >= averages[CombatUnit.Team.TWO]:
		team_move = CombatUnit.Team.ONE
	else:
		team_move = CombatUnit.Team.TWO
	turn_time = 2
	team_move_now = team_move

	for team in [CombatUnit.Team.ONE, CombatUnit.Team.TWO]:
		var ordered: Array = _team_slots_in_order(team)
		for rank in ordered.size():
			var unit: CombatUnit = units.get(ordered[rank])
			if unit != null:
				unit.team_adder = rank


# The narrator is the original's playerKrin0, which every battle sets up active
# and named "Information" (frame_201/DoAction.as:113-115). The speech box shows
# the speaker's playerName (frame_217/PlaceObject2_3389_480 enterFrame, line
# 830), so the narrator's lines show under that name.
const NARRATOR_NAME: String = "Information"


# Scripted dialogue: emit every speech matching the current phase/timing, in
# turnTime2 sequence. Narrator lines (player 0) always show, and a line is
# skipped when its speaker is dead or not on the field. A skipped line doesn't
# advance the turnTime2 count, so if lines with the same phase and turnTime
# follow it, the next one never matches, and neither it nor any later line in
# the battle plays. The original does the same, because its conductor only
# advances the count when it shows a line (frame_217/PlaceObject2_3389_480
# enterFrame, lines 813-818 and 852-856).
# After every drain, a just-passed phase entry flagged endGame ends the battle
# with its winOrLose. The conductor makes the same check once the last line of
# a batch is done, or straight away when none plays (lines 862-870), and
# battle_scene.gd plays the queued lines before it acts on the result.
func _drain_speeches() -> void:
	if battle == null or battle.speeches.is_empty():
		return
	var sequence: int = 0
	while speech_cursor < battle.speeches.size():
		var speech: Dictionary = battle.speeches[speech_cursor]
		if int(speech.get("phase", 0)) != phase:
			break
		if int(speech.get("turnTime", 0)) != turns_in_phase:
			break
		if int(speech.get("turnTime2", 0)) != sequence:
			break
		var speaker_slot: int = _speech_speaker_slot(speech.get("player", 0))
		var speech_index: int = speech_cursor
		speech_cursor += 1
		if speaker_slot == 0 or (units.get(speaker_slot) != null and units[speaker_slot].active):
			sequence += 1
			_log({
				"type": EventType.SPEECH,
				"speech_index": speech_index,
				"speaker_slot": speaker_slot,
				"speaker_name": NARRATOR_NAME if speaker_slot == 0 else units[speaker_slot].player_name,
				"say": speech.get("say", ""),
				"time_to_say": speech.get("timeToSay", 0.0),
				"voice_over": speech.get("voiceOver", ""),
			})
	var passed_entry: Dictionary = _phase_entry(phase - 1)
	if not passed_entry.is_empty() and passed_entry.get("endGame", false):
		win_condition = int(passed_entry.get("winOrLose", Outcome.WIN))


# getPNum (frame_42/DoAction_14.as:285-302): a number under 7 is a slot, 0 being
# the narrator, and anything else is a name, matched against slots 1 to 6 in
# order whether that unit is alive or not. With no match getPNum returns NaN,
# and the conductor skips the line because no playerKrinNaN exists to be active
# (frame_217/PlaceObject2_3389_480 enterFrame, line 815). This returns -1 where
# getPNum returns NaN, which includes a number of 7 or more, because getPNum
# looks one up as a name and no unit is named after a number.
func _speech_speaker_slot(speaker) -> int:
	if speaker is float or speaker is int:
		var slot: int = int(speaker)
		return slot if slot < 7 else -1
	for slot in range(1, 7):
		var unit: CombatUnit = units.get(slot)
		if unit != null and unit.player_name == str(speaker):
			return slot
	return -1


# Space in the original ends the line on screen and sets hardSkip
# (frame_217/PlaceObject2_3367_634 onClipEvent(keyDown), lines 2-9). While it
# holds, the conductor skips the next line of the conversation without counting
# it (frame_217/PlaceObject2_3389_480 enterFrame, lines 815 and 852-856). If the
# conversation goes on past that line, the line after it never matches, and
# neither it nor any later line in the battle plays. A cut on the last line of a
# conversation leaves nothing to skip. battle_scene.gd calls this with the line
# it cut, after _drain_speeches has already queued the rest of the
# conversation, so this puts speech_cursor where the conductor's speechOn ends
# up.
func hard_skip(speech_index: int) -> void:
	speech_cursor = speech_index + 1
	if speech_cursor >= battle.speeches.size():
		return
	var next: Dictionary = battle.speeches[speech_cursor]
	if int(next.get("phase", 0)) != phase or int(next.get("turnTime", 0)) != turns_in_phase:
		return
	if int(next.get("turnTime2", 0)) != int(battle.speeches[speech_index].get("turnTime2", 0)) + 1:
		return
	speech_cursor += 1


func _log_move_result(caster: CombatUnit, target: CombatUnit, move: Ability, result: MoveResult, caster_after_dispatch: UnitSnapshot, free: bool = false) -> void:
	var entry: Dictionary[Variant, Variant] = {
		"type": EventType.MOVE,
		"caster_slot": caster.player_id,
		"target_slot": target.player_id,
		"move_id": move.id,
		"move_name": move.display_name,
		"caster_after_dispatch": caster_after_dispatch,
		"result": result,
		"free": free,
	}
	_log(entry)
	if result.killed:
		_log({"type": EventType.DEATH, "slot": target.player_id, "cause": DeathCause.MOVE})


func _log(entry: Dictionary) -> void:
	entry["turn"] = turn_count
	entry["acting_team"] = team_move_now
	events.append(entry)
