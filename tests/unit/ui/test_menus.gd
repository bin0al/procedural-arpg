extends GutTest
## The UI shell (E16): launches, settings, the on-screen keyboard, menu pages and the
## main menu's flows, with saves in memory.


func _store() -> SaveStore:
	return SaveStore.new(MemoryStorage.new())


## Presses the button on the stack's top page whose text starts with `text`.
func _press(stack: MenuStack, text: String) -> void:
	var button: Button = _button(stack, text)
	assert_not_null(button, "a \"%s\" button on %s" % [text, stack.top().name])
	if button != null:
		assert_false(button.disabled, "\"%s\" can be pressed" % text)
		button.pressed.emit()


func _button(stack: MenuStack, text: String) -> Button:
	return _find_button(stack.top(), text)


func _find_button(node: Node, text: String) -> Button:
	for child: Node in node.get_children():
		var button: Button = child as Button
		if button != null and button.text.begins_with(text):
			return button
		var inner: Button = _find_button(child, text)
		if inner != null:
			return inner
	return null


func test_launch_flags() -> void:
	assert_false(GameLaunch.wants_game(PackedStringArray()), "no flags: the main menu")
	assert_false(GameLaunch.wants_game(PackedStringArray(["--no-dither", "--map=full"])), "look flags alone don't skip it")
	assert_true(GameLaunch.wants_game(PackedStringArray(["--demo"])))
	assert_true(GameLaunch.wants_game(PackedStringArray(["--campaign=Test"])))
	assert_false(GameLaunch.wants_game(PackedStringArray(["--campaign"])), "a flag needs its value")
	var launch: GameLaunch = GameLaunch.from_args(PackedStringArray(["--join=ABCD-EFGH", "--port=7000", "--no-upnp"]))
	assert_eq(launch.join_code, "ABCD-EFGH")
	assert_eq(launch.port, 7000)
	assert_false(launch.upnp)
	assert_false(launch.host)
	assert_false(launch.from_menu)


func test_settings_round_trip_and_survive_junk() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.storage = MemoryStorage.new()
	settings.volumes[&"SFX"] = 0.4
	settings.fullscreen = true
	assert_eq(settings.save(), OK)
	var other: GameSettings = GameSettings.new()
	other.storage = settings.storage
	other.load_saved()
	assert_almost_eq(other.volumes[&"SFX"], 0.4, 0.001)
	assert_true(other.fullscreen)
	assert_eq(other.read_data({"volumes": {"Master": "loud", "UI": 3}, "fullscreen": 1}).size(), 2, "two problems")
	assert_eq(other.volumes[&"Master"], GameSettings.DEFAULT_VOLUME, "a bad value falls back")
	assert_eq(other.volumes[&"UI"], 1.0, "and a big one is clamped")
	assert_false(other.fullscreen)
	assert_eq(other.read_data("junk").size(), 1)
	settings.free()
	other.free()


func test_text_entry_types_names_and_codes() -> void:
	var name_entry: TextEntry = TextEntry.new("Name", TextEntry.Kind.NAME, 8)
	add_child_autofree(name_entry)
	for character: String in ["b", "r", "a", "m", " ", " ", "o", "x", "x", "x", "x"]:
		name_entry._type(name_entry._cased(character) if character != " " else " ")
	assert_eq(name_entry.value(), "Bram Oxx", "capitals after spaces, one space, at most 8")
	var done: Array[String] = []
	var code: TextEntry = TextEntry.new("Code", TextEntry.Kind.CODE, 64)
	add_child_autofree(code)
	code.on_done = func(text: String) -> void: done.append(text)
	code.validate = func(text: String) -> String: return "" if text.length() > 4 else "too short"
	for character: String in "ab1cIx9":
		code._type(character)
	assert_eq(code.value(), "AB1C-X9", "upper case, Crockford letters only, in groups")
	code._delete()
	code._submit()
	assert_eq(done, ["AB1C-X"])
	var short: TextEntry = TextEntry.new("Code", TextEntry.Kind.CODE, 64)
	add_child_autofree(short)
	short.validate = code.validate
	short._type("A")
	short._submit()
	assert_eq(short.note.text, "too short")


func test_the_stack_goes_back_and_keeps_focus() -> void:
	var stack: MenuStack = MenuStack.new()
	add_child_autofree(stack)
	var first: MenuPage = MenuPage.new("First")
	first.add_button("One", func() -> void: pass)
	var two: Button = first.add_button("Two", func() -> void: pass)
	first.add_button("Disabled", func() -> void: pass, false)
	stack.push(first)
	await wait_process_frames(2)
	assert_eq(get_viewport().gui_get_focus_owner().get("text"), "One", "focus starts on the first control")
	two.grab_focus()
	var second: MenuPage = MenuPage.new("Second")
	second.add_button("Disabled", func() -> void: pass, false)
	second.add_button("Back", stack.pop)
	stack.push(second)
	await wait_process_frames(2)
	assert_eq(get_viewport().gui_get_focus_owner().get("text"), "Back", "disabled controls are skipped")
	var emptied: Array[bool] = []
	stack.emptied.connect(func() -> void: emptied.append(true))
	stack.pop()
	await wait_process_frames(2)
	assert_eq(get_viewport().gui_get_focus_owner(), two, "back where it was")
	stack.pop()
	assert_eq(emptied, [true])
	assert_false(stack.visible)


