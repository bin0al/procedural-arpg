class_name Hit
extends RefCounted
## One incoming hit, after the attacker's bonuses and crit, before the defender's
## reduction layers and guard.

var attacker: Fighter
var damage: float
## Where the hit comes from, for the block arc.
var source: Vector3
## Freeze on the defender.
var hit_stop: float
## Damage tags (DamageTag), for bonuses and tag modifiers on reduction layers.
var tags: Array[StringName] = []
## 0 for a normal hit, 1 for a crit, 2 for a supercrit (DamageRules.crit_tier).
var crit_tier: int = 0
var poison_dps: float = 0.0
var poison_duration: float = 0.0


func _init(from: Fighter, amount: float, source_position: Vector3, stop: float) -> void:
	attacker = from
	damage = amount
	source = source_position
	hit_stop = stop


## The same hit from another place (a projectile's impact, an explosion's centre).
func copy_from(source_position: Vector3, from: Fighter) -> Hit:
	var out: Hit = Hit.new(from, damage, source_position, hit_stop)
	out.tags = tags
	out.crit_tier = crit_tier
	out.poison_dps = poison_dps
	out.poison_duration = poison_duration
	return out


## Carries a poison charge (Apply Poison) if there is one.
func add_poison(charge: Buff) -> void:
	if charge != null:
		poison_dps = charge.poison_dps
		poison_duration = charge.poison_duration
