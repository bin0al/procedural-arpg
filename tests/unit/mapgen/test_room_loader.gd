extends GutTest
## RoomLoader against room format v1 (docs/systems/room-format.md): each validator rule,
## on small rooms drawn here as text.

const TILES: String = """{
  "format_version": 1,
  "set": "forest",
  "tiles": {
    "forest.dense_forest": { "name": "Dense forest", "walkable": "none", "blocks_sight": true, "material": "foliage" },
    "forest.grass": { "name": "Grass", "walkable": "all", "blocks_sight": false, "material": "grass" },
    "forest.dirt_path": { "name": "Dirt path", "walkable": "all", "blocks_sight": false, "material": "earth" }
  }
}"""

## Character -> [colour, tile, connector]. "." is transparent, "~" half transparent, "x"
## a colour the palette doesn't have.
const LEGEND: Dictionary = {
	"w": ["#043213", "forest.dense_forest", false],
	"g": ["#3bd46d", "forest.grass", false],
	"p": ["#a59571", "forest.dirt_path", false],
	"W": ["#3c00ff", "forest.dense_forest", true],
	"G": ["#00ff1e", "forest.grass", true],
	"P": ["#ffb300", "forest.dirt_path", true],
}

## A small room: a grass clearing, a path connector on the north edge.
const ROOM: Array[String] = [
	"..WPPW..",
	".wgppgw.",
	".wggggw.",
	".wggggw.",
	".wwwwww.",
]

var tiles: TileRegistry


func before_each() -> void:
	tiles = TileRegistry.new()
	tiles.add_set(TILES, "forest.json")


