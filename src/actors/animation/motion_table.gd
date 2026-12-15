class_name MotionTable
extends RefCounted
## Which clips a character plays, from data/animation/motions.json (Q19,
## docs/systems/characters-animation.md). Presentation only.
##
## A track is a list of segments `[clip, from, to]` (clip times in seconds) played one
## after another. An action motion has a track per phase (wind_up, active, recovery),
## and each phase's track is stretched over the phase, so the clip's strike lines up
## with the active phase at any attack speed: ActionTimeline.progress() already counts
## in the action's own seconds. Phases listed in "natural" play at the clip's own speed
## instead, their last segment looping (long channels). An empty phase holds the pose
## where the neighbouring phase leaves off. A motion can have several variants (swings
## alternate between them).
##
## Guards play "raise" at natural speed and hold its end. "parry", when it has
## segments, plays instead while a block would still be a parry; until parry clips are
## hand-keyed it stays empty and the block shows.
##
##   "libraries": {prefix: glb path}   clip sets (tools/asset-pull), clips "prefix/Name"
##   "locomotion": idle clip, walk_speed and jog_speed (m/s the clips cover), and the
##                 directional walk and jog clips (fwd, bwd, left, right, fwd_left, ...)
##   "actions":   {motion: {"variants": [{phase: track}], "natural": [phase], ...}}
##   "guards":    {motion: {"raise": track, "parry": track}}
##   "reactions": hit, down, revive, death tracks, and down_speed

const PATH: String = "res://data/animation/motions.json"
const FORMAT_VERSION: int = 1
const PHASES: Array[String] = ["wind_up", "active", "recovery"]
## Locomotion directions: x is the character's right, y its forward.
const DIRECTIONS: Dictionary[String, Vector2] = {
	"fwd": Vector2(0.0, 1.0),
	"bwd": Vector2(0.0, -1.0),
	"left": Vector2(-1.0, 0.0),
	"right": Vector2(1.0, 0.0),
	"fwd_left": Vector2(-0.70710678, 0.70710678),
	"fwd_right": Vector2(0.70710678, 0.70710678),
	"bwd_left": Vector2(-0.70710678, -0.70710678),
	"bwd_right": Vector2(0.70710678, -0.70710678),
}
const REACTIONS: Array[String] = ["hit", "down", "revive", "death"]


## A clip and the time in it to show; an empty clip shows nothing.
class ClipTime:
	var clip: StringName = &""
	var time: float = 0.0

	func _init(at_clip: StringName = &"", at_time: float = 0.0) -> void:
		clip = at_clip
		time = at_time

	func is_empty() -> bool:
		return clip == &""


class Segment:
	var clip: StringName = &""
	var from: float = 0.0
	var to: float = 0.0


class Track:
	var segments: Array[Segment] = []

	func is_empty() -> bool:
		return segments.is_empty()

	func length() -> float:
		var total: float = 0.0
		for segment: Segment in segments:
			total += segment.to - segment.from
		return total

	## The clip and time `seconds` into the track, held at its end (or with the last
	## segment looping).
	func at(seconds: float, loop_last: bool = false) -> ClipTime:
		if segments.is_empty():
			return ClipTime.new()
		var left: float = maxf(seconds, 0.0)
		for i: int in segments.size():
			var segment: Segment = segments[i]
			var span: float = segment.to - segment.from
			var last: bool = i == segments.size() - 1
			if left < span or last:
				if last and loop_last and span > 0.0:
					left = fmod(left, span)
				return ClipTime.new(segment.clip, segment.from + minf(left, span))
			left -= span
		return ClipTime.new()

	## The clip and time `share` (0..1) of the way through.
	func at_share(share: float) -> ClipTime:
		return at(clampf(share, 0.0, 1.0) * length())


