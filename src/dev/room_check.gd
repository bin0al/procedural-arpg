extends SceneTree
## Validates the tile sets and every room (room format v1), the same checks CI runs:
##   godot_console --headless --path . -s res://src/dev/room_check.gd
## Prints each room's errors; the exit code is 1 if there are any.


func _init() -> void:
	var tiles: TileRegistry = TileRegistry.load_dir()
	var failed: int = tiles.errors.size()
	for error: String in tiles.errors:
		print("ERROR ", error)
	var results: Array[RoomLoader.Result] = RoomLoader.load_all(tiles)
	for result: RoomLoader.Result in results:
		if result.room != null:
			var room: RoomDef = result.room
			print("ok    %s  %dx%d, %d connectors, %d markers%s" % [room.id(), room.size.x, room.size.y, room.connectors.size(), room.markers.size(), ", height layer" if room.has_height_layer else ""])
			continue
		failed += 1
		for error: String in result.errors:
			print("ERROR ", error)
	print("%d rooms, %d with errors" % [results.size(), failed])
	quit(1 if failed > 0 else 0)
