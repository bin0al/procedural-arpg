class_name TileRegistry
extends RefCounted
## Every tile rooms can use, read from the tile set files in data/tiles/ (room format v1,
## docs/systems/room-format.md#tile-registry). Pure data: build it from text in tests, or
## from the folder with load_dir().

const DIR: String = "res://data/tiles"
const FORMAT_VERSION: int = 1
const WALKABLE: Array[String] = ["all", "none"]
const MATERIALS: Array[String] = ["earth", "grass", "foliage", "stone", "wood", "water"]
const SET_FIELDS: Array[String] = ["format_version", "set", "tiles"]
const TILE_FIELDS: Array[String] = ["name", "walkable", "blocks_sight", "material", "color"]
const REQUIRED_TILE_FIELDS: Array[String] = ["name", "walkable", "blocks_sight", "material"]


class Tile:
	var id: String = ""
	var name: String = ""
	var walkable: bool = false
	var blocks_sight: bool = false
	var material: String = ""
	## The editor's suggested colour; meaningless in rooms.
	var color: Color = Color.BLACK


## Everything wrong with the files read so far, each starting with its file.
var errors: PackedStringArray = PackedStringArray()

var _tiles: Dictionary[String, Tile] = {}


## Reads every `<set>.json` in `dir`.
static func load_dir(dir: String = DIR) -> TileRegistry:
	var registry: TileRegistry = TileRegistry.new()
	var files: PackedStringArray = DirAccess.get_files_at(dir)
	files.sort()
	for file: String in files:
		if file.get_extension() == "json":
			registry.add_set(FileAccess.get_file_as_string(dir.path_join(file)), file)
	if files.is_empty():
		registry.errors.append("%s: no tile sets" % dir)
	return registry


## Adds one tile set file's tiles. `source` names the file in errors.
func add_set(text: String, source: String) -> void:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		_error(source, "isn't valid JSON: %s, line %d" % [json.get_error_message(), json.get_error_line()])
		return
	var data: Variant = json.data
	if not data is Dictionary:
		_error(source, "isn't a JSON object")
		return
	var set_data: Dictionary = data
	if not JsonCheck.is_int(set_data.get("format_version"), FORMAT_VERSION):
		_error(source, "format_version must be %d" % FORMAT_VERSION)
	for key: String in JsonCheck.unknown_keys(set_data, SET_FIELDS):
		_error(source, "unknown field \"%s\"" % key)
	var set_name: Variant = set_data.get("set")
	if not set_name is String or not JsonCheck.is_snake_case(set_name):
		_error(source, "\"set\" must be a lowercase snake_case name")
		return
	if source.get_basename() != set_name:
		_error(source, "\"set\" is \"%s\" but the file is %s" % [set_name, source])
	var tiles: Variant = set_data.get("tiles")
	if not tiles is Dictionary:
		_error(source, "\"tiles\" must be an object")
		return
	for id: Variant in tiles:
		_add_tile(str(id), tiles[id], set_name, source)


func has(id: String) -> bool:
	return _tiles.has(id)


func get_tile(id: String) -> Tile:
	return _tiles.get(id)


func ids() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray(_tiles.keys())
	out.sort()
	return out


func _add_tile(id: String, entry: Variant, set_name: String, source: String) -> void:
	var where: String = "tile \"%s\"" % id
	if not id.begins_with(set_name + ".") or not JsonCheck.is_snake_case(id.trim_prefix(set_name + ".")):
		_error(source, "%s: IDs are \"%s.<snake_case_name>\"" % [where, set_name])
	if _tiles.has(id):
		_error(source, "%s is defined twice" % where)
	if not entry is Dictionary:
		_error(source, "%s must be an object" % where)
		return
	var fields: Dictionary = entry
	for key: String in JsonCheck.unknown_keys(fields, TILE_FIELDS):
		_error(source, "%s: unknown field \"%s\"" % [where, key])
	var ok: bool = true
	for key: String in REQUIRED_TILE_FIELDS:
		if not fields.has(key):
			_error(source, "%s: missing \"%s\"" % [where, key])
			ok = false
	if fields.has("name") and not (fields.name is String and not (fields.name as String).is_empty()):
		_error(source, "%s: \"name\" must be text" % where)
		ok = false
	if fields.has("walkable") and fields.walkable not in WALKABLE:
		_error(source, "%s: \"walkable\" must be one of %s" % [where, WALKABLE])
		ok = false
	if fields.has("blocks_sight") and not fields.blocks_sight is bool:
		_error(source, "%s: \"blocks_sight\" must be true or false" % where)
		ok = false
	if fields.has("material") and fields.material not in MATERIALS:
		_error(source, "%s: \"material\" must be one of %s" % [where, MATERIALS])
		ok = false
	if fields.has("color") and not JsonCheck.is_color(fields.color):
		_error(source, "%s: \"color\" must be \"#rrggbb\" in lowercase" % where)
		ok = false
	if not ok:
		return
	var tile: Tile = Tile.new()
	tile.id = id
	tile.name = fields.name
	tile.walkable = fields.walkable == "all"
	tile.blocks_sight = fields.blocks_sight
	tile.material = fields.material
	if fields.has("color"):
		tile.color = Color.html(fields.color)
	_tiles[id] = tile


func _error(source: String, message: String) -> void:
	errors.append("%s: %s" % [source, message])
