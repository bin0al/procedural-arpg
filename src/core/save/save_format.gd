class_name SaveFormat
extends RefCounted
## Versions of the save records (docs/systems/persistence.md) and the steps that bring
## an old record up to date. Each record carries "format" (its kind) and "version".
## When a record's shape changes: bump its version here and add a step that turns the
## previous version's data into the new one. Old saves then load through every step in
## turn; a save from a newer build is refused rather than guessed at.

const CHARACTER: String = "character"
const CAMPAIGN: String = "campaign"
const CURRENT: Dictionary[String, int] = {CHARACTER: 4, CAMPAIGN: 2}


## The upgrade steps for `kind`: step i takes version i + 1 to version i + 2. Each is a
## Callable(data: Dictionary) -> String, an error or "".
static func steps_for(kind: String) -> Array[Callable]:
	match kind:
		CHARACTER:
			return [_character_1_to_2, _character_2_to_3, _character_3_to_4]
		CAMPAIGN:
			return [_campaign_1_to_2]
	return []


## Version 2 (E17) records the attribute points spent, none yet.
static func _character_1_to_2(data: Dictionary) -> String:
	data["attributes"] = {}
	return ""


## Version 3 (E20) carries gold, which dying costs a share of (Q39): none yet.
static func _character_2_to_3(data: Dictionary) -> String:
	data["gold"] = 0
	return ""


## Version 4 (E11) carries items: an inventory and equipment, both empty. The "gear"
## placeholder before it was never written to.
static func _character_3_to_4(data: Dictionary) -> String:
	data.erase("gear")
	data["inventory"] = []
	data["equipment"] = {}
	return ""


## Version 2 (E20) remembers where a wiped party comes back (Q39): nowhere reached yet.
static func _campaign_1_to_2(data: Dictionary) -> String:
	data["respawn"] = CampaignSave.Respawn.new().to_data()
	return ""


## Brings `data` (a record of `kind`) up to the current version, in place. Returns an
## error, or "". `steps` and `current` are for tests.
static func upgrade(data: Dictionary, kind: String, steps: Array = [], current: int = 0) -> String:
	if data.get("format") != kind:
		return "not a %s save" % kind
	if current == 0:
		current = CURRENT[kind]
	var upgrades: Array = steps if not steps.is_empty() else steps_for(kind)
	var version: Variant = data.get("version")
	if not (version is float or version is int) or int(version) != version or int(version) < 1:
		return "%s save has no valid version" % kind
	var at: int = int(version)
	if at > current:
		return "%s save is from a newer build (version %d, this build reads up to %d)" % [kind, at, current]
	while at < current:
		if at - 1 >= upgrades.size():
			return "%s save version %d can't be upgraded" % [kind, at]
		var step: Callable = upgrades[at - 1]
		var error: String = step.call(data)
		if not error.is_empty():
			return "%s save version %d: %s" % [kind, at, error]
		at += 1
		data["version"] = at
	return ""


## `text` parsed as JSON, or null if it isn't (without logging an error: the text may
## come from another machine).
static func parse_json(text: String) -> Variant:
	var json: JSON = JSON.new()
	return json.data if json.parse(text) == OK else null


## A JSON number that holds a whole number (JSON numbers parse as floats).
static func is_whole(value: Variant) -> bool:
	return (value is float or value is int) and float(value) == floorf(float(value))


## A seed written as a decimal string (63-bit seeds don't fit a JSON number exactly).
static func parse_seed(value: Variant) -> int:
	if not value is String or not (value as String).is_valid_int():
		return -1
	return (value as String).to_int()


## A fresh record id: 16 random hex digits.
static func new_id() -> String:
	return Crypto.new().generate_random_bytes(8).hex_encode()


static func is_id(value: Variant) -> bool:
	if not value is String or (value as String).length() != 16:
		return false
	return (value as String).is_valid_hex_number()
