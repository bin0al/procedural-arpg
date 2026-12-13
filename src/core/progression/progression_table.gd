class_name ProgressionTable
extends RefCounted
## XP and levels (Q40, docs/systems/progression.md), from data/progression.json (Q19).
## Every number is a placeholder to tune in play; the file is the authority.
##
##   "xp_to_next": {"scale": 100, "power": 2}      XP from level L to L+1: scale × L^power
##   "enemy_xp": {"scale": 10, "power": 1.5}       an enemy's base XP at level L
##   "global_xp_multiplier": 2                     on every award (early builds level fast)
##   "level_difference": {"full_within": 2, "below": [0.75, ...], "floor": 0.05}
##       full XP from enemies down to `full_within` levels below the player; then one
##       entry of `below` per further level down, then `floor`. Higher-level enemies
##       give their own level's XP and nothing more.
##   "points_per_level": [{"from": 2, "attribute": 1, "skill": 1}, ...]
##       points granted on reaching each level, in bands; a band lasts until the next
##       one starts, and the last goes on forever (no level cap).
##   "hp_per_level": 0.1             a player's max HP: base × (1 + this × (L − 1))
##   "enemy_growth_per_level": 0.1   an enemy's HP and damage the same way (proposed)
##   "refill_on_level_up": true      a level-up restores HP and MP
##
## XP and levels are whole numbers. A character's XP counts from the start of its level.

const PATH: String = "res://data/progression.json"
const FORMAT_VERSION: int = 1
const FIELDS: Array[String] = [
	"format_version", "xp_to_next", "enemy_xp", "global_xp_multiplier", "level_difference",
	"points_per_level", "hp_per_level", "enemy_growth_per_level", "refill_on_level_up",
]
const CURVE_FIELDS: Array[String] = ["scale", "power"]
const DIFFERENCE_FIELDS: Array[String] = ["full_within", "below", "floor"]
const BAND_FIELDS: Array[String] = ["from", "attribute", "skill"]


class Result:
	## Null when there are errors.
	var table: ProgressionTable = null
	var errors: PackedStringArray = PackedStringArray()


## Where an award leaves a character.
class Progress:
	var level: int = 1
	var xp: int = 0
	var levels_gained: int = 0


## Points granted on reaching each level from `from` on, until the next band.
class Band:
	var from: int = 2
	var attribute: int = 0
	var skill: int = 0


static var _shared: ProgressionTable = null

var xp_scale: float = 100.0
var xp_power: float = 2.0
var enemy_scale: float = 10.0
var enemy_power: float = 1.5
var global_multiplier: float = 1.0
var full_within: int = 2
var below: PackedFloat64Array = PackedFloat64Array()
var difference_floor: float = 0.05
## Ascending by `from`.
var bands: Array[Band] = []
var hp_per_level: float = 0.1
var enemy_growth: float = 0.1
var refill_on_level_up: bool = true


## The game's table, loaded once. Errors in the file are logged and leave the defaults.
static func shared() -> ProgressionTable:
	if _shared == null:
		var result: Result = load_file()
		for error: String in result.errors:
			push_error(error)
		_shared = result.table if result.table != null else ProgressionTable.new()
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
	var fail: Callable = func(message: String) -> void:
		result.errors.append("%s: %s" % [source, message])
	for key: String in JsonCheck.unknown_keys(root, FIELDS):
		fail.call("unknown field \"%s\"" % key)
	for key: String in FIELDS:
		if not root.has(key):
			fail.call("\"%s\" is required" % key)
	if not result.errors.is_empty():
		return result
	if not JsonCheck.is_int(root.format_version, FORMAT_VERSION):
		fail.call("format_version must be %d" % FORMAT_VERSION)
	var table: ProgressionTable = ProgressionTable.new()
	var curve: Vector2 = _curve(root.xp_to_next, "xp_to_next", fail)
	table.xp_scale = curve.x
	table.xp_power = curve.y
	curve = _curve(root.enemy_xp, "enemy_xp", fail)
	table.enemy_scale = curve.x
	table.enemy_power = curve.y
	table.global_multiplier = _number(root.global_xp_multiplier, "global_xp_multiplier", 0.0, 1000.0, fail)
	_read_difference(table, root.level_difference, fail)
	_read_bands(table, root.points_per_level, fail)
	table.hp_per_level = _number(root.hp_per_level, "hp_per_level", 0.0, 100.0, fail)
	table.enemy_growth = _number(root.enemy_growth_per_level, "enemy_growth_per_level", 0.0, 100.0, fail)
	if root.refill_on_level_up is bool:
		table.refill_on_level_up = root.refill_on_level_up
	else:
		fail.call("\"refill_on_level_up\" must be true or false")
	if result.errors.is_empty():
		result.table = table
	return result


