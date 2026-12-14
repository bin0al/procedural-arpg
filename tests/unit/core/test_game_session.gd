extends GutTest
## GameSession (E3): a host and a client in one process over LoopbackPeer, each with its
## own MultiplayerAPI, physics world (a SubViewport), CombatWorld and session, stepped
## by hand. One pump is one tick: both machines poll once, then step.

const KNIGHT: PlayerClassDef = preload("res://data/combat/classes/knight.tres")
const RANGER: PlayerClassDef = preload("res://data/combat/classes/ranger.tres")
## Replicated positions are on NetCodec's grid.
const NET_PRECISION: float = 1.0 / NetCodec.POSITION_SCALE

var furious_def: EnemyDef = EnemyDef.load_id("furious_soul")


class Machine:
	extends RefCounted
	var root: Node
	var api: SceneMultiplayer
	var world: CombatWorld
	var session: GameSession


var host: Machine
var client: Machine
var host_peer: LoopbackPeer
var client_peer: LoopbackPeer
var _machines: Array[Machine] = []


func before_each() -> void:
	_machines.clear()
	host_peer = LoopbackPeer.create_host()
	host = _machine("Host", host_peer)
	client = null
	client_peer = null


func after_each() -> void:
	for machine: Machine in _machines:
		machine.api.multiplayer_peer = null
		get_tree().set_multiplayer(null, machine.root.get_path())


func _machine(machine_name: String, peer: MultiplayerPeer) -> Machine:
	var machine: Machine = Machine.new()
	var viewport: SubViewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	machine.root = viewport
	machine.root.name = machine_name
	add_child_autofree(machine.root)
	machine.api = SceneMultiplayer.new()
	get_tree().set_multiplayer(machine.api, machine.root.get_path())
	if peer != null:
		machine.api.multiplayer_peer = peer
	machine.world = CombatWorld.new()
	machine.world.name = "World"
	machine.world.world_seed = 7
	machine.root.add_child(machine.world)
	machine.session = GameSession.new()
	machine.session.name = "Session"
	machine.root.add_child(machine.session)
	machine.session.attach(machine.world)
	_machines.append(machine)
	return machine


func _connect_client() -> void:
	client_peer = host_peer.connect_client()
	client = _machine("Client", client_peer)
	_pump(2)


## Polls both machines and steps both sessions `ticks` times, then delivers what's left.
func _pump(ticks: int, each_tick: Callable = Callable()) -> void:
	for i: int in ticks:
		if each_tick.is_valid():
			each_tick.call()
		_poll()
		host.session.step()
		if client != null:
			client.session.step()
			client.session.update_replicas(GameSession.TICK)  # As _process() would.
	_poll()
	_poll()


func _poll() -> void:
	host.api.poll()
	if client != null:
		client.api.poll()


func _enemy(at: Vector3) -> EnemyFighter:
	var enemy: EnemyFighter = EnemyFighter.new()
	enemy.setup(furious_def, RandomNumberGenerator.new())
	enemy.spawn_point = at
	host.world.add_fighter(enemy, at)
	return enemy


func _move_right() -> CombatInput:
	var input: CombatInput = CombatInput.new()
	input.move = Vector2.RIGHT
	return input


# --- Joining ----------------------------------------------------------------------------

func test_a_client_player_joins_through_the_host() -> void:
	_connect_client()
	client.session.join_local_player(0, KNIGHT)
	_pump(2)
	assert_eq(host.session.players().size(), 1, "the host made the character")
	var on_host: PlayerFighter = host.session.players()[0]
	assert_eq(on_host.owner_peer, client_peer.get_unique_id())
	assert_false(on_host.replica)
	var on_client: PlayerFighter = client.session.local_player(0)
	assert_not_null(on_client, "the client sees its own character")
	assert_true(on_client.replica)
	assert_eq(on_client.net_id, on_host.net_id)
	assert_eq(on_client.class_def, KNIGHT)


func test_players_are_local_only_on_their_own_machine() -> void:
	_connect_client()
	var seen_on_client: Array[bool] = []
	client.session.player_added.connect(func(_fighter: PlayerFighter, local: bool) -> void: seen_on_client.append(local))
	host.session.join_local_player(0, KNIGHT)
	client.session.join_local_player(0, RANGER)
	_pump(2)
	assert_eq(seen_on_client.size(), 2)
	assert_eq(seen_on_client.count(true), 1, "only the client's own player is local there")
	assert_not_null(host.session.local_player(0))
	assert_eq(host.session.local_player(0).class_def, KNIGHT)
	assert_eq(client.session.local_player(0).class_def, RANGER)


func test_a_slot_joins_only_once() -> void:
	_connect_client()
	client.session.join_local_player(0, KNIGHT)
	client.session.join_local_player(0, RANGER)
	_pump(2)
	assert_eq(host.session.players().size(), 1)


func test_a_late_joiner_gets_everything_already_there() -> void:
	host.session.join_local_player(0, KNIGHT)
	var enemy: EnemyFighter = _enemy(Vector3(60.0, 0.0, 0.0))  # Too far to notice the player.
	_pump(3)
	_connect_client()
	var replica: Fighter = client.session.entity(enemy.net_id) as Fighter
	assert_not_null(replica, "the enemy spawned before the client connected")
	assert_true(replica is EnemyFighter)
	assert_almost_eq(replica.net_position.x, 60.0, NET_PRECISION)
	assert_eq(client.session.players().size(), 1)


# --- Input and state --------------------------------------------------------------------

func test_client_input_moves_its_character_on_the_host() -> void:
	_connect_client()
	client.session.join_local_player(0, KNIGHT)
	_pump(2)
	var on_host: PlayerFighter = host.session.players()[0]
	var start_x: float = on_host.position.x
	_pump(30, func() -> void: client.session.submit_input(0, _move_right()))
	assert_gt(on_host.position.x - start_x, 2.0, "moved right on the host")
	var on_client: PlayerFighter = client.session.local_player(0)
	assert_almost_eq(on_client.net_position.x, on_host.position.x, NET_PRECISION, "the newest snapshot matches the host")


