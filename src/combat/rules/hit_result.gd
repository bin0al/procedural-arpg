class_name HitResult
extends RefCounted
## What a hit did, after defense and guard.

var target: Fighter
var damage: float = 0.0
var blocked: bool = false
var parried: bool = false
var killed: bool = false
## 0 for a normal hit, 1 for a crit, 2 for a supercrit (Hit.crit_tier).
var crit_tier: int = 0
## Damage over time (poison) rather than a hit.
var periodic: bool = false
## The guard that blocked it, if any.
var guard: GuardSpec = null
## Not resolved yet: the host is holding it until a remote defender's block could
## arrive (CombatWorld.deliver_hit). Counts as landed for the attacker.
var pending: bool = false