# --- XP ---------------------------------------------------------------------------------

## The XP that takes a character from `level` to the next.
func xp_to_next(level: int) -> int:
	return maxi(roundi(xp_scale * pow(float(maxi(level, 1)), xp_power)), 1)


## An enemy's XP at `enemy_level` before the level difference and the global
## multiplier. `multiplier` is the enemy's own (bosses give more).
func enemy_base_xp(enemy_level: int, multiplier: float = 1.0) -> float:
	return enemy_scale * pow(float(maxi(enemy_level, 1)), enemy_power) * multiplier


## The share of an enemy's XP a player at `player_level` gets.
func level_difference_multiplier(enemy_level: int, player_level: int) -> float:
	var under: int = player_level - enemy_level - full_within
	if under <= 0:
		return 1.0
	return below[under - 1] if under <= below.size() else difference_floor


## The XP a player at `player_level` gets for defeating an enemy at `enemy_level`
## (Q40). In co-op every living player gets this for themself (Q39); how a strong
## friend's share should change is Q41.
func enemy_award(enemy_level: int, multiplier: float, player_level: int) -> int:
	var amount: float = enemy_base_xp(enemy_level, multiplier) * level_difference_multiplier(enemy_level, player_level)
	return maxi(roundi(amount * global_multiplier), 0)


## A quest's XP (Q40): a flat amount plus `percent` (0.25 is 25%) of the whole XP from
## the player's level to the next, whatever their progress into it.
func quest_award(flat: int, percent: float, player_level: int) -> int:
	return maxi(roundi((float(flat) + percent * float(xp_to_next(player_level))) * global_multiplier), 0)


## Where `amount` more XP leaves a character at `level` with `xp`: overflow carries
## over, several levels at once if need be (no level cap).
func add_xp(level: int, xp: int, amount: int) -> Progress:
	var out: Progress = Progress.new()
	out.level = maxi(level, 1)
	out.xp = maxi(xp, 0) + maxi(amount, 0)
	var need: int = xp_to_next(out.level)
	while out.xp >= need:
		out.xp -= need
		out.level += 1
		out.levels_gained += 1
		need = xp_to_next(out.level)
	return out


## How far a character is into its level, 0 to 1 (the HUD's XP bar).
func level_fraction(level: int, xp: int) -> float:
	return clampf(float(xp) / float(xp_to_next(level)), 0.0, 1.0)


# --- Points and growth ------------------------------------------------------------------

## Every attribute point granted by reaching `level` (level 1 grants none).
func attribute_points_at(level: int) -> int:
	return _points_at(level, true)


## Every skill point granted by reaching `level`.
func skill_points_at(level: int) -> int:
	return _points_at(level, false)


## Attribute points granted by `level` and not yet spent (`spent`: {attribute: points}).
func unspent_attribute_points(level: int, spent: Dictionary) -> int:
	return maxi(attribute_points_at(level) - points_in(spent), 0)


## Skill points granted by `level` and not yet spent: all of them until skill trees
## exist, since they bank (Q40).
func unspent_skill_points(level: int) -> int:
	return skill_points_at(level)


