class_name WebRtcTransport
extends NetTransport
## WebRTC data channels, introduced through the signaling server in tools/signaling.
## Browsers have WebRTC built in; desktop needs the webrtc-native GDExtension (Q11).
## Star topology: each joiner connects only to the host, and the MultiplayerAPI's
## server relay carries joiner-to-joiner traffic, as with ENet.

const DEFAULT_SIGNALING_URL: String = "ws://127.0.0.1:24600"
const HOST_ID: int = 1
## The class webrtc-native registers as the desktop implementation.
const NATIVE_CLASS: StringName = &"WebRTCLibPeerConnection"

var signaling_url: String
## Lobby code. Empty when hosting lets the server pick one; required to join.
var lobby: String
## RTCPeerConnection configuration, e.g. {"iceServers": [{"urls": ["stun:host:3478"]}]}.
## Empty is enough on one machine or a LAN.
var ice_config: Dictionary
## Last signaling or connection event, for dev UIs.
var status: String = ""

var _socket: WebSocketPeer
var _socket_state: WebSocketPeer.State = WebSocketPeer.STATE_CLOSED
var _peer: WebRTCMultiplayerPeer
var _hosting: bool = false
var _opened: bool = false


func _init(url: String = DEFAULT_SIGNALING_URL, lobby_code: String = "", ice: Dictionary = {}) -> void:
	signaling_url = url
	lobby = lobby_code
	ice_config = ice


func host() -> Error:
	_hosting = true
	return _connect_signaling()


func join() -> Error:
	if lobby.is_empty():
		return ERR_INVALID_PARAMETER
	_hosting = false
	return _connect_signaling()


func poll() -> void:
	if _socket == null:
		return
	_socket.poll()
	var state: WebSocketPeer.State = _socket.get_ready_state()
	if state != _socket_state:
		_socket_state = state
		if state == WebSocketPeer.STATE_OPEN:
			status = "signaling connected"
			_send({"type": "host", "lobby": lobby} if _hosting else {"type": "join", "lobby": lobby})
		elif state == WebSocketPeer.STATE_CLOSED:
			var reason: String = "signaling closed (%d %s)" % [_socket.get_close_code(), _socket.get_close_reason()]
			status = reason
			_socket = null
			# Once peers are connected the session carries on without signaling; a host
			# just can't take new joiners.
			if not _opened:
				failed.emit(reason)
			return
	# _handle can end the session (failed -> close), which drops the socket.
	while _socket != null and _socket.get_available_packet_count() > 0:
		var parsed: Variant = JSON.parse_string(_socket.get_packet().get_string_from_utf8())
		if parsed is Dictionary:
			_handle(parsed)


func close() -> void:
	if _socket != null:
		_socket.close()
		_socket = null
	if _peer != null:
		_peer.close()
		_peer = null


func kind() -> String:
	return "WebRTC"


func is_available() -> bool:
	return OS.has_feature("web") or ClassDB.class_exists(NATIVE_CLASS)


func _connect_signaling() -> Error:
	if not is_available():
		return ERR_UNAVAILABLE
	_socket = WebSocketPeer.new()
	_socket_state = WebSocketPeer.STATE_CONNECTING
	status = "connecting to %s" % signaling_url
	return _socket.connect_to_url(signaling_url)


func _handle(message: Dictionary) -> void:
	var type: String = str(message.get("type", ""))
	match type:
		"hosted":
			lobby = str(message.lobby)
			session_code = lobby
			_peer = WebRTCMultiplayerPeer.new()
			_peer.create_server()
			_open("hosting lobby %s" % lobby)
		"joined":
			lobby = str(message.lobby)
			session_code = lobby
			_peer = WebRTCMultiplayerPeer.new()
			_peer.create_client(int(message.id))
			_add_connection(HOST_ID)
			_open("joined lobby %s as %d" % [lobby, int(message.id)])
		"peer_joined":
			var connection: WebRTCPeerConnection = _add_connection(int(message.id))
			if connection != null:
				connection.create_offer()
		"peer_left":
			var id: int = int(message.id)
			if _peer != null and _peer.has_peer(id):
				_peer.remove_peer(id)
		"offer", "answer":
			var connection: WebRTCPeerConnection = _connection(int(message.from))
			if connection != null:
				connection.set_remote_description(type, str(message.sdp))
		"candidate":
			var connection: WebRTCPeerConnection = _connection(int(message.from))
			if connection != null:
				connection.add_ice_candidate(str(message.media), int(message.index), str(message.name))
		"lobby_closed":
			status = "host closed the lobby"
			failed.emit(status)
		"error":
			status = "signaling error: %s" % message.get("message", "")
			if not _opened:
				failed.emit(status)
			else:
				push_warning(status)


func _open(message: String) -> void:
	status = message
	_opened = true
	opened.emit(_peer)


func _add_connection(id: int) -> WebRTCPeerConnection:
	var connection: WebRTCPeerConnection = WebRTCPeerConnection.new()
	if connection.initialize(ice_config) != OK:
		status = "WebRTC peer connection failed to initialize"
		failed.emit(status)
		return null
	connection.session_description_created.connect(_on_session_description.bind(id))
	connection.ice_candidate_created.connect(_on_ice_candidate.bind(id))
	_peer.add_peer(connection, id)
	return connection


func _connection(id: int) -> WebRTCPeerConnection:
	if _peer == null or not _peer.has_peer(id):
		return null
	return _peer.get_peer(id).connection as WebRTCPeerConnection


func _on_session_description(type: String, sdp: String, id: int) -> void:
	var connection: WebRTCPeerConnection = _connection(id)
	if connection == null:
		return
	connection.set_local_description(type, sdp)
	_send({"type": type, "to": id, "sdp": sdp})


func _on_ice_candidate(media: String, index: int, candidate_name: String, id: int) -> void:
	_send({"type": "candidate", "to": id, "media": media, "index": index, "name": candidate_name})


func _send(message: Dictionary) -> void:
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.send_text(JSON.stringify(message))
