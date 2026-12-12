extends GutTest
## Feature kits and where their features stand (E8, Q27): FeatureKit validation,
## ChunkDressing placement (golden-tested), and RegionView dressing a forest without
## changing where fighters can go.

const WIDTH: int = 48
const HEIGHT: int = 40
## The floor: a rectangle in the middle, forest all round.
const FLOOR: Rect2i = Rect2i(14, 12, 20, 16)
const KIT: String = """{
  "format_version": 1,
  "tile_set": "test",
  "features": {
    "pine": { "generator": "tree", "variants": 3, "form": "conifer", "height": [7, 10], "trunk": "#3b2f25", "foliage": "#233f29" },
    "stone": { "generator": "rock", "variants": 2, "size": [0.4, 1.0], "color": "#6b675e" }
  },
  "tiles": {
    "forest": { "ground": "#1f281b", "canopy": "#1c2f1e", "fill": { "pine": 1 }, "spacing": 2.5, "edge": { "stone": 0.2 } },
    "floor": { "ground": "#4a6339" }
  }
}"""
const GOLDEN: String = "bcc45c5a4945f70fb385fc89fcf67a94911d8fa27b470ffe48ad8860ca5322eb"
## The floor with scattered stones and a ground detail.
const SCATTER_FLOOR: String = "\"floor\": { \"ground\": \"#4a6339\", \"detail\": \"pebbles\", \"scatter\": { \"stone\": 0.5 } }"
## A palette name goes after this line of KIT.
const PALETTE_AFTER: String = "\"tile_set\": \"test\",\n"
const PALETTE: String = "\"palette\": \"forest\",\n"
## The plain floor tile's line in KIT.
const FLOOR_TILE: String = "\"floor\": { \"ground\": \"#4a6339\" }"
const GOLDEN_SCATTER: String = "8022f3a2c7193f7f7c40131da2e33cf295308327912660f7c3bfadbda11cd122"


func _map() -> RegionMap:
	var map: RegionMap = RegionMap.new()
	map.size = Vector2i(WIDTH, HEIGHT)
	map.chunks = Vector2i.ONE
	map.active = PackedByteArray([1])
	map.tile_ids = PackedStringArray(["floor", "forest"])
	map.walkable_codes = PackedByteArray([0, 1, 0])
	for y: int in HEIGHT:
		for x: int in WIDTH:
			map.codes.append(1 if FLOOR.has_point(Vector2i(x, y)) else 2)
			map.heights.append(4 if x >= 24 else 0)
	return map


func _kit() -> FeatureKit:
	var result: FeatureKit.Result = FeatureKit.parse("test", KIT)
	assert_eq(result.errors, PackedStringArray())
	return result.kit


func test_forest_kit_loads() -> void:
	var result: FeatureKit.Result = FeatureKit.load_set("forest", TileRegistry.load_dir())
	assert_eq(result.errors, PackedStringArray())
	assert_not_null(result.kit)
	assert_true(result.kit.tiles["forest.dense_forest"].fills())
	assert_eq(result.kit.palette, "forest", "the forest dithers to its palette (Q5)")
	assert_eq(result.kit.tiles["forest.water"].palette, "water", "and its water to the water palette")
	var shore: FeatureKit.Shore = result.kit.tiles["forest.water"].shore
	assert_not_null(shore, "reeds grow along the forest's water")
	for feature: String in shore.features:
		assert_eq(result.kit.features[feature].generator, "reed")
		assert_true(result.kit.features[feature].is_plant(), "reeds sway like plants")


func test_palette_names() -> void:
	var plain: FeatureKit.Result = FeatureKit.parse("test", KIT)
	assert_eq(plain.kit.palette, "", "no palette: the frame shows as rendered")
	var result: FeatureKit.Result = FeatureKit.parse("test", KIT.replace(PALETTE_AFTER, PALETTE_AFTER + PALETTE).replace("\"floor\": { \"ground\": \"#4a6339\" }", "\"floor\": { \"ground\": \"#4a6339\", \"palette\": \"water\" }"))
	assert_eq(result.errors, PackedStringArray())
	assert_eq(result.kit.palette, "forest")
	assert_eq(result.kit.tiles["floor"].palette, "water")
	assert_eq(result.kit.tiles["forest"].palette, "", "tiles default to the kit's")


func test_a_set_without_a_kit_has_none() -> void:
	var result: FeatureKit.Result = FeatureKit.load_set("no_such_set")
	assert_null(result.kit)
	assert_eq(result.errors, PackedStringArray())


