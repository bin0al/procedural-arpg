extends GutTest
## Loot and inventory in a session (E11, Q33): a host and a client over LoopbackPeer,
## as in test_game_session.gd. Drops are per player and only reach their machine,
## pickups and gear go through the host, and a lost connection never deletes an item.

const KNIGHT: PlayerClassDef = preload("res://data/combat/classes/knight.tres")
const RANGER: PlayerClassDef = preload("res://data/combat/classes/ranger.tres")
## Always drops a common item and exactly 10 gold.
const GENEROUS: String = """{"format_version": 1, "name": "Generous", "color": "#ffffff", "hp": 50,
	"speed": 1.0, "radius": 0.4, "height": 1.6, "behaviour": "chase", "attack_range": 1.5,
	"attack": {"name": "Poke", "melee": {"damage": 1, "reach": 1, "arc": 90}},
	"loot": {"drop_chance": 1.0, "gold": [10, 10], "rarities": ["common"]}}"""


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
var generous: EnemyDef


func before_all() -> void:
	var parsed: EnemyDef.Result = EnemyDef.parse("generous", GENEROUS)
	assert_eq(parsed.errors, PackedStringArray())
	generous = parsed.enemy
	EnemyDef._cache["generous"] = generous  # So clients can load it by ID, as a file.


func after_all() -> void:
	EnemyDef._cache.erase("generous")


func before_each() -> void:
	host_peer = LoopbackPeer.create_host()
	host = _machine("Host", host_peer)
	client = null


func after_each() -> void:
	for machine: Machine in [host, client]:
		if machine != null:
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
	return machine


func _connect_client() -> void:
	if client != null:
		get_tree().set_multiplayer(null, client.root.get_path())
	client_peer = host_peer.connect_client()
	client = _machine("Client", client_peer)
	_pump(2)


func _pump(ticks: int) -> void:
	for i: int in ticks:
		_poll()
		host.session.step()
		if client != null:
			client.session.step()
	_poll()
	_poll()


func _poll() -> void:
	host.api.poll()
	if client != null and client.api.multiplayer_peer != null:
		client.api.poll()


func _remote_on_host() -> PlayerFighter:
	for player: PlayerFighter in host.session.players():
		if player.owner_peer != host.session.my_peer_id():
			return player
	return null


func _kill_generous(at: Vector3) -> void:
	var enemy: EnemyFighter = EnemyFighter.new()
	enemy.setup(generous, RandomNumberGenerator.new())
	host.world.add_fighter(enemy, at)
	host.world.deliver_periodic_damage(host.session.players()[0], enemy, enemy.max_hp * 10.0)
	assert_true(enemy.dead)


func _items(drops: Array[GroundDrop]) -> Array[GroundDrop]:
	return drops.filter(func(drop: GroundDrop) -> bool: return drop.item != null)


func _gold(drops: Array[GroundDrop]) -> Array[GroundDrop]:
	return drops.filter(func(drop: GroundDrop) -> bool: return drop.item == null)


## Two players, the host's Knight and the client's Ranger, standing apart.
func _two_players() -> void:
	_connect_client()
	host.session.join_local_player(0, KNIGHT)
	client.session.join_local_player(0, RANGER)
	_pump(4)
	host.session.local_player(0).position = Vector3(-20.0, 0.0, 0.0)
	_remote_on_host().position = Vector3(20.0, 0.0, 0.0)


# --- Drops --------------------------------------------------------------------------------

func test_each_player_gets_their_own_drop_and_only_their_machine_sees_it() -> void:
	_two_players()
	_kill_generous(Vector3.ZERO)
	_pump(2)
	var on_host: Array[GroundDrop] = host.session.items.visible_drops()
	var on_client: Array[GroundDrop] = client.session.items.visible_drops()
	assert_eq(_items(on_host).size(), 1, "the host's player's item")
	assert_eq(_gold(on_host).size(), 1, "and gold")
	assert_eq(_items(on_client).size(), 1, "the guest gets their own")
	assert_eq(_gold(on_client).size(), 1)
	for drop: GroundDrop in on_host:
		assert_eq(drop.owner_slot, 0)
		assert_false(on_client.any(func(other: GroundDrop) -> bool: return other.id == drop.id), "the host's drops never reach the client")
	assert_eq(on_client[0].owner_slot, 0, "owned by the client's slot 0")
	assert_lt(Vector2(on_client[0].position.x, on_client[0].position.z).length(), SessionItems.SCATTER + 0.01, "near the enemy")


