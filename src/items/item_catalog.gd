class_name ItemCatalog
extends RefCounted
## Every item kind and the rules around them (Q38, docs/systems/items-loot.md), from
## data/items/ (Q19):
##
## - rules.json: the eleven gear slots and which are jewelry, the seven rarities and
##   their unmodified share of drops, the share of a drop picked from the enemy's own
##   pool (the rest from the global pool), weapon classes (their hand rule and the
##   baseline damage and speed an item of the class is measured against), and affix
##   combinations: weapons merge by element counts ("fire=1,frost=1", elements sorted),
##   other gear by pairs of affix IDs ("a+b", sorted).
## - items.json: the item kinds, by ID (ItemDef).
##
## Hand rules (Q38): "mainhand" and "offhand" classes go only there; "light" ones go in
## the mainhand, or in the offhand beside a mainhand weapon of the same class.

const RULES_PATH: String = "res://data/items/rules.json"
const ITEMS_PATH: String = "res://data/items/items.json"
const FORMAT_VERSION: int = 1
const RULES_FIELDS: Array[String] = ["format_version", "slots", "jewelry", "rarities", "own_pool_share", "weapon_classes", "weapon_combinations", "gear_combinations"]
const RARITY_FIELDS: Array[String] = ["id", "name", "share", "color"]
const CLASS_FIELDS: Array[String] = ["name", "hand", "damage", "speed"]
const COMBINATION_FIELDS: Array[String] = ["name", "effects"]
const ITEM_FIELDS: Array[String] = [
	"name", "kind", "slot", "rarity", "global", "gold", "level", "affix_slots", "threat",
	"resistance", "tag_resistances", "effects", "flavour", "weapon_class", "damage", "speed",
	"crit_rate", "crit_damage", "tags", "fits", "element", "size",
]
const HANDS: Array[String] = ["mainhand", "offhand", "light"]
const MAINHAND: StringName = &"mainhand"
const OFFHAND: StringName = &"offhand"


class Rarity:
	var id: String = ""
	var display_name: String = ""
	var share: float = 0.0
	var color: Color = Color.WHITE


class WeaponClass:
	var id: String = ""
	var display_name: String = ""
	## "mainhand", "offhand" or "light".
	var hand: String = "mainhand"
	## What an item of this class is measured against (D1's baseline): damage per hit and
	## attacks per second. An item at the baseline changes nothing.
	var damage: float = 0.0
	var speed: float = 0.0


class Combination:
	var display_name: String = ""
	var effects: Dictionary[StringName, float] = {}


class Result:
	## Null when there are errors.
	var catalog: ItemCatalog = null
	var errors: PackedStringArray = PackedStringArray()


static var _shared: ItemCatalog = null

## Gear slots, in Gear screen order.
var slots: Array[StringName] = []
var jewelry_slots: Array[StringName] = []
## Rarities from most to least common.
var rarities: Array[Rarity] = []
var own_pool_share: float = 0.7
var weapon_classes: Dictionary[String, WeaponClass] = {}
var weapon_combinations: Dictionary[String, Combination] = {}
var gear_combinations: Dictionary[String, Combination] = {}
var items: Dictionary[String, ItemDef] = {}


## The game's catalog, loaded once. Errors are logged and leave an empty catalog.
static func shared() -> ItemCatalog:
	if _shared == null:
		var result: Result = load_files()
		for error: String in result.errors:
			push_error(error)
		_shared = result.catalog if result.catalog != null else ItemCatalog.new()
	return _shared


static func load_files(rules_path: String = RULES_PATH, items_path: String = ITEMS_PATH) -> Result:
	for path: String in [rules_path, items_path]:
		if not FileAccess.file_exists(path):
			var missing: Result = Result.new()
			missing.errors.append("%s: missing" % path)
			return missing
	return parse(FileAccess.get_file_as_string(rules_path), FileAccess.get_file_as_string(items_path))


static func parse(rules_text: String, items_text: String) -> Result:
	var result: Result = Result.new()
	var catalog: ItemCatalog = ItemCatalog.new()
	var rules: Variant = SaveFormat.parse_json(rules_text)
	var item_data: Variant = SaveFormat.parse_json(items_text)
	if not rules is Dictionary:
		result.errors.append("rules.json: not a JSON object")
	if not item_data is Dictionary:
		result.errors.append("items.json: not a JSON object")
	if not result.errors.is_empty():
		return result
	catalog._read_rules(rules, result.errors)
	if result.errors.is_empty():
		catalog._read_items(item_data, result.errors)
	if result.errors.is_empty():
		catalog._check_combinations(result.errors)
	if result.errors.is_empty():
		result.catalog = catalog
	return result


