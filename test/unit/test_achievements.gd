# Unit tests for Achievements - grant table from the victory screen
# (DefineSprite_3142/frame_9/DoAction_2.as), all-star scan, persistence.
extends GutTest

const TEST_SAVE_PATH = "user://test_achievements.cfg"
const NEW_PATH = "user://test_achievements.new.cfg"
const BACKUP_PATH = "user://test_achievements.bak.cfg"
const DAMAGED_PATH = "user://test_achievements.damaged.cfg"
const DAMAGED_TEXT = "[achievements]\n\n0=tr"

var save: PlayerSave


func before_each():
	save = PlayerSave.new_game("Test", 0)
	_remove_the_files()


func after_all():
	_remove_the_files()


func _remove_the_files() -> void:
	for path: String in [TEST_SAVE_PATH, NEW_PATH, BACKUP_PATH, DAMAGED_PATH]:
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			DirAccess.remove_absolute(path)


func _counters(damage: float = 0.0, teammates: int = 0, turns: int = 10) -> Dictionary:
	return {
		"player_damage_dealt": damage,
		"had_teammates": teammates > 0,
		"teammate_count": teammates,
		"turns": turns,
	}


func _damage(amount: float, direction: MoveResult.Direction) -> MoveResult:
	var result := MoveResult.new()
	result.kind = MoveResult.Kind.DAMAGE
	result.direction = direction
	result.amount = amount
	return result


func _player_move(result: MoveResult) -> Dictionary:
	return {"type": BattleRunner.EventType.MOVE, "caster_slot": 1, "target_slot": 2, "result": result}


# The original adds to AchVal1 only in its Full Damage branch, and there only
# when the target has no sswitch buff (frame_42/DoAction_8.as:82-93). So damage
# that healed under sswitch is left out, and so is a heal that hurt.
func test_damage_that_healed_under_sswitch_is_not_damage_dealt():
	var heal_that_hurt := MoveResult.new()
	heal_that_hurt.kind = MoveResult.Kind.HEAL
	heal_that_hurt.direction = MoveResult.Direction.HARM
	heal_that_hurt.amount = 5.0
	var runner := BattleRunner.new()
	runner.events = [
		_player_move(_damage(10.0, MoveResult.Direction.HARM)),
		_player_move(_damage(7.0, MoveResult.Direction.HEAL)),
		_player_move(heal_that_hurt),
	]
	var counters: Dictionary = Achievements.collect_battle_counters(runner, {})
	assert_eq(counters["player_damage_dealt"], 10.0, "only the hit that harmed counts")


# The original takes the shield off the damage before it adds the damage to
# AchVal1 (frame_42/DoAction_8.as:79-93), and the branch where the shield takes
# the whole hit adds nothing (lines 70-76).
func test_only_damage_that_got_past_a_shield_is_damage_dealt():
	var blocked: MoveResult = _damage(0.0, MoveResult.Direction.HARM)
	blocked.shield_took_all = true
	var runner := BattleRunner.new()
	runner.events = [
		_player_move(_damage(10.0, MoveResult.Direction.HARM)),
		_player_move(blocked),
	]
	var counters: Dictionary = Achievements.collect_battle_counters(runner, {})
	assert_eq(counters["player_damage_dealt"], 10.0, "what the shields took is left out")


# The original counts a teammate in AchVal2 and AchVal3 only when
# krinAddNewUnit spawns a companion (frame_42/DoAction_14.as:190-191). A guest
# in the same slots is not a companion, so it adds nothing.
func test_a_guest_in_a_teammate_slot_is_not_a_teammate():
	var companion := CombatUnit.new()
	companion.origin = CombatUnit.Origin.COMPANION
	var guest := CombatUnit.new()
	guest.origin = CombatUnit.Origin.GUEST
	var counters: Dictionary = Achievements.collect_battle_counters(BattleRunner.new(), {3: companion, 5: guest})
	assert_eq(counters["teammate_count"], 1, "only the companion counts")
	assert_true(counters["had_teammates"])
	counters = Achievements.collect_battle_counters(BattleRunner.new(), {3: guest, 5: guest})
	assert_eq(counters["teammate_count"], 0)
	assert_false(counters["had_teammates"], "a battle with only guests has no teammates")


func test_the_tape():
	assert_has(Achievements.check_battle_victory(save, 109, true, _counters()), 0)
	assert_eq(Achievements.check_battle_victory(save, 109, false, _counters()), [], "repeat boss win does not count")


func test_difficulty_gated_achievements():
	save.difficulty = 0
	assert_eq(Achievements.check_battle_victory(save, 308, true, _counters()), [], "Black Magic needs Challenging+")
	save.difficulty = 1
	assert_has(Achievements.check_battle_victory(save, 308, true, _counters(0, 0)), 1)
	assert_eq(Achievements.check_battle_victory(save, 308, true, _counters(0, 2)), [], "no teammates allowed")
	assert_has(Achievements.check_battle_victory(save, 408, true, _counters(1999)), 2)
	assert_eq(Achievements.check_battle_victory(save, 408, true, _counters(2000)), [], "Pacifist damage cap")


func test_heroic_no_training_achievements():
	save.difficulty = 2
	save.used_training = false
	assert_has(Achievements.check_battle_victory(save, 212, true, _counters()), 3)
	assert_has(Achievements.check_battle_victory(save, 513, true, _counters()), 4)
	save.used_training = true
	assert_eq(Achievements.check_battle_victory(save, 212, true, _counters()), [], "training use disqualifies")