func test_held_state_and_commands_replicate() -> void:
	_connect_client()
	client.session.join_local_player(0, KNIGHT)
	_pump(2)
	var lock: CombatInput = CombatInput.new()
	lock.commands.append(CombatInput.AIM_LOCK)
	client.session.submit_input(0, lock)
	_pump(4)
	var on_host: PlayerFighter = host.session.players()[0]
	assert_true(on_host.aim_locked, "a one-shot command reached the host")
	assert_true(client.session.local_player(0).aim_locked, "and came back in a snapshot")


func test_commands_apply_once() -> void:
	_connect_client()
	client.session.join_local_player(0, KNIGHT)
	_pump(2)
	var lock: CombatInput = CombatInput.new()
	lock.commands.append(CombatInput.AIM_LOCK)
	client.session.submit_input(0, lock)
	_pump(10, func() -> void: client.session.submit_input(0, CombatInput.new()))
	assert_true(host.session.players()[0].aim_locked, "toggled once, not every tick")


func test_actions_replicate_their_phase_and_spec() -> void:
	_connect_client()
	client.session.join_local_player(0, KNIGHT)
	_pump(2)
	var attack: CombatInput = CombatInput.new()
	attack.primary = true
	_pump(10, func() -> void: client.session.submit_input(0, attack))
	var on_host: PlayerFighter = host.session.players()[0]
	var on_client: PlayerFighter = client.session.local_player(0)
	assert_eq(on_host.timeline.phase, ActionTimeline.Phase.WIND_UP)
	assert_eq(on_client.timeline.phase, on_host.timeline.phase)
	assert_eq(on_client.timeline.spec, on_host.timeline.spec)
	assert_almost_eq(on_client.timeline.elapsed, on_host.timeline.elapsed, 0.0001)


func test_class_changes_replicate() -> void:
	_connect_client()
	client.session.join_local_player(0, KNIGHT)
	_pump(2)
	var changed: Array[Fighter] = []
	client.session.fighter_changed.connect(func(fighter: Fighter) -> void: changed.append(fighter))
	client.session.change_class(0, RANGER)
	_pump(2)
	assert_eq(host.session.players()[0].class_def, RANGER)
	assert_eq(client.session.local_player(0).class_def, RANGER)
	assert_eq(changed.size(), 1, "the client was told to rebuild the look")



# --- Characters (E12) -------------------------------------------------------------------

func test_a_guests_character_comes_home_with_each_change() -> void:
	_connect_client()
	var alice: CharacterSave = CharacterSave.create("Alice", "knight")
	alice.xp = 60
	var saved: Array[CharacterSave] = []
	client.session.character_changed.connect(func(_slot: int, character: CharacterSave) -> void: saved.append(character))
	var host_heard: Array[CharacterSave] = []
	host.session.character_changed.connect(func(_slot: int, character: CharacterSave) -> void: host_heard.append(character))
	client.session.join_local_character(0, alice)
	_pump(2)
	var on_host: CharacterSave = host.session.character_of(host.session.players()[0])
	assert_eq(on_host.id, alice.id, "the host plays the guest's own character")
	assert_eq(on_host.xp, 60)
	client.session.change_class(0, RANGER)
	_pump(2)
	assert_eq(saved.size(), 1, "the new revision went back to the guest's machine")
	assert_eq(saved[0].id, alice.id)
	assert_eq(saved[0].class_id, "ranger")
	assert_eq(saved[0].revision, alice.revision + 1)
	assert_true(saved[0].saved, "and it is still the guest's to save")
	assert_eq(client.session.local_character(0).class_id, "ranger", "rejoining elsewhere brings the newest")
	assert_eq(host_heard.size(), 0, "the host has nothing of the guest's to save")


func test_the_hosts_own_character_changes_on_its_machine() -> void:
	var bram: CharacterSave = CharacterSave.create("Bram", "knight")
	var saved: Array[CharacterSave] = []
	host.session.character_changed.connect(func(_slot: int, character: CharacterSave) -> void: saved.append(character))
	host.session.join_local_character(0, bram)
	host.session.change_class(0, RANGER)
	assert_eq(saved.size(), 1)
	assert_eq(saved[0].class_id, "ranger")
	assert_eq(host.session.local_player(0).class_def, RANGER)


func test_one_character_plays_once() -> void:
	_connect_client()
	var alice: CharacterSave = CharacterSave.create("Alice", "knight")
	host.session.join_local_character(0, alice)
	client.session.join_local_character(0, alice)
	client.session.join_local_character(1, CharacterSave.create("Cass", "scholar"))
	_pump(2)
	assert_eq(host.session.players().size(), 2, "the second copy of Alice was refused")


func test_a_broken_character_is_refused() -> void:
	_connect_client()
	client.session._request_join.rpc_id(1, 0, "{\"format\": \"character\", \"version\": 1}")
	client.session._request_join.rpc_id(1, 1, "not json")
	var bad_class: Dictionary = CharacterSave.create("Dana", "knight").to_data()
	bad_class["class"] = "dragon"
	client.session._request_join.rpc_id(1, 2, JSON.stringify(bad_class))
	_pump(2)
	assert_eq(host.session.players().size(), 0)



# --- Regions and safe areas (E13) --------------------------------------------------------

func _ticket(region_id: String, seed_value: int) -> RegionTicket:
	return RegionTicket.make(region_id, seed_value, GenModifiers.parse([{"type": "room_tag_weight", "tag": "lair", "factor": 2.0}]).modifiers, "village_a")


## A map whose safe area is a checkpoint room at (0, 0)-(10, 10), or a town.
func _safety_map(town: bool = false) -> RegionMap:
	var map: RegionMap = RegionMap.new()
	map.safe_everywhere = town
	map.safe_rooms.append(Rect2i(0, 0, 10, 10))
	return map


func test_a_joining_machine_gets_the_hosts_region() -> void:
	host.session.travel(_ticket("forest_test", 99))
	host.session.region_built()
	var tickets: Array[RegionTicket] = []
	client_peer = host_peer.connect_client()
	client = _machine("Client", client_peer)
	client.session.region_changing.connect(func(ticket: RegionTicket) -> void: tickets.append(ticket))
	_pump(2)
	assert_eq(tickets.size(), 1, "the joiner was told which region to build")
	assert_eq(tickets[0].region_id, "forest_test")
	assert_eq(tickets[0].seed_value, 99)
	assert_eq(tickets[0].modifiers.to_data(), host.session.region.modifiers.to_data(), "with the modifiers it was made with")
	assert_false(host.session.is_loading(), "a joiner doesn't hold the party")


