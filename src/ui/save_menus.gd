class_name SaveMenus
extends RefCounted
## Menu pages for picking and making saves (E16, Q21), shared by the main menu and the
## in-game picker a local player gets when they press Start to join: choose a saved
## character, or make one (a name, then a class).

## The classes a new character can take, in menu order.
const CLASS_IDS: PackedStringArray = ["knight", "barbarian", "scholar", "ranger"]


## Saved characters to choose from, except `taken` (ids already in the session), and
## "New character". `on_chosen` gets the CharacterSave. `keyboard`: this machine's
## keyboard types into the name field.
static func character_page(stack: MenuStack, store: SaveStore, page_title: String, taken: PackedStringArray, keyboard: bool, on_chosen: Callable) -> MenuPage:
	var page: MenuPage = MenuPage.new(page_title)
	var errors: PackedStringArray = PackedStringArray()
	for character: CharacterSave in store.characters(errors):
		var label: String = "%s  ·  %s, level %d" % [character.name, class_label(character.class_id), character.level]
		if taken.has(character.id):
			page.add_button(label + "  (playing)", func() -> void: pass, false)
		else:
			page.add_button(label, on_chosen.bind(character))
	page.add_button("New character", func() -> void: new_character(stack, store, keyboard, on_chosen))
	if not errors.is_empty():
		page.set_note("Some saves couldn't be read: %s" % "; ".join(errors))
	return page


## Pushes the name entry, then the class choice; the new character is saved before
## `on_chosen` gets it.
static func new_character(stack: MenuStack, store: SaveStore, keyboard: bool, on_chosen: Callable) -> void:
	var entry: TextEntry = TextEntry.new("Name your character", TextEntry.Kind.NAME, CharacterSave.NAME_MAX)
	entry.keyboard = keyboard
	entry.validate = func(text: String) -> String:
		return "There's already a character called %s" % text if store.find_character(text) != null else ""
	entry.on_done = func(text: String) -> void:
		var classes: MenuPage = MenuPage.new("Choose a class", text)
		for class_id: String in CLASS_IDS:
			var def: PlayerClassDef = load(CharacterSave.CLASS_DIR.path_join(class_id + ".tres")) as PlayerClassDef
			var button: Button = classes.add_button("%s  ·  HP %d, MP %d, defense %d%%" % [def.display_name, roundi(def.max_hp), roundi(def.max_mp), roundi(def.defense * 100.0)], func() -> void:
				var made: CharacterSave = CharacterSave.create(text, class_id)
				var error: Error = store.save_character(made)
				if error != OK:
					classes.set_note("Couldn't save %s: %s" % [text, error_string(error)])
					return
				stack.pop()  # The class page; the name entry goes with it below.
				stack.pop()
				on_chosen.call(made))
			button.add_theme_color_override("font_color", def.color.lerp(MenuTheme.TEXT, 0.35))
		stack.push(classes)
	stack.push(entry)


static func class_label(class_id: String) -> String:
	var path: String = CharacterSave.CLASS_DIR.path_join(class_id + ".tres")
	if not ResourceLoader.exists(path):
		return class_id.capitalize()
	return (load(path) as PlayerClassDef).display_name


## A campaign's line in a list: its name, its owner and where it is.
static func campaign_label(campaign: CampaignSave, owner: CharacterSave) -> String:
	var who: String = owner.name if owner != null else "its character is missing"
	return "%s  ·  %s, %s" % [campaign.name, who, campaign.region.capitalize()]
