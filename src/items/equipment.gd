class_name Equipment
extends RefCounted
## What a character wears: one item per gear slot (Q32, Q38: every slot is unique). The
## rules for what goes where are here, as pure functions; GameSession applies them on
## the host and keeps the character's inventory in step.
##
## Hands (Q38): a weapon of a mainhand or offhand class goes only in that hand. A light
## weapon goes in the mainhand, or in the offhand while the mainhand holds a weapon of
## the same class (dual wielding). A change that leaves a light offhand weapon without
## its same-class mainhand also returns it to the inventory (Q38, Proposed): taking the
## mainhand dagger off, or putting a sword there, returns the offhand dagger.
##
## Each of the two weapon sets having its own hands (R1, Leaning) isn't built: there is
## one mainhand and one offhand for now.

var slots: Dictionary[StringName, Item] = {}


func item_in(slot: StringName) -> Item:
	return slots.get(slot)


func is_empty() -> bool:
	return slots.is_empty()


## Every equipped item, in the catalog's slot order.
func items(catalog: ItemCatalog) -> Array[Item]:
	var out: Array[Item] = []
	for slot: StringName in catalog.slots:
		if slots.has(slot):
			out.append(slots[slot])
	return out


func find(seed_value: int) -> StringName:
	for slot: StringName in slots:
		if slots[slot].seed_value == seed_value:
			return slot
	return &""


## The slot `item` would go in: its own, or for a light weapon the offhand if
## `offhand` (the Q32 hand switch).
static func slot_for(def: ItemDef, catalog: ItemCatalog, offhand: bool) -> StringName:
	if def == null or not def.is_gear():
		return &""
	if offhand and catalog.hand_of(def) == "light":
		return ItemCatalog.OFFHAND
	return def.slot


## Why `item` can't go in `slot` for a character of `level`, or "".
func equip_refusal(item: Item, slot: StringName, catalog: ItemCatalog, level: int) -> String:
	var def: ItemDef = item.def(catalog) if item != null else null
	if def == null:
		return "That item is unknown"
	if not def.is_gear():
		return "%s isn't gear" % def.display_name
	if def.level > level:
		return "%s needs level %d" % [def.display_name, def.level]
	if not catalog.slots.has(slot):
		return "No such slot"
	var hand: String = catalog.hand_of(def)
	if hand == "light":
		if slot == ItemCatalog.OFFHAND:
			var main: ItemDef = item_in(ItemCatalog.MAINHAND).def(catalog) if item_in(ItemCatalog.MAINHAND) != null else null
			if main == null or main.weapon_class != def.weapon_class:
				return "A %s goes in the offhand only beside one in the mainhand" % _class_name(def, catalog).to_lower()
			return ""
		return "" if slot == ItemCatalog.MAINHAND else "%s goes in a hand" % def.display_name
	return "" if slot == def.slot else "%s goes in the %s slot" % [def.display_name, slot]


## Puts `item` in `slot` (checked with equip_refusal() first). Returns what leaves:
## the item that was there and any offhand weapon that depended on the mainhand.
func equip(item: Item, slot: StringName, catalog: ItemCatalog) -> Array[Item]:
	var out: Array[Item] = []
	if slots.has(slot):
		out.append(slots[slot])
	slots[slot] = item
	out.append_array(_drop_orphans(catalog))
	return out


## Takes the item out of `slot`. Returns what leaves: it, and any offhand weapon that
## depended on it.
func unequip(slot: StringName, catalog: ItemCatalog) -> Array[Item]:
	var out: Array[Item] = []
	if not slots.has(slot):
		return out
	out.append(slots[slot])
	slots.erase(slot)
	out.append_array(_drop_orphans(catalog))
	return out


func _drop_orphans(catalog: ItemCatalog) -> Array[Item]:
	var off: Item = item_in(ItemCatalog.OFFHAND)
	var off_def: ItemDef = off.def(catalog) if off != null else null
	if off_def == null or catalog.hand_of(off_def) != "light":
		return []
	var main: Item = item_in(ItemCatalog.MAINHAND)
	var main_def: ItemDef = main.def(catalog) if main != null else null
	if main_def != null and main_def.weapon_class == off_def.weapon_class:
		return []
	slots.erase(ItemCatalog.OFFHAND)
	return [off]


func copy() -> Equipment:
	var out: Equipment = Equipment.new()
	for slot: StringName in slots:
		out.slots[slot] = slots[slot].copy()
	return out


func to_data() -> Dictionary:
	var out: Dictionary = {}
	for slot: StringName in slots:
		out[String(slot)] = slots[slot].to_data()
	return out


## Equipment from saved data, or null if it isn't. Slots are checked against the
## catalog only for being names; a slot the catalog no longer has keeps its item.
static func parse(data: Variant) -> Equipment:
	if not data is Dictionary or (data as Dictionary).size() > 32:
		return null
	var out: Equipment = Equipment.new()
	for key: Variant in data:
		var item: Item = Item.parse(data[key])
		if not key is String or not JsonCheck.is_snake_case(key) or item == null:
			return null
		out.slots[StringName(key)] = item
	return out


static func _class_name(def: ItemDef, catalog: ItemCatalog) -> String:
	var weapon: ItemCatalog.WeaponClass = catalog.weapon_classes.get(def.weapon_class)
	return weapon.display_name if weapon != null else def.weapon_class
