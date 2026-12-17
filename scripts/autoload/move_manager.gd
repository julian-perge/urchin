# move_manager.gd
extends Node2D

class_name MoveManager

const MOVES_FILE: String = "res://resources/moves.tres"

var moves_by_id: Dictionary = {}

func _ready():
	name = "MoveManager"
	load_data()

func load_data() -> void:
	print("Loading all move data")
	var table: MoveTable = load(MOVES_FILE)
	for ability: Ability in table.moves:
		moves_by_id[ability.id] = ability

func get_move(id: int) -> Ability:
	return moves_by_id.get(id)