func test_the_party_travels_together() -> void:
	_connect_client()
	host.session.join_local_player(0, KNIGHT)
	client.session.join_local_player(0, RANGER)
	_pump(2)
	var built_on_client: Array[RegionTicket] = []
	client.session.region_changing.connect(func(ticket: RegionTicket) -> void: built_on_client.append(ticket))
	host.session.travel(_ticket("village_b", 5))
	host.session.region_built()
	_pump(2)
	assert_eq(built_on_client.size(), 1, "every machine builds the new region")
	assert_true(host.session.is_loading(), "the host waits for the client")
	var tick: int = host.session.tick
	_pump(3)
	assert_eq(host.session.tick, tick, "nothing moves while a machine is loading")
	client.session.region_built()
	_pump(2)
	assert_false(host.session.is_loading())
	assert_gt(host.session.tick, tick, "the party goes on together")


func test_a_lost_machine_doesnt_hold_the_party() -> void:
	_connect_client()
	host.session.travel(_ticket("village_b", 5))
	host.session.region_built()
	_pump(1)
	assert_true(host.session.is_loading())
	client_peer.disconnect_peer(1)
	_pump(2)
	assert_false(host.session.is_loading())


func test_new_characters_join_only_in_safe_areas() -> void:
	_connect_client()
	host.world.terrain = _safety_map()
	host.session.join_local_player(0, KNIGHT)
	var bram: CharacterSave = CharacterSave.create("Bram", "barbarian")
	var refused: Array[String] = []
	var attempts: Array[String] = []
	client.session.join_refused.connect(func(_slot: int, reason: String) -> void: refused.append(reason))
	host.session.join_attempt_refused.connect(func(who: String) -> void: attempts.append(who))
	# In the checkpoint room: Bram joins, then leaves.
	host.session.local_player(0).global_position = Vector3(5, 0, 5)
	client.session.join_local_character(0, bram)
	_pump(2)
	assert_eq(host.session.players().size(), 2)
	client.session.leave_local_player(0)
	_pump(2)
	# Out in the wilds: a newcomer is refused, on both machines...
	host.session.local_player(0).global_position = Vector3(50, 0, 50)
	client.session.join_local_character(1, CharacterSave.create("Cass", "scholar"))
	_pump(2)
	assert_eq(host.session.players().size(), 1)
	assert_eq(refused, [GameSession.REFUSED_NOT_SAFE])
	assert_eq(attempts, ["Cass"])
	assert_null(client.session.local_character(1), "the refused player isn't kept waiting")
	# ...but Bram, who was in this session, can come back anywhere.
	client.session.join_local_character(0, bram)
	_pump(2)
	assert_eq(host.session.players().size(), 2, "a returning character rejoins anywhere")


func test_a_town_is_safe_everywhere() -> void:
	host.world.terrain = _safety_map(true)
	host.session.join_local_player(0, KNIGHT)
	host.session.local_player(0).global_position = Vector3(500, 0, 500)
	assert_true(host.session.host_in_safe_area())
	host.world.terrain = _safety_map(false)
	assert_false(host.session.host_in_safe_area())
	host.session.join_local_player(1, RANGER)
	assert_null(host.session.local_player(1), "a second local player can't join out here either")


func test_region_tickets_round_trip_and_reject_junk() -> void:
	var ticket: RegionTicket = _ticket("forest_test", 0x7FFF_FFFF_FFFF_FFF0)
	var back: RegionTicket = RegionTicket.parse(ticket.to_data())
	assert_true(back.same_region(ticket))
	assert_eq(back.arrival, "village_a")
	assert_null(RegionTicket.parse({"region": "../secrets", "seed": "1", "modifiers": [], "arrival": ""}))
	assert_null(RegionTicket.parse({"region": "forest_test", "seed": 1, "modifiers": [], "arrival": ""}))
	assert_null(RegionTicket.parse("forest_test"))
	ticket.checkpoint = 3
	assert_eq(RegionTicket.parse(ticket.to_data()).checkpoint, 3, "a wiped party's checkpoint arrival")
	assert_eq(back.checkpoint, -1, "none by default")


func test_players_get_colours_in_join_order_and_keep_them() -> void:
	_connect_client()
	host.session.join_local_player(0, KNIGHT)
	host.session.join_local_player(1, RANGER)
	var bram: CharacterSave = CharacterSave.create("Bram", "barbarian")
	bram.level = 3
	client.session.join_local_character(0, bram)
	_pump(3)
	assert_eq(host.session.local_player(0).color_index, 0, "the host's first player first")
	assert_eq(host.session.local_player(1).color_index, 1)
	var on_client: PlayerFighter = client.session.local_player(0)
	assert_eq(on_client.color_index, 2)
	assert_eq(on_client.player_name, "Bram", "names reach every machine")
	assert_eq(on_client.level, 3)
	var hosts_first: Array[PlayerFighter] = client.session.players().filter(func(f: PlayerFighter) -> bool: return not client.session.is_local(f) and f.player_slot == 0)
	assert_eq(hosts_first.size(), 1)
	assert_eq(hosts_first[0].color_index, 0, "and colours too")
	# Bram leaves and the host's second player too; a newcomer takes the lowest free
	# colour, and Bram comes back to his own.
	client.session.leave_local_player(0)
	host.session.leave_local_player(1)
	_pump(2)
	client.session.join_local_character(1, CharacterSave.create("Cass", "scholar"))
	_pump(2)
	assert_eq(client.session.local_player(1).color_index, 1)
	client.session.join_local_character(0, bram)
	_pump(2)
	assert_eq(client.session.local_player(0).color_index, 2, "a returning character keeps its colour")
	assert_ne(PlayerColors.of(0), PlayerColors.of(1))
	assert_eq(PlayerColors.of(8), PlayerColors.of(0), "past eight they repeat")


## The host's copy of the first player another machine brought.
func _remote_on_host() -> PlayerFighter:
	for player: PlayerFighter in host.session.players():
		if player.owner_peer != host.session.my_peer_id():
			return player
	return null


## Bram, worn down: hurt, short of mana and a potion, a skill cooling down, a buff up.
func _wear_down(fighter: PlayerFighter) -> void:
	fighter.hp = 420.0
	fighter.mp = 30.0
	fighter.item_uses[0] = 2
	fighter._cooldowns[fighter.skill(1)] = 6.0
	fighter.buffs.append(Buff.new(null, "Oath", 20.0))
	fighter.position = Vector3(12.0, 0.0, -7.0)


