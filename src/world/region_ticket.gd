class_name RegionTicket
extends RefCounted
## Everything a machine needs to build the region a session is in (E13): which region
## (a file in data/regions/), its seed and the modifiers it was generated with (Q29),
## and which exit the party arrives at (the exit toward this destination), or which
## checkpoint room when a wiped party comes back there (Q39). The host
## sends it when the party travels and to every machine that joins, so all of them
## build the same region.

var region_id: String = ""
var seed_value: int = 0
var modifiers: GenModifiers = GenModifiers.new()
var arrival: String = ""
## A checkpoint room (RegionMap.safe_rooms index) to arrive in instead of the exit, or -1.
var checkpoint: int = -1


static func make(region: String, region_seed: int, generation: GenModifiers, arrive_at: String) -> RegionTicket:
	var out: RegionTicket = RegionTicket.new()
	out.region_id = region
	out.seed_value = region_seed
	out.modifiers = generation if generation != null else GenModifiers.new()
	out.arrival = arrive_at
	return out


func path() -> String:
	return RegionDef.ROOT.path_join(region_id + ".json")


## The region's name for players ("village_b" -> "Village B").
func display_name() -> String:
	return region_id.capitalize()


func to_data() -> Dictionary:
	var data: Dictionary = {"region": region_id, "seed": str(seed_value), "modifiers": modifiers.to_data(), "arrival": arrival}
	if checkpoint >= 0:
		data["checkpoint"] = checkpoint
	return data


func same_region(other: RegionTicket) -> bool:
	return other != null and other.region_id == region_id and other.seed_value == seed_value \
			and JSON.stringify(other.modifiers.to_data()) == JSON.stringify(modifiers.to_data())


## A ticket from to_data(), or null if it isn't one (it may come from another machine).
static func parse(data: Variant) -> RegionTicket:
	if not data is Dictionary:
		return null
	var fields: Dictionary = data
	var region: Variant = fields.get("region")
	var arrive_at: Variant = fields.get("arrival")
	if not region is String or not JsonCheck.is_snake_case(region) or not arrive_at is String:
		return null
	var region_seed: int = SaveFormat.parse_seed(fields.get("seed"))
	var generation: GenModifiers.Result = GenModifiers.parse(fields.get("modifiers"))
	if region_seed < 0 or generation.modifiers == null:
		return null
	var ticket: RegionTicket = make(region, region_seed, generation.modifiers, arrive_at)
	var room: Variant = fields.get("checkpoint", -1)
	if not SaveFormat.is_whole(room) or float(room) < -1.0 or float(room) > 65535.0:
		return null
	ticket.checkpoint = int(room)
	return ticket
