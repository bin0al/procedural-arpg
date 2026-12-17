extends GutTest
## SpawnPlan (E7) on the forest test region: deterministic, groups of the region's size
## at every marker, members on walkable floor, and the mob pool's mix.

const LAYOUT_SEED: int = 3
const SPAWN_SEED: int = 5
## SpawnPlan.to_bytes() for these seeds; re-record only for an intended change.
const GOLDEN: String = "f96bea878cfb76af2d670abab147fc0ad0c17b0180d763eeafcec78a31a51a52"

var region: RegionDef
var map: RegionMap
var members: Array[SpawnPlan.Member]


func before_all() -> void:
	var tiles: TileRegistry = TileRegistry.load_dir()
	var rooms: Array[RoomDef] = []
	for result: RoomLoader.Result in RoomLoader.load_all(tiles):
		rooms.append(result.room)
	region = RegionDef.load_file("res://data/regions/forest_test.json").region
	map = RegionMap.build(LayoutGenerator.generate(region, rooms, LAYOUT_SEED), tiles)
	members = SpawnPlan.plan(map, region, SPAWN_SEED)


func test_golden() -> void:
	assert_eq(Golden.sha256_hex(SpawnPlan.to_bytes(members)), GOLDEN)
	assert_eq(SpawnPlan.to_bytes(SpawnPlan.plan(map, region, SPAWN_SEED)), SpawnPlan.to_bytes(members), "same seed, same plan")


func test_a_group_at_every_marker() -> void:
	assert_gt(map.spawns.size(), 0)
	var counts: Dictionary[int, int] = {}
	for member: SpawnPlan.Member in members:
		counts[member.group] = counts.get(member.group, 0) + 1
	assert_eq(counts.size(), map.spawns.size())
	for group: int in counts:
		if map.spawns[group].count > 0:
			assert_eq(counts[group], map.spawns[group].count, "group %d sets its count" % group)
		else:
			assert_between(counts[group], region.group_size.x, region.group_size.y, "group %d" % group)


func test_members_stand_on_walkable_floor_near_their_marker() -> void:
	for member: SpawnPlan.Member in members:
		var pixel: Vector2i = Vector2i(floori(member.position.x), floori(member.position.z))
		assert_true(map.is_walkable(pixel), "%s at %s" % [member.enemy_id, pixel])
		var spawn: RegionMap.Spawn = map.spawns[member.group]
		var reach: float = maxf(SpawnPlan.MIN_GROUP_RADIUS, spawn.radius) * sqrt(2.0) + 1.0
		assert_lt(Vector2(member.position.x - spawn.position.x, member.position.z - spawn.position.z).length(), reach)


func test_a_marker_can_fix_its_count_and_enemy() -> void:
	assert_gt(map.spawns.size(), 3)
	var saved: Array = map.spawns.slice(0, 3).map(func(s: RegionMap.Spawn) -> Array: return [s.count, s.enemy])
	map.spawns[0].count = 2
	map.spawns[1].enemy = "stoic_soul"
	map.spawns[2].count = 1
	map.spawns[2].enemy = "furious_soul"
	var planned: Array[SpawnPlan.Member] = SpawnPlan.plan(map, region, SPAWN_SEED)
	for i: int in 3:
		map.spawns[i].count = saved[i][0]
		map.spawns[i].enemy = saved[i][1]
	var by_group: Dictionary[int, Array] = {}
	for member: SpawnPlan.Member in planned:
		if not by_group.has(member.group):
			by_group[member.group] = []
		by_group[member.group].append(member.enemy_id)
	assert_eq(by_group[0].size(), 2)
	if saved[1][0] == 0:
		assert_between(by_group[1].size(), region.group_size.x, region.group_size.y)
	assert_eq(by_group[1].filter(func(id: String) -> bool: return id != "stoic_soul"), [])
	assert_eq(by_group[2], ["furious_soul"])
	# Markers that set neither plan exactly as before.
	var before: Array[SpawnPlan.Member] = members.filter(func(m: SpawnPlan.Member) -> bool: return m.group > 2)
	var after: Array[SpawnPlan.Member] = planned.filter(func(m: SpawnPlan.Member) -> bool: return m.group > 2)
	assert_eq(SpawnPlan.to_bytes(after), SpawnPlan.to_bytes(before))


func test_a_marker_off_the_floor_spreads_its_group_onto_it() -> void:
	# Move group 0 onto the nearest wall pixel to it, with more members than tries.
	var spawn: RegionMap.Spawn = map.spawns[0]
	var saved: Array = [spawn.position, spawn.count]
	var centre: Vector2i = Vector2i(floori(spawn.position.x), floori(spawn.position.z))
	var wall: Vector2i = centre
	for reach: int in range(1, 20):
		for offset: Vector2i in [Vector2i(reach, 0), Vector2i(-reach, 0), Vector2i(0, reach), Vector2i(0, -reach)]:
			if wall == centre and map.has_pixel(centre + offset) and not map.is_walkable(centre + offset):
				wall = centre + offset
	assert_ne(wall, centre, "a wall near group 0")
	spawn.position = Vector3(wall.x + 0.5, 0.0, wall.y + 0.5)
	spawn.count = 12
	var planned: Array[SpawnPlan.Member] = SpawnPlan.plan(map, region, SPAWN_SEED)
	spawn.position = saved[0]
	spawn.count = saved[1]
	var group: Array[SpawnPlan.Member] = planned.filter(func(m: SpawnPlan.Member) -> bool: return m.group == 0)
	assert_eq(group.size(), 12)
	for member: SpawnPlan.Member in group:
		var pixel: Vector2i = Vector2i(floori(member.position.x), floori(member.position.z))
		assert_true(map.is_walkable(pixel), "%s at %s" % [member.enemy_id, pixel])


func test_no_pool_no_enemies() -> void:
	var empty: RegionDef = RegionDef.new()
	assert_eq(SpawnPlan.plan(map, empty, SPAWN_SEED).size(), 0)


func test_rolls_follow_the_weights() -> void:
	var pool: Dictionary[String, int] = {"b": 1, "a": 3}
	var rng: RandomNumberGenerator = Seeds.make_rng(1)
	var a: int = 0
	for i: int in 4000:
		if SpawnPlan.roll(pool, rng) == "a":
			a += 1
	assert_almost_eq(a / 4000.0, 0.75, 0.03)