func test_a_dropped_player_comes_back_as_they_were() -> void:
	_connect_client()
	var bram: CharacterSave = CharacterSave.create("Bram", "knight")
	client.session.join_local_character(0, bram)
	_pump(3)
	_wear_down(_remote_on_host())
	_pump(2)
	host_peer.disconnect_peer(client_peer.get_unique_id())
	_pump(2)
	assert_null(_remote_on_host())
	_connect_client()
	client.session.join_local_character(0, bram)
	_pump(3)
	var back: PlayerFighter = _remote_on_host()
	assert_not_null(back, "Bram rejoined")
	if back == null:
		return
	assert_almost_eq(back.hp, 420.0, 0.01, "health kept")
	assert_almost_eq(back.mp, 30.0, 0.5, "mana kept (and regenerating again)")
	assert_eq(back.item_uses[0], 2, "potions kept")
	assert_gt(back.cooldown_left(back.skill(1)), 5.0, "the cooldown waited for him")
	assert_eq(back.buffs.size(), 0, "buffs are dropped")
	assert_almost_eq(Vector2(back.position.x, back.position.z), Vector2(12.0, -7.0), Vector2(0.2, 0.2), "where he was")
	var mine: PlayerFighter = client.session.local_player(0)
	assert_almost_eq(mine.hp, 420.0, 1.0, "and his own machine sees it")
	assert_eq(mine.item_uses[0], 2)


func test_after_travel_a_returning_player_arrives_at_the_entrance() -> void:
	_connect_client()
	var bram: CharacterSave = CharacterSave.create("Bram", "knight")
	client.session.join_local_character(0, bram)
	_pump(3)
	_wear_down(_remote_on_host())
	client.session.leave_local_player(0)
	_pump(2)
	host.session.travel(_ticket("village_b", 5))
	host.session.region_built()
	client.session.region_built()
	host.session.gather_players(Vector3(30.0, 0.0, 50.0))
	_pump(2)
	client.session.join_local_character(0, bram)
	_pump(3)
	var back: PlayerFighter = _remote_on_host()
	assert_almost_eq(Vector2(back.position.x, back.position.z), Vector2(30.0, 50.0), Vector2(1.5, 1.5), "at the entrance the party used")
	assert_almost_eq(back.hp, 420.0, 0.01, "still as hurt as he left")


func test_a_player_who_left_while_down_is_still_down() -> void:
	host.session.join_local_character(0, CharacterSave.create("Ada", "knight"))
	var cass: CharacterSave = CharacterSave.create("Cass", "scholar")
	host.session.join_local_character(1, cass)
	var fighter: PlayerFighter = host.session.local_player(1)
	fighter._die()  # Down, without staging a fight.
	assert_true(fighter.downed)
	fighter.death_bar = 0.4
	host.session.leave_local_player(1)
	host.session.join_local_character(1, cass)
	var back: PlayerFighter = host.session.local_player(1)
	assert_true(back.downed, "leaving doesn't get him up")
	assert_almost_eq(back.death_bar, 0.4, 0.01, "or refill his death bar")
	assert_eq(back.collision_layer, 0)
	_pump(1)
	assert_true(back.downed)
	assert_lt(back.death_bar, 0.4, "the bar runs on")


# --- Entities and events ----------------------------------------------------------------

func test_host_entities_appear_and_leave_on_the_client() -> void:
	_connect_client()
	var enemy: EnemyFighter = _enemy(Vector3(3.0, 0.0, -2.0))
	_pump(2)
	var replica: Fighter = client.session.entity(enemy.net_id) as Fighter
	assert_not_null(replica)
	assert_true(replica.replica)
	assert_eq(replica.collision_mask, 0, "replicas never push into anything")
	host.world.remove_fighter(enemy)
	_pump(2)
	assert_null(client.session.entity(enemy.net_id), "removed on the client too")
	assert_false(client.world.fighters.has(replica))


func test_hits_reach_the_client() -> void:
	_connect_client()
	var enemy: EnemyFighter = _enemy(Vector3(3.0, 0.0, 0.0))
	_pump(2)
	var results: Array[HitResult] = []
	client.session.hit_landed.connect(func(result: HitResult) -> void: results.append(result))
	host.world.deliver_hit(null, enemy, Hit.new(null, 25.0, Vector3.ZERO, 0.0))
	_pump(GameSession.SNAPSHOT_EVERY)
	assert_eq(results.size(), 1)
	assert_eq(results[0].target, client.session.entity(enemy.net_id))
	assert_almost_eq(results[0].damage, 25.0 * (1.0 - furious_def.resistance), 0.01)
	assert_almost_eq((results[0].target as Fighter).hp, enemy.hp, 0.01, "the snapshot carried the new hp")


func test_projectiles_replicate() -> void:
	_connect_client()
	host.session.join_local_player(0, RANGER)
	_pump(2)
	var ranger: PlayerFighter = host.session.players()[0]
	var effect: ProjectileEffect = ProjectileEffect.new()
	effect.speed = 10.0
	effect.max_range = 10.0
	var projectile: Projectile = host.world.spawn_projectile(ranger, effect, Vector3.RIGHT, null)
	_pump(6)
	var replica: Projectile = client.session.entity(projectile.net_id) as Projectile
	assert_not_null(replica)
	_pump(90)
	assert_null(client.session.entity(projectile.net_id), "gone once spent")


# --- Leaving ----------------------------------------------------------------------------

func test_a_disconnected_client_loses_its_players() -> void:
	_connect_client()
	client.session.join_local_player(0, KNIGHT)
	_enemy(Vector3(3.0, 0.0, 0.0))
	_pump(2)
	host_peer.disconnect_peer(client_peer.get_unique_id())
	_pump(2)
	assert_eq(host.session.players().size(), 0, "the host dropped the client's character")
	assert_true(client.world.fighters.is_empty(), "the client dropped every replica")


func test_leaving_removes_the_character_everywhere() -> void:
	_connect_client()
	client.session.join_local_player(0, KNIGHT)
	_pump(2)
	client.session.leave_local_player(0)
	_pump(2)
	assert_eq(host.session.players().size(), 0)
	assert_null(client.session.local_player(0))


