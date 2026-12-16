# Unit tests for GameData's inventory-slot operations that drag-and-drop
# needs but click never required (.claude/plan_item_drag_and_drop.md Task
# 1) - swapping two inventory cells in place, and unequipping into a
# specific cell rather than always the first free one.
extends GutTest

var save: PlayerSave


const SCAN_DIR: String = "user://test_game_data_slot_scan/"
const OLD_SAVE_DIR: String = "user://test_game_data_auto_saver/"

var real_save_dir: String


func before_each():
	save = PlayerSave.new_game("DragTest", 0)
	GameData.current_save = save
	real_save_dir = GameData.save_dir


func after_each():
	GameData.current_save = null
	GameData.save_dir = real_save_dir
	if DirAccess.dir_exists_absolute(OLD_SAVE_DIR):
		for file: String in DirAccess.get_files_at(OLD_SAVE_DIR):
			DirAccess.remove_absolute(OLD_SAVE_DIR + file)
		DirAccess.remove_absolute(OLD_SAVE_DIR)


func _find_basic_equippable(exclude_id: int = -1) -> GameItem:
	var best: GameItem = null
	for item in ItemManagerAuto.items_by_id.values():
		if item.id == exclude_id:
			continue
		if item.required_level > 1 or item.required_unit_id != 0:
			continue
		if Equipment.slot_for_item(item) == -1:
			continue
		if best == null or item.id < best.id:
			best = item
	return best


func test_swap_inventory_slots_exchanges_two_occupied_cells():
	save.item_array[2] = 5
	save.item_array[5] = 9
	assert_true(GameData.swap_inventory_slots(2, 5))
	assert_eq(int(save.item_array[2]), 9)
	assert_eq(int(save.item_array[5]), 5)


func test_swap_inventory_slots_with_one_empty_cell():
	save.item_array[3] = 5
	assert_true(GameData.swap_inventory_slots(3, 4))
	assert_eq(int(save.item_array[3]), 0, "the occupied cell's contents moved out")
	assert_eq(int(save.item_array[4]), 5, "into the previously-empty cell")


func test_swap_inventory_slots_rejects_out_of_range():
	assert_false(GameData.swap_inventory_slots(-1, 0))
	assert_false(GameData.swap_inventory_slots(0, save.item_array.size()))


func test_swap_inventory_slots_no_save_returns_false():
	GameData.current_save = null
	assert_false(GameData.swap_inventory_slots(0, 1))


func test_unequip_to_slot_into_empty_cell():
	var item_a: GameItem = _find_basic_equippable()
	assert_not_null(item_a, "an unrestricted level-1 equippable exists")
	var equip_slot: int = Equipment.slot_for_item(item_a)
	save.equip_array[equip_slot] = item_a.id
	assert_true(GameData.unequip_to_slot(equip_slot, 3))
	assert_eq(int(save.item_array[3]), item_a.id, "unequipped item lands at the requested cell")
	assert_eq(int(save.equip_array[equip_slot]), 0, "equip slot cleared")


func test_unequip_to_slot_into_occupied_cell_displaces_to_first_free():
	var item_a: GameItem = _find_basic_equippable()
	assert_not_null(item_a)
	var item_b: GameItem = _find_basic_equippable(item_a.id)
	assert_not_null(item_b)
	var equip_slot: int = Equipment.slot_for_item(item_a)
	save.equip_array[equip_slot] = item_a.id
	save.item_array[3] = item_b.id
	assert_true(GameData.unequip_to_slot(equip_slot, 3))
	assert_eq(int(save.item_array[3]), item_a.id, "unequipped item lands at the requested cell")
	assert_eq(int(save.item_array[0]), item_b.id, "displaced item moves to the first free cell")


func _fill_the_shown_cells(item_id: int) -> void:
	for cell in 36:
		save.item_array[cell] = item_id


func test_a_full_backpack_refuses_a_purchase_and_keeps_the_money():
	var ware: GameItem = _find_basic_equippable()
	_fill_the_shown_cells(304)
	save.euro = 1000000.0
	assert_false(GameData.purchase_item(ware))
	assert_eq(save.euro, 1000000.0)
	assert_does_not_have(save.item_array, ware.id)


