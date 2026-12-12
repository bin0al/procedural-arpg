class_name SoundBank
extends RefCounted
## The game's sound events (docs/systems/audio.md), from data/audio/sounds.json (Q19).
## An event, such as "hit.spirit" or "step.grass", is a few layers played together
## (impact, material, tail). Each layer has several variants and a pitch and volume
## range; every play picks a variant and a pitch and volume within them (Sfx). For M1
## a layer's variants are synthesized from a recipe (Q30, SoundSynth); recorded samples
## can replace them in the audio branch.
##
##   "hit.spirit": {"bus": "SFX", "positional": true, "limit": 3, "layers": [
##     {"variants": 3, "pitch": [0.9, 1.1], "volume_db": [-3, 0], "synth": {recipe}}]}
##
## `limit` is the most times the event starts within LIMIT_WINDOW, so a sweep that
## hits a whole group doesn't play a wall of identical sounds. Streams are built on
## first use and kept.

const PATH: String = "res://data/audio/sounds.json"
const FORMAT_VERSION: int = 1
const FIELDS: Array[String] = ["format_version", "events"]
const EVENT_FIELDS: Array[String] = ["bus", "positional", "limit", "layers"]
const LAYER_FIELDS: Array[String] = ["variants", "pitch", "volume_db", "synth"]
const SYNTH_FIELDS: Array[String] = ["length", "parts"]
const PART_FIELDS: Dictionary[String, Array] = {
	"noise": ["kind", "gain", "attack", "decay", "lowpass", "highpass", "brown"],
	"tone": ["kind", "gain", "attack", "decay", "wave", "from", "to"],
}
## The buses in default_bus_layout.tres that events may use.
const BUSES: Array[String] = ["SFX", "UI"]
const LIMIT_WINDOW: float = 0.05
const DEFAULT_LIMIT: int = 3
const MAX_LENGTH: float = 3.0
const MAX_VARIANTS: int = 8
const MAX_FREQUENCY: float = 10000.0


class Layer:
	var recipe: Dictionary = {}
	var variants: int = 1
	## Pitch scale, least and most.
	var pitch: Vector2 = Vector2.ONE
	## Decibels, least and most.
	var volume_db: Vector2 = Vector2.ZERO


class Event:
	var name: String = ""
	var bus: StringName = &"SFX"
	## Placed in the world (AudioStreamPlayer3D), or heard flat (UI).
	var positional: bool = true
	var limit: int = DEFAULT_LIMIT
	var layers: Array[Layer] = []


class Result:
	## Null when there are errors.
	var bank: SoundBank = null
	var errors: PackedStringArray = PackedStringArray()


var events: Dictionary[String, Event] = {}
## "event/layer/variant" -> stream.
var _streams: Dictionary[String, AudioStreamWAV] = {}


static func load_file(path: String = PATH) -> Result:
	if not FileAccess.file_exists(path):
		var missing: Result = Result.new()
		missing.errors.append("%s: missing" % path)
		return missing
	return parse(FileAccess.get_file_as_string(path), path.get_file())


static func parse(text: String, source: String) -> Result:
	var result: Result = Result.new()
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		result.errors.append("%s: not a JSON object" % source)
		return result
	var root: Dictionary = data
	_unknown(root, FIELDS, source, result.errors)
	if root.get("format_version") != float(FORMAT_VERSION):
		result.errors.append("%s: \"format_version\" must be %d" % [source, FORMAT_VERSION])
	if not root.get("events") is Dictionary:
		result.errors.append("%s: \"events\" must be an object" % source)
		return result
	var bank: SoundBank = SoundBank.new()
	var names: Array = (root.events as Dictionary).keys()
	names.sort()
	for name: Variant in names:
		var event: Event = _parse_event(str(name), root.events[name], "%s: %s" % [source, name], result.errors)
		if event != null:
			bank.events[event.name] = event
	if result.errors.is_empty():
		result.bank = bank
	return result


## The seed of one variant of one layer: fixed, so the same sounds every run.
static func variant_seed(event_name: String, layer: int, variant: int) -> int:
	return Seeds.derive(Seeds.derive_named(0, "audio.%s.%d" % [event_name, layer]), variant)


func stream(event: Event, layer: int, variant: int) -> AudioStreamWAV:
	var key: String = "%s/%d/%d" % [event.name, layer, variant]
	if not _streams.has(key):
		_streams[key] = SoundSynth.stream(event.layers[layer].recipe, variant_seed(event.name, layer, variant))
	return _streams[key]