# --- Single-player ----------------------------------------------------------------------

func test_single_player_is_a_host_nobody_joined() -> void:
	var solo: Machine = _machine("Solo", null)
	assert_true(solo.session.is_host(), "the offline peer hosts")
	var added: Array[bool] = []
	solo.session.player_added.connect(func(_fighter: PlayerFighter, local: bool) -> void: added.append(local))
	solo.session.join_local_player(0, KNIGHT)
	var fighter: PlayerFighter = solo.session.local_player(0)
	assert_not_null(fighter)
	assert_eq(added, [true] as Array[bool])
	var start_x: float = fighter.position.x
	for i: int in 30:
		solo.session.submit_input(0, _move_right())
		solo.session.step()
	assert_gt(fighter.position.x - start_x, 2.0)


# --- Interpolation ----------------------------------------------------------------------

func test_other_players_trail_the_newest_snapshot_smoothly() -> void:
	_connect_client()
	host.session.join_local_player(0, KNIGHT)
	_pump(2)
	_pump(60, func() -> void: host.session.submit_input(0, _move_right()))
	var on_client: PlayerFighter = client.session.players()[0]
	assert_false(on_client.predicted, "someone else's character is interpolated")
	client.session.update_replicas(1.0)  # Far off: snaps to the target.
	var shown: float = on_client.position.x
	assert_lt(shown, on_client.net_position.x, "shown behind the newest snapshot")
	assert_gt(shown, on_client.net_position.x - 1.0, "but only a few ticks behind")


# --- Prediction -------------------------------------------------------------------------

## Both directions lag by `ticks` ticks.
func _lag(ticks: int) -> void:
	host_peer.latency = ticks
	client_peer.latency = ticks


func _wall(machine: Machine, at: Vector3) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Fighter.LAYER_WORLD
	body.collision_mask = 0
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(1.0, 3.0, 20.0)
	shape.shape = box
	shape.position.y = 1.5
	body.add_child(shape)
	machine.world.add_child(body)
	body.position = at


## Runs `ticks` ticks of `input` from the client and returns the largest correction seen.
func _drive(ticks: int, input: CombatInput) -> float:
	var worst: Array[float] = [0.0]
	_pump(ticks, func() -> void:
		client.session.submit_input(0, input)
		worst[0] = maxf(worst[0], client.session.last_correction))
	return worst[0]


func test_own_character_moves_before_the_host_hears() -> void:
	_connect_client()
	_lag(4)
	client.session.join_local_player(0, KNIGHT)
	_pump(20)
	var mine: PlayerFighter = client.session.local_player(0)
	assert_true(mine.predicted)
	var on_host: PlayerFighter = host.session.players()[0]
	var host_x: float = on_host.position.x
	var start_x: float = mine.position.x
	client.session.submit_input(0, _move_right())
	assert_gt(mine.position.x, start_x, "moved this tick, on the client")
	assert_eq(on_host.position.x, host_x, "the host hasn't heard yet")


func test_prediction_agrees_with_the_host_under_lag() -> void:
	_connect_client()
	_lag(4)
	client.session.join_local_player(0, KNIGHT)
	_pump(20)
	var worst: float = _drive(45, _move_right())
	worst = maxf(worst, _drive(45, CombatInput.new()))
	assert_lt(worst, 0.01, "no visible corrections while prediction holds")
	var mine: PlayerFighter = client.session.local_player(0)
	var on_host: PlayerFighter = host.session.players()[0]
	assert_gt(on_host.position.x, 3.0, "it really moved")
	assert_almost_eq(mine.position.x, on_host.position.x, NET_PRECISION, "settled where the host has it")
	assert_almost_eq(mine.position.z, on_host.position.z, NET_PRECISION)


func test_walls_stop_prediction_as_they_stop_the_host() -> void:
	_connect_client()
	_wall(host, Vector3(3.0, 0.0, 0.0))
	_wall(client, Vector3(3.0, 0.0, 0.0))
	_lag(3)
	client.session.join_local_player(0, KNIGHT)
	_pump(20)
	var worst: float = _drive(90, _move_right())
	worst = maxf(worst, _drive(20, CombatInput.new()))
	var mine: PlayerFighter = client.session.local_player(0)
	var on_host: PlayerFighter = host.session.players()[0]
	assert_lt(on_host.position.x, 2.5, "the host's character stopped at the wall")
	assert_lt(worst, 0.01)
	assert_almost_eq(mine.position.x, on_host.position.x, NET_PRECISION)


func test_a_small_correction_glides_and_a_large_one_snaps() -> void:
	_connect_client()
	_lag(2)
	client.session.join_local_player(0, KNIGHT)
	_pump(20)
	var on_host: PlayerFighter = host.session.players()[0]
	var mine: PlayerFighter = client.session.local_player(0)
	on_host.position.x += 0.5
	_pump(8)
	assert_almost_eq(mine.position.x, on_host.position.x, NET_PRECISION, "corrected at once")
	var drawn: float = mine.position.x + mine.render_offset.x
	assert_lt(drawn, on_host.position.x - 0.05, "but still drawn on its way there")
	_pump(30)
	assert_almost_eq(mine.render_offset.length(), 0.0, 0.001, "and arrives")
	on_host.position.x += 5.0
	_pump(8)
	assert_eq(mine.render_offset, Vector3.ZERO, "far corrections snap")


func test_the_host_overrules_a_wrong_prediction() -> void:
	_connect_client()
	_lag(2)
	client.session.join_local_player(0, KNIGHT)
	_pump(20)
	var on_host: PlayerFighter = host.session.players()[0]
	on_host.position.x += 5.0  # Something the client couldn't predict: a shove.
	_drive(20, CombatInput.new())
	var mine: PlayerFighter = client.session.local_player(0)
	assert_almost_eq(mine.position.x, on_host.position.x, NET_PRECISION)


func test_a_lost_input_is_recovered_from_the_next_message() -> void:
	_connect_client()
	client.session.join_local_player(0, KNIGHT)
	_pump(4)
	_drive(3, _move_right())
	client_peer.drop_next_outgoing = 1  # The 4th input's message is lost.
	_drive(1, _move_right())
	_drive(1, _move_right())
	_pump(1)
	var on_host: PlayerFighter = host.session.players()[0]
	assert_eq(on_host.input_ack, 5, "the 5th message carried the 4th input too")


