class_name MixedHostTransport
extends NetTransport
## Hosts one session on several transports at once, e.g. ENet for desktop friends and
## WebRTC for browsers, by merging their peers in a MultiplexPeer. Host only: each
## joiner uses the one transport its platform has.

var parts: Array[NetTransport]

var _peers: Dictionary[int, MultiplayerPeer] = {}


func _init(transports: Array[NetTransport]) -> void:
	parts = transports


func host() -> Error:
	for index: int in parts.size():
		var part: NetTransport = parts[index]
		part.opened.connect(_on_part_opened.bind(index))
		part.failed.connect(_on_part_failed.bind(index))
		var error: Error = part.host()
		if error != OK:
			close()
			return error
	return OK


func poll() -> void:
	for part: NetTransport in parts:
		part.poll()


func close() -> void:
	for part: NetTransport in parts:
		part.close()
	_peers.clear()


func kind() -> String:
	var kinds: PackedStringArray = []
	for part: NetTransport in parts:
		kinds.append(part.kind())
	return " + ".join(kinds)


func is_available() -> bool:
	for part: NetTransport in parts:
		if not part.is_available():
			return false
	return true


func _on_part_opened(peer: MultiplayerPeer, index: int) -> void:
	_peers[index] = peer
	if _peers.size() < parts.size():
		return
	var peers: Array[MultiplayerPeer] = []
	var codes: PackedStringArray = []
	for part_index: int in parts.size():
		peers.append(_peers[part_index])
		codes.append(parts[part_index].session_code)
	session_code = " / ".join(codes)
	opened.emit(MultiplexPeer.new(peers))


func _on_part_failed(reason: String, index: int) -> void:
	failed.emit("%s: %s" % [parts[index].kind(), reason])
