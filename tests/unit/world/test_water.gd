extends GutTest
## Low tiles (RegionMap.low_codes): water. It never fills the void, fighters can't walk
## into it, sight, aim and projectiles pass over it, navigation leaves it out, and the
## floor dips into it at the shore, the same in the map and the mesh.

const WIDTH: int = 24
const HEIGHT: int = 16
## The pond, in the middle of a floor walled round its edge.
const POND: Rect2i = Rect2i(10, 5, 4, 6)
const STEP: float = 1.0 / 60.0
const KNIGHT: PlayerClassDef = preload("res://data/combat/classes/knight.tres")

var world: CombatWorld
var view: RegionView


func before_each() -> void:
	world = CombatWorld.new()
	add_child_autofree(world)
	world.terrain = _pond_map()
	view = RegionView.build(world.terrain, TileRegistry.load_dir())
	world.add_child(view)
	await wait_physics_frames(2)


static func _pond_map() -> RegionMap:
	var map: RegionMap = RegionMap.new()
	map.size = Vector2i(WIDTH, HEIGHT)
	map.chunks = Vector2i.ONE
	map.active = PackedByteArray([1])
	map.tile_ids = PackedStringArray(["forest.grass", "forest.dense_forest", "forest.water"])
	map.walkable_codes = PackedByteArray([0, 1, 0, 0])
	map.low_codes = PackedByteArray([0, 0, 0, 1])
	for y: int in HEIGHT:
		for x: int in WIDTH:
			var edge: bool = x == 0 or y == 0 or x == WIDTH - 1 or y == HEIGHT - 1
			map.codes.append(2 if edge else (3 if POND.has_point(Vector2i(x, y)) else 1))
			map.heights.append(40)
	return map


func _fighter(fighter: Fighter, at: Vector2) -> Fighter:
	world.add_fighter(fighter, Vector3(at.x, world.ground_at(at.x, at.y), at.y))
	return fighter


func _player(at: Vector2) -> PlayerFighter:
	var player: PlayerFighter = PlayerFighter.new()
	player.setup(KNIGHT, 0)
	return _fighter(player, at)


func test_registry_tiles_are_low_when_see_through_and_unwalkable() -> void:
	var tiles: TileRegistry = TileRegistry.load_dir()
	assert_false(tiles.get_tile("forest.water").walkable)
	assert_false(tiles.get_tile("forest.water").blocks_sight)
	assert_eq(tiles.get_tile("forest.water").material, "water")
	assert_true(tiles.get_tile("forest.long_grass").walkable)


func test_water_never_fills_the_void() -> void:
	var map: RegionMap = RegionMap.new()
	map.size = Vector2i(RegionMap.CHUNK, RegionMap.CHUNK)
	map.chunks = Vector2i.ONE
	map.active = PackedByteArray([1])
	map.tile_ids = PackedStringArray(["floor", "wall", "water"])
	map.walkable_codes = PackedByteArray([0, 1, 0, 0])
	map.low_codes = PackedByteArray([0, 0, 0, 1])
	map.codes.resize(map.size.x * map.size.y)
	map.heights.resize(map.size.x * map.size.y)
	map.codes[5 * map.size.x + 5] = 2
	map.codes[40 * map.size.x + 40] = 3
	map._fill_void()
	assert_eq(map.code_at(Vector2i(41, 41)), 2, "next to the water, the nearest wall fills")
	assert_eq(map.code_at(Vector2i(40, 40)), 3)


func test_fighters_cant_walk_into_water() -> void:
	var player: PlayerFighter = _player(Vector2(5.5, 8.0))
	for i: int in 120:
		var input: CombatInput = CombatInput.new()
		input.move = Vector2.RIGHT
		player.apply_input(input)
		world.step(STEP)
	assert_between(player.position.x, POND.position.x - 1.0, POND.position.x + ShoreField.IN, "stopped at the water's edge")


func test_sight_and_aim_cross_water() -> void:
	var eye: Vector3 = Vector3(6.5, world.ground_at(6.5, 8.0) + Fighter.AIM_HEIGHT, 8.0)
	assert_false(world.wall_between(eye, eye + Vector3(12.0, 0.0, 0.0)), "nothing blocks sight over the pond")
	var player: PlayerFighter = _player(Vector2(6.5, 8.0))
	var enemy: EnemyFighter = EnemyFighter.new()
	enemy.setup(EnemyDef.load_id("stoic_soul"), world.rng_for("test"))
	_fighter(enemy, Vector2(18.5, 8.0))
	assert_almost_eq(world.distance_to_first(player, Vector3.RIGHT, 20.0), 12.0 - enemy.body_radius, 0.05, "the aim line reaches across")