func test_hits_on_a_remote_player_wait_for_their_lag() -> void:
	_connect_client()
	_lag(3)
	client.session.join_local_player(0, KNIGHT)
	_pump(20)
	_drive(60, CombatInput.new())
	var on_host: PlayerFighter = host.session.players()[0]
	var ticks: float = on_host.hit_delay / GameSession.TICK
	assert_gt(ticks, GameSession.INTERPOLATION_TICKS + 3.0, "at least interpolation plus the one-way lag")
	assert_lt(ticks, GameSession.MAX_HIT_DELAY_TICKS)
	host.session.join_local_player(0, KNIGHT)
	_pump(2)
	var hosts_own: PlayerFighter = host.session.local_player(0)
	assert_eq(hosts_own.hit_delay, 0.0, "the host's own players are judged at once")


func test_inputs_are_applied_one_per_tick_in_order() -> void:
	_connect_client()
	client.session.join_local_player(0, KNIGHT)
	_pump(4)
	_drive(10, _move_right())
	var on_host: PlayerFighter = host.session.players()[0]
	var mine: PlayerFighter = client.session.local_player(0)
	assert_eq(on_host.input_ack, 10, "every input applied, none skipped")
	assert_eq(mine.input_ack, 10, "and acknowledged")


# --- Snapshot size ----------------------------------------------------------------------

func test_unchanged_entities_are_sent_twice_then_only_refreshed() -> void:
	for i: int in 10:
		_enemy(Vector3(60.0 + 3.0 * i, 0.0, 60.0))
	_connect_client()
	_pump(10)
	var peer: int = client.session.my_peer_id()
	var header: int = 6
	var sizes: Array[int] = []
	for i: int in GameSession.REFRESH_TICKS:
		_pump(1)
		if host.session.tick % GameSession.SNAPSHOT_EVERY == 0:
			sizes.append(host.session.last_snapshot_size[peer])
	assert_eq(sizes.count(header), sizes.size() - 1, "idle enemies cost nothing but one refresh: %s" % [sizes])
	assert_gt(sizes.max(), header + 10 * 20, "the refresh carries all ten")
	assert_lt(sizes.max(), header + 10 * 32, "about 25 bytes per idle enemy")


func test_a_reappearing_entity_starts_moving_when_it_did() -> void:
	var enemy: EnemyFighter = _enemy(Vector3(60.0, 0.0, 60.0))
	_connect_client()
	_pump(40)
	var replica: Fighter = client.session.entity(enemy.net_id) as Fighter
	enemy.position.x += 1.0  # Teleports between two snapshots after a long idle gap.
	_pump(GameSession.SNAPSHOT_EVERY)
	client.session.update_replicas(0.0)
	assert_almost_eq(replica.position.x, 60.0, NET_PRECISION, "still where it was, 4 ticks back")


func test_hud_fields_go_only_to_the_owner() -> void:
	_connect_client()
	host.session.join_local_player(0, KNIGHT)
	client.session.join_local_player(0, KNIGHT)
	_pump(4)
	var hosts_on_host: PlayerFighter = host.session.local_player(0)
	var clients_on_host: PlayerFighter
	for player: PlayerFighter in host.session.players():
		if player != hosts_on_host:
			clients_on_host = player
	hosts_on_host.item_uses[0] = 1
	clients_on_host.item_uses[0] = 2
	_pump(4)
	var hosts_on_client: PlayerFighter = client.session.entity(hosts_on_host.net_id) as PlayerFighter
	var mine: PlayerFighter = client.session.local_player(0)
	assert_eq(mine.item_uses[0], 2, "the owner sees its own")
	assert_ne(hosts_on_client.item_uses[0], 1, "nobody else's")


# --- Progression (E17) ------------------------------------------------------------------

func _kill(enemy: EnemyFighter, by: PlayerFighter) -> void:
	host.world.deliver_periodic_damage(by, enemy, enemy.max_hp * 10.0)
	assert_true(enemy.dead)


func test_every_living_player_gets_a_kills_xp() -> void:
	_connect_client()
	host.session.join_local_player(0, KNIGHT)
	host.session.join_local_player(1, KNIGHT)
	client.session.join_local_player(0, RANGER)
	_pump(4)
	host.session.join_local_player(2, KNIGHT)
	var mine: PlayerFighter = host.session.local_player(0)
	var down: PlayerFighter = host.session.local_player(1)
	var gone: PlayerFighter = host.session.local_player(2)
	var guest: PlayerFighter = _remote_on_host()
	down.receive_periodic_damage(down.max_hp * 10.0)
	_kill_player(gone)
	var enemy: EnemyFighter = _enemy(Vector3(5.0, 0.0, 5.0))
	_kill(enemy, mine)
	var expected: int = ProgressionTable.shared().enemy_award(1, 1.0, 1)
	assert_gt(expected, 0)
	assert_eq(mine.xp, expected, "the killer")
	assert_eq(guest.xp, expected, "a friend elsewhere gets the full XP too (Q39)")
	assert_eq(down.xp, expected, "the downed aren't dead: they get it too")
	assert_eq(gone.xp, 0, "the dead get none")
	assert_eq(host.session.character_of(guest).xp, expected, "it's the character's")
	_pump(2)
	assert_eq(client.session.local_player(0).xp, expected, "the guest's machine shows it")
	assert_eq(client.session.local_character(0).xp, expected, "and keeps the new revision")


func test_a_level_up_grows_max_hp_refills_and_replicates() -> void:
	_connect_client()
	client.session.join_local_player(0, KNIGHT)
	_pump(4)
	var guest: PlayerFighter = _remote_on_host()
	var levels: Array[int] = []
	client.session.progress_changed.connect(func(_fighter: PlayerFighter, gained: int) -> void: levels.append(gained))
	guest.hp = 1.0
	var base_hp: float = guest.max_hp
	var table: ProgressionTable = ProgressionTable.shared()
	host.session.grant_xp(guest, table.xp_to_next(1) + table.xp_to_next(2) + 7)
	assert_eq(guest.level, 3, "overflow carries over, two levels at once")
	assert_eq(guest.xp, 7)
	assert_almost_eq(guest.max_hp, base_hp * table.hp_factor(3) / table.hp_factor(1), 0.01)
	assert_eq(guest.hp, guest.max_hp, "a level-up refills HP")
	assert_eq(guest.mp, guest.max_mp, "and MP")
	_pump(4)
	var on_client: PlayerFighter = client.session.local_player(0)
	assert_eq(on_client.level, 3)
	assert_almost_eq(on_client.max_hp, guest.max_hp, 0.01, "the client works out the same max HP")
	assert_eq(levels, [2] as Array[int])
	assert_eq(client.session.local_character(0).level, 3)


