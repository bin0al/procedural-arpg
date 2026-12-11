class_name LoopbackTransport
extends NetTransport
## A NetTransport over LoopbackPeer: hosts and joiners in one process, for tests of
## session code (SessionNetwork) without sockets. Hosts are found by port alone, since
## a host doesn't know which of its addresses a join code will name.

static var _hosts: Dictionary[String, WeakRef] = {}

var address: String
var port: int
var peer: LoopbackPeer = null


func _init(at_address: String = "127.0.0.1", at_port: int = JoinCode.DEFAULT_PORT) -> void:
	address = at_address
	port = at_port


func host() -> Error:
	peer = LoopbackPeer.create_host()
	_hosts[_key()] = weakref(peer)
	session_code = _key()
	_emit_opened.call_deferred()
	return OK


func join() -> Error:
	var ref: WeakRef = _hosts.get(_key())
	var host_peer: LoopbackPeer = ref.get_ref() as LoopbackPeer if ref != null else null
	if host_peer == null or host_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return ERR_CANT_CONNECT
	peer = host_peer.connect_client()
	session_code = _key()
	_emit_opened.call_deferred()
	return OK


func close() -> void:
	if peer != null:
		peer.close()
		peer = null


func kind() -> String:
	return "Loopback"


func is_available() -> bool:
	return true


func _key() -> String:
	return str(port)


func _emit_opened() -> void:
	if peer != null:
		opened.emit(peer)
