class_name StatSheet
extends RefCounted
## A character's stat bonuses, summed from every source (attributes, the class, buffs,
## later gear and skills). Within one stat, bonuses add and apply once to the base;
## different stats multiply where they meet (Q37, docs/systems/stats.md).

## Stacked penalties never take a multiplier below this (combat.md, Percentage modifiers).
const FLOOR: float = 0.1
## A crit adds this share of the hit before CRIT_DAMAGE bonuses.
const BASE_CRIT_DAMAGE: float = 0.5

var _bonuses: Dictionary[StringName, float] = {}


func add(stat: StringName, amount: float) -> void:
	if amount != 0.0:
		_bonuses[stat] = _bonuses.get(stat, 0.0) + amount


func add_sheet(other: StatSheet) -> void:
	for stat: StringName in other._bonuses:
		add(stat, other._bonuses[stat])


func copy() -> StatSheet:
	var out: StatSheet = StatSheet.new()
	out._bonuses = _bonuses.duplicate()
	return out


func bonus(stat: StringName) -> float:
	return _bonuses.get(stat, 0.0)


## 1 plus the bonus, never below FLOOR.
func multiplier(stat: StringName) -> float:
	return maxf(1.0 + bonus(stat), FLOOR)


## Scales damage with these tags: DAMAGE plus each tag's own stat, summed.
func damage_multiplier(tags: Array[StringName]) -> float:
	var total: float = bonus(Stat.DAMAGE)
	for tag: StringName in tags:
		var stat: StringName = DamageTag.damage_stat(tag)
		if stat != &"":
			total += bonus(stat)
	return maxf(1.0 + total, FLOOR)


## How fast a weapon attack with these tags runs: 1.2 takes 1/1.2 of the time.
func attack_speed(tags: Array[StringName]) -> float:
	var total: float = bonus(Stat.ATTACK_SPEED)
	if tags.has(DamageTag.MELEE):
		total += bonus(Stat.MELEE_ATTACK_SPEED)
	return maxf(1.0 + total, FLOOR)


## The chance to crit, as a share of `base_rate`. Over 1 always crits and the excess is
## the chance of a supercrit (DamageRules.crit_tier).
func crit_chance(base_rate: float) -> float:
	return maxf(base_rate, 0.0) * multiplier(Stat.CRIT_RATE)


## The share of the hit a crit adds: 0.5 unless gear, skills or attributes add to it.
func crit_damage(weapon_bonus: float = 0.0) -> float:
	return maxf(BASE_CRIT_DAMAGE + weapon_bonus + bonus(Stat.CRIT_DAMAGE), 0.0)


## A skill's wind-up is multiplied by this: 0 removes it.
func wind_up_factor() -> float:
	return clampf(1.0 - bonus(Stat.SKILL_WIND_UP), 0.0, 1.0)
