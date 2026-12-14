class_name CampaignSave
extends RefCounted
## A campaign: the world half of saves (Q4, Q21, docs/systems/persistence.md). Seeds,
## modifiers and deltas, never generated content: each region it has visited keeps the
## seed and modifiers it was generated with, so it comes back the same, plus what the
## players changed there. Progress (quests, fast-travel unlocks) is the campaign's; the
## character that started it is its owner and is never swapped for another.

const NAME_MAX: int = 32

## A region the campaign has generated: enough to make it again, plus its deltas.
class RegionRecord:
	var seed_value: int = 0
	## The set it was generated with (Q29), so later changes to the world's or the
	## characters' modifiers don't reshape a region already visited.
	var modifiers: GenModifiers = GenModifiers.new()
	## ExploredMap.encode(), or "" for nothing seen yet.
	var explored: String = ""

	func to_data() -> Dictionary:
		return {"seed": str(seed_value), "modifiers": modifiers.to_data(), "explored": explored}

## Where a party that wipes comes back (Q39): the last town it visited, and the last
## checkpoint room it reached (an index into that region's RegionMap.safe_rooms, which
## the region's seed makes the same every time).
class Respawn:
	## The town's region id and the exit there the party arrived at, or "".
	var town: String = ""
	var town_arrival: String = ""
	## The checkpoint's region id, or "" for none, and its room.
	var checkpoint_region: String = ""
	var checkpoint: int = -1

	func to_data() -> Dictionary:
		return {"town": town, "town_arrival": town_arrival, "checkpoint_region": checkpoint_region, "checkpoint": checkpoint}

	## A Respawn from to_data(), or an error.
	static func parse(value: Variant) -> Variant:
		if not value is Dictionary:
			return "must be an object"
		var fields: Dictionary = value
		for key: Variant in fields:
			if not key in ["town", "town_arrival", "checkpoint_region", "checkpoint"]:
				return "unknown field \"%s\"" % key
		var out: Respawn = Respawn.new()
		for key: String in ["town", "town_arrival", "checkpoint_region"]:
			if not fields.get(key) is String:
				return "\"%s\" must be text" % key
			out.set(key, fields[key])
		if not SaveFormat.is_whole(fields.get("checkpoint")) or float(fields["checkpoint"]) < -1.0:
			return "\"checkpoint\" must be a room index, or -1"
		out.checkpoint = int(fields["checkpoint"])
		return out

class Result:
	## Null when there are errors.
	var campaign: CampaignSave = null
	var error: String = ""

var id: String = ""
var name: String = ""
## The character that started it (CharacterSave.id), or "" until one joins.
var owner: String = ""
var world_seed: int = 0
## The world's own modifiers (Q29), bought from its NPCs or set by its progress.
var modifiers: GenModifiers = GenModifiers.new()
## The region the party is in, by id (a file name in data/regions/), and where in it
## they arrive: the exit toward this destination.
var region: String = ""
var arrival: String = ""
## Region id -> what the campaign keeps of it.
var regions: Dictionary[String, RegionRecord] = {}
## Placeholders until quests and travel exist (Q4): quest id -> state, and the fast-
## travel points unlocked.
var quests: Dictionary = {}
var fast_travel: PackedStringArray = PackedStringArray()
var respawn: Respawn = Respawn.new()
var revision: int = 0


static func create(campaign_name: String, seed_value: int, start_region: String, start_arrival: String) -> CampaignSave:
	var out: CampaignSave = CampaignSave.new()
	out.id = SaveFormat.new_id()
	out.name = campaign_name.strip_edges().left(NAME_MAX)
	out.world_seed = seed_value
	out.region = start_region
	out.arrival = start_arrival
	return out


## A new world's seed: random, and positive so it reads the same everywhere.
static func random_world_seed() -> int:
	var bytes: PackedByteArray = Crypto.new().generate_random_bytes(8)
	bytes[7] &= 0x7F
	return bytes.decode_s64(0)


## The record of `region_id`, made on first visit: its seed derives from the world's,
## and it keeps `generation`, the modifiers in force then.
func region_record(region_id: String, generation: GenModifiers) -> RegionRecord:
	if not regions.has(region_id):
		var record: RegionRecord = RegionRecord.new()
		record.seed_value = Seeds.derive_named(world_seed, "campaign.region." + region_id)
		record.modifiers = generation
		regions[region_id] = record
	return regions[region_id]


