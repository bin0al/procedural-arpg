class_name LoopbackPeer
extends MultiplayerPeerExtension
## An in-memory MultiplayerPeer: a host and any number of clients in one process, with
## no sockets. For tests and local tools that need a real MultiplayerAPI session without
## a network. Packets arrive on the receiver's next poll, never during the send, and in
## the order they were sent (so "unreliable" here never drops or reorders).
##
##   var host := LoopbackPeer.create_host()
##   var client := host.connect_client()   # connects on the next polls
##
## Connection and disconnection events are emitted from poll(), as real peers do. Set
## `latency` to hold incoming packets for that many extra polls, to test lag.

var _id: int = 0
## Remote id -> the LoopbackPeer on the other end. Weak, so linked peers don't keep
## each other alive: whoever opened them (a MultiplayerAPI, a test) owns them.
var _links: Dictionary[int, WeakRef] = {}
## Packets waiting to be read: [from, channel, mode, bytes].
var _inbox: Array[Array] = []
## Packets delivered to this peer, waiting to become readable:
## [from, channel, mode, bytes, polls left].
var _arriving: Array[Array] = []
## Events for the next poll: [connected?, remote id].
var _events: Array[Array] = []
var _status: ConnectionStatus = CONNECTION_DISCONNECTED
var _target: int = 0
var _mode: TransferMode = TRANSFER_MODE_RELIABLE
var _channel: int = 0
var _refusing: bool = false
var _next_client_id: int = 2
## Extra polls an incoming packet waits before it can be read.
var latency: int = 0
## Drops this many of the next unreliable packets put (for tests of packet loss).
var drop_next_outgoing: int = 0


static func create_host() -> LoopbackPeer:
	var host: LoopbackPeer = LoopbackPeer.new()
	host._id = 1
	host._status = CONNECTION_CONNECTED
	return host


## A new client of this host. Both sides see the connection on their next poll.
func connect_client(client_id: int = 0) -> LoopbackPeer:
	assert(_id == 1, "only a host takes clients")
	var client: LoopbackPeer = LoopbackPeer.new()
	client._id = client_id if client_id > 1 else _next_client_id
	_next_client_id = maxi(_next_client_id, client._id) + 1
	client._status = CONNECTION_CONNECTING
	_links[client._id] = weakref(client)
	client._links[1] = weakref(self)
	_events.append([true, client._id])
	client._events.append([true, 1])
	return client


func _poll() -> void:
	while not _arriving.is_empty() and int(_arriving[0][4]) <= 0:
		var packet: Array = _arriving.pop_front()
		_inbox.append(packet.slice(0, 4))
	for packet: Array in _arriving:
		packet[4] = int(packet[4]) - 1
	var events: Array[Array] = _events.duplicate()
	_events.clear()
	for event: Array in events:
		var remote: int = event[1]
		if event[0]:
			if _status == CONNECTION_CONNECTING:
				_status = CONNECTION_CONNECTED
			peer_connected.emit(remote)
		else:
			peer_disconnected.emit(remote)


func _close() -> void:
	for remote: int in _links.keys():
		_disconnect_peer(remote, true)
	_status = CONNECTION_DISCONNECTED
	_inbox.clear()
	_arriving.clear()


func _disconnect_peer(peer: int, _force: bool) -> void:
	if not _links.has(peer):
		return
	var other: LoopbackPeer = _link(peer)
	_links.erase(peer)
	_events.append([false, peer])
	if _id != 1:
		_status = CONNECTION_DISCONNECTED
	if other == null:
		return
	other._links.erase(_id)
	other._events.append([false, _id])
	if other._id != 1:
		other._status = CONNECTION_DISCONNECTED


func _get_unique_id() -> int:
	return _id


func _is_server() -> bool:
	return _id == 1


func _is_server_relay_supported() -> bool:
	return true


func _get_connection_status() -> ConnectionStatus:
	return _status


func _set_refuse_new_connections(enable: bool) -> void:
	_refusing = enable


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
	return _inbox.size()


func _get_packet_peer() -> int:
	return _inbox[0][0] if not _inbox.is_empty() else 0


func _get_packet_channel() -> int:
	return _inbox[0][1] if not _inbox.is_empty() else 0


func _get_packet_mode() -> TransferMode:
	return _inbox[0][2] if not _inbox.is_empty() else TRANSFER_MODE_RELIABLE


func _get_packet_script() -> PackedByteArray:
	if _inbox.is_empty():
		return PackedByteArray()
	var packet: Array = _inbox.pop_front()
	return packet[3]


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _status != CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	if drop_next_outgoing > 0 and _mode != TRANSFER_MODE_RELIABLE:
		drop_next_outgoing -= 1
		return OK
	if _target > 0:
		var other: LoopbackPeer = _link(_target)
		if other == null:
			return ERR_INVALID_PARAMETER
		other._deliver(_id, _channel, _mode, buffer)
		return OK
	# Broadcast (0) or everyone but one (-id).
	for remote: int in _links:
		var other: LoopbackPeer = _link(remote)
		if remote != -_target and other != null:
			other._deliver(_id, _channel, _mode, buffer)
	return OK


func _link(remote: int) -> LoopbackPeer:
	var ref: WeakRef = _links.get(remote)
	return ref.get_ref() as LoopbackPeer if ref != null else null


func _deliver(from: int, channel: int, mode: TransferMode, buffer: PackedByteArray) -> void:
	_arriving.append([from, channel, mode, buffer.duplicate(), latency])
