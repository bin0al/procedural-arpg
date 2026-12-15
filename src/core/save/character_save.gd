class_name CharacterSave
extends RefCounted
## One character's own save (Q4, docs/systems/persistence.md): what it takes into any
## friend's world and home again. It belongs to the machine its player plays on; a host
## that changes it sends the new version back, and the owner keeps the newest revision.
##
## Level and XP follow data/progression.json (E17, Q40): `xp` counts from the start of
## the level. `attributes` holds the points the player spent per attribute, apart from
## the class's starting spread (and later gear), so a respec can come later; unspent
## points follow from the level and what was spent. Skill points bank until skill trees
## exist. Gold (E20) drops from enemies (E11); dying costs a share of it (Q39). Items
## (E11, Q38) are the inventory, which has no limit (Q32), and the equipment, one item
## per gear slot: each item is its kind, appearance seed and affixes, never meshes.

const NAME_MAX: int = 24
## Far past any real inventory: a guard against damaged or hostile data.
const MAX_ITEMS: int = 20000
const CLASS_DIR: String = "res://data/combat/classes"

## Stable across sessions and machines: how a host recognises a returning player (Q21).
var id: String = ""
var name: String = ""
## A class in CLASS_DIR, by file name ("knight").
var class_id: String = "knight"
var level: int = 1
var xp: int = 0
## Attribute (Stat.ATTRIBUTES) -> points spent on it.
var attributes: Dictionary[StringName, int] = {}
var gold: int = 0
## Items carried, oldest first (Q32: no limit).
var inventory: Array[Item] = []
## Items worn, by gear slot.
var equipment: Equipment = Equipment.new()
## Generation modifiers the character's gear and skills carry (Q29).
var modifiers: GenModifiers = GenModifiers.new()
## Bumped on every change, so the newest copy wins when two meet.
var revision: int = 0
## False for a stand-in that is never written (dev sessions without saves, tests).
var saved: bool = true

class Result:
	## Null when there are errors.
	var character: CharacterSave = null
	var error: String = ""


static func create(character_name: String, class_name_id: String) -> CharacterSave:
	var out: CharacterSave = CharacterSave.new()
	out.id = SaveFormat.new_id()
	out.name = character_name.strip_edges().left(NAME_MAX)
	out.class_id = class_name_id
	return out


## A character that is never saved, for dev sessions and tests.
static func unsaved(class_name_id: String, slot: int = 0) -> CharacterSave:
	var out: CharacterSave = create("Player %d" % (slot + 1), class_name_id)
	out.saved = false
	return out


func class_path() -> String:
	return CLASS_DIR.path_join(class_id + ".tres")


static func class_id_of(path: String) -> String:
	return path.get_file().get_basename()


func to_data() -> Dictionary:
	var spent: Dictionary = {}
	for attribute: StringName in Stat.ATTRIBUTES:
		if attributes.get(attribute, 0) > 0:
			spent[String(attribute)] = attributes[attribute]
	return {
		"format": SaveFormat.CHARACTER,
		"version": SaveFormat.CURRENT[SaveFormat.CHARACTER],
		"id": id,
		"name": name,
		"class": class_id,
		"level": level,
		"xp": xp,
		"attributes": spent,
		"gold": gold,
		"inventory": inventory.map(func(item: Item) -> Dictionary: return item.to_data()),
		"equipment": equipment.to_data(),
		"modifiers": modifiers.to_data(),
		"revision": revision,
	}


func copy() -> CharacterSave:
	var out: CharacterSave = parse(to_data()).character
	out.saved = saved
	return out


static func parse(source: Dictionary) -> Result:
	var result: Result = Result.new()
	var data: Dictionary = source.duplicate(true)
	var upgraded: String = SaveFormat.upgrade(data, SaveFormat.CHARACTER)
	if not upgraded.is_empty():
		result.error = upgraded
		return result
	for key: String in data:
		if not key in ["format", "version", "id", "name", "class", "level", "xp", "attributes", "gold", "inventory", "equipment", "modifiers", "revision"]:
			result.error = "character: unknown field \"%s\"" % key
			return result
	var out: CharacterSave = CharacterSave.new()
	if not SaveFormat.is_id(data.get("id")):
		result.error = "character: \"id\" must be 16 hex digits"
		return result
	out.id = data["id"]
	var character_name: Variant = data.get("name")
	if not character_name is String or (character_name as String).strip_edges().is_empty() or (character_name as String).length() > NAME_MAX:
		result.error = "character: \"name\" must be 1 to %d characters" % NAME_MAX
		return result
	out.name = character_name
	var class_value: Variant = data.get("class")
	if not class_value is String or not _is_identifier(class_value):
		result.error = "character: \"class\" must name a class"
		return result
	out.class_id = class_value
	for field: String in ["level", "xp", "gold", "revision"]:
		var value: Variant = data.get(field)
		if not SaveFormat.is_whole(value) or float(value) < (1.0 if field == "level" else 0.0):
			result.error = "character: \"%s\" must be a whole number, at least %d" % [field, 1 if field == "level" else 0]
			return result
	out.level = int(data["level"])
	out.xp = int(data["xp"])
	out.gold = int(data["gold"])
	out.revision = int(data["revision"])
	var spent: Variant = data.get("attributes")
	if not spent is Dictionary:
		result.error = "character: \"attributes\" must be an object"
		return result
	for key: Variant in spent:
		var attribute: StringName = StringName(str(key))
		var points: Variant = spent[key]
		if not Stat.ATTRIBUTES.has(attribute):
			result.error = "character: \"%s\" is not an attribute" % key
			return result
		if not SaveFormat.is_whole(points) or float(points) < 0.0 or float(points) > 1e9:
			result.error = "character: attributes.%s must be a whole number, 0 or more" % key
			return result
		if int(points) > 0:
			out.attributes[attribute] = int(points)
	if not data.get("inventory") is Array or (data["inventory"] as Array).size() > MAX_ITEMS:
		result.error = "character: \"inventory\" must be a list of items"
		return result
	for entry: Variant in data["inventory"]:
		var item: Item = Item.parse(entry)
		if item == null:
			result.error = "character: an inventory entry isn't an item"
			return result
		out.inventory.append(item)
	var worn: Equipment = Equipment.parse(data.get("equipment"))
	if worn == null:
		result.error = "character: \"equipment\" must map gear slots to items"
		return result
	out.equipment = worn
	var modifiers: GenModifiers.Result = GenModifiers.parse(data.get("modifiers"))
	if modifiers.modifiers == null:
		result.error = "character: %s" % "; ".join(modifiers.errors)
		return result
	out.modifiers = modifiers.modifiers
	result.character = out
	return result


## The item with this seed in the inventory, or null.
func inventory_item(seed_value: int) -> Item:
	for item: Item in inventory:
		if item.seed_value == seed_value:
			return item
	return null


## Takes the item with this seed out of the inventory; returns it, or null.
func take_from_inventory(seed_value: int) -> Item:
	for i: int in inventory.size():
		if inventory[i].seed_value == seed_value:
			var item: Item = inventory[i]
			inventory.remove_at(i)
			return item
	return null


## Its items as one comparable value (inventory and equipment), to tell whether they
## changed between two revisions.
func items_signature() -> String:
	var data: Dictionary = to_data()
	return JSON.stringify([data["inventory"], data["equipment"]], "", true)


static func _is_identifier(text: String) -> bool:
	if text.is_empty() or text.length() > 64:
		return false
	for c: String in text:
		if not (c >= "a" and c <= "z") and not (c >= "0" and c <= "9") and c != "_":
			return false
	return true
