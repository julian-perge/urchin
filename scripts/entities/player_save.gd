# player_save.gd
# Single-player save data. Field set is scoped down from the original AS3
# saveArray1/saveArray2 (frame42/sonny2_savingdata_pvpcode.txt, cross-checked
# against resources/example_save_file.json) - dropped everything that only
# exists for the arena/friend-battle system (friendArray, friendArrayX,
# ClassStats, LevelStats, PerSets0-5, DefSets0-5, StatSets0-5, ExpSets,
# skillAdderMatrixOld), since PvP/arena is out of scope for this
# project. agMode (the companion aggression stance) is kept as ag_mode
# below even though nothing reads it, the same as in the original.
# (buffAdderMatrix was originally on the dropped list by mistake - it's the
# passive-talent store, required in single player. Re-added 2026-07-18 with
# the talent system, see talent_tree.gd.)
class_name PlayerSave
extends Resource

enum PlayerClass { BIOLOGICAL, PSYCHOLOGICAL, HYDRAULIC }
const CLASS_NAMES: Array[String] = ["Biological", "Psychological", "Hydraulic"]
# The class-select blurbs, verbatim from the original's KrinLang.ENGLISH
# CLASSDESCRIPT (frame_1/DoAction.as), indexed to match CLASS_NAMES above.
# The original's fourth entry is the ArmorGames upsell it shows in place of
# the Hydraulic text when gameLimited is set (DefineButton2_2736 on(rollOver)
# lines 4-12), which does not apply here.
const CLASS_DESCRIPTIONS: Array[String] = [
	"Wild and animalistic, the Biological line harnesses its power from strength and speed. You have the choice of ripping your prey apart with advanced physical combat, or melting them down with your toxic arsenal of poisons. This is probably the most straightforward class to play. Recommended for beginners.",
	"If insanity were a weapon, then this would be its form. The Psychological line is heavily based on directly attacking the enemy's mind. The abilities you have available are often quite situational, but some of the most powerful. You may betray or even sacrifice your friends if you let the darkness consume you.",
	"Strong and stable, the Hydraulic line derives its power from its mastery of water. You can use it to bolster your physical strength, or channel it against the enemy to bring about their icy doom. Wielding such powers allows you greater control over the battle, as well as powerful survival and team support options.",
]

const BACKPACK_CELLS: int = 36

# Sonny's gear and stat allocation before frame_180 runs ("before_story") and
# from frame_180 on ("story"). uv run convert_starting_state reads them out of
# frame_42/DoAction_17.as:50-51 and frame_180/DoAction.as:7-8.
const STARTING_STATE_FILE: String = "res://dev/converted_json/starting_state.json"

@export var name_user: String = "Sonny"
@export var euro: float = 0.0
@export var player_class: int = 0
@export var level: int = 1  # cap 30
@export var experience: float = 0.0  # 0-100 percentage bar; 100 -> level up (see Leveling)
@export var skill_points: int = 0
@export var stat_points: int = 0
@export var point_residue: float = 0.0  # fractional leftover from stat-point rounding, see Leveling.points_for_level_up()

# Allocated stat points (AS3 StatSets0): [life, strength, magic, speed,
# focus] - see Leveling.Stat. Base stats below are CACHED derived values
# (allocation + class level curve), recomputed by Leveling.compute_stats();
# the original persists both the same way (StatSets0 + STRENGTH/... in the
# save arrays).
@export var stat_allocated: Array = []
@export var strength: float = 0.0
@export var magic: float = 0.0
@export var speed: float = 0.0
@export var focus: float = 0.0
@export var life: float = 0.0
# Element -> allocated piercing/defense points (AS3 PerSets0/DefSets0).
# Derived battle values are allocation + 100 + 15 * level
# (CombatUnit.from_player_save). Raised by gear, not level-up points.
@export var per: Dictionary[CombatUnit.Element, float] = {}
@export var def: Dictionary[CombatUnit.Element, float] = {}

# Respec daily counter (AS3 respecSet/lastDay2). The original resets it to 5
# on a new day and counts it down, but never refuses a respec when it runs out
# (DefineButton2_3179 on(release) lines 6-14). Leveling.respec does the same,
# so the count drops below zero from the sixth respec in a day, and it is
# only ever saved and loaded.
@export var respec_set: int = 5
@export var last_respec_day: String = ""

# Current zone (Krin.sectionIn, 1-based) and story progress per zone
# (Krin.questProgress; slot 0 holds the original's "EMPTY" placeholder).
# Managed by ZoneProgression. progress_level_on is persisted for save
# compatibility (frame41 seeds it to 2). The original reads it in two places:
# the boss music check plays the boss track when it is 24, 30 or 36
# (frame_42/DoAction.as:59-70), and the legacy story button
# DefineButton2_3181 picks its battle from it (on(press) lines 5-16). Nothing
# in the port reads it.
@export var section_in: int = 1
@export var progress_level_on: int = 2
@export var quest_progress: Array = []

