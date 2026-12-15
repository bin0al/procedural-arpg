extends GutTest
## Saves (E12, docs/systems/persistence.md): the sealed envelope (Q35), the character and
## campaign records and their versions, the store over its storage, and SaveSession
## handing out characters and keeping a campaign's regions.

const IV: PackedByteArray = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
const GOLDEN_ENVELOPE: String = "fe035f438dddf1b256f2d14f5fcd2dd45acde2e024a03cef535ecbb3acb87cfd"
## tools/save-tool/test/ reads this same file, so the two decoders agree.
const FIXTURE: String = "res://tests/support/fixture_character.sav"
## The same character, sealed by tools/save-tool/.
const FIXTURE_FROM_TOOL: String = "res://tests/support/fixture_character_tool.sav"
const FIXTURE_ID: String = "0123456789abcdef"


func _fixture_character() -> CharacterSave:
	var character: CharacterSave = CharacterSave.create("Fixture Knight", "knight")
	character.id = FIXTURE_ID
	character.level = 3
	character.xp = 250
	character.attributes = {Stat.MIGHT: 1, Stat.SPIRIT: 1}
	character.gold = 120
	character.revision = 7
	return character


# --- The envelope -----------------------------------------------------------------------

func test_the_envelope_round_trips() -> void:
	# JSON numbers come back as floats.
	var data: Dictionary = {"name": "Ásta", "list": [1.0, 2.5, "three"], "nested": {"ok": true}}
	var opened: SaveEnvelope.Result = SaveEnvelope.open(SaveEnvelope.seal(data))
	assert_true(opened.ok, opened.error)
	assert_eq(JSON.stringify(opened.data, "", true), JSON.stringify(data, "", true))


func test_a_text_editor_sees_nothing() -> void:
	var sealed: PackedByteArray = SaveEnvelope.seal(_fixture_character().to_data())
	var text: String = sealed.get_string_from_ascii()
	for word: String in ["Fixture", "knight", "level", "xp", FIXTURE_ID]:
		assert_false(text.contains(word), "%s doesn't show" % word)
	assert_ne(SaveEnvelope.seal(_fixture_character().to_data()), sealed, "a fresh IV each write")


func test_edits_and_damage_are_caught() -> void:
	var sealed: PackedByteArray = SaveEnvelope.seal(_fixture_character().to_data())
	for i: int in [5, 30, sealed.size() / 2, sealed.size() - 1]:
		var edited: PackedByteArray = sealed.duplicate()
		edited[i] ^= 0x20
		assert_false(SaveEnvelope.open(edited).ok, "a changed byte at %d" % i)
	assert_eq(SaveEnvelope.open(sealed.slice(0, sealed.size() - 16)).error.left(20), "save file is damaged")
	assert_eq(SaveEnvelope.open("{\"name\": \"x\"}".to_utf8_buffer()).error, "not a save file")
	var newer: PackedByteArray = sealed.duplicate()
	newer[4] = SaveEnvelope.VERSION + 1
	assert_string_contains(SaveEnvelope.open(newer).error, "not supported")
	assert_false(SaveEnvelope.open(PackedByteArray()).ok)


func test_golden_envelope() -> void:
	var sealed: PackedByteArray = SaveEnvelope.seal(_fixture_character().to_data(), IV)
	assert_eq(Golden.sha256_hex(sealed), GOLDEN_ENVELOPE)
	assert_eq(FileAccess.get_file_as_bytes(FIXTURE), sealed, "the save tool's fixture is current")
	var from_tool: SaveEnvelope.Result = SaveEnvelope.open(FileAccess.get_file_as_bytes(FIXTURE_FROM_TOOL))
	assert_true(from_tool.ok, "the game opens what the save tool seals: %s" % from_tool.error)
	assert_eq(CharacterSave.parse(from_tool.data).character.to_data(), _fixture_character().to_data())


# --- Records ----------------------------------------------------------------------------

func test_a_character_round_trips() -> void:
	var character: CharacterSave = _fixture_character()
	var modifiers: GenModifiers.Result = GenModifiers.parse([{"type": "room_tag_weight", "tag": "lair", "factor": 2.0}])
	character.modifiers = modifiers.modifiers
	var back: CharacterSave.Result = CharacterSave.parse(SaveEnvelope.open(SaveEnvelope.seal(character.to_data())).data)
	assert_eq(back.error, "")
	assert_eq(back.character.to_data(), character.to_data())


