# item_manager.gd
extends Node2D

class_name ItemManager

const ITEMS_DIR: String = "res://resources/items/"

var items: Array[GameItem] = []
var items_by_id: Dictionary = {}

func _ready():
	name = "ItemManager"
	load_data()

func load_data() -> void:
	print("Loading all item data")
	for file_name: String in ResourceLoader.list_directory(ITEMS_DIR):
		var item: GameItem = load(ITEMS_DIR + file_name) as GameItem
		if item != null:
			items.append(item)
			items_by_id[item.id] = item

func get_item(id: int) -> GameItem:
	return items_by_id.get(id)
