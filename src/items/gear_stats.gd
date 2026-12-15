class_name GearStats
extends RefCounted
## What a character's attributes and equipped gear add up to (Q37, Q38): the stat sheet
## PlayerFighter.apply_stats() takes, the armour layers, and the mainhand weapon's
## numbers. A pure function of its inputs, so the host, every client and the inventory's
## comparison compute the same thing.
##
## - Attribute points from gear add to the character's own; stat effects add to the
##   stat. Threat on gear adds to base threat (D1).
## - Jewelry strength scales everything jewelry gives, its affixes included (Q37). It
##   comes from attributes and non-jewelry gear, so jewelry never feeds it.
## - Each piece with resistance is a reduction layer of its own (Q37). The class's
##   defense stays a layer too, as a placeholder until starting gear replaces it.
## - Weapon placeholder: until weapon classes give their own moves (class design), the
##   mainhand weapon scales the class's own weapon actions by how its damage and speed
##   compare with its class's baseline (rules.json), and sets their base crit rate and
##   crit damage. Offhand weapons give only their effects and resistance.

var sheet: StatSheet = StatSheet.new()
var layers: Array[ReductionLayer] = []
## The mainhand weapon's numbers, or null without one that deals damage.
var weapon: WeaponProfile = null


class WeaponProfile:
	var damage_factor: float = 1.0
	var speed_factor: float = 1.0
	var crit_rate: float = 0.0
	var crit_damage: float = 0.0
	var tags: Array[StringName] = []


## `points`: attribute -> the character's own points (class spread plus points spent).
static func compute(points: Dictionary[StringName, int], equipment: Equipment, catalog: ItemCatalog, table: StatTable) -> GearStats:
	var out: GearStats = GearStats.new()
	var own_points: Dictionary = {}
	for attribute: StringName in points:
		own_points[attribute] = float(points[attribute])
	var gear_stats: StatSheet = StatSheet.new()
	var jewelry_points: Dictionary = {}
	var jewelry_stats: StatSheet = StatSheet.new()
	var jewelry_layers: Array[ItemDef] = []
	for slot: StringName in equipment.slots:
		var item: Item = equipment.slots[slot]
		var def: ItemDef = item.def(catalog)
		if def == null or not def.is_gear():
			continue
		var jewelry: bool = catalog.is_jewelry_slot(slot)
		var effects: Dictionary[StringName, float] = def.effects.duplicate()
		Item.add_effects(effects, item.affix_effects(catalog))
		for key: StringName in effects:
			if Stat.ATTRIBUTES.has(key):
				var target: Dictionary = jewelry_points if jewelry else own_points
				target[key] = float(target.get(key, 0.0)) + effects[key]
			else:
				(jewelry_stats if jewelry else gear_stats).add(key, effects[key])
		gear_stats.add(Stat.BASE_THREAT, def.threat)
		if def.resistance > 0.0 or not def.tag_resistances.is_empty():
			if jewelry:
				jewelry_layers.append(def)
			else:
				out.layers.append(ReductionLayer.new(def.resistance, def.tag_resistances.duplicate()))
	var strength_sheet: StatSheet = table.sheet_for(own_points)
	strength_sheet.add_sheet(gear_stats)
	var strength: float = strength_sheet.multiplier(Stat.JEWELRY_STRENGTH)
	var all_points: Dictionary = own_points.duplicate()
	for attribute: Variant in jewelry_points:
		all_points[attribute] = float(all_points.get(attribute, 0.0)) + float(jewelry_points[attribute]) * strength
	out.sheet = table.sheet_for(all_points)
	out.sheet.add_sheet(gear_stats)
	for stat: StringName in Stat.STATS:
		out.sheet.add(stat, jewelry_stats.bonus(stat) * strength)
	for def: ItemDef in jewelry_layers:
		var mods: Dictionary[StringName, float] = {}
		for tag: StringName in def.tag_resistances:
			mods[tag] = def.tag_resistances[tag] * strength
		out.layers.append(ReductionLayer.new(minf(def.resistance * strength, 0.9), mods))
	out.weapon = _weapon_profile(equipment.item_in(ItemCatalog.MAINHAND), catalog)
	return out


static func _weapon_profile(item: Item, catalog: ItemCatalog) -> WeaponProfile:
	var def: ItemDef = item.def(catalog) if item != null else null
	if def == null or not def.is_weapon() or def.damage <= 0.0:
		return null
	var weapon_class: ItemCatalog.WeaponClass = catalog.weapon_classes.get(def.weapon_class)
	var profile: WeaponProfile = WeaponProfile.new()
	if weapon_class != null and weapon_class.damage > 0.0:
		profile.damage_factor = def.damage / weapon_class.damage
	if weapon_class != null and weapon_class.speed > 0.0 and def.speed > 0.0:
		profile.speed_factor = def.speed / weapon_class.speed
	profile.crit_rate = def.crit_rate
	profile.crit_damage = def.crit_damage
	profile.tags = def.tags.duplicate()
	return profile
