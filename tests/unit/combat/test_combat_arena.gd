extends GutTest
## Smoke test for the E1 arena scene: it builds, spawns groups, and lets a player join.


func test_arena_runs_and_a_player_can_join() -> void:
	var arena: Node3D = (load("res://src/combat/arena/combat_arena.tscn") as PackedScene).instantiate() as Node3D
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