func test_navigation_leaves_the_water_out() -> void:
	# x, y, z per vertex, three vertices per triangle.
	var coords: PackedFloat32Array = view.nav_source.get_vertices()
	assert_gt(coords.size(), 0)
	for k: int in range(0, coords.size(), 9):
		var middle: Vector3 = (Vector3(coords[k], coords[k + 1], coords[k + 2]) + Vector3(coords[k + 3], coords[k + 4], coords[k + 5]) + Vector3(coords[k + 6], coords[k + 7], coords[k + 8])) / 3.0
		assert_false(Rect2(POND).grow(-0.01).has_point(Vector2(middle.x, middle.z)), "no navigable triangle over the pond at %s" % middle)


func test_the_waterline_stays_near_the_pixel_edges_and_off_their_centres() -> void:
	var map: RegionMap = world.terrain
	var level: float = 40 * RoomDef.HEIGHT_STEP - RegionMap.LOW_DROP
	var pond: Rect2 = Rect2(POND)
	var wet_land: int = 0
	var dry_water: int = 0
	for y: int in HEIGHT:
		for x: int in WIDTH:
			var at: Vector2i = Vector2i(x, y)
			var centre: Vector2 = Vector2(at) + Vector2(0.5, 0.5)
			if map.is_walkable(at):
				assert_gt(map.ground_height(centre.x, centre.y), level, "walkable centre %s is dry" % at)
			var cell: ShoreField.Cell = map.shore_cell(at)
			if cell == null:
				continue
			if pond.has_point(centre):
				assert_lt(cell.g_at(0.5, 0.5), 0.0, "pond centre %s is water" % at)
			for b: int in ShoreField.SUB + 1:
				for a: int in ShoreField.SUB + 1:
					var point: Vector2 = Vector2(at) + Vector2(a, b) / ShoreField.SUB
					var g: float = cell.g[cell.at(a, b)]
					var inside: bool = pond.grow(-0.001).has_point(point)
					if not inside and g <= 0.0:
						wet_land += 1
						assert_lt(_outside(pond, point), ShoreField.FAR + 0.001, "water reaches at most FAR onto land at %s" % point)
					elif inside and g > 0.0:
						dry_water += 1
						assert_lt(-_outside(pond, point), ShoreField.IN + 0.001, "land reaches at most IN into water at %s" % point)
					if g > 0.0:
						assert_gt(cell.heights[cell.at(a, b)], level - 0.0001, "land is above the water at %s" % point)
					else:
						assert_lt(cell.heights[cell.at(a, b)], level + 0.0001, "and water above the floor at %s" % point)
	assert_gt(wet_land, 0, "water reaches onto the land in places")
	assert_gt(dry_water, 0, "and land rounds into the water in places")
	var west: PackedFloat32Array = map.corner_heights(POND.position + Vector2i(-1, 1))
	assert_almost_eq(west[0], 40 * RoomDef.HEIGHT_STEP, 0.0001, "a corner a pixel from the water stays dry")


## Signed distance from `point` to the rectangle's edge: positive outside.
static func _outside(rect: Rect2, point: Vector2) -> float:
	var dx: float = maxf(rect.position.x - point.x, point.x - rect.end.x)
	var dy: float = maxf(rect.position.y - point.y, point.y - rect.end.y)
	if dx <= 0.0 and dy <= 0.0:
		return maxf(dx, dy)
	return Vector2(maxf(dx, 0.0), maxf(dy, 0.0)).length()


func test_the_shore_matches_in_map_and_mesh() -> void:
	var map: RegionMap = world.terrain
	var grid: RegionView.ChunkGrid = RegionView.ChunkGrid.new(map, Vector2i.ZERO)
	for y: int in HEIGHT:
		for x: int in WIDTH:
			if map.is_walkable(Vector2i(x, y)):
				assert_eq(grid.corners(x + RegionView.ChunkGrid.BORDER, y + RegionView.ChunkGrid.BORDER), map.corner_heights(Vector2i(x, y)), "pixel %d, %d" % [x, y])


func test_barriers_follow_the_waterline() -> void:
	var fence: StaticBody3D = view.find_child("Barriers", true, false)
	assert_not_null(fence)
	var faces: PackedVector3Array = ((fence.get_child(0) as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces()
	var off_grid: int = 0
	for k: int in range(0, faces.size(), 3):
		for corner: Vector3 in [faces[k], faces[k + 1], faces[k + 2]]:
			if not is_equal_approx(corner.x, roundf(corner.x)) and not is_equal_approx(corner.z, roundf(corner.z)):
				off_grid += 1
			var cell: ShoreField.Cell = world.terrain.shore_cell(Vector2i(floori(corner.x), floori(corner.z)))
			if cell != null and absf(corner.x - roundf(corner.x)) > 0.01 and absf(corner.z - roundf(corner.z)) > 0.01:
				assert_almost_eq(cell.g_at(corner.x - floorf(corner.x), corner.z - floorf(corner.z)), 0.0, 0.02, "barrier corners lie on the line")
	assert_gt(off_grid, 0, "the fence follows the line, not the pixel edges")


func test_water_gets_a_water_mesh() -> void:
	var water: MeshInstance3D = view.find_child("Water", true, false)
	assert_not_null(water)
	assert_eq(water.material_override, view.materials.water)
