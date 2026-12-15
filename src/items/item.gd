class_name Item
extends RefCounted
## One item a character owns (Q38): its kind (an ItemDef ID), the seed its appearance is
## generated from (E10, gear-rendering.md), and the affixes applied to it. This is all a
## save stores of an item: never meshes or rolled stats. The seed also tells two items of
## one kind apart, so commands name items by it.
##
## Affixes (Q38) are kept in the order they were applied. An entry is an affix's ID, or
## two IDs merged by a gear combination. A weapon's element affixes merge by count
## instead: its element effect is the weapon combination for how many of each element
## it holds, whatever the order, and an affix that would make a count with no
## combination is refused (and not used up). Other affixes merge with the earliest
## applied unmerged affix they have a gear combination with, or keep their own effects.
##
## An item whose kind isn't in the catalog (data changed since it was saved) is kept as
## it is, does nothing and shows as unknown, so a save never fails over it.

var item_id: String = ""
## 0 .. 2^63 - 1; saved as a decimal string (Q19).
var seed_value: int = 0
## Affix IDs, or [id, id] pairs merged by a gear combination, in the order applied.
var affixes: Array = []


static func make(item_id_value: String, seed_number: int) -> Item:
	var out: Item = Item.new()
	out.item_id = item_id_value
	out.seed_value = seed_number
	return out


func def(catalog: ItemCatalog = null) -> ItemDef:
	return (catalog if catalog != null else ItemCatalog.shared()).item(item_id)


func display_name(catalog: ItemCatalog = null) -> String:
	var found: ItemDef = def(catalog)
	return found.display_name if found != null else "Unknown item (%s)" % item_id


func to_data() -> Dictionary:
	return {"item": item_id, "seed": str(seed_value), "affixes": affixes.duplicate(true)}


func copy() -> Item:
	return parse(to_data())


func same_as(other: Item) -> bool:
	return other != null and other.item_id == item_id and other.seed_value == seed_value


## An item from its saved data, or null if it isn't one.
static func parse(data: Variant) -> Item:
	if not data is Dictionary:
		return null
	var entry: Dictionary = data
	if entry.size() != 3 or not entry.get("item") is String or not JsonCheck.is_snake_case(entry.item):
		return null
	var seed_number: int = SaveFormat.parse_seed(entry.get("seed"))
	if seed_number < 0 or not entry.get("affixes") is Array or (entry.affixes as Array).size() > 64:
		return null
	var out: Item = make(entry.item, seed_number)
	for applied: Variant in entry.affixes:
		if applied is String and JsonCheck.is_snake_case(applied):
			out.affixes.append(applied)
		elif applied is Array and (applied as Array).size() == 2 and applied[0] is String and applied[1] is String \
				and JsonCheck.is_snake_case(applied[0]) and JsonCheck.is_snake_case(applied[1]):
			out.affixes.append([applied[0], applied[1]])
		else:
			return null
	return out


## Affix slots its applied affixes take.
func used_affix_slots(catalog: ItemCatalog) -> int:
	var used: int = 0
	for applied: Variant in affixes:
		for affix_id: String in _ids(applied):
			var affix: ItemDef = catalog.item(affix_id)
			used += affix.size if affix != null else 1
	return used


## What its affixes add: attribute -> points, stat -> fraction.
func affix_effects(catalog: ItemCatalog) -> Dictionary[StringName, float]:
	var out: Dictionary[StringName, float] = {}
	var counts: Dictionary = element_counts(catalog)
	if not counts.is_empty():
		var merged: ItemCatalog.Combination = catalog.weapon_combinations.get(ItemCatalog.weapon_key(counts))
		if merged != null:
			add_effects(out, merged.effects)
	for applied: Variant in affixes:
		if applied is Array:
			var pair: ItemCatalog.Combination = catalog.gear_combinations.get(ItemCatalog.pair_key(applied[0], applied[1]))
			if pair != null:
				add_effects(out, pair.effects)
			continue
		var affix: ItemDef = catalog.item(applied)
		if affix != null and affix.element.is_empty():
			add_effects(out, affix.effects)
	return out


## Element -> how many affixes of it the item holds.
func element_counts(catalog: ItemCatalog) -> Dictionary:
	var counts: Dictionary = {}
	for applied: Variant in affixes:
		if applied is String:
			var affix: ItemDef = catalog.item(applied)
			if affix != null and not affix.element.is_empty():
				counts[affix.element] = int(counts.get(affix.element, 0)) + 1
	return counts


## The name of its merged element, for weapons ("Hellfire"), or "".
func element_name(catalog: ItemCatalog) -> String:
	var counts: Dictionary = element_counts(catalog)
	if counts.is_empty():
		return ""
	var merged: ItemCatalog.Combination = catalog.weapon_combinations.get(ItemCatalog.weapon_key(counts))
	return merged.display_name if merged != null else ""


## Why `affix` can't be applied to this item, or "" if it can (Q38). Doesn't check where
## the character stands: that's the session's.
func affix_refusal(affix: ItemDef, catalog: ItemCatalog) -> String:
	var gear: ItemDef = def(catalog)
	if gear == null or not gear.is_gear():
		return "Affixes go on gear"
	if affix == null or affix.kind != ItemDef.AFFIX:
		return "That isn't an affix"
	if not affix.fits.is_empty() and not affix.fits.has(gear.kind):
		return "%s doesn't fit %s" % [affix.display_name, gear.display_name]
	if used_affix_slots(catalog) + affix.size > gear.affix_slots:
		return "%s has no free affix slot" % gear.display_name
	if not affix.element.is_empty():
		var counts: Dictionary = element_counts(catalog)
		counts[affix.element] = int(counts.get(affix.element, 0)) + 1
		if not catalog.weapon_combinations.has(ItemCatalog.weapon_key(counts)):
			return "Nothing comes of adding %s to %s" % [affix.display_name, gear.display_name]
	return ""


## Applies `affix` (checked with affix_refusal() first). Returns whether it did.
func apply_affix(affix: ItemDef, catalog: ItemCatalog) -> bool:
	if not affix_refusal(affix, catalog).is_empty():
		return false
	if affix.element.is_empty():
		for i: int in affixes.size():
			var earlier: Variant = affixes[i]
			if earlier is String and catalog.gear_combinations.has(ItemCatalog.pair_key(earlier, affix.id)):
				affixes[i] = [earlier, affix.id]
				return true
	affixes.append(affix.id)
	return true


static func _ids(applied: Variant) -> Array:
	return applied if applied is Array else [applied]


static func add_effects(out: Dictionary[StringName, float], effects: Dictionary[StringName, float]) -> void:
	for key: StringName in effects:
		out[key] = out.get(key, 0.0) + effects[key]
