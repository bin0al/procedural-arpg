extends GutTest
## MultiplexPeer merges several server peers into one. Uses two ENet servers on
## localhost, one client each, standing in for ENet + WebRTC (CI has no WebRTC on
## desktop). Peers are polled by hand; no MultiplayerAPI involved.

const TIMEOUT_MS: int = 3000

var _servers: Array[ENetMultiplayerPeer] = []
var _clients: Array[ENetMultiplayerPeer] = []
var _host: MultiplexPeer


func before_each() -> void:
	_servers.clear()
	_clients.clear()
	for index: int in 2:
		var server: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
		assert_eq(server.create_server(0, 4), OK, "server %d starts" % index)
		_servers.append(server)
		var client: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
		assert_eq(client.create_client("127.0.0.1", server.get_host().get_local_port()), OK, "client %d starts" % index)
		_clients.append(client)
	var subs: Array[MultiplayerPeer] = []
	subs.assign(_servers)
	_host = MultiplexPeer.new(subs)


func after_each() -> void:
	for client: ENetMultiplayerPeer in _clients:
		if client.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
			client.close()
	_host.close()


func test_routes_packets_to_and_from_every_sub_peer() -> void:
	var connected: Array[int] = []
	_host.peer_connected.connect(func(id: int) -> void: connected.append(id))
	assert_true(_pump(func() -> bool: return connected.size() == 2 and _all_clients_connected()), "both clients connect")
	var ids: Array[int] = [_clients[0].get_unique_id(), _clients[1].get_unique_id()]
	assert_eq_deep(connected, ids)
	assert_eq(_host.get_unique_id(), 1)
	assert_eq(_host.route(ids[0]), _servers[0])
	assert_eq(_host.route(ids[1]), _servers[1])

	# Targeted: only the second client gets it.
	_host.set_target_peer(ids[1])
	assert_eq(_host.put_packet(PackedByteArray([7])), OK)
	assert_true(_pump(func() -> bool: return _clients[1].get_available_packet_count() > 0), "targeted packet arrives")
	assert_eq(_clients[1].get_packet(), PackedByteArray([7]))
	assert_eq(_clients[0].get_available_packet_count(), 0, "other client gets nothing")

	# Everyone but the first client.
	_host.set_target_peer(-ids[0])
	assert_eq(_host.put_packet(PackedByteArray([8])), OK)
	assert_true(_pump(func() -> bool: return _clients[1].get_available_packet_count() > 0), "excluding packet arrives")
	assert_eq(_clients[1].get_packet(), PackedByteArray([8]))
	assert_eq(_clients[0].get_available_packet_count(), 0, "excluded client gets nothing")

	# Broadcast reaches both, and is counted once per recipient.
	_host.set_target_peer(0)
	assert_eq(_host.put_packet(PackedByteArray([9, 9])), OK)
	assert_true(_pump(func() -> bool: return _clients[0].get_available_packet_count() > 0 and _clients[1].get_available_packet_count() > 0), "broadcast arrives")
	assert_eq(_host.packets_sent, 4)
	assert_eq(_host.bytes_sent, 1 + 1 + 2 * 2)

	# Both clients answer; the host sees each sender.
	for client: ENetMultiplayerPeer in _clients:
		client.get_packet()
		client.set_target_peer(1)
		client.put_packet(PackedByteArray([client.get_unique_id() % 251]))
	var senders: Array[int] = []
	var read_replies: Callable = func() -> bool:
		while _host.get_available_packet_count() > 0:
			senders.append(_host.get_packet_peer())
			_host.get_packet()
		return senders.size() == 2
	assert_true(_pump(read_replies), "replies arrive")
	senders.sort()
	var expected: Array[int] = ids.duplicate()
	expected.sort()
	assert_eq_deep(senders, expected)
	assert_eq(_host.packets_received, 2)


func test_reports_disconnects_from_any_sub_peer() -> void:
	# Wait for the servers too: a client counts as connected a packet before its server does.
	assert_true(_pump(func() -> bool: return _all_clients_connected() and _host.route(_clients[0].get_unique_id()) != null and _host.route(_clients[1].get_unique_id()) != null), "clients connect")
	var gone: Array[int] = []
	_host.peer_disconnected.connect(func(id: int) -> void: gone.append(id))
	var leaving: int = _clients[1].get_unique_id()
	_clients[1].close()
	assert_true(_pump(func() -> bool: return gone.size() == 1), "disconnect is reported")
	assert_eq_deep(gone, [leaving])
	assert_null(_host.route(leaving))


func _all_clients_connected() -> bool:
	for client: ENetMultiplayerPeer in _clients:
		if client.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			return false
	return true


## Polls everything until `done` returns true or the timeout passes.
func _pump(done: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + TIMEOUT_MS
	while Time.get_ticks_msec() < deadline:
		_host.poll()
		for client: ENetMultiplayerPeer in _clients:
			if client.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
				client.poll()
		if done.call():
			return true
		OS.delay_msec(2)
	return false
