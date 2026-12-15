class_name Stat
extends RefCounted
## Stat and attribute IDs (docs/systems/stats.md, Q37). They are the keys in
## data/stats.json and in StatSheet. Every stat is a bonus that starts at 0 and is
## applied once to its base: +0.1 is +10%.

## Attributes (Q37). Points go into these; each raises one major stat and some minor ones.
const MIGHT: StringName = &"mgt"
const ALACRITY: StringName = &"alc"
const CUNNING: StringName = &"cng"
const FINESSE: StringName = &"fns"
const SPIRIT: StringName = &"spi"
const WIT: StringName = &"wit"
const ARCANA: StringName = &"arc"
const ATTRIBUTES: Array[StringName] = [MIGHT, ALACRITY, CUNNING, FINESSE, SPIRIT, WIT, ARCANA]

## Damage of every kind (buffs such as Righteous Oath).
const DAMAGE: StringName = &"damage"
const MELEE_DAMAGE: StringName = &"melee_damage"
const RANGED_DAMAGE: StringName = &"ranged_damage"
const MAGIC_DAMAGE: StringName = &"magic_damage"
## Speeds up every weapon attack.
const ATTACK_SPEED: StringName = &"attack_speed"
## Adds to ATTACK_SPEED for melee attacks only.
const MELEE_ATTACK_SPEED: StringName = &"melee_attack_speed"
## How fast skill cooldowns run down.
const COOLDOWN_RATE: StringName = &"cooldown_rate"
const MOVE_SPEED: StringName = &"move_speed"
## A share of the weapon's or skill's base crit rate: +0.5 turns 20% into 30%.
const CRIT_RATE: StringName = &"crit_rate"
## Added to the 50% a crit adds by default.
const CRIT_DAMAGE: StringName = &"crit_damage"
const PARRY_WINDOW: StringName = &"parry_window"
const PROJECTILE_SPEED: StringName = &"projectile_speed"
const BASE_THREAT: StringName = &"base_threat"
## Scales the class's own way of regaining MP.
const MP_REGEN: StringName = &"mp_regen"
const MAX_HP: StringName = &"max_hp"
const MAX_MP: StringName = &"max_mp"
## Scales support consumables (potions).
const CONSUMABLE_EFFECT: StringName = &"consumable_effect"
## Scales buffs this character casts.
const BUFF_STRENGTH: StringName = &"buff_strength"
## A reduction of skill wind-up: 0.2 makes it 20% shorter.
const SKILL_WIND_UP: StringName = &"skill_wind_up"
## Scales what jewelry gives (E11); jewelry's own bonus to it doesn't count.
const JEWELRY_STRENGTH: StringName = &"jewelry_strength"
## Shifts drop rarities towards an even split (E11, ItemDrops). The party's add up (Q33).
const DROP_RARITY: StringName = &"drop_rarity"
## More gold from each drop (E11). The party's add up (Q33).
const GOLD_FIND: StringName = &"gold_find"

const STATS: Array[StringName] = [
	DAMAGE, MELEE_DAMAGE, RANGED_DAMAGE, MAGIC_DAMAGE, ATTACK_SPEED, MELEE_ATTACK_SPEED,
	COOLDOWN_RATE, MOVE_SPEED, CRIT_RATE, CRIT_DAMAGE, PARRY_WINDOW, PROJECTILE_SPEED,
	BASE_THREAT, MP_REGEN, MAX_HP, MAX_MP, CONSUMABLE_EFFECT, BUFF_STRENGTH, SKILL_WIND_UP,
	JEWELRY_STRENGTH, DROP_RARITY, GOLD_FIND,
]