func test_zone_6_and_7_achievements():
	assert_has(Achievements.check_battle_victory(save, 600, false, _counters(0, 1)), 6)
	assert_eq(Achievements.check_battle_victory(save, 600, false, _counters(0, 2)), [], "Jail Break wants exactly one teammate")
	assert_has(Achievements.check_battle_victory(save, 601, false, _counters(0, 0, 40)), 7)
	assert_eq(Achievements.check_battle_victory(save, 601, false, _counters(0, 0, 41)), [], "Doomsday turn limit")
	assert_has(Achievements.check_battle_victory(save, 602, false, _counters(0, 0)), 8)
	assert_has(Achievements.check_battle_victory(save, 703, false, _counters()), 9)


func test_all_star():
	var saves = []
	for player_class in 3:
		var clear = PlayerSave.new_game("Class%d" % player_class, player_class)
		clear.difficulty = 2
		clear.quest_progress[5] = 14
		saves.append(clear)
	assert_true(Achievements.check_all_star(saves))
	saves[2].difficulty = 1
	assert_false(Achievements.check_all_star(saves), "all three must be Heroic clears")
	saves[2].difficulty = 2
	saves[2].quest_progress[5] = 13
	assert_false(Achievements.check_all_star(saves), "zone 5 boss must be beaten (progress past 13)")


func test_persistence():
	assert_eq(Achievements.load_unlocked(TEST_SAVE_PATH), [false, false, false, false, false, false, false, false, false, false])
	assert_true(Achievements.unlock(0, TEST_SAVE_PATH), "first unlock is new")
	assert_false(Achievements.unlock(0, TEST_SAVE_PATH), "second unlock is not")
	var unlocked = Achievements.load_unlocked(TEST_SAVE_PATH)
	assert_true(unlocked[0])
	assert_false(unlocked[1])
	assert_false(Achievements.unlock(99, TEST_SAVE_PATH), "out of range rejected")


func _unlocked_ids() -> Array:
	var unlocked: Array = Achievements.load_unlocked(TEST_SAVE_PATH)
	return range(unlocked.size()).filter(func(id): return unlocked[id])


func _expect_parse_errors() -> void:
	for error in get_errors():
		if error.contains_text("ConfigFile parse error"):
			error.handled = true


func _damage_the_file(path: String = TEST_SAVE_PATH) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(DAMAGED_TEXT)
	file.close()


func test_a_write_that_fails_unlocks_nothing_and_keeps_the_old_achievements():
	assert_true(Achievements.unlock(0, TEST_SAVE_PATH))
	DirAccess.make_dir_absolute(NEW_PATH)
	assert_false(Achievements.unlock(4, TEST_SAVE_PATH))
	assert_eq(_unlocked_ids(), [0])


func test_a_cut_off_file_does_not_count_as_the_achievements():
	assert_true(Achievements.unlock(0, TEST_SAVE_PATH))
	assert_true(Achievements.unlock(4, TEST_SAVE_PATH))
	var config := ConfigFile.new()
	assert_eq(config.load(TEST_SAVE_PATH), OK)
	assert_true(Achievements._holds(TEST_SAVE_PATH, config))
	var file := FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	file.store_string("[achievements]\n\n0=true\n")
	file.close()
	assert_false(Achievements._holds(TEST_SAVE_PATH, config))


func test_a_move_that_fails_after_it_deleted_the_file_puts_the_old_one_back():
	assert_true(Achievements.unlock(0, TEST_SAVE_PATH))
	var delete_then_fail: Callable = func(_from: String, to: String) -> Error:
		DirAccess.remove_absolute(to)
		return FAILED
	assert_false(Achievements.unlock(4, TEST_SAVE_PATH, delete_then_fail))
	assert_eq(_unlocked_ids(), [0])


func test_a_damaged_file_goes_on_from_the_backup():
	assert_true(Achievements.unlock(0, TEST_SAVE_PATH))
	assert_true(Achievements.unlock(4, TEST_SAVE_PATH))
	_damage_the_file()
	assert_eq(_unlocked_ids(), [0], "the backup holds what was there before the last unlock")
	assert_true(Achievements.unlock(5, TEST_SAVE_PATH))
	assert_eq(_unlocked_ids(), [0, 5])
	assert_eq(FileAccess.get_file_as_string(DAMAGED_PATH), DAMAGED_TEXT)
	_expect_parse_errors()


func test_a_damaged_file_without_a_backup_is_kept_aside():
	_damage_the_file()
	assert_true(Achievements.unlock(5, TEST_SAVE_PATH))
	assert_eq(_unlocked_ids(), [5])
	assert_eq(FileAccess.get_file_as_string(DAMAGED_PATH), DAMAGED_TEXT)
	_expect_parse_errors()


func test_a_missing_file_goes_on_from_the_backup():
	assert_true(Achievements.unlock(0, TEST_SAVE_PATH))
	assert_true(Achievements.unlock(4, TEST_SAVE_PATH))
	DirAccess.remove_absolute(TEST_SAVE_PATH)
	assert_eq(_unlocked_ids(), [0], "the backup holds what was there before the last unlock")
	assert_true(Achievements.unlock(5, TEST_SAVE_PATH))
	assert_file_exists(TEST_SAVE_PATH)
	assert_eq(_unlocked_ids(), [0, 5])


func test_a_missing_file_with_a_damaged_backup_starts_over():
	_damage_the_file(BACKUP_PATH)
	assert_eq(_unlocked_ids(), [])
	assert_true(Achievements.unlock(5, TEST_SAVE_PATH))
	assert_eq(_unlocked_ids(), [5])
	_expect_parse_errors()


func test_deleting_the_file_and_its_backup_starts_over():
	assert_true(Achievements.unlock(0, TEST_SAVE_PATH))
	assert_true(Achievements.unlock(4, TEST_SAVE_PATH))
	DirAccess.remove_absolute(TEST_SAVE_PATH)
	DirAccess.remove_absolute(BACKUP_PATH)
	assert_eq(_unlocked_ids(), [])
