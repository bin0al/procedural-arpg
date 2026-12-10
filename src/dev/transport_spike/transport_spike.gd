extends Node3D
## E2 transport spike (throwaway; answers Q11). Each player moves a capsule; the session
## runs host-authoritative through whichever NetTransport opened it. Clients send a move
## intent every physics tick, the host simulates and broadcasts 30 Hz snapshots, and
## both sides ping each other four times a second to measure round trips. The code
## below the transport talks only to the MultiplayerAPI.
##
## Desktop: godot --path . res://src/dev/transport_spike/transport_spike.tscn -- [options]
## Browser: export the "Web (transport spike)" preset and pass the options as a query
## string, e.g. index.html?join=webrtc&lobby=TEST&bot
##
## Options:
##   --host=enet|webrtc|mixed, --join=enet|webrtc
##   --address=127.0.0.1 --port=24500                      ENet
##   --signal=ws://127.0.0.1:24600 --lobby=CODE --stun=URL  WebRTC
##   --bot          adds a local player that walks by itself
##   --duration=S   measure for S seconds once connected, then report
##   --warmup=S     seconds between connecting and measuring (default 2)
##   --stats=PATH   write the report as JSON (desktop; the web build sets
##                  window.spikeStats and logs it instead)
##   --shot=PATH    save a screenshot when reporting
##   --quit         quit after reporting
##   --linger=S     with --quit, stay connected S more seconds first
## Without --host or --join a menu offers the same choices. Any key or controller button
## from a device without a player adds a local player.

const SNAPSHOT_EVERY: int = 2
const PING_INTERVAL: float = 0.25
const ARENA_HALF: float = 9.0
const SPEED: float = 5.0
## Slots per peer in a player key; LocalPlayers uses 0-3, the bot the last one.
const SLOTS: int = 16
const BOT_SLOT: int = SLOTS - 1
const SNAPSHOT_ENTRY_BYTES: int = 16
## Browser only: records every RTCPeerConnection the engine makes, so the page can read
## WebRTC wire counters and ICE round trips from getStats(). spikeSnapWire(label) stores
## a snapshot in window.spikeWire[label].
const WEB_INSTRUMENTATION: String = """
(function () {
	if (window.spikePeerConnections) return;
	window.spikePeerConnections = [];
	window.spikeWire = {};
	const Original = window.RTCPeerConnection;
	window.RTCPeerConnection = function (...args) {
		const pc = new Original(...args);
		window.spikePeerConnections.push(pc);
		return pc;
	};
	window.RTCPeerConnection.prototype = Original.prototype;
	window.spikeSnapWire = async function (label) {
		const out = { t: performance.now(), bytesSent: 0, bytesReceived: 0, packetsSent: 0, packetsReceived: 0, iceRttMs: [] };
		for (const pc of window.spikePeerConnections) {
			const stats = await pc.getStats();
			stats.forEach((s) => {
				if (s.type === "transport") {
					out.bytesSent += s.bytesSent || 0;
					out.bytesReceived += s.bytesReceived || 0;
					out.packetsSent += s.packetsSent || 0;
					out.packetsReceived += s.packetsReceived || 0;
				}
				if (s.type === "candidate-pair" && s.nominated && s.currentRoundTripTime !== undefined) {
					out.iceRttMs.push(s.currentRoundTripTime * 1000);
				}
			});
		}
		window.spikeWire[label] = out;
	};
})();
"""

var _options: Dictionary[String, String] = {}
var _transport: NetTransport
var _peer: MultiplexPeer
var _hosting: bool = false
var _router: LocalInputRouter

## Player key (peer * SLOTS + slot) -> position on the floor. Authoritative on the
## host; the latest snapshot on a client.
var _positions: Dictionary[int, Vector2] = {}
## Host only: the latest move intent per player key.
var _intents: Dictionary[int, Vector2] = {}
var _avatars: Dictionary[int, Node3D] = {}
var _tick: int = 0
var _ping_timer: float = 0.0

var _status: String = "offline"
var _join_started_usec: int = 0
var _connected_usec: int = 0
var _connect_ms: float = -1.0
var _measuring: bool = false
var _reported: bool = false
var _measure_start_usec: int = 0
var _measure_frames: int = 0
var _start_counters: Dictionary[String, int] = {}
## Remote peer -> round trips (ms) seen while measuring; and the latest one.
var _rtt_samples: Dictionary[int, PackedFloat32Array] = {}
var _last_rtt: Dictionary[int, float] = {}
## ENet's own wire counters (protocol headers included, UDP/IP not).
var _wire_total: Dictionary[String, float] = {"sent": 0.0, "received": 0.0, "sent_packets": 0.0, "received_packets": 0.0}
var _wire_at_start: Dictionary = {}
var _second_timer: float = 0.0
var _rates: Dictionary[String, float] = {}
var _previous_counters: Dictionary[String, float] = {}