func test_lower_level_enemies_give_less() -> void:
	host.session.join_local_player(0, KNIGHT)
	var mine: PlayerFighter = host.session.local_player(0)
	var table: ProgressionTable = ProgressionTable.shared()
	host.session.grant_xp(mine, table.xp_to_next(1) + table.xp_to_next(2) + table.xp_to_next(3) + table.xp_to_next(4) + table.xp_to_next(5))
	assert_eq(mine.level, 6)
	var before: int = mine.xp
	var enemy: EnemyFighter = _enemy(Vector3(5.0, 0.0, 5.0))  # Level 1: five below.
	_kill(enemy, mine)
	assert_eq(mine.xp - before, roundi(table.enemy_base_xp(1) * 0.3 * table.global_multiplier))


func test_spending_attribute_points_goes_through_the_host() -> void:
	_connect_client()
	client.session.join_local_player(0, KNIGHT)
	_pump(4)
	var guest: PlayerFighter = _remote_on_host()
	var table: ProgressionTable = ProgressionTable.shared()
	host.session.grant_xp(guest, table.xp_to_next(1) + table.xp_to_next(2))
	_pump(2)
	assert_eq(table.unspent_attribute_points(guest.level, guest.attribute_points), 2)
	var speed: float = guest.move_speed
	client.session.spend_attribute_points(0, {Stat.ALACRITY: 5})
	_pump(2)
	assert_eq(guest.attribute_points, {} as Dictionary[StringName, int], "more than it has is refused")
	client.session.spend_attribute_points(0, {Stat.ALACRITY: 2})
	_pump(2)
	assert_eq(guest.attribute_points, {Stat.ALACRITY: 2} as Dictionary[StringName, int])
	assert_gt(guest.move_speed, speed, "Alacrity's minor bonus applies at once")
	assert_eq(host.session.character_of(guest).attributes, {Stat.ALACRITY: 2} as Dictionary[StringName, int])
	assert_eq(client.session.local_character(0).attributes, {Stat.ALACRITY: 2} as Dictionary[StringName, int], "the guest's save has them")
	assert_eq(client.session.local_player(0).attribute_points, {Stat.ALACRITY: 2} as Dictionary[StringName, int])
	assert_almost_eq(client.session.local_player(0).move_speed, guest.move_speed, 0.001, "prediction moves at the new speed")
	client.session.spend_attribute_points(0, {Stat.MIGHT: 1})
	_pump(2)
	assert_eq(guest.attribute_points, {Stat.ALACRITY: 2} as Dictionary[StringName, int], "none left")


func test_a_returning_character_keeps_its_progress() -> void:
	var bram: CharacterSave = CharacterSave.create("Bram", "knight")
	bram.level = 4
	bram.xp = 30
	bram.attributes = {Stat.MIGHT: 3}
	host.session.join_local_character(0, bram)
	var fighter: PlayerFighter = host.session.local_player(0)
	assert_eq(fighter.level, 4)
	assert_eq(fighter.attribute_totals()[Stat.MIGHT], 6, "the Knight's 3 plus the 3 spent")
	assert_eq(fighter.hp, fighter.max_hp, "it arrives with its full, grown HP")
	assert_almost_eq(fighter.max_hp, KNIGHT.max_hp * ProgressionTable.shared().hp_factor(4) * fighter.stats.multiplier(Stat.MAX_HP), 0.01)


func test_enemy_levels_scale_them_and_replicate() -> void:
	_connect_client()
	var enemy: EnemyFighter = EnemyFighter.new()
	enemy.setup(furious_def, RandomNumberGenerator.new(), 3)
	host.world.add_fighter(enemy, Vector3(5.0, 0.0, 5.0))
	_pump(4)
	var factor: float = ProgressionTable.shared().enemy_factor(3)
	assert_almost_eq(enemy.max_hp, furious_def.max_hp * factor, 0.01)
	assert_almost_eq(enemy.make_hit(10.0, [], 0.0, Vector3.ZERO, 0.0).damage, 10.0 * factor, 0.001)
	var replica: EnemyFighter = client.session.entity(enemy.net_id) as EnemyFighter
	assert_eq(replica.level, 3)
	assert_almost_eq(replica.max_hp, enemy.max_hp, 0.01)


# --- Down, revive and death (E20, Q39) --------------------------------------------------

## Down, then the death bar runs out.
func _kill_player(fighter: PlayerFighter) -> void:
	fighter.receive_periodic_damage(fighter.hp + fighter.max_hp)
	fighter._expire()
	assert_true(fighter.dead)


func test_dying_costs_xp_since_the_level_and_gold() -> void:
	_connect_client()
	host.session.join_local_player(0, KNIGHT)
	client.session.join_local_player(0, RANGER)
	_pump(4)
	var guest: PlayerFighter = _remote_on_host()
	var table: ProgressionTable = ProgressionTable.shared()
	host.session.grant_xp(guest, table.xp_to_next(1) + 100)
	host.session.character_of(guest).gold = 50
	var heard: Array = []
	client.session.player_died.connect(func(fighter: PlayerFighter, xp_lost: int, gold_lost: int) -> void:
		heard.append([fighter, xp_lost, gold_lost]))
	_kill_player(guest)
	var rules: DownRules = DownRules.shared()
	var character: CharacterSave = host.session.character_of(guest)
	assert_eq(character.level, 2, "never a level")
	assert_eq(character.xp, 100 - rules.xp_lost(100))
	assert_eq(character.gold, 50 - rules.gold_lost(50))
	assert_eq(guest.xp, character.xp)
	_pump(3)
	assert_eq(heard.size(), 1, "every machine hears")
	assert_eq(heard[0][0], client.session.local_player(0))
	assert_eq(heard[0][1], rules.xp_lost(100))
	assert_eq(heard[0][2], rules.gold_lost(50))
	assert_eq(client.session.local_character(0).gold, character.gold, "the loss goes home with the character")
	assert_eq(client.session.local_character(0).xp, character.xp)
	assert_true(client.session.local_player(0).dead)


