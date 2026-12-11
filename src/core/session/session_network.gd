class_name SessionNetwork
extends Node
## Opens a GameSession to friends and joins friends' sessions (E4). A child of the
## session it serves; single-player is the OFFLINE state, and the session keeps
## running through every change:
##
## - open_to_friends(): the host's running session starts taking peers. A password is
##   made, the port is opened on the router (UPnP) where possible, and `join_code`
##   says how to reach it. close_to_friends() sends everyone home.
## - join(code): this machine's world is cleared and its local players ask the host for
##   characters. If the join fails, the host leaves or leave() is called, the session
##   goes back to single-player with the same local players (`ended`).
##
## Peers prove they have the code during Godot's connection handshake (SceneMultiplayer
## auth): the password and PROTOCOL_VERSION, so a different build is turned away with a
## reason instead of failing strangely later.
##
## Transports come from `make_transport` (role, JoinCode) -> NetTransport, ENet unless
## set otherwise; tests use LoopbackTransport. `make_port_mapper` likewise (null skips
## UPnP).

## A session the host opens or the joiner joins speaks this version of the protocol;
## bump it whenever messages or state encodings change.
const PROTOCOL_VERSION: int = 1
const AUTH_TIMEOUT: float = 5.0

enum State {OFFLINE, OPENING, HOSTING, JOINING, JOINED}
enum Refusal {NONE, WRONG_PASSWORD, WRONG_VERSION, MALFORMED}

const REFUSAL_REASONS: Dictionary[Refusal, String] = {
	Refusal.WRONG_PASSWORD: "the code's password doesn't match: ask for a fresh code",
	Refusal.WRONG_VERSION: "the host runs a different version of the game",
	Refusal.MALFORMED: "the host couldn't read this game's handshake",
}

signal state_changed(state: State)
## Hosting, and `join_code` is ready to share. `internet` is false when UPnP failed:
## the code then carries the local network address.
signal code_ready(code: String, internet: bool)
## A join didn't get in; the session stays single-player.
signal join_failed(reason: String)
## Left a joined session or lost its host; the session is single-player again.
signal ended(reason: String)

var state: State = State.OFFLINE
var join_code: String = ""
## Why UPnP failed, when it did.
var upnp_problem: String = ""
## The version this machine speaks (a setting so tests can fake an old build).
var protocol_version: int = PROTOCOL_VERSION
var make_transport: Callable = _default_transport
var make_port_mapper: Callable = _default_port_mapper

var _session: GameSession
var _transport: NetTransport = null
var _mapper: PortMapper = null
var _password: PackedByteArray = PackedByteArray()
var _port: int = JoinCode.DEFAULT_PORT
var _refusal: String = ""


func _ready() -> void:
	_session = get_parent() as GameSession
	assert(_session != null, "SessionNetwork must be a child of a GameSession")
	var api: SceneMultiplayer = multiplayer as SceneMultiplayer
	api.auth_callback = _on_auth
	api.auth_timeout = AUTH_TIMEOUT
	api.peer_authenticating.connect(_on_peer_authenticating)
	api.connected_to_server.connect(_on_connected)
	api.connection_failed.connect(_on_lost_host)
	api.server_disconnected.connect(_on_lost_host)


func _process(_delta: float) -> void:
	poll()


## Polls the transport and the port mapper. Runs every frame; tests call it directly.
func poll() -> void:
	if _transport != null:
		_transport.poll()
	if _mapper != null:
		_mapper.poll()


# --- Hosting ----------------------------------------------------------------------------

func open_to_friends(port: int = JoinCode.DEFAULT_PORT) -> Error:
	if state != State.OFFLINE:
		return ERR_ALREADY_IN_USE
	_port = port
	_password = JoinCode.new_password()
	var code: JoinCode = JoinCode.make("0.0.0.0", port, _password)
	var transport: NetTransport = make_transport.call(&"host", code)
	if transport == null or not transport.is_available():
		return ERR_UNAVAILABLE
	transport.opened.connect(_on_host_opened)
	var error: Error = transport.host()
	if error != OK:
		return error
	_transport = transport
	_set_state(State.OPENING)
	return OK


## Disconnects every friend; the host plays on alone.
func close_to_friends() -> void:
	if state != State.OPENING and state != State.HOSTING:
		return
	_session.drop_remote_peers()
	_go_offline()


func _on_host_opened(peer: MultiplayerPeer) -> void:
	multiplayer.multiplayer_peer = peer
	_mapper = make_port_mapper.call()
	if _mapper == null:
		upnp_problem = "UPnP is off"
		_publish(_local_address(), false)
		return
	_mapper.mapped.connect(func(address: String) -> void: _publish(address, true))
	_mapper.failed.connect(func(reason: String) -> void:
		upnp_problem = reason
		_publish(_local_address(), false))
	_mapper.start(_port)


