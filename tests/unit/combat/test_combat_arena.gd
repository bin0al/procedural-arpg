extends GutTest
## Smoke test for the main scene, in both stages: it builds, spawns groups, and lets a
## player join. In a region, enemies stand on walkable floor and the player arrives at
## the Village A exit, on the ground. The party travels from the starting town to the
## forest and back (E13).


func _arena(region: String = "", arrival: String = "") -> Node3D:
	var arena: Node3D = (load("res://src/combat/arena/combat_arena.tscn") as PackedScene).instantiate() as Node3D
	if not region.is_empty():
		arena.set("start_region", region)
		arena.set("start_arrival", arrival)
	add_child_autofree(arena)
	return arena


## The host's player in slot 0 presses Interact.
func _interact(arena: Node3D) -> void:
	var input: CombatInput = CombatInput.new()
	input.commands.append(CombatInput.INTERACT)
	arena.call("_travel_input", 0, input)


func test_region_runs_and_a_player_arrives_at_the_exit() -> void:
	var arena: Node3D = _arena("forest_test", "village_a")
	await wait_physics_frames(5)
	var world: CombatWorld = arena.get_node("World") as CombatWorld
	var map: RegionMap = world.terrain
	assert_not_null(map, "a region was built")
	if map == null:
		return
	var enemies: Array[Fighter] = world.living(Fighter.Team.ENEMIES)
	assert_gt(enemies.size(), map.spawns.size() * 4, "a group at every spawn point")
	for enemy: Fighter in enemies:
		assert_true(map.is_walkable(Vector2i(floori(enemy.position.x), floori(enemy.position.z))), "enemy on the floor at %s" % enemy.position)
	var router: LocalInputRouter = arena.get("_router") as LocalInputRouter
	router.players.join(LocalPlayers.KEYBOARD_MOUSE)
	await wait_physics_frames(10)
	assert_eq(world.players().size(), 1, "joining adds a character")
	var player: PlayerFighter = world.players()[0]
	var arrival: Vector3 = map.arrivals["village_a"]
	assert_lt(Vector2(player.position.x - arrival.x, player.position.z - arrival.z).length(), 2.0, "at the Village A exit")
	assert_almost_eq(player.position.y, map.ground_height(player.position.x, player.position.z), 0.001, "standing on the floor")


func test_arena_runs_and_a_player_can_join() -> void:
	var arena: Node3D = (load("res://src/combat/arena/combat_arena.tscn") as PackedScene).instantiate() as Node3D
	arena.set("use_arena", true)
	add_child_autofree(arena)
	await wait_physics_frames(5)
	var world: CombatWorld = arena.get_node("World") as CombatWorld
	assert_gt(world.living(Fighter.Team.ENEMIES).size(), 30, "enemy groups spawned")
	var router: LocalInputRouter = arena.get("_router") as LocalInputRouter
	router.players.join(LocalPlayers.KEYBOARD_MOUSE)
	await wait_physics_frames(10)
	assert_eq(world.players().size(), 1, "joining adds a character")
	var player: PlayerFighter = world.players()[0]
	assert_false(player.dead)
	player.set_aim_locked(true)
	await wait_physics_frames(5)
	assert_true(player.aim_locked, "the aim line draws without errors")


func test_the_party_travels_from_town_to_forest_and_back() -> void:
	var arena: Node3D = _arena()
	await wait_physics_frames(3)
	var world: CombatWorld = arena.get_node("World") as CombatWorld
	var session: GameSession = arena.get_node("Session") as GameSession
	assert_eq(session.region.region_id, "village_a", "the party starts in the town")
	assert_true(world.terrain.safe_everywhere, "a town is a safe area")
	assert_eq(world.living(Fighter.Team.ENEMIES).size(), 0, "no enemies in town")
	var router: LocalInputRouter = arena.get("_router") as LocalInputRouter
	router.players.join(LocalPlayers.KEYBOARD_MOUSE)
	await wait_physics_frames(5)
	var player: PlayerFighter = world.players()[0]
	assert_eq(world.terrain.exit_near(player.global_position, 4.0), "forest_test", "it arrives at the way out")
	_interact(arena)
	assert_eq(session.region.region_id, "village_a", "one press only asks")
	_interact(arena)
	assert_eq(session.region.region_id, "forest_test", "the second confirms")
	await wait_process_frames(4)
	await wait_physics_frames(3)
	assert_eq(world.terrain.size, Vector2i(900, 900), "the forest is built")
	var forest_seed: int = session.region.seed_value
	var arrival: Vector3 = world.terrain.arrivals["village_a"]
	assert_lt(Vector2(player.position.x - arrival.x, player.position.z - arrival.z).length(), 2.0, "at the forest's exit to Village A")
	assert_gt(world.living(Fighter.Team.ENEMIES).size(), 0, "the forest has its groups")
	assert_false(session.is_loading())
	# Fight-free, back to town and out again: the forest keeps its seed.
	_interact(arena)
	_interact(arena)
	await wait_process_frames(4)
	assert_eq(session.region.region_id, "village_a")
	_interact(arena)
	_interact(arena)
	await wait_process_frames(4)
	assert_eq(session.region.region_id, "forest_test")
	assert_eq(session.region.seed_value, forest_seed, "the same forest as before")


func test_no_travel_mid_fight() -> void:
	var arena: Node3D = _arena("forest_test", "village_a")
	await wait_physics_frames(3)
	var world: CombatWorld = arena.get_node("World") as CombatWorld
	var session: GameSession = arena.get_node("Session") as GameSession
	var router: LocalInputRouter = arena.get("_router") as LocalInputRouter
	router.players.join(LocalPlayers.KEYBOARD_MOUSE)
	await wait_physics_frames(5)
	var player: PlayerFighter = world.players()[0]
	var enemy: EnemyFighter = world.living(Fighter.Team.ENEMIES)[0] as EnemyFighter
	enemy.target = player
	_interact(arena)
	_interact(arena)
	assert_eq(session.region.region_id, "forest_test", "an enemy on the host holds the party")
	assert_string_contains(arena.get("_message_text"), "fight")
	enemy.target = null
	_interact(arena)
	_interact(arena)
	assert_eq(session.region.region_id, "village_a")
