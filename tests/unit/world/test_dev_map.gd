extends GutTest
## The map's data: MapImage (codes, palette, bounds) and ExploredMap.


func _map() -> RegionMap:
	var map: RegionMap = RegionMap.new()
	map.size = Vector2i(130, 70)
	map.tile_ids = PackedStringArray(["forest", "grass"])
	map.walkable_codes = PackedByteArray([0, 0, 1])
	map.codes.resize(map.size.x * map.size.y)
	map.codes.fill(1)
	for y: int in range(10, 20):
		for x: int in range(70, 90):
			map.codes[y * map.size.x + x] = 2
	map.heights.resize(map.codes.size())
	map.chunks = Vector2i(3, 2)
	map.active = PackedByteArray([0, 1, 0, 0, 0, 0])
	return map


func test_codes_image_is_the_map() -> void:
	var map: RegionMap = _map()
	var image: Image = MapImage.codes(map)
	assert_eq(image.get_size(), map.size)
	assert_eq(image.get_pixel(75, 15).r8, 2)
	assert_eq(image.get_pixel(5, 5).r8, 1)


func test_walkable_lookup_marks_walkable_codes() -> void:
	var image: Image = MapImage.walkable(_map())
	assert_eq(image.get_size(), Vector2i(256, 1))
	assert_eq(image.get_pixel(0, 0).r8, 0, "void")
	assert_eq(image.get_pixel(1, 0).r8, 0, "forest blocks")
	assert_eq(image.get_pixel(2, 0).r8, 255, "grass is walkable")
	assert_eq(image.get_pixel(3, 0).r8, 0, "unused codes")


func test_active_bounds_cover_active_chunks() -> void:
	assert_eq(MapImage.active_bounds(_map()), Rect2i(64, 0, 64, 64))
	var none: RegionMap = _map()
	none.active.fill(0)
	assert_eq(MapImage.active_bounds(none), Rect2i(Vector2i.ZERO, none.size), "the whole map when nothing is active")


func test_explored_reveals_a_disc_once() -> void:
	var explored: ExploredMap = ExploredMap.new(Vector2i(130, 70))
	assert_eq(explored.cells, Vector2i(33, 18), "whole cells cover the map")
	assert_false(explored.is_explored(Vector2i(40, 40)))
	assert_true(explored.reveal(Vector2(40.0, 40.0), 10.0))
	assert_eq(explored.version, 1)
	assert_true(explored.is_explored(Vector2i(40, 40)))
	assert_true(explored.is_explored(Vector2i(47, 40)))
	assert_false(explored.is_explored(Vector2i(56, 40)), "outside the radius")
	assert_false(explored.reveal(Vector2(40.0, 40.0), 10.0), "nothing new")
	assert_eq(explored.version, 1)
	assert_false(explored.reveal(Vector2(-100.0, -100.0), 10.0), "off the map")
	assert_eq(explored.image().get_size(), explored.cells)


func test_nearest_walkable_searches_rings() -> void:
	var map: RegionMap = _map()
	assert_eq(map.nearest_walkable(Vector2i(75, 15), 5), Vector2i(75, 15), "already walkable")
	assert_eq(map.nearest_walkable(Vector2i(60, 15), 12), Vector2i(70, 15), "ten pixels left of the grass")
	assert_eq(map.nearest_walkable(Vector2i(80, 25), 12), Vector2i(80, 19), "below it")
	assert_null(map.nearest_walkable(Vector2i(10, 60), 12), "nothing within reach")
	var seen: Dictionary[Vector2i, bool] = {}
	var ring: RegionMap = RegionMap.new()
	ring.size = Vector2i(9, 9)
	ring.walkable_codes = PackedByteArray([0, 1])
	ring.codes.resize(81)
	for k: int in 81:
		ring.codes.fill(0)
		ring.codes[k] = 1
		seen[ring.nearest_walkable(Vector2i(4, 4), 4)] = true
	assert_eq(seen.size(), 81, "the rings visit every pixel")
