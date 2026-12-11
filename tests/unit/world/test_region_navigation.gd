extends GutTest
## RegionNavigation (E6): size classes and ledges. A 2-pixel gap in a wall passes class
## 2 but not class 3; a ledge too tall to climb splits the navmesh.

const WIDTH: int = 30
const HEIGHT: int = 14
const WALL_X: int = 10
const GAP: Array[int] = [6, 7]
const LEDGE_X: int = 20

var navigation: RegionNavigation


func before_each() -> void:
	var map: RegionMap = RegionMap.new()
	map.size = Vector2i(WIDTH, HEIGHT)
	map.chunks = Vector2i.ONE
	map.active = PackedByteArray([1])
	map.tile_ids = PackedStringArray(["floor", "wall"])
	map.walkable_codes = PackedByteArray([0, 1, 0])
	for y: int in HEIGHT:
		for x: int in WIDTH:
			var edge: bool = x == 0 or y == 0 or x == WIDTH - 1 or y == HEIGHT - 1
			var wall: bool = edge or (x == WALL_X and not GAP.has(y))
			map.codes.append(2 if wall else 1)
			map.heights.append(8 if x >= LEDGE_X else 0)
	navigation = RegionNavigation.create(RegionView.build(map, TileRegistry.new()))
	add_child_autofree(navigation)


func _end(size_class: int, from: Vector3, to: Vector3) -> Vector3:
	var path: PackedVector3Array = navigation.path(size_class, from, to)
	assert_gt(path.size(), 0, "a path for class %d" % size_class)
	return path[path.size() - 1] if path.size() > 0 else from


func test_a_two_pixel_gap_passes_class_two() -> void:
	var end: Vector3 = _end(2, Vector3(5.0, 0.0, 7.0), Vector3(15.0, 0.0, 7.0))
	assert_almost_eq(end.x, 15.0, 0.6, "through the gap")


func test_a_two_pixel_gap_stops_class_three() -> void:
	var end: Vector3 = _end(3, Vector3(5.0, 0.0, 7.0), Vector3(15.0, 0.0, 7.0))
	assert_lt(end.x, float(WALL_X), "stays on its side")


func test_paths_dont_climb_ledges() -> void:
	var end: Vector3 = _end(2, Vector3(15.0, 0.0, 7.0), Vector3(25.0, 2.0, 7.0))
	assert_lt(end.x, float(LEDGE_X), "stops below the ledge")
	assert_lt(end.y, 1.0, "on the lower floor (the navmesh sits up to 0.5 m above it), not the upper one at 2 m")