func test_character_errors() -> void:
	var good: Dictionary = _fixture_character().to_data()
	var cases: Dictionary[String, Callable] = {
		"unknown field": func(d: Dictionary) -> void: d["silver"] = 9999,
		"\"gold\" must be": func(d: Dictionary) -> void: d["gold"] = -5,
		"\"id\" must be": func(d: Dictionary) -> void: d["id"] = "../../etc",
		"\"name\" must be": func(d: Dictionary) -> void: d["name"] = "x".repeat(40),
		"\"class\" must name": func(d: Dictionary) -> void: d["class"] = "../knight",
		"\"level\" must be": func(d: Dictionary) -> void: d["level"] = 0,
		"\"xp\" must be": func(d: Dictionary) -> void: d["xp"] = 1.5,
		"\"inventory\" must be": func(d: Dictionary) -> void: d["inventory"] = "sword",
		"inventory entry isn't an item": func(d: Dictionary) -> void: d["inventory"] = [{"item": "sword"}],
		"\"equipment\" must map": func(d: Dictionary) -> void: d["equipment"] = {"helmet": "cap"},
		"\"attributes\" must be": func(d: Dictionary) -> void: d["attributes"] = [1],
		"is not an attribute": func(d: Dictionary) -> void: d["attributes"] = {"luck": 3},
		"attributes.mgt must be": func(d: Dictionary) -> void: d["attributes"] = {"mgt": -1},
		"unknown type": func(d: Dictionary) -> void: d["modifiers"] = [{"type": "gold_rain"}],
		"not a character save": func(d: Dictionary) -> void: d["format"] = "campaign",
		"newer build": func(d: Dictionary) -> void: d["version"] = 99,
		"no valid version": func(d: Dictionary) -> void: d.erase("version"),
	}
	for expected: String in cases:
		var data: Dictionary = good.duplicate(true)
		cases[expected].call(data)
		var result: CharacterSave.Result = CharacterSave.parse(data)
		assert_null(result.character, expected)
		assert_string_contains(result.error, expected)


func test_a_version_1_character_has_spent_no_points() -> void:
	var data: Dictionary = _fixture_character().to_data()
	data["version"] = 1
	data.erase("attributes")
	var result: CharacterSave.Result = CharacterSave.parse(data)
	assert_eq(result.error, "")
	assert_eq(result.character.attributes, {} as Dictionary[StringName, int])
	assert_eq(result.character.gold, 0, "and carries no gold")
	assert_eq(result.character.to_data()["version"], SaveFormat.CURRENT[SaveFormat.CHARACTER])


func test_a_version_2_character_carries_no_gold() -> void:
	var data: Dictionary = _fixture_character().to_data()
	data["version"] = 2
	data.erase("gold")
	var result: CharacterSave.Result = CharacterSave.parse(data)
	assert_eq(result.error, "")
	assert_eq(result.character.gold, 0)
	assert_eq(result.character.level, 3, "the rest stays")


func test_a_version_3_character_carries_no_items() -> void:
	var data: Dictionary = _fixture_character().to_data()
	data["version"] = 3
	data.erase("inventory")
	data.erase("equipment")
	data["gear"] = []
	var result: CharacterSave.Result = CharacterSave.parse(data)
	assert_eq(result.error, "")
	assert_eq(result.character.inventory.size(), 0)
	assert_true(result.character.equipment.is_empty())
	assert_eq(result.character.gold, 120, "the rest stays")


func test_items_round_trip_in_a_character() -> void:
	var character: CharacterSave = _fixture_character()
	character.inventory.append(Item.make("iron_straightsword", 1234567890123456789))
	var cap: Item = Item.make("leather_cap", 77)
	cap.affixes = ["grave_fragment"]
	character.equipment.slots[&"helmet"] = cap
	var back: CharacterSave.Result = CharacterSave.parse(SaveEnvelope.open(SaveEnvelope.seal(character.to_data())).data)
	assert_eq(back.error, "")
	assert_eq(back.character.to_data(), character.to_data())
	assert_eq(back.character.inventory_item(1234567890123456789).item_id, "iron_straightsword")
	assert_eq(back.character.equipment.item_in(&"helmet").affixes, ["grave_fragment"])


func test_old_versions_upgrade_step_by_step() -> void:
	var data: Dictionary = {"format": "character", "version": 1, "hp": 10}
	var steps: Array = [
		func(d: Dictionary) -> String:
			d["health"] = d["hp"]
			d.erase("hp")
			return "",
		func(d: Dictionary) -> String:
			d["health"] *= 2
			return "",
	]
	# As a build that reads version 3 would.
	assert_eq(SaveFormat.upgrade(data, "character", steps, 3), "")
	assert_eq(data, {"format": "character", "version": 3, "health": 20})