func test_the_dead_get_no_drop_and_the_downed_do() -> void:
	_connect_client()
	host.session.join_local_player(0, KNIGHT)
	host.session.join_local_player(1, KNIGHT)
	client.session.join_local_player(0, RANGER)
	_pump(4)
	var gone: PlayerFighter = host.session.local_player(1)
	gone.receive_periodic_damage(gone.hp + gone.max_hp)
	gone._expire()
	var down: PlayerFighter = _remote_on_host()
	down.receive_periodic_damage(down.max_hp * 10.0)
	assert_true(down.downed)
	_kill_generous(Vector3(5.0, 0.0, 5.0))
	_pump(2)
	var host_slots: Array = host.session.items.visible_drops().map(func(drop: GroundDrop) -> int: return drop.owner_slot)
	assert_false(host_slots.has(1), "the dead player got nothing")
	assert_true(host_slots.has(0))
	assert_eq(client.session.items.visible_drops().size(), 2, "the downed guest got an item and gold")


func test_drops_replay_from_the_seed() -> void:
	var rolls: Array[String] = []
	for run: int in 2:
		before_each()
		host.session.join_local_character(0, _named("Ada", "1111111111111111"))
		_pump(1)
		host.session.local_player(0).position = Vector3(30.0, 0.0, 0.0)
		for i: int in 5:
			_kill_generous(Vector3(float(i), 0.0, 0.0))
		var seen: PackedStringArray = PackedStringArray()
		for drop: GroundDrop in _items(host.session.items.visible_drops()):
			seen.append("%s %d" % [drop.item.item_id, drop.item.seed_value])
		rolls.append(" ".join(seen))
		after_each()
	assert_eq(rolls[0], rolls[1])
	assert_ne(rolls[0], "")


func test_party_gold_bonuses_add_up_for_everyone() -> void:
	_two_players()
	var charm: Item = Item.make("lucky_charm", 99)  # +20% gold find, as jewelry.
	var mine: PlayerFighter = host.session.local_player(0)
	var worn: Equipment = Equipment.new()
	worn.slots[&"trinket"] = charm
	mine.set_equipment(worn)
	var guest: PlayerFighter = _remote_on_host()
	guest.set_equipment(worn)
	var expected: int = floori(10.0 * (1.0 + mine.current_stats().bonus(Stat.GOLD_FIND) + guest.current_stats().bonus(Stat.GOLD_FIND)))
	assert_gt(expected, 13, "both charms count for each player")
	_kill_generous(Vector3.ZERO)
	_pump(2)
	assert_eq(_gold(host.session.items.visible_drops())[0].gold, expected)
	assert_eq(_gold(client.session.items.visible_drops())[0].gold, expected)
	host.session.items.world_bonuses.add(Stat.GOLD_FIND, 0.4)
	_kill_generous(Vector3.ZERO)
	_pump(2)
	var golds: Array = _gold(client.session.items.visible_drops()).map(func(drop: GroundDrop) -> int: return drop.gold)
	assert_true(golds.has(floori(10.0 * (1.0 + 0.4 + mine.current_stats().bonus(Stat.GOLD_FIND) * 2.0))), "a world bonus counts once")


# --- Pickup -------------------------------------------------------------------------------

func test_walking_over_your_gold_collects_it_and_the_character_goes_home() -> void:
	_two_players()
	_kill_generous(Vector3.ZERO)
	_pump(2)
	var guest: PlayerFighter = _remote_on_host()
	var gold_drop: GroundDrop = _gold(client.session.items.visible_drops())[0]
	host.session.local_player(0).position = gold_drop.position  # Not theirs: nothing happens.
	_pump(2)
	assert_eq(client.session.items.visible_drops().size(), 2)
	guest.position = gold_drop.position
	_pump(3)
	assert_eq(host.session.character_of(guest).gold, 10)
	assert_eq(client.session.local_character(0).gold, 10, "the guest's machine has the new revision")
	assert_eq(_gold(client.session.items.visible_drops()).size(), 0, "and the gold is gone")


func test_picking_up_an_item_goes_through_the_host_and_only_your_own() -> void:
	_two_players()
	_kill_generous(Vector3.ZERO)
	_pump(2)
	var guest: PlayerFighter = _remote_on_host()
	var mine_drop: GroundDrop = _items(client.session.items.visible_drops())[0]
	var hosts_drop: GroundDrop = _items(host.session.items.visible_drops())[0]
	guest.position = hosts_drop.position
	_pump(2)
	client.session.items._request_pick_up.rpc_id(1, 0, hosts_drop.id)  # A forged request.
	_pump(2)
	assert_eq(client.session.local_character(0).inventory.size(), 0, "someone else's drop stays theirs (Q33)")
	guest.position = mine_drop.position
	_pump(3)
	assert_eq(client.session.items.pickup_near(0), client.session.items.visible_drop(mine_drop.id))
	client.session.items.pick_up(0, mine_drop.id)
	_pump(3)
	var inventory: Array[Item] = client.session.local_character(0).inventory
	assert_eq(inventory.size(), 1)
	assert_true(inventory[0].same_as(mine_drop.item))
	assert_null(client.session.items.visible_drop(mine_drop.id))


