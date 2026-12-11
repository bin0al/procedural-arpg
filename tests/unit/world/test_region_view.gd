extends GutTest
## RegionView's collision and the ground fighters stand on (E6): walls block, a ledge
## blocks from below and can be dropped off, and fighters follow the floor's height.

const STEP: float = 1.0 / 60.0
const KNIGHT: PlayerClassDef = preload("res://data/combat/classes/knight.tres")
const WIDTH: int = 24
const HEIGHT: int = 12
## Floor heights in steps: west of LEDGE_X is 0, east of it is HIGH (2 m).
const LEDGE_X: int = 12
const HIGH: int = 8

var world: CombatWorld


func before_each() -> void:
	world = CombatWorld.new()
	add_child_autofree(world)
	var map: RegionMap = _ledge_map()
	world.terrain = map
	world.add_child(RegionView.build(map, TileRegistry.new()))
	await wait_physics_frames(2)


## Walls around the edge, floor inside, a ledge down the middle.
static func _ledge_map() -> RegionMap:
	var map: RegionMap = RegionMap.new()
	map.size = Vector2i(WIDTH, HEIGHT)
	map.chunks = Vector2i.ONE
	map.active = PackedByteArray([1])
	map.tile_ids = PackedStringArray(["floor", "wall"])
	map.walkable_codes = PackedByteArray([0, 1, 0])
	for y: int in HEIGHT:
		for x: int in WIDTH:
			var edge: bool = x == 0 or y == 0 or x == WIDTH - 1 or y == HEIGHT - 1
			map.codes.append(2 if edge else 1)
			map.heights.append(HIGH if x >= LEDGE_X else 0)
	return map


func _player(at: Vector3) -> PlayerFighter:
	var fighter: PlayerFighter = PlayerFighter.new()
	fighter.setup(KNIGHT, 0)
	fighter.spawn_point = at
	world.add_fighter(fighter, at)
	return fighter


func _walk(player: PlayerFighter, seconds: float, move: Vector2) -> void:
	for i: int in roundi(seconds / STEP):
		var input: CombatInput = CombatInput.new()
		input.move = move
		player.apply_input(input)
		world.step(STEP)


func test_fighters_stand_on_the_floor() -> void:
	var low: PlayerFighter = _player(Vector3(5.5, 0.0, 6.5))
	var high: PlayerFighter = _player(Vector3(18.5, 0.0, 6.5))
	world.step(STEP)
	assert_almost_eq(low.position.y, 0.0, 0.001)
	assert_almost_eq(high.position.y, HIGH * RoomDef.HEIGHT_STEP, 0.001)


func test_walls_block() -> void:
	var player: PlayerFighter = _player(Vector3(5.5, 0.0, 6.5))
	_walk(player, 2.0, Vector2.UP)
	assert_between(player.position.z, 1.0, 2.5, "stopped against the north wall")


func test_a_ledge_blocks_from_below() -> void:
	var player: PlayerFighter = _player(Vector3(5.5, 0.0, 6.5))
	_walk(player, 2.0, Vector2.RIGHT)
	assert_between(player.position.x, LEDGE_X - 1.5, float(LEDGE_X), "stopped at the foot of the ledge")
	assert_almost_eq(player.position.y, 0.0, 0.001)


func test_a_ledge_can_be_dropped_off() -> void:
	var player: PlayerFighter = _player(Vector3(18.5, 0.0, 6.5))
	_walk(player, 2.0, Vector2.LEFT)
	assert_lt(player.position.x, LEDGE_X - 2.0, "walked off the ledge")
	assert_almost_eq(player.position.y, 0.0, 0.001, "and landed on the lower floor")


func test_floor_that_ends_at_nothing_is_walled() -> void:
	# Open the west wall onto nothing, as at a region's edge.
	var map: RegionMap = _ledge_map()
	for y: int in range(1, HEIGHT - 1):
		map.codes[y * WIDTH] = 0
	world.terrain = map
	world.get_child(0).free()
	world.add_child(RegionView.build(map, TileRegistry.new()))
	await wait_physics_frames(2)
	var player: PlayerFighter = _player(Vector3(5.5, 0.0, 6.5))
	_walk(player, 2.0, Vector2.LEFT)
	assert_between(player.position.x, 1.0, 2.5, "stopped at the edge")


func test_a_ledge_is_sheer() -> void:
	var map: RegionMap = world.terrain
	assert_eq(map.ground_height(LEDGE_X - 0.01, 5.5), 0.0, "no slope below it")
	assert_eq(map.ground_height(LEDGE_X + 0.01, 5.5), HIGH * RoomDef.HEIGHT_STEP, "or above it")