func test_a_campaign_round_trips_with_full_seeds() -> void:
	var campaign: CampaignSave = CampaignSave.create("Long Road", 0x7FFF_FFFF_FFFF_FFF1, "forest_test", "village_a")
	campaign.owner = FIXTURE_ID
	campaign.quests["find_the_well"] = "started"
	campaign.fast_travel.append("village_a")
	var record: CampaignSave.RegionRecord = campaign.region_record("forest_test", GenModifiers.new())
	record.explored = "abc="
	campaign.respawn.town = "village_a"
	campaign.respawn.town_arrival = "forest_test"
	campaign.respawn.checkpoint_region = "forest_test"
	campaign.respawn.checkpoint = 2
	var back: CampaignSave.Result = CampaignSave.parse(SaveEnvelope.open(SaveEnvelope.seal(campaign.to_data())).data)
	assert_eq(back.error, "")
	assert_eq(back.campaign.world_seed, 0x7FFF_FFFF_FFFF_FFF1, "63-bit seeds survive JSON")
	assert_eq(back.campaign.regions["forest_test"].seed_value, record.seed_value)
	assert_eq(back.campaign.respawn.checkpoint, 2)
	assert_eq(back.campaign.to_data(), campaign.to_data())


func test_a_version_1_campaign_has_reached_nowhere_to_respawn() -> void:
	var data: Dictionary = CampaignSave.create("Old Road", 9, "forest_test", "village_a").to_data()
	data["version"] = 1
	data.erase("respawn")
	var result: CampaignSave.Result = CampaignSave.parse(data)
	assert_eq(result.error, "")
	assert_eq(result.campaign.respawn.town, "")
	assert_eq(result.campaign.respawn.checkpoint, -1)
	assert_eq(result.campaign.to_data()["version"], 2)
	data["version"] = 2
	data["respawn"] = {"town": "village_a", "town_arrival": "", "checkpoint_region": "", "checkpoint": -3}
	assert_string_contains(CampaignSave.parse(data).error, "respawn: \"checkpoint\" must be")


func test_a_regions_seed_derives_from_the_world_and_stays() -> void:
	var campaign: CampaignSave = CampaignSave.create("A", 5, "forest_test", "village_a")
	var first: int = campaign.region_record("forest_test", GenModifiers.new()).seed_value
	var lair: GenModifiers = GenModifiers.parse([{"type": "room_tag_weight", "tag": "lair", "factor": 4.0}]).modifiers
	var again: CampaignSave.RegionRecord = campaign.region_record("forest_test", lair)
	assert_eq(again.seed_value, first)
	assert_true(again.modifiers.is_empty(), "keeps the modifiers it was first made with")
	assert_eq(first, Seeds.derive_named(5, "campaign.region.forest_test"))
	assert_ne(campaign.region_record("village_b", lair).seed_value, first)


func test_explored_maps_encode() -> void:
	var explored: ExploredMap = ExploredMap.new(Vector2i(64, 48))
	explored.reveal(Vector2(20, 20))
	var copy: ExploredMap = ExploredMap.new(Vector2i(64, 48))
	assert_true(copy.decode(explored.encode()))
	assert_eq(copy.seen, explored.seen)
	assert_false(ExploredMap.new(Vector2i(80, 48)).decode(explored.encode()), "another region's doesn't fit")
	assert_false(copy.decode("not base64 at all"))


# --- The store --------------------------------------------------------------------------

func test_the_store_keeps_characters_and_campaigns_apart() -> void:
	var store: SaveStore = SaveStore.new(MemoryStorage.new())
	var alice: CharacterSave = CharacterSave.create("Alice", "ranger")
	var bram: CharacterSave = CharacterSave.create("bram", "knight")
	assert_eq(store.save_character(alice), OK)
	assert_eq(store.save_character(bram), OK)
	assert_eq(store.save_character(CharacterSave.unsaved("knight")), OK, "stand-ins aren't written")
	var campaign: CampaignSave = CampaignSave.create("Long Road", 9, "forest_test", "village_a")
	assert_eq(store.save_campaign(campaign), OK)
	var names: PackedStringArray = PackedStringArray()
	for character: CharacterSave in store.characters():
		names.append(character.name)
	assert_eq(names, PackedStringArray(["Alice", "bram"]))
	assert_eq(store.find_character("BRAM").id, bram.id)
	assert_eq(store.find_campaign("long road").world_seed, 9)
	assert_eq(store.campaigns().size(), 1)
	assert_null(store.load_campaign(alice.id).campaign, "a character isn't a campaign")
	assert_eq(store.delete_character(alice.id), OK)
	assert_null(store.find_character("alice"))


