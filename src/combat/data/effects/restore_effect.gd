class_name RestoreEffect
extends ActionEffect
## Restores HP and MP as the active phase ends (potions, the tome's meditation).

@export var hp: float = 0.0
@export var mp: float = 0.0
## Fraction of max MP, added to `mp`.
@export_range(0.0, 1.0, 0.01) var mp_fraction: float = 0.0


## Without a spec it came from a consumable, scaled by consumable effectiveness.
func release(user: Fighter, spec: ActionSpec) -> int:
	var scale: float = user.stats.multiplier(Stat.CONSUMABLE_EFFECT) if spec == null else 1.0
	user.restore(hp * scale, (mp + mp_fraction * user.max_mp) * scale)
	return 0
