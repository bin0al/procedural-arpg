class_name RoomLoader
extends RefCounted
## Loads and validates rooms (room format v1, docs/systems/room-format.md): a PNG plus
## its JSON sidecar. parse() works from bytes, so tests, CI and the room editor's
## embedded validator (E18a) all run the same checks. Errors name the file and, for
## pixels, the first few coordinates. A room with errors doesn't load.

const ROOT: String = "res://content/rooms"
const FORMAT_VERSION: int = 1
const FIELDS: Array[String] = ["format_version", "palette", "weight", "max_count", "exit", "tags", "markers"]
const PALETTE_FIELDS: Array[String] = ["tile", "connector"]
## `treasure` and `lair` describe content, for modifiers to weight (Q29).
const TAGS: Array[String] = ["checkpoint", "no_rotate", "no_mirror_ew", "no_mirror_ns", "treasure", "lair"]
const MARKER_FIELDS: Dictionary[String, Array] = {
	"spawn_group": ["type", "at", "radius", "count", "enemy"],
	"chest": ["type", "at", "facing"],
}
const FACINGS: Array[String] = ["n", "e", "s", "w"]
## The most enemies one spawn group may name. Catches typos like 50 for 5.
const MAX_SPAWN_COUNT: int = 20
## A room's optional height layer is <name>.height.png next to it.
const HEIGHT_SUFFIX: String = ".height"
## Pixel errors list at most this many coordinates.
const SHOWN_PIXELS: int = 5


class Result:
	## Null when there are errors.
	var room: RoomDef = null
	var errors: PackedStringArray = PackedStringArray()


## Loads every room under `root` (one folder per set). Results are sorted by room ID.
static func load_all(tiles: TileRegistry, root: String = ROOT) -> Array[Result]:
	var results: Array[Result] = []
	var sets: PackedStringArray = DirAccess.get_directories_at(root)
	sets.sort()
	for set_name: String in sets:
		var dir: String = root.path_join(set_name)
		var names: PackedStringArray = PackedStringArray()
		for file: String in DirAccess.get_files_at(dir):
			var extension: String = file.get_extension()
			var base: String = file.get_basename()
			if extension in ["png", "json"] and not base.ends_with(HEIGHT_SUFFIX) and not names.has(base):
				names.append(base)
		names.sort()
		for room_name: String in names:
			var png_path: String = dir.path_join(room_name + ".png")
			var json_path: String = dir.path_join(room_name + ".json")
			if not FileAccess.file_exists(png_path) or not FileAccess.file_exists(json_path):
				var missing: Result = Result.new()
				var has_png: bool = FileAccess.file_exists(png_path)
				missing.errors.append("%s/%s: has no %s" % [set_name, room_name + (".png" if has_png else ".json"), "sidecar" if has_png else "PNG"])
				results.append(missing)
				continue
			var height_path: String = dir.path_join(room_name + HEIGHT_SUFFIX + ".png")
			var height: PackedByteArray = FileAccess.get_file_as_bytes(height_path) if FileAccess.file_exists(height_path) else PackedByteArray()
			results.append(parse(room_name, set_name, FileAccess.get_file_as_bytes(png_path), FileAccess.get_file_as_string(json_path), tiles, height))
	return results


## Builds a room from its PNG bytes and sidecar text, plus its height layer's PNG bytes
## if it has one.
static func parse(room_name: String, set_name: String, png: PackedByteArray, sidecar: String, tiles: TileRegistry, height_png: PackedByteArray = PackedByteArray()) -> Result:
	var result: Result = Result.new()
	var room: RoomDef = RoomDef.new()
	room.name = room_name
	room.set_name = set_name
	var json_file: String = "%s/%s.json" % [set_name, room_name]
	var png_file: String = "%s/%s.png" % [set_name, room_name]
	var fail: Callable = func(file: String, message: String) -> void:
		result.errors.append("%s: %s" % [file, message])

	var json: JSON = JSON.new()
	if json.parse(sidecar) != OK:
		fail.call(json_file, "isn't valid JSON: %s, line %d" % [json.get_error_message(), json.get_error_line()])
		return result
	var data: Variant = json.data
	if not data is Dictionary:
		fail.call(json_file, "isn't a JSON object")
		return result
	var palette: Dictionary[int, Dictionary] = _read_sidecar(data, room, tiles, json_file, fail)

	var image: Image = Image.new()
	if png.is_empty() or image.load_png_from_buffer(png) != OK:
		fail.call(png_file, "isn't a readable PNG")
		return result
	image.convert(Image.FORMAT_RGBA8)
	_read_pixels(image, palette, room, png_file, fail)
	if result.errors.is_empty():
		_find_connectors(room, png_file, fail)
	room.heights.resize(room.cells.size())
	if result.errors.is_empty() and not height_png.is_empty():
		_read_heights(height_png, room, "%s/%s%s.png" % [set_name, room_name, HEIGHT_SUFFIX], fail)
	if result.errors.is_empty():
		_check_markers(room, tiles, json_file, fail)
	if result.errors.is_empty():
		result.room = room
	return result


