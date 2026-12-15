class_name EnemyLoot
extends RefCounted
## What an enemy can drop (Q38): its item drop chance, its gold range, the rarities it
## drops and its own items. The "loot" object of an enemy's JSON:
##
##   "loot": {"drop_chance": 0.3, "gold": [2, 9], "rarities": ["common", "uncommon"],
##            "items": ["chain_hauberk"]}
##
## An enemy without one drops nothing. Rarities and items are checked against the item
## catalog by check(), not while the enemy loads.

const FIELDS: Array[String] = ["drop_chance", "gold", "rarities", "items"]

var drop_chance: float = 0.0
var gold_min: int = 0
var gold_max: int = 0
var rarities: PackedStringArray = PackedStringArray()
## Its own items, any rarity: each rarity's own pool is the ones of that rarity.
var items: PackedStringArray = PackedStringArray()


## Reads "loot"; problems go to `fail` (a Callable(message: String)).
static func parse(data: Variant, fail: Callable) -> EnemyLoot:
	var out: EnemyLoot = EnemyLoot.new()
	if not data is Dictionary:
		fail.call("\"loot\" must be an object")
		return out
	var entry: Dictionary = data
	for key: String in JsonCheck.unknown_keys(entry, FIELDS):
		fail.call("loot: unknown field \"%s\"" % key)
	var chance: Variant = entry.get("drop_chance", 0.0)
	if JsonCheck.is_number(chance) and float(chance) >= 0.0 and float(chance) <= 1.0:
		out.drop_chance = float(chance)
	else:
		fail.call("loot: \"drop_chance\" must be a number from 0 to 1")
	var gold: Variant = entry.get("gold", [0, 0])
	if gold is Array and (gold as Array).size() == 2 and JsonCheck.is_int(gold[0]) and JsonCheck.is_int(gold[1]) \
			and int(gold[0]) >= 0 and int(gold[1]) >= int(gold[0]) and int(gold[1]) <= 1000000:
		out.gold_min = int(gold[0])
		out.gold_max = int(gold[1])
	else:
		fail.call("loot: \"gold\" must be [least, most], whole numbers from 0")
	for field: String in ["rarities", "items"]:
		var names: Variant = entry.get(field, [])
		if not names is Array:
			fail.call("loot: \"%s\" must be a list of IDs" % field)
			continue
		for name_value: Variant in names:
			if not name_value is String or not JsonCheck.is_snake_case(name_value):
				fail.call("loot: %s: \"%s\" isn't an ID" % [field, name_value])
			elif field == "rarities":
				out.rarities.append(name_value)
			else:
				out.items.append(name_value)
	return out


## Problems with the rarities and items against `catalog`.
func check(catalog: ItemCatalog) -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	for rarity_id: String in rarities:
		if catalog.rarity(rarity_id) == null:
			errors.append("loot: \"%s\" isn't a rarity" % rarity_id)
	for item_id: String in items:
		var def: ItemDef = catalog.item(item_id)
		if def == null:
			errors.append("loot: \"%s\" isn't an item" % item_id)
		elif not rarities.has(def.rarity):
			errors.append("loot: %s is %s, a rarity this enemy doesn't drop" % [item_id, def.rarity])
	return errors


## Its own items of `rarity_id`, sorted.
func own_pool(rarity_id: String, catalog: ItemCatalog) -> PackedStringArray:
	var pool: PackedStringArray = PackedStringArray()
	for item_id: String in items:
		var def: ItemDef = catalog.item(item_id)
		if def != null and def.rarity == rarity_id:
			pool.append(item_id)
	pool.sort()
	return pool