var _menu: PanelContainer
var _fields: Dictionary[String, LineEdit] = {}
var _hud: Label


func _ready() -> void:
	_options = _read_options()
	if OS.has_feature("web"):
		JavaScriptBridge.eval(WEB_INSTRUMENTATION, true)
	GameActions.install()
	_router = LocalInputRouter.new(LocalPlayers.new(GameActions.all(), 4))
	add_child(_router)
	_router.unclaimed_input.connect(_on_unclaimed_input)
	_build_world()
	_build_ui()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	if _options.has("host"):
		_start(true, _options["host"])
	elif _options.has("join"):
		_start(false, _options["join"])


func _process(delta: float) -> void:
	# A local reference keeps the transport alive if polling ends the session.
	var transport: NetTransport = _transport
	if transport != null:
		transport.poll()
	_ping_timer += delta
	if _ping_timer >= PING_INTERVAL:
		_ping_timer = 0.0
		_send_pings()
	_second_timer += delta
	if _second_timer >= 1.0:
		_update_rates(_second_timer)
		_second_timer = 0.0
	_update_measurement()
	_sync_avatars(delta)
	_hud.text = _hud_text()


func _physics_process(delta: float) -> void:
	var local: Dictionary[int, Vector2] = _local_intents()
	if _is_client():
		if _is_connected():
			for slot: int in local:
				_intent.rpc_id(1, slot, local[slot])
		return
	var me: int = multiplayer.get_unique_id()
	for slot: int in local:
		_intents[_key(me, slot)] = local[slot]
	for key: int in _intents:
		var position_now: Vector2 = _positions.get(key, _spawn_point(key))
		position_now += _intents[key] * SPEED * delta
		_positions[key] = position_now.clamp(Vector2(-ARENA_HALF, -ARENA_HALF), Vector2(ARENA_HALF, ARENA_HALF))
	_tick += 1
	if _tick % SNAPSHOT_EVERY == 0 and _is_connected() and not multiplayer.get_peers().is_empty():
		_snapshot.rpc(_encode_snapshot())


# --- Session -----------------------------------------------------------------------


func _start(hosting: bool, kind: String) -> void:
	_close_transport()
	_hosting = hosting
	_transport = _make_transport(hosting, kind)
	if _transport == null:
		_fail("can't %s over '%s'" % ["host" if hosting else "join", kind])
		return
	if not _transport.is_available():
		_fail("%s isn't available on this platform" % _transport.kind())
		return
	_transport.opened.connect(_on_transport_opened)
	_transport.failed.connect(_fail, CONNECT_DEFERRED)
	_join_started_usec = Time.get_ticks_usec()
	var error: Error = _transport.host() if hosting else _transport.join()
	if error != OK:
		_fail("%s %s failed: %s" % [_transport.kind(), "host" if hosting else "join", error_string(error)])
		return
	_status = "%s %s..." % ["hosting" if hosting else "joining", _transport.kind()]
	_menu.visible = false
	get_window().title = "Transport spike: %s %s" % ["host" if hosting else "join", _transport.kind()]


func _make_transport(hosting: bool, kind: String) -> NetTransport:
	var address: String = _option("address", "127.0.0.1")
	var port: int = int(_option("port", str(EnetTransport.DEFAULT_PORT)))
	var url: String = _option("signal", WebRtcTransport.DEFAULT_SIGNALING_URL)
	var lobby: String = _option("lobby", "")
	var ice: Dictionary = {}
	if _options.has("stun"):
		ice = {"iceServers": [{"urls": [_options["stun"]]}]}
	match kind:
		"enet":
			return EnetTransport.new(address, port)
		"webrtc":
			return WebRtcTransport.new(url, lobby, ice)
		"mixed":
			if hosting:
				var parts: Array[NetTransport] = [EnetTransport.new(address, port), WebRtcTransport.new(url, lobby, ice)]
				return MixedHostTransport.new(parts)
	return null