func test_a_full_backpack_refuses_an_unequipped_item():
	var worn: GameItem = _find_basic_equippable()
	var equip_slot: int = Equipment.slot_for_item(worn)
	_fill_the_shown_cells(304)
	save.equip_array[equip_slot] = worn.id
	assert_false(GameData.unequip_to_inventory(equip_slot))
	assert_false(GameData.unequip_to_slot(equip_slot, 3))
	assert_eq(int(save.equip_array[equip_slot]), worn.id)
	assert_does_not_have(save.item_array, worn.id)


func _load_a_save_with_item_5_in_the_hidden_cell() -> void:
	GameData.save_dir = OLD_SAVE_DIR
	DirAccess.make_dir_recursive_absolute(OLD_SAVE_DIR)
	save.item_array[36] = 5
	assert_eq(ResourceSaver.save(save, GameData._slot_path(1)), OK)
	assert_true(GameData.load_game(1))


func test_loading_moves_an_item_out_of_the_cell_no_window_shows():
	save.item_array[0] = 304
	_load_a_save_with_item_5_in_the_hidden_cell()
	assert_eq(GameData.current_save.item_array.slice(0, 3), [304, 5, 0])
	assert_eq(int(GameData.current_save.item_array[36]), 0)


func test_loading_a_full_backpack_keeps_the_item_in_the_hidden_cell():
	_fill_the_shown_cells(304)
	_load_a_save_with_item_5_in_the_hidden_cell()
	assert_eq(int(GameData.current_save.item_array[36]), 5)


func test_unequip_to_slot_empty_slot_returns_false():
	assert_false(GameData.unequip_to_slot(0, 3))


func test_unequip_to_slot_no_save_returns_false():
	GameData.current_save = null
	assert_false(GameData.unequip_to_slot(0, 3))


# checkIfAllStar reads the four save slots without loading any of them
# (frame_42/DoAction_20.as:6-29), so scanning must leave the live game alone.
func test_slot_saves_reads_each_saved_slot_and_leaves_the_live_game_alone():
	var scan_dir: String = SCAN_DIR
	GameData.save_dir = scan_dir
	DirAccess.make_dir_recursive_absolute(scan_dir)
	var first := PlayerSave.new_game("ScanOne", 1)
	var fourth := PlayerSave.new_game("ScanFour", 2)
	ResourceSaver.save(first, scan_dir + "slot1.tres")
	ResourceSaver.save(fourth, scan_dir + "slot4.tres")
	var saves: Array = GameData.slot_saves()
	DirAccess.remove_absolute(scan_dir + "slot1.tres")
	DirAccess.remove_absolute(scan_dir + "slot4.tres")
	DirAccess.remove_absolute(scan_dir)
	assert_eq(saves.size(), 2, "the two used slots, not the empty ones")
	assert_eq(saves.map(func(slot_save): return slot_save.name_user), ["ScanOne", "ScanFour"])
	assert_eq(GameData.current_save, save, "the live game is still the one loaded")


func _use_a_test_folder() -> void:
	GameData.save_dir = OLD_SAVE_DIR
	GameData.current_slot = 1
	DirAccess.make_dir_recursive_absolute(OLD_SAVE_DIR)


func _saved_name(file: String) -> String:
	return ResourceLoader.load(OLD_SAVE_DIR + file, "", ResourceLoader.CACHE_MODE_IGNORE).name_user


func test_a_second_save_keeps_the_first_one_as_a_backup():
	_use_a_test_folder()
	assert_true(GameData.save_game())
	save.name_user = "Second"
	assert_true(GameData.save_game())
	assert_eq(_saved_name("slot1.tres"), "Second")
	assert_eq(_saved_name("slot1.bak.tres"), "DragTest")
	assert_eq(DirAccess.get_files_at(OLD_SAVE_DIR).size(), 2, "no half-written file is left")


func test_a_write_that_fails_leaves_the_old_save_as_it_was():
	_use_a_test_folder()
	assert_true(GameData.save_game())
	save.name_user = "Second"
	DirAccess.make_dir_absolute(OLD_SAVE_DIR + "slot1.new.tres")
	var saved: bool = GameData.save_game()
	DirAccess.remove_absolute(OLD_SAVE_DIR + "slot1.new.tres")
	assert_false(saved)
	assert_engine_error("ERR_CANT_OPEN")
	assert_eq(_saved_name("slot1.tres"), "DragTest")


