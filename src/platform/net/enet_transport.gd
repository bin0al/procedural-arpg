class_name EnetTransport
extends NetTransport
## Direct UDP links over ENet. Desktop only: a browser can't open UDP sockets. The host
## needs a port others can reach: SessionNetwork opens one with PortMapper (UPnP).

const DEFAULT_PORT: int = 24500

## Where joiners connect. A host binds every interface and only reports this back in
## session_code.
var address: String
var port: int
var max_clients: int

var _peer: ENetMultiplayerPeer


func _init(host_address: String = "127.0.0.1", host_port: int = DEFAULT_PORT, client_limit: int = 15) -> void:
	address = host_address
	port = host_port
	max_clients = client_limit


func host() -> Error:
	_peer = ENetMultiplayerPeer.new()
	var error: Error = _peer.create_server(port, max_clients)
	if error != OK:
		_peer = null
		return error
	session_code = "%s:%d" % [address, port]
	_emit_opened.call_deferred()
	return OK


func join() -> Error:
	_peer = ENetMultiplayerPeer.new()
	var error: Error = _peer.create_client(address, port)
	if error != OK:
		_peer = null
		return error
	session_code = "%s:%d" % [address, port]
	_emit_opened.call_deferred()
	return OK


func close() -> void:
	if _peer != null:
		_peer.close()
		_peer = null


func kind() -> String:
	return "ENet"


func is_available() -> bool:
	return not OS.has_feature("web")


func _emit_opened() -> void:
	if _peer != null:
		opened.emit(_peer)
