class_name ProjectileEffect
extends ActionEffect
## Fires a projectile along the user's facing as the active phase ends.

@export var damage: float = 50.0
@export_range(1.0, 100.0, 0.5, "suffix:m/s") var speed: float = 20.0
@export_range(1.0, 100.0, 0.5, "suffix:m") var max_range: float = 20.0
@export_range(0.05, 2.0, 0.05, "suffix:m") var radius: float = 0.15
## Seeks the closest opponent within this range of the user when fired; 0 flies straight.
@export_range(0.0, 50.0, 0.5, "suffix:m") var homing_range: float = 0.0
## Explodes on impact or at max range, hitting every opponent in this radius; 0 hits one.
@export_range(0.0, 10.0, 0.1, "suffix:m") var explode_radius: float = 0.0
## Freeze on the target only; shooters never pause.
@export_range(0.0, 1.0, 0.01, "suffix:s") var target_hit_stop: float = 0.05
## Damage tags (DamageTag): ranged for arrows and bolts, magic for spells.
@export var tags: Array[StringName] = [DamageTag.RANGED]
## The weapon's or skill's base crit rate, before the user's crit rate (Q37). A skill
## without a weapon has 0 unless it says otherwise.
@export_range(0.0, 1.0, 0.01) var base_crit_rate: float = 0.05
## Needs a loaded weapon and empties it (crossbows).
@export var uses_load: bool = false
@export var color: Color = Color(1.0, 0.85, 0.4)


func can_start(user: Fighter) -> bool:
	return not uses_load or user.is_loaded()


func release(user: Fighter, _spec: ActionSpec) -> int:
	if uses_load:
		user.set_loaded(false)
	var homing: Fighter = null
	if homing_range > 0.0:
		homing = user.world.closest_opponent(user, homing_range)
	user.world.spawn_projectile(user, self, user.facing, homing)
	return 0