func test_a_dropped_item_reaches_everyone_and_anyone_can_take_it() -> void:
	_two_players()
	var mine: PlayerFighter = host.session.local_player(0)
	host.session.character_of(mine).inventory.append(Item.make("iron_straightsword", 4242))
	host.session.items.drop_item(0, 4242)
	_pump(2)
	assert_eq(host.session.character_of(mine).inventory.size(), 0)
	var seen: Array[GroundDrop] = client.session.items.visible_drops()
	assert_eq(seen.size(), 1, "an item dropped on purpose replicates to every machine")
	assert_true(seen[0].is_public())
	var guest: PlayerFighter = _remote_on_host()
	guest.position = seen[0].position
	_pump(3)
	client.session.items.pick_up(0, seen[0].id)
	_pump(3)
	assert_eq(client.session.local_character(0).inventory.size(), 1, "the guest has it")
	assert_eq(host.session.items.visible_drops().size(), 0, "gone for everyone")


func test_dropped_gold_changes_hands() -> void:
	_two_players()
	var mine: PlayerFighter = host.session.local_player(0)
	host.session.character_of(mine).gold = 50
	host.session.items.drop_gold(0, 80)
	assert_eq(host.session.character_of(mine).gold, 50, "not more than they carry")
	host.session.items.drop_gold(0, 30)
	_pump(2)
	assert_eq(host.session.character_of(mine).gold, 20)
	var seen: GroundDrop = client.session.items.visible_drops()[0]
	_remote_on_host().position = seen.position
	_pump(3)
	assert_eq(client.session.local_character(0).gold, 0, "gold dropped on purpose is taken with Interact, not by walking over it")
	client.session.items.pick_up(0, seen.id)
	_pump(3)
	assert_eq(client.session.local_character(0).gold, 30)


# --- Failing toward duplication -----------------------------------------------------------

func test_a_pickup_cut_off_by_a_disconnect_is_given_back_and_left_on_the_ground() -> void:
	_connect_client()
	host.session.join_local_player(0, KNIGHT)
	var bram: CharacterSave = _named("Bram", "2222222222222222")
	client.session.join_local_character(0, bram)
	_pump(4)
	var mine: PlayerFighter = host.session.local_player(0)
	host.session.character_of(mine).inventory.append(Item.make("plain_dagger", 777))
	host.session.items.drop_item(0, 777)
	_pump(2)
	var drop: GroundDrop = client.session.items.visible_drops()[0]
	_remote_on_host().position = drop.position
	_pump(2)
	client.session.items.pick_up(0, drop.id)
	client.api.poll()
	host.api.poll()  # The host applies it and sends the revision...
	host_peer.disconnect_peer(client_peer.get_unique_id())  # ...which never arrives.
	_pump(2)
	assert_eq(host.session.items.visible_drops().size(), 1, "the dagger is back on the ground")
	_connect_client()
	client.session.join_local_character(0, bram)  # Bram's save never heard of it.
	_pump(4)
	var back: PlayerFighter = _remote_on_host()
	assert_not_null(back)
	assert_eq(host.session.character_of(back).inventory.size(), 1, "the host gives it again")
	assert_eq(client.session.local_character(0).inventory.size(), 1, "and it reaches his machine")
	assert_eq(host.session.items.visible_drops().size(), 0, "the copy on the ground went back to him, since nobody took it")


func test_a_confirmed_pickup_isnt_given_twice() -> void:
	_connect_client()
	var bram: CharacterSave = _named("Bram", "3333333333333333")
	client.session.join_local_character(0, bram)
	host.session.join_local_player(0, KNIGHT)
	_pump(4)
	_remote_on_host().position = Vector3(40.0, 0.0, 0.0)
	_kill_generous(Vector3(40.0, 0.0, 0.0))
	_pump(2)
	var drop: GroundDrop = _items(client.session.items.visible_drops())[0]
	_remote_on_host().position = drop.position
	_pump(2)
	client.session.items.pick_up(0, drop.id)
	_pump(4)
	var saved: CharacterSave = client.session.local_character(0)
	assert_eq(saved.inventory.size(), 1)
	host_peer.disconnect_peer(client_peer.get_unique_id())
	_pump(2)
	_connect_client()
	client.session.join_local_character(0, saved)
	_pump(4)
	assert_eq(client.session.local_character(0).inventory.size(), 1, "one dagger, not two")