## Reads everything but the pixels. Returns the palette: RGBA8 colour -> {tile, connector}.
static func _read_sidecar(data: Dictionary, room: RoomDef, tiles: TileRegistry, file: String, fail: Callable) -> Dictionary[int, Dictionary]:
	if not JsonCheck.is_int(data.get("format_version"), FORMAT_VERSION):
		fail.call(file, "format_version must be %d" % FORMAT_VERSION)
	for key: String in JsonCheck.unknown_keys(data, FIELDS):
		fail.call(file, "unknown field \"%s\"" % key)

	var palette: Dictionary[int, Dictionary] = {}
	var entries: Variant = data.get("palette")
	if not entries is Dictionary or (entries as Dictionary).is_empty():
		fail.call(file, "\"palette\" must be an object with at least one colour")
	else:
		for key: Variant in entries:
			var colour: String = str(key)
			var where: String = "palette \"%s\"" % colour
			if not JsonCheck.is_color(colour):
				fail.call(file, "%s: colours are \"#rrggbb\" in lowercase" % where)
				continue
			var entry: Variant = entries[key]
			if not entry is Dictionary:
				fail.call(file, "%s must be an object" % where)
				continue
			for field: String in JsonCheck.unknown_keys(entry, PALETTE_FIELDS):
				fail.call(file, "%s: unknown field \"%s\"" % [where, field])
			var tile: Variant = entry.get("tile")
			if not tile is String or not tiles.has(tile):
				fail.call(file, "%s: unknown tile \"%s\"" % [where, tile])
				continue
			var connector: Variant = entry.get("connector", false)
			if not connector is bool:
				fail.call(file, "%s: \"connector\" must be true or false" % where)
				continue
			palette[Color.html(colour).to_rgba32()] = {"tile": tile, "connector": connector}

	if data.has("weight"):
		if JsonCheck.is_number(data.weight) and float(data.weight) > 0.0:
			room.weight = float(data.weight)
		else:
			fail.call(file, "\"weight\" must be a number above 0")
	if data.has("max_count"):
		if JsonCheck.is_int(data.max_count) and int(data.max_count) >= 1:
			room.max_count = int(data.max_count)
		else:
			fail.call(file, "\"max_count\" must be a whole number, at least 1")
	if data.has("exit"):
		if data.exit is String and JsonCheck.is_snake_case(data.exit):
			room.exit = data.exit
		else:
			fail.call(file, "\"exit\" must be a destination ID in lowercase snake_case")
	if data.has("tags"):
		if not data.tags is Array:
			fail.call(file, "\"tags\" must be a list")
		else:
			for tag: Variant in data.tags:
				if tag is String and tag in TAGS:
					if not room.tags.has(tag):
						room.tags.append(tag)
				else:
					fail.call(file, "unknown tag \"%s\" (v1 knows %s)" % [tag, TAGS])
	if data.has("markers"):
		if not data.markers is Array:
			fail.call(file, "\"markers\" must be a list")
		else:
			for i: int in (data.markers as Array).size():
				var marker: RoomDef.Marker = _read_marker(data.markers[i], i, file, fail)
				if marker != null:
					room.markers.append(marker)
	return palette