func _png(rows: Array[String]) -> PackedByteArray:
	var image: Image = Image.create_empty(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y: int in rows.size():
		for x: int in rows[y].length():
			var character: String = rows[y][x]
			if character == ".":
				image.set_pixel(x, y, Color(1.0, 0.0, 1.0, 0.0))
			elif character == "~":
				image.set_pixel(x, y, Color(0.23, 0.83, 0.43, 0.5))
			elif character == "x":
				image.set_pixel(x, y, Color8(0x12, 0x34, 0x56))
			else:
				image.set_pixel(x, y, Color.html(LEGEND[character][0]))
	return image.save_png_to_buffer()


func _sidecar(changes: Dictionary = {}) -> Dictionary:
	var palette: Dictionary = {}
	for character: String in LEGEND:
		var entry: Dictionary = {"tile": LEGEND[character][1]}
		if LEGEND[character][2]:
			entry["connector"] = true
		palette[LEGEND[character][0]] = entry
	var sidecar: Dictionary = {"format_version": 1, "palette": palette}
	sidecar.merge(changes, true)
	return sidecar


func _load(rows: Array[String] = ROOM, sidecar: Dictionary = _sidecar()) -> RoomLoader.Result:
	return RoomLoader.parse("test_room", "forest", _png(rows), JSON.stringify(sidecar), tiles)


## Asserts the room failed with an error containing `text`.
func _fails(result: RoomLoader.Result, text: String) -> void:
	assert_null(result.room, "the room doesn't load")
	var found: bool = false
	for error: String in result.errors:
		found = found or error.contains(text)
	assert_true(found, "an error mentions \"%s\"; got %s" % [text, result.errors])


func test_a_valid_room_loads() -> void:
	var result: RoomLoader.Result = _load(ROOM, _sidecar({
		"weight": 2.5, "max_count": 3, "exit": "town_a", "tags": ["checkpoint"],
		"markers": [{"type": "spawn_group", "at": [3, 2], "radius": 2}, {"type": "chest", "at": [2, 3], "facing": "e"}, {"type": "chest", "at": [5, 3]}],
	}))
	assert_eq(result.errors, PackedStringArray())
	var room: RoomDef = result.room
	assert_eq(room.id(), "forest/test_room")
	assert_eq(room.size, Vector2i(8, 5))
	assert_eq(room.tile_at(Vector2i(3, 2)), "forest.grass")
	assert_eq(room.tile_at(Vector2i(0, 0)), "", "transparent is outside")
	assert_true(room.is_connector(Vector2i(3, 0)))
	assert_false(room.is_connector(Vector2i(3, 1)))
	assert_eq(room.weight, 2.5)
	assert_eq(room.max_count, 3)
	assert_eq(room.exit, "town_a")
	assert_eq(room.tags, PackedStringArray(["checkpoint"]))
	assert_eq(room.markers.size(), 3)
	assert_eq(room.markers[0].radius, 2)
	assert_eq(room.markers[1].facing, "e")
	assert_eq(room.markers[2].facing, "s", "facing defaults to south")


func test_defaults() -> void:
	var room: RoomDef = _load().room
	assert_eq(room.weight, 1.0)
	assert_eq(room.max_count, 0, "no limit")
	assert_eq(room.exit, "")
	assert_eq(room.markers.size(), 0)


func test_connectors_are_8_connected_blobs_with_their_tiles() -> void:
	var rows: Array[String] = [
		"W.......",
		".Gwwwww.",
		".wggggw.",
		".wggggP.",
		".wwwwwP.",
	]
	var room: RoomDef = _load(rows).room
	assert_eq(room.connectors.size(), 2, "the diagonal pair is one connector")
	assert_eq(room.connectors[0].pixels, [Vector2i(0, 0), Vector2i(1, 1)] as Array[Vector2i])
	assert_eq(room.connectors[0].tiles, PackedStringArray(["forest.dense_forest", "forest.grass"]))
	assert_eq(room.connectors[1].bounds, Rect2i(6, 3, 1, 2))


func test_the_palette_may_list_colours_the_png_doesnt_use() -> void:
	var rows: Array[String] = ["GGG", "ggg"]
	var result: RoomLoader.Result = _load(rows)
	assert_eq(result.errors, PackedStringArray())
	assert_eq(result.room.tile_ids, PackedStringArray(["forest.grass"]))


func test_partly_transparent_pixels() -> void:
	_fails(_load(["..WPPW..", ".wg~pgw.", ".wwwwww."]), "partly transparent pixels")


func test_a_colour_not_in_the_palette() -> void:
	_fails(_load(["..WPPW..", ".wgxpgw.", ".wwwwww."]), "colour #123456 isn't in the palette: 1 px, [3, 1]")


func test_an_unknown_tile() -> void:
	var sidecar: Dictionary = _sidecar()
	sidecar.palette["#3bd46d"] = {"tile": "forest.thicket"}
	_fails(_load(ROOM, sidecar), "unknown tile \"forest.thicket\"")


func test_palette_colours_are_lowercase_hex() -> void:
	var sidecar: Dictionary = _sidecar()
	sidecar.palette["#3BD46D"] = sidecar.palette["#3bd46d"]
	_fails(_load(ROOM, sidecar), "palette \"#3BD46D\"")


func test_no_connectors() -> void:
	_fails(_load([".www.", ".wgw.", ".www."]), "has no connectors")


func test_a_connector_that_doesnt_touch_the_outside() -> void:
	var rows: Array[String] = [
		"..WPPW..",
		".wgggggw",
		".wgGGggw",
		".wgggggw",
		".wwwwwww",
	]
	_fails(_load(rows), "1 connectors don't touch the outside")


func test_markers_on_bad_pixels() -> void:
	for case: Array in [[[20, 1], "outside the image"], [[0, 1], "transparent pixel"], [[3, 0], "on a connector"], [[1, 2], "isn't walkable"]]:
		var result: RoomLoader.Result = _load(ROOM, _sidecar({"markers": [{"type": "chest", "at": case[0]}]}))
		_fails(result, case[1])


func test_marker_fields() -> void:
	_fails(_load(ROOM, _sidecar({"markers": [{"type": "spawn_group", "at": [3, 2]}]})), "\"radius\" must be")
	_fails(_load(ROOM, _sidecar({"markers": [{"type": "spawn_group", "at": [3, 2], "radius": 1.5}]})), "\"radius\" must be")
	_fails(_load(ROOM, _sidecar({"markers": [{"type": "chest", "at": [3, 2], "facing": "up"}]})), "\"facing\" must be")
	_fails(_load(ROOM, _sidecar({"markers": [{"type": "chest", "at": [3.5, 2]}]})), "\"at\" must be")
	_fails(_load(ROOM, _sidecar({"markers": [{"type": "boss", "at": [3, 2]}]})), "unknown type \"boss\"")
	_fails(_load(ROOM, _sidecar({"markers": [{"type": "chest", "at": [3, 2], "radius": 2}]})), "unknown field \"radius\"")
	_fails(_load(ROOM, _sidecar({"markers": [{"type": "spawn_group", "at": [3, 2], "radius": 2, "count": 0}]})), "\"count\" must be")
	_fails(_load(ROOM, _sidecar({"markers": [{"type": "spawn_group", "at": [3, 2], "radius": 2, "count": 2.5}]})), "\"count\" must be")
	_fails(_load(ROOM, _sidecar({"markers": [{"type": "spawn_group", "at": [3, 2], "radius": 2, "count": RoomLoader.MAX_SPAWN_COUNT + 1}]})), "\"count\" must be")
	_fails(_load(ROOM, _sidecar({"markers": [{"type": "spawn_group", "at": [3, 2], "radius": 2, "enemy": "no_such_enemy"}]})), "\"enemy\" must be")
	_fails(_load(ROOM, _sidecar({"markers": [{"type": "chest", "at": [3, 2], "enemy": "stoic_soul"}]})), "unknown field \"enemy\"")


func test_a_spawn_group_may_centre_off_the_floor_its_radius_covers() -> void:
	# [1, 2] is a wall pixel with three grass pixels beside it.
	var on_wall: RoomLoader.Result = _load(ROOM, _sidecar({"markers": [{"type": "spawn_group", "at": [1, 2], "radius": 1, "count": 3}]}))
	assert_eq(on_wall.errors, PackedStringArray())
	_fails(_load(ROOM, _sidecar({"markers": [{"type": "spawn_group", "at": [1, 2], "radius": 1, "count": 4}]})), "has 3 walkable pixels within its radius 1, but needs 4")
	# Connector pixels don't count: [1, 1] has two grass pixels and a connector beside it.
	_fails(_load(ROOM, _sidecar({"markers": [{"type": "spawn_group", "at": [1, 1], "radius": 1, "count": 3}]})), "has 2 walkable pixels")
	# Without a count, one pixel of floor is enough: [1, 4] has only [2, 3].
	assert_eq(_load(ROOM, _sidecar({"markers": [{"type": "spawn_group", "at": [1, 4], "radius": 1}]})).errors, PackedStringArray())
	# A centre on the floor still needs room for its count.
	_fails(_load(ROOM, _sidecar({"markers": [{"type": "spawn_group", "at": [3, 2], "radius": 1, "count": 10}]})), "has 9 walkable pixels")


func test_spawn_group_count_and_enemy() -> void:
	var result: RoomLoader.Result = _load(ROOM, _sidecar({"markers": [
		{"type": "spawn_group", "at": [3, 2], "radius": 2},
		{"type": "spawn_group", "at": [3, 2], "radius": 2, "count": 4, "enemy": "stoic_soul"},
	]}))
	assert_eq(result.errors, PackedStringArray())
	var plain: RoomDef.Marker = result.room.markers[0]
	var fixed: RoomDef.Marker = result.room.markers[1]
	assert_eq([plain.count, plain.enemy], [0, ""], "unset: the region decides")
	assert_eq([fixed.count, fixed.enemy], [4, "stoic_soul"])


func test_orientation_tags() -> void:
	var plain: RoomDef = _load(ROOM, _sidecar({})).room
	assert_true(plain.can_rotate() and plain.can_mirror_ew() and plain.can_mirror_ns(), "all allowed by default")
	var fixed: RoomDef = _load(ROOM, _sidecar({"tags": ["no_rotate", "no_mirror_ns"]})).room
	assert_false(fixed.can_rotate())
	assert_true(fixed.can_mirror_ew())
	assert_false(fixed.can_mirror_ns())


func test_unknown_fields_and_tags_catch_typos() -> void:
	_fails(_load(ROOM, _sidecar({"wieght": 2})), "unknown field \"wieght\"")
	_fails(_load(ROOM, _sidecar({"tags": ["exit"]})), "unknown tag \"exit\"")
	var sidecar: Dictionary = _sidecar()
	sidecar.palette["#3bd46d"]["conector"] = true
	_fails(_load(ROOM, sidecar), "unknown field \"conector\"")


func test_field_values() -> void:
	_fails(_load(ROOM, _sidecar({"format_version": 2})), "format_version must be 1")
	_fails(_load(ROOM, _sidecar({"weight": 0})), "\"weight\" must be")
	_fails(_load(ROOM, _sidecar({"max_count": 0})), "\"max_count\" must be")
	_fails(_load(ROOM, _sidecar({"exit": "Town A"})), "\"exit\" must be")


func test_unreadable_files() -> void:
	_fails(RoomLoader.parse("bad", "forest", PackedByteArray([1, 2, 3]), JSON.stringify(_sidecar()), tiles), "isn't a readable PNG")
	# Godot's PNG decoder logs its own errors on the way: expected here.
	var logged: Array = get_errors()
	assert_gt(logged.size(), 0)
	for error: Variant in logged:
		error.handled = true
	_fails(RoomLoader.parse("bad", "forest", _png(ROOM), "{ not json", tiles), "isn't valid JSON")
	_fails(RoomLoader.parse("bad", "forest", _png(ROOM), "[1, 2]", tiles), "isn't a JSON object")


func test_errors_name_the_file() -> void:
	var result: RoomLoader.Result = _load(["..WPPW..", ".wgxpgw.", ".wwwwww."], _sidecar({"wieght": 1}))
	assert_eq(result.errors.size(), 2)
	assert_true(result.errors[0].begins_with("forest/test_room.json: "))
	assert_true(result.errors[1].begins_with("forest/test_room.png: "))


func test_load_all_reports_a_png_without_a_sidecar() -> void:
	var root: String = "user://test_rooms"
	DirAccess.make_dir_recursive_absolute(root.path_join("forest"))
	var file: FileAccess = FileAccess.open(root.path_join("forest/lonely.png"), FileAccess.WRITE)
	file.store_buffer(_png(ROOM))
	file.close()
	var results: Array[RoomLoader.Result] = RoomLoader.load_all(tiles, root)
	DirAccess.remove_absolute(root.path_join("forest/lonely.png"))
	DirAccess.remove_absolute(root.path_join("forest"))
	DirAccess.remove_absolute(root)
	assert_eq(results.size(), 1)
	_fails(results[0], "forest/lonely.png: has no sidecar")


## A height layer PNG from rows of digits (grey level = digit * 10); "." is 0.
func _heights(rows: Array[String], colour: bool = false) -> PackedByteArray:
	var image: Image = Image.create_empty(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y: int in rows.size():
		for x: int in rows[y].length():
			var level: int = 0 if rows[y][x] == "." else int(rows[y][x]) * 10
			image.set_pixel(x, y, Color8(level, level if not colour else level + 1, level))
	return image.save_png_to_buffer()


func _load_with_heights(height_rows: Array[String], colour: bool = false) -> RoomLoader.Result:
	return RoomLoader.parse("test_room", "forest", _png(ROOM), JSON.stringify(_sidecar()), tiles, _heights(height_rows, colour))


func test_rooms_without_a_height_layer_are_flat() -> void:
	var room: RoomDef = _load().room
	assert_false(room.has_height_layer)
	assert_eq(room.height_at(Vector2i(3, 2)), 0)
	assert_eq(room.connectors[0].height, 0)


func test_a_height_layer_loads() -> void:
	var result: RoomLoader.Result = _load_with_heights([
		"..2222..",
		".123321.",
		".123321.",
		".112211.",
		".111111.",
	])
	assert_eq(result.errors, PackedStringArray())
	var room: RoomDef = result.room
	assert_true(room.has_height_layer)
	assert_eq(room.height_at(Vector2i(3, 1)), 30)
	assert_eq(room.height_at(Vector2i(0, 0)), 0, "outside the room counts as 0")
	assert_eq(room.connectors[0].height, 20, "the connector's shared height")


func test_height_layer_errors() -> void:
	_fails(_load_with_heights(["..2222.."]), "is 8x1, but the room is 8x5")
	_fails(_load_with_heights(["..2232..", ".111111.", ".111111.", ".111111.", ".111111."]), "isn't level")
	_fails(_load_with_heights(["..2222..", ".111111.", ".111111.", ".111111.", ".111111."], true), "aren't grey")
	var broken: RoomLoader.Result = RoomLoader.parse("test_room", "forest", _png(ROOM), JSON.stringify(_sidecar()), tiles, PackedByteArray([1, 2, 3]))
	_fails(broken, "forest/test_room.height.png: isn't a readable PNG")
	# Godot's PNG decoder logs its own errors on the way: expected here.
	for error: Variant in get_errors():
		error.handled = true
