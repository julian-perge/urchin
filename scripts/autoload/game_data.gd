# game_data.gd
# Save/load and player-economy state. Was previously a class_name-only, fully
# stubbed set of static functions (worked without an autoload registration,
# but couldn't hold real state or emit signals). Now a real autoload with
# instance state, since save data is inherently stateful and UI needs to react
# to gold/inventory changes.
#
# Save format: PlayerSave Resource (scripts/entities/player_save.gd), saved as
# a .tres per slot under user://saves/ - the natural Godot equivalent of the
# original's Flash SharedObject (.sol) local-storage slots. Not compatible
# with real original save files (resources/example_save_file*.json) and not
# meant to be - this is a fresh save format for the Godot rewrite.
extends Node

# No class_name here on purpose - this is registered as the "GameData"
# autoload (project.godot), and a class_name of the same name would collide
# with it ("Class X hides an autoload singleton"). Matches the existing
# zone_manager.gd/store_manager.gd pattern: no class_name, called by the
# autoload name directly.

# user:// resolves to a per-OS app-data dir named after config/name in project.godot ("urchin")
# macOS: ~/Library/Application Support/Godot/app_userdata/urchin/saves/
# Windows: %APPDATA%\Godot\app_userdata\urchin\saves\
# Linux: ~/.local/share/godot/app_userdata/urchin/saves/
# Delete a slotN.tres there to wipe that save,
# or copy it out to back one up.
const SAVE_DIR: String = "user://saves/"
const NUM_SLOTS: int = 4

signal save_loaded(slot: int)
signal gold_changed(new_amount: float)
signal inventory_changed

var current_slot: int = -1
var current_save: PlayerSave = null
# The party member whose gear the menus change, Krin.MenuPlayerSelect in the
# original: 0 for the player, or a Companion's party id. A click on a party
# face in the Inventory sets it. The Inventory and the Store put it back to
# the player when they open, as the original does
# (DefineSprite_3142/frame_25/DoAction.as:7 and
# DefineSprite_3142/frame_16/DoAction.as:60).
var menu_party_id: int = Party.PLAYER_PARTY_ID
# Tests point this at a folder of their own so they can write a slot without
# touching the player's real saves.
var save_dir: String = SAVE_DIR

func _ready():
	name = "GameData"
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)

func _slot_path(slot: int) -> String:
	return save_dir + "slot%d.tres" % slot

func has_save(slot: int) -> bool:
	return FileAccess.file_exists(_slot_path(slot))

# A new game starts in the state that battle 100 needs. The Tutorial route
# changes it with PlayerSave.enter_tutorial before battle 2.
func new_game(slot: int, player_name: String, player_class: PlayerSave.PlayerClass = PlayerSave.PlayerClass.BIOLOGICAL) -> void:
	current_slot = slot
	current_save = PlayerSave.new_game(player_name, player_class)
	menu_party_id = Party.PLAYER_PARTY_ID
	current_save.start_story()

func load_game(slot: int) -> bool:
	if not has_save(slot):
		return false
	# CACHE_MODE_IGNORE reads the file every time. The default mode hands back
	# the PlayerSave already in memory whenever this slot was loaded before, so a
	# Re-Load after a game over would keep everything done since the last save.
	var save: Resource = ResourceLoader.load(_slot_path(slot), "", ResourceLoader.CACHE_MODE_IGNORE)
	if not (save is PlayerSave):
		push_warning("load_game: slot %d did not contain a PlayerSave" % slot)
		return false
	# Saves created before the action bar was seeded at new game can't fight
	# (Pass only) - put the class starting moves back on an all-empty bar.
	if not save.move_matrix.any(func(move_id): return int(move_id) != 0):
		var starting_moves: Array = TalentTree.STARTING_MOVES.get(save.player_class, [])
		for i in starting_moves.size():
			save.move_matrix[i] = starting_moves[i]
	Party.ensure_party_equip(save)
	save.move_hidden_item_into_the_backpack()
	current_slot = slot
	current_save = save
	# The original loads Krin.sound with the rest of the save
	# (frame_42/DoAction_20.as:296), and addSound plays nothing while it is off.
	AudioManagerAuto.sound_enabled = save.sound
	menu_party_id = Party.PLAYER_PARTY_ID
	save_loaded.emit(slot)
	return true

# The saves in the four slot files, read without touching the
# live game, so a caller can scan them the way the original's checkIfAllStar
# scans _root.slot1 to slot4. An empty slot is left out.
func slot_saves() -> Array:
	var saves: Array = []
	for slot in range(1, NUM_SLOTS + 1):
		if not has_save(slot):
			continue
		var slot_save: Resource = ResourceLoader.load(_slot_path(slot), "", ResourceLoader.CACHE_MODE_IGNORE)
		if slot_save is PlayerSave:
			saves.append(slot_save)
	return saves

func save_game() -> bool:
	if current_save == null or current_slot == -1:
		push_warning("save_game: no active save/slot")
		return false
	var path: String = _slot_path(current_slot)
	var new_path: String = path.get_basename() + ".new.tres"
	if ResourceSaver.save(current_save, new_path) != OK or not _holds(new_path, current_save):
		return false
	if has_save(current_slot) and DirAccess.copy_absolute(path, path.get_basename() + ".bak.tres") != OK:
		return false
	return DirAccess.rename_absolute(new_path, path) == OK

func _holds(path: String, save: PlayerSave) -> bool:
	var written: PlayerSave = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PlayerSave
	return written != null and var_to_str(inst_to_dict(written)) == var_to_str(inst_to_dict(save))


func get_player_gold() -> float:
	return current_save.euro if current_save else 0.0

