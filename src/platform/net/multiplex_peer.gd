class_name MultiplexPeer
extends MultiplayerPeerExtension
## Presents several MultiplayerPeers as one, so a host can take ENet and WebRTC peers
## into one session (the mixed option of Q11). With several sub-peers, every one must
## be a server (unique id 1). A single client sub-peer works too: the E2 spike wraps
## every peer this way to count traffic the same way on every transport.
##
## Add sub-peers before anything polls them. Remote ids must not collide across
## sub-peers; ENet and the signaling server both pick random 31-bit ids, so a collision
## is unlikely, and the later peer is dropped if one happens.

## Traffic at the MultiplayerAPI level: payload only, no transport headers. A broadcast
## counts once per recipient, because that is what goes on the wire.
var bytes_sent: int = 0
var bytes_received: int = 0
var packets_sent: int = 0
var packets_received: int = 0

var _subs: Array[MultiplayerPeer] = []
## Remote peer id -> the sub-peer that reaches it.
var _routes: Dictionary[int, MultiplayerPeer] = {}
var _target: int = 0
var _mode: TransferMode = TRANSFER_MODE_RELIABLE
var _channel: int = 0
var _refusing: bool = false


func _init(peers: Array[MultiplayerPeer]) -> void:
	# Bound by index: binding the sub-peer itself would make it hold a reference to itself.
	for sub: MultiplayerPeer in peers:
		sub.peer_connected.connect(_on_sub_peer_connected.bind(_subs.size()))
		sub.peer_disconnected.connect(_on_sub_peer_disconnected.bind(_subs.size()))
		_subs.append(sub)


func sub_peers() -> Array[MultiplayerPeer]:
	return _subs.duplicate()


## The sub-peer that reaches `id`, or null.
func route(id: int) -> MultiplayerPeer:
	return _routes.get(id)


func _poll() -> void:
	# A closed sub-peer (a dropped client, a transport that failed) errors when polled.
	for sub: MultiplayerPeer in _subs:
		if sub.get_connection_status() != CONNECTION_DISCONNECTED:
			sub.poll()


func _close() -> void:
	for sub: MultiplayerPeer in _subs:
		if sub.get_connection_status() != CONNECTION_DISCONNECTED:
			sub.close()
	_routes.clear()


func _disconnect_peer(peer: int, force: bool) -> void:
	var sub: MultiplayerPeer = route(peer)
	if sub != null:
		sub.disconnect_peer(peer, force)


func _get_unique_id() -> int:
	return _subs[0].get_unique_id() if not _subs.is_empty() else 0


func _is_server() -> bool:
	return _get_unique_id() == 1


func _is_server_relay_supported() -> bool:
	for sub: MultiplayerPeer in _subs:
		if not sub.is_server_relay_supported():
			return false
	return true


func _get_connection_status() -> ConnectionStatus:
	var status: ConnectionStatus = CONNECTION_DISCONNECTED
	for sub: MultiplayerPeer in _subs:
		var sub_status: ConnectionStatus = sub.get_connection_status()
		if sub_status == CONNECTION_CONNECTED:
			return CONNECTION_CONNECTED
		if sub_status == CONNECTION_CONNECTING:
			status = CONNECTION_CONNECTING
	return status


func _set_refuse_new_connections(enable: bool) -> void:
	_refusing = enable
	for sub: MultiplayerPeer in _subs:
		sub.refuse_new_connections = enable


func _is_refusing_new_connections() -> bool:
	return _refusing


func _get_max_packet_size() -> int:
	return 1 << 24


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _set_transfer_mode(mode: TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> TransferMode:
	return _mode


func _set_target_peer(peer: int) -> void:
	_target = peer


func _get_available_packet_count() -> int:
	var count: int = 0
	for sub: MultiplayerPeer in _subs:
		count += sub.get_available_packet_count()
	return count


# The MultiplayerAPI asks for the next packet's peer, channel and mode before reading
# it, so all of them look at the first sub-peer with a packet waiting.
func _get_packet_peer() -> int:
	var sub: MultiplayerPeer = _next_packet_source()
	return sub.get_packet_peer() if sub != null else 0


func _get_packet_channel() -> int:
	var sub: MultiplayerPeer = _next_packet_source()
	return sub.get_packet_channel() if sub != null else 0


func _get_packet_mode() -> TransferMode:
	var sub: MultiplayerPeer = _next_packet_source()
	return sub.get_packet_mode() if sub != null else TRANSFER_MODE_RELIABLE


func _get_packet_script() -> PackedByteArray:
	var sub: MultiplayerPeer = _next_packet_source()
	if sub == null:
		return PackedByteArray()
	var packet: PackedByteArray = sub.get_packet()
	packets_received += 1
	bytes_received += packet.size()
	return packet


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _target > 0:
		var sub: MultiplayerPeer = route(_target)
		if sub == null:
			return ERR_INVALID_PARAMETER
		_count_sent(buffer, 1)
		return _put_on(sub, _target, buffer)
	# Broadcast (0) or everyone but one (-id): every sub-peer sends to its own peers.
	# Only the sub-peer that holds the excluded peer gets the exclusion; ENet rejects
	# excluding a peer it doesn't know.
	var excluded: MultiplayerPeer = route(-_target) if _target < 0 else null
	_count_sent(buffer, _routes.size() - (1 if excluded != null else 0))
	var result: Error = OK
	for sub: MultiplayerPeer in _subs:
		if sub.get_connection_status() != CONNECTION_CONNECTED:
			continue
		var error: Error = _put_on(sub, _target if sub == excluded else 0, buffer)
		if error != OK:
			result = error
	return result


func _put_on(sub: MultiplayerPeer, target: int, buffer: PackedByteArray) -> Error:
	sub.transfer_mode = _mode
	sub.transfer_channel = _channel
	sub.set_target_peer(target)
	return sub.put_packet(buffer)


func _count_sent(buffer: PackedByteArray, recipients: int) -> void:
	packets_sent += recipients
	bytes_sent += buffer.size() * recipients


func _next_packet_source() -> MultiplayerPeer:
	for sub: MultiplayerPeer in _subs:
		if sub.get_available_packet_count() > 0:
			return sub
	return null


func _on_sub_peer_connected(id: int, index: int) -> void:
	var sub: MultiplayerPeer = _subs[index]
	if _routes.has(id):
		push_warning("MultiplexPeer: peer id %d already in use; dropping the newer peer" % id)
		sub.disconnect_peer(id, true)
		return
	_routes[id] = sub
	peer_connected.emit(id)


func _on_sub_peer_disconnected(id: int, index: int) -> void:
	if _routes.get(id) != _subs[index]:
		return
	_routes.erase(id)
	peer_disconnected.emit(id)