class ActionMotion:
	var name: StringName = &""
	## Played with clips of another weapon until its own are made.
	var stand_in: bool = false
	var natural: Array[String] = []
	## Each variant is {phase: Track}.
	var variants: Array[Dictionary] = []

	## Where `variant` is `progress` (0..1) through `phase`, which lasts
	## `phase_length` of the action's seconds.
	func pose(variant: int, phase: ActionTimeline.Phase, progress: float, phase_length: float) -> ClipTime:
		if variants.is_empty():
			return ClipTime.new()
		var tracks: Dictionary = variants[posmod(variant, variants.size())]
		var wind_up: Track = tracks["wind_up"]
		var active: Track = tracks["active"]
		var recovery: Track = tracks["recovery"]
		match phase:
			ActionTimeline.Phase.WIND_UP:
				if wind_up.is_empty():
					return active.at(0.0) if not active.is_empty() else recovery.at(0.0)
				return _play(wind_up, "wind_up", progress, phase_length)
			ActionTimeline.Phase.ACTIVE:
				if active.is_empty():
					return _end_before_recovery(wind_up, recovery)
				return _play(active, "active", progress, phase_length)
			ActionTimeline.Phase.HIT_STOP:
				return _end_before_recovery(active if not active.is_empty() else wind_up, recovery)
			ActionTimeline.Phase.RECOVERY:
				if recovery.is_empty():
					return _end_before_recovery(active if not active.is_empty() else wind_up, recovery)
				return _play(recovery, "recovery", progress, phase_length)
		return ClipTime.new()

	func _play(track: Track, phase_name: String, progress: float, phase_length: float) -> ClipTime:
		if natural.has(phase_name):
			return track.at(progress * phase_length, true)
		return track.at_share(progress)

	static func _end_before_recovery(before: Track, recovery: Track) -> ClipTime:
		if not before.is_empty():
			return before.at_share(1.0)
		return recovery.at(0.0)


class GuardMotion:
	var name: StringName = &""
	var raise: Track = Track.new()
	var parry: Track = Track.new()

	## The guard's pose `age` seconds after it went up; a parry while `parrying`.
	func pose(age: float, parrying: bool) -> ClipTime:
		if parrying and not parry.is_empty():
			return parry.at(age)
		return raise.at(age)


class Result:
	## Null when there are errors.
	var table: MotionTable = null
	var errors: PackedStringArray = PackedStringArray()


static var _shared: MotionTable = null
static var _libraries: Dictionary[StringName, AnimationLibrary] = {}

var libraries: Dictionary[String, String] = {}
var idle: StringName = &""
var walk_speed: float = 1.2
var jog_speed: float = 3.5
## {direction name: clip}.
var walk: Dictionary[String, StringName] = {}
var jog: Dictionary[String, StringName] = {}
var actions: Dictionary[StringName, ActionMotion] = {}
var guards: Dictionary[StringName, GuardMotion] = {}
var hit: Track = Track.new()
var down: Track = Track.new()
var revive: Track = Track.new()
var death: Track = Track.new()
var down_speed: float = 1.0


## The game's table, loaded once. Errors in the file are logged and leave it empty.
static func shared() -> MotionTable:
	if _shared == null:
		var result: Result = load_file()
		for error: String in result.errors:
			push_error(error)
		_shared = result.table if result.table != null else MotionTable.new()
	return _shared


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
	for key: String in JsonCheck.unknown_keys(root, ["format_version", "libraries", "locomotion", "actions", "guards", "reactions"]):
		result.errors.append("%s: unknown field \"%s\"" % [source, key])
	if not JsonCheck.is_int(root.get("format_version"), FORMAT_VERSION):
		result.errors.append("%s: format_version must be %d" % [source, FORMAT_VERSION])
	var table: MotionTable = MotionTable.new()
	var errors: PackedStringArray = result.errors
	var libraries_data: Variant = root.get("libraries")
	if not libraries_data is Dictionary:
		errors.append("%s: \"libraries\" must be an object" % source)
	else:
		for prefix: Variant in libraries_data:
			table.libraries[str(prefix)] = str((libraries_data as Dictionary)[prefix])
	table._parse_locomotion(root.get("locomotion"), source, errors)
	var actions_data: Variant = root.get("actions")
	if not actions_data is Dictionary:
		errors.append("%s: \"actions\" must be an object" % source)
	else:
		for key: Variant in actions_data:
			table._parse_action(StringName(str(key)), (actions_data as Dictionary)[key], source, errors)
	var guards_data: Variant = root.get("guards")
	if not guards_data is Dictionary:
		errors.append("%s: \"guards\" must be an object" % source)
	else:
		for key: Variant in guards_data:
			table._parse_guard(StringName(str(key)), (guards_data as Dictionary)[key], source, errors)
	table._parse_reactions(root.get("reactions"), source, errors)
	if errors.is_empty():
		result.table = table
	return result


