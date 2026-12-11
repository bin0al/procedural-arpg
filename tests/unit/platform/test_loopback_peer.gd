extends GutTest
## LoopbackPeer: the in-memory transport GameSession tests run on.


func test_clients_connect_on_the_next_poll() -> void:
	var host: LoopbackPeer = LoopbackPeer.create_host()
	var client: LoopbackPeer = host.connect_client()
	assert_eq(client.get_connection_status(), MultiplayerPeer.CONNECTION_CONNECTING)
	var host_saw: Array[int] = []
	var client_saw: Array[int] = []
	host.peer_connected.connect(func(id: int) -> void: host_saw.append(id))
	client.peer_connected.connect(func(id: int) -> void: client_saw.append(id))
	host.poll()
	client.poll()
	assert_eq(host_saw, [client.get_unique_id()] as Array[int])
	assert_eq(client_saw, [1] as Array[int])
	assert_eq(client.get_connection_status(), MultiplayerPeer.CONNECTION_CONNECTED)
	assert_eq(host.get_unique_id(), 1)
	assert_gt(client.get_unique_id(), 1)


func test_clients_get_distinct_ids() -> void:
	var host: LoopbackPeer = LoopbackPeer.create_host()
	assert_ne(host.connect_client().get_unique_id(), host.connect_client().get_unique_id())


func test_packets_arrive_in_order_on_the_next_poll() -> void:
	var host: LoopbackPeer = LoopbackPeer.create_host()
	var client: LoopbackPeer = host.connect_client()
	host.poll()
	client.poll()
	client.set_target_peer(1)
	client.put_packet(PackedByteArray([1]))
	client.put_packet(PackedByteArray([2]))
	assert_eq(host.get_available_packet_count(), 0, "nothing during the send")
	host.poll()
	assert_eq(host.get_available_packet_count(), 2)
	assert_eq(host.get_packet_peer(), client.get_unique_id())
	assert_eq(host.get_packet(), PackedByteArray([1]))
	assert_eq(host.get_packet(), PackedByteArray([2]))


func test_broadcast_can_exclude_one_peer() -> void:
	var host: LoopbackPeer = LoopbackPeer.create_host()
	var first: LoopbackPeer = host.connect_client()
	var second: LoopbackPeer = host.connect_client()
	for peer: LoopbackPeer in [host, first, second]:
		peer.poll()
	host.set_target_peer(-first.get_unique_id())
	host.put_packet(PackedByteArray([7]))
	first.poll()
	second.poll()
	assert_eq(first.get_available_packet_count(), 0)
	assert_eq(second.get_available_packet_count(), 1)


func test_disconnecting_tells_both_sides() -> void:
	var host: LoopbackPeer = LoopbackPeer.create_host()
	var client: LoopbackPeer = host.connect_client()
	host.poll()
	client.poll()
	var host_lost: Array[int] = []
	var client_lost: Array[int] = []
	host.peer_disconnected.connect(func(id: int) -> void: host_lost.append(id))
	client.peer_disconnected.connect(func(id: int) -> void: client_lost.append(id))
	host.disconnect_peer(client.get_unique_id())
	host.poll()
	client.poll()
	assert_eq(host_lost, [client.get_unique_id()] as Array[int])
	assert_eq(client_lost, [1] as Array[int])
	assert_eq(client.get_connection_status(), MultiplayerPeer.CONNECTION_DISCONNECTED)
	assert_eq(host.get_connection_status(), MultiplayerPeer.CONNECTION_CONNECTED, "a host stays up")


func test_latency_holds_packets_for_extra_polls() -> void:
	var host: LoopbackPeer = LoopbackPeer.create_host()
	var client: LoopbackPeer = host.connect_client()
	host.poll()
	client.poll()
	host.latency = 2
	client.set_target_peer(1)
	client.put_packet(PackedByteArray([1]))
	host.poll()
	host.poll()
	assert_eq(host.get_available_packet_count(), 0, "still in flight")
	client.put_packet(PackedByteArray([2]))
	host.poll()
	assert_eq(host.get_available_packet_count(), 1)
	assert_eq(host.get_packet(), PackedByteArray([1]))
	host.poll()
	host.poll()
	assert_eq(host.get_packet(), PackedByteArray([2]), "in order")
