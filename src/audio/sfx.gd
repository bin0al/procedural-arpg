extends Node
## Plays sound events (docs/systems/audio.md); an autoload named Sfx. `Sfx.play("hit.spirit",
## position)` starts every layer of the event at once, each with a variant, pitch and
## volume drawn at random. Presentation only: it never touches game state, and its
## randomness is its own (audio.md), so peers needn't hear the same variant.
##
## Players are pooled: positional events use AudioStreamPlayer3D, heard through the
## listener PartyView places over this machine's players, and flat ones
## AudioStreamPlayer. When every voice is busy the oldest is cut.
##
## Every button anywhere in the tree gets UI sounds when it gains focus or is pressed,
## so menus (E16) need no wiring of their own.

const VOICES_3D: int = 24
const VOICES_FLAT: int = 8
## Distances for positional sounds, in metres: full volume within UNIT_SIZE-ish, silent
## past MAX_DISTANCE.
const UNIT_SIZE: float = 12.0
const MAX_DISTANCE: float = 70.0

var bank: SoundBank = null

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _voices_3d: Array[AudioStreamPlayer3D] = []
var _voices_flat: Array[AudioStreamPlayer] = []
var _next_3d: int = 0
var _next_flat: int = 0
## Event name -> recent start times (seconds), for its limit.
var _recent: Dictionary[String, PackedFloat64Array] = {}
var _space: Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	var loaded: SoundBank.Result = SoundBank.load_file()
	if loaded.bank == null:
		push_error("Sounds: %s" % "; ".join(loaded.errors))
		bank = SoundBank.new()
	else:
		bank = loaded.bank
	_space = Node3D.new()
	_space.name = "Voices3D"
	add_child(_space)
	for i: int in VOICES_3D:
		var voice: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		voice.unit_size = UNIT_SIZE
		voice.max_distance = MAX_DISTANCE
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		_space.add_child(voice)
		_voices_3d.append(voice)
	for i: int in VOICES_FLAT:
		var voice: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(voice)
		_voices_flat.append(voice)
	get_tree().node_added.connect(_on_node_added)


## Plays `event_name`; a positional event at `at` (world position), else flat. Returns
## whether it started (false over its limit, or for an unknown event).
func play(event_name: String, at: Vector3 = Vector3.ZERO) -> bool:
	var event: SoundBank.Event = bank.events.get(event_name)
	if event == null:
		push_warning("Sfx: no sound event \"%s\"" % event_name)
		return false
	if not _admit(event):
		return false
	for l: int in event.layers.size():
		var layer: SoundBank.Layer = event.layers[l]
		var stream: AudioStreamWAV = bank.stream(event, l, _rng.randi_range(0, layer.variants - 1))
		var pitch: float = _rng.randf_range(layer.pitch.x, layer.pitch.y)
		var volume: float = _rng.randf_range(layer.volume_db.x, layer.volume_db.y)
		if event.positional:
			var voice: AudioStreamPlayer3D = _voices_3d[_next_3d]
			_next_3d = (_next_3d + 1) % _voices_3d.size()
			voice.global_position = at
			_start(voice, stream, event.bus, pitch, volume)
		else:
			var voice: AudioStreamPlayer = _voices_flat[_next_flat]
			_next_flat = (_next_flat + 1) % _voices_flat.size()
			_start(voice, stream, event.bus, pitch, volume)
	return true


## Whether the event may start now, within its limit per LIMIT_WINDOW; records it if so.
func _admit(event: SoundBank.Event) -> bool:
	var now: float = Time.get_ticks_usec() / 1000000.0
	var recent: PackedFloat64Array = PackedFloat64Array()
	for at: float in _recent.get(event.name, PackedFloat64Array()):
		if now - at < SoundBank.LIMIT_WINDOW:
			recent.append(at)
	if recent.size() >= event.limit:
		_recent[event.name] = recent
		return false
	recent.append(now)
	_recent[event.name] = recent
	return true


static func _start(voice: Node, stream: AudioStream, bus: StringName, pitch: float, volume: float) -> void:
	voice.set(&"stream", stream)
	voice.set(&"bus", bus)
	voice.set(&"pitch_scale", pitch)
	voice.set(&"volume_db", volume)
	voice.call(&"play")


func _on_node_added(node: Node) -> void:
	var button: BaseButton = node as BaseButton
	if button == null:
		return
	button.focus_entered.connect(play.bind("ui.focus", Vector3.ZERO))
	button.pressed.connect(play.bind("ui.press", Vector3.ZERO))