func get_player_inventory() -> Array[GameItem]:
	var inventory: Array[GameItem] = []
	if current_save == null:
		return inventory
	for item_id in current_save.item_array:
		if item_id != 0:
			var item: GameItem = ItemManagerAuto.get_item(item_id)
			if item:
				inventory.append(item)
	return inventory

func get_store_inventory() -> Array[GameItem]:
	return StoreManager.get_current_shop_items()

func can_afford_item(item: GameItem) -> bool:
	return current_save != null and current_save.euro >= item.price

# The member that menu_party_id names, as the wearer that equip and unequip
# change.
func menu_wearer() -> Equipment.Wearer:
	if menu_party_id == Party.PLAYER_PARTY_ID:
		return Equipment.Wearer.for_player(current_save)
	return Party.companion_wearer(current_save, menu_party_id, ItemManagerAuto.items_by_id)

func purchase_item(item: GameItem) -> bool:
	if not can_afford_item(item):
		return false
	var empty_slot: int = current_save.first_free_cell()
	if empty_slot == -1:
		push_warning("purchase_item: inventory full")
		return false
	current_save.euro -= item.price
	current_save.item_array[empty_slot] = item.id
	gold_changed.emit(current_save.euro)
	inventory_changed.emit()
	return true

# Equips the item sitting in inventory slot inventory_index into equip slot
# equip_slot of the menu_party_id member (see Equipment.EQUIP_SLOT_TYPES; pass
# -1 to use the item's natural slot). Any displaced item swaps back into that
# inventory slot.
# Returns the Equipment.EquipResult.
func equip_from_inventory(inventory_index: int, equip_slot: int = -1) -> int:
	if current_save == null or inventory_index < 0 or inventory_index >= current_save.item_array.size():
		return Equipment.EquipResult.INVALID
	var item: GameItem = ItemManagerAuto.get_item(int(current_save.item_array[inventory_index]))
	if item == null:
		return Equipment.EquipResult.INVALID
	if equip_slot == -1:
		equip_slot = Equipment.slot_for_item(item)
	var outcome: Dictionary = Equipment.equip(menu_wearer(), item, equip_slot, ItemManagerAuto.items_by_id)
	if outcome["result"] == Equipment.EquipResult.OK:
		current_save.item_array[inventory_index] = outcome["previous_item_id"]
		inventory_changed.emit()
	return outcome["result"]


# Unequips equip slot equip_slot of the menu_party_id member into the first
# empty inventory slot.
func unequip_to_inventory(equip_slot: int) -> bool:
	if current_save == null:
		return false
	var empty_slot: int = current_save.first_free_cell()
	if empty_slot == -1:
		push_warning("unequip_to_inventory: inventory full")
		return false
	var item_id: int = Equipment.unequip(menu_wearer(), equip_slot, ItemManagerAuto.items_by_id)
	if item_id == 0:
		return false
	current_save.item_array[empty_slot] = item_id
	inventory_changed.emit()
	return true


# Swaps item_array[slot_a] and item_array[slot_b] in place - the drag-drop
# inventory<->inventory move (click never needed this; it only ever equips
# or unequips one slot at a time).
func swap_inventory_slots(slot_a: int, slot_b: int) -> bool:
	if current_save == null:
		return false
	if slot_a < 0 or slot_a >= current_save.item_array.size():
		return false
	if slot_b < 0 or slot_b >= current_save.item_array.size():
		return false
	var tmp: int = int(current_save.item_array[slot_a])
	current_save.item_array[slot_a] = current_save.item_array[slot_b]
	current_save.item_array[slot_b] = tmp
	inventory_changed.emit()
	return true


# Like unequip_to_inventory, but into a specific cell rather than always the
# first free one (dragging equipment onto a particular inventory slot).
# Whatever was already in inventory_index gets displaced to the first free
# cell instead. With no free cell for it, nothing moves.
func unequip_to_slot(equip_slot: int, inventory_index: int) -> bool:
	if current_save == null:
		return false
	if inventory_index < 0 or inventory_index >= current_save.item_array.size():
		return false
	var displaced_id: int = int(current_save.item_array[inventory_index])
	var free_cell: int = current_save.first_free_cell()
	if displaced_id != 0 and free_cell == -1:
		push_warning("unequip_to_slot: inventory full")
		return false
	var item_id: int = Equipment.unequip(menu_wearer(), equip_slot, ItemManagerAuto.items_by_id)
	if item_id == 0:
		return false
	current_save.item_array[inventory_index] = item_id
	if displaced_id != 0:
		current_save.item_array[free_cell] = displaced_id
	inventory_changed.emit()
	return true


# The shop's sell slot pays a share of the list price, rounded up, and its
# tooltip names the same amount (DefineButton2_3015 on(press) and
# on(rollOver)). extract_tooltip_look reads the share into tooltip_look.json.
func sell_price(item: GameItem) -> int:
	return int(ceil(item.price * float(TooltipTheme.look()["sell_ratio"])))


func sell_item(source: String, index: int) -> bool:
	var item_id: int = _take_item(source, index)
	if item_id == 0:
		return false
	current_save.euro += sell_price(ItemManagerAuto.get_item(item_id))
	gold_changed.emit(current_save.euro)
	inventory_changed.emit()
	return true


func delete_item(source: String, index: int) -> bool:
	if _take_item(source, index) == 0:
		return false
	inventory_changed.emit()
	return true


func _take_item(source: String, index: int) -> int:
	if current_save == null:
		return 0
	if source == "equip":
		return Equipment.unequip(menu_wearer(), index, ItemManagerAuto.items_by_id)
	if index < 0 or index >= current_save.item_array.size():
		return 0
	var item_id: int = int(current_save.item_array[index])
	current_save.item_array[index] = 0
	return item_id
