extends GutTest
## TileRegistry: reading tile sets (room format v1) and catching mistakes in them.


func _registry(tiles: Dictionary, changes: Dictionary = {}, source: String = "forest.json") -> TileRegistry:
	var data: Dictionary = {"format_version": 1, "set": "forest", "tiles": tiles}
	data.merge(changes, true)
	var registry: TileRegistry = TileRegistry.new()
	registry.add_set(JSON.stringify(data), source)
	return registry


func _grass(changes: Dictionary = {}) -> Dictionary:
	var tile: Dictionary = {"name": "Grass", "color": "#3bd46d", "walkable": "all", "blocks_sight": false, "material": "grass"}
	tile.merge(changes, true)
	return tile


func _fails(registry: TileRegistry, text: String) -> void:
	var found: bool = false
	for error: String in registry.errors:
		found = found or error.contains(text)
	assert_true(found, "an error mentions \"%s\"; got %s" % [text, registry.errors])


func test_reads_tiles() -> void:
	var registry: TileRegistry = _registry({"forest.grass": _grass(), "forest.dense_forest": _grass({"walkable": "none", "blocks_sight": true, "material": "foliage"})})
	assert_eq(registry.errors, PackedStringArray())
	assert_eq(registry.ids(), PackedStringArray(["forest.dense_forest", "forest.grass"]))
	var grass: TileRegistry.Tile = registry.get_tile("forest.grass")
	assert_true(grass.walkable)
	assert_false(grass.blocks_sight)
	assert_eq(grass.material, "grass")
	assert_eq(grass.color, Color.html("#3bd46d"))
	assert_false(registry.get_tile("forest.dense_forest").walkable)


func test_ids_carry_the_set_name() -> void:
	_fails(_registry({"rock.grass": _grass()}), "IDs are \"forest.<snake_case_name>\"")
	_fails(_registry({"forest.Tall Grass": _grass()}), "IDs are")


func test_required_fields_and_values() -> void:
	var tile: Dictionary = _grass()
	tile.erase("material")
	_fails(_registry({"forest.grass": tile}), "missing \"material\"")
	_fails(_registry({"forest.grass": _grass({"walkable": "small"})}), "\"walkable\" must be one of")
	_fails(_registry({"forest.grass": _grass({"blocks_sight": "no"})}), "\"blocks_sight\" must be")
	_fails(_registry({"forest.grass": _grass({"material": "lava"})}), "\"material\" must be one of")
	_fails(_registry({"forest.grass": _grass({"color": "#3BD46D"})}), "\"color\" must be")
	_fails(_registry({"forest.grass": _grass({"colour": "#3bd46d"})}), "unknown field \"colour\"")
	assert_false(_registry({"forest.grass": _grass({"walkable": "small"})}).has("forest.grass"), "a broken tile isn't registered")


func test_the_file_must_match_its_set() -> void:
	_fails(_registry({"forest.grass": _grass()}, {}, "rock.json"), "\"set\" is \"forest\" but the file is rock.json")
	_fails(_registry({"forest.grass": _grass()}, {"format_version": 2}), "format_version must be 1")


func test_the_project_tile_sets_are_valid() -> void:
	var registry: TileRegistry = TileRegistry.load_dir()
	assert_eq(registry.errors, PackedStringArray())
	assert_gt(registry.ids().size(), 0)