func _on_transport_opened(opened_peer: MultiplayerPeer) -> void:
	# Every transport is wrapped, so traffic is counted the same way on all of them.
	_peer = opened_peer as MultiplexPeer
	if _peer == null:
		var subs: Array[MultiplayerPeer] = [opened_peer]
		_peer = MultiplexPeer.new(subs)
	multiplayer.multiplayer_peer = _peer
	if _hosting:
		_status = "hosting %s at %s" % [_transport.kind(), _transport.session_code]
		_on_connected()
	else:
		_positions.clear()
		_intents.clear()
		_status = "connecting over %s..." % _transport.kind()


func _on_connected_to_server() -> void:
	_status = "connected to host over %s (%s)" % [_transport.kind(), _transport.session_code]
	_on_connected()


func _on_connected() -> void:
	_connected_usec = Time.get_ticks_usec()
	_connect_ms = (_connected_usec - _join_started_usec) / 1000.0
	_pop_wire_stats()


# Deferred: the MultiplayerAPI is mid-poll when it emits these.
func _on_connection_failed() -> void:
	_fail.call_deferred("connection failed")


func _on_server_disconnected() -> void:
	_fail.call_deferred("host left")


func _fail(reason: String) -> void:
	_status = reason
	print("transport spike: ", reason)
	_close_transport()
	_menu.visible = true


func _close_transport() -> void:
	if _transport != null:
		_transport.close()
		_transport = null
	_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_connected_usec = 0
	_positions.clear()
	_intents.clear()
	_last_rtt.clear()


func _on_peer_connected(id: int) -> void:
	print("transport spike: peer %d connected" % id)


func _on_peer_disconnected(id: int) -> void:
	print("transport spike: peer %d disconnected" % id)
	_last_rtt.erase(id)
	for key: int in _positions.keys():
		if _peer_of(key) == id:
			_positions.erase(key)
			_intents.erase(key)


func _is_client() -> bool:
	return _peer != null and not _hosting


func _is_connected() -> bool:
	return _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and _connected_usec > 0


# --- Replication -------------------------------------------------------------------


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _intent(slot: int, move: Vector2) -> void:
	if not multiplayer.is_server() or slot < 0 or slot >= SLOTS:
		return
	_intents[_key(multiplayer.get_remote_sender_id(), slot)] = move.limit_length(1.0)


@rpc("authority", "call_remote", "unreliable_ordered")
func _snapshot(data: PackedByteArray) -> void:
	_positions.clear()
	var offset: int = 4
	while offset + SNAPSHOT_ENTRY_BYTES <= data.size():
		_positions[data.decode_s64(offset)] = Vector2(data.decode_float(offset + 8), data.decode_float(offset + 12))
		offset += SNAPSHOT_ENTRY_BYTES


@rpc("any_peer", "call_remote", "unreliable")
func _ping(sent_usec: int) -> void:
	_pong.rpc_id(multiplayer.get_remote_sender_id(), sent_usec)


@rpc("any_peer", "call_remote", "unreliable")
func _pong(sent_usec: int) -> void:
	var rtt: float = (Time.get_ticks_usec() - sent_usec) / 1000.0
	var from: int = multiplayer.get_remote_sender_id()
	_last_rtt[from] = rtt
	if _measuring:
		# Packed arrays are values: append to a copy and store it back.
		var samples: PackedFloat32Array = _rtt_samples.get(from, PackedFloat32Array())
		samples.append(rtt)
		_rtt_samples[from] = samples


func _send_pings() -> void:
	if not _is_connected():
		return
	if _hosting:
		if not multiplayer.get_peers().is_empty():
			_ping.rpc(Time.get_ticks_usec())
	else:
		_ping.rpc_id(1, Time.get_ticks_usec())


func _encode_snapshot() -> PackedByteArray:
	var data: PackedByteArray = PackedByteArray()
	data.resize(4 + _positions.size() * SNAPSHOT_ENTRY_BYTES)
	data.encode_u32(0, _tick)
	var offset: int = 4
	for key: int in _positions:
		data.encode_s64(offset, key)
		data.encode_float(offset + 8, _positions[key].x)
		data.encode_float(offset + 12, _positions[key].y)
		offset += SNAPSHOT_ENTRY_BYTES
	return data


func _local_intents() -> Dictionary[int, Vector2]:
	var intents: Dictionary[int, Vector2] = {}
	for player: PlayerInput in _router.players.players():
		intents[player.slot] = player.vector(GameActions.MOVE_LEFT, GameActions.MOVE_RIGHT, GameActions.MOVE_UP, GameActions.MOVE_DOWN)
	if _options.has("bot"):
		var t: float = Time.get_ticks_msec() / 1000.0
		var phase: float = float(multiplayer.get_unique_id() % 1000)
		intents[BOT_SLOT] = Vector2(cos(t * 0.9 + phase), sin(t * 1.3 + phase))
	return intents