func item(item_id: String) -> ItemDef:
	return items.get(item_id)


func rarity(rarity_id: String) -> Rarity:
	for entry: Rarity in rarities:
		if entry.id == rarity_id:
			return entry
	return null


## A rarity's place from most common (0) to least, or -1.
func rarity_rank(rarity_id: String) -> int:
	for i: int in rarities.size():
		if rarities[i].id == rarity_id:
			return i
	return -1


func is_jewelry_slot(slot: StringName) -> bool:
	return jewelry_slots.has(slot)


## The hand rule of a weapon kind: "mainhand", "offhand" or "light" ("" if not a weapon).
func hand_of(def: ItemDef) -> String:
	if def == null or not def.is_weapon():
		return ""
	var weapon: WeaponClass = weapon_classes.get(def.weapon_class)
	return weapon.hand if weapon != null else ""


## The global pool of a rarity: item IDs, sorted.
func global_pool(rarity_id: String) -> PackedStringArray:
	var pool: PackedStringArray = PackedStringArray()
	for item_id: String in items:
		var def: ItemDef = items[item_id]
		if def.global and def.rarity == rarity_id:
			pool.append(item_id)
	pool.sort()
	return pool


## The key of an element count for weapon_combinations: "fire=1,frost=1".
static func weapon_key(counts: Dictionary) -> String:
	var elements: Array = counts.keys()
	elements.sort()
	var parts: PackedStringArray = PackedStringArray()
	for element: Variant in elements:
		if int(counts[element]) > 0:
			parts.append("%s=%d" % [element, int(counts[element])])
	return ",".join(parts)


## The key of an affix pair for gear_combinations: "a+b", sorted.
static func pair_key(a: String, b: String) -> String:
	return "%s+%s" % [a, b] if a < b else "%s+%s" % [b, a]


func _read_rules(data: Dictionary, errors: PackedStringArray) -> void:
	for key: String in JsonCheck.unknown_keys(data, RULES_FIELDS):
		errors.append("rules.json: unknown field \"%s\"" % key)
	if not JsonCheck.is_int(data.get("format_version"), FORMAT_VERSION):
		errors.append("rules.json: format_version must be %d" % FORMAT_VERSION)
	for name_list: Array in [["slots", slots], ["jewelry", jewelry_slots]]:
		var value: Variant = data.get(name_list[0])
		if not value is Array or (value as Array).is_empty():
			errors.append("rules.json: \"%s\" must be a list of names" % name_list[0])
			continue
		for entry: Variant in value:
			if not entry is String or not JsonCheck.is_snake_case(entry):
				errors.append("rules.json: %s: \"%s\" isn't a snake_case name" % [name_list[0], entry])
				continue
			(name_list[1] as Array).append(StringName(entry))
	for slot: StringName in jewelry_slots:
		if not slots.has(slot):
			errors.append("rules.json: jewelry slot \"%s\" isn't a slot" % slot)
	for needed: StringName in [MAINHAND, OFFHAND]:
		if not slots.has(needed):
			errors.append("rules.json: slots must include \"%s\"" % needed)
	var rarity_list: Variant = data.get("rarities")
	if not rarity_list is Array or (rarity_list as Array).is_empty():
		errors.append("rules.json: \"rarities\" must be a list")
	else:
		for entry: Variant in rarity_list:
			_read_rarity(entry, errors)
	var share: Variant = data.get("own_pool_share")
	if JsonCheck.is_number(share) and float(share) >= 0.0 and float(share) <= 1.0:
		own_pool_share = float(share)
	else:
		errors.append("rules.json: \"own_pool_share\" must be a number from 0 to 1")
	var classes: Variant = data.get("weapon_classes")
	if not classes is Dictionary:
		errors.append("rules.json: \"weapon_classes\" must be an object")
	else:
		for class_id: Variant in classes:
			_read_weapon_class(str(class_id), classes[class_id], errors)
	for table: Array in [["weapon_combinations", weapon_combinations], ["gear_combinations", gear_combinations]]:
		var value: Variant = data.get(table[0], {})
		if not value is Dictionary:
			errors.append("rules.json: \"%s\" must be an object" % table[0])
			continue
		for key: Variant in value:
			var combination: Combination = _read_combination("rules.json: %s.%s" % [table[0], key], value[key], errors)
			if combination != null:
				(table[1] as Dictionary)[str(key)] = combination


