extends GutTest
## The inventory and Gear screens (E11, Q32), driven the way a player's own input drives
## them (InventoryPanel.handle), on a host session nobody joined.

const KNIGHT: PlayerClassDef = preload("res://data/combat/classes/knight.tres")

var root: SubViewport
var session: GameSession


func before_each() -> void:
	root = SubViewport.new()
	root.own_world_3d = true
	root.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child_autofree(root)
	var world: CombatWorld = CombatWorld.new()
	world.name = "World"
	root.add_child(world)
	session = GameSession.new()
	session.name = "Session"
	root.add_child(session)
	session.attach(world)


func _join(slot: int, items: Array[Item]) -> PlayerFighter:
	var character: CharacterSave = CharacterSave.new()
	character.id = "a%015d" % slot
	character.name = "Player %d" % slot
	character.class_id = "knight"
	character.inventory = items
	character.gold = 50
	session.join_local_character(slot, character)
	return session.local_player(slot)


func _panel(slot: int) -> InventoryPanel:
	var panel: InventoryPanel = InventoryPanel.new()
	panel.size = Vector2(640.0, 720.0)
	add_child_autofree(panel)
	panel.setup(session, slot, null)
	return panel


func test_equipping_from_the_inventory_and_unequipping_from_the_gear_page() -> void:
	var me: PlayerFighter = _join(0, [Item.make("worn_boots", 11), Item.make("leather_cap", 12)])
	var panel: InventoryPanel = _panel(0)
	assert_eq(panel.section_items("Armor").size(), 2)
	var speed: float = me.move_speed
	panel.selected_seed = 11
	panel.refresh()
	panel.handle(GameActions.FACE_SOUTH)
	var character: CharacterSave = session.local_character(0)
	assert_eq(character.equipment.item_in(&"boots").seed_value, 11, "equipped")
	assert_null(character.inventory_item(11), "and gone from the inventory")
	assert_gt(me.move_speed, speed, "the boots' move speed")
	assert_eq(panel.selected_seed, 12, "the selection moves to what's left")
	panel.handle(GameActions.SWAP_WEAPON)
	assert_eq(panel.page, InventoryPanel.Page.GEAR)
	panel.selected_slot = &"boots"
	panel.refresh()
	panel.handle(GameActions.FACE_SOUTH)
	assert_null(session.local_character(0).equipment.item_in(&"boots"), "unequipped")
	assert_not_null(session.local_character(0).inventory_item(11), "back in the inventory")
	assert_almost_eq(me.move_speed, speed, 0.0001)


func test_moving_through_the_grid_and_the_outline() -> void:
	var items: Array[Item] = []
	for i: int in 7:
		items.append(Item.make("work_gloves", 100 + i))
	_join(0, items)
	var panel: InventoryPanel = _panel(0)
	assert_eq(panel.selected_seed, 100, "the first tile")
	panel.handle(GameActions.DPAD_RIGHT)
	panel.handle(GameActions.DPAD_RIGHT)
	assert_eq(panel.selected_seed, 102)
	panel.handle(GameActions.DPAD_DOWN)
	assert_eq(panel.selected_seed, 106, "the second row is shorter: its last tile")
	panel.handle(GameActions.MOVE_UP)
	assert_eq(panel.selected_seed, 101, "the stick moves too")
	panel.handle(GameActions.SWAP_WEAPON)
	panel.selected_slot = &"helmet"
	panel.handle(GameActions.DPAD_DOWN)
	assert_ne(panel.selected_slot, &"helmet", "down from the helmet")
	var seen: Dictionary[StringName, bool] = {}
	for step: StringName in [GameActions.DPAD_DOWN, GameActions.DPAD_DOWN, GameActions.DPAD_DOWN, GameActions.DPAD_LEFT, GameActions.DPAD_UP, GameActions.DPAD_UP, GameActions.DPAD_RIGHT, GameActions.DPAD_RIGHT, GameActions.DPAD_DOWN]:
		panel.handle(step)
		seen[panel.selected_slot] = true
	assert_gt(seen.size(), 4, "every direction reaches other slots")


func test_sorting_a_section() -> void:
	_join(0, [Item.make("work_gloves", 1), Item.make("knights_helm", 2), Item.make("chain_coif", 3)])
	var panel: InventoryPanel = _panel(0)
	panel.handle(GameActions.FACE_NORTH)
	assert_true(panel.list_open())
	assert_true(panel.list_rows().has("Rarity"))
	var rarity_row: int = Array(panel.list_rows()).find("Rarity")
	for i: int in rarity_row:
		panel.handle(GameActions.DPAD_DOWN)
	panel.handle(GameActions.FACE_SOUTH)
	assert_false(panel.list_open())
	var sorted: Array = panel.section_items("Armor").map(func(item: Item) -> String: return item.item_id)
	assert_eq(sorted[0], "knights_helm", "rarest first")
	assert_eq(sorted[2], "work_gloves")
	panel.handle(GameActions.FACE_NORTH)
	var stats_row: int = panel.list_rows().size() - 1
	for i: int in stats_row:
		panel.handle(GameActions.DPAD_DOWN)
	var before: int = panel.list_rows().size()
	panel.handle(GameActions.FACE_SOUTH)
	assert_true(panel.list_open(), "Stats opens in place")
	assert_gt(panel.list_rows().size(), before + 10, "with a row per stat")
	panel.handle(GameActions.FACE_EAST)
	assert_false(panel.list_open(), "B closes the list, not the inventory")


