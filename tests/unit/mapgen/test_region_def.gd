extends GutTest
## RegionDef: parsing data/regions/*.json and exit zones.

const VALID: Dictionary = {
	"format_version": 1,
	"room_set": "forest",
	"size": [400, 300],
	"rooms": 12,
	"exits": [
		{"destination": "town_a", "side": "s", "span": [0.25, 0.75]},
		{"destination": "coast", "side": "e", "span": [0, 0.5], "depth": 40},
	],
}


func _parse(changes: Dictionary = {}) -> RegionDef.Result:
	var data: Dictionary = VALID.duplicate(true)
	data.merge(changes, true)
	return RegionDef.parse("test_region", JSON.stringify(data))


func _fails(changes: Dictionary, text: String) -> void:
	var result: RegionDef.Result = _parse(changes)
	assert_null(result.region, "fails: %s" % text)
	var found: bool = false
	for error: String in result.errors:
		if error.begins_with("test_region.json: ") and error.contains(text):
			found = true
	assert_true(found, "an error mentions \"%s\": %s" % [text, result.errors])


func test_a_valid_region_loads() -> void:
	var result: RegionDef.Result = _parse()
	assert_eq(result.errors, PackedStringArray())
	var region: RegionDef = result.region
	assert_eq(region.room_set, "forest")
	assert_eq(region.size, Vector2i(400, 300))
	assert_eq(region.rooms, 12)
	assert_eq(region.exits.size(), 2)
	assert_eq(region.exits[0].depth, 75, "default depth is a quarter of the region across that side")
	assert_eq(region.exits[1].depth, 40)


func test_exit_zones() -> void:
	var region: RegionDef = _parse().region
	assert_eq(region.exits[0].zone(region.size), Rect2i(100, 225, 200, 75), "south, middle half")
	assert_eq(region.exits[1].zone(region.size), Rect2i(360, 0, 40, 150), "east, top half")
	var west: RegionDef = _parse({"exits": [{"destination": "a", "side": "w", "span": [0.5, 1], "depth": 10}, {"destination": "b", "side": "n"}]}).region
	assert_eq(west.exits[0].zone(west.size), Rect2i(0, 150, 10, 150))
	assert_eq(west.exits[1].zone(west.size), Rect2i(0, 0, 400, 75), "span defaults to the whole side")


func test_the_shipped_regions_load() -> void:
	for path: String in Golden.find_files(RegionDef.ROOT, ".json"):
		assert_eq(RegionDef.load_file(path).errors, PackedStringArray(), path)


func test_errors() -> void:
	_fails({"format_version": 2}, "format_version")
	_fails({"extra": 1}, "unknown field \"extra\"")
	_fails({"room_set": "Forest"}, "room_set")
	_fails({"size": [10, 300]}, "size")
	_fails({"rooms": 0}, "rooms")
	_fails({"exits": []}, "exits")
	_fails({"exits": [{"destination": "a", "side": "up"}]}, "side")
	_fails({"exits": [{"destination": "a", "side": "n", "span": [0.6, 0.4]}]}, "span")
	_fails({"exits": [{"destination": "a", "side": "n", "depth": 301}]}, "depth")
	_fails({"exits": [{"destination": "a", "side": "n"}, {"destination": "a", "side": "s"}]}, "two exits lead to \"a\"")
	_fails({"exits": [{"destination": "a", "side": "n", "zone": 1}]}, "unknown field \"zone\"")


func test_corridor_settings() -> void:
	var defaults: RegionDef = _parse().region
	assert_eq([defaults.corridor_style, defaults.loop_reach, defaults.spawn_spacing], ["curved", 0, RegionDef.DEFAULT_SPAWN_SPACING])
	var custom: RegionDef = _parse({"corridors": {"style": "straight", "reach": 250, "spawn_spacing": 0}}).region
	assert_eq([custom.corridor_style, custom.loop_reach, custom.spawn_spacing], ["straight", 250, 0])
	_fails({"corridors": {"style": "wiggly"}}, "style")
	_fails({"corridors": {"reach": -1}}, "reach")
	_fails({"corridors": {"spawn_spacing": 1.5}}, "spawn_spacing")
	_fails({"corridors": {"width": 3}}, "unknown field \"width\"")
	_fails({"corridors": 3}, "\"corridors\" must be an object")


func test_mob_pool() -> void:
	var none: RegionDef = _parse().region
	assert_true(none.mob_pool.is_empty(), "no pool, no enemies")
	assert_eq(none.group_size, RegionDef.DEFAULT_GROUP_SIZE)
	var region: RegionDef = _parse({"mob_pool": {"furious_soul": 3, "stoic_soul": 1}, "group_size": [2, 4]}).region
	assert_eq(region.mob_pool, {"furious_soul": 3, "stoic_soul": 1} as Dictionary[String, int])
	assert_eq(region.group_size, Vector2i(2, 4))
	_fails({"mob_pool": {"furious_soul": 0}}, "weight")
	_fails({"mob_pool": {"Furious": 1}}, "snake_case")
	_fails({"mob_pool": [1]}, "\"mob_pool\" must be an object")
	_fails({"group_size": [5, 2]}, "group_size")
	_fails({"group_size": [0, 2]}, "group_size")


func test_shipped_mob_pools_name_real_enemies() -> void:
	var enemies: PackedStringArray = EnemyDef.all_ids()
	for path: String in Golden.find_files(RegionDef.ROOT, ".json"):
		for enemy_id: String in RegionDef.load_file(path).region.mob_pool:
			assert_true(enemies.has(enemy_id), "%s: %s is in data/enemies/" % [path, enemy_id])


func test_challenge_level() -> void:
	assert_eq(_parse().region.level, 1, "level 1 unless it says otherwise")
	assert_eq(_parse({"level": 7}).region.level, 7)
	_fails({"level": 0}, "\"level\"")
	_fails({"level": 2.5}, "\"level\"")
	assert_eq(RegionDef.load_file(RegionDef.ROOT.path_join("forest_test.json")).region.level, 2)