func _game_data_with_a_save_and_a_stub(method: String, stand_in: Callable) -> Node:
	_use_a_test_folder()
	assert_true(GameData.save_game())
	var data: Node = autofree(partial_double(load("res://scripts/autoload/game_data.gd")).new())
	data.save_dir = OLD_SAVE_DIR
	data.current_slot = 1
	data.current_save = PlayerSave.new_game("Second", 0)
	stub(data, method).to_call(stand_in)
	return data


func test_a_new_file_that_does_not_hold_the_game_never_replaces_the_old_save():
	var data: Node = _game_data_with_a_save_and_a_stub("_holds", func(_path, _save): return false)
	assert_false(data.save_game())
	assert_eq(_saved_name("slot1.tres"), "DragTest")


func test_a_move_that_fails_after_it_deleted_the_slot_puts_the_old_save_back():
	var data: Node = _game_data_with_a_save_and_a_stub("_move_into_place", func(_from, to):
		DirAccess.remove_absolute(to)
		return FAILED)
	assert_false(data.save_game())
	assert_eq(_saved_name("slot1.tres"), "DragTest")


func test_a_cut_off_file_does_not_count_as_the_save():
	_use_a_test_folder()
	var path: String = OLD_SAVE_DIR + "slot1.tres"
	save.euro = 1234.5678901234567
	save.item_array[3] = 304
	assert_true(GameData.save_game())
	assert_true(GameData._holds(path, save))
	var whole: String = FileAccess.get_file_as_string(path)
	var cut := FileAccess.open(path, FileAccess.WRITE)
	cut.store_string(whole.left(whole.strip_edges().rfind("\n") + 1))
	cut.close()
	assert_eq(_saved_name("slot1.tres"), "DragTest", "the file without its last line still loads")
	assert_false(GameData._holds(path, save))


func test_every_save_preset_can_be_saved():
	_use_a_test_folder()
	for file: String in DirAccess.get_files_at("res://dev/save_presets/"):
		if file.get_extension() == "tres":
			GameData.current_save = load("res://dev/save_presets/" + file)
			assert_true(GameData.save_game(), file)


# PlayerSave had an auto_saver field that nothing read, and #433 removed it.
# A save written before that still holds the line, and it has to load.
func test_a_save_with_the_removed_auto_saver_field_still_loads():
	GameData.save_dir = OLD_SAVE_DIR
	DirAccess.make_dir_recursive_absolute(OLD_SAVE_DIR)
	save.autosave = false
	assert_eq(ResourceSaver.save(save, GameData._slot_path(1)), OK)
	var text: String = FileAccess.get_file_as_string(GameData._slot_path(1))
	assert_true(text.contains("\n[resource]\n"), "the save has a resource section")
	var old_file := FileAccess.open(GameData._slot_path(1), FileAccess.WRITE)
	old_file.store_string(text.replace("\n[resource]\n", "\n[resource]\nauto_saver = true\n"))
	old_file.close()

	assert_true(GameData.load_game(1), "the old save loads")
	assert_eq(GameData.current_save.name_user, "DragTest", "with its own data")
	assert_false(GameData.current_save.autosave, "and its autosave setting")


func test_a_second_new_game_starts_with_the_same_gear_after_the_first_changed_its_own() -> void:
	var held_in_the_cache: Array[Resource] = [load(PlayerSave.BEFORE_STORY_FILE), load(PlayerSave.STORY_FILE)]
	assert_eq(held_in_the_cache.size(), 2)
	for enter: Callable in [func(new: PlayerSave) -> void: new.start_story(), func(new: PlayerSave) -> void: new.enter_tutorial()]:
		var first: PlayerSave = PlayerSave.new_game("First")
		enter.call(first)
		var gear: Array = first.equip_array.duplicate()
		var allocation: Array = first.stat_allocated.duplicate()
		for i: int in gear.size():
			first.equip_array[i] = 99
		for i: int in allocation.size():
			first.stat_allocated[i] = 99
		var second: PlayerSave = PlayerSave.new_game("Second")
		enter.call(second)
		assert_eq(second.equip_array, gear)
		assert_eq(second.stat_allocated, allocation)