func test_a_damaged_save_is_reported_not_loaded() -> void:
	var storage: MemoryStorage = MemoryStorage.new()
	var store: SaveStore = SaveStore.new(storage)
	var alice: CharacterSave = CharacterSave.create("Alice", "ranger")
	store.save_character(alice)
	var path: String = "characters/%s.sav" % alice.id
	storage.files[path][40] ^= 1
	var result: CharacterSave.Result = store.load_character(alice.id)
	assert_null(result.character)
	assert_string_contains(result.error, "damaged")
	var errors: PackedStringArray = PackedStringArray()
	assert_eq(store.characters(errors).size(), 0)
	assert_eq(errors.size(), 1)


func test_files_on_disk_keep_the_previous_copy() -> void:
	var root: String = "user://test_saves_%d" % Time.get_ticks_usec()
	var storage: UserDirStorage = UserDirStorage.new(root)
	var store: SaveStore = SaveStore.new(storage)
	var alice: CharacterSave = CharacterSave.create("Alice", "ranger")
	assert_eq(store.save_character(alice), OK)
	alice.xp = 50
	assert_eq(store.save_character(alice), OK)
	var path: String = root.path_join("characters/%s.sav" % alice.id)
	assert_true(FileAccess.file_exists(path + ".bak"))
	assert_false(FileAccess.file_exists(path + ".tmp"))
	assert_eq(store.load_character(alice.id).character.xp, 50)
	# A damaged newest copy falls back to the one before it.
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	bytes[bytes.size() - 1] ^= 1
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	assert_eq(store.load_character(alice.id).character.xp, 0)
	assert_eq(storage.list("characters"), PackedStringArray(["%s.sav" % alice.id]))
	assert_eq(storage.write("../escape.sav", PackedByteArray([1])), ERR_INVALID_PARAMETER)
	assert_eq(store.delete_character(alice.id), OK)
	assert_eq(storage.list("characters").size(), 0)
	DirAccess.remove_absolute(root.path_join("characters"))
	DirAccess.remove_absolute(root)


# --- SaveSession ------------------------------------------------------------------------

func _save_session(storage: MemoryStorage, args: PackedStringArray) -> SaveSession:
	var saves: SaveSession = SaveSession.new(SaveStore.new(storage))
	add_child_autofree(saves)
	assert_eq(saves.configure(args, "forest_test", "village_a"), PackedStringArray())
	return saves


func test_a_campaign_keeps_its_owner_and_its_region() -> void:
	var storage: MemoryStorage = MemoryStorage.new()
	var first: SaveSession = _save_session(storage, ["--campaign=Long Road", "--world-seed=42", "--character=Alice", "--character=Bram"])
	var alice: CharacterSave = first.character_for(0, "ranger")
	var bram: CharacterSave = first.character_for(1, "knight")
	assert_eq([alice.name, alice.class_id, bram.name], ["Alice", "ranger", "Bram"])
	assert_eq(first.campaign.owner, alice.id, "the first character to play it owns it")
	assert_true(first.character_for(2, "scholar").saved == false, "past the names, a stand-in")
	var ticket: RegionTicket = first.start_ticket(GenModifiers.new())
	var explored: ExploredMap = ExploredMap.new(Vector2i(64, 48))
	first.track_explored("forest_test", explored)
	explored.reveal(Vector2(30, 30))
	first.save_campaign()
	# Next time, Bram asks first: the owner still takes the first place.
	var second: SaveSession = _save_session(storage, ["--campaign=long road", "--character=Bram"])
	assert_eq(second.campaign.world_seed, 42)
	assert_eq(second.character_for(0, "knight").id, alice.id)
	assert_eq(second.character_for(1, "knight").id, bram.id)
	assert_eq(second.start_ticket(GenModifiers.new()).seed_value, ticket.seed_value)
	var restored: ExploredMap = ExploredMap.new(Vector2i(64, 48))
	second.track_explored("forest_test", restored)
	assert_eq(restored.seen, explored.seen, "what they saw is still seen")


func test_saves_follow_the_hosts_changes() -> void:
	var storage: MemoryStorage = MemoryStorage.new()
	var saves: SaveSession = _save_session(storage, ["--character=Alice"])
	var alice: CharacterSave = saves.character_for(0, "knight")
	assert_false(saves.persistent, "no saved campaign without --campaign")
	alice.class_id = "barbarian"
	alice.revision += 1
	saves.on_character_changed(0, alice)
	assert_eq(saves.store.find_character("alice").class_id, "barbarian")
	assert_eq(storage.list("campaigns").size(), 0)


func test_a_guest_doesnt_save_the_campaign() -> void:
	var storage: MemoryStorage = MemoryStorage.new()
	var saves: SaveSession = _save_session(storage, ["--campaign=Solo"])
	saves.hosting = false
	saves.save_campaign()
	assert_eq(storage.list("campaigns").size(), 0)
