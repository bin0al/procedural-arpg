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
	var stage: RegionStage = arena.get("_stage") as RegionStage
	assert_eq(stage.markers.size(), 1, "the town's one way out is marked")
	assert_eq(stage.markers[0].destination, "forest_test")
	assert_lt(Vector2(stage.markers[0].position.x - player.position.x, stage.markers[0].position.z - player.position.z).length(), 2.0, "where the party stands")
	_interact(arena)
	assert_eq(session.region.region_id, "village_a", "one press only asks")
	_interact(arena)
	assert_eq(session.region.region_id, "forest_test", "the second confirms")
	await wait_process_frames(4)
	await wait_physics_frames(3)
	assert_eq(world.terrain.size, Vector2i(300, 300), "the forest is built")
	var forest_seed: int = session.region.seed_value
	var arrival: Vector3 = world.terrain.arrivals["village_a"]
	assert_lt(Vector2(player.position.x - arrival.x, player.position.z - arrival.z).length(), 2.0, "at the forest's exit to Village A")
	assert_gt(world.living(Fighter.Team.ENEMIES).size(), 0, "the forest has its groups")
	assert_eq(stage.markers.size(), 2, "the forest's two ways out are marked, the town's gone")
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


# --- Down, revive and death (E20, Q39) ---------------------------------------------------

## Down, then the death bar runs out.
func _kill(player: PlayerFighter) -> void:
	player.receive_periodic_damage(player.hp + player.max_hp)
	player._expire()


func test_a_downed_player_holds_the_party_and_town_brings_the_dead_back() -> void:
	var arena: Node3D = _arena()
	await wait_physics_frames(3)
	var world: CombatWorld = arena.get_node("World") as CombatWorld
	var session: GameSession = arena.get_node("Session") as GameSession
	(arena.get("_router") as LocalInputRouter).players.join(LocalPlayers.KEYBOARD_MOUSE)
	await wait_physics_frames(5)
	session.join_local_player(1, preload("res://data/combat/classes/ranger.tres"))
	var friend: PlayerFighter = session.local_player(1)
	friend.receive_periodic_damage(friend.max_hp * 10.0)
	assert_true(friend.downed)
	_interact(arena)
	_interact(arena)
	assert_eq(session.region.region_id, "village_a", "nobody leaves while a player is down")
	assert_string_contains(arena.get("_message_text"), "is down")
	friend._expire()
	await wait_physics_frames(2)
	assert_false(friend.dead, "standing in a town brings the dead back at once")
	assert_eq(world.players().size(), 2)
	_interact(arena)
	_interact(arena)
	assert_eq(session.region.region_id, "forest_test")


func test_a_wiped_party_comes_back_in_the_last_town() -> void:
	var arena: Node3D = _arena()
	await wait_physics_frames(3)
	var world: CombatWorld = arena.get_node("World") as CombatWorld
	var session: GameSession = arena.get_node("Session") as GameSession
	var saves: SaveSession = arena.get("_saves") as SaveSession
	(arena.get("_router") as LocalInputRouter).players.join(LocalPlayers.KEYBOARD_MOUSE)
	await wait_physics_frames(5)
	assert_eq(saves.campaign.respawn.town, "village_a", "the town is remembered")
	_interact(arena)
	_interact(arena)
	await wait_process_frames(4)
	await wait_physics_frames(3)
	assert_eq(session.region.region_id, "forest_test")
	var player: PlayerFighter = world.players()[0]
	_kill(player)
	session.party_wiped.emit()
	await wait_process_frames(4)
	await wait_physics_frames(3)
	assert_eq(session.region.region_id, "village_a", "back in town")
	assert_false(player.dead)
	assert_almost_eq(player.hp, player.max_hp, 0.01)
	var arrival: Vector3 = world.terrain.arrivals["forest_test"]
	assert_lt(Vector2(player.position.x - arrival.x, player.position.z - arrival.z).length(), 2.0, "where the party arrived in town")


func test_a_wiped_party_comes_back_at_the_checkpoint_it_reached() -> void:
	var arena: Node3D = _arena("forest_test", "village_a")
	await wait_physics_frames(3)
	var world: CombatWorld = arena.get_node("World") as CombatWorld
	var session: GameSession = arena.get_node("Session") as GameSession
	var saves: SaveSession = arena.get("_saves") as SaveSession
	(arena.get("_router") as LocalInputRouter).players.join(LocalPlayers.KEYBOARD_MOUSE)
	await wait_physics_frames(5)
	# No forest room is a checkpoint yet: make the arrival's surroundings one.
	var arrival: Vector3 = world.terrain.arrivals["village_a"]
	world.terrain.safe_rooms.append(Rect2i(floori(arrival.x) - 5, floori(arrival.z) - 5, 10, 10))
	await wait_physics_frames(20)
	assert_eq(saves.campaign.respawn.checkpoint_region, "forest_test", "reaching it is remembered")
	var groups: int = world.living(Fighter.Team.ENEMIES).size()
	world.remove_fighter(world.living(Fighter.Team.ENEMIES)[0])
	var player: PlayerFighter = world.players()[0]
	player.global_position = world.terrain.spawns[0].position
	_kill(player)
	session.party_wiped.emit()
	await wait_physics_frames(2)
	assert_eq(session.region.region_id, "forest_test", "no travel")
	assert_false(player.dead)
	assert_lt(Vector2(player.position.x - arrival.x, player.position.z - arrival.z).length(), 3.0, "back at the checkpoint")
	assert_eq(world.living(Fighter.Team.ENEMIES).size(), groups, "the killed enemies are back")


