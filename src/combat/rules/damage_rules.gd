class_name DamageRules
extends RefCounted
## Damage math (docs/systems/combat.md, Block and parry). Pure functions.


## Fraction of damage removed. Defense and a block don't stack: the higher one applies.
static func reduction(defense: float, guard: GuardSpec, parried: bool) -> float:
	var result: float = clampf(defense, 0.0, 1.0)
	if guard != null:
		result = maxf(result, guard.parry_reduction if parried else guard.block_reduction)
	return clampf(result, 0.0, 1.0)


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
