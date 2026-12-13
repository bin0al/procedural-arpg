class_name StatTable
extends RefCounted
## What each attribute point gives, and each class's starting spread (Q37, Q40), from
## data/stats.json (Q19). The numbers are placeholders to tune in play.
##
##   "attributes": {"mgt": {"name": "Might", "major": {"melee_damage": 0.03},
##                          "minor": {"max_hp": 0.01, "base_threat": 0.01}}, ...}
##   "attribute_caps": {"skill_wind_up": 0.6}
##   "class_spreads": {"knight": {"mgt": 3, ...}, ...}
##
## `attribute_caps` limits the bonus attributes alone can give a stat (gear and skills
## add past it). Class IDs are the class file names in data/combat/classes/.

const PATH: String = "res://data/stats.json"
const FORMAT_VERSION: int = 1
const FIELDS: Array[String] = ["format_version", "attributes", "attribute_caps", "class_spreads"]
const ATTRIBUTE_FIELDS: Array[String] = ["name", "major", "minor"]


class Result:
	## Null when there are errors.
	var table: StatTable = null
	var errors: PackedStringArray = PackedStringArray()


static var _shared: StatTable = null

## Attribute -> display name.
var names: Dictionary[StringName, String] = {}
## Attribute -> {stat: bonus per point}, major and minor together.
var per_point: Dictionary[StringName, Dictionary] = {}
var caps: Dictionary[StringName, float] = {}
## Class ID -> {attribute: points}.
var class_spreads: Dictionary[String, Dictionary] = {}


## The game's table, loaded once. Errors in the file are logged and leave an empty table.
static func shared() -> StatTable:
	if _shared == null:
		var result: Result = load_file()
		for error: String in result.errors:
			push_error(error)
		_shared = result.table if result.table != null else StatTable.new()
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
	_unknown(root, FIELDS, source, result.errors)
	if root.get("format_version") != float(FORMAT_VERSION):
		result.errors.append("%s: format_version must be %d" % [source, FORMAT_VERSION])
	var table: StatTable = StatTable.new()
	var attributes: Variant = root.get("attributes")
	if not attributes is Dictionary:
		result.errors.append("%s: attributes must be an object" % source)
	else:
		for key: Variant in attributes:
			_read_attribute(table, str(key), attributes[key], source, result.errors)
		for attribute: StringName in Stat.ATTRIBUTES:
			if not table.per_point.has(attribute):
				result.errors.append("%s: attribute %s is missing" % [source, attribute])
	var caps: Variant = root.get("attribute_caps", {})
	if not caps is Dictionary:
		result.errors.append("%s: attribute_caps must be an object" % source)
	else:
		for key: Variant in caps:
			var where: String = "%s: attribute_caps.%s" % [source, key]
			if not Stat.STATS.has(StringName(str(key))):
				result.errors.append("%s is not a stat" % where)
			elif not caps[key] is float:
				result.errors.append("%s must be a number" % where)
			else:
				table.caps[StringName(str(key))] = caps[key]
	var spreads: Variant = root.get("class_spreads", {})
	if not spreads is Dictionary:
		result.errors.append("%s: class_spreads must be an object" % source)
	else:
		for key: Variant in spreads:
			var spread: Dictionary = _read_points(spreads[key], "%s: class_spreads.%s" % [source, key], result.errors)
			table.class_spreads[str(key)] = spread
	if result.errors.is_empty():
		result.table = table
	return result


## The bonuses from these attribute points ({attribute: points}), with attribute_caps.
func sheet_for(points: Dictionary) -> StatSheet:
	var sheet: StatSheet = StatSheet.new()
	var totals: Dictionary[StringName, float] = {}
	for attribute: Variant in points:
		var gains: Dictionary = per_point.get(StringName(str(attribute)), {})
		for stat: StringName in gains:
			totals[stat] = totals.get(stat, 0.0) + float(gains[stat]) * float(points[attribute])
	for stat: StringName in totals:
		var value: float = totals[stat]
		if caps.has(stat):
			value = minf(value, caps[stat])
		sheet.add(stat, value)
	return sheet


## The starting spread of a class, by ID; empty if the table has none.
func spread_for(class_id: String) -> Dictionary:
	return class_spreads.get(class_id, {})


static func _read_attribute(table: StatTable, key: String, value: Variant, source: String, errors: PackedStringArray) -> void:
	var where: String = "%s: attributes.%s" % [source, key]
	var attribute: StringName = StringName(key)
	if not Stat.ATTRIBUTES.has(attribute):
		errors.append("%s is not an attribute" % where)
		return
	if not value is Dictionary:
		errors.append("%s must be an object" % where)
		return
	var entry: Dictionary = value
	_unknown(entry, ATTRIBUTE_FIELDS, where, errors)
	table.names[attribute] = str(entry.get("name", key))
	var gains: Dictionary = {}
	for part: String in ["major", "minor"]:
		var stats: Variant = entry.get(part, {})
		if not stats is Dictionary:
			errors.append("%s.%s must be an object" % [where, part])
			continue
		for stat_key: Variant in stats:
			var stat: StringName = StringName(str(stat_key))
			if not Stat.STATS.has(stat):
				errors.append("%s.%s.%s is not a stat" % [where, part, stat_key])
			elif not stats[stat_key] is float:
				errors.append("%s.%s.%s must be a number" % [where, part, stat_key])
			else:
				gains[stat] = float(gains.get(stat, 0.0)) + float(stats[stat_key])
	table.per_point[attribute] = gains


static func _read_points(value: Variant, where: String, errors: PackedStringArray) -> Dictionary:
	var points: Dictionary = {}
	if not value is Dictionary:
		errors.append("%s must be an object" % where)
		return points
	for key: Variant in value:
		var attribute: StringName = StringName(str(key))
		var number: Variant = value[key]
		if not Stat.ATTRIBUTES.has(attribute):
			errors.append("%s.%s is not an attribute" % [where, key])
		elif not number is float or float(number) != floorf(float(number)) or float(number) < 0.0:
			errors.append("%s.%s must be a whole number, 0 or more" % [where, key])
		else:
			points[attribute] = int(number)
	return points


static func _unknown(data: Dictionary, allowed: Array[String], where: String, errors: PackedStringArray) -> void:
	for key: Variant in data:
		if not allowed.has(str(key)):
			errors.append("%s: unknown field %s" % [where, key])
