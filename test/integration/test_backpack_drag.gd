extends GutTest

const StoreScene: PackedScene = preload("res://scenes/ui/store/store_window.tscn")
const InventoryScene: PackedScene = preload("res://scenes/ui/menu/inventory_window.tscn")
const VictoryScene: PackedScene = preload("res://scenes/ui/menu/victory_window.tscn")
const SWORD_SLOT: int = Equipment.MAIN_HAND_SLOT

var save: PlayerSave


func before_each() -> void:
	ZoneManager.current_zone = 1
	save = PlayerSave.new_game("Drag", 0)
	save.euro = 1000.0
	save.equip_array.fill(0)
	GameData.current_save = save
	GameData.menu_party_id = Party.PLAYER_PARTY_ID


func after_each() -> void:
	GameData.current_save = null
	GameTooltip.hide_tooltip()


func _open(scene: PackedScene) -> Control:
	var stage := SubViewport.new()
	stage.size = Vector2i(800, 575)
	add_child_autofree(stage)
	var window: Control = scene.instantiate()
	stage.add_child(window)
	if window is VictoryWindow:
		var settlement := BattleSettlement.new()
		settlement.fighters[0] = BattleSettlement.FighterExperience.new()
		settlement.drops = [300] as Array[int]
		window.setup(save, settlement)
	elif scene == StoreScene:
		window.refresh_store()
	else:
		window.refresh()
	await wait_process_frames(2)
	return window


func _move(viewport: Viewport, to: Vector2, held: bool) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = to
	motion.global_position = to
	motion.relative = Vector2(20, 20)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	viewport.push_input(motion, true)


