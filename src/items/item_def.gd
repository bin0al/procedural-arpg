class_name ItemDef
extends RefCounted
## One kind of item (Q38, docs/systems/items-loot.md), from data/items/items.json. Every
## item of a kind shares these fields; what differs between two drops of it is their
## Item record (appearance seed and applied affixes). ItemCatalog reads and checks them.
##
## Effects are bonuses keyed by attribute (whole points) or stat (fractions: 0.05 is +5%),
## as in data/stats.json.

const WEAPON: StringName = &"weapon"
const ARMOUR: StringName = &"armour"
const JEWELRY: StringName = &"jewelry"
const AFFIX: StringName = &"affix"
const KINDS: Array[StringName] = [WEAPON, ARMOUR, JEWELRY, AFFIX]

## Inventory sections (Q32), in screen order.
const SECTIONS: PackedStringArray = ["Weapons", "Armor", "Consumables", "Crafting", "Misc"]

var id: String = ""
var display_name: String = ""
var kind: StringName = ARMOUR
## The gear slot it equips to: a weapon's is its class's hand (a light weapon's is the
## mainhand, though it may also go in the offhand). Empty for affixes.
var slot: StringName = &""
var rarity: String = "common"
## In its rarity's global pool (every enemy that can drop the rarity can drop it).
var global: bool = false
var gold_value: int = 0
## The character level needed to equip it (or apply it, for an affix).
var level: int = 1
var affix_slots: int = 0
## Added to the character's base threat (D1: gear adds threat), as a fraction.
var threat: float = 0.0
## Its damage reduction layer (Q37), 0 for none, with tag modifiers.
var resistance: float = 0.0
var tag_resistances: Dictionary[StringName, float] = {}
## Attribute -> points, stat -> fraction.
var effects: Dictionary[StringName, float] = {}
var flavour: String = ""
# Weapons.
var weapon_class: String = ""
var damage: float = 0.0
## Attacks per second.
var speed: float = 0.0
var crit_rate: float = 0.0
var crit_damage: float = 0.0
var tags: Array[StringName] = []
# Affixes.
## The kinds of gear it can be applied to; empty for any.
var fits: Array[StringName] = []
## A weapon affix's element: weapons merge affixes by element counts.
var element: String = ""
## Affix slots it takes when applied.
var size: int = 1


func is_gear() -> bool:
	return kind != AFFIX


func is_weapon() -> bool:
	return kind == WEAPON


## Damage per second, before the character's bonuses.
func dps() -> float:
	return damage * speed


## Its inventory section (Q32).
func section() -> String:
	match kind:
		WEAPON:
			return SECTIONS[0]
		ARMOUR, JEWELRY:
			return SECTIONS[1]
		AFFIX:
			return SECTIONS[3]
	return SECTIONS[4]
