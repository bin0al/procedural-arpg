class_name WeaponSet
extends Resource
## What one weapon set (swapped with R1) puts on the two weapon buttons. With a guard
## (a shield, or a parrying weapon), the secondary button blocks instead.

@export var display_name: String = ""
@export var primary: ActionSpec
@export var secondary: ActionSpec
@export var guard: GuardSpec
## Starts loaded; only matters to actions with ProjectileEffect.uses_load.
@export var starts_loaded: bool = true
