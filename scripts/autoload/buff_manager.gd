# buff_manager.gd
extends Node2D

class_name BuffManager

const BUFFS_FILE: String = "res://resources/buffs.tres"

var buffs_by_id: Dictionary = {}
var buffs_by_internal_name: Dictionary = {}

func _ready():
	name = "BuffManager"
	load_data()

func load_data() -> void:
	print("Loading all buff data")
	var table: BuffTable = load(BUFFS_FILE)
	for buff: Buff in table.buffs:
		buffs_by_id[buff.id] = buff
		buffs_by_internal_name[buff.internal_name] = buff

func get_buff(id: int) -> Buff:
	return buffs_by_id.get(id)

# Moves reference buffs by internal_name (e.g. "AUTOREGEN"), not numeric id -
# see Ability.status_effect_id.
func get_buff_by_name(internal_name: String) -> Buff:
	return buffs_by_internal_name.get(internal_name)
