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
	}
	for expected: String in cases:
		var result: FeatureKit.Result = FeatureKit.parse("test", cases[expected])
		assert_null(result.kit, expected)
		assert_true(" ".join(result.errors).contains(expected), "%s: %s" % [expected, result.errors])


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