func test_kit_errors() -> void:
	var cases: Dictionary[String, String] = {
		"generator": KIT.replace("\"generator\": \"rock\"", "\"generator\": \"cloud\""),
		"names no feature": KIT.replace("{ \"pine\": 1 }", "{ \"fir\": 1 }"),
		"needs a \"canopy\"": KIT.replace("\"canopy\": \"#1c2f1e\", ", ""),
		"must be a colour": KIT.replace("#3b2f25", "brown"),
		"form": KIT.replace("conifer", "palm"),
		"[min, max]": KIT.replace("[7, 10]", "[10, 7]"),
		"unknown field": KIT.replace("\"spacing\"", "\"spacin\""),
		"scatter densities": KIT.replace("\"floor\": { \"ground\": \"#4a6339\" }", "\"floor\": { \"ground\": \"#4a6339\", \"scatter\": { \"stone\": 9 } }"),
		"no walkable floor": KIT.replace("\"spacing\": 2.5,", "\"spacing\": 2.5, \"scatter\": { \"stone\": 1 },"),
		"\"detail\" must be one of": KIT.replace("\"floor\": { \"ground\": \"#4a6339\" }", "\"floor\": { \"ground\": \"#4a6339\", \"detail\": \"moss\" }"),
		"\"palette\" must name a palette": KIT.replace(PALETTE_AFTER, PALETTE_AFTER + PALETTE.replace("forest", "jungle")),
		"tile \"floor\": \"palette\" must name": KIT.replace("\"floor\": { \"ground\": \"#4a6339\" }", "\"floor\": { \"ground\": \"#4a6339\", \"palette\": 3 }"),
		"shore: \"features\" must name": KIT.replace(FLOOR_TILE, FLOOR_TILE.replace(" }", ", \"shore\": { \"density\": 4 } }")),
		"shore: \"reed\" names no feature": KIT.replace(FLOOR_TILE, FLOOR_TILE.replace(" }", ", \"shore\": { \"features\": { \"reed\": 1 } } }")),
		"shore: \"density\"": KIT.replace(FLOOR_TILE, FLOOR_TILE.replace(" }", ", \"shore\": { \"features\": { \"stone\": 1 }, \"density\": 40 } }")),
		"shore: \"cover\"": KIT.replace(FLOOR_TILE, FLOOR_TILE.replace(" }", ", \"shore\": { \"features\": { \"stone\": 1 }, \"cover\": 0 } }")),
		"shore: \"clump_size\"": KIT.replace(FLOOR_TILE, FLOOR_TILE.replace(" }", ", \"shore\": { \"features\": { \"stone\": 1 }, \"clump_size\": 0.1 } }")),
		"shore: unknown field": KIT.replace(FLOOR_TILE, FLOOR_TILE.replace(" }", ", \"shore\": { \"features\": { \"stone\": 1 }, \"size\": 2 } }")),
		"\"stems\" must be": KIT.replace("\"generator\": \"rock\", \"variants\": 2, \"size\": [0.4, 1.0], \"color\": \"#6b675e\"", "\"generator\": \"reed\", \"height\": [0.4, 1.0], \"color\": \"#6b675e\", \"stems\": 40"),
		"\"blades\" must be": KIT.replace("\"generator\": \"rock\", \"variants\": 2, \"size\": [0.4, 1.0], \"color\": \"#6b675e\"", "\"generator\": \"grass\", \"height\": [0.4, 1.0], \"color\": \"#6b675e\", \"blades\": 0"),
	}
	for expected: String in cases:
		var result: FeatureKit.Result = FeatureKit.parse("test", cases[expected])
		assert_null(result.kit, expected)
		assert_true(" ".join(result.errors).contains(expected), "%s: %s" % [expected, result.errors])


func test_scatter_stands_on_its_tile() -> void:
	var map: RegionMap = _map()
	var plain: ChunkDressing = ChunkDressing.build(map, _kit(), 5, Vector2i.ZERO)
	var dressing: ChunkDressing = ChunkDressing.build(map, _scatter_kit(), 5, Vector2i.ZERO)
	var scattered: int = 0
	var others: Array[ChunkDressing.Placement] = []
	for p: ChunkDressing.Placement in dressing.placements:
		if not p.scatter:
			others.append(p)
			continue
		scattered += 1
		var pixel: Vector2i = Vector2i(floori(p.position.x), floori(p.position.z))
		assert_eq(map.tile_at(pixel), "floor", "on the floor, not the forest")
		assert_almost_eq(p.position.y, map.ground_height(p.position.x, p.position.z), 0.0001, "on the floor's surface, slopes included")
	var area: int = FLOOR.size.x * FLOOR.size.y
	assert_between(scattered, roundi(area * 0.5 * 0.75), roundi(area * 0.5 * 1.25), "about the density")
	assert_eq(others.size(), plain.placements.size(), "scatter never moves the forest")
	for k: int in others.size():
		assert_eq(others[k].position, plain.placements[k].position)


func test_scatter_is_per_pixel() -> void:
	var map: RegionMap = _map()
	var changed: RegionMap = _map()
	var gone: Vector2i = FLOOR.position + Vector2i(3, 3)
	changed.codes[gone.y * WIDTH + gone.x] = 2
	var before: Array[Vector3] = _scatter_positions(ChunkDressing.build(map, _scatter_kit(), 5, Vector2i.ZERO), gone)
	var after: Array[Vector3] = _scatter_positions(ChunkDressing.build(changed, _scatter_kit(), 5, Vector2i.ZERO), gone)
	assert_eq(after, before, "one pixel's change leaves the others' scatter where it was")


