class_name RoomTagWeight
extends GenModifier
## Multiplies the weight of rooms with a tag (Q29): `{"type": "room_tag_weight",
## "tag": "lair", "factor": 3}` makes lairs three times as likely wherever layout picks
## rooms by weight. A factor below 1 makes them rarer, 0 rules them out.

const TYPE: String = "room_tag_weight"
const FIELDS: Array[String] = ["type", "tag", "factor"]
## Above this a factor is almost certainly a typo.
const MAX_FACTOR: float = 1000.0

## A room tag the room format knows (RoomLoader.TAGS).
var tag: String = ""
var factor: float = 1.0


func room_weight(room: RoomDef) -> float:
	return factor if room.tags.has(tag) else 1.0


func to_data() -> Dictionary:
	return {"type": TYPE, "tag": tag, "factor": factor}


func _parse(fields: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = GenModifier.unknown_fields(fields, FIELDS)
	var tag_value: Variant = fields.get("tag")
	if not tag_value is String or not tag_value in RoomLoader.TAGS:
		errors.append("\"tag\" must be a room tag, one of %s" % [RoomLoader.TAGS])
	else:
		tag = tag_value
	var factor_value: Variant = fields.get("factor")
	if not (factor_value is float or factor_value is int) or not is_finite(float(factor_value)) or float(factor_value) < 0.0 or float(factor_value) > MAX_FACTOR:
		errors.append("\"factor\" must be a number from 0 to %d" % MAX_FACTOR)
	else:
		factor = float(factor_value)
	return errors