func _on_unclaimed_input(device: int, event: InputEvent) -> void:
	if event.is_pressed() and not event is InputEventMouseMotion:
		_router.players.join(device, Input.get_joy_guid(device) if device >= 0 else "")


static func _key(peer_id: int, slot: int) -> int:
	return peer_id * SLOTS + slot


@warning_ignore("integer_division")
static func _peer_of(key: int) -> int:
	return key / SLOTS


static func _spawn_point(key: int) -> Vector2:
	var angle: float = float(key % 360) * TAU / 360.0
	return Vector2(cos(angle), sin(angle)) * 3.0


# --- Measurement -------------------------------------------------------------------


func _update_measurement() -> void:
	if _connected_usec == 0 or _reported:
		return
	if _measuring:
		_measure_frames += 1
	var since_connect: float = (Time.get_ticks_usec() - _connected_usec) / 1000000.0
	if not _measuring and since_connect >= float(_option("warmup", "2")):
		_measuring = true
		_measure_start_usec = Time.get_ticks_usec()
		_measure_frames = 0
		_rtt_samples.clear()
		_start_counters = _app_counters()
		_pop_wire_stats()
		_wire_at_start = _wire_total.duplicate()
		_snap_web_wire("start")
	if _measuring and _options.has("duration"):
		if (Time.get_ticks_usec() - _measure_start_usec) / 1000000.0 >= float(_options["duration"]):
			_finish()


func _finish() -> void:
	_reported = true
	_snap_web_wire("end")
	var report: Dictionary = _report()
	var text: String = JSON.stringify(report, "  ")
	print("SPIKE_STATS ", JSON.stringify(report))
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.spikeStats = %s;" % JSON.stringify(report), true)
	if _options.has("stats"):
		var file: FileAccess = FileAccess.open(_options["stats"], FileAccess.WRITE)
		if file != null:
			file.store_string(text)
			file.close()
	if _options.has("shot"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_options["shot"])
	if _options.has("quit"):
		await get_tree().create_timer(float(_option("linger", "0"))).timeout
		_close_transport()
		get_tree().quit()


func _report() -> Dictionary:
	var seconds: float = (Time.get_ticks_usec() - _measure_start_usec) / 1000000.0
	var counters: Dictionary[String, int] = _app_counters()
	_pop_wire_stats()
	var rtt: Dictionary = {}
	for id: int in _rtt_samples:
		rtt[str(id)] = _summarize(_rtt_samples[id])
	var report: Dictionary = {
		"role": "host" if _hosting else "client",
		"transport": _transport.kind() if _transport != null else "none",
		"platform": OS.get_name(),
		"unique_id": multiplayer.get_unique_id(),
		"connect_ms": snappedf(_connect_ms, 0.1),
		"seconds": snappedf(seconds, 0.01),
		"fps": snappedf(_measure_frames / seconds, 0.1),
		"players": _positions.size(),
		"peers": multiplayer.get_peers().size(),
		"rtt_ms": rtt,
		"app_per_s": {},
		"enet_wire_per_s": {},
		"enet_rtt_ms": _enet_rtts(),
	}
	for counter: String in counters:
		report["app_per_s"][counter] = snappedf((counters[counter] - _start_counters.get(counter, 0)) / seconds, 0.1)
	if _enet() != null:
		for counter: String in _wire_total:
			report["enet_wire_per_s"][counter] = snappedf((_wire_total[counter] - _wire_at_start.get(counter, 0.0)) / seconds, 0.1)
	return report


static func _summarize(samples: PackedFloat32Array) -> Dictionary:
	var sorted: PackedFloat32Array = samples.duplicate()
	sorted.sort()
	var count: int = sorted.size()
	if count == 0:
		return {"n": 0}
	var total: float = 0.0
	for sample: float in sorted:
		total += sample
	return {
		"n": count,
		"min": snappedf(sorted[0], 0.01),
		"p50": snappedf(sorted[count >> 1], 0.01),
		"p95": snappedf(sorted[mini(count - 1, int(count * 0.95))], 0.01),
		"max": snappedf(sorted[count - 1], 0.01),
		"mean": snappedf(total / count, 0.01),
	}