func to_data() -> Dictionary:
	var region_data: Dictionary = {}
	for region_id: String in regions:
		region_data[region_id] = regions[region_id].to_data()
	return {
		"format": SaveFormat.CAMPAIGN,
		"version": SaveFormat.CURRENT[SaveFormat.CAMPAIGN],
		"id": id,
		"name": name,
		"owner": owner,
		"world_seed": str(world_seed),
		"modifiers": modifiers.to_data(),
		"region": region,
		"arrival": arrival,
		"regions": region_data,
		"quests": quests.duplicate(true),
		"fast_travel": Array(fast_travel),
		"respawn": respawn.to_data(),
		"revision": revision,
	}


static func parse(source: Dictionary) -> Result:
	var result: Result = Result.new()
	var data: Dictionary = source.duplicate(true)
	var upgraded: String = SaveFormat.upgrade(data, SaveFormat.CAMPAIGN)
	if not upgraded.is_empty():
		result.error = upgraded
		return result
	var known: Array[String] = ["format", "version", "id", "name", "owner", "world_seed", "modifiers", "region", "arrival", "regions", "quests", "fast_travel", "respawn", "revision"]
	for key: String in data:
		if not key in known:
			result.error = "campaign: unknown field \"%s\"" % key
			return result
	var out: CampaignSave = CampaignSave.new()
	if not SaveFormat.is_id(data.get("id")):
		result.error = "campaign: \"id\" must be 16 hex digits"
		return result
	out.id = data["id"]
	var campaign_name: Variant = data.get("name")
	if not campaign_name is String or (campaign_name as String).strip_edges().is_empty() or (campaign_name as String).length() > NAME_MAX:
		result.error = "campaign: \"name\" must be 1 to %d characters" % NAME_MAX
		return result
	out.name = campaign_name
	var owner_value: Variant = data.get("owner")
	if not (owner_value is String and ((owner_value as String).is_empty() or SaveFormat.is_id(owner_value))):
		result.error = "campaign: \"owner\" must be a character id or empty"
		return result
	out.owner = owner_value
	out.world_seed = SaveFormat.parse_seed(data.get("world_seed"))
	if out.world_seed < 0:
		result.error = "campaign: \"world_seed\" must be a non-negative whole number, written as a string"
		return result
	var modifiers: GenModifiers.Result = GenModifiers.parse(data.get("modifiers"))
	if modifiers.modifiers == null:
		result.error = "campaign: %s" % "; ".join(modifiers.errors)
		return result
	out.modifiers = modifiers.modifiers
	for field: String in ["region", "arrival"]:
		if not data.get(field) is String:
			result.error = "campaign: \"%s\" must be text" % field
			return result
	out.region = data["region"]
	out.arrival = data["arrival"]
	if not data.get("regions") is Dictionary:
		result.error = "campaign: \"regions\" must be an object"
		return result
	var region_data: Dictionary = data["regions"]
	for region_id: Variant in region_data:
		var parsed: Variant = _parse_region(region_data[region_id])
		if parsed is String:
			result.error = "campaign: region \"%s\": %s" % [region_id, parsed]
			return result
		out.regions[str(region_id)] = parsed
	if not data.get("quests") is Dictionary:
		result.error = "campaign: \"quests\" must be an object"
		return result
	out.quests = data["quests"]
	var travel: Variant = data.get("fast_travel")
	if not travel is Array:
		result.error = "campaign: \"fast_travel\" must be a list"
		return result
	for point: Variant in travel:
		if not point is String:
			result.error = "campaign: \"fast_travel\" must list names"
			return result
		out.fast_travel.append(point)
	var respawn_value: Variant = Respawn.parse(data.get("respawn"))
	if respawn_value is String:
		result.error = "campaign: respawn: %s" % respawn_value
		return result
	out.respawn = respawn_value
	var revision_value: Variant = data.get("revision")
	if not SaveFormat.is_whole(revision_value) or float(revision_value) < 0.0:
		result.error = "campaign: \"revision\" must be a whole number, at least 0"
		return result
	out.revision = int(revision_value)
	result.campaign = out
	return result


## A RegionRecord, or an error.
static func _parse_region(value: Variant) -> Variant:
	if not value is Dictionary:
		return "must be an object"
	var fields: Dictionary = value
	for key: Variant in fields:
		if not key in ["seed", "modifiers", "explored"]:
			return "unknown field \"%s\"" % key
	var record: RegionRecord = RegionRecord.new()
	record.seed_value = SaveFormat.parse_seed(fields.get("seed"))
	if record.seed_value < 0:
		return "\"seed\" must be a non-negative whole number, written as a string"
	var modifiers: GenModifiers.Result = GenModifiers.parse(fields.get("modifiers"))
	if modifiers.modifiers == null:
		return "; ".join(modifiers.errors)
	record.modifiers = modifiers.modifiers
	if not fields.get("explored") is String:
		return "\"explored\" must be text"
	record.explored = fields["explored"]
	return record