## Every clip the table names, as "prefix/Name".
func clips() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var tracks: Array[Track] = [hit, down, revive, death]
	for motion: ActionMotion in actions.values():
		for variant: Dictionary in motion.variants:
			for track: Track in variant.values():
				tracks.append(track)
	for guard: GuardMotion in guards.values():
		tracks.append(guard.raise)
		tracks.append(guard.parry)
	for track: Track in tracks:
		for segment: Segment in track.segments:
			out.append(String(segment.clip))
	out.append(String(idle))
	for clip: StringName in walk.values():
		out.append(String(clip))
	for clip: StringName in jog.values():
		out.append(String(clip))
	var unique: PackedStringArray = PackedStringArray()
	for clip: String in out:
		if not unique.has(clip):
			unique.append(clip)
	return unique


## The clip sets as animation libraries named by prefix, loaded once and shared by
## every character.
func animation_libraries() -> Dictionary[StringName, AnimationLibrary]:
	for prefix: String in libraries:
		var key: StringName = StringName(prefix)
		if _libraries.has(key):
			continue
		var scene: PackedScene = load(libraries[prefix]) as PackedScene
		if scene == null:
			push_error("MotionTable: can't load %s" % libraries[prefix])
			continue
		var root: Node = scene.instantiate()
		var player: AnimationPlayer = root.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if player != null and player.has_animation_library(&""):
			_libraries[key] = player.get_animation_library(&"")
		root.free()
	return _libraries


func _parse_locomotion(value: Variant, source: String, errors: PackedStringArray) -> void:
	if not value is Dictionary:
		errors.append("%s: \"locomotion\" must be an object" % source)
		return
	var data: Dictionary = value
	for key: String in JsonCheck.unknown_keys(data, ["idle", "walk_speed", "jog_speed", "walk", "jog"]):
		errors.append("%s: locomotion: unknown field \"%s\"" % [source, key])
	idle = _clip_name(data.get("idle"), "locomotion.idle", source, errors)
	for key: String in ["walk_speed", "jog_speed"]:
		var speed: Variant = data.get(key)
		if not JsonCheck.is_number(speed) or float(speed) <= 0.0:
			errors.append("%s: locomotion.%s must be a positive number" % [source, key])
		else:
			set(key, float(speed))
	if walk_speed >= jog_speed:
		errors.append("%s: locomotion.walk_speed must be below jog_speed" % source)
	for gait: String in ["walk", "jog"]:
		var clips_data: Variant = data.get(gait)
		if not clips_data is Dictionary:
			errors.append("%s: locomotion.%s must be an object" % [source, gait])
			continue
		var out: Dictionary[String, StringName] = walk if gait == "walk" else jog
		for direction: String in DIRECTIONS:
			out[direction] = _clip_name((clips_data as Dictionary).get(direction), "locomotion.%s.%s" % [gait, direction], source, errors)
		var names: Array[String] = []
		names.assign(DIRECTIONS.keys())
		for key: String in JsonCheck.unknown_keys(clips_data, names):
			errors.append("%s: locomotion.%s: unknown direction \"%s\"" % [source, gait, key])