func test_going_down_and_getting_up_replicate() -> void:
	_connect_client()
	host.session.join_local_player(0, KNIGHT)
	client.session.join_local_player(0, RANGER)
	_pump(4)
	var guest: PlayerFighter = _remote_on_host()
	var downs: Array[PlayerFighter] = []
	var ups: Array[PlayerFighter] = []
	client.session.player_downed.connect(func(fighter: PlayerFighter) -> void: downs.append(fighter))
	client.session.player_revived.connect(func(fighter: PlayerFighter) -> void: ups.append(fighter))
	guest.receive_periodic_damage(guest.max_hp * 10.0)
	_pump(60)
	var mine: PlayerFighter = client.session.local_player(0)
	assert_eq(downs, [mine] as Array[PlayerFighter])
	assert_true(mine.downed)
	assert_false(mine.dead)
	assert_almost_eq(mine.death_bar, guest.death_bar, 0.01, "the bars replicate")
	var reviver: PlayerFighter = host.session.local_player(0)
	reviver.global_position = guest.global_position + Vector3(1.0, 0.0, 0.0)
	var hold: CombatInput = CombatInput.new()
	hold.interact = true
	_pump(60, func() -> void: host.session.submit_input(0, hold.copy_state()))
	var on_client: PlayerFighter = client.session.entity(reviver.net_id) as PlayerFighter
	assert_eq(on_client.reviving_id, mine.net_id, "the client sees who revives whom")
	assert_gt(mine.revive_bar, 0.05)
	_pump(roundi(DownRules.shared().revive_seconds * GameSession.TICK_RATE), func() -> void: host.session.submit_input(0, hold.copy_state()))
	assert_false(mine.downed)
	assert_eq(ups, [mine] as Array[PlayerFighter])
	assert_almost_eq(mine.hp, mine.max_hp * DownRules.shared().revive_hp, 1.0)


func test_the_dead_come_back_when_a_standing_player_reaches_a_safe_area() -> void:
	host.world.terrain = _safety_map()
	host.session.join_local_player(0, KNIGHT)
	host.session.local_player(0).global_position = Vector3(5, 0, 5)  # Joining needs a safe area.
	host.session.join_local_player(1, RANGER)
	var standing: PlayerFighter = host.session.local_player(0)
	var fallen: PlayerFighter = host.session.local_player(1)
	standing.global_position = Vector3(50, 0, 50)
	fallen.global_position = Vector3(60, 0, 60)
	_kill_player(fallen)
	_pump(5)
	assert_true(fallen.dead, "out in the wilds they stay dead")
	standing.global_position = Vector3(5, 0, 5)
	_pump(1)
	assert_false(fallen.dead, "back at the checkpoint")
	assert_almost_eq(fallen.hp, fallen.max_hp, 0.01)
	assert_lt(fallen.global_position.distance_to(standing.global_position), 3.0, "beside whoever reached it")


func test_a_wiped_party_comes_back_after_a_moment() -> void:
	_connect_client()
	host.session.join_local_player(0, KNIGHT)
	client.session.join_local_player(0, RANGER)
	_pump(4)
	var fell: Array[bool] = []
	client.session.party_fell.connect(func() -> void: fell.append(true))
	var wiped: Array[bool] = []
	host.session.party_wiped.connect(func() -> void: wiped.append(true))
	_kill_player(host.session.local_player(0))
	_pump(2)
	assert_true(fell.is_empty(), "one dead player isn't a wipe")
	_kill_player(_remote_on_host())
	_pump(3)
	assert_eq(fell.size(), 1, "every machine hears the party fell")
	assert_true(wiped.is_empty(), "not yet")
	_pump(roundi(DownRules.shared().wipe_seconds * GameSession.TICK_RATE))
	assert_eq(wiped.size(), 1, "the host brings it back after the moment")
	host.session.revive_party(Vector3(20, 0, 20))
	for player: PlayerFighter in host.session.players():
		assert_false(player.dead)
		assert_almost_eq(player.global_position.x, 20.0, 1.5)
	_pump(60)
	assert_eq(wiped.size(), 1, "once")
	assert_false(client.session.local_player(0).dead)


func test_nobody_travels_while_a_player_is_down() -> void:
	_connect_client()
	host.session.join_local_player(0, KNIGHT)
	client.session.join_local_player(0, RANGER)
	_pump(4)
	var lead: PlayerFighter = host.session.local_player(0)
	var guest: PlayerFighter = _remote_on_host()
	assert_eq(host.session.host_player(), lead)
	assert_eq(host.session.travel_refusal(lead), "")
	assert_eq(host.session.travel_refusal(guest), "Only the host can lead the party on")
	guest.receive_periodic_damage(guest.max_hp * 10.0)
	assert_string_contains(host.session.travel_refusal(lead), "is down")
	assert_eq(host.session.downed_players(), [guest] as Array[PlayerFighter], "boss rooms ask the same")
	guest._expire()
	assert_eq(host.session.travel_refusal(lead), "", "the dead don't hold the party back")


func test_while_the_host_is_dead_anyone_standing_leads() -> void:
	_connect_client()
	host.session.join_local_player(0, KNIGHT)
	client.session.join_local_player(0, RANGER)
	_pump(4)
	var lead: PlayerFighter = host.session.local_player(0)
	var guest: PlayerFighter = _remote_on_host()
	_kill_player(lead)
	assert_ne(host.session.travel_refusal(lead), "", "a dead host can't")
	assert_eq(host.session.travel_refusal(guest), "")
	_pump(2)
	assert_eq(client.session.travel_refusal(client.session.local_player(0)), "", "the guest's machine agrees")
	var asked: Array = []
	host.session.travel_requested.connect(func(fighter: PlayerFighter, destination: String) -> void: asked.append([fighter, destination]))
	client.session.request_travel(0, "village_b")
	var told: Array[String] = []
	client.session.told.connect(func(text: String) -> void: told.append(text))
	_pump(2)
	assert_eq(asked, [[guest, "village_b"]])
	host.session.tell(guest.owner_peer, "Not now")
	_pump(2)
	assert_eq(told, ["Not now"] as Array[String])