func _read_rarity(entry: Variant, errors: PackedStringArray) -> void:
	if not entry is Dictionary:
		errors.append("rules.json: each rarity must be an object")
		return
	var data: Dictionary = entry
	for key: String in JsonCheck.unknown_keys(data, RARITY_FIELDS):
		errors.append("rules.json: rarity: unknown field \"%s\"" % key)
	var out: Rarity = Rarity.new()
	if not data.get("id") is String or not JsonCheck.is_snake_case(data.get("id")) or rarity(data.get("id")) != null:
		errors.append("rules.json: each rarity needs a unique snake_case \"id\"")
		return
	out.id = data.id
	out.display_name = str(data.get("name", out.id))
	if not JsonCheck.is_number(data.get("share")) or float(data.share) < 0.0 or float(data.share) > 1.0:
		errors.append("rules.json: rarity %s: \"share\" must be a number from 0 to 1" % out.id)
	else:
		out.share = float(data.share)
	if JsonCheck.is_color(data.get("color")):
		out.color = Color.html(data.color)
	else:
		errors.append("rules.json: rarity %s: \"color\" must be \"#rrggbb\" in lowercase" % out.id)
	rarities.append(out)


func _read_weapon_class(class_id: String, entry: Variant, errors: PackedStringArray) -> void:
	var where: String = "rules.json: weapon_classes.%s" % class_id
	if not JsonCheck.is_snake_case(class_id) or not entry is Dictionary:
		errors.append("%s must be a snake_case name with an object" % where)
		return
	var data: Dictionary = entry
	for key: String in JsonCheck.unknown_keys(data, CLASS_FIELDS):
		errors.append("%s: unknown field \"%s\"" % [where, key])
	var out: WeaponClass = WeaponClass.new()
	out.id = class_id
	out.display_name = str(data.get("name", class_id))
	if not data.get("hand") in HANDS:
		errors.append("%s: \"hand\" must be one of %s" % [where, HANDS])
	else:
		out.hand = data.hand
	for field: String in ["damage", "speed"]:
		var value: Variant = data.get(field, 0)
		if not JsonCheck.is_number(value) or float(value) < 0.0:
			errors.append("%s: \"%s\" must be a number, 0 or more" % [where, field])
		else:
			out.set(field, float(value))
	weapon_classes[class_id] = out


func _read_combination(where: String, entry: Variant, errors: PackedStringArray) -> Combination:
	if not entry is Dictionary:
		errors.append("%s must be an object" % where)
		return null
	var data: Dictionary = entry
	for key: String in JsonCheck.unknown_keys(data, COMBINATION_FIELDS):
		errors.append("%s: unknown field \"%s\"" % [where, key])
	var out: Combination = Combination.new()
	out.display_name = str(data.get("name", ""))
	out.effects = _read_effects(where, data.get("effects", {}), errors)
	return out


## Effects: attribute -> whole points, stat -> a fraction from -1 to 10.
static func _read_effects(where: String, value: Variant, errors: PackedStringArray) -> Dictionary[StringName, float]:
	var out: Dictionary[StringName, float] = {}
	if not value is Dictionary:
		errors.append("%s: \"effects\" must be an object" % where)
		return out
	for key: Variant in value:
		var effect: StringName = StringName(str(key))
		var amount: Variant = value[key]
		if Stat.ATTRIBUTES.has(effect):
			if not JsonCheck.is_int(amount) or absi(int(amount)) > 1000:
				errors.append("%s: effects.%s must be whole attribute points" % [where, key])
				continue
		elif Stat.STATS.has(effect):
			if not JsonCheck.is_number(amount) or float(amount) < -1.0 or float(amount) > 10.0:
				errors.append("%s: effects.%s must be a number from -1 to 10" % [where, key])
				continue
		else:
			errors.append("%s: effects: \"%s\" is neither an attribute nor a stat" % [where, key])
			continue
		out[effect] = float(amount)
	return out


