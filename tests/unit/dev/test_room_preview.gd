extends GutTest
## RoomPreview (E18b): a room the editor sends is built in 3D with the game's own
## realization, with its markers, its connectors outlined and a figure for scale.

const ROOM: String = "res://content/rooms/forest/Meadow_Tee"

var preview: RoomPreview


func before_each() -> void:
	preview = RoomPreview.new()
	add_child_autofree(preview)


func _load(height: bool = true) -> Array:
	var request: Dictionary = {
		"set": "forest",
		"name": "Meadow_Tee",
		"png": Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(ROOM + ".png")),
		"height": Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(ROOM + ".height.png")) if height else "",
		"sidecar": FileAccess.get_file_as_string(ROOM + ".json"),
	}
	return RoomService.load_room(request)


func test_a_room_is_built_in_its_own_small_region() -> void:
	var loaded: Array = _load()
	var room: RoomDef = (loaded[1] as RoomLoader.Result).room
	assert_not_null(room)
	preview.show_room(room, loaded[0])
	assert_eq(preview.shown, "forest/Meadow_Tee")
	assert_eq(preview.map.size, room.size + Vector2i.ONE * RoomPreview.MARGIN * 2)
	var at: Vector2i = room.connectors[0].pixels[0] + Vector2i.ONE * RoomPreview.MARGIN
	assert_eq(preview.map.height_at(at), room.connectors[0].height, "the room keeps its own heights")
	var holder: Node = preview.get_node("Room")
	assert_not_null(holder.get_node("RegionView"))
	assert_gt((holder.get_node("Connectors") as MeshInstance3D).mesh.get_surface_count(), 0, "connectors outlined")
	assert_eq(preview.map.spawns.size(), room.markers.filter(func(m: RoomDef.Marker) -> bool: return m.type == "spawn_group").size())


func test_showing_the_room_again_replaces_it() -> void:
	var loaded: Array = _load()
	preview.show_room((loaded[1] as RoomLoader.Result).room, loaded[0])
	var flat: Array = _load(false)
	preview.show_room((flat[1] as RoomLoader.Result).room, flat[0])
	await wait_process_frames(1)
	assert_eq(preview.get_children().filter(func(n: Node) -> bool: return n.name == "Room").size(), 1, "one room at a time")
	assert_eq(preview.map.height_at(Vector2i.ONE * RoomPreview.MARGIN * 3), 0, "the new version is flat")