static func _read_marker(entry: Variant, index: int, file: String, fail: Callable) -> RoomDef.Marker:
	var where: String = "marker %d" % index
	if not entry is Dictionary:
		fail.call(file, "%s must be an object" % where)
		return null
	var type: Variant = entry.get("type")
	if not type is String or not MARKER_FIELDS.has(type):
		fail.call(file, "%s: unknown type \"%s\" (v1 knows %s)" % [where, type, MARKER_FIELDS.keys()])
		return null
	where = "marker %d (%s)" % [index, type]
	var allowed: Array[String] = []
	allowed.assign(MARKER_FIELDS[type])
	for field: String in JsonCheck.unknown_keys(entry, allowed):
		fail.call(file, "%s: unknown field \"%s\"" % [where, field])
	var marker: RoomDef.Marker = RoomDef.Marker.new()
	marker.type = type
	var at: Variant = entry.get("at")
	if not (at is Array and (at as Array).size() == 2 and JsonCheck.is_int(at[0]) and JsonCheck.is_int(at[1])):
		fail.call(file, "%s: \"at\" must be [x, y] in whole pixels" % where)
		return null
	marker.at = Vector2i(int(at[0]), int(at[1]))
	if type == "spawn_group":
		var radius: Variant = entry.get("radius")
		if not (JsonCheck.is_int(radius) and int(radius) >= 1):
			fail.call(file, "%s: \"radius\" must be a whole number, at least 1" % where)
			return null
		marker.radius = int(radius)
		if entry.has("count"):
			var count: Variant = entry.get("count")
			if not (JsonCheck.is_int(count) and int(count) >= 1 and int(count) <= MAX_SPAWN_COUNT):
				fail.call(file, "%s: \"count\" must be a whole number from 1 to %d" % [where, MAX_SPAWN_COUNT])
				return null
			marker.count = int(count)
		if entry.has("enemy"):
			var enemy: Variant = entry.get("enemy")
			if not (enemy is String and EnemyDef.all_ids().has(enemy)):
				fail.call(file, "%s: \"enemy\" must be an enemy ID from data/enemies/ (%s)" % [where, ", ".join(EnemyDef.all_ids())])
				return null
			marker.enemy = enemy
	elif type == "chest":
		var facing: Variant = entry.get("facing", "s")
		if facing not in FACINGS:
			fail.call(file, "%s: \"facing\" must be one of %s" % [where, FACINGS])
			return null
		marker.facing = facing
	return marker


static func _read_pixels(image: Image, palette: Dictionary[int, Dictionary], room: RoomDef, file: String, fail: Callable) -> void:
	room.size = image.get_size()
	var count: int = room.size.x * room.size.y
	room.cells.resize(count)
	room.connector_cells.resize(count)
	var data: PackedByteArray = image.get_data()
	var partial: Array[Vector2i] = []
	var unknown: Dictionary[int, Array] = {}
	var index_of: Dictionary[String, int] = {}
	var used: Dictionary[int, bool] = {}
	for i: int in count:
		room.cells[i] = RoomDef.OUTSIDE
		var alpha: int = data[i * 4 + 3]
		if alpha == 0:
			continue
		var at: Vector2i = Vector2i(i % room.size.x, i / room.size.x)
		if alpha != 255:
			partial.append(at)
			continue
		var rgba: int = (data[i * 4] << 24) | (data[i * 4 + 1] << 16) | (data[i * 4 + 2] << 8) | 0xff
		if not palette.has(rgba):
			if not unknown.has(rgba):
				unknown[rgba] = []
			unknown[rgba].append(at)
			continue
		used[rgba] = true
		var tile: String = palette[rgba].tile
		if not index_of.has(tile):
			index_of[tile] = room.tile_ids.size()
			room.tile_ids.append(tile)
		room.cells[i] = index_of[tile]
		room.connector_cells[i] = 1 if palette[rgba].connector else 0
	if not partial.is_empty():
		fail.call(file, "%d partly transparent pixels (alpha must be 0 or 255): %s" % [partial.size(), _first(partial)])
	var colours: Array[int] = unknown.keys()
	colours.sort()
	for rgba: int in colours:
		fail.call(file, "colour #%s isn't in the palette: %d px, %s" % [Color.hex(rgba).to_html(false), unknown[rgba].size(), _first(unknown[rgba])])


## Groups connector pixels into 8-connected blobs, each of which must touch the outside.
static func _find_connectors(room: RoomDef, file: String, fail: Callable) -> void:
	var width: int = room.size.x
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(room.cells.size())
	var shut: Array[Vector2i] = []
	for start: int in room.cells.size():
		if room.connector_cells[start] == 0 or seen[start] == 1:
			continue
		var connector: RoomDef.Connector = RoomDef.Connector.new()
		var stack: PackedInt32Array = PackedInt32Array([start])
		seen[start] = 1
		var indices: PackedInt32Array = PackedInt32Array()
		var touches_outside: bool = false
		while not stack.is_empty():
			var i: int = stack[stack.size() - 1]
			stack.remove_at(stack.size() - 1)
			indices.append(i)
			var at: Vector2i = Vector2i(i % width, i / width)
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if not room.is_inside(at + step):
					touches_outside = true
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					var next: Vector2i = at + Vector2i(dx, dy)
					if not room.has_pixel(next):
						continue
					var j: int = next.y * width + next.x
					if room.connector_cells[j] == 1 and seen[j] == 0:
						seen[j] = 1
						stack.append(j)
		indices.sort()
		for i: int in indices:
			var at: Vector2i = Vector2i(i % width, i / width)
			connector.pixels.append(at)
			connector.tiles.append(room.tile_ids[room.cells[i]])
			connector.bounds = Rect2i(at, Vector2i.ONE) if connector.pixels.size() == 1 else connector.bounds.expand(at).expand(at + Vector2i.ONE)
		if not touches_outside:
			shut.append(connector.pixels[0])
		room.connectors.append(connector)
	if room.connectors.is_empty():
		fail.call(file, "has no connectors")
	if not shut.is_empty():
		fail.call(file, "%d connectors don't touch the outside (a transparent pixel or the edge), at %s" % [shut.size(), _first(shut)])