func _snap_web_wire(label: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.spikeSnapWire('%s');" % label, true)


func _app_counters() -> Dictionary[String, int]:
	var counters: Dictionary[String, int] = {}
	if _peer != null:
		counters["sent"] = _peer.bytes_sent
		counters["received"] = _peer.bytes_received
		counters["sent_packets"] = _peer.packets_sent
		counters["received_packets"] = _peer.packets_received
	return counters


func _enet() -> ENetMultiplayerPeer:
	if _peer == null:
		return null
	for sub: MultiplayerPeer in _peer.sub_peers():
		var enet: ENetMultiplayerPeer = sub as ENetMultiplayerPeer
		if enet != null and enet.get_host() != null:
			return enet
	return null


## ENet's statistics reset when read, so they are accumulated here.
func _pop_wire_stats() -> void:
	var enet: ENetMultiplayerPeer = _enet()
	if enet == null:
		return
	var host: ENetConnection = enet.get_host()
	_wire_total["sent"] += host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
	_wire_total["received"] += host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA)
	_wire_total["sent_packets"] += host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_PACKETS)
	_wire_total["received_packets"] += host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_PACKETS)


func _enet_rtts() -> Dictionary:
	var rtts: Dictionary = {}
	var enet: ENetMultiplayerPeer = _enet()
	if enet == null:
		return rtts
	for id: int in multiplayer.get_peers():
		if _peer.route(id) == enet:
			rtts[str(id)] = enet.get_peer(id).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)
	return rtts


func _update_rates(seconds: float) -> void:
	_pop_wire_stats()
	var now: Dictionary[String, float] = {}
	for counter: String in _app_counters():
		now["app_" + counter] = float(_app_counters()[counter])
	for counter: String in _wire_total:
		now["wire_" + counter] = _wire_total[counter]
	for counter: String in now:
		_rates[counter] = (now[counter] - _previous_counters.get(counter, now[counter])) / seconds
	_previous_counters = now
	_rates["fps"] = Engine.get_frames_per_second()


# --- Presentation ------------------------------------------------------------------


func _sync_avatars(delta: float) -> void:
	for key: int in _avatars.keys():
		if not _positions.has(key):
			_avatars[key].queue_free()
			_avatars.erase(key)
	var blend: float = 1.0 if not _is_client() else 1.0 - exp(-20.0 * delta)
	for key: int in _positions:
		var avatar: Node3D = _avatars.get(key)
		if avatar == null:
			avatar = _make_avatar(key)
			_avatars[key] = avatar
			avatar.position = Vector3(_positions[key].x, 0.0, _positions[key].y)
		var target: Vector3 = Vector3(_positions[key].x, 0.0, _positions[key].y)
		avatar.position = avatar.position.lerp(target, blend)


func _make_avatar(key: int) -> Node3D:
	var avatar: Node3D = Node3D.new()
	var body: MeshInstance3D = MeshInstance3D.new()
	var capsule: CapsuleMesh = CapsuleMesh.new()
	capsule.radius = 0.4
	capsule.height = 1.6
	body.mesh = capsule
	body.position.y = 0.8
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color.from_hsv(fmod(float(_peer_of(key) % 9973) * 0.618034, 1.0), 0.65, 0.95)
	body.material_override = material
	avatar.add_child(body)
	var label: Label3D = Label3D.new()
	var slot: int = key % SLOTS
	label.text = "%d/%s" % [_peer_of(key), "bot" if slot == BOT_SLOT else str(slot)]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.0
	label.font_size = 48
	label.pixel_size = 0.01
	label.outline_size = 8
	avatar.add_child(label)
	add_child(avatar)
	return avatar


func _build_world() -> void:
	var environment: WorldEnvironment = WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.09, 0.1, 0.12)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.6, 0.65, 0.75)
	add_child(environment)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, -30.0, 0.0)
	add_child(sun)
	var floor_mesh: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(ARENA_HALF * 2.0 + 1.0, ARENA_HALF * 2.0 + 1.0)
	floor_mesh.mesh = plane
	var floor_material: StandardMaterial3D = StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.25, 0.28, 0.3)
	floor_mesh.material_override = floor_material
	add_child(floor_mesh)
	var camera: Camera3D = Camera3D.new()
	camera.position = Vector3(0.0, 13.0, 9.5)
	camera.fov = 60.0
	add_child(camera)
	camera.look_at(Vector3.ZERO)