## The points in `spent` ({attribute: points}), summed.
static func points_in(spent: Dictionary) -> int:
	var total: int = 0
	for attribute: Variant in spent:
		total += int(spent[attribute])
	return total


## A player's max HP at `level`, as a factor of the class's base HP.
func hp_factor(level: int) -> float:
	return 1.0 + hp_per_level * float(maxi(level, 1) - 1)


## An enemy's HP and damage at `level`, as a factor of its base (a proposed placeholder).
func enemy_factor(level: int) -> float:
	return 1.0 + enemy_growth * float(maxi(level, 1) - 1)


func _points_at(level: int, attribute: bool) -> int:
	var total: int = 0
	for i: int in bands.size():
		var band: Band = bands[i]
		var last: int = level if i == bands.size() - 1 else mini(level, bands[i + 1].from - 1)
		var count: int = last - band.from + 1
		if count > 0:
			total += count * (band.attribute if attribute else band.skill)
	return total


# --- Parsing ----------------------------------------------------------------------------

static func _curve(value: Variant, where: String, fail: Callable) -> Vector2:
	if not value is Dictionary:
		fail.call("\"%s\" must be an object" % where)
		return Vector2.ONE
	var entry: Dictionary = value
	for key: String in JsonCheck.unknown_keys(entry, CURVE_FIELDS):
		fail.call("%s: unknown field \"%s\"" % [where, key])
	return Vector2(
		_number(entry.get("scale"), where + ".scale", 0.001, 1e9, fail),
		_number(entry.get("power"), where + ".power", 0.0, 10.0, fail))


static func _read_difference(table: ProgressionTable, value: Variant, fail: Callable) -> void:
	if not value is Dictionary:
		fail.call("\"level_difference\" must be an object")
		return
	var entry: Dictionary = value
	for key: String in JsonCheck.unknown_keys(entry, DIFFERENCE_FIELDS):
		fail.call("level_difference: unknown field \"%s\"" % key)
	var within: Variant = entry.get("full_within")
	if JsonCheck.is_int(within) and int(within) >= 0:
		table.full_within = int(within)
	else:
		fail.call("level_difference.full_within must be a whole number, 0 or more")
	var steps: Variant = entry.get("below")
	if steps is Array:
		for step: Variant in steps:
			table.below.append(_number(step, "level_difference.below[]", 0.0, 1.0, fail))
	else:
		fail.call("level_difference.below must be a list of numbers")
	table.difference_floor = _number(entry.get("floor"), "level_difference.floor", 0.0, 1.0, fail)


static func _read_bands(table: ProgressionTable, value: Variant, fail: Callable) -> void:
	if not value is Array or (value as Array).is_empty():
		fail.call("\"points_per_level\" must be a non-empty list")
		return
	var previous: int = 1
	for item: Variant in value:
		if not item is Dictionary:
			fail.call("points_per_level entries must be objects")
			continue
		var entry: Dictionary = item
		for key: String in JsonCheck.unknown_keys(entry, BAND_FIELDS):
			fail.call("points_per_level: unknown field \"%s\"" % key)
		var band: Band = Band.new()
		for key: String in BAND_FIELDS:
			var number: Variant = entry.get(key)
			if not JsonCheck.is_int(number) or int(number) < 0:
				fail.call("points_per_level.%s must be a whole number, 0 or more" % key)
				return
		band.from = int(entry.from)
		band.attribute = int(entry.attribute)
		band.skill = int(entry.skill)
		if band.from <= previous:
			fail.call("points_per_level: \"from\" must start at 2 or more and rise")
			return
		previous = band.from
		table.bands.append(band)


static func _number(value: Variant, where: String, low: float, high: float, fail: Callable) -> float:
	if JsonCheck.is_number(value) and float(value) >= low and float(value) <= high:
		return float(value)
	fail.call("\"%s\" must be a number from %s to %s" % [where, low, high])
	return low
