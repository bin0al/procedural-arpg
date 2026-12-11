extends GutTest
## SessionNetwork (E4): opening a running session to friends, joining by code, the
## handshake, and falling back to single-player. Machines talk over LoopbackTransport,
## each with its own MultiplayerAPI and physics world; ticks wait a frame so deferred
## transport events arrive.

const KNIGHT: PlayerClassDef = preload("res://data/combat/classes/knight.tres")
const FURIOUS: EnemyDef = preload("res://data/combat/enemies/furious_soul.tres")


class Machine:
	var root: SubViewport
	var api: SceneMultiplayer
	var world: CombatWorld
	var session: GameSession
	var network: SessionNetwork
	var events: Array[String] = []


var host: Machine
var client: Machine
## Each test hosts on its own port, so nothing from an earlier test answers.
static var _next_port: int = 40000


func before_each() -> void:
	host = _machine("Host")
	client = _machine("Client")


func after_each() -> void:
	for machine: Machine in [host, client]:
		machine.network.leave()
		machine.network.close_to_friends()
		machine.root.queue_free()


func _machine(machine_name: String) -> Machine:
	var machine: Machine = Machine.new()
	machine.root = SubViewport.new()
	machine.root.own_world_3d = true
	machine.root.render_target_update_mode = SubViewport.UPDATE_DISABLED
	machine.root.name = machine_name
	add_child(machine.root)
	machine.api = SceneMultiplayer.new()
	get_tree().set_multiplayer(machine.api, machine.root.get_path())
	machine.world = CombatWorld.new()
	machine.world.name = "World"
	machine.root.add_child(machine.world)
	machine.session = GameSession.new()
	machine.session.name = "Session"
	machine.root.add_child(machine.session)
	machine.session.attach(machine.world)
	machine.network = SessionNetwork.new()
	machine.network.name = "Network"
	machine.network.make_transport = func(_role: StringName, code: JoinCode) -> NetTransport:
		return LoopbackTransport.new(code.address, code.port)
	machine.network.make_port_mapper = func() -> PortMapper: return null
	machine.session.add_child(machine.network)
	machine.network.code_ready.connect(func(_code: String, _internet: bool) -> void: machine.events.append("code"))
	machine.network.join_failed.connect(func(reason: String) -> void: machine.events.append("failed: " + reason))
	machine.network.ended.connect(func(reason: String) -> void: machine.events.append("ended: " + reason))
	return machine


## Each machine starts in single-player with a Knight; the host also has an enemy.
func _single_player() -> EnemyFighter:
	host.session.join_local_player(0, KNIGHT)
	client.session.join_local_player(0, KNIGHT)
	var enemy: EnemyFighter = EnemyFighter.new()
	enemy.setup(FURIOUS, RandomNumberGenerator.new())
	enemy.spawn_point = Vector3(60.0, 0.0, 0.0)
	host.world.add_fighter(enemy, enemy.spawn_point)
	var stray: EnemyFighter = EnemyFighter.new()
	stray.setup(FURIOUS, RandomNumberGenerator.new())
	stray.spawn_point = Vector3(-60.0, 0.0, 0.0)
	client.world.add_fighter(stray, stray.spawn_point)
	return enemy


func _open() -> String:
	_next_port += 1
	assert_eq(host.network.open_to_friends(_next_port), OK)
	await _run(2)
	assert_eq(host.network.state, SessionNetwork.State.HOSTING)
	return host.network.join_code


func _run(ticks: int) -> void:
	for i: int in ticks:
		for machine: Machine in [host, client]:
			machine.network.poll()
			machine.api.poll()
			machine.session.step()
		await get_tree().process_frame


