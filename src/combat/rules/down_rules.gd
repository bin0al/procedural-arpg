class_name DownRules
extends RefCounted
## Going down, reviving and dying (Q39, docs/systems/multiplayer.md), from
## data/down.json (Q19). Every number is a placeholder to tune in play; the file is the
## authority.
##
##   "death_seconds": 20        a downed player's death bar drains over this long
##   "hit_speedup": 2           ...this many times faster while recently hit
##   "recent_hit_seconds": 1    "recently": a hit this long ago or less. A revive can't
##                              start on a player hit this recently either.
##   "revive_seconds": 10       one reviver fills the revive bar in this long; several
##                              add up
##   "revive_reach": 2          how near (metres, centre to centre) a reviver stands
##   "revive_hp": 0.2           a revived player gets up with this share of max HP
##   "downed_threat": 0.1       a downed player's threat for enemies is multiplied by this
##   "xp_loss": 0.3             dying costs this share of the XP gained since the last level
##   "gold_loss": 0.3           ...and of the gold carried
##   "wipe_seconds": 4          after every player is dead, this long before the party
##                              comes back at its last checkpoint

const PATH: String = "res://data/down.json"
const FORMAT_VERSION: int = 1
## Field -> [least, most].
const NUMBERS: Dictionary[String, Vector2] = {
	"death_seconds": Vector2(0.1, 3600.0),
	"hit_speedup": Vector2(1.0, 100.0),
	"recent_hit_seconds": Vector2(0.0, 60.0),
	"revive_seconds": Vector2(0.1, 3600.0),
	"revive_reach": Vector2(0.1, 20.0),
	"revive_hp": Vector2(0.01, 1.0),
	"downed_threat": Vector2(0.0, 1.0),
	"xp_loss": Vector2(0.0, 1.0),
	"gold_loss": Vector2(0.0, 1.0),
	"wipe_seconds": Vector2(0.0, 60.0),
}


class Result:
	## Null when there are errors.
	var rules: DownRules = null
	var errors: PackedStringArray = PackedStringArray()


static var _shared: DownRules = null

var death_seconds: float = 20.0
var hit_speedup: float = 2.0
var recent_hit_seconds: float = 1.0
var revive_seconds: float = 10.0
var revive_reach: float = 2.0
var revive_hp: float = 0.2
var downed_threat: float = 0.1
var xp_loss: float = 0.3
var gold_loss: float = 0.3
var wipe_seconds: float = 4.0


## The game's rules, loaded once. Errors in the file are logged and leave the defaults.
static func shared() -> DownRules:
	if _shared == null:
		var result: Result = load_file()
		for error: String in result.errors:
			push_error(error)
		_shared = result.rules if result.rules != null else DownRules.new()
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
	var fields: Array[String] = ["format_version"]
	fields.append_array(NUMBERS.keys())
	for key: String in JsonCheck.unknown_keys(root, fields):
		result.errors.append("%s: unknown field \"%s\"" % [source, key])
	for key: String in fields:
		if not root.has(key):
			result.errors.append("%s: \"%s\" is required" % [source, key])
	if not result.errors.is_empty():
		return result
	if not JsonCheck.is_int(root.format_version, FORMAT_VERSION):
		result.errors.append("%s: format_version must be %d" % [source, FORMAT_VERSION])
	var rules: DownRules = DownRules.new()
	for key: String in NUMBERS:
		var value: Variant = root[key]
		var bounds: Vector2 = NUMBERS[key]
		if not JsonCheck.is_number(value) or float(value) < bounds.x or float(value) > bounds.y:
			result.errors.append("%s: \"%s\" must be a number from %s to %s" % [source, key, bounds.x, bounds.y])
			continue
		rules.set(key, float(value))
	if result.errors.is_empty():
		result.rules = rules
	return result


## How fast a downed player's death bar drains (share of the bar per second), given
## how long ago they were last hit.
func death_rate(since_hit: float) -> float:
	return (hit_speedup if since_hit <= recent_hit_seconds else 1.0) / death_seconds


## What dying costs: whole XP and gold, rounded down, never more than there is.
func xp_lost(xp: int) -> int:
	return clampi(floori(float(xp) * xp_loss), 0, maxi(xp, 0))


func gold_lost(gold: int) -> int:
	return clampi(floori(float(gold) * gold_loss), 0, maxi(gold, 0))