## The height layer: a greyscale PNG the room's size, one step (RoomDef.HEIGHT_STEP)
## per grey level. Only pixels inside the room count, and each connector must be level.
static func _read_heights(png: PackedByteArray, room: RoomDef, file: String, fail: Callable) -> void:
	var image: Image = Image.new()
	if image.load_png_from_buffer(png) != OK:
		fail.call(file, "isn't a readable PNG")
		return
	if image.get_size() != room.size:
		fail.call(file, "is %dx%d, but the room is %dx%d" % [image.get_width(), image.get_height(), room.size.x, room.size.y])
		return
	image.convert(Image.FORMAT_RGBA8)
	var data: PackedByteArray = image.get_data()
	var coloured: Array[Vector2i] = []
	for i: int in room.cells.size():
		if room.cells[i] == RoomDef.OUTSIDE:
			continue
		var r: int = data[i * 4]
		if r != data[i * 4 + 1] or r != data[i * 4 + 2]:
			coloured.append(Vector2i(i % room.size.x, i / room.size.x))
		room.heights[i] = r
	if not coloured.is_empty():
		fail.call(file, "%d pixels aren't grey (red, green and blue must match): %s" % [coloured.size(), _first(coloured)])
		return
	for connector: RoomDef.Connector in room.connectors:
		var first: int = room.height_at(connector.pixels[0])
		var uneven: Array[Vector2i] = []
		for at: Vector2i in connector.pixels:
			if room.height_at(at) != first:
				uneven.append(at)
		if not uneven.is_empty():
			fail.call(file, "the connector at [%d, %d] isn't level: every pixel must match its first (%d), but %s differ" % [connector.pixels[0].x, connector.pixels[0].y, first, _first(uneven)])
		connector.height = first
	room.has_height_layer = true


static func _check_markers(room: RoomDef, tiles: TileRegistry, file: String, fail: Callable) -> void:
	for i: int in room.markers.size():
		var marker: RoomDef.Marker = room.markers[i]
		var where: String = "marker %d (%s) at [%d, %d]" % [i, marker.type, marker.at.x, marker.at.y]
		if not room.has_pixel(marker.at):
			fail.call(file, "%s is outside the image" % where)
		elif not room.is_inside(marker.at):
			fail.call(file, "%s is on a transparent pixel" % where)
		elif room.is_connector(marker.at):
			fail.call(file, "%s is on a connector" % where)
		elif marker.type == "spawn_group":
			# A group may centre on trees or water: its members stand on the floor its
			# radius covers, so that floor must fit them all.
			var needed: int = maxi(1, marker.count)
			var floor_pixels: int = _floor_within(room, tiles, marker.at, marker.radius)
			if floor_pixels < needed:
				fail.call(file, "%s has %d walkable pixels within its radius %d, but needs %d" % [where, floor_pixels, marker.radius, needed])
		elif not tiles.get_tile(room.tile_at(marker.at)).walkable:
			fail.call(file, "%s is on %s, which isn't walkable" % [where, room.tile_at(marker.at)])


## Walkable, non-connector pixels of `room` in the square of `radius` around `at` (the
## square SpawnPlan draws from).
static func _floor_within(room: RoomDef, tiles: TileRegistry, at: Vector2i, radius: int) -> int:
	var found: int = 0
	for y: int in range(at.y - radius, at.y + radius + 1):
		for x: int in range(at.x - radius, at.x + radius + 1):
			var p: Vector2i = Vector2i(x, y)
			if room.has_pixel(p) and room.is_inside(p) and not room.is_connector(p) and tiles.get_tile(room.tile_at(p)).walkable:
				found += 1
	return found


static func _first(pixels: Array) -> String:
	var shown: PackedStringArray = PackedStringArray()
	for at: Vector2i in pixels.slice(0, SHOWN_PIXELS):
		shown.append("[%d, %d]" % [at.x, at.y])
	return ", ".join(shown) + (", ..." if pixels.size() > SHOWN_PIXELS else "")
