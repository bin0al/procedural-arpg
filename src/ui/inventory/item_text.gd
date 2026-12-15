class_name ItemText
extends RefCounted
## What the inventory says about items (Q32): an item's info pane, and the changes
## equipping one would make. Pure functions of the data, so the screens only lay them
## out. Weapons show damage per hit, attacks per second and DPS after the wearer's
## bonuses (Q37); crit rate reads as a share of the base rate (stats.md).


## "+5% move speed", "+2 Might", "-15% max HP".
static func effect_line(key: StringName, amount: float) -> String:
	if Stat.ATTRIBUTES.has(key):
		return "%s%d %s" % ["+" if amount >= 0.0 else "", roundi(amount), StatTable.shared().names.get(key, String(key))]
	return "%s %s" % [percent(amount), stat_label(key)]


## "+5%", "-12.5%".
static func percent(amount: float) -> String:
	var text: String = str(snappedf(amount * 100.0, 0.1)).trim_suffix(".0")
	return ("+" if amount >= 0.0 else "") + text + "%"


static func stat_label(stat: StringName) -> String:
	match stat:
		Stat.CRIT_RATE:
			return "crit rate (of the base rate)"
		Stat.GOLD_FIND:
			return "gold found"
		Stat.BASE_THREAT:
			return "threat"
	return CharacterMenus.stat_label(stat)


## The item's name and its rarity's colour.
static func title_color(item: Item, catalog: ItemCatalog) -> Color:
	var def: ItemDef = item.def(catalog)
	var rarity: ItemCatalog.Rarity = catalog.rarity(def.rarity) if def != null else null
	return rarity.color if rarity != null else MenuTheme.DIM


## "Rare chest armour", "Common dagger (light: either hand)".
static func kind_line(def: ItemDef, catalog: ItemCatalog) -> String:
	var rarity: ItemCatalog.Rarity = catalog.rarity(def.rarity)
	var what: String = ""
	match def.kind:
		ItemDef.WEAPON:
			var weapon: ItemCatalog.WeaponClass = catalog.weapon_classes.get(def.weapon_class)
			what = weapon.display_name.to_lower() if weapon != null else "weapon"
			match catalog.hand_of(def):
				"light":
					what += " (light: either hand)"
				"offhand":
					what += " (offhand)"
		ItemDef.AFFIX:
			what = "affix"
			if not def.fits.is_empty():
				what += " for %s" % ", ".join(def.fits.map(func(kind: StringName) -> String: return String(kind)))
		_:
			what = slot_name(def.slot).to_lower()
	return "%s %s" % [rarity.display_name if rarity != null else def.rarity, what]


## "Chest armour" for &"chest".
static func slot_name(slot: StringName) -> String:
	match slot:
		&"chest":
			return "Chest armour"
		&"legs":
			return "Leg armour"
		&"mainhand":
			return "Mainhand"
		&"offhand":
			return "Offhand"
	return String(slot).capitalize()


## The info pane's lines for `item`, worn by someone with `sheet` (their stats with
## their current gear): what it is, its numbers, effects, affixes and flavour.
static func info_lines(item: Item, sheet: StatSheet, catalog: ItemCatalog) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var def: ItemDef = item.def(catalog)
	if def == null:
		lines.append("This item is no longer known to the game.")
		return lines
	lines.append(kind_line(def, catalog))
	lines.append("Level %d  ·  %d gold" % [def.level, def.gold_value])
	if def.is_weapon() and def.damage > 0.0:
		var per_hit: float = def.damage * sheet.damage_multiplier(def.tags)
		var per_second: float = def.speed * sheet.attack_speed(def.tags)
		lines.append("Damage per hit %s  ·  %s per second" % [_number(per_hit), _number(per_second)])
		lines.append("DPS %s" % _number(per_hit * per_second))
		lines.append("Base crit rate %s%%%s" % [_number(def.crit_rate * 100.0), "  ·  crit damage %s" % percent(def.crit_damage) if def.crit_damage != 0.0 else ""])
	if def.resistance > 0.0:
		var mods: PackedStringArray = PackedStringArray()
		for tag: StringName in def.tag_resistances:
			mods.append("%s %s" % [percent(def.tag_resistances[tag]), tag])
		lines.append("Resists %s%% of damage%s" % [_number(def.resistance * 100.0), " (%s)" % ", ".join(mods) if not mods.is_empty() else ""])
	if def.threat != 0.0:
		lines.append(effect_line(Stat.BASE_THREAT, def.threat))
	for key: StringName in def.effects:
		lines.append(effect_line(key, def.effects[key]))
	if def.kind == ItemDef.AFFIX and not def.element.is_empty():
		lines.append("Adds %s to a weapon; merges with other elements" % def.element)
	if def.is_gear() and def.affix_slots > 0:
		var names: PackedStringArray = PackedStringArray()
		for applied: Variant in item.affixes:
			var ids: Array = applied if applied is Array else [applied]
			var parts: PackedStringArray = PackedStringArray()
			for affix_id: String in ids:
				var affix: ItemDef = catalog.item(affix_id)
				parts.append(affix.display_name if affix != null else affix_id)
			names.append(" + ".join(parts))
		var element: String = item.element_name(catalog)
		lines.append("Affixes %d/%d%s%s" % [item.used_affix_slots(catalog), def.affix_slots, ": " + ", ".join(names) if not names.is_empty() else "", "  (%s)" % element if not element.is_empty() else ""])
		var from_affixes: Dictionary[StringName, float] = item.affix_effects(catalog)
		for key: StringName in from_affixes:
			lines.append("  " + effect_line(key, from_affixes[key]))
	if not def.flavour.is_empty():
		lines.append("")
		lines.append("\"%s\"" % def.flavour)
	return lines


