class_name RegionDef
extends RefCounted
## A region definition (world.md): which room set a region uses, its size and how many
## rooms it aims for, its exits with their zones, and the enemies that wait at its spawn
## markers. JSON in data/regions/ (Q19). `level` (optional, default 1) is the challenge
## level: the level of the region's enemies (Q40).
## `corridors` (optional) sets the style, reach and spawn spacing of loop corridors.
## `mob_pool` (optional; none means no enemies) maps enemy IDs (data/enemies/) to whole
## weights, and `group_size` is [least, most] enemies per spawn marker.
##
## The region is a rectangle in metres, x right and y down like room pixels. An exit's
## zone is a band along one side: `span` is the part of that side (0 to 1, left to right
## or top to bottom) and `depth` how far in it reaches. Only relative positions matter,
## since regions are separated by load screens.

const ROOT: String = "res://data/regions"
const FORMAT_VERSION: int = 1
const FIELDS: Array[String] = ["format_version", "room_set", "size", "rooms", "exits", "corridors", "mob_pool", "group_size", "safe", "level"]
const CORRIDOR_FIELDS: Array[String] = ["style", "reach", "spawn_spacing"]
## "curved" corridors meander and are smoothed; "straight" ones run in straight lines
## with right-angle turns.
const CORRIDOR_STYLES: Array[String] = ["curved", "straight"]
## Corridor spawn spacing in metres. A placeholder, tuned through play.
const DEFAULT_SPAWN_SPACING: int = 60
## Enemies per spawn marker unless the region says otherwise. A placeholder.
const DEFAULT_GROUP_SIZE: Vector2i = Vector2i(5, 9)
const MAX_GROUP_SIZE: int = 40
const EXIT_FIELDS: Array[String] = ["destination", "side", "span", "depth"]
const SIDES: Array[String] = ["n", "e", "s", "w"]
const MIN_SIZE: int = 32
const MAX_LEVEL: int = 100000
## An exit zone's default depth, as a fraction of the region across that side.
const DEFAULT_DEPTH: float = 0.25


class Exit:
	var destination: String = ""
	var side: String = ""
	var span: Vector2 = Vector2(0.0, 1.0)
	## Metres in from the side.
	var depth: int = 0


	## The zone as a rectangle in region metres.
	func zone(region_size: Vector2i) -> Rect2i:
		var along: int = region_size.x if side in ["n", "s"] else region_size.y
		var start: int = floori(span.x * along)
		var length: int = ceili(span.y * along) - start
		match side:
			"n":
				return Rect2i(start, 0, length, depth)
			"s":
				return Rect2i(start, region_size.y - depth, length, depth)
			"w":
				return Rect2i(0, start, depth, length)
			_:
				return Rect2i(region_size.x - depth, start, depth, length)


class Result:
	## Null when there are errors.
	var region: RegionDef = null
	var errors: PackedStringArray = PackedStringArray()


## The file name without its extension.
var name: String = ""
var room_set: String = ""
var size: Vector2i = Vector2i.ZERO
## How many rooms the layout aims for, exits and paths included.
var rooms: int = 0
var exits: Array[Exit] = []
## Generated corridors that close loops (mapgen.md).
var corridor_style: String = "curved"
## The farthest apart, in a straight line, two connectors may be to get a corridor, in
## metres; 0 means twice the room set's average room size.
var loop_reach: int = 0
## A corridor gets a spawn group about every this many metres; 0 for none.
var spawn_spacing: int = DEFAULT_SPAWN_SPACING
## Enemy ID -> weight (SpawnPlan); empty for a region without enemies.
var mob_pool: Dictionary[String, int] = {}
## Least and most enemies per spawn marker.
var group_size: Vector2i = DEFAULT_GROUP_SIZE
## The whole region is a safe area (a town, Q21): friends can join and loadouts change
## anywhere in it. Elsewhere only checkpoint rooms are safe.
var safe: bool = false
## The challenge level: its enemies' level (Q40).
var level: int = 1


static func load_file(path: String) -> Result:
	if not FileAccess.file_exists(path):
		var missing: Result = Result.new()
		missing.errors.append("%s: no such file" % path)
		return missing
	return parse(path.get_file().get_basename(), FileAccess.get_file_as_string(path))


