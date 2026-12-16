# unit_manager.gd
extends Node2D

class_name UnitManager

const UNITS_DIR: String = "res://resources/units/"

var units: Array[Character] = []
# Unit template id -> Character (what BattleSetup.build_units consumes).
var units_by_id: Dictionary = {}

func _ready():
	name = "UnitManager"
	load_data()

func load_data() -> void:
	print("Loading all units data")
	for file_name: String in ResourceLoader.list_directory(UNITS_DIR):
		var unit: Character = load(UNITS_DIR + file_name) as Character
		if unit != null:
			units.append(unit)
			units_by_id[unit.id] = unit

func get_unit(id: int) -> Character:
	return units_by_id.get(id)
