class_name Buff
extends RefCounted
## One active bonus on a fighter.

## Lasts until its charges are spent rather than for a time.
const UNTIL_SPENT: float = -1.0

var source: ActionEffect
var label: String
## Seconds left, or UNTIL_SPENT.
var remaining: float
var attack_bonus: float = 0.0
## A damage reduction layer of its own while it lasts (Q37).
var damage_reduction: float = 0.0
var mp_per_second: float = 0.0
var threat_multiplier: float = 1.0
var poison_charges: int = 0
var poison_dps: float = 0.0
var poison_duration: float = 0.0


func _init(from: ActionEffect, buff_label: String, seconds: float) -> void:
	source = from
	label = buff_label
	remaining = seconds


func expired() -> bool:
	if remaining == UNTIL_SPENT:
		return poison_charges <= 0
	return remaining <= 0.0
