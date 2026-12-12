class_name GenModifiers
extends RefCounted
## The modifiers steering one generation (Q29, docs/systems/world-shaping.md#modifiers-e14):
## the world's own plus those carried by the characters in the session, combined into
## one set. Generators take a GenModifiers (null for none) and ask it hook by hook; it
## answers by combining its modifiers' answers (weights multiply).
##
## Modifiers are kept in a canonical order (by their data), so the same modifiers give
## the same set, and the same floats, whichever machine hosts and whoever joined first.
## A region records the set it was generated with beside its seed.

const ARG: String = "--modifier="

class Result:
	## Null when there are errors.
	var modifiers: GenModifiers = null
	var errors: PackedStringArray = PackedStringArray()


## In canonical order.
var list: Array[GenModifier] = []


## A new modifier of `type`, or null for a type nobody knows.
static func make(type: String) -> GenModifier:
	match type:
		RoomTagWeight.TYPE:
			return RoomTagWeight.new()
	return null


## Reads a list of modifier records (JSON-ready data, as to_data() writes).
static func parse(data: Variant) -> Result:
	var result: Result = Result.new()
	if not data is Array:
		result.errors.append("modifiers must be a list")
		return result
	var out: GenModifiers = GenModifiers.new()
	var records: Array = data
	for i: int in records.size():
		var record: Variant = records[i]
		if not record is Dictionary:
			result.errors.append("modifier %d: must be an object" % i)
			continue
		var fields: Dictionary = record
		var modifier: GenModifier = make(str(fields.get("type", "")))
		if modifier == null:
			result.errors.append("modifier %d: unknown type \"%s\"" % [i, fields.get("type", "")])
			continue
		for error: String in modifier._parse(fields):
			result.errors.append("modifier %d (%s): %s" % [i, fields.type, error])
		out.list.append(modifier)
	if result.errors.is_empty():
		out._sort()
		result.modifiers = out
	return result


## Reads `--modifier=type,key=value,...` command-line arguments, one modifier each, for
## dev runs and contact sheets: `--modifier=room_tag_weight,tag=lair,factor=3`. Numbers
## become numbers.
static func from_args(args: PackedStringArray) -> Result:
	var records: Array = []
	for arg: String in args:
		if not arg.begins_with(ARG):
			continue
		var parts: PackedStringArray = arg.trim_prefix(ARG).split(",")
		var record: Dictionary = {"type": parts[0]}
		for part: String in parts.slice(1):
			var key: String = part.get_slice("=", 0)
			var value: String = part.trim_prefix(key + "=")
			record[key] = value.to_float() if value.is_valid_float() else value
		records.append(record)
	return parse(records)


## One set from several: the world's and each carried set, duplicates kept.
static func combine(sets: Array[GenModifiers]) -> GenModifiers:
	var out: GenModifiers = GenModifiers.new()
	for modifiers: GenModifiers in sets:
		if modifiers != null:
			out.list.append_array(modifiers.list)
	out._sort()
	return out


func is_empty() -> bool:
	return list.is_empty()


## The factor on a room's weight: every modifier's, multiplied.
func room_weight(room: RoomDef) -> float:
	var weight: float = 1.0
	for modifier: GenModifier in list:
		weight *= modifier.room_weight(room)
	return weight


## The set as JSON-ready data, for saves and the network; parse() reads it back.
func to_data() -> Array:
	var out: Array = []
	for modifier: GenModifier in list:
		out.append(modifier.to_data())
	return out


func describe() -> String:
	return JSON.stringify(to_data(), "", true)


func _sort() -> void:
	var keys: Dictionary[GenModifier, String] = {}
	for modifier: GenModifier in list:
		keys[modifier] = JSON.stringify(modifier.to_data(), "", true)
	list.sort_custom(func(a: GenModifier, b: GenModifier) -> bool: return keys[a] < keys[b])
