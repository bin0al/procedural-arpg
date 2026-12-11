extends GutTest
## Every room in content/rooms/ must pass the validator: this is how CI checks
## hand-made and editor-made rooms. A failure lists each room's errors.

## Editor-only (EditorExportPlugin can't be created outside the editor), but its file
## list is a static function.
const RoomExport := preload("res://src/editor/room_export.gd")


func test_every_room_is_valid() -> void:
	var tiles: TileRegistry = TileRegistry.load_dir()
	assert_eq(tiles.errors, PackedStringArray(), "the tile sets are valid")
	var results: Array[RoomLoader.Result] = RoomLoader.load_all(tiles)
	assert_gt(results.size(), 0, "there are rooms")
	for result: RoomLoader.Result in results:
		assert_eq(result.errors, PackedStringArray(), "\n".join(result.errors))


func test_exports_carry_every_room_file() -> void:
	var files: PackedStringArray = RoomExport.files(RoomLoader.ROOT)
	for result: RoomLoader.Result in RoomLoader.load_all(TileRegistry.load_dir()):
		if result.room != null:
			var base: String = RoomLoader.ROOT.path_join(result.room.id())
			assert_has(files, base + ".png")
			assert_has(files, base + ".json")
