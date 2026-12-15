class_name SaveSession
extends Node
## What one machine's play session saves (E12): its campaign, when it hosts one, and
## the characters its local players play. The game asks it which character a joining
## player plays and which region tickets (seed and modifiers) the party travels with
## (E13); it writes characters as the host sends their new revisions
## (GameSession.character_changed) and the campaign every AUTOSAVE_SECONDS, on travel,
## and when the game closes. XP changes a character with every kill, so a character
## written less than CHARACTER_SAVE_SECONDS ago waits until then (or the game closes).
##
## Until the menus (E16), the command line picks them:
##   --campaign=NAME      play the campaign called NAME, making it if there's none
##   --world-seed=N       a new campaign's world seed (otherwise random; DEV_WORLD_SEED
##                        without --campaign)
##   --region=ID          where a new campaign (or an unsaved session) starts
##   --region-seed=N      the starting region's seed, in an unsaved session (dev)
##   --character=NAME     (repeatable) characters for local players in join order,
##                        made with the player's default class if there's none
## Without --campaign the session still keeps a campaign, so regions keep their seeds
## when the party comes back, but never writes it. Without --character a player plays a
## stand-in that isn't saved. A saved campaign's owner (Q21) is the first character to
## play it, and always takes the first local player's place after that.

const AUTOSAVE_SECONDS: float = 30.0
## The least time between two writes of one character.
const CHARACTER_SAVE_SECONDS: float = 5.0
## An unsaved session's world seed: the same regions every dev run.
const DEV_WORLD_SEED: int = 20261211

var store: SaveStore
## The campaign this machine hosts: a saved one with --campaign, else kept in memory.
var campaign: CampaignSave = null
## The campaign is written to the store (--campaign).
var persistent: bool = false
## True while this machine hosts its own campaign (it stops when it joins a friend's).
var hosting: bool = true
## Characters still to hand out, in join order (names, from --character).
var _names: PackedStringArray = PackedStringArray()
var _region: CampaignSave.RegionRecord = null
var _explored: ExploredMap = null
## The region _explored maps, so it's only ever saved into that region's record.
var _explored_for: String = ""
## --region-seed: the starting region's seed in an unsaved session, or -1.
var _start_seed: int = -1
var _since_save: float = 0.0
## The campaign's owner has been handed out this session.
var _owner_playing: bool = false
## Character id -> seconds since it was last written, while that's under
## CHARACTER_SAVE_SECONDS.
var _character_age: Dictionary[String, float] = {}
## Character id -> its newest revision, waiting for its turn to be written.
var _pending: Dictionary[String, CharacterSave] = {}
## Character id -> its items as last written (CharacterSave.items_signature()).
var _items_written: Dictionary[String, String] = {}


func _init(save_store: SaveStore = null) -> void:
	store = save_store if save_store != null else SaveStore.new()


## Reads --campaign, --world-seed and --character. `start_region` and `start_arrival`
## are where a new campaign begins. Returns errors (a damaged or unreadable save).
func configure(args: PackedStringArray, start_region: String, start_arrival: String) -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var campaign_name: String = ""
	var world_seed: int = -1
	for arg: String in args:
		if arg.begins_with("--campaign="):
			campaign_name = arg.trim_prefix("--campaign=").strip_edges()
		elif arg.begins_with("--world-seed="):
			world_seed = maxi(0, arg.trim_prefix("--world-seed=").to_int())
		elif arg.begins_with("--character="):
			_names.append(arg.trim_prefix("--character=").strip_edges())
		elif arg.begins_with("--region="):
			start_region = arg.trim_prefix("--region=").strip_edges()
		elif arg.begins_with("--region-seed="):
			_start_seed = maxi(0, arg.trim_prefix("--region-seed=").to_int())
	if campaign_name.is_empty():
		campaign = CampaignSave.create("Unsaved", world_seed if world_seed >= 0 else DEV_WORLD_SEED, start_region, start_arrival)
		return errors
	persistent = true
	var found: CampaignSave = store.find_campaign(campaign_name)
	if found == null:
		store.campaigns(errors)
		if world_seed < 0:
			world_seed = CampaignSave.random_world_seed()
		found = CampaignSave.create(campaign_name, world_seed, start_region, start_arrival)
		print("New campaign \"%s\", world seed %d" % [found.name, found.world_seed])
	campaign = found
	return errors


## Plays `saved`, a campaign the main menu chose (E16), and writes it.
func use_campaign(saved: CampaignSave) -> void:
	campaign = saved
	persistent = true


## `character` plays for this machine (the menus chose it): when it's the campaign's
## owner, character_for() won't hand the owner out again, and a campaign without an
## owner takes it.
func claim(character: CharacterSave) -> void:
	if not persistent or not character.saved:
		return
	if campaign.owner.is_empty():
		campaign.owner = character.id
		save_campaign()
	if campaign.owner == character.id:
		_owner_playing = true