func _read_items(data: Dictionary, errors: PackedStringArray) -> void:
	for key: String in JsonCheck.unknown_keys(data, ["format_version", "items"]):
		errors.append("items.json: unknown field \"%s\"" % key)
	if not JsonCheck.is_int(data.get("format_version"), FORMAT_VERSION):
		errors.append("items.json: format_version must be %d" % FORMAT_VERSION)
	var entries: Variant = data.get("items")
	if not entries is Dictionary:
		errors.append("items.json: \"items\" must be an object")
		return
	for item_id: Variant in entries:
		var def: ItemDef = _read_item(str(item_id), entries[item_id], errors)
		if def != null:
			items[def.id] = def


func _read_item(item_id: String, entry: Variant, errors: PackedStringArray) -> ItemDef:
	var where: String = "items.json: %s" % item_id
	if not JsonCheck.is_snake_case(item_id) or not entry is Dictionary:
		errors.append("%s must be a snake_case ID with an object" % where)
		return null
	var data: Dictionary = entry
	var count: int = errors.size()
	for key: String in JsonCheck.unknown_keys(data, ITEM_FIELDS):
		errors.append("%s: unknown field \"%s\"" % [where, key])
	var def: ItemDef = ItemDef.new()
	def.id = item_id
	if not data.get("name") is String or (data.name as String).is_empty():
		errors.append("%s: \"name\" must be a non-empty string" % where)
	else:
		def.display_name = data.name
	if not StringName(str(data.get("kind", ""))) in ItemDef.KINDS:
		errors.append("%s: \"kind\" must be one of %s" % [where, ItemDef.KINDS])
		return null
	def.kind = StringName(data.kind)
	if rarity(str(data.get("rarity", ""))) == null:
		errors.append("%s: \"rarity\" must be a rarity in rules.json" % where)
	else:
		def.rarity = data.rarity
	def.global = data.get("global", false) == true
	def.flavour = str(data.get("flavour", ""))
	def.gold_value = _whole(data, "gold", 0, 1000000, 0, where, errors)
	def.level = _whole(data, "level", 1, 1000, 1, where, errors)
	def.effects = _read_effects(where, data.get("effects", {}), errors)
	if def.kind == ItemDef.AFFIX:
		_read_affix_fields(def, data, where, errors)
	else:
		_read_gear_fields(def, data, where, errors)
	return def if errors.size() == count else null


func _read_gear_fields(def: ItemDef, data: Dictionary, where: String, errors: PackedStringArray) -> void:
	for field: String in ["fits", "element", "size"]:
		if data.has(field):
			errors.append("%s: \"%s\" is for affixes" % [where, field])
	def.affix_slots = _whole(data, "affix_slots", 0, 12, 0, where, errors)
	def.threat = _fraction(data, "threat", -1.0, 1.0, where, errors)
	def.resistance = _fraction(data, "resistance", 0.0, 1.0, where, errors)
	var mods: Variant = data.get("tag_resistances", {})
	if not mods is Dictionary:
		errors.append("%s: \"tag_resistances\" must be an object" % where)
	else:
		for tag: Variant in mods:
			if DamageTag.damage_stat(StringName(str(tag))) == &"" or not JsonCheck.is_number(mods[tag]) or absf(float(mods[tag])) > 1.0:
				errors.append("%s: tag_resistances.%s must be a damage tag with a number from -1 to 1" % [where, tag])
			else:
				def.tag_resistances[StringName(str(tag))] = float(mods[tag])
	if def.kind == ItemDef.WEAPON:
		var weapon: WeaponClass = weapon_classes.get(str(data.get("weapon_class", "")))
		if weapon == null:
			errors.append("%s: \"weapon_class\" must be a class in rules.json" % where)
			return
		if data.has("slot"):
			errors.append("%s: a weapon's slot follows from its class" % where)
		def.weapon_class = weapon.id
		def.slot = OFFHAND if weapon.hand == "offhand" else MAINHAND
		def.damage = _fraction(data, "damage", 0.0, 1e6, where, errors)
		def.speed = _fraction(data, "speed", 0.0, 100.0, where, errors)
		def.crit_rate = _fraction(data, "crit_rate", 0.0, 1.0, where, errors)
		def.crit_damage = _fraction(data, "crit_damage", 0.0, 10.0, where, errors)
		var tag_list: Variant = data.get("tags", [])
		if not tag_list is Array:
			errors.append("%s: \"tags\" must be a list" % where)
		else:
			for tag: Variant in tag_list:
				if DamageTag.damage_stat(StringName(str(tag))) == &"":
					errors.append("%s: \"%s\" isn't a damage tag" % [where, tag])
				else:
					def.tags.append(StringName(str(tag)))
		return
	for field: String in ["weapon_class", "damage", "speed", "crit_rate", "crit_damage", "tags"]:
		if data.has(field):
			errors.append("%s: \"%s\" is for weapons" % [where, field])
	var slot: StringName = StringName(str(data.get("slot", "")))
	if not slots.has(slot) or slot == MAINHAND or slot == OFFHAND:
		errors.append("%s: \"slot\" must be a gear slot other than the hands" % where)
	elif (def.kind == ItemDef.JEWELRY) != jewelry_slots.has(slot):
		errors.append("%s: jewelry goes in the jewelry slots, armour in the others" % where)
	else:
		def.slot = slot


