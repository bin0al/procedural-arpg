class_name GenModifier
extends RefCounted
## One generation modifier (Q29, docs/systems/world-shaping.md#modifiers-e14): a typed
## record that steers generation through hooks. Pure data: a hook's answer depends only
## on its arguments and the modifier's fields, so the same modifiers give the same
## result on every machine.
##
## Every hook defaults to "no change". A richer kind of modifier that needs a new hook
## (a weight by connector facing, by spawn count) adds it here with a neutral default,
## so existing kinds keep working untouched, and the generator calls it through
## GenModifiers.
##
## Adding a kind: subclass this, implement `_parse` and `to_data`, override the hooks it
## uses, and add its type to GenModifiers.make().


## Multiplies a room's weight wherever layout picks rooms by weight. 1 means no change,
## 0 rules the room out.
func room_weight(_room: RoomDef) -> float:
	return 1.0


## The record as JSON-ready data, "type" included. Saves, the network and canonical
## ordering all use it.
func to_data() -> Dictionary:
	return {}


## Reads the record's fields ("type" included); returns what's wrong with them.
func _parse(_fields: Dictionary) -> PackedStringArray:
	return PackedStringArray()


## Errors for fields outside `known`, for subclasses' `_parse`.
static func unknown_fields(fields: Dictionary, known: Array[String]) -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	for key: Variant in fields:
		if not str(key) in known:
			errors.append("unknown field \"%s\" (knows %s)" % [key, known])
	return errors