func _build_ui() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	_hud = Label.new()
	_hud.position = Vector2(12.0, 8.0)
	_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.add_theme_constant_override("outline_size", 6)
	layer.add_child(_hud)

	_menu = PanelContainer.new()
	_menu.anchor_left = 1.0
	_menu.anchor_right = 1.0
	_menu.offset_left = -300.0
	_menu.offset_right = -12.0
	_menu.offset_top = 12.0
	layer.add_child(_menu)
	var column: VBoxContainer = VBoxContainer.new()
	_menu.add_child(column)
	_add_field(column, "address", "127.0.0.1")
	_add_field(column, "port", str(EnetTransport.DEFAULT_PORT))
	_add_field(column, "signal", WebRtcTransport.DEFAULT_SIGNALING_URL)
	_add_field(column, "lobby", "")
	var enet_ok: bool = EnetTransport.new().is_available()
	var webrtc_ok: bool = WebRtcTransport.new().is_available()
	var first: Button = _add_button(column, "Host ENet", true, "enet", enet_ok)
	_add_button(column, "Host WebRTC", true, "webrtc", webrtc_ok)
	_add_button(column, "Host mixed (ENet + WebRTC)", true, "mixed", enet_ok and webrtc_ok)
	_add_button(column, "Join ENet", false, "enet", enet_ok)
	_add_button(column, "Join WebRTC", false, "webrtc", webrtc_ok)
	first.grab_focus.call_deferred()


func _add_field(column: VBoxContainer, option: String, fallback: String) -> void:
	var field: LineEdit = LineEdit.new()
	field.placeholder_text = option
	field.text = _option(option, fallback)
	field.tooltip_text = option
	column.add_child(field)
	_fields[option] = field


func _add_button(column: VBoxContainer, text: String, hosting: bool, kind: String, available: bool) -> Button:
	var button: Button = Button.new()
	button.text = text if available else "%s (unavailable)" % text
	button.disabled = not available
	button.pressed.connect(_on_menu_pressed.bind(hosting, kind))
	column.add_child(button)
	return button


func _on_menu_pressed(hosting: bool, kind: String) -> void:
	for option: String in _fields:
		_options[option] = _fields[option].text
	_start(hosting, kind)


func _hud_text() -> String:
	var lines: PackedStringArray = []
	lines.append("E2 transport spike  [%s]" % BuildInfo.describe())
	var role: String = "offline" if _peer == null else ("host" if _hosting else "client")
	lines.append("%s | id %d | %d players | %d fps" % [role, multiplayer.get_unique_id(), _positions.size(), Engine.get_frames_per_second()])
	lines.append(_status)
	for id: int in multiplayer.get_peers():
		var sub: MultiplayerPeer = _peer.route(id) if _peer != null else null
		var via: String = "ENet" if sub is ENetMultiplayerPeer else ("WebRTC" if sub is WebRTCMultiplayerPeer else "relayed")
		var rtt: String = "%.1f ms" % _last_rtt[id] if _last_rtt.has(id) else "-"
		lines.append("  peer %d via %s: rtt %s" % [id, via, rtt])
	if _peer != null:
		lines.append("app up %.0f B/s (%.0f pkt/s), down %.0f B/s (%.0f pkt/s)" % [
			_rates.get("app_sent", 0.0), _rates.get("app_sent_packets", 0.0),
			_rates.get("app_received", 0.0), _rates.get("app_received_packets", 0.0)])
		if _enet() != null:
			lines.append("ENet wire up %.0f B/s, down %.0f B/s" % [_rates.get("wire_sent", 0.0), _rates.get("wire_received", 0.0)])
	if _measuring and not _reported:
		lines.append("measuring...")
	elif _reported:
		lines.append("report written")
	lines.append("Any key or button on a new device adds a local player.")
	return "\n".join(lines)


func _option(option: String, fallback: String) -> String:
	return _options.get(option, fallback)


## `--key=value` user arguments on desktop; the page's query string in a browser.
static func _read_options() -> Dictionary[String, String]:
	var options: Dictionary[String, String] = {}
	var pairs: PackedStringArray = []
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--"):
			pairs.append(arg.substr(2))
	if OS.has_feature("web"):
		var search: Variant = JavaScriptBridge.eval("window.location.search", true)
		if search is String:
			for pair: String in (search as String).trim_prefix("?").split("&", false):
				pairs.append(pair.uri_decode())
	for pair: String in pairs:
		var equals: int = pair.find("=")
		if equals == -1:
			options[pair] = "true"
		else:
			options[pair.substr(0, equals)] = pair.substr(equals + 1)
	return options