func _read_affix_fields(def: ItemDef, data: Dictionary, where: String, errors: PackedStringArray) -> void:
	for field: String in ["slot", "affix_slots", "threat", "resistance", "tag_resistances", "weapon_class", "damage", "speed", "crit_rate", "crit_damage", "tags"]:
		if data.has(field):
			errors.append("%s: \"%s\" is for gear" % [where, field])
	def.size = _whole(data, "size", 1, 12, 1, where, errors)
	var fit_list: Variant = data.get("fits", [])
	if not fit_list is Array:
		errors.append("%s: \"fits\" must be a list of kinds" % where)
	else:
		for kind: Variant in fit_list:
			var fit: StringName = StringName(str(kind))
			if fit == ItemDef.AFFIX or not fit in ItemDef.KINDS:
				errors.append("%s: fits: \"%s\" isn't a kind of gear" % [where, kind])
			else:
				def.fits.append(fit)
	var element: Variant = data.get("element", "")
	if not element is String or (not (element as String).is_empty() and not JsonCheck.is_snake_case(element)):
		errors.append("%s: \"element\" must be a snake_case name" % where)
	else:
		def.element = element
	if not def.element.is_empty():
		if def.fits.size() != 1 or def.fits[0] != ItemDef.WEAPON:
			errors.append("%s: an element affix must fit weapons only" % where)
		if not def.effects.is_empty():
			errors.append("%s: an element affix's effects come from weapon_combinations" % where)


func _check_combinations(errors: PackedStringArray) -> void:
	for key: String in weapon_combinations:
		var counts: Dictionary = {}
		for part: String in key.split(","):
			var pair: PackedStringArray = part.split("=")
			if pair.size() != 2 or not JsonCheck.is_snake_case(pair[0]) or not pair[1].is_valid_int() or pair[1].to_int() < 1:
				counts = {}
				break
			counts[pair[0]] = pair[1].to_int()
		if counts.is_empty() or weapon_key(counts) != key:
			errors.append("rules.json: weapon_combinations: \"%s\" must read \"element=count,...\" with elements sorted" % key)
	for key: String in gear_combinations:
		var pair: PackedStringArray = key.split("+")
		if pair.size() != 2 or pair_key(pair[0], pair[1]) != key:
			errors.append("rules.json: gear_combinations: \"%s\" must read \"a+b\", sorted" % key)
			continue
		for affix_id: String in pair:
			var def: ItemDef = items.get(affix_id)
			if def == null or def.kind != ItemDef.AFFIX or not def.element.is_empty():
				errors.append("rules.json: gear_combinations: \"%s\" isn't a gear affix" % affix_id)


static func _whole(data: Dictionary, key: String, low: int, high: int, fallback: int, where: String, errors: PackedStringArray) -> int:
	if not data.has(key):
		return fallback
	if JsonCheck.is_int(data[key]) and int(data[key]) >= low and int(data[key]) <= high:
		return int(data[key])
	errors.append("%s: \"%s\" must be a whole number from %d to %d" % [where, key, low, high])
	return fallback


static func _fraction(data: Dictionary, key: String, low: float, high: float, where: String, errors: PackedStringArray) -> float:
	if not data.has(key):
		return 0.0
	if JsonCheck.is_number(data[key]) and float(data[key]) >= low and float(data[key]) <= high:
		return float(data[key])
	errors.append("%s: \"%s\" must be a number from %s to %s" % [where, key, low, high])
	return 0.0
