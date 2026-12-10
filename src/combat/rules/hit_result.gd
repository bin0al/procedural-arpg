class_name HitResult
extends RefCounted
## What a hit did, after defense and guard.

var target: Fighter
var damage: float = 0.0
var blocked: bool = false
var parried: bool = false
var killed: bool = false
## Damage over time (poison) rather than a hit.
var periodic: bool = false