func test_dropping_asks_first_and_anyone_can_take_it() -> void:
	var me: PlayerFighter = _join(0, [Item.make("plain_dagger", 5)])
	var panel: InventoryPanel = _panel(0)
	panel.handle(GameActions.FACE_WEST)
	assert_true(panel.list_open(), "a confirmation")
	panel.handle(GameActions.FACE_SOUTH)
	assert_null(session.local_character(0).inventory_item(5))
	var drops: Array[GroundDrop] = session.items.visible_drops()
	assert_eq(drops.size(), 1)
	assert_true(drops[0].is_public())
	assert_lt(drops[0].position.distance_to(me.global_position), 3.0)


func test_a_light_weapon_compares_against_either_hand() -> void:
	_join(0, [Item.make("plain_dagger", 5), Item.make("plain_dagger", 6)])
	var panel: InventoryPanel = _panel(0)
	panel.selected_seed = 6
	panel.handle(GameActions.FACE_SOUTH)
	assert_eq(session.local_character(0).equipment.item_in(ItemCatalog.MAINHAND).seed_value, 6, "a dagger in the mainhand first")
	assert_eq(panel.selected_seed, 5)
	assert_false(panel.offhand)
	panel.handle(GameActions.PRIMARY)
	assert_true(panel.offhand, "R2 switches the hand")
	panel.handle(GameActions.FACE_SOUTH)
	assert_eq(session.local_character(0).equipment.item_in(ItemCatalog.OFFHAND).seed_value, 5, "into the offhand")


func test_the_character_page_asks_for_the_attribute_screens() -> void:
	_join(0, [])
	var panel: InventoryPanel = _panel(0)
	var asked: Array[bool] = []
	panel.character_menu_requested.connect(func() -> void: asked.append(true))
	var closed: Array[bool] = []
	panel.close_requested.connect(func() -> void: closed.append(true))
	panel.handle(GameActions.MODIFIER)
	assert_eq(panel.page, InventoryPanel.Page.CHARACTER, "L1 wraps to the last page")
	panel.handle(GameActions.FACE_SOUTH)
	assert_eq(asked.size(), 1)
	panel.handle(GameActions.DPAD_DOWN)
	panel.handle(GameActions.FACE_SOUTH)
	panel.handle(GameActions.FACE_SOUTH)
	assert_eq(session.local_character(0).gold, 40, "dropped 10 gold")
	panel.handle(GameActions.FACE_EAST)
	assert_eq(closed.size(), 1)


func test_two_players_share_the_screen_and_a_third_waits() -> void:
	for slot: int in 3:
		_join(slot, [])
	var screens: InventoryScreens = InventoryScreens.new()
	screens.session = session
	add_child_autofree(screens)
	assert_true(screens.open(1, null))
	var first: InventoryPanel = screens.panels[1]
	assert_eq(first.anchor_left, 0.0)
	assert_eq(first.anchor_right, 0.5, "the left half")
	assert_not_null(screens.preview(), "the character beside it")
	assert_eq(screens.preview().fighter, session.local_player(1))
	assert_true(screens.open(0, null))
	assert_null(screens.preview(), "the second player takes over the right half")
	assert_eq(screens.panels[0].anchor_left, 0.5)
	assert_eq(screens.open_refusal(2), InventoryScreens.REFUSED_FULL)
	assert_false(screens.open(2, null))
	var closed: Array[int] = []
	screens.closed.connect(func(slot: int) -> void: closed.append(slot))
	screens.panels[1].handle(GameActions.FACE_EAST)
	assert_eq(closed, [1])
	assert_eq(screens.panels[0].anchor_left, 0.0, "the one left takes the left half")
	assert_not_null(screens.preview())
	assert_true(screens.open(2, null), "room again")


func test_item_text_reads_the_change() -> void:
	var me: PlayerFighter = _join(0, [])
	var catalog: ItemCatalog = ItemCatalog.shared()
	var after: Equipment = Equipment.new()
	after.equip(Item.make("worn_boots", 1), &"boots", catalog)
	var lines: PackedStringArray = ItemText.change_lines(me.attribute_totals(), Equipment.new(), after, me.class_def, me.level, catalog)
	assert_true(Array(lines).any(func(line: String) -> bool: return line.begins_with("+") and line.to_lower().contains("move")), str(lines))
	var info: PackedStringArray = ItemText.info_lines(Item.make("steel_straightsword", 2), me.stats, catalog)
	assert_true(Array(info).any(func(line: String) -> bool: return line.contains("level 3") or line.contains("Level 3")), str(info))
