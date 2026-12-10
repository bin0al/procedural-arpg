class_name LeapEffect
extends ActionEffect
## Carries the user backwards over the active phase, optionally untouchable.

@export_range(0.0, 20.0, 0.1, "suffix:m") var distance: float = 6.0
@export var invulnerable: bool = true


func begin(user: Fighter, spec: ActionSpec) -> void:
	var seconds: float = maxf(spec.active, 0.01)
	user.begin_leap(-user.facing * (distance / seconds), invulnerable)


func release(user: Fighter, _spec: ActionSpec) -> int:
	user.end_leap()
	return 0