func test_a_friend_joins_a_running_session_by_code() -> void:
	var enemy: EnemyFighter = _single_player()
	var code: String = await _open()
	assert_eq(host.events, ["code"])
	assert_eq(client.network.join(code), OK)
	assert_eq(client.world.fighters.size(), 0, "the client's own world is cleared")
	await _run(10)
	assert_eq(client.network.state, SessionNetwork.State.JOINED)
	assert_eq(host.session.players().size(), 2, "the client's Knight joined the host's world")
	assert_eq(client.session.players().size(), 2)
	var mine: PlayerFighter = client.session.local_player(0)
	assert_not_null(mine)
	assert_true(mine.predicted)
	assert_not_null(client.session.entity(enemy.net_id), "the host's enemy is there")
	assert_eq(client.world.fighters.size(), 3, "and nothing of the client's single-player world")


func test_the_host_keeps_its_session_when_it_opens() -> void:
	var enemy: EnemyFighter = _single_player()
	var mine: PlayerFighter = host.session.local_player(0)
	await _open()
	assert_same(host.session.local_player(0), mine)
	assert_true(host.world.fighters.has(enemy))
	assert_true(host.session.is_host())


func test_a_wrong_password_is_refused_with_a_reason() -> void:
	_single_player()
	var real: JoinCode = JoinCode.decode(await _open())
	var forged: String = JoinCode.make(real.address, real.port, PackedByteArray([1, 2, 3, 4])).encode()
	assert_eq(client.network.join(forged), OK)
	await _run(10)
	assert_eq(client.network.state, SessionNetwork.State.OFFLINE)
	assert_eq(client.events.size(), 1)
	assert_string_contains(client.events[0], "password")
	assert_true(client.session.is_host(), "single-player again")
	assert_not_null(client.session.local_player(0), "with its Knight back")
	assert_eq(host.session.players().size(), 1, "nobody got into the host's world")


func test_a_different_version_is_refused() -> void:
	_single_player()
	var code: String = await _open()
	client.network.protocol_version = SessionNetwork.PROTOCOL_VERSION + 1
	client.network.join(code)
	await _run(10)
	assert_eq(client.events.size(), 1)
	assert_string_contains(client.events[0], "version")


func test_nobody_hosting_fails_at_once_and_keeps_the_world() -> void:
	_single_player()
	var code: String = JoinCode.make("127.0.0.1", 39999, JoinCode.new_password()).encode()
	assert_ne(client.network.join(code), OK)
	assert_eq(client.network.state, SessionNetwork.State.OFFLINE)
	assert_eq(client.world.fighters.size(), 2, "nothing was cleared")
	assert_eq(client.network.join("garbage"), ERR_INVALID_DATA)


func test_losing_the_host_falls_back_to_single_player() -> void:
	var enemy: EnemyFighter = _single_player()
	client.network.join(await _open())
	await _run(10)
	host.network.close_to_friends()
	await _run(4)
	assert_eq(host.network.state, SessionNetwork.State.OFFLINE)
	assert_eq(host.session.players().size(), 1, "the friend's Knight left the host's world")
	assert_true(host.world.fighters.has(enemy))
	assert_eq(client.events, ["ended: the host left"])
	assert_true(client.session.is_host())
	var mine: PlayerFighter = client.session.local_player(0)
	assert_not_null(mine, "the client's Knight is back in its own world")
	assert_false(mine.predicted)
	assert_eq(client.world.fighters.size(), 1, "no replicas left behind")


func test_leaving_returns_to_single_player() -> void:
	_single_player()
	client.network.join(await _open())
	await _run(10)
	client.network.leave()
	await _run(4)
	assert_eq(client.events, ["ended: left the session"])
	assert_eq(client.network.state, SessionNetwork.State.OFFLINE)
	assert_not_null(client.session.local_player(0))
	assert_eq(host.session.players().size(), 1, "the host saw the friend go")
	assert_eq(host.network.state, SessionNetwork.State.HOSTING, "and stays open")


func test_a_second_local_player_can_join_after_connecting() -> void:
	_single_player()
	client.network.join(await _open())
	await _run(10)
	client.session.join_local_player(1, KNIGHT)
	await _run(4)
	assert_eq(host.session.players().size(), 3)
	assert_not_null(client.session.local_player(1))
