class_name SaveStore
extends RefCounted
## Reads and writes characters and campaigns (docs/systems/persistence.md), sealed by
## SaveEnvelope, through a SaveStorage (the platform's; UserDirStorage by default).
## Characters and campaigns are separate files, so a character can play in any
## campaign: "characters/<id>.sav" and "campaigns/<id>.sav".

const CHARACTERS: String = "characters"
const CAMPAIGNS: String = "campaigns"
const EXTENSION: String = ".sav"

var storage: SaveStorage


func _init(save_storage: SaveStorage = null) -> void:
	storage = save_storage if save_storage != null else UserDirStorage.new()


## Writes `character` (a newer revision than any saved copy, or the same). Stand-ins
## (`saved` false) are never written.
func save_character(character: CharacterSave) -> Error:
	if not character.saved:
		return OK
	return storage.write(_path(CHARACTERS, character.id), SaveEnvelope.seal(character.to_data()))


func load_character(character_id: String) -> CharacterSave.Result:
	var opened: Variant = _open(CHARACTERS, character_id)
	if opened is String:
		var failed: CharacterSave.Result = CharacterSave.Result.new()
		failed.error = opened
		return failed
	var result: CharacterSave.Result = CharacterSave.parse(opened)
	if result.character != null and result.character.id != character_id:
		result.character = null
		result.error = "character %s: the file holds another character" % character_id
	return result


## Every character that loads, by name; the ones that don't are reported in `errors`.
func characters(errors: PackedStringArray = PackedStringArray()) -> Array[CharacterSave]:
	var out: Array[CharacterSave] = []
	for character_id: String in _ids(CHARACTERS):
		var result: CharacterSave.Result = load_character(character_id)
		if result.character != null:
			out.append(result.character)
		else:
			errors.append(result.error)
	out.sort_custom(func(a: CharacterSave, b: CharacterSave) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
	return out


## The saved character called `character_name` (case ignored), or null.
func find_character(character_name: String) -> CharacterSave:
	for character: CharacterSave in characters():
		if character.name.to_lower() == character_name.strip_edges().to_lower():
			return character
	return null


func delete_character(character_id: String) -> Error:
	return storage.remove(_path(CHARACTERS, character_id))


func save_campaign(campaign: CampaignSave) -> Error:
	return storage.write(_path(CAMPAIGNS, campaign.id), SaveEnvelope.seal(campaign.to_data()))


func load_campaign(campaign_id: String) -> CampaignSave.Result:
	var opened: Variant = _open(CAMPAIGNS, campaign_id)
	if opened is String:
		var failed: CampaignSave.Result = CampaignSave.Result.new()
		failed.error = opened
		return failed
	var result: CampaignSave.Result = CampaignSave.parse(opened)
	if result.campaign != null and result.campaign.id != campaign_id:
		result.campaign = null
		result.error = "campaign %s: the file holds another campaign" % campaign_id
	return result


func campaigns(errors: PackedStringArray = PackedStringArray()) -> Array[CampaignSave]:
	var out: Array[CampaignSave] = []
	for campaign_id: String in _ids(CAMPAIGNS):
		var result: CampaignSave.Result = load_campaign(campaign_id)
		if result.campaign != null:
			out.append(result.campaign)
		else:
			errors.append(result.error)
	out.sort_custom(func(a: CampaignSave, b: CampaignSave) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
	return out


func find_campaign(campaign_name: String) -> CampaignSave:
	for campaign: CampaignSave in campaigns():
		if campaign.name.to_lower() == campaign_name.strip_edges().to_lower():
			return campaign
	return null


func delete_campaign(campaign_id: String) -> Error:
	return storage.remove(_path(CAMPAIGNS, campaign_id))


static func _path(folder: String, record_id: String) -> String:
	return "%s/%s%s" % [folder, record_id, EXTENSION]


func _ids(folder: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for file: String in storage.list(folder):
		if file.ends_with(EXTENSION) and SaveFormat.is_id(file.trim_suffix(EXTENSION)):
			out.append(file.trim_suffix(EXTENSION))
	return out


## The record's data, or an error.
func _open(folder: String, record_id: String) -> Variant:
	if not SaveFormat.is_id(record_id):
		return "%s: no such save \"%s\"" % [folder, record_id]
	var path: String = _path(folder, record_id)
	var bytes: PackedByteArray = storage.read(path)
	if bytes.is_empty():
		return "%s: no save %s" % [folder, record_id]
	var opened: SaveEnvelope.Result = SaveEnvelope.open(bytes)
	if not opened.ok:
		# A damaged file: the copy before it, if the storage kept one.
		var previous: SaveEnvelope.Result = SaveEnvelope.open(storage.read_previous(path))
		if previous.ok:
			push_warning("%s %s: %s; loaded the previous copy" % [folder, record_id, opened.error])
			return previous.data
		return "%s %s: %s" % [folder, record_id, opened.error]
	return opened.data
