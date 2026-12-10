class_name Hit
extends RefCounted
## One incoming hit, before the defender's defense and guard.

var attacker: Fighter
var damage: float
## Where the hit comes from, for the block arc.
var source: Vector3
## Freeze on the defender.
var hit_stop: float
var poison_dps: float = 0.0
var poison_duration: float = 0.0


func _init(from: Fighter, amount: float, source_position: Vector3, stop: float) -> void:
	attacker = from
	damage = amount
	source = source_position
	hit_stop = stop


## Carries a poison charge (Apply Poison) if there is one.
func add_poison(charge: Buff) -> void:
	if charge != null:
		poison_dps = charge.poison_dps
		poison_duration = charge.poison_duration
