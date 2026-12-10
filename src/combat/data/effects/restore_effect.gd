class_name RestoreEffect
extends ActionEffect
## Restores HP and MP as the active phase ends (potions, the tome's meditation).

@export var hp: float = 0.0
@export var mp: float = 0.0
## Fraction of max MP, added to `mp`.
@export_range(0.0, 1.0, 0.01) var mp_fraction: float = 0.0


func release(user: Fighter, _spec: ActionSpec) -> int:
	user.restore(hp, mp + mp_fraction * user.max_mp)
	return 0
