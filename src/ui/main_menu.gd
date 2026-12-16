class_name MainMenu
extends Control
## The main menu (E16, Q21): single-player or multiplayer, and settings.
##
## - Single-player: pick a saved campaign, which plays as the character that started
##   it, or start a new one: choose or make a character, then name the campaign.
## - Multiplayer → Host: the same, with the session opened to friends at once.
## - Multiplayer → Join: choose or make a character, then type the host's code.
##
## The device that makes the last choice plays first in the game. Emits `launch_chosen`
## with a GameLaunch; Main starts the game.

signal launch_chosen(launch: GameLaunch)

const TITLE: String = "Procedural ARPG"

## Where a new campaign starts: a region, and the exit there toward this destination.
@export var start_region: String = "village_a"
@export var start_arrival: String = "forest_test"

var store: SaveStore = null
## Shown on the first page, e.g. why the last session ended.
var message: String = ""
var stack: MenuStack
## The device that last pressed something here: it plays first.
var device: int = LocalPlayers.KEYBOARD_MOUSE


func _ready() -> void:
	GameActions.install_ui()  # A chooses and B goes back on a controller.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = MenuTheme.get_theme()
	if store == null:
		store = SaveStore.new()
	var backdrop: ColorRect = ColorRect.new()
	backdrop.color = Color(0.04, 0.07, 0.06)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var heading: Label = Label.new()
	heading.text = TITLE
	heading.add_theme_font_size_override("font_size", 46)
	heading.set_anchors_preset(Control.PRESET_CENTER_TOP)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.offset_left = -400.0
	heading.offset_right = 400.0
	heading.offset_top = 36.0
	add_child(heading)
	var build: Label = Label.new()
	build.text = "build %s" % BuildInfo.describe()
	build.add_theme_color_override("font_color", MenuTheme.DIM)
	build.add_theme_font_size_override("font_size", 14)
	build.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	build.offset_left = 16.0
	build.offset_top = -30.0
	add_child(build)
	stack = MenuStack.new()
	stack.dim.color = Color.TRANSPARENT
	add_child(stack)
	stack.push(_root_page())


func _input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo():
		var from: int = LocalPlayers.device_of(event)
		if from != LocalPlayers.NO_DEVICE:
			device = from


static func can_network() -> bool:
	return EnetTransport.new("0.0.0.0", JoinCode.DEFAULT_PORT).is_available()


func _root_page() -> MenuPage:
	var page: MenuPage = MenuPage.new("", message)
	page.title.visible = false
	page.add_button("Single-player", func() -> void: stack.push(_campaigns_page(false)))
	page.add_button("Multiplayer", func() -> void: stack.push(_multiplayer_page()))
	page.add_button("Settings", func() -> void: stack.push(SettingsPage.make(stack, Settings)))
	if not OS.has_feature("web"):
		page.add_button("Quit", func() -> void: get_tree().quit())
	page.on_cancel = func() -> void: pass
	return page


func _multiplayer_page() -> MenuPage:
	var online: bool = can_network()
	var page: MenuPage = MenuPage.new("Multiplayer", "" if online else "Playing with friends isn't in the browser build yet: use a desktop build.")
	page.add_button("Host", func() -> void: stack.push(_campaigns_page(true)), online)
	page.add_button("Join", func() -> void:
		stack.push(SaveMenus.character_page(stack, store, "Join as", PackedStringArray(), true, _ask_code)), online)
	return page


## The saved campaigns, newest first, and "New campaign".
func _campaigns_page(hosting: bool) -> MenuPage:
	var page: MenuPage = MenuPage.new("Host a game" if hosting else "Single-player",
		"Friends join with the code shown in the pause menu once you're in." if hosting else "")
	var errors: PackedStringArray = PackedStringArray()
	for campaign: CampaignSave in store.campaigns(errors):
		var owner: CharacterSave = null
		if not campaign.owner.is_empty():
			owner = store.load_character(campaign.owner).character
		page.add_button(SaveMenus.campaign_label(campaign, owner), _launch.bind(campaign, owner, hosting), owner != null)
	page.add_button("New campaign", func() -> void:
		stack.push(SaveMenus.character_page(stack, store, "Who starts it?", PackedStringArray(), true, _name_campaign.bind(hosting))))
	if not errors.is_empty():
		page.set_note("Some saves couldn't be read: %s" % "; ".join(errors))
	return page


func _name_campaign(owner: CharacterSave, hosting: bool) -> void:
	var entry: TextEntry = TextEntry.new("Name the campaign", TextEntry.Kind.NAME, CampaignSave.NAME_MAX, "%s's campaign" % owner.name)
	entry.validate = func(text: String) -> String:
		return "There's already a campaign called %s" % text if store.find_campaign(text) != null else ""
	entry.on_done = func(text: String) -> void:
		var campaign: CampaignSave = CampaignSave.create(text, CampaignSave.random_world_seed(), start_region, start_arrival)
		campaign.owner = owner.id
		var error: Error = store.save_campaign(campaign)
		if error != OK:
			entry.set_note("Couldn't save the campaign: %s" % error_string(error))
			return
		_launch(campaign, owner, hosting)
	stack.push(entry)


func _ask_code(joiner: CharacterSave) -> void:
	var entry: TextEntry = TextEntry.new("Host's code", TextEntry.Kind.CODE, 64, "", "Joining as %s" % joiner.name)
	entry.validate = func(text: String) -> String:
		return "" if JoinCode.decode(text) != null else "That isn't a whole join code: check it with the host"
	entry.on_done = func(text: String) -> void:
		var chosen: GameLaunch = GameLaunch.join(text, joiner, device)
		chosen.store = store
		launch_chosen.emit(chosen)
	stack.push(entry)


func _launch(campaign: CampaignSave, owner: CharacterSave, hosting: bool) -> void:
	var chosen: GameLaunch = GameLaunch.play(campaign, owner, device, hosting)
	chosen.store = store
	launch_chosen.emit(chosen)
