class_name PortMapper
extends RefCounted
## Opens a UDP port on the home router with UPnP, so friends can reach a desktop host
## over the internet (E4), and finds the router's public address for the join code.
## Discovery takes a few seconds, so it runs on a thread; poll() reports the result on
## the caller's thread. Desktop only: browsers can't open ports. The UPNP class is looked
## up at run time, so builds without Godot's upnp module (web) still load this script.

## The port is open; friends reach it at `external_address`.
signal mapped(external_address: String)
## No UPnP router, or it refused. Friends on the same network can still join.
signal failed(reason: String)

const DISCOVER_TIMEOUT_MS: int = 2000
## The mapping expires on its own after this long, so a crashed game doesn't leave the
## port open. Routers that only take permanent mappings get one, removed on close().
const LEASE_SECONDS: int = 7200

var port: int = 0
var external_address: String = ""

var _thread: Thread = null
var _mutex: Mutex = Mutex.new()
## Set by the thread: [ok, address or reason].
var _result: Array = []
var _upnp: Object = null


func is_available() -> bool:
	return not OS.has_feature("web") and ClassDB.class_exists(&"UPNP")


func start(udp_port: int) -> void:
	port = udp_port
	if not is_available():
		failed.emit.call_deferred("UPnP isn't available on this platform")
		return
	_thread = Thread.new()
	_thread.start(_map)


## Emits mapped or failed once the thread is done. Call every frame while mapping.
func poll() -> void:
	if _thread == null:
		return
	_mutex.lock()
	var result: Array = _result
	_mutex.unlock()
	if result.is_empty():
		return
	_thread.wait_to_finish()
	_thread = null
	if result[0]:
		external_address = result[1]
		mapped.emit(external_address)
	else:
		failed.emit(result[1])


func is_busy() -> bool:
	return _thread != null


## Closes the port again. Blocks briefly; call when the session closes or the game quits.
func close() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	if _upnp != null and not external_address.is_empty():
		_upnp.call(&"delete_port_mapping", port, "UDP")
	_upnp = null
	external_address = ""


func _map() -> void:
	var upnp: Object = ClassDB.instantiate(&"UPNP")
	var success: int = ClassDB.class_get_integer_constant(&"UPNP", &"UPNP_RESULT_SUCCESS")
	var permanent_only: int = ClassDB.class_get_integer_constant(&"UPNP", &"UPNP_RESULT_ONLY_PERMANENT_LEASE_SUPPORTED")
	var outcome: Array = [false, ""]
	var error: int = upnp.call(&"discover", DISCOVER_TIMEOUT_MS)
	var gateway: Object = upnp.call(&"get_gateway")
	if error != success or gateway == null or not gateway.call(&"is_valid_gateway"):
		outcome[1] = "no UPnP router found"
	else:
		var description: String = str(ProjectSettings.get_setting("application/config/name", "game"))
		error = upnp.call(&"add_port_mapping", port, port, description, "UDP", LEASE_SECONDS)
		if error == permanent_only:
			error = upnp.call(&"add_port_mapping", port, port, description, "UDP", 0)
		if error != success:
			outcome[1] = "the router refused the port mapping (%d)" % error
		else:
			var address: String = upnp.call(&"query_external_address")
			if address.is_empty():
				upnp.call(&"delete_port_mapping", port, "UDP")
				outcome[1] = "the router didn't report a public address"
			else:
				outcome = [true, address]
				_upnp = upnp
	_mutex.lock()
	_result = outcome
	_mutex.unlock()
