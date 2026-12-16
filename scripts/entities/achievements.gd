# achievements.gd
# The 10 achievements, ported from the full SWF script export (2026-07-18):
# definitions from frame1/sonny2_achievements.txt, the grant table from the
# victory screen (DefineSprite_3142/frame_9/DoAction_2.as), awardAch +
# SharedObject persistence from frame_46, checkIfAllStar from frame_42.
#
# Achievements are GLOBAL across saves (the original used a separate
# SharedObject; here a ConfigFile at user://achievements.cfg).
#
# Battle counters (the original's AchVal1-4) come from a finished
# BattleRunner via collect_battle_counters() - damage dealt by the player,
# whether/how many companions fought, and the half-turn count.
class_name Achievements
extends RefCounted

const SAVE_PATH: String = "user://achievements.cfg"
const ACHIEVEMENT_COUNT: int = 10

const NAMES: Array[Variant] = [
	"The Tape", "Black Magic", "Pacifist", "Predator", "Legend",
	"All Star", "Jail Break", "Doomsday", "Old Ghosts", "Over the Ashes",
]
const DESCRIPTIONS: Array[Variant] = [
	"Retrieve the tape from Felicity.",
	"Defeat Clemons for the first time, without using any team mates. This can only be done on Challenging or Heroic difficulty.",
	"Defeat the Hydra for the first time, without dealing more than 2000 damage throughout the whole fight. This can only be done on Challenging or Heroic difficulty.",
	"Defeat Captain Hunt without using any training fights, and without repeating any defeated bosses. This can only be done on Heroic difficulty.",
	"Defeat the Mayor without using any training fights, and without repeating any defeated bosses. This can only be done on Heroic difficulty.",
	"Defeat the Mayor on Heroic difficulty with all three classes",
	"Defeat Metal Warden using only one team member.",
	"Defeat the Time Bomb in less than 40 turns.",
	"Defeat Nostalgia without using any team members.",
	"Defeat the Corruptor in Zone 7.",
]


# The victory-screen grant table. counters: {player_damage_dealt (AchVal1),
# had_teammates (AchVal2), teammate_count (AchVal3), turns (AchVal4)}.
# Returns the achievement ids earned by this victory (unfiltered - the
# caller unlocks them; already-unlocked ids are ignored by unlock()).
static func check_battle_victory(save: PlayerSave, battle_id: int, was_story_progress: bool, counters: Dictionary) -> Array:
	var earned: Array[Variant] = []
	if was_story_progress:
		if battle_id == 109:
			earned.append(0)  # The Tape
		if save.difficulty > CombatUnit.Difficulty.EASY:
			if battle_id == 308 and not counters.get("had_teammates", false):
				earned.append(1)  # Black Magic
			if battle_id == 408 and counters.get("player_damage_dealt", 0.0) < 2000:
				earned.append(2)  # Pacifist
		if save.difficulty == CombatUnit.Difficulty.HARD and not save.used_training:
			if battle_id == 212:
				earned.append(3)  # Predator
			if battle_id == 513:
				earned.append(4)  # Legend
	if battle_id == 600 and int(counters.get("teammate_count", 0)) == 1:
		earned.append(6)  # Jail Break
	if battle_id == 601 and int(counters.get("turns", 999)) <= 40:
		earned.append(7)  # Doomsday
	if battle_id == 602 and not counters.get("had_teammates", false):
		earned.append(8)  # Old Ghosts
	if battle_id == 703:
		earned.append(9)  # Over the Ashes
	return earned


# checkIfAllStar(): a Heroic-difficulty clear (zone 5 boss beaten -
# questProgress[5] > 13) on each of the 3 classes, scanned across every save
# (pass all slot saves plus the live one).
static func check_all_star(saves: Array) -> bool:
	var classes_cleared: Dictionary[PlayerSave.PlayerClass, bool] = {}
	for save in saves:
		if save == null:
			continue
		if save.difficulty == CombatUnit.Difficulty.HARD and _quest_progress(save, 5) > 13:
			classes_cleared[save.player_class] = true
	return classes_cleared.size() >= 3


# Derives the original AchVal1 to AchVal4 from a finished battle: the total
# damage the PLAYER dealt (move events from slot 1), whether any companion
# fought and how many did (the companions in slots 3 and 5, never a guest), and
# the half-turn count.
static func collect_battle_counters(runner: BattleRunner, units: Dictionary) -> Dictionary:
	var player_damage: float = 0.0
	for event in runner.events:
		if event.get("type") != BattleRunner.EventType.MOVE or int(event.get("caster_slot", 0)) != BattleRunner.PLAYER_SLOT:
			continue
		var result: MoveResult = event["result"]
		# The original adds to AchVal1 only on its branch where damage got past
		# the shield and harmed the target, and it adds what got past
		# (frame_42/DoAction_8.as:79-93). Damage that healed under sswitch and a
		# hit the shield took whole both add nothing.
		if result.kind == MoveResult.Kind.DAMAGE and result.direction == MoveResult.Direction.HARM:
			player_damage += result.amount
	var teammate_count: int = 0
	for slot in [3, 5]:
		var unit: CombatUnit = units.get(slot)
		if unit != null and unit.origin == CombatUnit.Origin.COMPANION:
			teammate_count += 1
	return {
		"player_damage_dealt": player_damage,
		"had_teammates": teammate_count > 0,
		"teammate_count": teammate_count,
		"turns": runner.turn_count,
	}


# --- Global persistence (the original's achSlot SharedObject) ---

static func load_unlocked(path: String = SAVE_PATH) -> Array:
	var unlocked: Array[Variant] = []
	unlocked.resize(ACHIEVEMENT_COUNT)
	unlocked.fill(false)
	var config: ConfigFile = _read(path)
	for i in ACHIEVEMENT_COUNT:
		unlocked[i] = config.get_value("achievements", str(i), false)
	return unlocked


# Unlocks an achievement; returns true only when it was NEWLY unlocked (the
# original plays the "New Achievement!" banner on that).
static func unlock(achievement_id: int, path: String = SAVE_PATH, move: Callable = DirAccess.rename_absolute) -> bool:
	if achievement_id < 0 or achievement_id >= ACHIEVEMENT_COUNT:
		return false
	var config: ConfigFile = _read(path)
	if config.get_value("achievements", str(achievement_id), false):
		return false
	config.set_value("achievements", str(achievement_id), true)
	var new_path: String = _beside(path, "new")
	if config.save(new_path) != OK or not _holds(new_path, config):
		return false
	var old_copy: String = "damaged" if _load_whole(path) == null else "bak"
	return SafeFile.replace(path, new_path, _beside(path, old_copy), move)


static func backup_path(path: String) -> String:
	return _beside(path, "bak")


static func _read(path: String) -> ConfigFile:
	var config: ConfigFile = _load_whole(path)
	if config == null:
		config = _load_whole(backup_path(path))
	return config if config != null else ConfigFile.new()


static func _load_whole(path: String) -> ConfigFile:
	var config := ConfigFile.new()
	return config if config.load(path) == OK else null


static func _holds(path: String, config: ConfigFile) -> bool:
	var written: ConfigFile = _load_whole(path)
	return written != null and written.encode_to_text() == config.encode_to_text()


static func _beside(path: String, kind: String) -> String:
	return "%s.%s.%s" % [path.get_basename(), kind, path.get_extension()]


static func _quest_progress(save: PlayerSave, zone: int) -> int:
	if zone < 0 or zone >= save.quest_progress.size():
		return 0
	var value = save.quest_progress[zone]
	return int(value) if value is int or value is float else 0