# --- Equipment ----------------------------------------------------------------------------

func test_equipping_changes_stats_everywhere_and_goes_home() -> void:
	_two_players()
	var guest: PlayerFighter = _remote_on_host()
	var character: CharacterSave = host.session.character_of(guest)
	character.inventory.append(Item.make("worn_boots", 31))
	character.inventory.append(Item.make("leather_cap", 32))
	host.session.commit_character(guest)
	_pump(2)
	var speed: float = guest.move_speed
	var layers: int = guest.armour.size()
	var changed: Array[PlayerFighter] = []
	host.session.items.gear_changed.connect(func(fighter: PlayerFighter) -> void: changed.append(fighter))
	client.session.items.equip(0, 31)
	client.session.items.equip(0, 32)
	_pump(3)
	assert_gt(guest.move_speed, speed, "the boots' move speed")
	assert_eq(guest.armour.size(), layers + 2, "a layer per armour piece")
	assert_gt(guest.threat(), 0.0)
	assert_eq(changed.size(), 2, "presentation hears of each change")
	var on_client: PlayerFighter = client.session.local_player(0)
	assert_almost_eq(on_client.move_speed, guest.move_speed, 0.0001, "the guest's machine computes the same")
	assert_not_null(on_client.equipment.item_in(&"boots"))
	var home: CharacterSave = client.session.local_character(0)
	assert_eq(home.inventory.size(), 0)
	assert_eq(home.equipment.item_in(&"helmet").seed_value, 32)
	var seen_by_host: PlayerFighter = host.session.local_player(0)
	assert_not_null(seen_by_host)
	client.session.items.unequip(0, &"boots")
	_pump(3)
	assert_almost_eq(guest.move_speed, speed, 0.0001)
	assert_eq(client.session.local_character(0).inventory.size(), 1, "back in the inventory")


func test_a_late_joiner_sees_what_others_wear() -> void:
	host.session.join_local_player(0, KNIGHT)
	_pump(1)
	var mine: PlayerFighter = host.session.local_player(0)
	host.session.character_of(mine).inventory.append(Item.make("leather_cap", 5))
	host.session.items.equip(0, 5)
	_connect_client()
	_pump(2)
	var replica: PlayerFighter = client.session.entity(mine.net_id) as PlayerFighter
	assert_not_null(replica)
	assert_eq(replica.equipment.item_in(&"helmet").item_id, "leather_cap")


func test_gear_changes_only_in_safe_areas() -> void:
	host.session.join_local_player(0, KNIGHT)
	_pump(1)
	var mine: PlayerFighter = host.session.local_player(0)
	host.world.terrain = _unsafe_map()
	host.session.character_of(mine).inventory.append(Item.make("leather_cap", 5))
	var told: Array[String] = []
	host.session.told.connect(func(text: String) -> void: told.append(text))
	host.session.items.equip(0, 5)
	assert_null(host.session.character_of(mine).equipment.item_in(&"helmet"))
	assert_eq(told, [SessionItems.REFUSED_NOT_SAFE] as Array[String])
	host.session.items.drop_item(0, 5)
	assert_eq(host.session.items.visible_drops().size(), 1, "dropping works anywhere")
	host.world.terrain = null


func test_a_weapon_scales_the_class_weapon_actions() -> void:
	host.session.join_local_player(0, KNIGHT)
	_pump(1)
	var mine: PlayerFighter = host.session.local_player(0)
	var spec: ActionSpec = mine.current_weapon().primary
	var character: CharacterSave = host.session.character_of(mine)
	character.level = 6
	character.inventory.append(Item.make("sunforged_blade", 8))
	host.session.items.equip(0, 8)
	assert_not_null(mine.weapon)
	assert_almost_eq(mine.weapon.damage_factor, 30.0 / 20.0, 0.0001)
	assert_almost_eq(mine._attack_rate(spec), mine.stats.attack_speed(PlayerFighter._tags_of(spec)) * 1.3 / 1.25, 0.0001, "and its speed")
	assert_true(mine.start_action(spec))
	var plain: float = mine.current_stats().damage_multiplier([DamageTag.MELEE])
	var hit: Hit = mine.make_hit(100.0, [DamageTag.MELEE], 0.0, Vector3.ZERO, 0.0)
	assert_true(hit.damage >= 100.0 * 1.5 * plain - 0.01, "the blade's damage against a straightsword's")


func _named(character_name: String, id: String) -> CharacterSave:
	var character: CharacterSave = CharacterSave.create(character_name, "knight")
	character.id = id
	return character


## A map where nowhere is safe.
func _unsafe_map() -> RegionMap:
	var map: RegionMap = RegionMap.new()
	return map