func test_golden_scatter() -> void:
	assert_eq(Golden.sha256_hex(ChunkDressing.build(_map(), _scatter_kit(), 20261211, Vector2i.ZERO).to_bytes()), GOLDEN_SCATTER)


func _scatter_kit() -> FeatureKit:
	var result: FeatureKit.Result = FeatureKit.parse("test", KIT.replace("\"floor\": { \"ground\": \"#4a6339\" }", SCATTER_FLOOR))
	assert_eq(result.errors, PackedStringArray())
	assert_eq(result.kit.tiles["floor"].detail, "pebbles")
	return result.kit


## Scatter positions, leaving out pixel `skip`.
static func _scatter_positions(dressing: ChunkDressing, skip: Vector2i) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p: ChunkDressing.Placement in dressing.placements:
		if p.scatter and Vector2i(floori(p.position.x), floori(p.position.z)) != skip:
			out.append(p.position)
	return out


func test_unknown_tiles_are_errors_with_a_registry() -> void:
	var result: FeatureKit.Result = FeatureKit.parse("test", KIT, TileRegistry.new())
	assert_true(" ".join(result.errors).contains("isn't a known tile"))


func test_features_stand_in_the_forest_band() -> void:
	var map: RegionMap = _map()
	var dressing: ChunkDressing = ChunkDressing.build(map, _kit(), 5, Vector2i.ZERO)
	var trees: int = 0
	var stones: int = 0
	var canopy: int = 0
	for p: ChunkDressing.Placement in dressing.placements:
		var pixel: Vector2i = Vector2i(floori(p.position.x), floori(p.position.z))
		assert_eq(map.tile_at(pixel), "forest", "on forest, not floor")
		var away: float = dressing.metres(pixel.x, pixel.y)
		if p.canopy:
			canopy += 1
			assert_gt(away, ChunkDressing.TREE_BAND, "canopy trees stand beyond the fill band")
			assert_between(p.scale, ChunkDressing.CANOPY_SCALE.x, ChunkDressing.CANOPY_SCALE.y)
		elif p.feature == "pine":
			trees += 1
			assert_between(away, ChunkDressing.NEAREST, ChunkDressing.TREE_BAND)
		else:
			stones += 1
			assert_lte(away, ChunkDressing.EDGE_BAND)
		assert_eq(p.position.y, map.height_at(pixel) * RoomDef.HEIGHT_STEP, "on the floor")
	assert_gt(trees, 20)
	assert_gt(stones, 3)
	assert_gt(canopy, 0, "the far corner gets canopy trees")


func test_distances() -> void:
	var dressing: ChunkDressing = ChunkDressing.build(_map(), _kit(), 5, Vector2i.ZERO)
	assert_eq(dressing.metres(20, 20), 0.0, "floor")
	assert_eq(dressing.metres(FLOOR.position.x - 1, 20), 1.0, "next to the floor")
	assert_eq(dressing.metres(FLOOR.position.x - 6, 20), 6.0)
	assert_almost_eq(dressing.metres(0, 0), 18.0, 2.0, "the corner, 14 and 12 pixels out, by the 3-4 chamfer")
	var bare: RegionMap = _map()
	bare.codes.fill(2)
	assert_eq(ChunkDressing.build(bare, _kit(), 5, Vector2i.ZERO).metres(0, 0), INF, "no floor near the chunk")


func test_golden_dressing() -> void:
	var dressing: ChunkDressing = ChunkDressing.build(_map(), _kit(), 20261211, Vector2i.ZERO)
	assert_eq(dressing.to_bytes(), ChunkDressing.build(_map(), _kit(), 20261211, Vector2i.ZERO).to_bytes())
	assert_eq(Golden.sha256_hex(dressing.to_bytes()), GOLDEN)


func test_dressing_keeps_collision_and_adds_features() -> void:
	var map: RegionMap = _map()
	var plain: RegionView = RegionView.build(map, TileRegistry.new())
	var dressed: RegionView = RegionView.build(map, TileRegistry.new(), null, _kit(), 5)
	add_child_autofree(plain)
	add_child_autofree(dressed)
	assert_eq(_collision_faces(dressed), _collision_faces(plain), "fill tiles block where walls did")
	assert_true(dressed.nav_source.get_vertices() == plain.nav_source.get_vertices(), "the forest floor isn't navigable")
	var features: int = 0
	for node: Node in dressed.find_children("*", "MultiMeshInstance3D", true, false):
		features += (node as MultiMeshInstance3D).multimesh.instance_count
	assert_eq(features, ChunkDressing.build(map, _kit(), 5, Vector2i.ZERO).placements.size())


static func _collision_faces(view: RegionView) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for node: Node in view.find_children("*", "CollisionShape3D", true, false):
		out.append_array(((node as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces())
	return out