# --- Menus (E16) --------------------------------------------------------------------------

## A game started from the main menu: Bram's campaign, saved in memory, played from the
## keyboard.
func _menu_arena() -> Node3D:
	var store: SaveStore = SaveStore.new(MemoryStorage.new())
	var owner: CharacterSave = CharacterSave.create("Bram", "knight")
	store.save_character(owner)
	var campaign: CampaignSave = CampaignSave.create("Test", 5, "village_a", "forest_test")
	campaign.owner = owner.id
	store.save_campaign(campaign)
	var launch: GameLaunch = GameLaunch.play(campaign, owner, LocalPlayers.KEYBOARD_MOUSE, false)
	launch.store = store
	var arena: Node3D = (load("res://src/combat/arena/combat_arena.tscn") as PackedScene).instantiate() as Node3D
	arena.set("launch", launch)
	add_child_autofree(arena)
	return arena


func _start_button() -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.device = 0
	event.button_index = JOY_BUTTON_START
	event.pressed = true
	return event


func _press_in(menus: GameMenus, text: String) -> void:
	var found: Array[Button] = []
	var queue: Array[Node] = [menus.stack.top()]
	while not queue.is_empty() and found.is_empty():
		var node: Node = queue.pop_front()
		if node is Button and (node as Button).text.begins_with(text):
			found.append(node as Button)
		queue.append_array(node.get_children())
	assert_eq(found.size(), 1, "a \"%s\" button" % text)
	if not found.is_empty():
		assert_false(found[0].disabled, "\"%s\" can be pressed" % text)
		found[0].pressed.emit()


func test_a_menu_launch_plays_the_owner_and_others_pick_characters() -> void:
	var arena: Node3D = _menu_arena()
	await wait_physics_frames(5)
	var session: GameSession = arena.get_node("Session") as GameSession
	var menus: GameMenus = arena.get("_menus") as GameMenus
	assert_eq(session.players().size(), 1, "the player who chose is in at once")
	assert_eq(session.local_character(0).name, "Bram", "as the campaign's owner")
	# A controller presses Start: its player picks a character first, and the game waits.
	arena.call("_on_unclaimed_input", 0, _start_button())
	assert_true(menus.is_open())
	assert_eq(menus.owner_device, 0, "the picker belongs to that controller")
	assert_true(get_tree().paused, "a local game pauses for it (Q34)")
	_press_in(menus, "New character")
	(menus.stack.top() as TextEntry).text = "Cass"
	_press_in(menus, "Done")
	_press_in(menus, "Ranger")
	assert_false(menus.is_open())
	assert_false(get_tree().paused)
	await wait_physics_frames(3)
	assert_eq(session.players().size(), 2)
	assert_eq(session.local_character(1).name, "Cass")
	assert_eq(session.local_character(1).class_id, "ranger")
	# Bram is taken now.
	var store: SaveStore = (arena.get("_saves") as SaveSession).store
	assert_eq(store.characters().size(), 2, "Cass was saved")


func test_pausing_and_leaving() -> void:
	var arena: Node3D = _menu_arena()
	await wait_physics_frames(5)
	var session: GameSession = arena.get_node("Session") as GameSession
	var menus: GameMenus = arena.get("_menus") as GameMenus
	var router: LocalInputRouter = arena.get("_router") as LocalInputRouter
	var left: Array[String] = []
	arena.connect("left", func(message: String) -> void: left.append(message))
	arena.call("_open_pause", 0)
	assert_true(menus.is_open())
	assert_true(get_tree().paused)
	assert_eq(router.menu_device, LocalPlayers.KEYBOARD_MOUSE, "only the keyboard moves it")
	var picked: Array[int] = []
	router.unclaimed_input.connect(func(device: int, _event: InputEvent) -> void: picked.append(device))
	router._input(_start_button())
	assert_eq(picked, [], "another controller can't join over the menu")
	_press_in(menus, "Resume")
	assert_false(menus.is_open())
	assert_false(get_tree().paused)
	assert_eq(router.menu_device, LocalInputRouter.ANY_DEVICE)
	arena.call("_open_pause", 0)
	_press_in(menus, "Leave Game and End Session")
	_press_in(menus, "End the session")
	assert_eq(left, [""], "the host goes back to the main menu")
	assert_false(get_tree().paused)
	var saved: CampaignSave = (arena.get("_saves") as SaveSession).store.find_campaign("Test")
	assert_gt(saved.revision, 0, "the campaign was saved")
	assert_eq(session.players().size(), 1)


func test_a_bad_code_from_the_menu_goes_back() -> void:
	var store: SaveStore = SaveStore.new(MemoryStorage.new())
	var launch: GameLaunch = GameLaunch.join("NOT-A-CODE", CharacterSave.create("Dee", "knight"), LocalPlayers.KEYBOARD_MOUSE)
	launch.store = store
	var arena: Node3D = (load("res://src/combat/arena/combat_arena.tscn") as PackedScene).instantiate() as Node3D
	arena.set("launch", launch)
	var left: Array[String] = []
	arena.connect("left", func(message: String) -> void: left.append(message))
	add_child_autofree(arena)
	await wait_process_frames(3)
	assert_eq(left.size(), 1)
	if not left.is_empty():
		assert_string_contains(left[0], "Couldn't join")
	assert_null((arena.get_node("World") as CombatWorld).terrain, "no region of its own was built")
