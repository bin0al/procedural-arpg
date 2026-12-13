class_name DamageRules
extends RefCounted
## Damage math (docs/systems/combat.md, Block and parry). Pure functions.


## Fraction of damage removed. Defense and a block don't stack: the higher one applies.
static func reduction(defense: float, guard: GuardSpec, parried: bool) -> float:
	var result: float = clampf(defense, 0.0, 1.0)
	if guard != null:
		result = maxf(result, guard.parry_reduction if parried else guard.block_reduction)
	return clampf(result, 0.0, 1.0)


## Damage left after every layer (Q37): layers multiply, never add, so they can't reach
## 100% together. 100 through 20% and 10% leaves 72.
static func reduce(damage: float, layers: Array[ReductionLayer], tags: Array[StringName]) -> float:
	var result: float = damage
	for layer: ReductionLayer in layers:
		result *= 1.0 - layer.against(tags)
	return maxf(result, 0.0)


## How many times a hit crits (Q37): 0, 1, or 2 for a supercrit and more past 200%.
## `chance` over 1 always crits and the excess is the chance of the next tier. `roll`
## is uniform in 0..1.
static func crit_tier(chance: float, roll: float) -> int:
	if chance <= 0.0:
		return 0
	var whole: int = floori(chance)
	return whole + (1 if roll < chance - whole else 0)


## Each crit tier applies the crit damage again on top: a supercrit at 50% is 2.25x.
static func crit_multiplier(tier: int, crit_damage: float) -> float:
	return pow(1.0 + crit_damage, tier)


## Whether `to_source` (from the defender toward the attack) lies within the arc centred
## on `facing`. Both are read on the ground plane. A source on top of the defender counts.
static func is_in_front(facing: Vector3, to_source: Vector3, arc_degrees: float) -> bool:
	var flat: Vector2 = Vector2(to_source.x, to_source.z)
	if flat.length_squared() < 0.0001:
		return true
	var face: Vector2 = Vector2(facing.x, facing.z).normalized()
	return face.dot(flat.normalized()) >= cos(deg_to_rad(arc_degrees * 0.5)) - 0.0001


## A block becomes a parry when its button went down at most `window` before the hit.
static func is_parry(seconds_since_guard_up: float, window: float) -> bool:
	return window > 0.0 and seconds_since_guard_up <= window