func _publish(address: String, internet: bool) -> void:
	if state != State.OPENING:
		return
	join_code = JoinCode.make(address, _port, _password).encode()
	_set_state(State.HOSTING)
	code_ready.emit(join_code, internet)


## This machine's address on its local network, for when UPnP isn't there.
static func _local_address() -> String:
	for address: String in IP.get_local_addresses():
		var octets: PackedStringArray = address.split(".")
		if octets.size() != 4:
			continue
		var a: int = int(octets[0])
		var b: int = int(octets[1])
		if a == 10 or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31):
			return address
	return "127.0.0.1"


# --- Joining ----------------------------------------------------------------------------

func join(code_text: String) -> Error:
	if state != State.OFFLINE:
		return ERR_ALREADY_IN_USE
	var code: JoinCode = JoinCode.decode(code_text)
	if code == null:
		return ERR_INVALID_DATA
	var transport: NetTransport = make_transport.call(&"join", code)
	if transport == null or not transport.is_available():
		return ERR_UNAVAILABLE
	_password = code.password
	_refusal = ""
	transport.opened.connect(_on_join_opened)
	var error: Error = transport.join()
	if error != OK:
		return error
	_transport = transport
	_session.prepare_to_join()
	_set_state(State.JOINING)
	return OK


## Leaves the joined session (or gives up joining) and plays on alone.
func leave() -> void:
	if state == State.JOINING or state == State.JOINED:
		_end(join_failed if state == State.JOINING else ended, "left the session")


func _on_join_opened(peer: MultiplayerPeer) -> void:
	multiplayer.multiplayer_peer = peer


func _on_connected() -> void:
	if state == State.JOINING:
		_set_state(State.JOINED)


func _on_lost_host() -> void:
	if state == State.JOINING:
		_end(join_failed, _refusal if not _refusal.is_empty() else "couldn't reach the host")
	elif state == State.JOINED:
		_end(ended, "the host left")


func _end(event: Signal, reason: String) -> void:
	if state == State.OFFLINE:
		return
	_go_offline()
	_session.go_offline()
	event.emit(reason)


# --- Handshake --------------------------------------------------------------------------

func _on_peer_authenticating(peer: int) -> void:
	if peer != 1 or state != State.JOINING:
		return
	var hello: StreamPeerBuffer = StreamPeerBuffer.new()
	hello.put_u32(protocol_version)
	hello.put_data(_password)
	(multiplayer as SceneMultiplayer).send_auth(1, hello.data_array)


func _on_auth(peer: int, data: PackedByteArray) -> void:
	var api: SceneMultiplayer = multiplayer as SceneMultiplayer
	if peer == 1:
		# The host's answer to our hello.
		var refusal: Refusal = data[0] as Refusal if data.size() == 1 else Refusal.MALFORMED
		if refusal == Refusal.NONE:
			api.complete_auth(1)
		else:
			_refusal = REFUSAL_REASONS.get(refusal, "refused")
			# Not from inside SceneMultiplayer's poll: closing the peer there isn't safe.
			_end.call_deferred(join_failed, _refusal)
		return
	var refusal: Refusal = Refusal.NONE
	if data.size() != 4 + JoinCode.PASSWORD_BYTES:
		refusal = Refusal.MALFORMED
	else:
		var hello: StreamPeerBuffer = StreamPeerBuffer.new()
		hello.data_array = data
		if hello.get_u32() != protocol_version:
			refusal = Refusal.WRONG_VERSION
		elif data.slice(4) != _password or state != State.HOSTING:
			refusal = Refusal.WRONG_PASSWORD
	api.send_auth(peer, PackedByteArray([refusal]))
	if refusal == Refusal.NONE:
		api.complete_auth(peer)
	# A refused peer is dropped by the auth timeout, after our answer has gone out.


# --- Internals --------------------------------------------------------------------------

func _go_offline() -> void:
	# OFFLINE first, so the disconnect signals swapping the peer raises are ignored.
	state = State.OFFLINE
	if _mapper != null:
		_mapper.close()
		_mapper = null
	if _transport != null:
		_transport.close()
		_transport = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	join_code = ""
	_password = PackedByteArray()
	state_changed.emit(state)


func _set_state(next: State) -> void:
	if next == state:
		return
	state = next
	state_changed.emit(state)


static func _default_transport(role: StringName, code: JoinCode) -> NetTransport:
	return EnetTransport.new(code.address if role == &"join" else "0.0.0.0", code.port)


static func _default_port_mapper() -> PortMapper:
	var mapper: PortMapper = PortMapper.new()
	return mapper if mapper.is_available() else null
