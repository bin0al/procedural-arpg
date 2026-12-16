extends GutTest
## RoomService.check(): what the room editor's validator page answers. The JavaScript
## round trip itself only runs in the web build.

const ROOM: String = "res://content/rooms/forest/Meadow_Tee"


func _request(sidecar: String, tile_sets: Array = []) -> Dictionary:
	var png: PackedByteArray = FileAccess.get_file_as_bytes(ROOM + ".png")
	return {"id": 7, "set": "forest", "name": "Meadow_Tee", "png": Marshalls.raw_to_base64(png), "sidecar": sidecar, "tile_sets": tile_sets}


func test_a_real_room_has_no_errors() -> void:
	var reply: Dictionary = RoomService.check(_request(FileAccess.get_file_as_string(ROOM + ".json")))
	assert_eq(reply.type, "result")
	assert_eq(reply.id, 7)
	assert_eq(reply.errors, [])


func test_errors_come_back_with_the_file_name() -> void:
	var sidecar: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOM + ".json"))
	sidecar["wieght"] = 2
	var reply: Dictionary = RoomService.check(_request(JSON.stringify(sidecar)))
	assert_eq(reply.errors, ['forest/Meadow_Tee.json: unknown field "wieght"'])


func test_tile_sets_sent_by_the_editor_replace_the_built_in_ones() -> void:
	# The editor sends the tile sets as they are on disk, so a tile added there but not
	# yet in the build still checks out; here the sent set lacks dirt_path.
	var forest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tiles/forest.json"))
	(forest.tiles as Dictionary).erase("forest.dirt_path")
	var reply: Dictionary = RoomService.check(_request(FileAccess.get_file_as_string(ROOM + ".json"), [{"file": "forest.json", "text": JSON.stringify(forest)}]))
	assert_gt(reply.errors.size(), 0)
	assert_string_contains(str(reply.errors), "forest.dirt_path")
