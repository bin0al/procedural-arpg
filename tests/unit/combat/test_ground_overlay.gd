extends GutTest
## GroundOverlay: the ground cues under fighters (ring, aim line, guard, swing) take the
## floor's height at each sample, so they lie on slopes instead of sinking into them.

const WIDTH: int = 24
const HEIGHT: int = 12

var world: CombatWorld


func before_each() -> void:
	world = CombatWorld.new()
	add_child_autofree(world)
	world.terrain = _slope_map()


## Floor everywhere, rising a step (0.25 m) a pixel eastward.
static func _slope_map() -> RegionMap:
	var map: RegionMap = RegionMap.new()
	map.size = Vector2i(WIDTH, HEIGHT)
	map.chunks = Vector2i.ONE
	map.active = PackedByteArray([1])
	map.tile_ids = PackedStringArray(["floor"])
	map.walkable_codes = PackedByteArray([0, 1])
	for y: int in HEIGHT:
		for x: int in WIDTH:
			map.codes.append(1)
			map.heights.append(x)
	return map


func _overlay(mesh_and_samples: Array, at: Vector2, facing: Vector3, length: float = 1.0) -> GroundOverlay:
	var overlay: GroundOverlay = GroundOverlay.new()
	overlay.use(mesh_and_samples)
	world.add_child(overlay)
	overlay.global_transform = Transform3D(Basis.looking_at(facing, Vector3.UP), Vector3(at.x, world.ground_at(at.x, at.y), at.y))
	overlay.scale = Vector3(1.0, 1.0, length)
	overlay.conform(world)
	return overlay


func _heights(overlay: GroundOverlay) -> PackedFloat32Array:
	return overlay.material.get_shader_parameter("heights")


func test_a_line_up_a_slope_climbs_with_it() -> void:
	var line: GroundOverlay = _overlay(GroundOverlay.strip(0.1, 8), Vector2(5.5, 6.5), Vector3.RIGHT, 4.0)
	var heights: PackedFloat32Array = _heights(line)
	for k: int in 9:
		var x: float = 5.5 + 4.0 * k / 8.0
		assert_almost_eq(heights[k], world.ground_at(x, 6.5) - world.ground_at(5.5, 6.5), 0.001, "sample %d" % k)
	assert_almost_eq(heights[8], 1.0, 0.05, "4 m east is 1 m higher")


func test_a_ring_tilts_with_the_slope() -> void:
	var ring: GroundOverlay = _overlay(GroundOverlay.ring(0.5, 0.7, 8), Vector2(10.5, 6.5), Vector3.FORWARD)
	var heights: PackedFloat32Array = _heights(ring)
	assert_almost_eq(heights[0], 0.6 * RoomDef.HEIGHT_STEP, 0.01, "east side higher")
	assert_almost_eq(heights[4], -0.6 * RoomDef.HEIGHT_STEP, 0.01, "west side lower")
	assert_almost_eq(heights[2], 0.0, 0.01, "level across the slope")


func test_without_terrain_cues_lie_flat() -> void:
	world.terrain = null
	var sector: GroundOverlay = _overlay(GroundOverlay.sector(2.0, 160.0), Vector2(5.0, 5.0), Vector3.RIGHT)
	for k: int in sector.samples.size():
		assert_eq(_heights(sector)[k], 0.0)
	assert_lte(sector.samples.size(), GroundOverlay.MAX_SAMPLES)
	assert_lte(GroundOverlay.sector(2.0, 360.0)[1].size(), GroundOverlay.MAX_SAMPLES, "even a full circle fits")