func _parse_action(key: StringName, value: Variant, source: String, errors: PackedStringArray) -> void:
	var where: String = "actions.%s" % key
	if not value is Dictionary:
		errors.append("%s: %s must be an object" % [source, where])
		return
	var data: Dictionary = value
	for unknown: String in JsonCheck.unknown_keys(data, ["note", "stand_in", "natural", "variants"]):
		errors.append("%s: %s: unknown field \"%s\"" % [source, where, unknown])
	var motion: ActionMotion = ActionMotion.new()
	motion.name = key
	motion.stand_in = data.get("stand_in", false) == true
	var natural: Variant = data.get("natural", [])
	if not natural is Array:
		errors.append("%s: %s.natural must be a list of phases" % [source, where])
	else:
		for phase: Variant in natural:
			if not PHASES.has(str(phase)):
				errors.append("%s: %s.natural: unknown phase \"%s\"" % [source, where, phase])
			else:
				motion.natural.append(str(phase))
	var variants: Variant = data.get("variants")
	if not variants is Array or (variants as Array).is_empty():
		errors.append("%s: %s.variants must be a non-empty list" % [source, where])
		return
	for i: int in (variants as Array).size():
		var variant: Variant = (variants as Array)[i]
		var variant_where: String = "%s.variants[%d]" % [where, i]
		if not variant is Dictionary:
			errors.append("%s: %s must be an object" % [source, variant_where])
			continue
		for unknown: String in JsonCheck.unknown_keys(variant, PHASES):
			errors.append("%s: %s: unknown phase \"%s\"" % [source, variant_where, unknown])
		var tracks: Dictionary = {}
		for phase: String in PHASES:
			tracks[phase] = _track((variant as Dictionary).get(phase), "%s.%s" % [variant_where, phase], source, errors)
		if (tracks["wind_up"] as Track).is_empty() and (tracks["active"] as Track).is_empty() and (tracks["recovery"] as Track).is_empty():
			errors.append("%s: %s has no clips" % [source, variant_where])
		motion.variants.append(tracks)
	actions[key] = motion


func _parse_guard(key: StringName, value: Variant, source: String, errors: PackedStringArray) -> void:
	var where: String = "guards.%s" % key
	if not value is Dictionary:
		errors.append("%s: %s must be an object" % [source, where])
		return
	var data: Dictionary = value
	for unknown: String in JsonCheck.unknown_keys(data, ["note", "raise", "parry"]):
		errors.append("%s: %s: unknown field \"%s\"" % [source, where, unknown])
	var motion: GuardMotion = GuardMotion.new()
	motion.name = key
	motion.raise = _track(data.get("raise"), where + ".raise", source, errors)
	motion.parry = _track(data.get("parry", []), where + ".parry", source, errors)
	if motion.raise.is_empty():
		errors.append("%s: %s.raise needs a clip" % [source, where])
	guards[key] = motion


func _parse_reactions(value: Variant, source: String, errors: PackedStringArray) -> void:
	if not value is Dictionary:
		errors.append("%s: \"reactions\" must be an object" % source)
		return
	var data: Dictionary = value
	var fields: Array[String] = REACTIONS.duplicate()
	fields.append("down_speed")
	for unknown: String in JsonCheck.unknown_keys(data, fields):
		errors.append("%s: reactions: unknown field \"%s\"" % [source, unknown])
	for key: String in REACTIONS:
		var track: Track = _track(data.get(key), "reactions." + key, source, errors)
		if track.is_empty():
			errors.append("%s: reactions.%s needs a clip" % [source, key])
		set(key, track)
	var speed: Variant = data.get("down_speed", 1.0)
	if not JsonCheck.is_number(speed) or float(speed) <= 0.0:
		errors.append("%s: reactions.down_speed must be a positive number" % source)
	else:
		down_speed = float(speed)


func _track(value: Variant, where: String, source: String, errors: PackedStringArray) -> Track:
	var track: Track = Track.new()
	if not value is Array:
		errors.append("%s: %s must be a list of [clip, from, to]" % [source, where])
		return track
	for item: Variant in value:
		if not item is Array or (item as Array).size() != 3:
			errors.append("%s: %s: each segment is [clip, from, to]" % [source, where])
			continue
		var parts: Array = item
		var segment: Segment = Segment.new()
		segment.clip = _clip_name(parts[0], where, source, errors)
		if not JsonCheck.is_number(parts[1]) or not JsonCheck.is_number(parts[2]) \
				or float(parts[1]) < 0.0 or float(parts[2]) < float(parts[1]):
			errors.append("%s: %s: segment times must be numbers with 0 <= from <= to" % [source, where])
			continue
		segment.from = float(parts[1])
		segment.to = float(parts[2])
		track.segments.append(segment)
	return track


func _clip_name(value: Variant, where: String, source: String, errors: PackedStringArray) -> StringName:
	if not value is String or not (value as String).contains("/"):
		errors.append("%s: %s: a clip is \"library/Name\"" % [source, where])
		return &""
	var prefix: String = (value as String).get_slice("/", 0)
	if not libraries.is_empty() and not libraries.has(prefix):
		errors.append("%s: %s: no library \"%s\"" % [source, where, prefix])
	return StringName(value)
