class_name MeleeEffect
extends ActionEffect
## A swing that hits every opponent inside a wedge in front of the user as the active
## phase ends.

@export var damage: float = 100.0
@export_range(0.1, 10.0, 0.05, "suffix:m") var reach: float = 2.2
@export_range(1.0, 360.0, 1.0, "suffix:°") var arc_degrees: float = 100.0
## Damage tags (DamageTag).
@export var tags: Array[StringName] = [DamageTag.MELEE]
## The weapon's or skill's base crit rate, before the user's crit rate (Q37). A
## placeholder for the test classes until item data (E11) sets it per weapon class.
@export_range(0.0, 1.0, 0.01) var base_crit_rate: float = 0.05


func release(user: Fighter, spec: ActionSpec) -> int:
	var targets: Array[Fighter] = user.world.melee_targets(user, reach, arc_degrees)
	if targets.is_empty():
		return 0
	var poison: Buff = user.consume_poison_charge()
	var stop: float = spec.hit_stop if spec != null else 0.0
	var landed: int = 0
	for target: Fighter in targets:
		# Each target rolls its own crit.
		var hit: Hit = user.make_hit(damage, tags, base_crit_rate, user.global_position, stop)
		hit.add_poison(poison)
		if user.world.deliver_hit(user, target, hit) != null:
			landed += 1
	return landed