## What equipping changes for a character: max HP and MP, damage reduction, weapon DPS
## and every stat bonus, as "+5% move speed" lines. Empty when nothing changes.
static func change_lines(points: Dictionary[StringName, int], before: Equipment, after: Equipment, class_def: PlayerClassDef, level: int, catalog: ItemCatalog) -> PackedStringArray:
	var table: StatTable = StatTable.shared()
	var was: GearStats = GearStats.compute(points, before, catalog, table)
	var will: GearStats = GearStats.compute(points, after, catalog, table)
	var lines: PackedStringArray = PackedStringArray()
	var hp_base: float = class_def.max_hp * ProgressionTable.shared().hp_factor(level)
	_absolute(lines, "max HP", hp_base * was.sheet.multiplier(Stat.MAX_HP), hp_base * will.sheet.multiplier(Stat.MAX_HP))
	_absolute(lines, "max MP", class_def.max_mp * was.sheet.multiplier(Stat.MAX_MP), class_def.max_mp * will.sheet.multiplier(Stat.MAX_MP))
	var reduction_was: float = _reduction(class_def, was)
	var reduction_will: float = _reduction(class_def, will)
	if absf(reduction_will - reduction_was) > 0.0005:
		lines.append("%s damage reduction (%s%% in all)" % [percent(reduction_will - reduction_was), _number(reduction_will * 100.0)])
	var dps_was: float = weapon_dps(before.item_in(ItemCatalog.MAINHAND), was.sheet, catalog)
	var dps_will: float = weapon_dps(after.item_in(ItemCatalog.MAINHAND), will.sheet, catalog)
	if absf(dps_will - dps_was) > 0.05:
		lines.append("%s%s weapon DPS" % ["+" if dps_will >= dps_was else "", _number(dps_will - dps_was)])
	for stat: StringName in Stat.STATS:
		var difference: float = will.sheet.bonus(stat) - was.sheet.bonus(stat)
		if absf(difference) > 0.0005 and stat != Stat.MAX_HP and stat != Stat.MAX_MP:
			lines.append(effect_line(stat, difference))
	return lines


## A mainhand weapon's DPS after the bonuses in `sheet`, or 0.
static func weapon_dps(item: Item, sheet: StatSheet, catalog: ItemCatalog) -> float:
	var def: ItemDef = item.def(catalog) if item != null else null
	if def == null or not def.is_weapon():
		return 0.0
	return def.damage * sheet.damage_multiplier(def.tags) * def.speed * sheet.attack_speed(def.tags)


## The share of an untagged hit all armour layers remove together.
static func _reduction(class_def: PlayerClassDef, stats: GearStats) -> float:
	var layers: Array[ReductionLayer] = [ReductionLayer.new(class_def.defense)]
	layers.append_array(stats.layers)
	return 1.0 - DamageRules.reduce(1.0, layers, [])


static func _absolute(lines: PackedStringArray, label: String, was: float, will: float) -> void:
	if absf(will - was) >= 0.5:
		lines.append("%s%d %s" % ["+" if will >= was else "", roundi(will - was), label])


static func _number(value: float) -> String:
	return str(snappedf(value, 0.1)).trim_suffix(".0")