## The character the next local player to join (in `slot`) plays. `default_class` is
## the class a new one starts as. A campaign's owner comes first.
func character_for(slot: int, default_class: String) -> CharacterSave:
	if persistent and not campaign.owner.is_empty() and not _owner_playing:
		var owned: CharacterSave.Result = store.load_character(campaign.owner)
		if owned.character != null:
			_owner_playing = true
			if not _names.is_empty() and _names[0].to_lower() == owned.character.name.to_lower():
				_names.remove_at(0)
			return owned.character
		push_warning("Campaign %s: its owner can't be loaded (%s)" % [campaign.name, owned.error])
	if _names.is_empty():
		return CharacterSave.unsaved(default_class, slot)
	var wanted: String = _names[0]
	_names.remove_at(0)
	var character: CharacterSave = store.find_character(wanted)
	if character == null:
		character = CharacterSave.create(wanted, default_class)
		store.save_character(character)
		print("New character \"%s\" (%s)" % [character.name, character.class_id])
	if persistent and campaign.owner.is_empty():
		campaign.owner = character.id
		_owner_playing = true
		save_campaign()
	return character


## Writes a new revision the host sent back for one of this machine's characters, or
## keeps it for a moment if that character was written very recently. A change to its
## items is written at once: a picked-up item that only lived in memory could be lost
## with the game, and the host has already let it go (E11).
func on_character_changed(_slot: int, character: CharacterSave) -> void:
	if not character.saved:
		return
	var items: String = character.items_signature()
	if _character_age.has(character.id) and _items_written.get(character.id, items) == items:
		_pending[character.id] = character
		return
	_write_character(character)


## Writes every character still waiting.
func flush_characters() -> void:
	for character: CharacterSave in _pending.values():
		_write_character(character)
	_pending.clear()


func _write_character(character: CharacterSave) -> void:
	_character_age[character.id] = 0.0
	_pending.erase(character.id)
	_items_written[character.id] = character.items_signature()
	var error: Error = store.save_character(character)
	if error != OK:
		push_warning("Couldn't save %s: %s" % [character.name, error_string(error)])


## The ticket for where the campaign is: its region (made on first visit with
## `generation`, the modifiers in force) and arrival.
func start_ticket(generation: GenModifiers) -> RegionTicket:
	var fresh: bool = not campaign.regions.has(campaign.region)
	var record: CampaignSave.RegionRecord = _enter(campaign.region, generation)
	if fresh and not persistent and _start_seed >= 0:
		record.seed_value = _start_seed
	return RegionTicket.make(campaign.region, record.seed_value, record.modifiers, campaign.arrival)


## The ticket for travelling to `region_id`, arriving at its exit toward `arrival`:
## the seed and modifiers it was first made with, or new ones from `generation`.
## Saves what the party saw of the region it leaves.
func travel_ticket(region_id: String, arrival: String, generation: GenModifiers) -> RegionTicket:
	_store_explored()
	var record: CampaignSave.RegionRecord = _enter(region_id, generation)
	campaign.arrival = arrival
	return RegionTicket.make(region_id, record.seed_value, record.modifiers, arrival)


func _enter(region_id: String, generation: GenModifiers) -> CampaignSave.RegionRecord:
	_region = campaign.region_record(region_id, generation)
	campaign.region = region_id
	_explored = null
	_explored_for = ""
	return _region


## Restores what the players saw of the campaign's current region (`region_id`), and
## keeps it for saving. A guest (in someone else's region) passes "": nothing is kept.
func track_explored(region_id: String, explored: ExploredMap) -> void:
	if region_id.is_empty() or region_id != campaign.region or _region == null:
		_explored = null
		_explored_for = ""
		return
	_explored = explored
	_explored_for = region_id
	if not _region.explored.is_empty() and not explored.decode(_region.explored):
		push_warning("Campaign %s: the explored map doesn't fit this region" % campaign.name)


func _store_explored() -> void:
	if _region != null and _explored != null and campaign.regions.get(_explored_for) == _region:
		_region.explored = _explored.encode()


func save_campaign() -> void:
	_store_explored()
	if not persistent or not hosting:
		return
	campaign.revision += 1
	var error: Error = store.save_campaign(campaign)
	if error != OK:
		push_warning("Couldn't save campaign %s: %s" % [campaign.name, error_string(error)])
	_since_save = 0.0


func _process(delta: float) -> void:
	for id: String in _character_age.keys():
		_character_age[id] += delta
		if _character_age[id] < CHARACTER_SAVE_SECONDS:
			continue
		_character_age.erase(id)
		if _pending.has(id):
			_write_character(_pending[id])
			_pending.erase(id)
	if not persistent:
		return
	_since_save += delta
	if _since_save >= AUTOSAVE_SECONDS:
		save_campaign()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		flush_characters()
		if persistent and _since_save > 0.0:
			save_campaign()