func test_a_new_campaign_from_the_main_menu() -> void:
	var menu: MainMenu = MainMenu.new()
	menu.store = _store()
	add_child_autofree(menu)
	var launches: Array[GameLaunch] = []
	menu.launch_chosen.connect(func(launch: GameLaunch) -> void: launches.append(launch))
	menu.device = 2
	_press(menu.stack, "Single-player")
	_press(menu.stack, "New campaign")
	_press(menu.stack, "New character")
	var entry: TextEntry = menu.stack.top() as TextEntry
	entry.text = "Bram"
	_press(menu.stack, "Done")
	_press(menu.stack, "Barbarian")
	var naming: TextEntry = menu.stack.top() as TextEntry
	assert_eq(naming.value(), "Bram's campaign", "a campaign name to start from")
	_press(menu.stack, "Done")
	assert_eq(launches.size(), 1)
	var launch: GameLaunch = launches[0]
	assert_true(launch.from_menu)
	assert_false(launch.host)
	assert_eq(launch.device, 2, "the device that chose plays first")
	assert_eq(launch.character.name, "Bram")
	assert_eq(launch.character.class_id, "barbarian")
	assert_eq(launch.campaign.owner, launch.character.id)
	assert_not_null(menu.store.find_campaign("Bram's campaign"), "the campaign is saved")
	assert_not_null(menu.store.find_character("Bram"), "and so is the character")


func _pad(button: JoyButton, device: int) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.device = device
		event.button_index = button
		event.pressed = pressed
		get_viewport().push_input(event)


func test_a_controller_chooses_and_goes_back_in_the_main_menu() -> void:
	# Through real input, not the buttons' signals: Godot's ui_accept and ui_cancel have
	# no gamepad buttons by default.
	var menu: MainMenu = MainMenu.new()
	menu.store = _store()
	add_child_autofree(menu)
	await wait_process_frames(2)
	assert_eq(menu.stack.depth(), 1)
	_pad(JOY_BUTTON_A, 1)
	await wait_process_frames(2)
	assert_eq(menu.stack.depth(), 2, "A chooses Single-player")
	assert_eq(menu.stack.top().title.text, "Single-player")
	assert_eq(menu.device, 1, "the controller that chose plays first")
	_pad(JOY_BUTTON_B, 1)
	await wait_process_frames(2)
	assert_eq(menu.stack.depth(), 1, "B goes back")
	GameActions.install_ui()
	assert_eq(InputMap.action_get_events(&"ui_accept").filter(func(e: InputEvent) -> bool: return e is InputEventJoypadButton).size(), 1, "installing again adds nothing")


func test_saved_campaigns_and_names_taken() -> void:
	var store: SaveStore = _store()
	var owner: CharacterSave = CharacterSave.create("Cass", "scholar")
	store.save_character(owner)
	var campaign: CampaignSave = CampaignSave.create("Old Road", 9, "village_a", "forest_test")
	campaign.owner = owner.id
	store.save_campaign(campaign)
	var orphan: CampaignSave = CampaignSave.create("Lost", 9, "village_a", "forest_test")
	orphan.owner = SaveFormat.new_id()
	store.save_campaign(orphan)
	var menu: MainMenu = MainMenu.new()
	menu.store = store
	add_child_autofree(menu)
	var launches: Array[GameLaunch] = []
	menu.launch_chosen.connect(func(launch: GameLaunch) -> void: launches.append(launch))
	_press(menu.stack, "Single-player")
	assert_true(_button(menu.stack, "Lost").disabled, "a campaign whose character is gone can't be played")
	_press(menu.stack, "New campaign")
	_press(menu.stack, "New character")
	var entry: TextEntry = menu.stack.top() as TextEntry
	entry.text = "cass"
	_press(menu.stack, "Done")
	assert_string_contains(entry.note.text, "already a character", "names are unique")
	menu.stack.pop()
	menu.stack.pop()
	_press(menu.stack, "Old Road")
	assert_eq(launches.size(), 1)
	assert_eq(launches[0].character.id, owner.id, "a campaign plays as its owner")


func test_the_character_menu_after_a_level_up() -> void:
	var world: CombatWorld = CombatWorld.new()
	add_child_autofree(world)
	var session: GameSession = GameSession.new()
	add_child_autofree(session)
	session.attach(world)
	session.join_local_player(0, load("res://data/combat/classes/knight.tres") as PlayerClassDef)
	var fighter: PlayerFighter = session.local_player(0)
	var table: ProgressionTable = ProgressionTable.shared()
	session.grant_xp(fighter, table.xp_to_next(1) + table.xp_to_next(2))
	var stack: MenuStack = MenuStack.new()
	add_child_autofree(stack)
	var closed: Array[bool] = []
	var close: Callable = func() -> void: closed.append(true)
	stack.push(CharacterMenus.open_page(stack, session, 0, close))
	assert_eq(stack.top().title.text, "Attributes", "unspent points open the attribute screen first")
	assert_true(_button(stack, "Confirm").disabled, "nothing to confirm yet")
	_press(stack, "Might")
	_press(stack, "Wit")
	_press(stack, "Wit")
	assert_string_contains(stack.top().note.text, "0 points to spend", "a third point isn't there")
	_press(stack, "Clear")
	_press(stack, "Might")
	_press(stack, "Might")
	_press(stack, "Confirm")
	assert_eq(fighter.attribute_points, {Stat.MIGHT: 2} as Dictionary[StringName, int])
	assert_eq(stack.top().title.text, "Skills", "then the skills screen")
	_press(stack, "Done")
	assert_eq(closed, [true])
	stack.clear()
	stack.push(CharacterMenus.open_page(stack, session, 0, close))
	assert_eq(stack.top().title.text, fighter.player_name, "with nothing to spend, Start opens the summary")
	_press(stack, "Attributes")
	assert_true(_button(stack, "Might").get_child(0) is Label)
	assert_eq((_button(stack, "Might").get_child(0) as Label).text, "5", "the Knight's 3 plus 2 spent")
