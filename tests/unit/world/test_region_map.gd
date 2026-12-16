extends GutTest
## RegionMap (E6) on the forest test region: deterministic, void filled near every room,
## points on walkable floor, and joined rooms meeting level.

const SEED: int = 3
## RegionMap.to_bytes() for SEED; re-record only for an intended change.
const GOLDEN: String = "3a04a15e6e4b2e0ae7c4dc3a4bacef17a491983a0fb4031f507c20fa6e46953b"

var tiles: TileRegistry
var layout: Layout
var map: RegionMap


func before_all() -> void:
	tiles = TileRegistry.load_dir()
	var rooms: Array[RoomDef] = []
	for result: RoomLoader.Result in RoomLoader.load_all(tiles):
		rooms.append(result.room)
	layout = LayoutGenerator.generate(RegionDef.load_file("res://data/regions/forest_test.json").region, rooms, SEED)
	map = RegionMap.build(layout, tiles)


func test_golden() -> void:
	assert_true(layout.ok)
	assert_eq(Golden.sha256_hex(map.to_bytes()), GOLDEN)


func test_active_chunks_are_filled() -> void:
	var empty: int = 0
	for y: int in map.size.y:
		for x: int in map.size.x:
			if map.is_active_chunk(Vector2i(x, y) / RegionMap.CHUNK) and map.code_at(Vector2i(x, y)) == 0:
				empty += 1
	assert_eq(empty, 0, "every pixel of an active chunk has a tile")


func test_rooms_are_kept_and_everything_else_is_wall() -> void:
	var inside: Dictionary[int, bool] = {}
	for placed: Layout.Placement in layout.placements:
		for y: int in placed.oriented.size.y:
			for x: int in placed.oriented.size.x:
				if placed.oriented.is_inside(Vector2i(x, y)):
					var at: Vector2i = Vector2i(x, y) + placed.offset
					inside[at.y * map.size.x + at.x] = true
					assert_eq(map.height_at(at), placed.height_at(at), "room heights at %s" % at)
	for corridor: Layout.Corridor in layout.corridors:
		for p: Vector2i in corridor.pixels:
			inside[p.y * map.size.x + p.x] = true
	var walkable_outside: int = 0
	for i: int in map.codes.size():
		if map.codes[i] != 0 and not inside.has(i) and map.walkable_codes[map.codes[i]] == 1:
			walkable_outside += 1
	assert_eq(walkable_outside, 0, "the fill is only wall tiles")


func test_points_are_on_walkable_floor() -> void:
	assert_gt(map.spawns.size(), 0)
	for spawn: RegionMap.Spawn in map.spawns:
		var at: Vector2i = Vector2i(floori(spawn.position.x), floori(spawn.position.z))
		assert_true(map.is_walkable(at), "spawn at %s" % at)
		assert_eq(spawn.position.y, map.height_at(at) * RoomDef.HEIGHT_STEP)
	assert_eq(map.arrivals.keys().size(), layout.exits.size())
	for destination: String in map.arrivals:
		var arrival: Vector3 = map.arrivals[destination]
		assert_true(map._is_clear(Vector2i(floori(arrival.x), floori(arrival.z))), "room for a party at %s" % destination)


func test_seams_are_level() -> void:
	for link: Layout.Link in layout.links:
		for at: Vector2i in layout.connector_pixels(link.a, link.a_connector):
			assert_eq(map.height_at(at), layout.placements[link.a].height_at(at))
			assert_eq(map.height_at(at), layout.placements[link.b].height_at(at), "link %d-%d at %s" % [link.a, link.b, at])


func test_checkpoint_rooms_have_a_gathering_point() -> void:
	assert_true(map.safe_rooms.is_empty(), "no forest room is a checkpoint yet")
	var room: Rect2i = layout.placements[1].bounds()
	map.safe_rooms.append(room)
	var point: Variant = map.checkpoint_point(0)
	assert_not_null(point)
	if point != null:
		var at: Vector2i = Vector2i(floori((point as Vector3).x), floori((point as Vector3).z))
		assert_true(map.is_walkable(at), "on the floor")
		assert_true(room.has_point(at), "in the room")
		assert_eq(map.checkpoint_at(point), 0)
	assert_eq(map.checkpoint_at(Vector3(-5.0, 0.0, -5.0)), -1)
	assert_null(map.checkpoint_point(1))
	map.safe_rooms.clear()


func test_a_towns_way_out_is_at_its_road_end() -> void:
	# A town is one room joined to nothing: its connector, the end of its road, is where the
	# party leaves and arrives. Exit rooms joined into a region keep the far end.
	var rooms: Array[RoomDef] = []
	for result: RoomLoader.Result in RoomLoader.load_all(tiles):
		rooms.append(result.room)
	var town: Layout = LayoutGenerator.generate(RegionDef.load_file("res://data/regions/village_a.json").region, rooms, 1)
	assert_true(town.ok, str(town.errors))
	var town_map: RegionMap = RegionMap.build(town, tiles)
	var exit: Vector3 = town_map.arrivals["forest_test"]
	var nearest: float = INF
	for p: Vector2i in town.connector_pixels(town.exits["forest_test"], 0):
		nearest = minf(nearest, Vector2(p).distance_to(Vector2(exit.x, exit.z)))
	assert_lt(nearest, 8.0, "beside the road's end")
	for destination: String in map.arrivals:
		var placed: int = layout.exits[destination]
		var far: float = INF
		for p: Vector2i in layout.connector_pixels(placed, 0):
			far = minf(far, Vector2(p).distance_to(Vector2(map.arrivals[destination].x, map.arrivals[destination].z)))
		assert_gt(far, 15.0, "the forest's exit %s is at the far end of its room" % destination)