static func _parse_event(name: String, data: Variant, where: String, errors: PackedStringArray) -> Event:
	if not data is Dictionary:
		errors.append("%s: must be an object" % where)
		return null
	var fields: Dictionary = data
	_unknown(fields, EVENT_FIELDS, where, errors)
	var event: Event = Event.new()
	event.name = name
	var bus: Variant = fields.get("bus", "SFX")
	if not bus in BUSES:
		errors.append("%s: \"bus\" must be one of %s" % [where, BUSES])
	else:
		event.bus = StringName(bus)
	var positional: Variant = fields.get("positional", true)
	if not positional is bool:
		errors.append("%s: \"positional\" must be true or false" % where)
	else:
		event.positional = positional
	event.limit = roundi(_number(fields, "limit", DEFAULT_LIMIT, 1, 16, where, errors))
	var layers: Variant = fields.get("layers")
	if not layers is Array or (layers as Array).is_empty():
		errors.append("%s: \"layers\" must be a non-empty list" % where)
		return event
	for i: int in (layers as Array).size():
		var layer: Layer = _parse_layer(layers[i], "%s layer %d" % [where, i], errors)
		if layer != null:
			event.layers.append(layer)
	return event


static func _parse_layer(data: Variant, where: String, errors: PackedStringArray) -> Layer:
	if not data is Dictionary:
		errors.append("%s: must be an object" % where)
		return null
	var fields: Dictionary = data
	_unknown(fields, LAYER_FIELDS, where, errors)
	var layer: Layer = Layer.new()
	layer.variants = roundi(_number(fields, "variants", 1, 1, MAX_VARIANTS, where, errors))
	layer.pitch = _range(fields, "pitch", Vector2.ONE, 0.25, 4.0, where, errors)
	layer.volume_db = _range(fields, "volume_db", Vector2.ZERO, -60.0, 12.0, where, errors)
	var synth: Variant = fields.get("synth")
	if not synth is Dictionary:
		errors.append("%s: \"synth\" must be a recipe object" % where)
		return layer
	var recipe: Dictionary = synth
	_unknown(recipe, SYNTH_FIELDS, where + " synth", errors)
	_number(recipe, "length", -1.0, 0.01, MAX_LENGTH, where + " synth", errors)
	var parts: Variant = recipe.get("parts")
	if not parts is Array or (parts as Array).is_empty():
		errors.append("%s synth: \"parts\" must be a non-empty list" % where)
		return layer
	for p: int in (parts as Array).size():
		var part_where: String = "%s part %d" % [where, p]
		if not parts[p] is Dictionary or not (parts[p] as Dictionary).get("kind") in PART_FIELDS:
			errors.append("%s: must be an object with \"kind\" one of %s" % [part_where, PART_FIELDS.keys()])
			continue
		var part: Dictionary = parts[p]
		_unknown(part, Array(PART_FIELDS[part.kind], TYPE_STRING, &"", null), part_where, errors)
		_number(part, "gain", -1.0, 0.0, 2.0, part_where, errors)
		_number(part, "attack", 0.0, 0.0, MAX_LENGTH, part_where, errors)
		_number(part, "decay", -1.0, 0.001, 10.0, part_where, errors)
		if part.kind == "noise":
			_number(part, "lowpass", 0.0, 0.0, MAX_FREQUENCY, part_where, errors)
			_number(part, "highpass", 0.0, 0.0, MAX_FREQUENCY, part_where, errors)
			if not part.get("brown", false) is bool:
				errors.append("%s: \"brown\" must be true or false" % part_where)
		else:
			_number(part, "from", -1.0, 20.0, MAX_FREQUENCY, part_where, errors)
			_number(part, "to", 20.0, 20.0, MAX_FREQUENCY, part_where, errors)
			if not part.get("wave", "sine") in SoundSynth.WAVES:
				errors.append("%s: \"wave\" must be one of %s" % [part_where, SoundSynth.WAVES])
	layer.recipe = recipe
	return layer


## A number field within [least, most]; `fallback` when absent, or required if it's
## negative and below `least`.
static func _number(fields: Dictionary, key: String, fallback: float, least: float, most: float, where: String, errors: PackedStringArray) -> float:
	if not fields.has(key):
		if fallback < least:
			errors.append("%s: \"%s\" is required" % [where, key])
		return fallback
	var value: Variant = fields[key]
	if not (value is float or value is int) or float(value) < least or float(value) > most:
		errors.append("%s: \"%s\" must be a number from %s to %s" % [where, key, least, most])
		return fallback
	return float(value)


static func _range(fields: Dictionary, key: String, fallback: Vector2, least: float, most: float, where: String, errors: PackedStringArray) -> Vector2:
	if not fields.has(key):
		return fallback
	var value: Variant = fields[key]
	if value is Array and (value as Array).size() == 2 and (value[0] is float or value[0] is int) and (value[1] is float or value[1] is int):
		var out: Vector2 = Vector2(float(value[0]), float(value[1]))
		if out.x <= out.y and out.x >= least and out.y <= most:
			return out
	errors.append("%s: \"%s\" must be [least, most] within %s to %s" % [where, key, least, most])
	return fallback


static func _unknown(fields: Dictionary, known: Array[String], where: String, errors: PackedStringArray) -> void:
	for key: Variant in fields:
		if not str(key) in known:
			errors.append("%s: unknown field \"%s\"" % [where, key])
