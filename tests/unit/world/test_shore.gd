extends GutTest
## The waterline (ShoreField) and what grows on it (ChunkDressing's shore features): the
## line is seeded and smooth, reeds stand only near it, in clumps with gaps between, in
## the land's palette, and the same seed gives the same shore.

const WIDTH: int = 40
const HEIGHT: int = 30
## A long pond, walled round the map's edge, so the shore is long enough for clumps.
const POND: Rect2i = Rect2i(6, 8, 28, 12)
const REGION_SEED: int = 20261212


static func _pond_map(seed_value: int = 7) -> RegionMap:
	var map: RegionMap = RegionMap.new()
	map.size = Vector2i(WIDTH, HEIGHT)
	map.chunks = Vector2i.ONE
	map.active = PackedByteArray([1])
	map.seed_value = seed_value
	map.tile_ids = PackedStringArray(["forest.grass", "forest.dense_forest", "forest.water"])
	map.walkable_codes = PackedByteArray([0, 1, 0, 0])
	map.low_codes = PackedByteArray([0, 0, 0, 1])
	for y: int in HEIGHT:
		for x: int in WIDTH:
			var edge: bool = x == 0 or y == 0 or x == WIDTH - 1 or y == HEIGHT - 1
			map.codes.append(2 if edge else (3 if POND.has_point(Vector2i(x, y)) else 1))
			map.heights.append(40)
	return map


static func _kit() -> FeatureKit:
	return FeatureKit.load_set("forest", TileRegistry.load_dir()).kit


func _shore_placements(map: RegionMap, region_seed: int = REGION_SEED) -> Array[ChunkDressing.Placement]:
	var out: Array[ChunkDressing.Placement] = []
	var kit: FeatureKit = _kit()
	var shore_features: Dictionary = kit.tiles["forest.water"].shore.features
	for placement: ChunkDressing.Placement in ChunkDressing.build(map, kit, region_seed, Vector2i.ZERO).placements:
		if shore_features.has(placement.feature):
			out.append(placement)
	return out


func test_the_line_depends_on_the_seed() -> void:
	var a: ShoreField.Cell = _pond_map(1).shore_cell(POND.position + Vector2i(5, -1))
	var b: ShoreField.Cell = _pond_map(2).shore_cell(POND.position + Vector2i(5, -1))
	var again: ShoreField.Cell = _pond_map(1).shore_cell(POND.position + Vector2i(5, -1))
	assert_eq(a.g, again.g, "same seed, same line")
	assert_ne(a.g, b.g, "another seed, another line")


func test_a_straight_edge_wanders() -> void:
	var map: RegionMap = _pond_map()
	var edge: int = POND.position.y
	var low: float = INF
	var high: float = -INF
	# Down each sub-column across the land pixel and the water pixel below it.
	for x: int in range(POND.position.x + 3, POND.end.x - 3):
		var land: ShoreField.Cell = map.shore_cell(Vector2i(x, edge - 1))
		var water: ShoreField.Cell = map.shore_cell(Vector2i(x, edge))
		for a: int in ShoreField.SUB:
			var u: float = (a + 0.5) / ShoreField.SUB
			for k: int in 81:
				var y: float = edge - 1.0 + k / 40.0
				var g: float = land.g_at(u, y - (edge - 1)) if y < edge else water.g_at(u, minf(y - edge, 1.0))
				if g <= 0.0:
					low = minf(low, y)
					high = maxf(high, y)
					break
	assert_gt(high - low, 0.25, "the line isn't a ruled edge")
	assert_between(low, edge - ShoreField.FAR, float(edge) + ShoreField.IN)
	assert_between(high, edge - ShoreField.FAR, float(edge) + ShoreField.IN)


func test_reeds_grow_only_near_the_line() -> void:
	var map: RegionMap = _pond_map()
	var placements: Array[ChunkDressing.Placement] = _shore_placements(map)
	assert_gt(placements.size(), 20)
	for placement: ChunkDressing.Placement in placements:
		var at: Vector2i = Vector2i(floori(placement.position.x), floori(placement.position.z))
		var cell: ShoreField.Cell = map.shore_cell(at)
		assert_not_null(cell, "on a shore pixel")
		var g: float = cell.g_at(placement.position.x - at.x, placement.position.z - at.y)
		assert_between(g, -ChunkDressing.SHORE_WATER, ChunkDressing.SHORE_LAND, "within the band at %s" % placement.position)
		assert_almost_eq(placement.position.y, map.ground_height(placement.position.x, placement.position.z), 0.0001, "on the floor, under the water or not")
		assert_true(map.is_walkable(placement.palette_pixel), "drawn in the land's palette")


func test_reeds_grow_in_clumps_with_gaps() -> void:
	var map: RegionMap = _pond_map()
	var placements: Array[ChunkDressing.Placement] = _shore_placements(map)
	# Count reeds per metre of the pond's north shore.
	var counts: PackedInt32Array = PackedInt32Array()
	counts.resize(POND.size.x)
	for placement: ChunkDressing.Placement in placements:
		if placement.position.z < POND.position.y + 0.5:
			var x: int = floori(placement.position.x) - POND.position.x
			if x >= 0 and x < POND.size.x:
				counts[x] += 1
	var empty: int = 0
	var thickest: int = 0
	for count: int in counts:
		empty += 1 if count == 0 else 0
		thickest = maxi(thickest, count)
	assert_gt(empty, 2, "stretches of bare shore between clumps: %s" % counts)
	assert_gt(thickest, 4, "and thick clumps: %s" % counts)


func test_shore_dressing_is_deterministic() -> void:
	var first: ChunkDressing = ChunkDressing.build(_pond_map(), _kit(), REGION_SEED, Vector2i.ZERO)
	var second: ChunkDressing = ChunkDressing.build(_pond_map(), _kit(), REGION_SEED, Vector2i.ZERO)
	assert_eq(Golden.sha256_hex(first.to_bytes()), Golden.sha256_hex(second.to_bytes()))
	var other: ChunkDressing = ChunkDressing.build(_pond_map(), _kit(), REGION_SEED + 1, Vector2i.ZERO)
	assert_ne(Golden.sha256_hex(first.to_bytes()), Golden.sha256_hex(other.to_bytes()), "another seed, other clumps")


func test_reeds_in_the_water_draw_in_the_forest_palette() -> void:
	var map: RegionMap = _pond_map()
	var kit: FeatureKit = _kit()
	var view: RegionView = RegionView.build(map, TileRegistry.load_dir(), null, kit, REGION_SEED)
	add_child_autofree(view)
	var in_water: int = 0
	for placement: ChunkDressing.Placement in _shore_placements(map):
		if map.is_low_code(map.code_at(Vector2i(floori(placement.position.x), floori(placement.position.z)))):
			in_water += 1
	assert_gt(in_water, 0, "some reeds stand in the water")
	for node: Node in view.find_children("*", "MultiMeshInstance3D", true, false):
		var instance: MultiMeshInstance3D = node
		if instance.name.begins_with("reeds") or instance.name.begins_with("cattails"):
			assert_false(instance.name.contains("_p"), "%s draws in palette 0" % instance.name)
			assert_eq(instance.material_override, view.materials.group(0).plants)
