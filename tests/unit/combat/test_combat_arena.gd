extends GutTest
## Smoke test for the main scene, in both stages: it builds, spawns groups, and lets a
## player join. In a region, enemies stand on walkable floor and the player arrives at
## the Village A exit, on the ground.


func test_region_runs_and_a_player_arrives_at_the_exit() -> void:
	var arena: Node3D = (load("res://src/combat/arena/combat_arena.tscn") as PackedScene).instantiate() as Node3D
	add_child_autofree(arena)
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