## Builds a region from its JSON text. Errors start with "<name>.json:".
static func parse(region_name: String, text: String) -> Result:
	var result: Result = Result.new()
	var file: String = region_name + ".json"
	var fail: Callable = func(message: String) -> void:
		result.errors.append("%s: %s" % [file, message])
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		fail.call("isn't valid JSON: %s, line %d" % [json.get_error_message(), json.get_error_line()])
		return result
	if not json.data is Dictionary:
		fail.call("isn't a JSON object")
		return result
	var data: Dictionary = json.data
	var region: RegionDef = RegionDef.new()
	region.name = region_name
	for key: String in JsonCheck.unknown_keys(data, FIELDS):
		fail.call("unknown field \"%s\"" % key)
	if not JsonCheck.is_int(data.get("format_version"), FORMAT_VERSION):
		fail.call("format_version must be %d" % FORMAT_VERSION)
	var room_set: Variant = data.get("room_set")
	if room_set is String and JsonCheck.is_snake_case(room_set):
		region.room_set = room_set
	else:
		fail.call("\"room_set\" must be a set name in snake_case")
	var size: Variant = data.get("size")
	if size is Array and (size as Array).size() == 2 and JsonCheck.is_int(size[0]) and JsonCheck.is_int(size[1]) and int(size[0]) >= MIN_SIZE and int(size[1]) >= MIN_SIZE:
		region.size = Vector2i(int(size[0]), int(size[1]))
	else:
		fail.call("\"size\" must be [width, height] in metres, each at least %d" % MIN_SIZE)
	if JsonCheck.is_int(data.get("rooms")) and int(data.get("rooms")) >= 1:
		region.rooms = int(data.get("rooms"))
	else:
		fail.call("\"rooms\" must be an integer, at least 1")
	var exits: Variant = data.get("exits")
	if not exits is Array or (exits as Array).is_empty():
		fail.call("\"exits\" must be a list with at least one exit")
	else:
		for i: int in (exits as Array).size():
			var exit: Exit = _read_exit(exits[i], i, region, fail)
			if exit != null:
				region.exits.append(exit)
	if data.has("corridors"):
		_read_corridors(data.corridors, region, fail)
	if data.has("mob_pool"):
		_read_mob_pool(data.mob_pool, region, fail)
	if data.has("group_size"):
		var group: Variant = data.group_size
		if group is Array and (group as Array).size() == 2 and JsonCheck.is_int(group[0]) and JsonCheck.is_int(group[1]) \
				and 1 <= int(group[0]) and int(group[0]) <= int(group[1]) and int(group[1]) <= MAX_GROUP_SIZE:
			region.group_size = Vector2i(int(group[0]), int(group[1]))
		else:
			fail.call("\"group_size\" must be [least, most] with 1 <= least <= most <= %d" % MAX_GROUP_SIZE)
	if data.has("level"):
		if JsonCheck.is_int(data.level) and int(data.level) >= 1 and int(data.level) <= MAX_LEVEL:
			region.level = int(data.level)
		else:
			fail.call("\"level\" must be a whole number from 1 to %d" % MAX_LEVEL)
	if data.has("safe"):
		if data.safe is bool:
			region.safe = data.safe
		else:
			fail.call("\"safe\" must be true or false")
	var seen: PackedStringArray = PackedStringArray()
	for exit: Exit in region.exits:
		if seen.has(exit.destination):
			fail.call("two exits lead to \"%s\"" % exit.destination)
		seen.append(exit.destination)
	if result.errors.is_empty():
		result.region = region
	return result


static func _read_mob_pool(data: Variant, region: RegionDef, fail: Callable) -> void:
	if not data is Dictionary:
		fail.call("\"mob_pool\" must be an object of enemy IDs and weights")
		return
	for key: Variant in data:
		var weight: Variant = data[key]
		if not JsonCheck.is_snake_case(str(key)):
			fail.call("mob_pool: \"%s\" must be an enemy ID in snake_case" % key)
		elif not JsonCheck.is_int(weight) or int(weight) < 1:
			fail.call("mob_pool: the weight of \"%s\" must be a whole number, at least 1" % key)
		else:
			region.mob_pool[str(key)] = int(weight)


static func _read_corridors(data: Variant, region: RegionDef, fail: Callable) -> void:
	if not data is Dictionary:
		fail.call("\"corridors\" must be an object")
		return
	var entry: Dictionary = data
	for key: String in JsonCheck.unknown_keys(entry, CORRIDOR_FIELDS):
		fail.call("corridors: unknown field \"%s\"" % key)
	var style: Variant = entry.get("style", "curved")
	if style is String and style in CORRIDOR_STYLES:
		region.corridor_style = style
	else:
		fail.call("corridors: \"style\" must be one of %s" % [CORRIDOR_STYLES])
	for field: String in ["reach", "spawn_spacing"]:
		if not entry.has(field):
			continue
		if JsonCheck.is_int(entry[field]) and int(entry[field]) >= 0:
			region.set("loop_reach" if field == "reach" else field, int(entry[field]))
		else:
			fail.call("corridors: \"%s\" must be a whole number of metres, at least 0" % field)


static func _read_exit(data: Variant, index: int, region: RegionDef, fail: Callable) -> Exit:
	var where: String = "exit %d" % index
	if not data is Dictionary:
		fail.call("%s isn't an object" % where)
		return null
	var entry: Dictionary = data
	var exit: Exit = Exit.new()
	var ok: bool = true
	for key: String in JsonCheck.unknown_keys(entry, EXIT_FIELDS):
		fail.call("%s: unknown field \"%s\"" % [where, key])
		ok = false
	var destination: Variant = entry.get("destination")
	if destination is String and JsonCheck.is_snake_case(destination):
		exit.destination = destination
	else:
		fail.call("%s: \"destination\" must be an ID in snake_case" % where)
		ok = false
	var side: Variant = entry.get("side")
	if side is String and side in SIDES:
		exit.side = side
	else:
		fail.call("%s: \"side\" must be one of %s" % [where, SIDES])
		ok = false
	var span: Variant = entry.get("span", [0, 1])
	if span is Array and (span as Array).size() == 2 and JsonCheck.is_number(span[0]) and JsonCheck.is_number(span[1]) and 0.0 <= float(span[0]) and float(span[0]) < float(span[1]) and float(span[1]) <= 1.0:
		exit.span = Vector2(float(span[0]), float(span[1]))
	else:
		fail.call("%s: \"span\" must be [from, to] with 0 <= from < to <= 1" % where)
		ok = false
	if not ok or region.size == Vector2i.ZERO:
		return null
	var across: int = region.size.y if exit.side in ["n", "s"] else region.size.x
	if entry.has("depth"):
		if JsonCheck.is_int(entry.depth) and int(entry.depth) >= 1 and int(entry.depth) <= across:
			exit.depth = int(entry.depth)
		else:
			fail.call("%s: \"depth\" must be an integer from 1 to %d" % [where, across])
			return null
	else:
		exit.depth = maxi(1, roundi(across * DEFAULT_DEPTH))
	return exit