# Story companion state - managed by Party (scripts/entities/party.gd):
# roster slots (AS3 friendArray, value = party id or -1), the two deployed
# party ids (friendArrayX), and per-member level/XP-bar (LevelStats/ExpSets;
# index 0 is the player's slot, unused - the player's own fields above are
# authoritative).
@export var party_roster: Array = []
@export var party_deployed: Array = []
@export var party_levels: Array = []
@export var party_exp: Array = []
# Each Companion's 7 equipped item ids by party id (AS3 equipArray1-5), managed
# by Party. Entry 0 is empty, because the player's gear is in equip_array. Only
# the ids are saved: a Companion's stats are worked out from the seeds and the
# gear when they are needed (Party.companion_wearer).
@export var party_equip: Array = []
# The original's Krin.agMode holds one companion aggression stance per party
# id. It seeds every entry to 2, Tactical (frame_42/DoAction_17.as:42), and
# carries it through save and load, but nothing else reads it, since each
# companion starts every battle on Tactical (see Party). The port keeps it in
# the save the same way and never reads it either.
@export var ag_mode: Array = [2, 2, 2, 2, 2, 2]

@export var item_array: Array = []  # 37-slot inventory, item ids
@export var equip_array: Array = []  # 7-slot equipped item ids

# Talent state - all managed by TalentTree (scripts/entities/talent_tree.gd):
# rank per node / granted move id per active node / granted passive buff
# internal_name per passive node / 8-slot equipped action bar / known-move
# pool / per-move equip limits (unused - recompute from Ability
# hotbar_slot_limit instead; the original persisted it but real save dumps
# show it empty).
@export var talent_main_array: Array = []
@export var skill_adder_matrix: Array = []
@export var buff_adder_matrix: Array = []
@export var move_matrix: Array = []
@export var move_matrix2: Array = []
@export var move_matrix2_limit: Array = []

@export var used_training: bool = false
@export var difficulty: int = 1  # CombatUnit.Difficulty
@export var sound: bool = true
@export var graphics: bool = true
@export var qual: String = "HIGH"
# Krin.autoSaver. The new-game settings and the Options Window set it, and a
# victory's Proceed saves the game when it is on.
@export var autosave: bool = true

func first_free_cell() -> int:
	return item_array.slice(0, BACKPACK_CELLS).find(0)


func move_hidden_item_into_the_backpack() -> void:
	for cell: int in range(BACKPACK_CELLS, item_array.size()):
		var free_cell: int = first_free_cell()
		if free_cell == -1:
			return
		item_array[free_cell] = item_array[cell]
		item_array[cell] = 0


static func new_game(player_name: String, new_player_class: PlayerClass = PlayerClass.BIOLOGICAL) -> PlayerSave:
	var save: PlayerSave = PlayerSave.new()
	save.name_user = player_name
	save.player_class = new_player_class
	save.skill_points = TalentTree.STARTING_SKILL_POINTS
	save.item_array = []
	for i in 37:
		save.item_array.append(0)
	save.equip_array = [0, 0, 0, 0, 0, 0, 0]
	for element in CombatUnit.ELEMENT_ORDER.size():
		save.per[element] = 0.0
		save.def[element] = 0.0
	save.section_in = 1
	save.quest_progress = ["EMPTY"]
	for i in 13:
		save.quest_progress.append(0)
	TalentTree.initialize_save(save)
	# The class-select buttons (DefineButton2_2735 and siblings) also put the
	# two starting moves ON the action bar - a fresh character must be able
	# to fight, not just Pass.
	var starting_moves: Array = TalentTree.STARTING_MOVES.get(save.player_class, [])
	for i in starting_moves.size():
		save.move_matrix[i] = starting_moves[i]
	Party.initialize_save(save)
	# The class buttons spread the 19 level-1 stat points by class ratio
	# (assignPointsStart), but frame_180/DoAction.as:7-8 then overwrites
	# StatSets0 with the starting gear's bonuses before battle 100. So the
	# spread is dropped here and only its rounding residue is kept, and
	# GameData.new_game then calls start_story, which puts on that gear and its
	# bonuses. Only the Tutorial fights with the spread, through enter_tutorial.
	save.stat_allocated = [0, 0, 0, 0, 0]
	Leveling.assign_points_start(save)
	save.stat_allocated = [0, 0, 0, 0, 0]
	Leveling.compute_stats(save)
	return save


# Puts Sonny in the state the Tutorial route fights battle 2 in, because that
# route reaches battle 2 (frame_165/DoAction.as) before frame_180 runs.
# frame_42/DoAction_17.as:50-51 sets the gear without the White T-Shirt and
# StatSets0 to the four items' bonuses, and the class button then adds the
# level 1 spread (assignPointsStart). assign_points_start sets point_residue
# again before it spreads, so the residue stays what new_game left.
func enter_tutorial() -> void:
	var state: Dictionary = starting_state("before_story")
	equip_array = state["equip"]
	stat_allocated = state["stat_allocation"]
	Leveling.assign_points_start(self)


# Puts Sonny in the state frame_180/DoAction.as:7-8 sets before battle 100 on
# every route from class select: the full starting gear, and StatSets0 reset to
# that gear's bonuses. None of the four items has piercing or defense, and the
# original does not touch PerSets0 or DefSets0 here.
func start_story() -> void:
	var state: Dictionary = starting_state("story")
	equip_array = state["equip"]
	stat_allocated = state["stat_allocation"]
	Leveling.compute_stats(self)


# The "before_story" or "story" entry of starting_state.json, with new arrays
# of ints each call, so the caller can change them. JSON reads every number as a
# float, and the equip and allocation arrays hold ints everywhere else.
static func starting_state(point: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(STARTING_STATE_FILE))
	assert(parsed is Dictionary and parsed.has(point), "could not read %s from %s" % [point, STARTING_STATE_FILE])
	var state: Dictionary = parsed[point]
	return {
		"equip": state["equip"].map(func(value): return int(value)),
		"stat_allocation": state["stat_allocation"].map(func(value): return int(value)),
	}