func _button(viewport: Viewport, at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	event.position = at
	event.global_position = at
	viewport.push_input(event, true)


func _press(control: Control) -> void:
	var at: Vector2 = control.get_global_rect().get_center()
	_move(control.get_viewport(), at, false)
	_button(control.get_viewport(), at, true)


func _release(control: Control) -> void:
	_button(control.get_viewport(), control.get_global_rect().get_center(), false)


func _click(control: Control) -> void:
	_press(control)
	_release(control)


func _drag(from: Control, to: Control) -> void:
	_press(from)
	var viewport: Viewport = from.get_viewport()
	var start: Vector2 = from.get_global_rect().get_center()
	var end: Vector2 = to.get_global_rect().get_center()
	_move(viewport, start + Vector2(12, 12), true)
	_move(viewport, start.lerp(end, 0.5), true)
	_move(viewport, end, true)
	_release(to)


func _wearables(equip_slot: int) -> Array[GameItem]:
	var found: Array[GameItem] = []
	for item: GameItem in ItemManagerAuto.items:
		if item.required_level <= 1 and item.required_unit_id == 0 and item.price > 10 and item.item_type == GameItem.ItemType.MAINHAND and Equipment.slot_for_item(item) == equip_slot:
			found.append(item)
	found.sort_custom(func(a: GameItem, b: GameItem) -> bool: return a.id < b.id)
	return found


func _equip_slot(window: Control, index: int) -> ItemSlot:
	return window.equip_view.get_node("Slot%d" % index)


func _fill_backpack(id: int) -> void:
	for i in 36:
		save.item_array[i] = id


func test_a_click_equips_on_the_release_and_not_on_the_press() -> void:
	var sword: GameItem = _wearables(SWORD_SLOT)[0]
	for scene: PackedScene in [StoreScene, InventoryScene]:
		save.item_array[0] = sword.id
		save.equip_array[SWORD_SLOT] = 0
		var window: Control = await _open(scene)
		var cell: ItemSlot = window.right_column.slots[0]
		_press(cell)
		assert_eq(int(save.equip_array[SWORD_SLOT]), 0, "the press equips nothing")
		_release(cell)
		assert_eq(int(save.equip_array[SWORD_SLOT]), sword.id, "the release equips it")
		assert_eq(int(save.item_array[0]), 0)


func test_a_release_just_outside_the_pressed_slot_is_no_click() -> void:
	save.item_array[0] = _wearables(SWORD_SLOT)[0].id
	var window: Control = await _open(StoreScene)
	var before: Array = save.item_array.duplicate()
	for slot: ItemSlot in [window.right_column.slots[0], window.ware_slots[0]]:
		var edge := Vector2(slot.get_global_rect().position.x, slot.get_global_rect().get_center().y)
		_move(slot.get_viewport(), edge + Vector2(1, 0), false)
		_button(slot.get_viewport(), edge + Vector2(1, 0), true)
		_button(slot.get_viewport(), edge - Vector2(2, 0), false)
	assert_eq(save.item_array, before)
	assert_eq(int(save.equip_array[SWORD_SLOT]), 0)
	assert_eq(save.euro, 1000.0)


func test_a_wearable_item_dragged_onto_the_sell_slot_is_sold() -> void:
	var sword: GameItem = _wearables(SWORD_SLOT)[0]
	save.item_array[4] = sword.id
	var window: Control = await _open(StoreScene)
	_drag(window.right_column.slots[4], window.right_column.sell_button)
	assert_eq(int(save.item_array[4]), 0, "the cell is empty")
	assert_eq(int(save.equip_array[SWORD_SLOT]), 0, "and the item is not worn")
	assert_eq(save.euro, 1000.0 + ceilf(sword.price * 0.15))


func test_a_worn_item_dragged_onto_the_sell_slot_sells_itself_and_not_its_twin() -> void:
	var sword: GameItem = _wearables(SWORD_SLOT)[0]
	save.equip_array[SWORD_SLOT] = sword.id
	save.item_array[3] = sword.id
	var window: Control = await _open(StoreScene)
	_drag(_equip_slot(window, SWORD_SLOT), window.right_column.sell_button)
	assert_eq(int(save.equip_array[SWORD_SLOT]), 0, "the worn one is sold")
	assert_eq(int(save.item_array[3]), sword.id, "the twin stays in the backpack")
	assert_eq(save.euro, 1000.0 + ceilf(sword.price * 0.15))


func test_a_drag_sells_the_cell_it_started_from() -> void:
	var sword: GameItem = _wearables(SWORD_SLOT)[0]
	save.item_array[2] = sword.id
	save.item_array[7] = sword.id
	var window: Control = await _open(StoreScene)
	_drag(window.right_column.slots[7], window.right_column.sell_button)
	assert_eq(int(save.item_array[2]), sword.id)
	assert_eq(int(save.item_array[7]), 0)
	assert_eq(save.euro, 1000.0 + ceilf(sword.price * 0.15))


func test_a_drag_onto_the_place_of_the_hidden_sell_slot_changes_nothing() -> void:
	var sword: GameItem = _wearables(SWORD_SLOT)[0]
	for scene: PackedScene in [InventoryScene, VictoryScene]:
		save.item_array[4] = sword.id
		var window: Control = await _open(scene)
		_drag(window.right_column.slots[4], window.right_column.sell_button)
		assert_eq(int(save.item_array[4]), sword.id, window.name)
		assert_eq(save.euro, 1000.0, window.name)


func test_a_ware_dragged_onto_the_sell_or_delete_slot_changes_nothing() -> void:
	var window: Control = await _open(StoreScene)
	var ware: ItemSlot = window.ware_slots[0]
	save.item_array[0] = ware.item.id
	window.refresh_store()
	var before: Array = save.item_array.duplicate()
	for target: Button in [window.right_column.sell_button, window.right_column.delete_button]:
		_drag(ware, target)
		assert_eq(save.item_array, before, target.name)
		assert_eq(save.euro, 1000.0, target.name)


func test_an_item_dragged_onto_the_delete_slot_is_destroyed_in_every_window() -> void:
	var sword: GameItem = _wearables(SWORD_SLOT)[0]
	for scene: PackedScene in [StoreScene, InventoryScene, VictoryScene]:
		save.item_array[5] = sword.id
		var window: Control = await _open(scene)
		_drag(window.right_column.slots[5], window.right_column.delete_button)
		assert_eq(int(save.item_array[5]), 0, window.name)
		assert_null(window.right_column.slots[5].item, "%s shows the empty cell" % window.name)
		assert_eq(int(save.equip_array[SWORD_SLOT]), 0, window.name)
		assert_eq(save.euro, 1000.0, window.name)


func test_a_worn_item_dragged_onto_the_delete_slot_is_destroyed() -> void:
	var sword: GameItem = _wearables(SWORD_SLOT)[0]
	save.equip_array[SWORD_SLOT] = sword.id
	save.item_array[3] = sword.id
	var window: Control = await _open(InventoryScene)
	_drag(_equip_slot(window, SWORD_SLOT), window.right_column.delete_button)
	assert_eq(int(save.equip_array[SWORD_SLOT]), 0)
	assert_eq(save.item_array.filter(func(id: int) -> bool: return id != 0), [sword.id], "only the twin is left")


func test_a_companions_worn_item_dragged_onto_the_delete_slot_leaves_the_players_on() -> void:
	var sword: GameItem = _wearables(SWORD_SLOT)[0]
	save.equip_array[SWORD_SLOT] = sword.id
	save.party_roster = [0, 1, -1, -1, -1, -1]
	Party.ensure_party_equip(save)
	var window: Control = await _open(InventoryScene)
	window.get_node("PartyFaces").get_child(1).chosen.emit(1, false)
	assert_ne(int(GameData.menu_wearer().equip[SWORD_SLOT]), 0, "Veradux holds a weapon")
	_drag(_equip_slot(window, SWORD_SLOT), window.right_column.delete_button)
	assert_eq(int(GameData.menu_wearer().equip[SWORD_SLOT]), 0)
	assert_eq(int(save.equip_array[SWORD_SLOT]), sword.id)


func test_a_click_selects_an_item_on_the_victory_window_and_the_delete_slot_destroys_it() -> void:
	save.item_array[0] = 304
	save.item_array[1] = 305
	var window: Control = await _open(VictoryScene)
	_click(window.right_column.slots[1])
	_click(window.right_column.delete_button)
	assert_eq(save.item_array.slice(0, 2), [304, 0])
	assert_null(window.right_column.slots[1].item)


func test_a_drag_between_two_cells_moves_the_item_in_every_window() -> void:
	var sword: GameItem = _wearables(SWORD_SLOT)[0]
	for scene: PackedScene in [StoreScene, InventoryScene, VictoryScene]:
		save.item_array.fill(0)
		save.item_array[0] = sword.id
		var window: Control = await _open(scene)
		_drag(window.right_column.slots[0], window.right_column.slots[9])
		assert_eq(int(save.item_array[9]), sword.id, window.name)
		assert_eq(window.right_column.slots[9].item, sword, "%s shows it in the new cell" % window.name)
		assert_null(window.right_column.slots[0].item, window.name)


func test_a_worn_item_dragged_onto_a_filled_cell_of_a_full_backpack_changes_nothing() -> void:
	var swords: Array[GameItem] = _wearables(SWORD_SLOT)
	_fill_backpack(swords[1].id)
	save.item_array[36] = swords[1].id
	save.equip_array[SWORD_SLOT] = swords[0].id
	var before: Array = save.item_array.duplicate()
	var window: Control = await _open(InventoryScene)
	_drag(_equip_slot(window, SWORD_SLOT), window.right_column.slots[6])
	assert_eq(save.item_array, before, "no item is lost")
	assert_eq(int(save.equip_array[SWORD_SLOT]), swords[0].id, "the worn item stays on")


func test_a_press_on_a_cell_plays_the_pick_up_sound_and_a_drop_on_a_cell_the_put_down_sound() -> void:
	for scene: PackedScene in [StoreScene, InventoryScene, VictoryScene]:
		save.item_array.fill(0)
		save.item_array[0] = _wearables(SWORD_SLOT)[0].id
		var window: Control = await _open(scene)
		var heard: Array[String] = []
		var listen := func(cue: String) -> void: heard.append(cue)
		AudioManagerAuto.effect_played.connect(listen)
		_click(window.right_column.slots[3])
		assert_eq(heard, ["Click3pickup"], "%s, an empty cell" % window.name)
		heard.clear()
		_drag(window.right_column.slots[0], window.right_column.slots[7])
		assert_eq(heard, ["Click3pickup", "Click2putdown"], "%s, a drag" % window.name)
		AudioManagerAuto.effect_played.disconnect(listen)


func test_only_the_backpack_plays_the_item_sounds() -> void:
	save.equip_array[SWORD_SLOT] = _wearables(SWORD_SLOT)[0].id
	var window: Control = await _open(InventoryScene)
	var heard: Array[String] = []
	var listen := func(cue: String) -> void: heard.append(cue)
	AudioManagerAuto.effect_played.connect(listen)
	_click(_equip_slot(window, SWORD_SLOT))
	AudioManagerAuto.effect_played.disconnect(listen)
	assert_eq(heard, [])


func test_a_click_on_an_empty_equip_slot_shows_no_text() -> void:
	for scene: PackedScene in [StoreScene, InventoryScene]:
		var window: Control = await _open(scene)
		_click(_equip_slot(window, SWORD_SLOT))
		assert_eq(window._status_label.text, "", window.name)


func test_a_click_on_a_worn_item_with_a_full_backpack_says_so() -> void:
	var swords: Array[GameItem] = _wearables(SWORD_SLOT)
	_fill_backpack(swords[1].id)
	save.equip_array[SWORD_SLOT] = swords[0].id
	for scene: PackedScene in [StoreScene, InventoryScene]:
		var window: Control = await _open(scene)
		_click(_equip_slot(window, SWORD_SLOT))
		assert_eq(window._status_label.text, "Inventory is full.", window.name)
		assert_eq(int(save.equip_array[SWORD_SLOT]), swords[0].id, window.name)


func test_the_tooltip_follows_the_item_that_a_click_puts_into_the_cell() -> void:
	var swords: Array[GameItem] = _wearables(SWORD_SLOT)
	save.item_array[0] = swords[0].id
	save.equip_array[SWORD_SLOT] = swords[1].id
	var window: Control = await _open(InventoryScene)
	var cell: ItemSlot = window.right_column.slots[0]
	_press(cell)
	assert_eq(GameTooltip.line_label(0).text, swords[0].display_name)
	_release(cell)
	assert_eq(cell.item, swords[1], "the click swapped the two")
	assert_eq(GameTooltip.line_label(0).text, swords[1].display_name)
